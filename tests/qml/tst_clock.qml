// ~/nikita-shell/tests/qml/tst_clock.qml
//
// The Clock window's times (dotfiles/quickshell/common/ClockMath.js).
import QtQuick
import QtTest
import "../../dotfiles/quickshell/common/ClockMath.js" as ClockMath

TestCase {
    name: "ClockMath"

    function test_durations() {
        compare(ClockMath.parseDuration("25"), 25 * 60000);
        compare(ClockMath.parseDuration(" 1:30 "), 90000);
        compare(ClockMath.parseDuration("1:02:03"), 3723000);
        for (const bad of ["", "0", "-5", "1:75", "abc", "1:2:3:4", "5m"])
            compare(ClockMath.parseDuration(bad), 0, bad);
    }

    function test_next_alarm() {
        // Friday 2026-11-27, 08:00.
        const from = new Date(2026, 10, 27, 8, 0).getTime();
        compare(ClockMath.nextAlarm(9, 0, [], from), new Date(2026, 10, 27, 9, 0).getTime());
        compare(ClockMath.nextAlarm(8, 0, [], from), new Date(2026, 10, 28, 8, 0).getTime());
        compare(ClockMath.nextAlarm(7, 0, [1, 2], from), new Date(2026, 10, 30, 7, 0).getTime());
        // Only Fridays, already past today: a week later, into December.
        compare(ClockMath.nextAlarm(7, 0, [5], from), new Date(2026, 11, 4, 7, 0).getTime());
    }

    function test_span() {
        compare(ClockMath.span(299001, false, true), "05:00");
        compare(ClockMath.span(299001, false, false), "04:59");
        compare(ClockMath.span(3723456, true, false), "1:02:03.4");
        compare(ClockMath.span(-5, false, true), "00:00");
    }
}
