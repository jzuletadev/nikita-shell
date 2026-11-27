// ~/nikita-shell/dotfiles/quickshell/common/MenuWindow.qml
//
// A window of the shell's own (Settings, Music, Clock): it opens floating in the
// middle (hyprland.lua's rule, by title) and is a menu while floating: the pointer
// and keys stay in it and a click on the bare desktop closes it. A click on another
// window, another window opening or ALT+TAB tiles it instead (`docked`), beside what
// you went to: then it is a window like any other.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.common
import qs.services

FloatingWindow {
    id: menu

    // Opaque: a window you read in. Transparency (Settings → Appearance) is for the panels.
    color: Theme.bg

    // Closed: from inside, by a click on the desktop, or from Hyprland (SUPER + Q).
    signal dismissed
    onVisibleChanged: if (!visible) dismissed()

    // Floating it needs room; tiled it takes what it is given.
    property size floatingMinimum: Qt.size(560, 400)
    property size dockedMinimum: Qt.size(420, 360)
    minimumSize: docked ? dockedMinimum : floatingMinimum

    // ---- where it goes when you go elsewhere ----
    // Not the pointer just leaving it: with follow_mouse, Hyprland calls the window
    // under the pointer the active one even while this holds the keys (measured), so
    // "the active window changed" can't mean "you left". Not while it waits for
    // something it opened elsewhere (`busy`: a file chooser), the password dialog, or
    // "Keep these display settings?". The launcher doesn't move it: it opens over it
    // and gives the keys back.
    property bool busy: false
    readonly property bool waiting: busy || ShellState.authAsking || Monitors.asking
    property bool docked: false
    readonly property string selector: "title:^" + title + "$"
    function dock() {
        if (docked || waiting)
            return;
        docked = true;
        Hyprland.dispatch('hl.dsp.window.float({ action = "unset", window = "' + selector + '" })');
    }
    function lostFocus() {
        if (!waiting && !docked)
            probe.running = true;
    }
    // What is under the pointer: a window (tile beside it) or nothing (close).
    Process {
        id: probe
        command: [Paths.script("pointer-target.py"), menu.title]
        stdout: StdioCollector {
            onStreamFinished: {
                // Docked meanwhile (a window that opened took the grab): stays.
                if (menu.docked || ShellState.launcherScreen !== "" || ShellState.switcherScreen !== "")
                    return;
                // "self": the pointer is over this window, so the grab was lost by
                // itself (windows coming back); take it again.
                if (text.trim() === "self")
                    grab.rearm();
                else if (text.trim() !== "")
                    menu.dock();
                else if (!menu.waiting)
                    menu.dismissed();
            }
        }
    }
    HyprlandFocusGrab {
        id: grab
        windows: [menu]
        property bool off: false
        active: menu.visible && !menu.waiting && !menu.docked && ShellState.launcherScreen === "" && !off
        onCleared: menu.lostFocus()
        function rearm() {
            off = true;
            Qt.callLater(() => off = false);
        }
    }
    Connections {
        target: Hyprland
        // "address,workspace,class,title": this window opening is one too.
        function onRawEvent(ev) {
            if (ev.name !== "openwindow")
                return;
            const f = ev.data.split(",");
            if (!(f[2] === "org.quickshell" && f.slice(3).join(",") === menu.title))
                menu.dock();
        }
    }
    Connections {
        target: ShellState
        function onSwitcherScreenChanged() {
            if (ShellState.switcherScreen !== "")
                menu.dock();
        }
    }
}
