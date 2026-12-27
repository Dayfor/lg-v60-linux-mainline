#!/usr/bin/env python3
"""LG V60 Android-style Fixed Navigation Bar (Wayland layer-shell).

Pins a sleek pure-black 3-button bar (Tasks / Home / Back) to the PHYSICAL
bottom edge of the LG V60 in EVERY screen orientation:
  - Portrait (Rotation: 1 / normal)       -> bottom edge (horizontal)
  - Landscape right (Rotation: 8 / right) -> right edge  (vertical, physical bottom)
  - Landscape left (Rotation: 2 / left)   -> left edge   (vertical, physical bottom)
  - Inverted (Rotation: 4 / inverted)     -> top edge    (horizontal, physical bottom)

Reuses:
  - v60-nav-backd.py (http://127.0.0.1:18923/back?token=...) for Back + haptics
  - Plasma Mobile /Mobile D-Bus API for Home & Tasks Switcher
"""

import os
import signal
import subprocess
import threading
import urllib.parse
import urllib.request

import gi

gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, GLib, Gtk, GtkLayerShell

TOKEN_PATH = "/run/user/1000/v60-nav-back.token"
BAR_THICKNESS = 40


def _read_token() -> str:
    try:
        with open(TOKEN_PATH, "r", encoding="utf-8") as fp:
            return fp.read().strip()
    except OSError:
        return ""


def _run_bg(cmd: list):
    def _worker():
        try:
            subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3)
        except Exception:
            pass

    threading.Thread(target=_worker, daemon=True).start()


def action_back(_btn):
    def _worker():
        tok = _read_token()
        url = f"http://127.0.0.1:18923/back?token={urllib.parse.quote(tok)}"
        try:
            urllib.request.urlopen(url, timeout=1.0).read()
        except Exception:
            pass

    threading.Thread(target=_worker, daemon=True).start()


def action_home(_btn):
    _run_bg(["qdbus6", "org.kde.plasmashell", "/Mobile", "org.kde.plasmashell.openHomeScreen"])


def action_tasks(_btn):
    _run_bg(["qdbus6", "org.kde.plasmashell", "/Mobile", "org.kde.plasmashell.setIsTaskSwitcherVisible", "true"])


def get_screen_rotation() -> int:
    try:
        out = subprocess.check_output(["kscreen-doctor", "-o"], text=True, stderr=subprocess.DEVNULL, timeout=2)
        for line in out.splitlines():
            if "Rotation:" in line:
                return int(line.split(":", 1)[1].strip())
    except Exception:
        pass
    return 1


