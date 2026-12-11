// ~/nikita-shell/dotfiles/quickshell/services/ClipHistory.qml
//
// The clipboard history, fed by a `wl-paste --watch` this process owns. Text only;
// what a password manager marks secret (x-kde-passwordManagerHint) isn't stored.
// Saved in ~/.local/state/nikita-shell/clipboard.json.
pragma Singleton

// Pinned texts stay on top and survive "Clear the history". The file holds entries and
// pinned (an older one is just the entries).
//
// paste(t): what the panel and the launcher do with a chosen text. It is copied (so
// Ctrl+V gives it again later) and pasted into the window that has the keyboard:
// Hyprland sends that window the paste keys (send_shortcut), Ctrl+Shift+V for a
// terminal (its Ctrl+V reaches the program inside as a raw ^V), Ctrl+V for the rest. With no window focused it is only copied.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.common

Singleton {
    id: clip

    property var entries: []
    property var pinned: []
    // What the panel and the launcher list: the pinned first.
    readonly property var shown: pinned.concat(entries)
    readonly property int limit: 200

    function add(t) {
        if (!t || t.trim() === "")
            return;
        if (pinned.indexOf(t) >= 0 || (entries.length > 0 && entries[0] === t))
            return;
        entries = [t].concat(entries.filter(e => e !== t)).slice(0, limit);
        save();
    }

    function copy(t) {
        Commands.run(["wl-copy", "--", t], "Copying");
    }

    // Terminals paste with Ctrl+Shift+V: their Ctrl+V is a key for the program inside.
    readonly property var terminals: ["kitty", "foot", "footclient", "Alacritty", "org.wezfurlong.wezterm",
        "com.mitchellh.ghostty", "org.gnome.Console", "org.gnome.Terminal", "gnome-terminal-server",
        "org.kde.konsole", "konsole", "xterm", "XTerm", "st", "st-256color", "tilix", "com.gexperts.Tilix"]
    // The window is asked of Hyprland at the moment of pasting (activewindow): the
    // shell's own idea of it (activeToplevel) can lag behind the panel closing or
    // lack its class, and a terminal took Ctrl+V. The keys go to that very window.
    property string pasteMods: ""
    property string pasteTo: ""
    function paste(t) {
        // wl-copy returns once the text is on the clipboard: then the window, then the keys.
        Commands.run(["wl-copy", "--", t], "Copying", code => {
            if (code === 0)
                focused.running = true;
        });
    }
    Process {
        id: focused
        command: ["hyprctl", "activewindow", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let w = null;
                try {
                    w = JSON.parse(text);
                } catch (e) {}
                if (!w || !w.address)
                    return;                              // no window: only copied
                const terminal = clip.terminals.indexOf(w.class) >= 0 || clip.terminals.indexOf(w.initialClass) >= 0;
                clip.pasteMods = terminal ? "CTRL SHIFT" : "CTRL";
                clip.pasteTo = w.address;
                pasteTimer.restart();
            }
        }
    }
    // A moment for the window to see the new clipboard (and the keyboard to come
    // back from the launcher) before it is asked to paste.
    Timer {
        id: pasteTimer
        interval: 150
        onTriggered: Hyprland.dispatch(`hl.dsp.send_shortcut({ mods = "${clip.pasteMods}", key = "V", window = "address:${clip.pasteTo}" })`)
    }

    function remove(t) {
        entries = entries.filter(e => e !== t);
        pinned = pinned.filter(e => e !== t);
        save();
    }
    function pin(t) {
        entries = entries.filter(e => e !== t);
        pinned = [t].concat(pinned.filter(e => e !== t));
        save();
    }
    function unpin(t) {
        pinned = pinned.filter(e => e !== t);
        entries = [t].concat(entries.filter(e => e !== t)).slice(0, limit);
        save();
    }

    // Gone at once, from the disk too; for a few seconds it can come back (Undo).
    property var undoable: null
    function clear() {
        undoable = entries;
        entries = [];
        save();
        undoTimer.restart();
    }
    function undo() {
        if (undoable === null)
            return;
        entries = entries.concat(undoable.filter(e => entries.indexOf(e) < 0)).slice(0, limit);
        undoable = null;
        save();
    }
    Timer {
        id: undoTimer
        interval: 8000
        onTriggered: clip.undoable = null
    }

    function save() {
        store.setText(JSON.stringify({ entries: entries, pinned: pinned }));
    }

    // A Quickshell that dies abruptly leaves its wl-paste alive and orphaned. Before
    // listening, any not owned by this process is stopped (they carry the nikita-clip mark).
    Process {
        id: limpiar
        running: true
        command: ["sh", "-c", "for p in $(pgrep -x wl-paste); do [ \"$(awk '{print $4}' /proc/$p/stat)\" = \"$PPID\" ] && continue; grep -qa nikita-clip /proc/$p/cmdline && kill $p; done; true"]
        onExited: watcher.running = true
    }

    // Record separator: \x1e, which copied text never contains.
    Process {
        id: watcher
        command: ["wl-paste", "--type", "text", "--watch", "sh", "-c",
            "wl-paste --list-types 2>/dev/null | grep -q x-kde-passwordManagerHint && exit 0; head -c 262144; printf '\\036'", "nikita-clip"]
        stdout: SplitParser {
            splitMarker: "\u001e"
            onRead: data => clip.add(data)
        }
        onRunningChanged: if (!running && !limpiar.running) retry.start()
    }
    // If wl-paste dies (a compositor restart), it is launched again.
    Timer {
        id: retry
        interval: 3000
        onTriggered: watcher.running = true
    }

    FileView {
        id: store
        path: Paths.state + "/clipboard.json"
        printErrors: false
        onLoaded: {
            try {
                const j = JSON.parse(text());
                const v = Array.isArray(j) ? j : (j.entries ?? []);
                const p = Array.isArray(j) ? [] : (j.pinned ?? []);
                clip.pinned = p.concat(clip.pinned.filter(e => p.indexOf(e) < 0));
                clip.entries = v.concat(clip.entries.filter(e => v.indexOf(e) < 0)).filter(e => clip.pinned.indexOf(e) < 0).slice(0, clip.limit);
            } catch (e) {
                console.warn("clip: unreadable history, starting from scratch");
            }
        }
    }
}
