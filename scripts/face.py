#!/usr/bin/env python3
# ~/nikita-shell/scripts/face.py
#
# Your picture, ~/.face: the lock and login screens show it. Settings → Appearance
# runs it.
#
#   face.py choose     ask for an image (the desktop portal's file chooser), then set it
#   face.py set FILE   set FILE: turned upright, cropped to a square, 512 px, PNG
#   face.py remove     no picture: the screens show your initial
#
# Exit 0 done, 1 cancelled, 2 error (the reason on stderr). Then greeter-sync.sh
# copies it for the login screen.
import os
import subprocess
import sys
from pathlib import Path

import gi

gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf  # noqa: E402

import portal  # noqa: E402

FACE = Path.home() / ".face"
SIZE = 512
SYNC = Path(__file__).resolve().parent / "greeter-sync.sh"


def choose():
    return portal.choose("Choose your picture", "Images", [(1, "image/*")], Path.home() / "Pictures")


def set_face(src):
    image = GdkPixbuf.Pixbuf.new_from_file(src).apply_embedded_orientation()
    side = min(image.get_width(), image.get_height())
    square = image.new_subpixbuf((image.get_width() - side) // 2, (image.get_height() - side) // 2, side, side)
    square = square.scale_simple(SIZE, SIZE, GdkPixbuf.InterpType.HYPER)
    tmp = FACE.with_name(".face.new")
    square.savev(str(tmp), "png", [], [])
    tmp.replace(FACE)


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else ""
    try:
        if what == "choose":
            src = choose()
            if not src:
                return 1
            set_face(src)
        elif what == "set" and len(sys.argv) == 3:
            set_face(sys.argv[2])
        elif what == "remove":
            FACE.unlink(missing_ok=True)
        else:
            print("usage: face.py choose | set FILE | remove", file=sys.stderr)
            return 2
    except GLib.Error as e:
        print(f"Couldn't use that image: {e.message}", file=sys.stderr)
        return 2
    subprocess.run([str(SYNC)], check=False)
    return 0


if __name__ == "__main__":
    sys.exit(main())
