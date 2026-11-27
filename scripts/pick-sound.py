#!/usr/bin/env python3
# ~/nikita-shell/scripts/pick-sound.py
#
# Asks for an alarm's sound with the desktop's file chooser, starting in ~/Music,
# and prints the path. Exit 1: cancelled; 2: no chooser.
import sys
from pathlib import Path

from gi.repository import GLib

import portal

try:
    path = portal.choose("Choose a sound", "Audio", [(1, "audio/*")], Path.home() / "Music")
except GLib.Error as e:
    print(f"Couldn't open the file chooser: {e.message}", file=sys.stderr)
    sys.exit(2)
if not path:
    sys.exit(1)
print(path)
