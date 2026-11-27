// ~/nikita-shell/dotfiles/quickshell/services/Clocks.qml
//
// The timer, the alarms, the reminders and the stopwatch (Clock window, dashboard).
pragma Singleton

// They live here, so they go on with every window closed. Saved in
// ~/.local/state/nikita-shell/clock.json: all times are moments (ms since 1970), so a
// restart of the shell or of the computer loses nothing. Nothing wakes a computer that
// sleeps: what fell due meanwhile rings once it is awake, saying it is late.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import "../common/ClockMath.js" as ClockMath

Singleton {
    id: clocks

    // The sounds to choose from (sound-theme-freedesktop); an alarm may also have a
    // file of yours (its path) instead of an id.
    readonly property var tones: [
        { id: "alarm", name: "Alarm", file: "alarm-clock-elapsed" },
        { id: "bell", name: "Bell", file: "bell" },
        { id: "chime", name: "Chime", file: "complete" },
        { id: "phone", name: "Phone", file: "phone-incoming-call" },
        { id: "message", name: "Message", file: "message-new-instant" }
    ]
    function soundPath(s) {
        if (s && s.startsWith("/"))
            return s;
        return "/usr/share/sounds/freedesktop/stereo/" + (tones.find(t => t.id === s) ?? tones[0]).file + ".oga";
    }
    function soundName(s) {
        if (s && s.startsWith("/"))
            return s.split("/").pop();
        return (tones.find(t => t.id === s) ?? tones[0]).name;
    }

    // [{ id, due, text, done }], by due time.
    property var reminders: []
    readonly property var reminderDays: reminders.filter(r => !r.done).map(r => new Date(r.due).toDateString())
    readonly property var nextReminder: reminders.find(r => !r.done) ?? null
    // Adds one (id 0) or changes one, which is pending again. False when `due`
    // isn't in the future.
    function saveReminder(id, due, text) {
        if (due <= Date.now())
            return false;
        reminders = reminders.filter(r => r.id !== id)
            .concat([{ id: id || Date.now(), due: due, text: text.trim(), done: false }]).sort((a, b) => a.due - b.due);
        changed();
        return true;
    }
    function removeReminder(id) {
        reminders = reminders.filter(r => r.id !== id);
        changed();
    }

    // The countdown: running while timerEnd > 0, paused while timerLeft > 0.
    property real timerEnd: 0
    property real timerLeft: 0
    readonly property bool timerOn: timerEnd > 0 || timerLeft > 0
    // [{ id, hour, minute, label, days: [0 = Sunday], on, next }]
    property var alarms: []
    // The stopwatch: running while swStart > 0; swSum is what earlier runs added up.
    property real swStart: 0
    property real swSum: 0
    property var laps: []
    readonly property bool swOn: swStart > 0 || swSum > 0

    property bool ringing: false

    function timerRemaining(now) {
        return timerEnd > 0 ? Math.max(0, timerEnd - now) : timerLeft;
    }
    function startTimer(ms) {
        if (ms <= 0)
            return;
        timerLeft = 0;
        timerEnd = Date.now() + ms;
        changed();
    }
    function pauseTimer() {
        if (timerEnd <= 0)
            return;
        timerLeft = Math.max(1, timerEnd - Date.now());
        timerEnd = 0;
        changed();
    }
    function resumeTimer() {
        startTimer(timerLeft);
    }
    function cancelTimer() {
        timerEnd = 0;
        timerLeft = 0;
        changed();
    }

    // Adds one (id 0) or changes one; either way it is left on.
    function saveAlarm(id, hour, minute, label, days, sound) {
        const a = { id: id || Date.now(), hour: hour, minute: minute, label: label.trim(), days: days, sound: sound, on: true,
            next: ClockMath.nextAlarm(hour, minute, days, Date.now()) };
        alarms = alarms.filter(x => x.id !== id).concat([a]).sort((x, y) => x.hour * 60 + x.minute - y.hour * 60 - y.minute);
        changed();
    }
    function setAlarm(id, on) {
        alarms = alarms.map(a => a.id !== id ? a : Object.assign({}, a, { on: on,
            next: on ? ClockMath.nextAlarm(a.hour, a.minute, a.days, Date.now()) : 0 }));
        changed();
    }
    function removeAlarm(id) {
        alarms = alarms.filter(a => a.id !== id);
        changed();
    }
    // The one that rings first, or null.
    readonly property var nextUp: alarms.filter(a => a.on).sort((x, y) => x.next - y.next)[0] ?? null

    function stopwatchTime(now) {
        return swSum + (swStart > 0 ? Math.max(0, now - swStart) : 0);
    }
    function toggleStopwatch() {
        const now = Date.now();
        if (swStart > 0) {
            swSum = stopwatchTime(now);
            swStart = 0;
        } else {
            swStart = now;
        }
        changed();
    }
    function lap() {
        laps = [stopwatchTime(Date.now())].concat(laps).slice(0, 99);
        changed();
    }
    function resetStopwatch() {
        swStart = 0;
        swSum = 0;
        laps = [];
        changed();
    }

    function timeText(hour, minute) {
        return Qt.formatTime(new Date(2000, 0, 1, hour, minute), Prefs.clock24h ? "HH:mm" : "h:mm AP");
    }

    // ---- ringing ----
    // Rings what has fallen due and sets the tick for what comes next.
    function check() {
        const now = Date.now();
        let rang = false;
        if (timerEnd > 0 && now >= timerEnd) {
            ring("Timer finished", "", timerEnd, "alarm");
            timerEnd = 0;
            rang = true;
        }
        if (alarms.some(a => a.on && now >= a.next)) {
            alarms = alarms.map(a => {
                if (!a.on || now < a.next)
                    return a;
                ring(a.label || "Alarm", timeText(a.hour, a.minute), a.next, a.sound);
                const again = a.days.length > 0;
                return Object.assign({}, a, { on: again, next: again ? ClockMath.nextAlarm(a.hour, a.minute, a.days, now) : 0 });
            });
            rang = true;
        }
        if (reminders.some(r => !r.done && now >= r.due)) {
            reminders = reminders.map(r => {
                if (r.done || now < r.due)
                    return r;
                Commands.notify(r.text, lateText(r.due) || "Reminder", "alarm-symbolic", true);
                if (!ringing)
                    play("chime", false);
                return Object.assign({}, r, { done: true });
            });
            rang = true;
        }
        if (rang)
            save();
        schedule();
    }
    // Never more than 15 s: the timer doesn't count the time asleep, so this is how
    // late something can ring after waking.
    function schedule() {
        const due = alarms.filter(a => a.on).map(a => a.next).concat(timerEnd > 0 ? [timerEnd] : [],
            reminders.filter(r => !r.done).map(r => r.due));
        if (due.length === 0) {
            tick.stop();
            return;
        }
        tick.interval = Math.max(50, Math.min(Math.min(...due) - Date.now(), 15000));
        tick.restart();
    }
    Timer {
        id: tick
        onTriggered: clocks.check()
    }

    function lateText(due) {
        return Date.now() - due > 60000 ? "Late: it was due " + Qt.formatDateTime(new Date(due), Prefs.clock24h ? "ddd d MMM HH:mm" : "ddd d MMM h:mm AP") : "";
    }
    // The notification stays until closed (it is critical, so Do not disturb lets it
    // through); closing it, or its Stop button, ends the sound.
    function ring(title, body, due, tone) {
        ringing = true;
        play(tone, true);
        silence.restart();
        Commands.run(["notify-send", "-a", "Desktop", "-i", "alarm-symbolic", "-u", "critical",
            "-h", "string:x-nikita-alarm:1", "-A", "stop=Stop", "--", title, lateText(due) || body], "Showing the alarm", () => clocks.stop());
    }
    function stop() {
        if (!ringing)
            return;
        ringing = false;
        silence.stop();
        quiet();
        for (const n of Notifs.toasts.filter(t => t.hints && t.hints["x-nikita-alarm"] !== undefined))
            Notifs.dismiss(n);
    }
    // A minute of sound is enough; the notification stays.
    Timer {
        id: silence
        interval: 60000
        onTriggered: {
            clocks.ringing = false;
            clocks.quiet();
        }
    }

    // ---- the sound ----
    // mpv, because a file of yours may be in any format.
    property string playing: ""
    property bool looping: false
    property bool replace: false        // start again once the one playing has gone
    function play(tone, loop) {
        playing = soundPath(tone);
        looping = loop;
        again.stop();
        if (player.running) {
            replace = true;
            player.running = false;
        } else {
            start();
        }
    }
    function quiet() {
        looping = false;
        replace = false;
        again.stop();
        previewEnd.stop();
        player.running = false;
    }
    function start() {
        player.command = ["mpv", "--no-config", "--load-scripts=no", "--no-video", "--really-quiet", "--", playing];
        player.running = true;
    }
    // Listening to a choice: a few seconds, and never over an alarm.
    function preview(tone) {
        if (ringing)
            return;
        play(tone, false);
        previewEnd.restart();
    }
    function stopPreview() {
        if (!ringing && previewEnd.running)
            quiet();
    }
    Timer {
        id: previewEnd
        interval: 8000
        onTriggered: if (!clocks.ringing) clocks.quiet()
    }
    Process {
        id: player
        stdout: StdioCollector { id: playerSays }
        onExited: code => {
            if (clocks.replace) {
                clocks.replace = false;
                Qt.callLater(clocks.start);
            } else if (code === 0) {
                if (clocks.looping)
                    again.restart();
            } else if (code >= 1 && code <= 3) {
                // 4 is being stopped. A file of yours that is gone must not leave the
                // alarm silent: the default takes its place.
                const fallback = clocks.soundPath("");
                Commands.report("The alarm's sound", Commands.lastLine(playerSays.text) || "mpv couldn't play " + clocks.playing);
                if (clocks.ringing && clocks.playing !== fallback)
                    clocks.play("", true);
            }
        }
    }
    Timer {
        id: again
        interval: 700
        onTriggered: if (clocks.looping) clocks.start()
    }

    // ---- on disk ----
    property bool loaded: false
    function changed() {
        save();
        schedule();
    }
    function save() {
        if (loaded)
            store.setText(JSON.stringify({ timerEnd: timerEnd, timerLeft: timerLeft, alarms: alarms,
                reminders: reminders, swStart: swStart, swSum: swSum, laps: laps }));
    }
    FileView {
        id: store
        path: Paths.state + "/clock.json"
        printErrors: false
        onLoaded: {
            try {
                const j = JSON.parse(text());
                clocks.alarms = (j.alarms ?? []).filter(a => Array.isArray(a.days));
                clocks.reminders = (j.reminders ?? []).filter(r => r.due && r.text);
                clocks.timerEnd = j.timerEnd || 0;
                clocks.timerLeft = j.timerLeft || 0;
                clocks.swStart = j.swStart || 0;
                clocks.swSum = j.swSum || 0;
                clocks.laps = j.laps ?? [];
            } catch (e) {
                Commands.run(["cp", store.path, store.path + ".bad"], "Keeping the unreadable file");
                Commands.report("Your alarms", "clock.json couldn't be read. A copy is in clock.json.bad.");
            }
            clocks.loaded = true;
            clocks.check();
        }
        onLoadFailed: clocks.loaded = true
        onSaveFailed: Commands.report("Saving your alarms", "clock.json couldn't be written.")
    }
}
