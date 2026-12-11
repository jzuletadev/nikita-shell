#!/usr/bin/env python3
# ~/nikita-shell/scripts/startup.py
#
# What starts by itself with the computer or with your session, and is yours to
# decide: the dashboard's Processes tab, "At startup".
#
#   startup.py list           JSON: {"items": [{"id", "kind", "name", "detail", "icon",
#                             "enabled", "running", "onDemand"}]}
#   startup.py set ID on|off  start it now and with the system, or stop it and
#                             keep it from starting
#
# Three kinds, and what is listed of each:
#   * login: apps the session opens when you log in (XDG autostart: what Steam's
#     "start with the computer" writes, AnyDesk's tray). uwsm starts them as units
#     (app-<name>@autostart.service). Off is a file of yours in ~/.config/autostart
#     with Hidden=true, as the standard says: no root, and the package's own file is
#     left alone. Entries for other desktops, or marked as plumbing (NoDisplay), stay
#     out.
#   * service: system services (root) of a package you installed yourself (AnyDesk's
#     daemon, Docker). Not the desktop's own (packages/base.txt), nor what the
#     computer stands on: drivers, the network, firewalls, the login, disks. systemctl
#     asks for your password itself (polkit: the desktop's dialog).
#   * user: services of your session from such a package (Syncthing...).
# A service that was on and is turned off here is remembered, so it stays listed
# to be turned on again.
#
# AUTOSTART_DIRS (":"-separated, the system's), XDG_CONFIG_HOME, NIKITA_STATE and
# NIKITA_BASE point it at scratch folders (tests/startup.sh, with a fake systemctl
# and pacman).
import configparser
import json
import os
import re
import subprocess
import sys

HOME = os.path.expanduser("~")
CONFIG = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
USER_AUTOSTART = os.path.join(CONFIG, "autostart")
SYSTEM_AUTOSTART = os.environ.get("AUTOSTART_DIRS", "/etc/xdg/autostart").split(":")
STATE = os.environ.get("NIKITA_STATE") or os.path.join(HOME, ".local/state/nikita-shell")
REMEMBERED = os.path.join(STATE, "startup-off.json")
BASE = os.environ.get("NIKITA_BASE") or os.path.join(HOME, "nikita-shell/packages/base.txt")
DESKTOPS = (os.environ.get("XDG_CURRENT_DESKTOP") or "Hyprland").split(":")
MARK = "X-Nikita-Override"           # a file of ours: removed when turned back on

# Packages whose services the computer stands on, wherever they came from.
SYSTEM_PACKAGES = {
    "systemd", "dbus", "dbus-broker", "polkit", "sudo", "openssh-askpass",
    "networkmanager", "iwd", "wpa_supplicant", "dhcpcd", "systemd-resolvconf", "openresolv",
    "ufw", "firewalld", "nftables", "iptables", "iptables-nft",
    "greetd", "sddm", "gdm", "lightdm", "ly",
    "snapper", "btrfs-progs", "lvm2", "cryptsetup", "mdadm", "smartmontools", "udisks2",
    "tlp", "thermald", "power-profiles-daemon", "auto-cpufreq", "acpid",
    "bluez", "pipewire", "wireplumber", "pulseaudio",
}
UNIT_DIRS = {"service": ["/etc/systemd/system", "/usr/lib/systemd/system"],
             "user": [os.path.join(CONFIG, "systemd/user"), "/etc/systemd/user", "/usr/lib/systemd/user"]}


def run(*argv):
    try:
        return subprocess.run(argv, capture_output=True, text=True).stdout
    except OSError:
        return ""


def systemctl(kind, *args):
    return run("systemctl", *(["--user"] if kind != "service" else []), *args)


def base_packages():
    try:
        with open(BASE) as f:
            return {w for line in f for w in line.split("#")[0].split()}
    except OSError:
        return set()


def remembered():
    try:
        with open(REMEMBERED) as f:
            return set(json.load(f))
    except (OSError, ValueError):
        return set()


def remember(ids):
    os.makedirs(STATE, exist_ok=True)
    with open(REMEMBERED + ".new", "w") as f:
        json.dump(sorted(ids), f)
    os.replace(REMEMBERED + ".new", REMEMBERED)


def read_entry(path):
    p = configparser.ConfigParser(interpolation=None, strict=False)
    p.optionxform = str
    try:
        p.read(path, encoding="utf-8")
        return dict(p["Desktop Entry"])
    except (configparser.Error, KeyError, UnicodeDecodeError):
        return None


def listed(values):
    return [v for v in (values or "").split(";") if v]


def autostart_unit(name):
    """uwsm's unit for an autostart file: app-<escaped name>@autostart.service."""
    escaped = run("systemd-escape", "--", name[:-len(".desktop")]).strip()
    return f"app-{escaped}@autostart.service" if escaped else ""


# ---- login: XDG autostart ----
def login_items():
    files = {}
    for d in reversed(SYSTEM_AUTOSTART):
        for n in sorted(os.listdir(d)) if os.path.isdir(d) else []:
            if n.endswith(".desktop"):
                files[n] = os.path.join(d, n)
    mine = set()
    if os.path.isdir(USER_AUTOSTART):
        for n in os.listdir(USER_AUTOSTART):
            if n.endswith(".desktop"):
                mine.add(n)
                files.setdefault(n, os.path.join(USER_AUTOSTART, n))
    out = []
    for n, path in sorted(files.items()):
        system = read_entry(path) or {}
        user = read_entry(os.path.join(USER_AUTOSTART, n)) if n in mine else None
        e = dict(system, **(user or {}))
        if not e.get("Exec") and not system.get("Exec"):
            continue
        if e.get("NoDisplay") == "true" or e.get("X-systemd-skip") == "true":
            continue
        only, never = listed(e.get("OnlyShowIn")), listed(e.get("NotShowIn"))
        if (only and not set(only) & set(DESKTOPS)) or set(never) & set(DESKTOPS):
            continue
        enabled = e.get("Hidden") != "true" and e.get("X-GNOME-Autostart-enabled") != "false"
        unit = autostart_unit(n)
        out.append({"id": "login:" + n, "kind": "login", "name": e.get("Name") or n[:-8],
                    "detail": e.get("Comment") or "", "icon": e.get("Icon") or "",
                    "enabled": enabled, "onDemand": False,
                    "running": bool(unit) and systemctl("login", "is-active", unit).strip() == "active"})
    return out


