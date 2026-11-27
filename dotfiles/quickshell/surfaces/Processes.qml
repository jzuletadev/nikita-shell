// ~/nikita-shell/dotfiles/quickshell/surfaces/Processes.qml
// The dashboard's third tab: your programs that use the most CPU or memory
// (scripts/processes.py, run only while `live`). Closing takes a second click; one
// that stays open can then be forced.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services

Item {
    id: view

    property bool live: false
    property string by: "cpu"            // cpu | mem
    property var byKey: ({})
    property var keys: []                // the order shown
    property string confirming: ""       // the key whose close button was pressed once
    property var asked: ({})             // key -> true: told to close, still there
    property bool loaded: false

    // The order stands still under the pointer, so a row doesn't move as you aim.
    function arrange(resort) {
        const sorted = Object.values(byKey).sort((a, b) => b[by] - a[by]).map(g => g.key);
        keys = resort || !hover.hovered || keys.length === 0 ? sorted.slice(0, 15) : keys.filter(k => byKey[k]);
    }
    function take(groups) {
        const map = {};
        for (const g of groups)
            map[g.key] = g;
        byKey = map;
        loaded = true;
        arrange(false);
    }
    function press(g) {
        if (confirming !== g.key) {
            confirming = g.key;
            forget.restart();
            return;
        }
        confirming = "";
        const force = asked[g.key] === true;
        const all = Object.assign({}, asked);
        all[g.key] = true;
        asked = all;
        Commands.run([Paths.script("processes.py"), force ? "force" : "close"].concat(g.pids), "Closing " + g.name);
    }

    onByChanged: arrange(true)
    onLiveChanged: {
        if (!live)
            return;
        loaded = false;
        byKey = {};
        keys = [];
        confirming = "";
        asked = {};
    }

    Timer {
        id: forget
        interval: 3000
        onTriggered: view.confirming = ""
    }
    Process {
        id: proc
        running: view.live
        command: [Paths.script("processes.py")]
        stderr: StdioCollector {
            id: err
        }
        stdout: SplitParser {
            onRead: line => {
                try {
                    view.take(JSON.parse(line).processes);
                } catch (e) {
                    console.warn("processes: can't read a line of processes.py:", e);
                }
            }
        }
        // Ending while still wanted isn't normal. A stop of ours ends with 15.
        onExited: code => {
            if (view.live && code !== 15)
                Commands.report("Listing processes", Commands.lastLine(err.text) || `processes.py ended with code ${code}.`);
        }
    }

    SlideMark {
        host: order
        target: view.by === "cpu" ? byCpu : byMem
    }
    Row {
        id: order
        x: Theme.spaceL
        spacing: Theme.spaceS
        PillButton {
            id: byCpu
            text: "CPU"
            height: 26
            active: view.by === "cpu"
            carried: true
            onClicked: view.by = "cpu"
        }
        PillButton {
            id: byMem
            text: "Memory"
            height: 26
            active: view.by === "mem"
            carried: true
            onClicked: view.by = "mem"
        }
    }

    StyledText {
        anchors.centerIn: list
        visible: view.keys.length === 0
        text: view.loaded ? "Nothing of yours is running" : "Measuring…"
        color: Theme.dim
    }

    ListView {
        id: list
        anchors.top: order.bottom
        anchors.topMargin: Theme.spaceS
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Theme.spaceL
        anchors.rightMargin: Theme.spaceL
        clip: true
        spacing: Theme.spaceXs
        boundsBehavior: Flickable.StopAtBounds
        model: ScriptModel {
            values: view.keys
        }

        HoverHandler {
            id: hover
        }

        delegate: ListRow {
            id: row
            required property string modelData
            readonly property var g: view.byKey[modelData]
            readonly property bool confirm: view.confirming === modelData
            readonly property bool stuck: view.asked[modelData] === true
            width: list.width
            implicitHeight: 40
            title: g ? g.name + (g.pids.length > 1 ? "  ×" + g.pids.length : "") : ""
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: 150
                horizontalAlignment: Text.AlignRight
                text: row.g ? row.g.cpu.toFixed(1) + " %   " + SystemStats.bytes(row.g.mem) : ""
                font.family: Theme.monoFamily
                font.pixelSize: Theme.textSmall
                color: Theme.muted
            }
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: 110
                height: 28
                PillButton {
                    anchors.right: parent.right
                    height: 28
                    visible: row.g !== undefined && !row.g.protected
                    danger: true
                    icon: row.confirm || row.stuck ? "" : "window-close-symbolic"
                    text: row.confirm ? (row.stuck ? "Force now?" : "Close?") : row.stuck ? "Force quit" : ""
                    tip: row.confirm || row.stuck ? "" : "Close"
                    onClicked: view.press(row.g)
                }
            }
        }
    }
    ScrollHint {
        view: list
    }
}
