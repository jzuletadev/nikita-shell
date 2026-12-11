// ~/nikita-shell/dotfiles/quickshell/clock/AlarmsTab.qml
import QtQuick
import Quickshell.Io
import qs.common
import qs.services
import qs.settings

Item {
    id: tab

    readonly property var week: [[0, "Su"], [1, "Mo"], [2, "Tu"], [3, "We"], [4, "Th"], [5, "Fr"], [6, "Sa"]]
    readonly property var repeats: [
        { label: "Once", value: "once", days: [] },
        { label: "Every day", value: "daily", days: [1, 2, 3, 4, 5, 6, 0] },
        { label: "Weekdays", value: "weekdays", days: [1, 2, 3, 4, 5] },
        { label: "Weekends", value: "weekends", days: [6, 0] },
        { label: "Chosen days", value: "custom" }
    ]
    // The form: a new alarm, or the one being changed (its id).
    property real editing: 0
    property string repeat: "once"
    property var ownDays: []            // for "Chosen days"; 0 = Sunday
    property string sound: "alarm"      // a tone's id or a file
    property string ownFile: ""

    readonly property bool choosing: chooser.running

    function daysText(d) {
        const same = repeats.find(r => r.days && r.days.length === d.length && r.days.every(x => d.indexOf(x) >= 0));
        return same ? same.label : week.filter(w => d.indexOf(w[0]) >= 0).map(w => w[1]).join(" ");
    }
    function listen(s) {
        sound = s;
        Clocks.preview(s);
    }
    function save() {
        const days = repeat === "custom" ? ownDays : repeats.find(r => r.value === repeat).days;
        wrong.visible = repeat === "custom" && days.length === 0;
        if (wrong.visible)
            return;
        Clocks.stopPreview();
        Clocks.saveAlarm(editing, picker.hour, picker.minute, label.text, days, sound);
        if (editing)
            clear();
        else
            label.text = "";
    }
    // Puts `a` in the form to change it.
    function edit(a) {
        editing = a.id;
        picker.hour = a.hour;
        picker.minute = a.minute;
        label.text = a.label;
        const preset = repeats.find(r => r.days && r.days.length === a.days.length && r.days.every(x => a.days.indexOf(x) >= 0));
        repeat = preset ? preset.value : "custom";
        ownDays = preset ? [] : a.days;
        sound = a.sound || "alarm";
        if (sound.startsWith("/"))
            ownFile = sound;
        wrong.visible = false;
        scroller.contentY = 0;
    }
    function clear() {
        Clocks.stopPreview();
        editing = 0;
        picker.hour = 7;
        picker.minute = 30;
        label.text = "";
        repeat = "once";
        ownDays = [];
        sound = "alarm";
        wrong.visible = false;
    }
    onVisibleChanged: if (!visible) Clocks.stopPreview()
    Component.onDestruction: Clocks.stopPreview()

    Process {
        id: chooser
        command: [Paths.script("pick-sound.py")]
        stdout: StdioCollector { id: chosen }
        stderr: StdioCollector { id: chooserError }
        onExited: code => {
            if (code === 0) {
                tab.ownFile = chosen.text.replace(/\n$/, "");
                tab.listen(tab.ownFile);
            } else if (code !== 1) {
                Commands.report("Choosing a sound", Commands.lastLine(chooserError.text) || "pick-sound.py ended with code " + code + ".");
            }
        }
    }

    Flickable {
        id: scroller
        anchors.top: parent.top
        anchors.bottom: note.top
        anchors.bottomMargin: Theme.spaceM
        width: Math.min(parent.width, 560)
        anchors.horizontalCenter: parent.horizontalCenter
        contentHeight: page.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: page
            width: scroller.width
            spacing: Theme.spaceL

            TimePicker {
                id: picker
                anchors.horizontalCenter: parent.horizontalCenter
                hour: 7
                minute: 30
            }

            Section {
                SettingRow {
                    title: "Name"
                    InputField {
                        id: label
                        width: 260
                        color: Theme.control
                        icon: "document-edit-symbolic"
                        placeholder: "Optional"
                        onSubmitted: tab.save()
                    }
                }
                DropdownRow {
                    title: "Repeat"
                    options: tab.repeats
                    current: tab.repeat
                    onPicked: value => {
                        tab.repeat = value;
                        wrong.visible = false;
                    }
                }
                Item {
                    visible: tab.repeat === "custom"
                    width: parent.width
                    height: 48
                    Row {
                        anchors.centerIn: parent
                        spacing: Theme.spaceS
                        Repeater {
                            model: tab.week
                            PillButton {
                                required property var modelData
                                width: 40
                                height: 40
                                text: modelData[1]
                                active: tab.ownDays.indexOf(modelData[0]) >= 0
                                onClicked: {
                                    wrong.visible = false;
                                    tab.ownDays = active ? tab.ownDays.filter(d => d !== modelData[0]) : tab.ownDays.concat([modelData[0]]);
                                }
                            }
                        }
                    }
                }
                DropdownRow {
                    title: "Sound"
                    subtitle: chooser.running ? "Choosing a file…" : ""
                    options: Clocks.tones.map(t => ({ label: t.name, value: t.id }))
                        .concat(tab.ownFile ? [{ label: Clocks.soundName(tab.ownFile), value: tab.ownFile }] : [])
                        .concat([{ label: "Choose a file…", value: "file" }])
                    current: tab.sound
                    onPicked: value => {
                        if (value === "file")
                            chooser.running = true;
                        else
                            tab.listen(value);
                    }
                }
            }

            StyledText {
                id: wrong
                visible: false
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: "Choose at least one day"
                color: Theme.bad
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.spaceS
                PillButton {
                    height: 36
                    text: tab.editing ? "Save changes" : "Add alarm"
                    icon: tab.editing ? "object-select-symbolic" : "list-add-symbolic"
                    active: true
                    onClicked: tab.save()
                }
                PillButton {
                    visible: tab.editing > 0
                    height: 36
                    text: "Cancel"
                    onClicked: tab.clear()
                }
            }

            Column {
                width: parent.width
                spacing: Theme.spaceXs
                Repeater {
                    model: Clocks.alarms
                    ListRow {
                        id: row
                        required property var modelData
                        property bool confirming: false
                        width: parent.width
                        height: 52
                        active: tab.editing === modelData.id
                        onClicked: tab.edit(modelData)
                        icon: "alarm-symbolic"
                        iconColor: modelData.on ? Theme.fg : Theme.dim
                        title: Clocks.timeText(modelData.hour, modelData.minute) + (modelData.label ? "  ·  " + modelData.label : "")
                        subtitle: confirming ? "Click the bin again to remove it" : tab.daysText(modelData.days) + "  ·  " + Clocks.soundName(modelData.sound)

                        ToggleSwitch {
                            anchors.verticalCenter: parent.verticalCenter
                            checked: row.modelData.on
                            onToggled: Clocks.setAlarm(row.modelData.id, !checked)
                        }
                        PillButton {
                            width: row.confirming ? implicitWidth : 30
                            height: 30
                            flat: true
                            danger: true
                            icon: "user-trash-symbolic"
                            iconSize: 13
                            text: row.confirming ? "Remove?" : ""
                            onClicked: {
                                if (!row.confirming) {
                                    row.confirming = true;
                                    return;
                                }
                                if (tab.editing === row.modelData.id)
                                    tab.clear();
                                Clocks.removeAlarm(row.modelData.id);
                            }
                        }
                    }
                }
            }
        }
    }
    ScrollHint { view: scroller }

    StyledText {
        id: note
        anchors.bottom: parent.bottom
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: "Alarms don't wake a sleeping computer: they ring when it wakes up."
        color: Theme.muted
        font.pixelSize: Theme.textSmall
    }
}
