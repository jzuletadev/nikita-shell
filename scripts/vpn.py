#!/usr/bin/env python3
# ~/nikita-shell/scripts/vpn.py
#
# VPNs, as NetworkManager keeps them.
#
#   vpn.py list            JSON: [{"uuid", "name", "type", "active"}]
#   vpn.py import [FILE]   add a WireGuard .conf (asked with the file chooser
#                          without FILE), left disconnected and not connecting by itself
#
# Exit 0 done, 1 cancelled, 2 error (the reason on stderr). Connecting and removing
# are `nmcli connection up|delete uuid UUID`.
import json
import os
import re
import subprocess
import sys
from pathlib import Path

VPN = ("wireguard", "vpn")


def nmcli(*args):
    r = subprocess.run(["nmcli", *args], capture_output=True, text=True, env={**os.environ, "LC_ALL": "C.UTF-8"})
    if r.returncode != 0:
        raise RuntimeError(r.stderr.strip() or f"nmcli ended with code {r.returncode}.")
    return r.stdout


def list_vpns():
    # The name goes last, so a ":" in it stays with it.
    out = nmcli("--escape", "no", "-t", "-f", "UUID,TYPE,ACTIVE,NAME", "connection", "show")
    rows = (line.split(":", 3) for line in out.splitlines())
    return [{"uuid": u, "name": n, "type": t, "active": a == "yes"} for u, t, a, n in rows if t in VPN]


def add(path):
    if path is None:
        import portal
        path = portal.choose("Choose a WireGuard file", "WireGuard", [(0, "*.conf")], Path.home() / "Downloads")
        if not path:
            return 1
    out = nmcli("connection", "import", "type", "wireguard", "file", path)
    found = re.search(r"\(([0-9a-f-]{36})\)", out)
    if not found:
        raise RuntimeError("Added, but nmcli didn't say which: check that it doesn't connect by itself.")
    # NetworkManager connects what it imports, and again at every boot: neither is asked for.
    nmcli("connection", "modify", "uuid", found[1], "connection.autoconnect", "no")
    if any(v["uuid"] == found[1] and v["active"] for v in list_vpns()):
        nmcli("connection", "down", "uuid", found[1])
    return 0


def main():
    what = sys.argv[1:2]
    try:
        if what == ["list"]:
            print(json.dumps(list_vpns()))
            return 0
        if what == ["import"] and len(sys.argv) <= 3:
            return add(sys.argv[2] if len(sys.argv) == 3 else None)
    except Exception as e:
        print(e, file=sys.stderr)
        return 2
    print("usage: vpn.py list | import [FILE]", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
