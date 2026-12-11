// ~/nikita-shell/dotfiles/quickshell/surfaces/Processes.qml
// The dashboard's third tab: your programs that use the most CPU or memory
// (scripts/processes.py, run only while `live`), under the whole computer's use,
// to weigh each one against. What the session stands on isn't listed (the script
// leaves it out). Closing takes a second click; one that stays open can then be
// forced.
//
// "At startup" lists what starts by itself and is yours to decide (scripts/startup.py:
// apps that open when you log in, services of apps you installed), each with a
// switch: on runs it now and with the system, off stops it and keeps it from
// starting. What the computer stands on isn't there.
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
    property var system: null            // {cpu, cores, memUsed, memTotal}
    property string pane: "running"      // running | startup
    property var startup: null           // startup.py's items; null while reading
    property string switching: ""        // the id being turned on or off

    function readStartup() {
        if (!startupProc.running)
            startupProc.running = true;
    }
    function setStartup(item) {
        if (switching !== "")
            return;
        switching = item.id;
        Commands.run([Paths.script("startup.py"), "set", item.id, item.enabled ? "off" : "on"],
            (item.enabled ? "Turning off " : "Turning on ") + item.name, () => {
                view.switching = "";
                view.readStartup();
            });
    }
    onPaneChanged: if (pane === "startup") readStartup()
    // The list's columns, shared by the rows and their header.
    readonly property int cpuWidth: 56
    readonly property int memWidth: 72
    readonly property int closeWidth: 104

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
        system = null;
        confirming = "";
        if (pane === "startup")
            readStartup();
        asked = {};
    }

    Process {
        id: startupProc
        command: [Paths.script("startup.py"), "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    view.startup = JSON.parse(text).items;
                } catch (e) {
                    view.startup = [];
                    Commands.report("Reading the startup apps", String(e));
                }
            }
        }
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
                    const d = JSON.parse(line);
                    view.system = d.system ?? null;
                    view.take(d.processes);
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

    // ---- the whole computer: two cards, as in Performance, that also choose the order ----
    // The chosen one has its bubble filled (the chosen-option rule); the cookie is
    // what all of the computer uses, yours or not: the list below says who.
    component TotalCard: Rectangle {
        id: card

        property string sortKey: ""
        property int glyph: 0
        property string title: ""
        property string subtitle: ""
        property real value: -1              // 0-100, < 0 not measured yet
        readonly property bool chosen: view.by === sortKey

        radius: Theme.radiusL
        color: area.containsMouse && !chosen ? Theme.cardHover : Theme.card
        Behavior on color { ColorAnimation { duration: Theme.msFast } }

        Rectangle {
            id: bubble
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            width: 34
            height: 34
            radius: width / 2
            color: card.chosen ? Theme.accent : Theme.overlay
            Behavior on color { ColorAnimation { duration: Theme.msFast } }
            Glyph {
                anchors.centerIn: parent
                code: card.glyph
                size: 17
                color: card.chosen ? Theme.accentText : Theme.fg
            }
        }
        Column {
            anchors.left: bubble.right
            anchors.leftMargin: Theme.spaceM
            anchors.right: cookie.left
            anchors.rightMargin: Theme.spaceS
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spaceXxs
            StyledText {
                width: parent.width
                text: card.title
                font.weight: Font.DemiBold
                font.pixelSize: Theme.textLarge
            }
            StyledText {
                width: parent.width
                text: card.subtitle
                color: Theme.muted
                font.pixelSize: Theme.textSmall
            }
        }
        Cookie {
            id: cookie
            anchors.right: parent.right
            anchors.rightMargin: Theme.spaceM
            anchors.verticalCenter: parent.verticalCenter
            size: 46
            value: card.value
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: card.chosen ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: view.by = card.sortKey
            Tip { text: card.chosen ? "Sorted by " + card.title.toLowerCase() : "Sort by " + card.title.toLowerCase() }
        }
    }

    Row {
        id: totals
        x: Theme.spaceL
        width: parent.width - 2 * Theme.spaceL
        spacing: 10
        TotalCard {
            width: (totals.width - totals.spacing) / 2
            height: 72
            sortKey: "cpu"
            glyph: 0xF0EE0
            title: "CPU"
            subtitle: view.system ? view.system.cores + " cores" : "Measuring…"
            value: view.system && view.system.cpu !== null ? view.system.cpu : -1
        }
        TotalCard {
            width: (totals.width - totals.spacing) / 2
            height: 72
            sortKey: "mem"
            glyph: 0xF035B
            title: "Memory"
            subtitle: view.system ? SystemStats.pair(view.system.memUsed, view.system.memTotal) : "Measuring…"
            value: view.system && view.system.memTotal > 0 ? 100 * view.system.memUsed / view.system.memTotal : -1
        }
    }

    // The list's columns: the chosen one is the order.
    Item {
        id: columns
        anchors.top: totals.bottom
        anchors.topMargin: Theme.spaceL
        x: Theme.spaceL
        width: parent.width - 2 * Theme.spaceL
        height: 16
        // What the list shows: what runs now, or what starts by itself.
        Row {
            x: Theme.spaceM
            spacing: Theme.spaceL
            Repeater {
                model: [["running", "Running now"],
                        ["startup", "At startup" + (view.startup ? " · " + view.startup.filter(i => i.enabled).length : "")]]
                StyledText {
                    required property var modelData
                    readonly property bool chosen: view.pane === modelData[0]
                    text: modelData[1]
                    font.pixelSize: Theme.textCaption
                    font.weight: Font.DemiBold
                    color: chosen ? Theme.fg : paneArea.containsMouse ? Theme.muted : Theme.dim
                    Rectangle {
                        visible: parent.chosen
                        anchors.top: parent.bottom
                        anchors.topMargin: 2
                        width: parent.width
                        height: 2
                        radius: 1
                        color: Theme.fg
                    }
                    MouseArea {
                        id: paneArea
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: parent.chosen ? Qt.ArrowCursor : Qt.PointingHandCursor
                        onClicked: view.pane = parent.modelData[0]
                    }
                }
            }
        }
        Row {
            visible: view.pane === "running"
            anchors.right: parent.right
            // As the rows: their right margin, the close button, the gaps.
            anchors.rightMargin: Theme.spaceS + view.closeWidth + Theme.spaceXs
            spacing: Theme.spaceXs
            Repeater {
                model: [["cpu", "CPU", view.cpuWidth], ["mem", "Memory", view.memWidth]]
                StyledText {
                    required property var modelData
                    width: modelData[2]
                    horizontalAlignment: Text.AlignRight
                    text: modelData[1] + (view.by === modelData[0] ? " ↓" : "")
                    font.pixelSize: Theme.textCaption
                    font.weight: Font.DemiBold
                    color: view.by === modelData[0] ? Theme.fg : Theme.dim
                }
            }
        }
    }

    StyledText {
        anchors.centerIn: list
        visible: view.pane === "running" && view.keys.length === 0
        text: view.loaded ? "Nothing of yours is running" : "Measuring…"
        color: Theme.dim
    }
    StyledText {
        anchors.centerIn: list
        visible: view.pane === "startup" && (view.startup === null || view.startup.length === 0)
        horizontalAlignment: Text.AlignHCenter
        text: view.startup === null ? "Reading…" : "Nothing of yours starts by itself"
        color: Theme.dim
    }

    ListView {
        id: list
        anchors.top: columns.bottom
        anchors.topMargin: Theme.spaceS
        anchors.bottom: parent.bottom
        visible: view.pane === "running"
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
            // The app's own icon when one is installed under that name, else its
            // initial in a hexagon (AppIcon).
            appIcon: {
                if (!g)
                    return "";
                const e = DesktopEntries.heuristicLookup(g.name.split(" ")[0]);
                return e && e.icon ? e.icon : g.name.split(" ")[0];
            }
            appInitial: g ? g.name : ""
            Repeater {
                model: [["cpu", view.cpuWidth], ["mem", view.memWidth]]
                StyledText {
                    required property var modelData
                    anchors.verticalCenter: parent.verticalCenter
                    width: modelData[1]
                    horizontalAlignment: Text.AlignRight
                    text: !row.g ? "" : modelData[0] === "cpu" ? row.g.cpu.toFixed(1) + " %" : SystemStats.bytes(row.g.mem)
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.textSmall
                    color: view.by === modelData[0] ? Theme.fg : Theme.dim
                }
            }
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: view.closeWidth
                height: 28
                PillButton {
                    anchors.right: parent.right
                    height: 28
                    visible: row.g !== undefined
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
        // Its own rule (more than fits), for the list on show.
        visible: list.visible && list.visibleArea.heightRatio < 0.999
    }

    // ---- at startup ----
    ListView {
        id: startupList
        anchors.fill: list
        visible: view.pane === "startup"
        clip: true
        spacing: Theme.spaceXs
        boundsBehavior: Flickable.StopAtBounds
        model: view.startup ?? []

        delegate: ListRow {
            id: item
            required property var modelData
            readonly property var it: modelData
            width: startupList.width
            implicitHeight: 48
            appIcon: it.icon || it.name.split(" ")[0].toLowerCase()
            appInitial: it.name
            title: it.name
            subtitle: [
                it.kind === "login" ? "Opens when you log in" : it.kind === "user" ? "Service of your session"
                    : "Service with the computer (asks for your password)",
                it.running ? "running" : "",
                // Docker: off at startup, its socket still starts it on first use.
                it.onDemand ? "starts anyway when used" : ""
            ].filter(x => x !== "").join(" · ")
            ToggleSwitch {
                anchors.verticalCenter: parent.verticalCenter
                checked: item.it.enabled
                opacity: view.switching === "" || view.switching === item.it.id ? 1 : 0.5
                enabled: view.switching === ""
                onToggled: view.setStartup(item.it)
            }
        }
    }
    ScrollHint {
        view: startupList
        // Its own rule (more than fits), for the list on show.
        visible: startupList.visible && startupList.visibleArea.heightRatio < 0.999
    }
}
