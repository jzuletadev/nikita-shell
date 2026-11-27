// ~/nikita-shell/dotfiles/quickshell/clock/ClockWindow.qml
//
// The timer, the alarms, the stopwatch and the reminders (services/Clocks holds them).
import QtQuick
import Quickshell
import qs.common
import qs.services

MenuWindow {
    id: win

    title: "Clock"
    floatingMinimum: Qt.size(560, 580)
    dockedMinimum: Qt.size(460, 360)
    busy: alarms.choosing

    Component.onCompleted: {
        const s = Quickshell.screens.find(x => x.name === ShellState.focusedScreen()) ?? Quickshell.screens[0];
        implicitWidth = Math.round(Math.min(640, s.width * 0.5));
        implicitHeight = Math.round(Math.min(640, s.height * 0.75));
    }
    onDismissed: ShellState.clockOpen = false

    Item {
        anchors.fill: parent
        anchors.margins: Theme.spaceL
        focus: true
        Keys.onEscapePressed: ShellState.clockOpen = false

        SlideMark {
            host: tabs
            target: [tabTimer, tabAlarms, tabStopwatch, tabReminders][ShellState.clockTab]
        }
        Row {
            id: tabs
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.spaceS
            PillButton {
                id: tabTimer
                text: "Timer"
                glyph: Glyphs.timer
                active: ShellState.clockTab === 0
                carried: true
                onClicked: ShellState.clockTab = 0
            }
            PillButton {
                id: tabAlarms
                text: "Alarms"
                glyph: Glyphs.alarm
                active: ShellState.clockTab === 1
                carried: true
                onClicked: ShellState.clockTab = 1
            }
            PillButton {
                id: tabStopwatch
                text: "Stopwatch"
                glyph: Glyphs.stopwatch
                active: ShellState.clockTab === 2
                carried: true
                onClicked: ShellState.clockTab = 2
            }
            PillButton {
                id: tabReminders
                text: "Reminders"
                glyph: Glyphs.reminder
                active: ShellState.clockTab === 3
                carried: true
                onClicked: ShellState.clockTab = 3
            }
        }

        PillButton {
            id: stopRinging
            visible: Clocks.ringing
            anchors.top: tabs.bottom
            anchors.topMargin: Theme.spaceM
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Stop the alarm"
            icon: "media-playback-stop-symbolic"
            active: true
            onClicked: Clocks.stop()
        }

        Item {
            anchors.top: stopRinging.visible ? stopRinging.bottom : tabs.bottom
            anchors.topMargin: Theme.spaceL
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom

            TimerTab {
                anchors.fill: parent
                visible: ShellState.clockTab === 0
            }
            AlarmsTab {
                id: alarms
                anchors.fill: parent
                visible: ShellState.clockTab === 1
            }
            StopwatchTab {
                anchors.fill: parent
                visible: ShellState.clockTab === 2
            }
            RemindersTab {
                anchors.fill: parent
                visible: ShellState.clockTab === 3
            }
        }
    }
}
