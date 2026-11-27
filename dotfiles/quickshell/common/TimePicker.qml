// ~/nikita-shell/dotfiles/quickshell/common/TimePicker.qml
//
// A time of day to the minute: hour and minute (and AM/PM on a 12-hour clock).
// `hour` is 0-23 either way. `edited` says the user moved it.
import QtQuick
import qs.common

Row {
    id: picker

    property int hour: 9
    property int minute: 0
    signal edited

    spacing: Theme.spaceS

    Stepper {
        label: "Hour"
        value: Prefs.clock24h ? picker.hour : (picker.hour % 12 || 12)
        from: Prefs.clock24h ? 0 : 1
        to: Prefs.clock24h ? 23 : 12
        onMoved: v => {
            picker.hour = Prefs.clock24h ? v : (v % 12) + (picker.hour >= 12 ? 12 : 0);
            picker.edited();
        }
    }
    Stepper {
        label: "Minute"
        value: picker.minute
        onMoved: v => {
            picker.minute = v;
            picker.edited();
        }
    }
    Stepper {
        visible: !Prefs.clock24h
        label: "AM / PM"
        value: picker.hour >= 12 ? 1 : 0
        to: 1
        names: ["AM", "PM"]
        onMoved: v => {
            picker.hour = (picker.hour % 12) + v * 12;
            picker.edited();
        }
    }
}
