// ~/nikita-shell/dotfiles/quickshell/settings/PrintersPage.qml
// Printers, their queue and the scanners (scripts/printers.sh). Adding and
// configuring a printer is system-config-printer's job; scanning, Document
// Scanner's (simple-scan). A scanner the network doesn't announce is added here:
// by the printer it is part of, or by its address.
import QtQuick
import Quickshell.Io
import qs.common
import qs.services

Column {
    id: page
    spacing: Theme.spaceXl

    property var info: null
    property var scanners: null          // null while looking
    property bool settingUp: false
    property string adding: ""           // the printer or address being added as a scanner
    readonly property bool ready: info !== null && info.running

    function refresh() {
        status.running = true;
        findScanners();
    }
    function findScanners() {
        if (scanning.running)
            return;
        scanners = null;
        scanning.running = true;
    }
    // A printer already among the scanners: "EPSON-L3250-Series" in "EPSON L3250 Series".
    function scans(printer) {
        const plain = n => n.toLowerCase().replace(/[^a-z0-9]/g, "");
        const name = plain(printer.name).replace(/series$/, "");
        return (scanners ?? []).some(s => plain(s.name).indexOf(name) >= 0);
    }
    function addScanner(what) {
        what = what.trim();
        if (what === "" || adding !== "")
            return;
        adding = what;
        Commands.runAsRoot([Paths.script("printers.sh"), "add-scanner", what], "Adding the scanner", code => {
            adding = "";
            if (code === 0) {
                addressField.text = "";
                findScanners();
            }
        });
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
    Process {
        id: scanning
        command: [Paths.script("printers.sh"), "scanners"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.scanners = JSON.parse(text).scanners;
                } catch (e) {
                    page.scanners = [];
                    Commands.report("Looking for scanners", String(e));
                }
            }
        }
    }

    Section {
        visible: page.info !== null && (!page.info.running || !page.info.installed)
        note: "Installs CUPS, SANE, Avahi (to find printers and scanners on your network) and the apps to manage them, and starts them. It asks for your password."
        SettingRow {
            icon: "printer-symbolic"
            title: page.info && page.info.running ? "Some pieces are missing" : "Printing and scanning are off"
            subtitle: !page.info ? ""
                : !page.info.installed ? "Not installed: " + page.info.missing.join(", ") + "."
                : "The print service isn't running."
            PillButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "Set up"
                busy: page.settingUp
                onClicked: {
                    page.settingUp = true;
                    Commands.runAsRoot([Paths.script("printers.sh"), "setup"], "Setting up printing and scanning", () => {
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
        title: "Scanners"
        visible: page.ready
        note: "USB scanners and the ones your network announces show up by themselves. A printer that also scans is often only found through the printer: add it from there, or by the address on its screen or network settings."

        SettingRow {
            visible: page.scanners === null
            icon: "scanner-symbolic"
            title: "Looking for scanners…"
            subtitle: "USB and on your network: it takes a few seconds."
            Spinner {
                anchors.verticalCenter: parent.verticalCenter
                size: 18
            }
        }
        SettingRow {
            visible: page.scanners !== null && page.scanners.length === 0
            icon: "scanner-symbolic"
            title: "No scanners found"
            subtitle: "Is it on, and on this network? Add it from its printer or by its address below."
            PillButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "Look again"
                onClicked: page.findScanners()
            }
        }
        Repeater {
            model: page.scanners ?? []
            SettingRow {
                id: scanner
                required property var modelData
                icon: "scanner-symbolic"
                title: modelData.name
                subtitle: modelData.device.startsWith("airscan:") ? "On your network" : "Connected to this computer"
                PillButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Scan"
                    // Document Scanner opens on the scanner it is given.
                    onClicked: Commands.launch(["simple-scan", scanner.modelData.device], "Opening the scanner")
                }
            }
        }
        // A printer of yours that may scan, not among the scanners yet.
        Repeater {
            model: page.ready && page.scanners !== null ? page.info.printers.filter(p => !page.scans(p)) : []
            SettingRow {
                id: fromPrinter
                required property var modelData
                icon: "printer-symbolic"
                title: "Scan with " + modelData.name.replace(/_/g, " ")
                subtitle: "If it is a printer and scanner in one: asks it for its scanner."
                PillButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Add scanner"
                    busy: page.adding === fromPrinter.modelData.name
                    onClicked: page.addScanner(fromPrinter.modelData.name)
                }
            }
        }
        SettingRow {
            icon: "network-server-symbolic"
            title: "Add by address"
            subtitle: "The scanner's IP address or name on your network."
            InputField {
                id: addressField
                width: 180
                height: 36
                anchors.verticalCenter: parent.verticalCenter
                icon: "network-server-symbolic"
                placeholder: "192.168.1.20"
                onSubmitted: page.addScanner(text)
            }
            PillButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "Add"
                interactive: addressField.text.trim() !== ""
                busy: page.adding !== "" && page.adding === addressField.text.trim()
                onClicked: page.addScanner(addressField.text)
            }
        }
        SettingRow {
            icon: "document-new-symbolic"
            title: "Scan a document"
            subtitle: "Document Scanner: saves as PDF or image."
            PillButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "Open"
                onClicked: Commands.launch(["simple-scan"], "Opening the scanner")
            }
            PillButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "Look again"
                busy: scanning.running
                onClicked: page.findScanners()
            }
        }
    }
}
