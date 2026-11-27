#!/usr/bin/env bash
# ~/nikita-shell/tests/snapshots.sh
#
# snapshots.sh against a fake snapper: no btrfs, no root.

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat > "$tmp/snapper" <<'FAKE'
#!/bin/sh
case "$*" in
*"status 3..4") printf '%s\n' '+..... /usr/lib/modules/9.9/a' 'c..... /etc/ld.so.cache' 'c..... /etc/my conf' '-..... /opt/old' ;;
*"status 5..6") ;;
*list*) echo '{"root": [{"number": 0}, {"number": 3, "type": "pre", "pre-number": null, "date": "d", "description": "pacman -S x"}, {"number": 4, "type": "post", "pre-number": 3, "date": "d", "description": "x"}]}' ;;
*) exit 1 ;;
esac
FAKE
chmod +x "$tmp/snapper"
export PATH="$tmp:$PATH"

fail=0
check() { # name, expected, got
    [ "$2" = "$3" ] || { echo "$1: expected $2, got $3"; fail=1; }
}
check changes '{"added": 1, "removed": 1, "changed": 2, "kernel": true, "etc": ["/etc/my conf"]}' "$(scripts/snapshots.sh changes 3 4)"
check nothing '{"added": 0, "removed": 0, "changed": 0, "kernel": false, "etc": []}' "$(scripts/snapshots.sh changes 5 6)"
scripts/snapshots.sh changes 3 '4;id' >/dev/null 2>&1; check "bad number" 2 $?
scripts/snapshots.sh changes 7 8 >/dev/null 2>&1; check "snapper fails" 1 $?
check status "3 None 4 3" "$(scripts/snapshots.sh status | python3 -I -c 'import json,sys; s=json.load(sys.stdin)["snapshots"]; print(s[0]["number"], s[0]["pre"], s[1]["number"], s[1]["pre"])')"
exit $fail
