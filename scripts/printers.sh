#!/usr/bin/env bash
# ~/nikita-shell/scripts/printers.sh
#
# Printing (CUPS), scanning (SANE) and finding both on the network (Avahi).
#
#   printers.sh status      JSON, no root: {"installed", "missing", "running", "default",
#                           "printers": [{"name", "state"}],
#                           "jobs": [{"id", "user", "size"}]}
#   printers.sh scanners    JSON, no root, takes a few seconds (it asks the network):
#                           {"scanners": [{"device", "name"}]}
#   printers.sh setup       root: install the packages, start CUPS and Avahi, and
#                           let .local names resolve (/etc/nsswitch.conf, the old
#                           one kept beside it as .nikita-bak)
#   printers.sh add-scanner ADDRESS | PRINTER
#                           root: a network scanner that isn't found by itself, by
#                           its address (192.168.1.20, a name) or by the printer it
#                           is part of (a CUPS printer's name: the same box). It is
#                           asked whether it scans over eSCL, the common network
#                           scanning language, and written into sane-airscan's list.
#   printers.sh nsswitch    root: only the .local step of setup
#
# Scanners: sane-airscan finds network ones by itself (eSCL and WSD) and ipp-usb
# lets it reach USB ones that speak the same; older USB scanners take SANE's own
# drivers. Some models answer none of these (a few Epson): their maker's driver is
# then the way (Epson Scan 2: epsonscan2 in the AUR).
#
# NSSWITCH, AIRSCAN_CONF point those steps at other files (tests/printers.sh).

set -uo pipefail

PACKAGES=(cups cups-pk-helper avahi nss-mdns sane sane-airscan ipp-usb simple-scan system-config-printer)
NSSWITCH_FILE="${NSSWITCH:-/etc/nsswitch.conf}"
AIRSCAN_FILE="${AIRSCAN_CONF:-/etc/sane.d/airscan.conf}"

need_root() {
    [ -n "${NSSWITCH:-}${AIRSCAN_CONF:-}" ] || [ "$(id -u)" = 0 ] || { echo "printers.sh $1 needs root: sudo $0 $*" >&2; exit 1; }
}

# `mdns_minimal` has to come before whatever answers the other names.
nsswitch() {
    local new
    grep -q '^hosts:' "$NSSWITCH_FILE" || { echo "$NSSWITCH_FILE has no hosts: line: add mdns_minimal yourself." >&2; return 1; }
    grep -q '^hosts:.*mdns' "$NSSWITCH_FILE" && return 0
    new=$(awk '/^hosts:/ {
            if (!sub(/ resolve/, " mdns_minimal [NOTFOUND=return] resolve") &&
                !sub(/ dns/, " mdns_minimal [NOTFOUND=return] dns")) $0 = $0 " mdns_minimal"
        } { print }' "$NSSWITCH_FILE") || return 1
    cp "$NSSWITCH_FILE" "$NSSWITCH_FILE.nikita-bak" || return 1
    printf '%s\n' "$new" > "$NSSWITCH_FILE"
}

# The address of a CUPS printer: the host in its URI. A printer added as found on
# the network has a service name there instead ("EPSON%20L3250%20Series._ipps._tcp.local"),
# which Avahi turns into the address it announces.
printer_host() {
    local uri host service type
    uri=$(LC_ALL=C lpstat -v "$1" 2>/dev/null | sed -n 's/^device for [^:]*: //p')
    [ -n "$uri" ] || return 1
    host=$(printf '%s' "$uri" | sed -E 's#^[a-z+]+://([^/]*@)?##; s#/.*##')
    case "$host" in
    *._tcp.local | *._tcp.local.)
        service=$(printf '%b' "$(printf '%s' "${host%%._*}" | sed 's/%/\\x/g')")
        type=$(printf '%s' "$host" | grep -oE '_[a-z-]+\._tcp')
        # -p writes names with \DDD escapes (a space is \032).
        timeout 8 avahi-browse -rpt "$type" 2>/dev/null |
            awk -F';' -v s="$service" '
                function plain(n,   out, i) {
                    out = ""
                    for (i = 1; i <= length(n); i++)
                        if (substr(n, i, 1) == "\\" && substr(n, i + 1, 3) ~ /^[0-9][0-9][0-9]$/) {
                            out = out sprintf("%c", substr(n, i + 1, 3) + 0); i += 3
                        } else if (substr(n, i, 1) == "\\") {
                            out = out substr(n, i + 1, 1); i++
                        } else out = out substr(n, i, 1)
                    return out
                }
                $1 == "=" && $3 == "IPv4" && plain($4) == s { print $8; exit }'
        ;;
    *) printf '%s\n' "${host%%:*}" ;;
    esac
}

# An eSCL scanner at this address: prints "URL<TAB>make and model", or fails.
escl() {
    local url caps
    for url in "http://$1/eSCL" "https://$1/eSCL" "http://$1:8080/eSCL" "https://$1:443/eSCL"; do
        caps=$(curl -fsSk --max-time 5 "$url/ScannerCapabilities" 2>/dev/null) || continue
        grep -q 'ScannerCapabilities' <<<"$caps" || continue
        printf '%s\t%s\n' "$url" "$(sed -n 's:.*<pwg\:MakeAndModel>\([^<]*\)</pwg\:MakeAndModel>.*:\1:p' <<<"$caps" | head -n1)"
        return 0
    done
    return 1
}

