#!/usr/bin/env bash
# ~/nikita-shell/tests/processes.sh
#
# processes.py on processes of its own: it only ever signals the ones it started,
# never lists or signals what the session stands on, and reports the whole computer.

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
p=scripts/processes.py
fail=0
check() { # name, expected, got
    [ "$2" = "$3" ] || { echo "$1: expected $2, got $3"; fail=1; }
}
start_of() { python3 -I -c 'import sys; s = open(f"/proc/{sys.argv[1]}/stat").read(); print(s[s.rindex(")") + 2:].split()[19])' "$1"; }

tmp=$(mktemp -d)
trap 'kill -9 $a $b 2>/dev/null; rm -rf "$tmp"' EXIT
cp /usr/bin/sleep "$tmp/nikita-sleeper"
cp /usr/bin/sleep "$tmp/pipewire"            # a protected name
"$tmp/nikita-sleeper" 60 & a=$!
"$tmp/pipewire" 60 & b=$!

line=$(timeout 10 "$p" | head -n 1)
check listed "True False False True" "$(printf '%s' "$line" | python3 -I -c '
import json, sys
d = json.load(sys.stdin)
g = {x["name"]: x for x in d["processes"]}
s = d["system"]
# Only the top of each list is printed: a sleeper may be too small to be in it. The
# protected one (and the shell, the compositor...) never is.
print(all({"key", "name", "cpu", "mem", "pids"} <= set(x) for x in g.values()), len(g) == 0,
      any(n in g for n in ("pipewire", "qs", "Hyprland")),
      0 <= s["cpu"] <= 100 and 0 < s["memUsed"] < s["memTotal"] and s["cores"] > 0)')"

"$p" close "$a:1" ; check "other start time" 0 $?
kill -0 "$a"; check "left alone" 0 $?
"$p" close "$a:x" 2>/dev/null; check "bad target" 1 $?
"$p" close "$b:$(start_of "$b")" 2>/dev/null; check protected 1 $?
kill -0 "$b"; check "protected alive" 0 $?
"$p" close "$a:$(start_of "$a")"; check close 0 $?
wait "$a"; check "ended by SIGTERM" 143 $?
exit $fail
