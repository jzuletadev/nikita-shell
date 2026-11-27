#!/usr/bin/env bash
# ~/nikita-shell/scripts/printers.sh
#
# Printing (CUPS) and finding printers and scanners on the network (Avahi).
#
#   printers.sh status      JSON, no root: {"installed", "running", "default",
#                           "printers": [{"name", "state"}],
#                           "jobs": [{"id", "user", "size"}]}
#   printers.sh setup       root: install the packages, start CUPS and Avahi, and
#                           let .local names resolve (/etc/nsswitch.conf, the old
#                           one kept beside it as .nikita-bak)
#   printers.sh nsswitch    root: only that last step
#
# NSSWITCH points the last step at another file (tests/printers.sh).

set -uo pipefail

PACKAGES=(cups cups-pk-helper avahi nss-mdns sane-airscan simple-scan system-config-printer)
NSSWITCH_FILE="${NSSWITCH:-/etc/nsswitch.conf}"

need_root() {
    [ -n "${NSSWITCH:-}" ] || [ "$(id -u)" = 0 ] || { echo "printers.sh $1 needs root: sudo $0 $*" >&2; exit 1; }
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

case "${1:-status}" in
status)
    installed=false; running=false
    pacman -Q "${PACKAGES[@]}" >/dev/null 2>&1 && installed=true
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
installed, running, default, names, states, jobs = sys.argv[1:]
said = {}
for line in states.splitlines():
    m = re.match(r"printer (\S+) (?:is )?(.*?)\.? +(?:enabled|disabled) since", line)
    if m:
        said[m[1]] = m[2]
print(json.dumps({
    "installed": installed == "true", "running": running == "true", "default": default,
    "printers": [{"name": n, "state": said.get(n, "found on the network")} for n in names.split()],
    "jobs": [{"id": f[0], "user": f[1], "size": int(f[2])} for f in (l.split() for l in jobs.splitlines()) if len(f) > 2 and f[2].isdigit()]}))
' "$installed" "$running" "$default" "$names" "$states" "$jobs"
    ;;
setup)
    need_root "$@"
    pacman -S --needed --noconfirm "${PACKAGES[@]}" || exit 1
    systemctl enable --now cups.socket avahi-daemon.service || exit 1
    nsswitch || exit 1
    echo "Printing is on: add a printer from Settings → Printers."
    ;;
nsswitch)
    need_root "$@"
    nsswitch
    ;;
*)
    echo "usage: printers.sh status | setup | nsswitch" >&2
    exit 2
    ;;
esac
