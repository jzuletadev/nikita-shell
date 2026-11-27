// ~/nikita-shell/dotfiles/quickshell/settings/AccessibilityPage.qml
// Text and pointer size, and high contrast.
import QtQuick
import qs.common
import qs.services

Column {
    id: page
    spacing: Theme.spaceXl

    // The shell's own type scale, and the same factor for GTK apps.
    function setTextScale(v) {
        Prefs.set("textScale", v);
        Commands.run(["gsettings", "set", "org.gnome.desktop.interface", "text-scaling-factor", String(v)], "Changing the text size");
    }

    Section {
        title: "Seeing"
        note: "Apps already open may keep the old pointer size until you reopen them. To stop animations: Appearance → Reduce animations."
        SettingRow {
            icon: "preferences-desktop-font-symbolic"
            title: "Text size"
            subtitle: "In the desktop and in GTK apps."
            Repeater {
                model: [1, 1.1, 1.25]
                PillButton {
                    required property real modelData
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(modelData * 100) + " %"
                    active: Math.abs(Prefs.textScale - modelData) < 0.01
                    onClicked: page.setTextScale(modelData)
                }
            }
        }
        SettingRow {
            icon: "input-mouse-symbolic"
            title: "Pointer size"
            Repeater {
                model: [{ size: 20, name: "Default" }, { size: 28, name: "Large" }, { size: 36, name: "Larger" }]
                PillButton {
                    required property var modelData
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.name
                    active: Prefs.cursorSize === modelData.size
                    onClicked: HyprSettings.setCursorSize(modelData.size)
                }
            }
        }
        SettingRow {
            icon: "preferences-desktop-display-symbolic"
            title: "High contrast"
            subtitle: "Black and white, stronger gray text and edges, solid panels."
            ToggleSwitch {
                anchors.verticalCenter: parent.verticalCenter
                checked: Prefs.highContrast
                onToggled: Prefs.set("highContrast", !checked)
            }
        }
    }
}
