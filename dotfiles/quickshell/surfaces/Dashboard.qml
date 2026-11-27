// ~/nikita-shell/dotfiles/quickshell/surfaces/Dashboard.qml

import QtQuick
import Quickshell
import qs.common
import qs.services
import "../common/ClockMath.js" as ClockMath

EdgePanel {
    id: dash

    name: "dashboard"
    edge: "top"
    placement: "center"
    span: m.centerWidth
    depth: 340
    inset: 16

    property int tab: 0
    // With nothing playing, the music card narrows to a way in to your library and
    // the clock and the calendar take the room.
    readonly property bool playing: Media.hasTrack
    readonly property real cardsWidth: page.width - 2 * Theme.spaceL
    readonly property real clockWidth: cardsWidth * (playing ? 0.26 : 0.30)
    // Never so narrow that "Nothing playing" gets cut; the calendar gives way.
    readonly property real musicWidth: Math.max(playing ? 0 : 156, cardsWidth * (playing ? 0.38 : 0.22))
    // The day clicked in the calendar (its midnight, ms; 0 = none): its reminders
    // take the music card's place.
    property real pickedDay: 0
    onClosed: pickedDay = 0
    readonly property real sideWidth: pickedDay ? Math.max(220, cardsWidth * 0.30) : musicWidth
    readonly property bool watchingPerf: isOpen && tab === 1
    onWatchingPerfChanged: SystemStats.watch(watchingPerf)
    // On config reload the dashboard is destroyed while watching: let go.
    Component.onDestruction: if (watchingPerf) SystemStats.watch(false)

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
        enabled: dash.isOpen
    }

    // What the clock card says is pending: ringing first, then what is counting.
    readonly property string clockStatus: {
        const now = clock.date.getTime();
        if (Clocks.ringing)
            return "Stop the alarm";
        if (Clocks.timerOn)
            return (Clocks.timerEnd > 0 ? "Timer " : "Timer paused ") + ClockMath.span(Clocks.timerRemaining(now), false, true);
        if (Clocks.swStart > 0)
            return "Stopwatch " + ClockMath.span(Clocks.stopwatchTime(now), false, false);
        const a = Clocks.nextUp, r = Clocks.nextReminder;
        const when = ms => Qt.formatDate(new Date(ms), "ddd d") + " " + Clocks.timeText(new Date(ms).getHours(), new Date(ms).getMinutes());
        if (r && (!a || r.due < a.next))
            return "Reminder " + when(r.due);
        return a ? "Alarm " + when(a.next) : "";
    }

    // ---- tabs ----
    SlideMark {
        host: tabs
        target: [tabDashboard, tabPerformance, tabProcesses][dash.tab]
    }
    Row {
        id: tabs
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Theme.spaceS
        PillButton {
            id: tabDashboard
            text: "Dashboard"
            icon: "view-grid-symbolic"
            height: 28
            active: dash.tab === 0
            carried: true
            onClicked: dash.tab = 0
        }
        PillButton {
            id: tabPerformance
            text: "Performance"
            icon: "power-profile-performance-symbolic"
            height: 28
            active: dash.tab === 1
            carried: true
            onClicked: dash.tab = 1
        }
        PillButton {
            id: tabProcesses
            text: "Processes"
            icon: "view-list-symbolic"
            height: 28
            active: dash.tab === 2
            carried: true
            onClicked: dash.tab = 2
        }
    }

    Item {
        id: page
        anchors.top: tabs.bottom
        anchors.topMargin: Theme.spaceL
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        Row {
            id: start
            anchors.fill: parent
            opacity: dash.tab === 0 ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.msNormal } }
            spacing: Theme.spaceL

            // --- the clock ---
            Rectangle {
                width: dash.clockWidth
                height: page.height
                Behavior on width { NumberAnimation { duration: Theme.msNormal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveSmooth } }
                radius: Theme.radiusL
                color: Theme.card

                Column {
                    anchors.centerIn: parent
                    spacing: Theme.spaceM
                    BigClock {
                        anchors.horizontalCenter: parent.horizontalCenter
                        date: clock.date
                        size: 86
                    }
                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Theme.spaceXxs
                        StyledText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDate(clock.date, "dddd").toUpperCase()
                            font.family: Theme.titleFamily
                            color: Theme.accent
                            font.pixelSize: Theme.textLabel
                            font.weight: Font.Bold
                            font.letterSpacing: 2
                        }
                        StyledText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDate(clock.date, "d MMMM yyyy")
                            color: Theme.muted
                            font.pixelSize: Theme.textLabel
                        }
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Theme.spaceS
                        Repeater {
                            model: [[Glyphs.timer, "Timer"], [Glyphs.alarm, "Alarms"], [Glyphs.stopwatch, "Stopwatch"], [Glyphs.reminder, "Reminders"]]
                            PillButton {
                                required property var modelData
                                required property int index
                                height: 28
                                width: 36
                                glyph: modelData[0]
                                iconSize: 13
                                tip: modelData[1]
                                onClicked: {
                                    if (index === 3)
                                        ShellState.openReminders(0, 0);
                                    else
                                        ShellState.openClock(index);
                                }
                            }
                        }
                    }
                    PillButton {
                        visible: dash.clockStatus !== ""
                        anchors.horizontalCenter: parent.horizontalCenter
                        height: 24
                        flat: !Clocks.ringing
                        active: Clocks.ringing
                        text: dash.clockStatus
                        textSize: Theme.textSmall
                        onClicked: {
                            if (Clocks.ringing)
                                Clocks.stop();
                            else
                                ShellState.openClock(Clocks.timerOn ? 0 : Clocks.swStart > 0 ? 2 : dash.clockStatus.startsWith("Reminder") ? 3 : 1);
                        }
                    }
                }
            }

            // --- the calendar ---
            Rectangle {
                width: dash.cardsWidth - dash.clockWidth - dash.sideWidth
                height: page.height
                Behavior on width { NumberAnimation { duration: Theme.msNormal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveSmooth } }
                radius: Theme.radiusL
                color: Theme.card

                MonthGrid {
                    id: cal
                    anchors.fill: parent
                    anchors.margins: Theme.spaceM
                    today: clock.date
                    selected: dash.pickedDay
                    marked: Clocks.reminderDays
                    // Again on the chosen day lets it go.
                    onPicked: day => dash.pickedDay = dash.pickedDay === day ? 0 : day
                    Connections {
                        target: dash
                        function onClosed() { cal.monthOffset = 0; }
                    }
                }
            }

            // --- what's playing ---
            NowPlaying {
                visible: !dash.pickedDay
                width: dash.sideWidth
                height: page.height
                Behavior on width { NumberAnimation { duration: Theme.msNormal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveSmooth } }
                live: dash.isOpen && visible
            }

            // --- the chosen day ---
            Rectangle {
                id: dayCard
                visible: dash.pickedDay > 0
                width: dash.sideWidth
                height: page.height
                radius: Theme.radiusL
                color: Theme.card

                readonly property var list: {
                    const key = new Date(dash.pickedDay).toDateString();
                    return Clocks.reminders.filter(r => new Date(r.due).toDateString() === key);
                }
                readonly property bool past: dash.pickedDay < new Date(clock.date).setHours(0, 0, 0, 0)

                StyledText {
                    id: dayTitle
                    x: Theme.spaceM
                    y: Theme.spaceM
                    width: parent.width - 2 * Theme.spaceM - 24
                    height: 24
                    text: Qt.formatDate(new Date(dash.pickedDay), "dddd d MMMM")
                    font.family: Theme.titleFamily
                    font.weight: Font.DemiBold
                }
                PillButton {
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.spaceM
                    anchors.verticalCenter: dayTitle.verticalCenter
                    height: 24
                    flat: true
                    icon: "window-close-symbolic"
                    iconSize: 12
                    onClicked: dash.pickedDay = 0
                }
                ListView {
                    id: dayList
                    anchors.top: dayTitle.bottom
                    anchors.topMargin: Theme.spaceS
                    anchors.bottom: addForDay.top
                    anchors.bottomMargin: Theme.spaceS
                    x: Theme.spaceM
                    width: parent.width - 2 * Theme.spaceM
                    clip: true
                    spacing: Theme.spaceXs
                    boundsBehavior: Flickable.StopAtBounds
                    model: dayCard.list
                    delegate: ListRow {
                        required property var modelData
                        width: dayList.width
                        color: Theme.control
                        title: modelData.text
                        subtitle: Clocks.timeText(new Date(modelData.due).getHours(), new Date(modelData.due).getMinutes()) + (modelData.done ? "  ·  done" : "")
                        onClicked: ShellState.openReminders(dash.pickedDay, modelData.id)
                    }
                }
                StyledText {
                    anchors.centerIn: dayList
                    visible: dayCard.list.length === 0
                    text: "No reminders"
                    color: Theme.dim
                    font.pixelSize: Theme.textSmall
                }
                PillButton {
                    id: addForDay
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Theme.spaceM
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: dayCard.past ? "A day gone by" : "Add reminder"
                    icon: "list-add-symbolic"
                    interactive: !dayCard.past
                    onClicked: ShellState.openReminders(dash.pickedDay, 0)
                }
            }
        }
        Performance {
            id: perf
            anchors.fill: parent
            opacity: dash.tab === 1 ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.msNormal } }
        }
        Processes {
            anchors.fill: parent
            opacity: dash.tab === 2 ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.msNormal } }
            live: dash.isOpen && dash.tab === 2
        }
    }
}
