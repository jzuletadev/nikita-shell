// ~/nikita-shell/dotfiles/quickshell/clock/StopwatchTab.qml
import QtQuick
import qs.common
import qs.services
import "../common/ClockMath.js" as ClockMath

Item {
    id: tab

    property real now: Date.now()
    Timer {
        running: tab.visible && Clocks.swStart > 0
        interval: 100
        repeat: true
        triggeredOnStart: true
        onTriggered: tab.now = Date.now()
    }

    Column {
        id: top
        width: parent.width
        spacing: Theme.spaceXl

        StyledText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: ClockMath.span(Clocks.stopwatchTime(tab.now), true, false)
            color: Clocks.swStart > 0 ? Theme.fg : Theme.muted
            font.family: Theme.clockFamily
            font.pixelSize: 80
            font.features: { "tnum": 1 }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.spaceS
            PillButton {
                text: Clocks.swStart > 0 ? "Pause" : Clocks.swOn ? "Resume" : "Start"
                icon: Clocks.swStart > 0 ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                onClicked: {
                    Clocks.toggleStopwatch();
                    tab.now = Date.now();
                }
            }
            PillButton {
                text: "Lap"
                icon: "list-add-symbolic"
                interactive: Clocks.swStart > 0
                onClicked: Clocks.lap()
            }
            PillButton {
                text: "Reset"
                icon: "view-refresh-symbolic"
                interactive: Clocks.swOn
                danger: true
                onClicked: Clocks.resetStopwatch()
            }
        }
    }

    ListView {
        id: list
        anchors.top: top.bottom
        anchors.topMargin: Theme.spaceL
        anchors.bottom: parent.bottom
        width: Math.min(parent.width, 560)
        anchors.horizontalCenter: parent.horizontalCenter
        clip: true
        spacing: Theme.spaceXs
        boundsBehavior: Flickable.StopAtBounds
        model: Clocks.laps

        delegate: ListRow {
            id: lapRow
            required property real modelData
            required property int index
            width: list.width
            title: "Lap " + (Clocks.laps.length - index)
            // On the right: the lap's own time, and the total when it was taken.
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: "+" + ClockMath.span(lapRow.modelData - (Clocks.laps[lapRow.index + 1] ?? 0), true, false) + "    " + ClockMath.span(lapRow.modelData, true, false)
                font.features: { "tnum": 1 }
            }
        }
    }
}
