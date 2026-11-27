// ~/nikita-shell/dotfiles/quickshell/common/Logo.qml
//
// The logo in the theme's color: the hexagon with the rocket cut out of it, or the
// rocket alone (`mark`). Under 32 px it uses the simpler drawings, whose details would
// be mud. They live in assets/brand (scripts/brand-assets.py). `arch` is Arch's own
// outline, drawn from a path.
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.common

Item {
    id: logo

    property int size: 22
    property color color: Theme.accent
    property string mark: "hexagon"     // hexagon | rocket | arch

    implicitWidth: size
    implicitHeight: size

    // Arch's official outline (/usr/share/pixmaps/archlinux-logo.svg), in its 256 px box.
    Shape {
        width: 256
        height: 256
        scale: logo.size / 256
        transformOrigin: Item.TopLeft
        visible: logo.mark === "arch"
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: logo.color
            strokeColor: "transparent"
            fillRule: ShapePath.OddEvenFill
            PathSvg { path: "m127.98 12.07c-10.316 25.309-16.543 41.855-28.031 66.41 7.043 7.4609 15.691 16.156 29.734 25.977-15.098-6.207-25.395-12.445-33.094-18.918-14.703 30.68-37.742 74.391-84.492 158.39 36.746-21.219 65.23-34.293 91.773-39.289-1.1406-4.8945-1.7852-10.195-1.7422-15.734l0.042969-1.1719c0.58203-23.551 12.828-41.645 27.336-40.418 14.508 1.2266 25.781 21.316 25.199 44.867-0.10938 4.4219-0.60938 8.6914-1.4805 12.641 26.258 5.1328 54.438 18.18 90.684 39.105-7.1484-13.156-13.527-25.016-19.621-36.316-9.5938-7.4336-19.605-17.117-40.023-27.594 14.035 3.6406 24.082 7.8516 31.914 12.555-61.941-115.32-66.957-130.66-88.199-180.5z" }
        }
    }

    Image {
        id: art
        anchors.fill: parent
        visible: false
        source: logo.mark === "arch" ? "" : "file://" + Paths.repo + "/assets/brand/" + logo.mark + (logo.size < 32 ? "-small" : "") + ".svg"
        sourceSize: Qt.size(logo.size * 3, logo.size * 3)
        fillMode: Image.PreserveAspectFit
        smooth: true
        layer.enabled: true
    }
    Rectangle {
        id: ink
        anchors.fill: parent
        visible: false
        color: logo.color
        layer.enabled: true
    }
    MultiEffect {
        anchors.fill: parent
        visible: logo.mark !== "arch" && art.status === Image.Ready
        source: ink
        maskEnabled: true
        maskSource: art
        // The ramp goes from (min - spread) to min, both scaled by (1 + spread):
        // 0.5 and 1 make it 0..1, so the logo's alpha (its antialiased edge
        // included) passes through as it is.
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
    }
}