add_scanner() {
    local what=$1 address found url model name
    if [[ $what =~ ^[A-Za-z0-9.:-]+$ ]] && ! LC_ALL=C lpstat -v "$what" >/dev/null 2>&1; then
        address=$what
    else
        address=$(printer_host "$what") || true
        [ -n "$address" ] || { echo "Couldn't find the address of \"$what\": is it on and on this network?" >&2; return 1; }
        [[ $address =~ ^[A-Za-z0-9.:-]+$ ]] || { echo "\"$what\" has an address this can't use: $address" >&2; return 1; }
    fi
    found=$(escl "$address") || {
        echo "$address doesn't answer as a network scanner (eSCL). Check it is on, on this network, and has scanning; some models need their maker's driver (Epson: epsonscan2, in the AUR)." >&2
        return 1
    }
    url=${found%%$'\t'*}
    model=${found#*$'\t'}
    name=${model:-Scanner at $address}
    name=${name//\"/}
    if grep -qF "= $url" "$AIRSCAN_FILE" 2>/dev/null; then
        echo "$name was already added."
        return 0
    fi
    mkdir -p "$(dirname "$AIRSCAN_FILE")"
    touch "$AIRSCAN_FILE"
    grep -q '^\[devices\]' "$AIRSCAN_FILE" || printf '\n[devices]\n' >> "$AIRSCAN_FILE"
    # Right under [devices]: what follows belongs to the next section.
    awk -v line="\"$name\" = $url, eSCL" '{ print } /^\[devices\]/ && !done { print line; done = 1 }' \
        "$AIRSCAN_FILE" > "$AIRSCAN_FILE.new" && mv "$AIRSCAN_FILE.new" "$AIRSCAN_FILE"
    chmod 644 "$AIRSCAN_FILE"
    echo "Added $name: scan from Settings → Printers & scanners."
}

case "${1:-status}" in
status)
    installed=false; running=false
    missing=$(for p in "${PACKAGES[@]}"; do pacman -Q "$p" >/dev/null 2>&1 || echo "$p"; done)
    [ -z "$missing" ] && installed=true
    { systemctl is-active --quiet cups.socket || systemctl is-active --quiet cups.service; } && running=true
    default=""; names=""; states=""; jobs=""
    if command -v lpstat >/dev/null && [ "$running" = true ]; then
        default=$(LC_ALL=C lpstat -d 2>/dev/null | sed -n 's/^system default destination: //p')
        names=$(LC_ALL=C lpstat -e 2>/dev/null)
        states=$(LC_ALL=C lpstat -p 2>/dev/null)
        jobs=$(LC_ALL=C lpstat -o 2>/dev/null)
    fi
    python3 -I -c '
import json, re, sys
installed, missing, running, default, names, states, jobs = sys.argv[1:]
said = {}
for line in states.splitlines():
    m = re.match(r"printer (\S+) (?:is )?(.*?)\.? +(?:enabled|disabled) since", line)
    if m:
        said[m[1]] = m[2]
print(json.dumps({
    "installed": installed == "true", "missing": missing.split(), "running": running == "true", "default": default,
    "printers": [{"name": n, "state": said.get(n, "found on the network")} for n in names.split()],
    "jobs": [{"id": f[0], "user": f[1], "size": int(f[2])} for f in (l.split() for l in jobs.splitlines()) if len(f) > 2 and f[2].isdigit()]}))
' "$installed" "$missing" "$running" "$default" "$names" "$states" "$jobs"
    ;;
scanners)
    # `scanimage -L`: "device `airscan:e0:EPSON L3250' is a eSCL EPSON L3250 ip=..."
    # Cameras (v4l) are SANE devices too: not scanners.
    list=""
    command -v scanimage >/dev/null && list=$(LC_ALL=C timeout 40 scanimage -L 2>/dev/null)
    python3 -I -c '
import json, re, sys
out = []
for line in sys.argv[1].splitlines():
    m = re.match(r"device `(.+?)'"'"' is an? (.*)", line)
    if m and not m[1].startswith("v4l:"):
        name = re.sub(r"\s+(ip=\S+|virtual device)$", "", m[2])
        out.append({"device": m[1], "name": re.sub(r"^(eSCL|WSD) ", "", name)})
print(json.dumps({"scanners": out}))
' "$list"
    ;;
setup)
    need_root "$@"
    pacman -S --needed --noconfirm "${PACKAGES[@]}" || exit 1
    systemctl enable --now cups.socket avahi-daemon.service || exit 1
    nsswitch || exit 1
    echo "Printing and scanning are on: add a printer from Settings → Printers & scanners."
    ;;
add-scanner)
    [ $# -eq 2 ] && [ -n "$2" ] || { echo "usage: printers.sh add-scanner ADDRESS | PRINTER" >&2; exit 2; }
    need_root "$@"
    add_scanner "$2"
    ;;
nsswitch)
    need_root "$@"
    nsswitch
    ;;
*)
    echo "usage: printers.sh status | scanners | setup | add-scanner ADDRESS | nsswitch" >&2
    exit 2
    ;;
esac