class V60AndroidNavbar:
    def __init__(self):
        self.rot = -1
        self.stop_evt = threading.Event()

        css = Gtk.CssProvider()
        css.load_from_data(b"""
            window { background-color: #000000; }
            button {
                background: transparent;
                background-image: none;
                border: none;
                box-shadow: none;
                color: rgba(255, 255, 255, 0.88);
                font-size: 18px;
                min-width: 36px;
                min-height: 36px;
                padding: 0;
            }
            button:active {
                background-color: rgba(255, 255, 255, 0.16);
                border-radius: 18px;
            }
        """)
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

        self.win = Gtk.Window()
        self.win.set_decorated(False)
        GtkLayerShell.init_for_window(self.win)
        GtkLayerShell.set_layer(self.win, GtkLayerShell.Layer.TOP)
        GtkLayerShell.set_keyboard_mode(self.win, GtkLayerShell.KeyboardMode.NONE)
        GtkLayerShell.set_namespace(self.win, "v60-android-navbar")
        GtkLayerShell.set_exclusive_zone(self.win, BAR_THICKNESS)

        self.box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        self.box.set_homogeneous(True)
        self.win.add(self.box)

        self.btn_tasks = Gtk.Button(label="▢")
        self.btn_home = Gtk.Button(label="○")
        self.btn_back = Gtk.Button(label="◁")

        self.btn_tasks.connect("clicked", action_tasks)
        self.btn_home.connect("clicked", action_home)
        self.btn_back.connect("clicked", action_back)

        self.box.pack_start(self.btn_tasks, True, True, 0)
        self.box.pack_start(self.btn_home, True, True, 0)
        self.box.pack_start(self.btn_back, True, True, 0)

        self.apply_rotation(get_screen_rotation())
        self.win.show_all()

        threading.Thread(target=self._watch_rotation, daemon=True).start()

    def apply_rotation(self, rot: int):
        if rot == self.rot:
            return
        self.rot = rot
        # Reset all anchors first
        for edge in (
            GtkLayerShell.Edge.TOP,
            GtkLayerShell.Edge.BOTTOM,
            GtkLayerShell.Edge.LEFT,
            GtkLayerShell.Edge.RIGHT,
        ):
            GtkLayerShell.set_anchor(self.win, edge, False)

        if rot == 8:  # Landscape right -> physical bottom is RIGHT edge
            GtkLayerShell.set_anchor(self.win, GtkLayerShell.Edge.RIGHT, True)
            GtkLayerShell.set_anchor(self.win, GtkLayerShell.Edge.TOP, True)
            GtkLayerShell.set_anchor(self.win, GtkLayerShell.Edge.BOTTOM, True)
            self.box.set_orientation(Gtk.Orientation.VERTICAL)
            self.win.set_size_request(BAR_THICKNESS, -1)
            self.box.reorder_child(self.btn_back, 0)
            self.box.reorder_child(self.btn_home, 1)
            self.box.reorder_child(self.btn_tasks, 2)
        elif rot == 2:  # Landscape left -> physical bottom is LEFT edge
            GtkLayerShell.set_anchor(self.win, GtkLayerShell.Edge.LEFT, True)
            GtkLayerShell.set_anchor(self.win, GtkLayerShell.Edge.TOP, True)
            GtkLayerShell.set_anchor(self.win, GtkLayerShell.Edge.BOTTOM, True)
            self.box.set_orientation(Gtk.Orientation.VERTICAL)
            self.win.set_size_request(BAR_THICKNESS, -1)
            self.box.reorder_child(self.btn_tasks, 0)
            self.box.reorder_child(self.btn_home, 1)
            self.box.reorder_child(self.btn_back, 2)
        elif rot == 4:  # Inverted portrait -> physical bottom is TOP edge
            GtkLayerShell.set_anchor(self.win, GtkLayerShell.Edge.TOP, True)
            GtkLayerShell.set_anchor(self.win, GtkLayerShell.Edge.LEFT, True)
            GtkLayerShell.set_anchor(self.win, GtkLayerShell.Edge.RIGHT, True)
            self.box.set_orientation(Gtk.Orientation.HORIZONTAL)
            self.win.set_size_request(-1, BAR_THICKNESS)
            self.box.reorder_child(self.btn_back, 0)
            self.box.reorder_child(self.btn_home, 1)
            self.box.reorder_child(self.btn_tasks, 2)
        else:  # Normal portrait -> BOTTOM edge
            GtkLayerShell.set_anchor(self.win, GtkLayerShell.Edge.BOTTOM, True)
            GtkLayerShell.set_anchor(self.win, GtkLayerShell.Edge.LEFT, True)
            GtkLayerShell.set_anchor(self.win, GtkLayerShell.Edge.RIGHT, True)
            self.box.set_orientation(Gtk.Orientation.HORIZONTAL)
            self.win.set_size_request(-1, BAR_THICKNESS)
            self.box.reorder_child(self.btn_tasks, 0)
            self.box.reorder_child(self.btn_home, 1)
            self.box.reorder_child(self.btn_back, 2)

        GtkLayerShell.set_exclusive_zone(self.win, BAR_THICKNESS)
        self.win.resize(BAR_THICKNESS if rot in (2, 8) else 100, BAR_THICKNESS if rot in (1, 4) else 100)

    def _watch_rotation(self):
        while not self.stop_evt.wait(0.6):
            r = get_screen_rotation()
            if r != self.rot:
                GLib.idle_add(self.apply_rotation, r)

    def quit(self):
        self.stop_evt.set()
        Gtk.main_quit()


def main():
    bar = V60AndroidNavbar()
    signal.signal(signal.SIGTERM, lambda _s, _f: GLib.idle_add(bar.quit))
    signal.signal(signal.SIGINT, lambda _s, _f: GLib.idle_add(bar.quit))
    Gtk.main()


if __name__ == "__main__":
    main()
