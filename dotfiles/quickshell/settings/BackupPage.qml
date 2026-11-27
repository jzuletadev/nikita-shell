// ~/nikita-shell/dotfiles/quickshell/settings/BackupPage.qml
// Room on the disk, and the snapshots around every pacman run (scripts/snapshots.sh):
// what each one changed. Putting one back is left to a terminal.
import QtQuick
import Quickshell.Io
import qs.common
import qs.services

Column {
    id: page
    spacing: Theme.spaceXl

    property var snap: null
    property bool settingUp: false
    property var changes: ({})       // post number -> what `snapshots.sh changes` said
    property int asking: 0           // the post number being compared
    property int from: 0

    readonly property var disk: SystemStats.machine?.disk ?? null
    readonly property bool lowDisk: disk !== null && disk.total - disk.used < disk.total * 0.1
    // Newest first. A pacman run is a pre and a post snapshot: one row, the pre's
    // command and the post's packages.
    readonly property var runs: {
        const all = snap ? snap.snapshots : [];
        return all.filter(s => s.type !== "pre").map(s => {
            const before = all.find(p => p.number === s.pre);
            return {
                number: s.number,
                pre: before ? before.number : 0,
                title: before ? before.description : s.description,
                packages: before ? s.description : "",
                date: s.date
            };
        }).reverse();
    }

    Component.onCompleted: {
        SystemStats.loadMachine();
        status.running = true;
    }

    function compare(run) {
        asking = run.number;
        from = run.pre;
        compareProc.running = true;
    }
    function summary(c) {
        const etc = c.etc.length ? " · /etc: " + c.etc.slice(0, 4).map(p => p.slice(5)).join(", ") + (c.etc.length > 4 ? "…" : "") : "";
        return c.added + " added, " + c.changed + " changed, " + c.removed + " removed" + (c.kernel ? " · touches the kernel" : "") + etc;
    }

    Process {
        id: status
        command: [Paths.script("snapshots.sh"), "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.snap = JSON.parse(text);
                } catch (e) {
                    Commands.report("Reading the snapshots", String(e));
                }
            }
        }
    }
    Process {
        id: compareProc
        command: [Paths.script("snapshots.sh"), "changes", String(page.from), String(page.asking)]
        stdout: StdioCollector {
            id: out
        }
        stderr: StdioCollector {
            id: err
        }
        onExited: code => {
            if (code === 0) {
                const all = Object.assign({}, page.changes);
                all[page.asking] = JSON.parse(out.text);
                page.changes = all;
            } else {
                Commands.report("Comparing the snapshots", Commands.lastLine(err.text) || `snapshots.sh ended with code ${code}.`);
            }
            page.asking = 0;
        }
    }

    Section {
        title: "Disk"
        SettingRow {
            icon: page.lowDisk ? "dialog-warning-symbolic" : "drive-harddisk-symbolic"
            title: !page.disk ? "…" : SystemStats.bytes(page.disk.total - page.disk.used) + " free"
            subtitle: !page.disk ? "" : (page.lowDisk ? "Almost full: updates and snapshots may fail. " : "") + SystemStats.bytes(page.disk.used) + " used of " + SystemStats.bytes(page.disk.total)
        }
    }

    Section {
        title: "Snapshots"
        note: !page.snap ? ""
            : !page.snap.btrfs ? "Snapshots need a btrfs root, which this system doesn't have."
            : !page.snap.configured ? "A way back from a bad update: a snapshot of the system before and after every pacman run, the last 10 kept. Setting it up asks for your password."
            : "Your home folder isn't in them, and neither is /boot. To undo one run: sudo snapper -c root undochange A..B, with its two numbers. If it touches the kernel, /boot keeps the new one: reinstall the linux package before restarting."
        SettingRow {
            visible: page.snap !== null && page.snap.btrfs && (!page.snap.configured || page.runs.length === 0)
            icon: "drive-harddisk-symbolic"
            title: page.snap && page.snap.configured ? "None yet" : "Off"
            subtitle: page.snap && page.snap.configured ? "The next update makes the first ones." : "This system is on btrfs, so it can keep them."
            PillButton {
                visible: page.snap !== null && !page.snap.configured
                anchors.verticalCenter: parent.verticalCenter
                text: "Set up"
                busy: page.settingUp
                onClicked: {
                    page.settingUp = true;
                    Commands.runAsRoot([Paths.script("snapshots.sh"), "setup"], "Setting up snapshots", () => {
                        page.settingUp = false;
                        status.running = true;
                    });
                }
            }
        }
        Repeater {
            model: page.runs
            SettingRow {
                id: row
                required property var modelData
                readonly property var found: page.changes[modelData.number]
                title: modelData.title
                subtitle: (modelData.pre ? "#" + modelData.pre + ".." + modelData.number : "#" + modelData.number) + " · " + modelData.date
                    + (found ? "\n" + page.summary(found) : modelData.packages ? "\n" + modelData.packages : "")
                PillButton {
                    visible: row.modelData.pre > 0 && !row.found
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Changes"
                    busy: page.asking === row.modelData.number
                    interactive: page.asking === 0
                    onClicked: page.compare(row.modelData)
                }
            }
        }
    }
}
