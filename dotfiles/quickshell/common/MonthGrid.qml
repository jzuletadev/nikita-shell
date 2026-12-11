// ~/nikita-shell/dotfiles/quickshell/common/MonthGrid.qml
//
// A month, Sunday first (dashboard, Clock window). Today is a filled circle, the
// chosen day a ring; a dot marks the days in `marked`.
import QtQuick
import qs.common

Item {
    id: cal

    property date today: new Date()
    property real selected: 0           // the chosen day's midnight (ms); 0 = none
    property var marked: []             // Date.toDateString() of the days with a dot
    property int monthOffset: 0         // months from now; Date handles the year
    signal picked(real day)

    readonly property int monthIndex: today.getFullYear() * 12 + today.getMonth() + monthOffset
    readonly property int year: Math.floor(monthIndex / 12)
    readonly property int month: ((monthIndex % 12) + 12) % 12
    readonly property var days: {
        const first = new Date(year, month, 1);
        const start = first.getDay();                 // Sunday first, as Date counts
        const v = [];
        for (let i = 0; i < 42; i++) {
            const d = new Date(year, month, 1 - start + i);
            v.push({ day: d.getDate(), at: d.getTime(), key: d.toDateString(), inMonth: d.getMonth() === month,
                isToday: d.toDateString() === today.toDateString() });
        }
        // If the last row is entirely next month, drop it.
        return v.slice(0, v[35].inMonth ? 42 : 35);
    }

    Column {
        anchors.fill: parent
        spacing: Theme.spaceXs

        Item {
            width: parent.width
            height: 24
            PillButton {
                anchors.left: parent.left
                height: 24
                flat: true
                icon: "go-previous-symbolic"
                iconSize: 12
                onClicked: cal.monthOffset--
            }
            StyledText {
                anchors.centerIn: parent
                text: Qt.formatDate(new Date(cal.year, cal.month, 1), "MMMM yyyy")
                font.family: Theme.titleFamily
                font.weight: Font.DemiBold
                font.capitalization: Font.Capitalize
                color: cal.monthOffset === 0 ? Theme.fg : Theme.accent
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: cal.monthOffset = 0
                }
            }
            PillButton {
                anchors.right: parent.right
                height: 24
                flat: true
                icon: "go-next-symbolic"
                iconSize: 12
                onClicked: cal.monthOffset++
            }
        }

        Grid {
            id: dayGrid
            width: parent.width
            columns: 7
            readonly property real cell: width / 7
            readonly property real itemHeight: (parent.height - 28 - 4 - 18) / (cal.days.length / 7)

            Repeater {
                model: ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
                StyledText {
                    required property string modelData
                    width: dayGrid.cell
                    height: 18
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    color: Theme.dim
                    font.pixelSize: Theme.textCaption
                    font.weight: Font.DemiBold
                }
            }
            Repeater {
                model: cal.days
                Item {
                    id: cell
                    required property var modelData
                    readonly property bool chosen: modelData.at === cal.selected
                    width: dayGrid.cell
                    height: dayGrid.itemHeight
                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(parent.width, parent.height) - 2
                        height: width
                        radius: width / 2
                        color: cell.modelData.isToday ? Theme.accent : dayArea.containsMouse ? Theme.hoverFill : "transparent"
                        border.width: cell.chosen && !cell.modelData.isToday ? 2 : 0
                        border.color: Theme.accent
                    }
                    StyledText {
                        anchors.centerIn: parent
                        text: cell.modelData.day
                        font.pixelSize: Theme.textSmall
                        font.weight: cell.modelData.isToday ? Font.Bold : Font.Normal
                        color: cell.modelData.isToday ? Theme.accentText : cell.modelData.inMonth ? Theme.fg : Theme.dim
                        opacity: cell.modelData.inMonth ? 1 : 0.6
                    }
                    Rectangle {
                        visible: cal.marked.indexOf(cell.modelData.key) >= 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1
                        width: 4
                        height: 4
                        radius: 2
                        color: cell.modelData.isToday ? Theme.accentText : Theme.accent
                    }
                    MouseArea {
                        id: dayArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: cal.picked(cell.modelData.at)
                    }
                }
            }
        }
    }
}
