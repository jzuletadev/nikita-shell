#!/usr/bin/env python3
# ~/nikita-shell/scripts/processes.py
#
# Your own processes, grouped by program, for the dashboard's Processes tab.
#
#   processes.py                      one JSON line every 2 s: the groups that use the
#                                     most CPU or memory
#   processes.py close PID:START...   ask them to end (SIGTERM)
#   processes.py force PID:START...   end them (SIGKILL)
#
# A group is a process with the descendants that run the same program (a browser and
# its tabs). START is the process's start time: a PID that now belongs to another
# process is left alone. The programs the session stands on are listed but never
# signalled.
import json
import os
import signal
import sys
import time

PROTECTED = {"Hyprland", "start-hyprland", "qs", "quickshell", "systemd", "(sd-pam)", "uwsm", "dbus-broker",
             "dbus-broker-launch", "dbus-daemon", "pipewire", "pipewire-pulse", "wireplumber", "greetd"}
INTERPRETERS = ("python", "bash", "sh", "node", "perl", "ruby")
TOP = 15
HZ = os.sysconf("SC_CLK_TCK")


def read(path):
    try:
        with open(path, "rb") as f:
            return f.read().decode("utf-8", "replace")
    except OSError:
        return ""


def stat(pid):
    """(comm, parent, cpu ticks, start time), or None if it is gone."""
    s = read(f"/proc/{pid}/stat")
    if not s:
        return None
    comm = s[s.index("(") + 1:s.rindex(")")]
    f = s[s.rindex(")") + 2:].split()
    return comm, int(f[1]), int(f[11]) + int(f[12]), int(f[19])


def program(pid, comm):
    """(what it runs, the name to show)."""
    try:
        exe = os.readlink(f"/proc/{pid}/exe").removesuffix(" (deleted)")
    except OSError:
        return comm, comm
    name = os.path.basename(exe)
    if name.startswith(INTERPRETERS):
        # A script is its own program: "python3 server.py", not "python3".
        args = read(f"/proc/{pid}/cmdline").split("\0")[1:]
        script = next((a for a in args if a and not a.startswith("-")), "")
        if script:
            return exe + " " + script, name + " " + os.path.basename(script)
    return exe, name


def protected(comm, name):
    return comm in PROTECTED or name in PROTECTED


def memory(pid):
    """Bytes, shared pages split among their users (PSS)."""
    for line in read(f"/proc/{pid}/smaps_rollup").split("\n"):
        if line.startswith("Pss:"):
            return int(line.split()[1]) * 1024
    return 0


def mine():
    me, out = os.getuid(), {}
    for d in os.listdir("/proc"):
        if not d.isdigit() or int(d) == os.getpid():
            continue
        try:
            if os.stat("/proc/" + d).st_uid != me:
                continue
        except OSError:
            continue
        s = stat(d)
        if s:
            out[int(d)] = s
    return out


def sample(before, secs):
    now = mine()
    progs = {pid: program(pid, s[0]) for pid, s in now.items()}
    groups = {}
    for pid, (comm, parent, ticks, start) in now.items():
        root = pid
        while now[root][1] in now and progs[now[root][1]][0] == progs[root][0]:
            root = now[root][1]
        g = groups.get(root)
        if g is None:
            c, name = now[root][0], progs[root][1]
            g = groups[root] = {"key": f"{root}:{now[root][3]}", "name": name, "cpu": 0.0, "mem": 0,
                                "protected": protected(c, name), "pids": []}
        old = before.get(pid)
        if old and old[3] == start:
            g["cpu"] += 100 * (ticks - old[2]) / HZ / secs / os.cpu_count()
        g["mem"] += memory(pid)
        g["pids"].append(f"{pid}:{start}")
    top = {g["key"]: g for by in ("cpu", "mem") for g in sorted(groups.values(), key=lambda g: -g[by])[:TOP]}
    for g in top.values():
        g["cpu"] = round(g["cpu"], 1)
    return now, list(top.values())


def end(targets, sig):
    failed = []
    for t in targets:
        pid, _, start = t.partition(":")
        if not (pid.isdigit() and start.isdigit()):
            sys.exit("usage: processes.py close|force PID:START...")
        s = stat(pid)
        if not s or s[3] != int(start):
            continue                      # gone already
        if protected(s[0], program(pid, s[0])[1]):
            failed.append(f"{s[0]} keeps the session running")
            continue
        try:
            os.kill(int(pid), sig)
        except ProcessLookupError:
            pass
        except OSError as e:
            failed.append(f"{s[0]}: {e.strerror}")
    if failed:
        sys.exit("; ".join(failed))


def main():
    if len(sys.argv) > 1:
        sig = {"close": signal.SIGTERM, "force": signal.SIGKILL}.get(sys.argv[1])
        if sig is None or len(sys.argv) < 3:
            sys.exit("usage: processes.py close|force PID:START...")
        end(sys.argv[2:], sig)
        return
    before, t = mine(), time.monotonic()
    wait = 1
    while True:
        time.sleep(wait)
        wait = 2
        t_now = time.monotonic()
        before, groups = sample(before, t_now - t)
        t = t_now
        print(json.dumps({"processes": groups}), flush=True)


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        pass
