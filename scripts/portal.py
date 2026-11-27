# ~/nikita-shell/scripts/portal.py
#
# The desktop portal's file chooser, for the scripts that need a file (face.py,
# vpn.py).
import os
from pathlib import Path
from urllib.parse import unquote, urlparse

from gi.repository import Gio, GLib


def choose(title, label, patterns, folder):
    """A path, or None if cancelled. `patterns`: (0, glob) or (1, mime type) pairs.
    The answer comes as a Response signal on a request object."""
    bus = Gio.bus_get_sync(Gio.BusType.SESSION)
    token = f"nikita_{os.getpid()}"
    sender = bus.get_unique_name()[1:].replace(".", "_")
    request = f"/org/freedesktop/portal/desktop/request/{sender}/{token}"
    loop = GLib.MainLoop()
    picked = []

    def on_response(_conn, _sender, _path, _iface, _signal, params):
        code, results = params.unpack()
        if code == 0:
            picked.extend(results.get("uris", []))
        loop.quit()

    # Subscribed before asking, or a fast answer could be missed.
    bus.signal_subscribe("org.freedesktop.portal.Desktop", "org.freedesktop.portal.Request", "Response",
                         request, None, Gio.DBusSignalFlags.NONE, on_response)
    options = {
        "handle_token": GLib.Variant("s", token),
        "modal": GLib.Variant("b", True),
        "filters": GLib.Variant("a(sa(us))", [(label, patterns)]),
        "current_folder": GLib.Variant("ay", str(Path(folder)).encode() + b"\0"),
    }
    bus.call_sync("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
                  "org.freedesktop.portal.FileChooser", "OpenFile",
                  GLib.Variant("(ssa{sv})", ("", title, options)),
                  None, Gio.DBusCallFlags.NONE, -1, None)
    loop.run()
    return unquote(urlparse(picked[0]).path) if picked else None
