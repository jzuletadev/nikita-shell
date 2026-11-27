// ~/nikita-shell/dotfiles/quickshell/common/Stepper.qml
//
// A number picked with the arrows or the mouse wheel, wrapping around (date and time).
import QtQuick
import qs.common

Column {
    id: st

    property string label: ""
    property int value: 0
    property int from: 0
    property int to: 59
    property int digits: 2
    property var names: []              // words instead of numbers (AM/PM)
    property bool live: true
    signal moved(int v)

    function step(d) {
        const span = to - from + 1;
        moved(from + ((value - from + d) % span + span) % span);
    }

    width: 76
    spacing: Theme.spaceXs

    PillButton {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 44
        height: 28
        flat: true
        icon: "pan-up-symbolic"
        iconSize: 14
        interactive: st.live
        onClicked: st.step(1)
    }
    Rectangle {
        width: parent.width
        height: 50
        radius: Theme.radiusM
        color: Theme.alpha(Theme.fg, 0.05)
        StyledText {
            anchors.centerIn: parent
            text: st.names.length > 0 ? st.names[st.value - st.from] : String(st.value).padStart(st.digits, "0")
            font.pixelSize: st.names.length > 0 ? 20 : 24
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
            color: st.live ? Theme.fg : Theme.dim
        }
        // One step per notch; a touchpad's small moves add up to one.
        WheelHandler {
            property int turned: 0
            enabled: st.live
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: ev => {
                turned += ev.angleDelta.y;
                while (Math.abs(turned) >= 120) {
                    const d = Math.sign(turned);
                    turned -= d * 120;
                    st.step(d);
                }
            }
        }
    }
    PillButton {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 44
        height: 28
        flat: true
        icon: "pan-down-symbolic"
        iconSize: 14
        interactive: st.live
        onClicked: st.step(-1)
    }
    StyledText {
        visible: st.label !== ""
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: st.label
        color: Theme.muted
        font.pixelSize: Theme.textSmall
    }
}
