// ~/nikita-shell/dotfiles/quickshell/clock/RemindersTab.qml
import QtQuick
import Quickshell
import qs.common
import qs.services

Item {
    id: tab

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
        enabled: tab.visible
    }
    readonly property real todayStart: new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate()).getTime()
    // The day the new one is for.
    readonly property real day: ShellState.reminderDay || todayStart

    // Until the user moves it: the next hour for today, 09:00 for another day.
    property bool timeChosen: false
    function suggest() {
        if (timeChosen)
            return;
        const now = new Date();
        const today = day === todayStart;
        picker.hour = today ? Math.min(23, now.getHours() + 1) : 9;
        picker.minute = today && now.getHours() === 23 ? 59 : 0;
    }
    onDayChanged: suggest()
    onVisibleChanged: if (visible) suggest()
    Component.onCompleted: {
        suggest();
        take();
    }

    // The reminder being changed (its id); 0 = a new one.
    property real editing: 0
    function save() {
        let why = "";
        if (what.text.trim() === "")
            why = "Write what to remind you of";
        else if (!Clocks.saveReminder(editing, new Date(day).setHours(picker.hour, picker.minute, 0, 0), what.text))
            why = "That time has already passed";
        wrong.text = why;
        if (why === "")
            clear();
    }
    // Puts `r` in the form to change it, on its month; another day moves it there.
    function edit(r) {
        const d = new Date(r.due);
        editing = r.id;
        timeChosen = true;
        ShellState.reminderDay = new Date(r.due).setHours(0, 0, 0, 0);
        showMonth(r.due);
        scroller.contentY = 0;
        picker.hour = d.getHours();
        picker.minute = d.getMinutes();
        what.text = r.text;
        wrong.text = "";
    }
    function showMonth(ms) {
        const d = new Date(ms);
        grid.monthOffset = (d.getFullYear() - clock.date.getFullYear()) * 12 + d.getMonth() - clock.date.getMonth();
    }
    function clear() {
        editing = 0;
        what.text = "";
        wrong.text = "";
        timeChosen = false;
        suggest();
    }
    // What the dashboard or the launcher asked for, even before this tab existed.
    function take() {
        const ask = ShellState.reminderAsk;
        if (!ask)
            return;
        ShellState.reminderAsk = null;
        const r = Clocks.reminders.find(x => x.id === ask.id);
        if (r) {
            edit(r);
            return;
        }
        if (editing)
            clear();
        showMonth(day);
    }
    Connections {
        target: ShellState
        function onReminderAskChanged() { tab.take(); }
    }

    Flickable {
        id: scroller
        anchors.fill: parent
        anchors.leftMargin: Math.max(0, (parent.width - 640) / 2)
        anchors.rightMargin: anchors.leftMargin
        contentHeight: page.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: page
            width: scroller.width
            spacing: Theme.spaceM

            Grid {
                id: form
                width: parent.width
                columns: width < 500 ? 1 : 2
                spacing: Theme.spaceL
                readonly property real gridWidth: columns === 1 ? width : Math.round((width - spacing) * 0.52)

                // The day on the left (above, tiled narrow); what and at what time beside it.
                MonthGrid {
                    id: grid
                    width: form.gridWidth
                    height: form.columns === 1 ? 224 : entry.height
                    today: clock.date
                    selected: tab.day
                    marked: Clocks.reminderDays
                    onPicked: day => {
                        ShellState.reminderDay = day;
                        wrong.text = "";
                    }
                }
                Rectangle {
                    width: form.columns === 1 ? form.width : form.width - form.spacing - form.gridWidth
                    height: entry.height
                    radius: Theme.radiusL
                    color: Theme.alpha(Theme.fg, 0.045)

                    Column {
                        id: entry
                        x: Theme.spaceM
                        width: parent.width - 2 * Theme.spaceM
                        topPadding: Theme.spaceM
                        bottomPadding: Theme.spaceM
                        spacing: Theme.spaceM

                        StyledText {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: Qt.formatDate(new Date(tab.day), "dddd d MMMM")
                            font.family: Theme.titleFamily
                            font.weight: Font.DemiBold
                        }
                        TimePicker {
                            id: picker
                            anchors.horizontalCenter: parent.horizontalCenter
                            onEdited: {
                                tab.timeChosen = true;
                                wrong.text = "";
                            }
                        }
                        InputField {
                            id: what
                            width: parent.width
                            color: Theme.control
                            icon: "document-edit-symbolic"
                            placeholder: "Remind me to…"
                            onSubmitted: tab.save()
                            onTextChanged: wrong.text = ""
                        }
                        StyledText {
                            id: wrong
                            visible: text !== ""
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            color: Theme.bad
                        }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: Theme.spaceS
                            PillButton {
                                height: 36
                                text: tab.editing ? "Save" : "Add reminder"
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
                    }
                }
            }

            Column {
                width: parent.width
                spacing: Theme.spaceXs
                Repeater {
                    // Pending first, then the ones that have rung.
                    model: Clocks.reminders.filter(r => !r.done).concat(Clocks.reminders.filter(r => r.done))

                    ListRow {
                        id: row
                        required property var modelData
                        property bool confirming: false
                        width: parent.width
                        height: 52
                        icon: modelData.done ? "object-select-symbolic" : "alarm-symbolic"
                        iconColor: modelData.done ? Theme.dim : Theme.fg
                        title: modelData.text
                        subtitle: confirming ? "Click the bin again to remove it"
                            : Qt.formatDateTime(new Date(modelData.due), "ddd d MMM, ") + Clocks.timeText(new Date(modelData.due).getHours(), new Date(modelData.due).getMinutes())
                                + (modelData.done ? "  ·  done" : "")
                        active: tab.editing === modelData.id
                        onClicked: tab.edit(modelData)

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
                                Clocks.removeReminder(row.modelData.id);
                            }
                        }
                    }
                }
            }
            StyledText {
                visible: Clocks.reminders.length === 0
                width: parent.width
                topPadding: Theme.spaceXl
                horizontalAlignment: Text.AlignHCenter
                text: "No reminders"
                color: Theme.dim
            }
        }
    }
    ScrollHint { view: scroller }
}
