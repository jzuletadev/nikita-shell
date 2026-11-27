// ~/nikita-shell/dotfiles/quickshell/common/StyledText.qml
// Text in the desktop's font and color.
import QtQuick
import qs.common

Text {
    color: Theme.fg
    font.family: Theme.fontFamily
    // Manrope is variable and its default is thin: Qt only follows font.weight through the axis.
    font.pixelSize: Theme.textBody
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
    // A binding on font.weight loops (any font change re-runs it), so follow it by hand.
    property int axisWeight: 0
    function followWeight() {
        if (axisWeight === font.weight)
            return;
        axisWeight = font.weight;
        font.variableAxes = { "wght": font.weight };
    }
    onFontChanged: followWeight()
    Component.onCompleted: followWeight()
    Behavior on color { ColorAnimation { duration: Theme.msNormal } }
}
