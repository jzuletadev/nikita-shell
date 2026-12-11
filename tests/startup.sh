#!/usr/bin/env bash
# ~/nikita-shell/tests/startup.sh
#
# scripts/startup.py against scratch autostart folders and a fake systemctl and
# pacman: what is listed, what is left out (the system's), and what turning one off
# and on again writes and asks systemd. Nothing of this computer is touched.

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { # name, expected, got
    [ "$2" = "$3" ] || { echo "$1: expected $2, got $3"; fail=1; }
}

mkdir -p "$tmp/bin" "$tmp/xdg" "$tmp/config" "$tmp/state"
export AUTOSTART_DIRS="$tmp/xdg" XDG_CONFIG_HOME="$tmp/config" NIKITA_STATE="$tmp/state" \
    NIKITA_BASE="$tmp/base.txt" XDG_CURRENT_DESKTOP=Hyprland CALLS="$tmp/calls"
printf 'greetd  # the login\nnetworkmanager\n' > "$NIKITA_BASE"

entry() { # file, extra lines
    printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\n%s' "${1%.desktop}" "${1%.desktop}" "${2:-}" > "$tmp/xdg/$1"
}
entry tray.desktop 'Icon=tray-icon\n'
entry gnome-only.desktop 'OnlyShowIn=GNOME;\n'
entry plumbing.desktop 'NoDisplay=true\n'
sed -i 's/\\n/\n/g' "$tmp/xdg/"*.desktop

# Units: the app's daemon (enabled), the desktop's (base.txt), the system's, a
# driver, a template, one installed as a dependency, and the docker pair.
cat > "$tmp/bin/systemctl" <<'FAKE'
#!/bin/sh
echo "$*" >> "$CALLS"
[ "$1" = --user ] && { shift; user=1; }
case "$1" in
list-unit-files)
    [ -n "${user:-}" ] && exit 0
    printf '%s\n' "remote.service enabled enabled" "greetd.service enabled disabled" \
        "systemd-timesyncd.service enabled enabled" "nvidia-suspend.service enabled disabled" \
        "getty@.service enabled enabled" "helper.service enabled disabled" \
        "engine.service enabled disabled" "quiet.service disabled disabled" ;;
is-active) echo active ;;
is-enabled) [ "$2" = engine.socket ] && echo enabled || echo disabled ;;
show) echo "The $4 daemon" ;;
esac
exit 0
FAKE
cat > "$tmp/bin/pacman" <<'FAKE'
#!/bin/sh
case "$1" in
-Qqo) case "$2" in
    */remote.service) echo remote-bin ;; */greetd.service) echo greetd ;;
    */systemd-timesyncd.service) echo systemd ;; */nvidia-suspend.service) echo nvidia-utils ;;
    */getty@.service) echo systemd ;; */helper.service) echo helper-lib ;;
    */engine.service) echo engine ;; */quiet.service) echo quiet ;; *) exit 1 ;;
    esac ;;
-Qqe) case "$2" in helper-lib) exit 1 ;; *) echo "$2" ;; esac ;;
-Ql|-Qql) [ "$2" = remote-bin ] && echo /usr/share/applications/remote.desktop ;;
esac
FAKE
chmod +x "$tmp/bin/"*
# The unit files must exist for their owner to be asked.
units="$tmp/units"
mkdir -p "$units"
p=scripts/startup.py
list() {
    PATH="$tmp/bin:$PATH" python3 -I - "$p" <<'PY'
import importlib.util, json, sys, os
spec = importlib.util.spec_from_file_location("startup", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
m.UNIT_DIRS = {"service": [os.environ["UNITS"]], "user": [os.environ["UNITS"]]}
items = m.login_items() + m.unit_items("user") + m.unit_items("service")
print(" ".join(f'{i["id"]}={"on" if i["enabled"] else "off"}{"+demand" if i["onDemand"] else ""}' for i in items))
PY
}
setp() {
    PATH="$tmp/bin:$PATH" python3 -I - "$p" "$@" <<'PY'
import importlib.util, sys, os
spec = importlib.util.spec_from_file_location("startup", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
m.UNIT_DIRS = {"service": [os.environ["UNITS"]], "user": [os.environ["UNITS"]]}
sys.argv = ["startup.py", "set"] + sys.argv[2:]
m.main()
PY
}
export UNITS="$units"
for u in remote greetd systemd-timesyncd nvidia-suspend getty@ helper engine quiet; do touch "$units/$u.service"; done

check "listed" "login:tray.desktop=on service:engine.service=on+demand service:remote.service=on" "$(list)"

# ---- an app of the session: off writes a file of ours, on removes it
setp login:tray.desktop off; check "login off" 0 $?
check "override hides it" "Hidden=true" "$(grep '^Hidden' "$tmp/config/autostart/tray.desktop")"
check "the package's file is untouched" 0 "$(grep -c Hidden "$tmp/xdg/tray.desktop")"
check "stopped now" 1 "$(grep -c 'stop app-tray@autostart.service' "$CALLS")"
check "listed off" "login:tray.desktop=off" "$(list | cut -d' ' -f1)"
setp login:tray.desktop on; check "login on" 0 $?
check "override gone" no "$([ -e "$tmp/config/autostart/tray.desktop" ] && echo yes || echo no)"

# ---- an app's own file (Steam writes one): only its switch changes
printf '[Desktop Entry]\nType=Application\nName=Game store\nExec=store -silent\nX-GNOME-Autostart-enabled=true\n' \
    > "$tmp/config/autostart/store.desktop"
setp login:store.desktop off
check "own file kept, switched off" "Hidden=true|Exec=store -silent|0" \
    "$(grep -E '^(Hidden|Exec)=' "$tmp/config/autostart/store.desktop" | paste -sd'|')|$(grep -c X-GNOME "$tmp/config/autostart/store.desktop")"
setp login:store.desktop on
check "own file switched back on" "Hidden=false" "$(grep '^Hidden' "$tmp/config/autostart/store.desktop")"

# ---- services: only the user's apps, never the system's
: > "$CALLS"
setp service:remote.service off; check "service off" 0 $?
check "disabled and stopped" 1 "$(grep -c '^disable --now remote.service' "$CALLS")"
check "remembered while off" '["service:remote.service"]' "$(cat "$tmp/state/startup-off.json")"
for u in greetd systemd-timesyncd nvidia-suspend helper; do
    setp "service:$u.service" off 2>/dev/null; check "$u refused" 1 $?
done
setp 'service:x;reboot.service' off 2>/dev/null; check "not a unit name" 1 $?
setp login:gnome-only.desktop off 2>/dev/null; check "another desktop's entry refused" 1 $?
check "nothing of the system was asked" 0 "$(grep -cE 'greetd|timesyncd|nvidia|helper|reboot' "$CALLS")"
setp service:remote.service on
check "enabled again, forgotten" "1 []" "$(grep -c '^enable --now remote.service' "$CALLS") $(cat "$tmp/state/startup-off.json")"
exit $fail
