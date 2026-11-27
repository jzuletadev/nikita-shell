#!/usr/bin/env bash
# ~/nikita-shell/tests/printers.sh
#
# printers.sh against a fake lpstat and a scratch nsswitch.conf: no CUPS, no root.

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { # name, expected, got
    [ "$2" = "$3" ] || { echo "$1: expected $2, got $3"; fail=1; }
}

cat > "$tmp/lpstat" <<'FAKE'
#!/bin/sh
case "$1" in
-d) echo 'system default destination: Office' ;;
-e) printf '%s\n' Office Attic ;;
-p) echo 'printer Office is idle.  enabled since Fri 27 Nov 2026' ;;
-o) echo 'Office-7   ana   2048   Fri 27 Nov 2026' ;;
esac
FAKE
printf '#!/bin/sh\nexit 0\n' > "$tmp/systemctl"
printf '#!/bin/sh\nexit 1\n' > "$tmp/pacman"
chmod +x "$tmp/lpstat" "$tmp/systemctl" "$tmp/pacman"
check status '{"installed": false, "running": true, "default": "Office", "printers": [{"name": "Office", "state": "idle"}, {"name": "Attic", "state": "found on the network"}], "jobs": [{"id": "Office-7", "user": "ana", "size": 2048}]}' \
    "$(PATH="$tmp:$PATH" scripts/printers.sh status)"

hosts() { # line before -> line after running it twice
    printf '# x\n%s\nshells: files\n' "$1" > "$tmp/nss"
    NSSWITCH="$tmp/nss" scripts/printers.sh nsswitch && NSSWITCH="$tmp/nss" scripts/printers.sh nsswitch
    grep '^hosts' "$tmp/nss"
}
check "with resolve" 'hosts: mymachines mdns_minimal [NOTFOUND=return] resolve [!UNAVAIL=return] files dns' \
    "$(hosts 'hosts: mymachines resolve [!UNAVAIL=return] files dns')"
check "dns only" 'hosts: files mdns_minimal [NOTFOUND=return] dns' "$(hosts 'hosts: files dns')"
check "backup is the original" 'hosts: files dns' "$(grep '^hosts' "$tmp/nss.nikita-bak")"
check "rest untouched" '# x|shells: files' "$(grep -v '^hosts' "$tmp/nss" | paste -sd'|')"
echo 'passwd: files' > "$tmp/nss"
NSSWITCH="$tmp/nss" scripts/printers.sh nsswitch 2>/dev/null; check "no hosts line" 1 $?
exit $fail
