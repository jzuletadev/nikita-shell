// ~/nikita-shell/dotfiles/quickshell/clock/TimerTab.qml
import QtQuick
import qs.common
import qs.services
import "../common/ClockMath.js" as ClockMath

Item {
    id: tab

    property real now: Date.now()
    Timer {
        running: tab.visible && Clocks.timerEnd > 0
        interval: 200
        repeat: true
        triggeredOnStart: true
        onTriggered: tab.now = Date.now()
    }

    function startCustom() {
        const ms = ClockMath.parseDuration(custom.text);
        wrong.visible = ms === 0;
        if (ms > 0) {
            now = Date.now();
            Clocks.startTimer(ms);
            custom.text = "";
        }
    }

    Column {
        anchors.centerIn: parent
        width: parent.width
        spacing: Theme.spaceXl

        StyledText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: ClockMath.span(Clocks.timerRemaining(tab.now), false, true)
            color: Clocks.timerEnd > 0 ? Theme.fg : Theme.muted
            font.family: Theme.clockFamily
            font.pixelSize: 96
            font.features: { "tnum": 1 }
        }

        Row {
            visible: Clocks.timerOn
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.spaceS
            PillButton {
                text: Clocks.timerEnd > 0 ? "Pause" : "Resume"
                icon: Clocks.timerEnd > 0 ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                onClicked: {
                    tab.now = Date.now();
                    if (Clocks.timerEnd > 0)
                        Clocks.pauseTimer();
                    else
                        Clocks.resumeTimer();
                }
            }
            PillButton {
                text: "Cancel"
                icon: "window-close-symbolic"
                danger: true
                onClicked: Clocks.cancelTimer()
            }
        }

        Row {
            visible: !Clocks.timerOn
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.spaceS
            Repeater {
                model: [5, 10, 25]
                PillButton {
                    required property int modelData
                    text: modelData + " min"
                    onClicked: {
                        tab.now = Date.now();
                        Clocks.startTimer(modelData * 60000);
                    }
                }
            }
        }

        Row {
            visible: !Clocks.timerOn
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.spaceS
            InputField {
                id: custom
                width: 220
                icon: "alarm-symbolic"
                placeholder: "Minutes or m:ss"
                onSubmitted: tab.startCustom()
                onTextChanged: wrong.visible = false
            }
            PillButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "Start"
                icon: "media-playback-start-symbolic"
                onClicked: tab.startCustom()
            }
        }

        StyledText {
            id: wrong
            visible: false
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: "Write minutes (25), m:ss (1:30) or h:mm:ss"
            color: Theme.bad
        }
    }
}
