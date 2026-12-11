#!/usr/bin/env bash
# ~/nikita-shell/tests/printers.sh
#
# printers.sh against fakes (lpstat, scanimage, curl, avahi-browse) and scratch
# nsswitch.conf and airscan.conf: no CUPS, no scanner, no root.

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
-v) case "$2" in
    Office) echo 'device for Office: ipps://EPSON%20L3250%20Series._ipps._tcp.local/' ;;
    Attic) echo 'device for Attic: ipp://10.0.0.9:631/ipp/print' ;;
    *) echo "lpstat: Invalid destination name in list \"$2\"." >&2; exit 1 ;;
    esac ;;
esac
FAKE
cat > "$tmp/scanimage" <<'FAKE'
#!/bin/sh
echo "device \`v4l:/dev/video0' is a Noname Integrated_Webcam_HD virtual device"
echo "device \`airscan:e0:EPSON L3250 Series' is a eSCL EPSON L3250 Series ip=10.0.0.7"
echo "device \`epson2:libusb:001:004' is a Epson GT-1500 flatbed scanner"
FAKE
# A scanner answers eSCL at 10.0.0.7 only (over http), and Avahi knows the printer's name.
cat > "$tmp/curl" <<'FAKE'
#!/bin/sh
for a; do url=$a; done
case "$url" in
http://10.0.0.7/eSCL/ScannerCapabilities)
    echo '<scan:ScannerCapabilities><pwg:MakeAndModel>EPSON L3250 Series</pwg:MakeAndModel></scan:ScannerCapabilities>' ;;
*) exit 7 ;;
esac
FAKE
cat > "$tmp/avahi-browse" <<'FAKE'
#!/bin/sh
echo '+;wlan0;IPv4;EPSON\032L3250\032Series;Secure Internet Printer;local'
echo '=;wlan0;IPv6;EPSON\032L3250\032Series;Secure Internet Printer;local;EPSON.local;fe80::1;631;'
echo '=;wlan0;IPv4;EPSON\032L3250\032Series;Secure Internet Printer;local;EPSON.local;10.0.0.7;631;'
FAKE
printf '#!/bin/sh\nexit 0\n' > "$tmp/systemctl"
printf '#!/bin/sh\nexit 1\n' > "$tmp/pacman"
chmod +x "$tmp/lpstat" "$tmp/systemctl" "$tmp/pacman" "$tmp/scanimage" "$tmp/curl" "$tmp/avahi-browse"
check status '{"installed": false, "missing": ["cups", "cups-pk-helper", "avahi", "nss-mdns", "sane", "sane-airscan", "ipp-usb", "simple-scan", "system-config-printer"], "running": true, "default": "Office", "printers": [{"name": "Office", "state": "idle"}, {"name": "Attic", "state": "found on the network"}], "jobs": [{"id": "Office-7", "user": "ana", "size": 2048}]}' \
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
check scanners '{"scanners": [{"device": "airscan:e0:EPSON L3250 Series", "name": "EPSON L3250 Series"}, {"device": "epson2:libusb:001:004", "name": "Epson GT-1500 flatbed scanner"}]}' \
    "$(PATH="$tmp:$PATH" scripts/printers.sh scanners)"

conf="$tmp/airscan.conf"
printf '[devices]\n\n[options]\ndiscovery = enable\n' > "$conf"
add() { PATH="$tmp:$PATH" AIRSCAN_CONF="$conf" scripts/printers.sh add-scanner "$@"; }
add 10.0.0.7 >/dev/null; check "by address" 0 $?
check "written under [devices]" '[devices]|"EPSON L3250 Series" = http://10.0.0.7/eSCL, eSCL||[options]|discovery = enable' "$(paste -sd'|' "$conf")"
add Office >/dev/null; check "by its printer, found through Avahi" 0 $?
check "not twice" 1 "$(grep -c 'EPSON' "$conf")"
add Attic 2>/dev/null; check "a printer that doesn't scan" 1 $?
add 10.0.0.8 2>/dev/null; check "nothing there" 1 $?
add 'x;rm -rf ~' 2>/dev/null; check "not an address nor a printer" 1 $?
rm "$conf"
add 10.0.0.7 >/dev/null; check "no file yet" '[devices]|"EPSON L3250 Series" = http://10.0.0.7/eSCL, eSCL' "$(grep -v '^$' "$conf" | paste -sd'|')"

echo 'passwd: files' > "$tmp/nss"
NSSWITCH="$tmp/nss" scripts/printers.sh nsswitch 2>/dev/null; check "no hosts line" 1 $?
exit $fail
