// ~/nikita-shell/dotfiles/quickshell/settings/PrintersPage.qml
// Printers, their queue and the scanner (scripts/printers.sh). Adding and
// configuring a printer is system-config-printer's job.
import QtQuick
import Quickshell.Io
import qs.common
import qs.services

Column {
    id: page
    spacing: Theme.spaceXl

    property var info: null
    property bool settingUp: false
    readonly property bool ready: info !== null && info.installed && info.running

    function refresh() {
        status.running = true;
    }

    Component.onCompleted: refresh()

    Process {
        id: status
        command: [Paths.script("printers.sh"), "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.info = JSON.parse(text);
                } catch (e) {
                    Commands.report("Reading the printers", String(e));
                }
            }
        }
    }

    Section {
        visible: page.info !== null && !page.ready
        note: "Installs CUPS, Avahi (to find printers and scanners on your network) and the apps to manage them, and starts them. It asks for your password."
        SettingRow {
            icon: "printer-symbolic"
            title: "Printing is off"
            subtitle: page.info && page.info.installed ? "The print service isn't running." : "The packages aren't installed."
            PillButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "Set up"
                busy: page.settingUp
                onClicked: {
                    page.settingUp = true;
                    Commands.runAsRoot([Paths.script("printers.sh"), "setup"], "Setting up printing", () => {
                        page.settingUp = false;
                        page.refresh();
                    });
                }
            }
        }
    }

    Section {
        title: "Printers"
        visible: page.ready
        note: "The default is yours: it doesn't change anyone else's."
        Repeater {
            model: page.ready ? page.info.printers : []
            SettingRow {
                id: printer
                required property var modelData
                readonly property bool chosen: modelData.name === page.info.default
                icon: "printer-symbolic"
                title: modelData.name.replace(/_/g, " ")
                subtitle: modelData.state
                PillButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: printer.chosen ? "Default" : "Use by default"
                    active: printer.chosen
                    onClicked: if (!printer.chosen)
                        Commands.run(["lpoptions", "-d", printer.modelData.name], "Choosing the default printer", () => page.refresh())
                }
            }
        }
        SettingRow {
            icon: "list-add-symbolic"
            title: page.ready && page.info.printers.length === 0 ? "No printers yet" : "Add or manage printers"
            subtitle: "Opens the printer settings."
            PillButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "Open"
                onClicked: Commands.launch(["system-config-printer"], "Opening the printer settings")
            }
            PillButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "Refresh"
                busy: status.running
                onClicked: page.refresh()
            }
        }
    }

    Section {
        title: "Queue"
        visible: page.ready && page.info.jobs.length > 0
        Repeater {
            model: page.ready ? page.info.jobs : []
            SettingRow {
                id: job
                required property var modelData
                icon: "document-print-symbolic"
                title: modelData.id
                subtitle: modelData.user + " · " + SystemStats.bytes(modelData.size)
                PillButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Cancel"
                    danger: true
                    onClicked: Commands.run(["cancel", job.modelData.id], "Cancelling " + job.modelData.id, () => page.refresh())
                }
            }
        }
    }

    Section {
        title: "Scanner"
        visible: page.ready
        SettingRow {
            icon: "scanner-symbolic"
            title: "Scan a document"
            subtitle: "USB and network scanners, saved as PDF or image."
            PillButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "Open"
                onClicked: Commands.launch(["simple-scan"], "Opening the scanner")
            }
        }
    }
}
