#!/usr/bin/env bash
# ~/nikita-shell/tests/vpn.sh
#
# vpn.py against a fake nmcli: nothing on this machine's network changes.

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { # name, expected, got
    [ "$2" = "$3" ] || { echo "$1: expected $2, got $3"; fail=1; }
}
id=11111111-2222-3333-4444-555555555555

cat > "$tmp/nmcli" <<FAKE
#!/bin/sh
case "\$*" in
*"connection show") printf '%s\n' 'aaa:802-11-wireless:yes:Home' "$id:wireguard:yes:Work: office" 'bbb:vpn:no:Old' ;;
*import*bad.conf) echo 'Error: failed to import' >&2; exit 1 ;;
*import*) echo "\$*" >> "$tmp/log"; echo "Connection 'wg0' ($id) successfully added." ;;
*) echo "\$*" >> "$tmp/log" ;;
esac
FAKE
chmod +x "$tmp/nmcli"
export PATH="$tmp:$PATH"

check list "[{\"uuid\": \"$id\", \"name\": \"Work: office\", \"type\": \"wireguard\", \"active\": true}, {\"uuid\": \"bbb\", \"name\": \"Old\", \"type\": \"vpn\", \"active\": false}]" "$(scripts/vpn.py list)"
scripts/vpn.py import /x/wg0.conf; check import 0 $?
check "stays off" "connection import type wireguard file /x/wg0.conf|connection modify uuid $id connection.autoconnect no|connection down uuid $id" "$(paste -sd'|' "$tmp/log")"
msg=$(scripts/vpn.py import /x/bad.conf 2>&1); check "bad file" 2 $?
check reason "Error: failed to import" "$msg"
scripts/vpn.py nonsense 2>/dev/null; check usage 2 $?
exit $fail