def set_login(name, on):
    if not re.fullmatch(r"[\w.@+-]+\.desktop", name):
        sys.exit(f"not an autostart entry: {name}")
    if not any(i["id"] == "login:" + name for i in login_items()):
        sys.exit(f"{name} isn't one of the apps that start with your session")
    path = os.path.join(USER_AUTOSTART, name)
    user = read_entry(path) if os.path.exists(path) else None
    if on and user is not None and user.get(MARK) == "true":
        os.remove(path)                                   # ours: the package's own file speaks again
    elif user is not None:
        # A file of the app's own (Steam writes one): only its switch changes.
        with open(path, encoding="utf-8") as f:
            text = f.read()
        lines = [l for l in text.split("\n") if not re.match(r"(Hidden|X-GNOME-Autostart-enabled)\s*=", l)]
        at = next((i for i, l in enumerate(lines) if l.strip() == "[Desktop Entry]"), 0)
        lines.insert(at + 1, "Hidden=" + ("false" if on else "true"))
        with open(path + ".new", "w", encoding="utf-8") as f:
            f.write("\n".join(lines))
        os.replace(path + ".new", path)
    elif not on:
        os.makedirs(USER_AUTOSTART, exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            f.write(f"# Turned off from the dashboard (nikita-shell): delete this file to undo.\n"
                    f"[Desktop Entry]\nType=Application\nHidden=true\n{MARK}=true\n")
    unit = autostart_unit(name)
    if unit:
        systemctl("login", "daemon-reload")              # the generator reads the change
        systemctl("login", "start" if on else "stop", unit)


# ---- service / user: systemd units of a package you installed ----
def owner(kind, unit):
    for d in UNIT_DIRS[kind]:
        path = os.path.join(d, unit)
        if os.path.exists(path):
            return run("pacman", "-Qqo", path).strip()
    return ""


def explicit(pkg):
    return run("pacman", "-Qqe", pkg).strip() == pkg


def choosable(kind, unit, base):
    if "@" in unit:                                      # templates: started per instance
        return None
    pkg = owner(kind, unit)
    if not pkg or pkg in base or pkg in SYSTEM_PACKAGES or "nvidia" in pkg or not explicit(pkg):
        return None
    return pkg


def package_icon(pkg):
    """The icon of the package's own app (AnyDesk's for anydesk.service)."""
    for path in run("pacman", "-Qql", pkg).split("\n"):
        if path.startswith("/usr/share/applications/") and path.endswith(".desktop"):
            e = read_entry(path)
            if e and e.get("Icon"):
                return e["Icon"], e.get("Name") or ""
    return "", ""


def unit_items(kind):
    base, keep = base_packages(), remembered()
    states = {}
    for line in systemctl(kind, "list-unit-files", "--type=service", "--no-legend", "--no-pager").split("\n"):
        f = line.split()
        if len(f) >= 2:
            states[f[0]] = f[1]
    out = []
    for unit, state in sorted(states.items()):
        id_ = f"{kind}:{unit}"
        if state != "enabled" and id_ not in keep:
            continue
        pkg = choosable(kind, unit, base)
        if not pkg:
            continue
        icon, app = package_icon(pkg)
        desc = systemctl(kind, "show", "-P", "Description", unit).strip()
        socket = unit[:-len(".service")] + ".socket"
        out.append({"id": id_, "kind": kind, "name": app or desc or unit,
                    "detail": desc if app and desc.lower() != app.lower() else "",
                    "icon": icon, "enabled": state == "enabled",
                    "running": systemctl(kind, "is-active", unit).strip() == "active",
                    # Docker: off at startup, its socket still starts it when something asks.
                    "onDemand": systemctl(kind, "is-enabled", socket).strip() == "enabled"})
    return out


def set_unit(kind, unit, on):
    if not re.fullmatch(r"[\w.:+-]+\.service", unit):
        sys.exit(f"not a service: {unit}")
    if not choosable(kind, unit, base_packages()):
        sys.exit(f"{unit} is part of the system: it isn't turned on or off from here")
    args = ["systemctl"] + (["--user"] if kind == "user" else []) + ["enable" if on else "disable", "--now", unit]
    r = subprocess.run(args, capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit((r.stderr.strip().split("\n") or [""])[-1] or f"systemctl ended with code {r.returncode}")
    keep = remembered()
    (keep.discard if on else keep.add)(f"{kind}:{unit}")
    remember(keep)


def main():
    if len(sys.argv) < 2 or sys.argv[1] == "list":
        items = login_items() + unit_items("user") + unit_items("service")
        print(json.dumps({"items": items}))
        return
    if sys.argv[1] == "set" and len(sys.argv) == 4 and sys.argv[3] in ("on", "off"):
        kind, _, what = sys.argv[2].partition(":")
        on = sys.argv[3] == "on"
        if kind == "login":
            set_login(what, on)
        elif kind in ("service", "user"):
            set_unit(kind, what, on)
        else:
            sys.exit(f"unknown kind: {kind}")
        return
    sys.exit("usage: startup.py list | set ID on|off")


if __name__ == "__main__":
    main()
