// ~/nikita-shell/dotfiles/quickshell/common/ClockMath.js
//
// Reading and writing times for the Clock window (services/Clocks.qml). Pure, so
// tests/qml/tst_clock.qml can run it.
.pragma library

// "25" (minutes), "1:30" (minutes and seconds) or "1:02:03" -> milliseconds, or 0.
function parseDuration(text) {
    const t = text.trim();
    if (!/^\d{1,3}(:[0-5]?\d){0,2}$/.test(t))
        return 0;
    const p = t.split(":").map(Number);
    const s = p.length === 1 ? p[0] * 60 : p.reduce((a, n) => a * 60 + n, 0);
    return s * 1000;
}

// The first time after `from` (ms) that is hour:minute on one of `days` (0 = Sunday,
// as Date.getDay; none = any day). Built from local dates, so a change to or from
// summer time keeps the hour.
function nextAlarm(hour, minute, days, from) {
    const now = new Date(from);
    for (let i = 0; i <= 7; i++) {
        const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() + i, hour, minute);
        if (d.getTime() > from && (days.length === 0 || days.indexOf(d.getDay()) >= 0))
            return d.getTime();
    }
    return 0;
}

function two(n) {
    return String(n).padStart(2, "0");
}

// "04:59", "1:04:59"; with tenths, "04:59.3". A countdown rounds up (`up`), so it
// reads 00:00 only when it is over.
function span(ms, tenths, up) {
    const t = Math.max(0, ms);
    const s = up ? Math.ceil(t / 1000) : Math.floor(t / 1000);
    const h = Math.floor(s / 3600);
    return (h > 0 ? h + ":" : "") + two(Math.floor(s / 60) % 60) + ":" + two(s % 60)
        + (tenths ? "." + Math.floor(t / 100) % 10 : "");
}
