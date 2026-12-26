#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# V60 Live FSR / SGSR / NIS / Sharpness / FPS Floating Hub Installer
# - Installs /usr/local/bin/v60-fsr (live gamescope X11 atom controller)
# - Installs /usr/local/bin/v60-fsr-hub (standalone dark-glass GTK3 floating hub)
# - Integrates native "⚡ FSR" 4th tab into ~/.local/bin/v60-float-hubd.py
# ==============================================================================

USER_NAME="${SUDO_USER:-mobian}"
USER_HOME="$(getent passwd "$USER_NAME" | cut -d: -f6)"
[ -n "$USER_HOME" ] || USER_HOME="/home/mobian"

echo "=== 1. Install /usr/local/bin/v60-fsr ==="
cat > /usr/local/bin/v60-fsr <<'EOF'
#!/usr/bin/env python3
"""Live FSR / SGSR / NIS / Sharpness / FPS / Power controller for gamescope on LG V60."""

import json
import os
import pathlib
import re
import subprocess
import sys

FILTERS = {
    "linear": 0,
    "nearest": 1,
    "fsr": 2,
    "nis": 3,
    "pixel": 4,
    "sgsr": 5,
}
FILTERS_REV = {v: k for k, v in FILTERS.items()}

SCALERS = {
    "auto": 0,
    "integer": 1,
    "fit": 2,
    "fill": 3,
    "stretch": 4,
}
SCALERS_REV = {v: k for k, v in SCALERS.items()}


def find_gamescope_display():
    # Scan all active Xwayland sockets (:0..:3) and strictly prefer Xwayland #0
    # (GAMESCOPE_XWAYLAND_SERVER_ID = 0). In standalone DRM mode this is :0;
    # in nested Plasma mode this is :1!
    candidates = []
    if os.environ.get("DISPLAY"):
        candidates.append(os.environ["DISPLAY"])
    for n in (0, 1, 2, 3):
        if os.path.exists(f"/tmp/.X11-unix/X{n}"):
            candidates.append(f":{n}")

    seen = set()
    fallback = None
    for disp in candidates:
        if disp in seen:
            continue
        seen.add(disp)
        try:
            r = subprocess.run(
                ["xprop", "-display", disp, "-root"],
                capture_output=True,
                text=True,
                timeout=1.5,
            )
        except Exception:
            continue
        if r.returncode != 0:
            continue
        m = re.search(r"GAMESCOPE_XWAYLAND_SERVER_ID\(CARDINAL\)\s*=\s*(\d+)", r.stdout)
        if m and m.group(1) == "0":
            return disp
        if ("GAMESCOPE_" in r.stdout or "STEAM_GAME" in r.stdout) and fallback is None:
            fallback = disp
    return fallback


def xprop_set(disp, atom, val):
    subprocess.run(
        ["xprop", "-display", disp, "-root", "-f", atom, "32c", "-set", atom, str(int(val))],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        timeout=2,
    )


def xprop_get_int(disp, atom):
    r = subprocess.run(
        ["xprop", "-display", disp, "-root", atom],
        capture_output=True,
        text=True,
        timeout=2,
    )
    if r.returncode != 0:
        return None
    m = re.search(r"=\s*(-?\d+)", r.stdout)
    return int(m.group(1)) if m else None


def read_perf_profile():
    for p in ("/var/lib/v60-perf-profile", "/run/v60-perf-profile"):
        try:
            v = pathlib.Path(p).read_text().strip()
            if v:
                return v
        except OSError:
            pass
    return "balanced"


def read_gpu_mhz():
    try:
        hz = int(pathlib.Path("/sys/class/devfreq/3d00000.gpu/cur_freq").read_text().strip())
        return hz // 1000000
    except Exception:
        return 0


def read_skin_c():
    try:
        for z in pathlib.Path("/sys/class/thermal").glob("thermal_zone*"):
            if (z / "type").read_text().strip() == "skin-thermal":
                return round(int((z / "temp").read_text().strip()) / 1000.0, 1)
    except Exception:
        pass
    return 0.0


def get_status():
    disp = find_gamescope_display()
    data = {
        "gamescope_active": bool(disp),
        "display": disp or "",
        "filter": "sgsr",
        "scaler": "fit",
        "sharpness": 5,
        "fps_limit": 0,
        "perf": read_perf_profile(),
        "gpu_mhz": read_gpu_mhz(),
        "skin_c": read_skin_c(),
    }
    if disp:
        fv = xprop_get_int(disp, "GAMESCOPE_NEW_SCALING_FILTER")
        if fv in FILTERS_REV:
            data["filter"] = FILTERS_REV[fv]
        sv = xprop_get_int(disp, "GAMESCOPE_NEW_SCALING_SCALER")
        if sv in SCALERS_REV:
            data["scaler"] = SCALERS_REV[sv]
        sh = xprop_get_int(disp, "GAMESCOPE_SHARPNESS")
        if sh is not None:
            data["sharpness"] = sh
        fps = xprop_get_int(disp, "GAMESCOPE_FPS_LIMIT")
        if fps is not None:
            data["fps_limit"] = fps
    return data


def main():
    args = sys.argv[1:]
    if not args or args[0] in ("-h", "--help"):
        print(
            "Usage:\n"
            "  v60-fsr status [--json]\n"
            "  v60-fsr filter {linear|nearest|fsr|nis|pixel|sgsr}\n"
            "  v60-fsr scaler {auto|integer|fit|fill|stretch}\n"
            "  v60-fsr sharpness <0..20>\n"
            "  v60-fsr fps <0|30|40|45|60>\n"
            "  v60-fsr perf {powersave|balanced|performance|turbo}"
        )
        return 0

    cmd = args[0].lower()
    if cmd == "status":
        st = get_status()
        if "--json" in args:
            print(json.dumps(st))
        else:
            print(
                f"gamescope={'ON (' + st['display'] + ')' if st['gamescope_active'] else 'OFF'} "
                f"filter={st['filter']} scaler={st['scaler']} sharpness={st['sharpness']} "
                f"fps={st['fps_limit']} perf={st['perf']} gpu={st['gpu_mhz']}MHz skin={st['skin_c']}C"
            )
        return 0

    if cmd == "perf":
        if len(args) < 2 or args[1] not in ("powersave", "balanced", "performance", "turbo"):
            print("Invalid perf profile", file=sys.stderr)
            return 2
        r = subprocess.run(["sudo", "-n", "/usr/local/bin/v60-perf", args[1]])
        return r.returncode

    disp = find_gamescope_display()
    if not disp:
        print("gamescope is not running", file=sys.stderr)
        return 1

    if cmd == "filter":
        val = args[1].lower() if len(args) > 1 else ""
        if val not in FILTERS:
            print(f"Unknown filter: {val}", file=sys.stderr)
            return 2
        xprop_set(disp, "GAMESCOPE_NEW_SCALING_FILTER", FILTERS[val])
        return 0

    if cmd == "scaler":
        val = args[1].lower() if len(args) > 1 else ""
        if val not in SCALERS:
            print(f"Unknown scaler: {val}", file=sys.stderr)
            return 2
        xprop_set(disp, "GAMESCOPE_NEW_SCALING_SCALER", SCALERS[val])
        return 0

    if cmd == "sharpness":
        try:
            sh = max(0, min(20, int(args[1])))
        except Exception:
            print("Sharpness must be 0..20", file=sys.stderr)
            return 2
        xprop_set(disp, "GAMESCOPE_SHARPNESS", sh)
        xprop_set(disp, "GAMESCOPE_FSR_SHARPNESS", sh)
        return 0

    if cmd == "fps":
        try:
            fps = max(0, min(120, int(args[1])))
        except Exception:
            print("FPS must be integer >= 0", file=sys.stderr)
            return 2
        xprop_set(disp, "GAMESCOPE_FPS_LIMIT", fps)
        return 0

    print(f"Unknown command: {cmd}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
EOF
chown root:root /usr/local/bin/v60-fsr
chmod 0755 /usr/local/bin/v60-fsr

echo "=== 2. Install /usr/local/bin/v60-fsr-hub (standalone GTK3 floating Quick Access Hub: FSR + Wi-Fi + Bluetooth) ==="
cat > /usr/local/bin/v60-fsr-hub <<'EOF'
#!/usr/bin/env python3
"""Standalone Floating Quick Access Hub (FSR / Wi-Fi / Bluetooth) for LG V60."""

import json
import os
import re
import subprocess
import sys
import threading

import gi
gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, GLib, Gtk, Pango

HAS_LAYER_SHELL = False
try:
    gi.require_version("GtkLayerShell", "0.1")
    from gi.repository import GtkLayerShell
    HAS_LAYER_SHELL = True
except Exception:
    HAS_LAYER_SHELL = False

LC_ENV = {**os.environ, "LC_ALL": "C", "LANG": "C"}

CSS = b"""
window {
    background-color: transparent;
}
.fsr-backdrop {
    background-color: #080B12;
}
.fsr-root {
    background-color: #0E1118;
    color: #F2F2F7;
    border-radius: 18px;
    border: 1.5px solid #2B354B;
    padding: 10px;
}
.fsr-card {
    background-color: #161B26;
    border: 1px solid #242C3D;
    border-radius: 12px;
    padding: 6px 8px;
}
.fsr-row-item {
    background-color: #1A202E;
    border: 1px solid #263044;
    border-radius: 10px;
    padding: 6px 8px;
}
.fsr-row-active {
    background-color: #12263A;
    border: 1px solid #0A84FF;
    border-radius: 10px;
    padding: 6px 8px;
}
.fsr-title {
    font-size: 14px;
    font-weight: 800;
    color: #FFFFFF;
}
.fsr-sub {
    font-size: 9.5px;
    font-weight: 700;
    color: #8E98AD;
}
.fsr-item-name {
    font-size: 11.5px;
    font-weight: 700;
    color: #F2F2F7;
}
.fsr-item-meta {
    font-size: 9.5px;
    color: #93A0B8;
}
.fsr-status-box {
    background-color: #141923;
    border: 1px solid #232B3C;
    border-radius: 9px;
    padding: 5px 9px;
}
.fsr-status-on {
    font-size: 11px;
    font-weight: 700;
    color: #30D158;
}
.fsr-status-off {
    font-size: 11px;
    font-weight: 700;
    color: #FF9F0A;
}
.fsr-status-info {
    font-size: 10.5px;
    font-weight: 700;
    color: #64D2FF;
}
.fsr-entry {
    background-color: #111622;
    color: #FFFFFF;
    border: 1px solid #35425C;
    border-radius: 8px;
    padding: 5px 8px;
    font-size: 12px;
}
scrolledwindow, viewport {
    background-color: transparent;
}
button {
    background-image: none;
    box-shadow: none;
    text-shadow: none;
    -gtk-icon-shadow: none;
    outline: none;
    min-width: 0px;
    min-height: 0px;
}
button.f-tab {
    background-color: #161C28;
    border: 1px solid #263044;
    border-radius: 10px;
    color: #A0ACC2;
    font-size: 11.5px;
    font-weight: 800;
    padding: 6px 4px;
}
button.f-tab.tab-on {
    background-color: #0A84FF;
    border: 1px solid #5AC8FA;
    color: #FFFFFF;
}
button.f-btn {
    background-color: #1E2534;
    border: 1px solid #2E374C;
    border-radius: 9px;
    color: #E5E7EB;
    font-size: 11px;
    font-weight: 700;
    padding: 6px 6px;
}
button.f-btn:hover {
    background-color: #273044;
}
button.f-btn.blue-on {
    background-color: #0A84FF;
    border: 1px solid #5AC8FA;
    color: #FFFFFF;
}
button.f-btn.green-on {
    background-color: #0E3A20;
    border: 1px solid #30D158;
    color: #4CE070;
}
button.f-btn.warn-on {
    background-color: #3E2607;
    border: 1px solid #FF9F0A;
    color: #FFB340;
}
button.f-key {
    background-color: #1D2433;
    border: 1px solid #2D374C;
    border-radius: 6px;
    color: #F2F2F7;
    font-size: 11px;
    font-weight: 700;
    padding: 5px 2px;
}
button.f-key:hover {
    background-color: #2A344A;
}
button.f-hdr {
    background-color: #1E2534;
    border: 1px solid #2E374C;
    border-radius: 9px;
    color: #E5E7EB;
    font-size: 12px;
    font-weight: 800;
    padding: 4px 10px;
}
button.f-close {
    background-color: #381418;
    border: 1px solid #FF453A;
    border-radius: 9px;
    color: #FF6961;
    font-size: 11px;
    font-weight: 800;
    padding: 6px 8px;
}
button.f-close-hdr {
    background-color: #381418;
    border: 1px solid #FF453A;
    border-radius: 9px;
    color: #FF6961;
    font-size: 12px;
    font-weight: 800;
    padding: 4px 10px;
}
button.f-pill {
    background-color: #0A84FF;
    border: 1.5px solid #5AC8FA;
    border-radius: 16px;
    color: #FFFFFF;
    font-size: 12px;
    font-weight: 800;
    padding: 7px 13px;
}
"""


def run_fsr(*args):
    subprocess.Popen(
        ["/usr/local/bin/v60-fsr", *args],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def fetch_status():
    try:
        r = subprocess.run(
            ["/usr/local/bin/v60-fsr", "status", "--json"],
            capture_output=True,
            text=True,
            timeout=2,
        )
        if r.returncode == 0:
            return json.loads(r.stdout)
    except Exception:
        pass
    return {
        "gamescope_active": False,
        "display": "",
        "filter": "sgsr",
        "scaler": "fit",
        "sharpness": 5,
        "fps_limit": 0,
        "perf": "balanced",
        "gpu_mhz": 0,
        "skin_c": 0.0,
    }


def _nm_unescape_split(line):
    """Split nmcli -t line on unescaped ':'."""
    parts = []
    cur = []
    esc = False
    for ch in line:
        if esc:
            cur.append(ch)
            esc = False
        elif ch == "\\":
            esc = True
        elif ch == ":":
            parts.append("".join(cur))
            cur = []
        else:
            cur.append(ch)
    parts.append("".join(cur))
    return parts


def fetch_wifi_state():
    enabled = False
    saved = set()
    active_ssid = ""
    active_sig = 0
    nets = {}
    try:
        r = subprocess.run(["nmcli", "radio", "wifi"], capture_output=True, text=True, env=LC_ENV, timeout=3)
        enabled = r.stdout.strip().lower() == "enabled"
    except Exception:
        pass

    try:
        r = subprocess.run(
            ["nmcli", "-t", "-f", "NAME,TYPE", "con", "show"],
            capture_output=True, text=True, env=LC_ENV, timeout=3,
        )
        for ln in r.stdout.splitlines():
            p = _nm_unescape_split(ln)
            if len(p) >= 2 and p[1] == "802-11-wireless":
                saved.add(p[0])
    except Exception:
        pass

    if enabled:
        try:
            r = subprocess.run(
                ["nmcli", "-t", "-f", "ACTIVE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list"],
                capture_output=True, text=True, env=LC_ENV, timeout=5,
            )
            for ln in r.stdout.splitlines():
                p = _nm_unescape_split(ln)
                if len(p) < 4:
                    continue
                is_act = p[0].lower() == "yes"
                ssid = p[1].strip()
                if not ssid:
                    continue
                try:
                    sig = int(p[2])
                except ValueError:
                    sig = 0
                sec = p[3].strip()
                if is_act:
                    active_ssid = ssid
                    active_sig = sig
                prev = nets.get(ssid)
                if prev is None or is_act or (not prev["active"] and sig > prev["signal"]):
                    nets[ssid] = {
                        "ssid": ssid,
                        "active": is_act,
                        "signal": sig,
                        "security": sec,
                        "saved": ssid in saved,
                    }
        except Exception:
            pass

    ordered = sorted(
        nets.values(),
        key=lambda x: (0 if x["active"] else 1, 0 if x["saved"] else 1, -x["signal"], x["ssid"].lower()),
    )
    return {
        "enabled": enabled,
        "active_ssid": active_ssid,
        "active_sig": active_sig,
        "networks": ordered,
    }


def _bt_icon_for(info_txt, name):
    low = (info_txt + " " + name).lower()
    if any(k in low for k in ("input-gaming", "xbox", "dualshock", "dualsense", "pro controller", "8bitdo", "gamepad", "joystick", "controller")):
        return "🎮"
    if any(k in low for k in ("audio-head", "headphone", "headset", "earbud", "buds", "airpod", "speaker", "audio-card")):
        return "🎧"
    if "input-keyboard" in low or "keyboard" in low:
        return "⌨"
    if "input-mouse" in low or "mouse" in low:
        return "🖱"
    return "🔵"


def fetch_bt_state():
    powered = False
    discovering = False
    devices = []
    try:
        r = subprocess.run(["bluetoothctl", "show"], capture_output=True, text=True, env=LC_ENV, timeout=3)
        for ln in r.stdout.splitlines():
            s = ln.strip()
            if s.startswith("Powered:"):
                powered = s.endswith("yes")
            elif s.startswith("Discovering:"):
                discovering = s.endswith("yes")
    except Exception:
        pass

    if powered:
        try:
            r = subprocess.run(["bluetoothctl", "devices"], capture_output=True, text=True, env=LC_ENV, timeout=3)
            raw_devs = []
            for ln in r.stdout.splitlines():
                m = re.match(r"^Device\s+([0-9A-Fa-f:]{17})\s+(.*)$", ln.strip())
                if m:
                    raw_devs.append((m.group(1), m.group(2).strip()))
            for mac, name in raw_devs[:24]:
                # Skip unnamed raw MAC-only LE noise unless paired/connected
                ir = subprocess.run(
                    ["bluetoothctl", "info", mac],
                    capture_output=True, text=True, env=LC_ENV, timeout=2,
                )
                txt = ir.stdout or ""
                paired = "Paired: yes" in txt or "Bonded: yes" in txt
                connected = "Connected: yes" in txt
                if not paired and not connected and re.match(r"^[0-9A-Fa-f]{2}(-[0-9A-Fa-f]{2}){5}$", name):
                    continue
                devices.append({
                    "mac": mac,
                    "name": name or mac,
                    "paired": paired,
                    "connected": connected,
                    "icon": _bt_icon_for(txt, name),
                })
        except Exception:
            pass

    devices.sort(key=lambda d: (0 if d["connected"] else (1 if d["paired"] else 2), d["name"].lower()))
    return {"powered": powered, "discovering": discovering, "devices": devices}


class FsrHubWindow(Gtk.Window):
    def __init__(self, start_collapsed=False, gamescope_overlay=False):
        super().__init__(title="Menú Rápido (V60)")
        self.collapsed = start_collapsed and not gamescope_overlay
        self.gamescope_overlay = gamescope_overlay
        self.active_tab = "fsr"
        self.wifi_busy = False
        self.bt_busy = False
        self.bt_scanning = False
        self.pw_target_ssid = None
        self.osk_mode = "lower"

        self.set_decorated(False)
        self.set_resizable(bool(gamescope_overlay))
        self.set_keep_above(True)
        self.set_app_paintable(True)
        if gamescope_overlay:
            self.connect("realize", self._tag_gamescope_overlay)
            self.connect("map-event", self._tag_gamescope_overlay)

        screen = self.get_screen()
        visual = screen.get_rgba_visual()
        if visual:
            self.set_visual(visual)

        use_layer = (
            not gamescope_overlay
            and HAS_LAYER_SHELL
            and os.environ.get("GDK_BACKEND", "") != "x11"
            and bool(os.environ.get("WAYLAND_DISPLAY"))
        )
        if use_layer:
            try:
                GtkLayerShell.init_for_window(self)
                GtkLayerShell.set_layer(self, GtkLayerShell.Layer.OVERLAY)
                GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.TOP, True)
                GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.RIGHT, True)
                GtkLayerShell.set_margin(self, GtkLayerShell.Edge.TOP, 44)
                GtkLayerShell.set_margin(self, GtkLayerShell.Edge.RIGHT, 12)
                GtkLayerShell.set_keyboard_mode(self, GtkLayerShell.KeyboardMode.ON_DEMAND)
            except Exception:
                pass

        prov = Gtk.CssProvider()
        prov.load_from_data(CSS)
        Gtk.StyleContext.add_provider_for_screen(screen, prov, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

        self.outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        if gamescope_overlay:
            # Plain Gtk.Box backdrop (NO EventBox wrapper that can intercept touch/click events!)
            backdrop = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
            backdrop.get_style_context().add_class("fsr-backdrop")
            backdrop.pack_start(self.outer, True, True, 0)
            self.add(backdrop)
            self.outer.set_halign(Gtk.Align.CENTER)
            self.outer.set_valign(Gtk.Align.CENTER)
            self.outer.set_margin_top(12)
            self.outer.set_margin_bottom(12)
            # Log incoming touch/pointer/focus events to v60-gamemode-keys.log for diagnostics
            self.add_events(
                Gdk.EventMask.BUTTON_PRESS_MASK
                | Gdk.EventMask.TOUCH_MASK
                | Gdk.EventMask.FOCUS_CHANGE_MASK
            )
            self.connect("button-press-event", self._on_debug_event, "BTN_PRESS")
            self.connect("touch-event", self._on_debug_event, "TOUCH")
            self.connect("focus-in-event", self._on_debug_event, "FOCUS_IN")
            self.connect("focus-out-event", self._on_debug_event, "FOCUS_OUT")
        else:
            self.add(self.outer)

        # Collapsed corner pill (Plasma mode only)
        self.pill_btn = Gtk.Button(label="⚡ V60")
        self.pill_btn.get_style_context().add_class("f-pill")
        self.pill_btn.connect("clicked", lambda *_: self._set_collapsed(False))
        self.outer.pack_start(self.pill_btn, False, False, 0)

        # Expanded panel (directly packed — ZERO EventBox wrapper!)
        self.panel = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        self.panel.set_size_request(460 if gamescope_overlay else 352, -1)
        self.panel.get_style_context().add_class("fsr-root")
        self.outer.pack_start(self.panel, False, False, 0)

        # Header
        hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        t_lbl = Gtk.Label(label="⚡ Menú Rápido V60")
        t_lbl.set_xalign(0.0)
        t_lbl.get_style_context().add_class("fsr-title")
        hdr.pack_start(t_lbl, True, True, 0)
        if not gamescope_overlay:
            b_min = Gtk.Button(label="—")
            b_min.get_style_context().add_class("f-hdr")
            b_min.connect("clicked", lambda *_: self._set_collapsed(True))
            hdr.pack_start(b_min, False, False, 0)
        b_cls = Gtk.Button(label="✕")
        b_cls.get_style_context().add_class("f-close-hdr")
        b_cls.connect("clicked", lambda *_: Gtk.main_quit())
        hdr.pack_start(b_cls, False, False, 0)
        self.panel.pack_start(hdr, False, False, 0)

        # Segmented Top Tabs: FSR | Wi-Fi | Bluetooth
        tab_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=5)
        tab_row.set_homogeneous(True)
        self.tab_btns = {}
        for tid, tlabel in (("fsr", "⚡ FSR"), ("wifi", "📶 Wi-Fi"), ("bt", "🔵 Bluetooth")):
            tb = Gtk.Button(label=tlabel)
            tb.get_style_context().add_class("f-tab")
            tb.connect("clicked", lambda _w, k=tid: self._switch_tab(k))
            self.tab_btns[tid] = tb
            tab_row.pack_start(tb, True, True, 0)
        self.panel.pack_start(tab_row, False, False, 0)

        # Main Stack
        self.stack = Gtk.Stack()
        self.stack.set_transition_type(Gtk.StackTransitionType.NONE)
        self.stack.set_vhomogeneous(False)
        self.panel.pack_start(self.stack, True, True, 0)

        self._build_fsr_tab()
        self._build_wifi_tab()
        self._build_bt_tab()

        # Shared Utility Footer
        util_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        util_row.set_homogeneous(True)
        b_kill = Gtk.Button(label="✕ Matar juego")
        b_kill.get_style_context().add_class("f-close")
        b_kill.connect("clicked", lambda *_: subprocess.Popen(["/usr/local/bin/v60-kill-game"]))
        util_row.pack_start(b_kill, True, True, 0)
        if gamescope_overlay:
            b_desk = Gtk.Button(label="← Volver a Plasma")
            b_desk.get_style_context().add_class("f-btn")
            b_desk.connect("clicked", lambda *_: self._return_to_plasma())
            util_row.pack_start(b_desk, True, True, 0)
        self.panel.pack_start(util_row, False, False, 0)

        self.connect("destroy", Gtk.main_quit)
        if gamescope_overlay:
            self._wire_touch_recursive(self.panel)
        self.show_all()
        self.wifi_pw_box.set_visible(False)
        self._switch_tab("fsr")
        self._set_collapsed(self.collapsed)
        self._refresh()
        GLib.timeout_add(1600, self._refresh)

    # ---------------- TAB 1: FSR / GPU ----------------
    def _build_fsr_tab(self):
        page = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)

        st_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        st_box.get_style_context().add_class("fsr-status-box")
        self.status_lbl = Gtk.Label(label="Comprobando gamescope...")
        self.status_lbl.set_xalign(0.0)
        st_box.pack_start(self.status_lbl, True, True, 0)
        page.pack_start(st_box, False, False, 0)

        self.filter_btns = self._add_btn_card(
            page,
            "FILTRO DE REESCALADO EN VIVO",
            [("fsr", "FSR"), ("sgsr", "SGSR"), ("nis", "NIS"), ("linear", "Lineal")],
            lambda v: self._apply("filter", v),
        )
        self.sharp_btns = self._add_btn_card(
            page,
            "NITIDEZ (SHARPNESS)",
            [("0", "0"), ("5", "5"), ("10", "10"), ("15", "15"), ("20", "20")],
            lambda v: self._apply("sharpness", v),
        )
        self.fps_btns = self._add_btn_card(
            page,
            "LÍMITE DE FPS",
            [("0", "Libre"), ("30", "30"), ("40", "40"), ("45", "45"), ("60", "60")],
            lambda v: self._apply("fps", v),
        )
        self.scaler_btns = self._add_btn_card(
            page,
            "MODO DE PANTALLA",
            [("fit", "Ajustar"), ("fill", "Llenar"), ("stretch", "Estirar"), ("integer", "Entero")],
            lambda v: self._apply("scaler", v),
        )
        self.perf_btns = self._add_btn_card(
            page,
            "ENERGÍA / GPU",
            [("balanced", "Balanced"), ("performance", "Perf 587M"), ("turbo", "Turbo 800M")],
            lambda v: self._apply("perf", v),
        )
        self.stack.add_named(page, "fsr")

    # ---------------- TAB 2: WI-FI ----------------
    def _build_wifi_tab(self):
        page = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)

        st_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        st_box.get_style_context().add_class("fsr-status-box")
        self.wifi_status_lbl = Gtk.Label(label="Cargando Wi-Fi...")
        self.wifi_status_lbl.set_xalign(0.0)
        self.wifi_status_lbl.set_ellipsize(Pango.EllipsizeMode.END)
        self.wifi_status_lbl.get_style_context().add_class("fsr-status-info")
        st_box.pack_start(self.wifi_status_lbl, True, True, 0)
        page.pack_start(st_box, False, False, 0)

        ctrl = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        ctrl.set_homogeneous(True)
        self.wifi_toggle_btn = Gtk.Button(label="Wi-Fi: ...")
        self.wifi_toggle_btn.get_style_context().add_class("f-btn")
        self.wifi_toggle_btn.connect("clicked", lambda *_: self._wifi_toggle_radio())
        self.wifi_scan_btn = Gtk.Button(label="↻ Escanear redes")
        self.wifi_scan_btn.get_style_context().add_class("f-btn")
        self.wifi_scan_btn.connect("clicked", lambda *_: self._wifi_rescan())
        ctrl.pack_start(self.wifi_toggle_btn, True, True, 0)
        ctrl.pack_start(self.wifi_scan_btn, True, True, 0)
        page.pack_start(ctrl, False, False, 0)

        # Inline Password + Touch Mini-Keyboard card (shown only when connecting to a new secured Wi-Fi)
        self.wifi_pw_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
        self.wifi_pw_box.get_style_context().add_class("fsr-card")
        self.wifi_pw_title = Gtk.Label(label="Contraseña Wi-Fi")
        self.wifi_pw_title.set_xalign(0.0)
        self.wifi_pw_title.get_style_context().add_class("fsr-item-name")
        self.wifi_pw_box.pack_start(self.wifi_pw_title, False, False, 0)

        self.wifi_pw_entry = Gtk.Entry()
        self.wifi_pw_entry.set_visibility(True)
        self.wifi_pw_entry.set_placeholder_text("Escribe la clave aquí...")
        self.wifi_pw_entry.get_style_context().add_class("fsr-entry")
        self.wifi_pw_entry.connect("activate", lambda *_: self._wifi_submit_password())
        self.wifi_pw_box.pack_start(self.wifi_pw_entry, False, False, 0)

        self.osk_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
        self.wifi_pw_box.pack_start(self.osk_box, False, False, 0)
        self._render_osk()

        pw_actions = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=5)
        pw_actions.set_homogeneous(True)
        b_pw_ok = Gtk.Button(label="✓ Conectar")
        b_pw_ok.get_style_context().add_class("f-btn")
        b_pw_ok.get_style_context().add_class("blue-on")
        b_pw_ok.connect("clicked", lambda *_: self._wifi_submit_password())
        b_pw_cancel = Gtk.Button(label="Cancelar")
        b_pw_cancel.get_style_context().add_class("f-btn")
        b_pw_cancel.connect("clicked", lambda *_: self._wifi_hide_pw())
        pw_actions.pack_start(b_pw_ok, True, True, 0)
        pw_actions.pack_start(b_pw_cancel, True, True, 0)
        self.wifi_pw_box.pack_start(pw_actions, False, False, 0)
        page.pack_start(self.wifi_pw_box, False, False, 0)

        # Scrollable Wi-Fi list
        sc = Gtk.ScrolledWindow()
        sc.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        is_2x = os.environ.get("GDK_SCALE", "1") == "2"
        sc.set_min_content_height(185 if is_2x else 240)
        sc.set_max_content_height(215 if is_2x else 300)
        self.wifi_list_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
        sc.add(self.wifi_list_box)
        if self.gamescope_overlay:
            self._wire_touch_scroll(sc)
        page.pack_start(sc, True, True, 0)

        self.wifi_enabled_cached = True
        self.stack.add_named(page, "wifi")

    def _render_osk(self):
        for child in self.osk_box.get_children():
            self.osk_box.remove(child)
        layouts = {
            "lower": [
                list("1234567890"),
                list("qwertyuiop"),
                list("asdfghjkl"),
                ["⇧", "z", "x", "c", "v", "b", "n", "m", "⌫"],
                ["#+-", "-", "_", ".", "@", "␣"],
            ],
            "upper": [
                list("1234567890"),
                list("QWERTYUIOP"),
                list("ASDFGHJKL"),
                ["⇧", "Z", "X", "C", "V", "B", "N", "M", "⌫"],
                ["#+-", "-", "_", ".", "@", "␣"],
            ],
            "sym": [
                list("!@#$%^&*()"),
                list("-_=+[]{};:"),
                list(",.<>?/|\\~`"),
                ["abc", "'", '"', "!", "?", "#", "$", "%", "⌫"],
                ["abc", "-", "_", ".", "@", "␣"],
            ],
        }
        for row_keys in layouts[self.osk_mode]:
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=2)
            row.set_homogeneous(True)
            for k in row_keys:
                b = Gtk.Button(label=k)
                b.get_style_context().add_class("f-key")
                b.connect("clicked", lambda _w, ch=k: self._osk_press(ch))
                row.pack_start(b, True, True, 0)
            self.osk_box.pack_start(row, False, False, 0)
        if self.gamescope_overlay:
            self._wire_touch_recursive(self.osk_box)
        self.osk_box.show_all()

    def _osk_press(self, key):
        if key == "⇧":
            self.osk_mode = "upper" if self.osk_mode == "lower" else "lower"
            self._render_osk()
            return
        if key == "#+-":
            self.osk_mode = "sym"
            self._render_osk()
            return
        if key == "abc":
            self.osk_mode = "lower"
            self._render_osk()
            return
        cur = self.wifi_pw_entry.get_text()
        if key == "⌫":
            self.wifi_pw_entry.set_text(cur[:-1])
        elif key == "␣":
            self.wifi_pw_entry.set_text(cur + " ")
        else:
            self.wifi_pw_entry.set_text(cur + key)
        self.wifi_pw_entry.set_position(-1)

    def _wifi_show_pw(self, ssid):
        self.pw_target_ssid = ssid
        self.wifi_pw_title.set_text(f"Clave para: {ssid}")
        self.wifi_pw_entry.set_text("")
        self.wifi_pw_box.set_visible(True)
        self.wifi_pw_entry.grab_focus()

    def _wifi_hide_pw(self):
        self.pw_target_ssid = None
        self.wifi_pw_entry.set_text("")
        self.wifi_pw_box.set_visible(False)

    def _wifi_submit_password(self):
        ssid = self.pw_target_ssid
        pw = self.wifi_pw_entry.get_text()
        if not ssid or not pw:
            return
        self._wifi_hide_pw()
        self._run_wifi_cmd(
            ["nmcli", "dev", "wifi", "connect", ssid, "password", pw],
            f"Conectando a {ssid}...",
            f"✓ Conectado a {ssid}",
        )

    def _wifi_toggle_radio(self):
        target = "off" if self.wifi_enabled_cached else "on"
        self._run_wifi_cmd(
            ["nmcli", "radio", "wifi", target],
            "Cambiando Wi-Fi...",
            f"Wi-Fi {'activado' if target == 'on' else 'desactivado'}",
        )

    def _wifi_rescan(self):
        self._run_wifi_cmd(
            ["nmcli", "dev", "wifi", "rescan"],
            "Escaneando redes Wi-Fi...",
            "Lista de redes actualizada",
        )

    def _run_wifi_cmd(self, cmd, pending_msg, ok_msg):
        if self.wifi_busy:
            return
        self.wifi_busy = True
        self.wifi_status_lbl.set_text(pending_msg)

        def worker():
            msg = ok_msg
            try:
                r = subprocess.run(cmd, capture_output=True, text=True, env=LC_ENV, timeout=18)
                if r.returncode != 0:
                    err = (r.stderr or r.stdout or "Error").strip().splitlines()[-1]
                    msg = f"✕ {err[:52]}"
            except Exception as e:
                msg = f"✕ {str(e)[:52]}"
            st = fetch_wifi_state()

            def done():
                self.wifi_busy = False
                self._apply_wifi_ui(st, override_msg=msg if msg.startswith("✕") else None)
                return False

            GLib.idle_add(done)

        threading.Thread(target=worker, daemon=True).start()

    def _refresh_wifi_async(self):
        if self.wifi_busy:
            return

        def worker():
            st = fetch_wifi_state()
            GLib.idle_add(lambda: (self._apply_wifi_ui(st), False)[1])

        threading.Thread(target=worker, daemon=True).start()

    def _apply_wifi_ui(self, st, override_msg=None):
        self.wifi_enabled_cached = st["enabled"]
        tctx = self.wifi_toggle_btn.get_style_context()
        tctx.remove_class("green-on")
        if st["enabled"]:
            self.wifi_toggle_btn.set_label("Wi-Fi: ON")
            tctx.add_class("green-on")
        else:
            self.wifi_toggle_btn.set_label("Wi-Fi: OFF")

        sctx = self.wifi_status_lbl.get_style_context()
        sctx.remove_class("fsr-status-on")
        sctx.remove_class("fsr-status-off")
        sctx.remove_class("fsr-status-info")
        if override_msg:
            self.wifi_status_lbl.set_text(override_msg)
            sctx.add_class("fsr-status-off")
        elif not st["enabled"]:
            self.wifi_status_lbl.set_text("○ Wi-Fi apagado")
            sctx.add_class("fsr-status-off")
        elif st["active_ssid"]:
            self.wifi_status_lbl.set_text(f"● {st['active_ssid']} ({st['active_sig']}%)")
            sctx.add_class("fsr-status-on")
        else:
            self.wifi_status_lbl.set_text("○ Wi-Fi encendido · sin conexión")
            sctx.add_class("fsr-status-info")

        for child in self.wifi_list_box.get_children():
            self.wifi_list_box.remove(child)

        if not st["enabled"]:
            lb = Gtk.Label(label="Activa el Wi-Fi para ver redes cercanas.")
            lb.get_style_context().add_class("fsr-item-meta")
            self.wifi_list_box.pack_start(lb, False, False, 8)
            self.wifi_list_box.show_all()
            return

        if not st["networks"]:
            lb = Gtk.Label(label="Sin redes encontradas. Pulsa 'Escanear redes'.")
            lb.get_style_context().add_class("fsr-item-meta")
            self.wifi_list_box.pack_start(lb, False, False, 8)
            self.wifi_list_box.show_all()
            return

        for net in st["networks"][:18]:
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
            row.get_style_context().add_class("fsr-row-active" if net["active"] else "fsr-row-item")

            left = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1)
            sec_tag = "🔒" if net["security"] and net["security"] != "--" else "🔓"
            saved_tag = " ★" if net["saved"] and not net["active"] else ""
            nm = Gtk.Label(label=f"{net['ssid']}{saved_tag}")
            nm.set_xalign(0.0)
            nm.set_ellipsize(Pango.EllipsizeMode.END)
            nm.get_style_context().add_class("fsr-item-name")
            meta_txt = f"{'Conectada · ' if net['active'] else ''}{net['signal']}% · {sec_tag} {net['security'] or 'Abierta'}"
            mt = Gtk.Label(label=meta_txt)
            mt.set_xalign(0.0)
            mt.get_style_context().add_class("fsr-item-meta")
            left.pack_start(nm, False, False, 0)
            left.pack_start(mt, False, False, 0)
            row.pack_start(left, True, True, 0)

            ssid = net["ssid"]
            if net["active"]:
                b_disc = Gtk.Button(label="Desconectar")
                b_disc.get_style_context().add_class("f-btn")
                b_disc.connect(
                    "clicked",
                    lambda _w, s=ssid: self._run_wifi_cmd(["nmcli", "con", "down", s], f"Desconectando {s}...", "Desconectado"),
                )
                row.pack_start(b_disc, False, False, 0)
            else:
                b_conn = Gtk.Button(label="Conectar")
                b_conn.get_style_context().add_class("f-btn")
                b_conn.get_style_context().add_class("blue-on")
                if net["saved"]:
                    b_conn.connect(
                        "clicked",
                        lambda _w, s=ssid: self._run_wifi_cmd(["nmcli", "con", "up", s], f"Conectando a {s}...", f"✓ {s}"),
                    )
                elif net["security"] and net["security"] != "--":
                    b_conn.connect("clicked", lambda _w, s=ssid: self._wifi_show_pw(s))
                else:
                    b_conn.connect(
                        "clicked",
                        lambda _w, s=ssid: self._run_wifi_cmd(["nmcli", "dev", "wifi", "connect", s], f"Conectando a {s}...", f"✓ {s}"),
                    )
                row.pack_start(b_conn, False, False, 0)

                if net["saved"]:
                    b_del = Gtk.Button(label="✕")
                    b_del.get_style_context().add_class("f-close")
                    b_del.connect(
                        "clicked",
                        lambda _w, s=ssid: self._run_wifi_cmd(["nmcli", "con", "delete", s], f"Olvidando {s}...", "Red olvidada"),
                    )
                    row.pack_start(b_del, False, False, 0)

            self.wifi_list_box.pack_start(row, False, False, 0)
        if self.gamescope_overlay:
            self._wire_touch_recursive(self.wifi_list_box)
        self.wifi_list_box.show_all()

    # ---------------- TAB 3: BLUETOOTH ----------------
    def _build_bt_tab(self):
        page = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)

        st_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        st_box.get_style_context().add_class("fsr-status-box")
        self.bt_status_lbl = Gtk.Label(label="Cargando Bluetooth...")
        self.bt_status_lbl.set_xalign(0.0)
        self.bt_status_lbl.set_ellipsize(Pango.EllipsizeMode.END)
        self.bt_status_lbl.get_style_context().add_class("fsr-status-info")
        st_box.pack_start(self.bt_status_lbl, True, True, 0)
        page.pack_start(st_box, False, False, 0)

        ctrl = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        ctrl.set_homogeneous(True)
        self.bt_toggle_btn = Gtk.Button(label="BT: ...")
        self.bt_toggle_btn.get_style_context().add_class("f-btn")
        self.bt_toggle_btn.connect("clicked", lambda *_: self._bt_toggle_power())
        self.bt_scan_btn = Gtk.Button(label="↻ Buscar (12s)")
        self.bt_scan_btn.get_style_context().add_class("f-btn")
        self.bt_scan_btn.connect("clicked", lambda *_: self._bt_scan())
        ctrl.pack_start(self.bt_toggle_btn, True, True, 0)
        ctrl.pack_start(self.bt_scan_btn, True, True, 0)
        page.pack_start(ctrl, False, False, 0)

        sc = Gtk.ScrolledWindow()
        sc.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        is_2x = os.environ.get("GDK_SCALE", "1") == "2"
        sc.set_min_content_height(195 if is_2x else 250)
        sc.set_max_content_height(225 if is_2x else 300)
        self.bt_list_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
        sc.add(self.bt_list_box)
        if self.gamescope_overlay:
            self._wire_touch_scroll(sc)
        page.pack_start(sc, True, True, 0)

        self.bt_powered_cached = True
        self.stack.add_named(page, "bt")

    def _bt_toggle_power(self):
        target = "off" if self.bt_powered_cached else "on"
        self._run_bt_action(
            ["bluetoothctl", "power", target],
            f"{'Encendiendo' if target == 'on' else 'Apagando'} Bluetooth...",
        )

    def _bt_scan(self):
        if self.bt_scanning:
            return
        self.bt_scanning = True
        self.bt_scan_btn.set_label("● Buscando...")
        self.bt_status_lbl.set_text("● Buscando mandos/audífonos (12s)...")

        def worker():
            try:
                subprocess.run(["bluetoothctl", "power", "on"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=LC_ENV, timeout=3)
                proc = subprocess.Popen(
                    ["bluetoothctl", "--timeout", "12", "scan", "on"],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    env=LC_ENV,
                )
                for _ in range(6):
                    if proc.poll() is not None:
                        break
                    import time as _t
                    _t.sleep(2.0)
                    st = fetch_bt_state()
                    GLib.idle_add(lambda s=st: (self._apply_bt_ui(s), False)[1])
                try:
                    proc.wait(timeout=3)
                except Exception:
                    proc.terminate()
            except Exception:
                pass
            st = fetch_bt_state()

            def done():
                self.bt_scanning = False
                self.bt_scan_btn.set_label("↻ Buscar (12s)")
                self._apply_bt_ui(st)
                return False

            GLib.idle_add(done)

        threading.Thread(target=worker, daemon=True).start()

    def _bt_pair_and_connect(self, mac, name):
        if self.bt_busy:
            return
        self.bt_busy = True
        self.bt_status_lbl.set_text(f"Emparejando {name}...")

        def worker():
            err_msg = None
            try:
                script = (
                    "agent NoInputNoOutput\n"
                    "default-agent\n"
                    f"trust {mac}\n"
                    f"pair {mac}\n"
                    f"connect {mac}\n"
                    "quit\n"
                )
                r = subprocess.run(
                    ["bluetoothctl"],
                    input=script,
                    capture_output=True,
                    text=True,
                    env=LC_ENV,
                    timeout=20,
                )
                if "Failed to connect" in (r.stdout or "") and "Connection successful" not in (r.stdout or ""):
                    err_msg = f"✕ No se pudo conectar a {name[:24]}"
            except Exception as e:
                err_msg = f"✕ {str(e)[:48]}"
            st = fetch_bt_state()

            def done():
                self.bt_busy = False
                self._apply_bt_ui(st, override_msg=err_msg)
                return False

            GLib.idle_add(done)

        threading.Thread(target=worker, daemon=True).start()

    def _run_bt_action(self, cmd, pending_msg):
        if self.bt_busy:
            return
        self.bt_busy = True
        self.bt_status_lbl.set_text(pending_msg)

        def worker():
            err_msg = None
            try:
                r = subprocess.run(cmd, capture_output=True, text=True, env=LC_ENV, timeout=14)
                if r.returncode != 0 or "Failed" in (r.stdout or ""):
                    err = (r.stderr or r.stdout or "Error BT").strip().splitlines()[-1]
                    err_msg = f"✕ {err[:48]}"
            except Exception as e:
                err_msg = f"✕ {str(e)[:48]}"
            st = fetch_bt_state()

            def done():
                self.bt_busy = False
                self._apply_bt_ui(st, override_msg=err_msg)
                return False

            GLib.idle_add(done)

        threading.Thread(target=worker, daemon=True).start()

    def _refresh_bt_async(self):
        if self.bt_busy:
            return

        def worker():
            st = fetch_bt_state()
            GLib.idle_add(lambda: (self._apply_bt_ui(st), False)[1])

        threading.Thread(target=worker, daemon=True).start()

    def _apply_bt_ui(self, st, override_msg=None):
        self.bt_powered_cached = st["powered"]
        tctx = self.bt_toggle_btn.get_style_context()
        tctx.remove_class("green-on")
        if st["powered"]:
            self.bt_toggle_btn.set_label("BT: ON")
            tctx.add_class("green-on")
        else:
            self.bt_toggle_btn.set_label("BT: OFF")

        sctx = self.bt_status_lbl.get_style_context()
        sctx.remove_class("fsr-status-on")
        sctx.remove_class("fsr-status-off")
        sctx.remove_class("fsr-status-info")
        conn_cnt = sum(1 for d in st["devices"] if d["connected"])
        if override_msg:
            self.bt_status_lbl.set_text(override_msg)
            sctx.add_class("fsr-status-off")
        elif not st["powered"]:
            self.bt_status_lbl.set_text("○ Bluetooth apagado")
            sctx.add_class("fsr-status-off")
        elif self.bt_scanning or st["discovering"]:
            self.bt_status_lbl.set_text(f"● Buscando... ({len(st['devices'])} encontrados)")
            sctx.add_class("fsr-status-info")
        elif conn_cnt > 0:
            self.bt_status_lbl.set_text(f"● Bluetooth ON · {conn_cnt} conectado(s)")
            sctx.add_class("fsr-status-on")
        else:
            self.bt_status_lbl.set_text("● Bluetooth ON · listo para conectar")
            sctx.add_class("fsr-status-info")

        for child in self.bt_list_box.get_children():
            self.bt_list_box.remove(child)

        if not st["powered"]:
            lb = Gtk.Label(label="Enciende Bluetooth para conectar mandos o audífonos.")
            lb.get_style_context().add_class("fsr-item-meta")
            self.bt_list_box.pack_start(lb, False, False, 8)
            self.bt_list_box.show_all()
            return

        if not st["devices"]:
            lb = Gtk.Label(label="Sin dispositivos. Pon tu mando/audífono en modo\nemparejamiento y pulsa 'Buscar (12s)'.")
            lb.set_justify(Gtk.Justification.CENTER)
            lb.get_style_context().add_class("fsr-item-meta")
            self.bt_list_box.pack_start(lb, False, False, 8)
            self.bt_list_box.show_all()
            return

        for dev in st["devices"]:
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
            row.get_style_context().add_class("fsr-row-active" if dev["connected"] else "fsr-row-item")

            left = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1)
            nm = Gtk.Label(label=f"{dev['icon']} {dev['name']}")
            nm.set_xalign(0.0)
            nm.set_ellipsize(Pango.EllipsizeMode.END)
            nm.get_style_context().add_class("fsr-item-name")
            state_txt = "Conectado" if dev["connected"] else ("Emparejado" if dev["paired"] else "Disponible")
            mt = Gtk.Label(label=f"{state_txt} · {dev['mac']}")
            mt.set_xalign(0.0)
            mt.get_style_context().add_class("fsr-item-meta")
            left.pack_start(nm, False, False, 0)
            left.pack_start(mt, False, False, 0)
            row.pack_start(left, True, True, 0)

            mac = dev["mac"]
            dname = dev["name"]
            if dev["connected"]:
                b = Gtk.Button(label="Desconectar")
                b.get_style_context().add_class("f-btn")
                b.connect("clicked", lambda _w, m=mac, n=dname: self._run_bt_action(["bluetoothctl", "disconnect", m], f"Desconectando {n}..."))
                row.pack_start(b, False, False, 0)
            elif dev["paired"]:
                b = Gtk.Button(label="Conectar")
                b.get_style_context().add_class("f-btn")
                b.get_style_context().add_class("blue-on")
                b.connect("clicked", lambda _w, m=mac, n=dname: self._run_bt_action(["bluetoothctl", "connect", m], f"Conectando {n}..."))
                row.pack_start(b, False, False, 0)

                b_rm = Gtk.Button(label="✕")
                b_rm.get_style_context().add_class("f-close")
                b_rm.connect("clicked", lambda _w, m=mac, n=dname: self._run_bt_action(["bluetoothctl", "remove", m], f"Eliminando {n}..."))
                row.pack_start(b_rm, False, False, 0)
            else:
                b = Gtk.Button(label="Emparejar")
                b.get_style_context().add_class("f-btn")
                b.get_style_context().add_class("green-on")
                b.connect("clicked", lambda _w, m=mac, n=dname: self._bt_pair_and_connect(m, n))
                row.pack_start(b, False, False, 0)

            self.bt_list_box.pack_start(row, False, False, 0)
        if self.gamescope_overlay:
            self._wire_touch_recursive(self.bt_list_box)
        self.bt_list_box.show_all()

    # ---------------- SHARED HELPERS ----------------
    def _switch_tab(self, tid):
        self.active_tab = tid
        self.stack.set_visible_child_name(tid)
        for k, b in self.tab_btns.items():
            c = b.get_style_context()
            c.add_class("tab-on") if k == tid else c.remove_class("tab-on")
        if tid == "wifi":
            self._refresh_wifi_async()
        elif tid == "bt":
            self._refresh_bt_async()
        else:
            self._refresh()
        if not self.gamescope_overlay and not self.collapsed:
            self.resize(1, 1)

    def _wire_touch_button(self, btn):
        """Fix GTK3 X11 XI2 passthrough touch: gamescope --default-touch-mode 4 delivers
        GDK_TOUCH_BEGIN/END directly to GtkButton without synthesizing ButtonPress, so
        GtkButton.clicked never fired! Wire TOUCH_BEGIN/END directly to btn.clicked()."""
        if getattr(btn, "_v60_touch_wired", False):
            return
        btn._v60_touch_wired = True
        btn.add_events(Gdk.EventMask.TOUCH_MASK)
        state = {"down": False, "start_y": 0.0, "moved": False}

        def on_touch(w, ev):
            if ev.type == Gdk.EventType.TOUCH_BEGIN:
                state["down"] = True
                state["start_y"] = ev.y_root
                state["moved"] = False
                w.set_state_flags(Gtk.StateFlags.ACTIVE, False)
                return False
            if ev.type == Gdk.EventType.TOUCH_UPDATE and state["down"]:
                if abs(ev.y_root - state["start_y"]) > 18:
                    state["moved"] = True
                    w.unset_state_flags(Gtk.StateFlags.ACTIVE)
                return False
            if ev.type in (Gdk.EventType.TOUCH_END, Gdk.EventType.TOUCH_CANCEL):
                was_down = state["down"]
                was_moved = state["moved"]
                state["down"] = False
                w.unset_state_flags(Gtk.StateFlags.ACTIVE)
                if was_down and not was_moved and ev.type == Gdk.EventType.TOUCH_END:
                    alloc = w.get_allocation()
                    if -28 <= ev.x <= alloc.width + 28 and -28 <= ev.y <= alloc.height + 28:
                        print(f"[v60-fsr-hub] TOUCH_CLICK '{w.get_label()}'", flush=True)
                        w.clicked()
                return True
            return False

        btn.connect("touch-event", on_touch)

    def _wire_touch_scroll(self, sc):
        """Enable direct 1-finger drag scrolling on ScrolledWindow under XI2 passthrough touch."""
        sc.add_events(Gdk.EventMask.TOUCH_MASK)
        st = {"last_y": None}

        def on_sc_touch(_w, ev):
            if ev.type == Gdk.EventType.TOUCH_BEGIN:
                st["last_y"] = ev.y_root
            elif ev.type == Gdk.EventType.TOUCH_UPDATE and st["last_y"] is not None:
                dy = st["last_y"] - ev.y_root
                st["last_y"] = ev.y_root
                vadj = sc.get_vadjustment()
                vadj.set_value(max(vadj.get_lower(), min(vadj.get_upper() - vadj.get_page_size(), vadj.get_value() + dy)))
            elif ev.type in (Gdk.EventType.TOUCH_END, Gdk.EventType.TOUCH_CANCEL):
                st["last_y"] = None
            return False

        sc.connect("touch-event", on_sc_touch)

    def _wire_touch_recursive(self, widget):
        if isinstance(widget, Gtk.Button):
            self._wire_touch_button(widget)
        if isinstance(widget, Gtk.Container):
            for child in widget.get_children():
                self._wire_touch_recursive(child)

    def _on_debug_event(self, _widget, event, tag):
        try:
            if tag in ("FOCUS_IN", "FOCUS_OUT"):
                print(f"[v60-fsr-hub] {tag}", flush=True)
        except Exception:
            pass
        return False

    def _return_to_plasma(self):
        subprocess.Popen(
            ["sudo", "-n", "/usr/local/sbin/v60-session-switch", "desktop"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        Gtk.main_quit()

    def _tag_gamescope_overlay(self, *_args):
        """Make gamescope switch REAL inputFocusWindow to this Hub in native touch passthrough
        mode (STEAM_TOUCH_CLICK_MODE=4) with a BLANK_CURSOR so ZERO mouse cursor appears!"""
        try:
            win = self.get_window()
            if not win:
                return False
            # Hide X11 mouse cursor completely on this window
            try:
                blank = Gdk.Cursor.new_for_display(self.get_display(), Gdk.CursorType.BLANK_CURSOR)
                win.set_cursor(blank)
            except Exception:
                pass
            xid = win.get_xid()
            disp = os.environ.get("DISPLAY", ":0")
            appid = os.environ.get("V60_HUB_APPID", "769")
            for atom, val in (
                ("STEAM_GAME", appid),
                ("STEAM_TOUCH_CLICK_MODE", "4"),
            ):
                subprocess.run(
                    ["xprop", "-display", disp, "-id", str(xid), "-f", atom, "32c", "-set", atom, str(val)],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=1.5,
                )
            subprocess.run(
                ["xprop", "-display", disp, "-root", "-f", "STEAM_TOUCH_CLICK_MODE", "32c", "-set", "STEAM_TOUCH_CLICK_MODE", "4"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=1.5,
            )
            win.focus(Gdk.CURRENT_TIME)
            print(f"[v60-fsr-hub] tagged xid={hex(xid)} disp={disp} appid={appid} touch=4(passthrough) cursor=BLANK", flush=True)
        except Exception:
            pass
        return False

    def _add_btn_card(self, parent, title, items, cb):
        card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
        card.get_style_context().add_class("fsr-card")
        lbl = Gtk.Label(label=title)
        lbl.set_xalign(0.0)
        lbl.get_style_context().add_class("fsr-sub")
        card.pack_start(lbl, False, False, 0)
        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
        row.set_homogeneous(True)
        btns = {}
        for key, text in items:
            b = Gtk.Button(label=text)
            b.get_style_context().add_class("f-btn")
            b.connect("clicked", lambda _w, k=key: cb(k))
            btns[key] = b
            row.pack_start(b, True, True, 0)
        card.pack_start(row, False, False, 0)
        parent.pack_start(card, False, False, 0)
        return btns

    def _set_collapsed(self, collapsed):
        self.collapsed = collapsed
        self.pill_btn.set_visible(collapsed)
        self.panel.set_visible(not collapsed)
        if not self.gamescope_overlay:
            self.resize(1, 1)

    def _apply(self, cmd, val):
        run_fsr(cmd, val)
        GLib.timeout_add(220, lambda: (self._refresh(), False)[1])

    def _refresh(self):
        if self.active_tab != "fsr":
            return True
        st = fetch_status()
        sctx = self.status_lbl.get_style_context()
        sctx.remove_class("fsr-status-on")
        sctx.remove_class("fsr-status-off")
        if st["gamescope_active"]:
            self.status_lbl.set_text(
                f"● Gamescope ({st['display']}) · GPU {st['gpu_mhz']} MHz · {st['skin_c']}°C"
            )
            sctx.add_class("fsr-status-on")
        else:
            self.status_lbl.set_text(
                f"○ Abre Steam/juego · GPU {st['gpu_mhz']} MHz · {st['skin_c']}°C"
            )
            sctx.add_class("fsr-status-off")

        for k, b in self.filter_btns.items():
            c = b.get_style_context()
            c.add_class("blue-on") if k == st["filter"] else c.remove_class("blue-on")
        for k, b in self.sharp_btns.items():
            c = b.get_style_context()
            c.add_class("blue-on") if k == str(st["sharpness"]) else c.remove_class("blue-on")
        for k, b in self.fps_btns.items():
            c = b.get_style_context()
            c.add_class("green-on") if k == str(st["fps_limit"]) else c.remove_class("green-on")
        for k, b in self.scaler_btns.items():
            c = b.get_style_context()
            c.add_class("blue-on") if k == st["scaler"] else c.remove_class("blue-on")
        for k, b in self.perf_btns.items():
            c = b.get_style_context()
            c.remove_class("green-on")
            c.remove_class("warn-on")
            if k == st["perf"]:
                c.add_class("warn-on" if k == "turbo" else "green-on")
        return True


def main():
    start_pill = "--pill" in sys.argv
    gs_overlay = "--gamescope-overlay" in sys.argv
    FsrHubWindow(start_collapsed=start_pill, gamescope_overlay=gs_overlay)
    Gtk.main()


if __name__ == "__main__":
    main()
EOF
chown root:root /usr/local/bin/v60-fsr-hub
chmod 0755 /usr/local/bin/v60-fsr-hub

cat > /usr/share/applications/v60-fsr-hub.desktop <<'EOF'
[Desktop Entry]
Name=Hub FSR (V60)
Comment=Control flotante en vivo de FSR, SGSR, Nitidez, FPS y GPU
Exec=/usr/local/bin/v60-fsr-hub --pill
Icon=preferences-desktop-display
Type=Application
Categories=Game;Utility;
Terminal=false
EOF
chmod 0644 /usr/share/applications/v60-fsr-hub.desktop

echo "=== 3. Integrate native '⚡ FSR' 4th tab into ${USER_HOME}/.local/bin/v60-float-hubd.py ==="
HUBD="${USER_HOME}/.local/bin/v60-float-hubd.py"
if [ -f "$HUBD" ]; then
    python3 - "$HUBD" <<'PY'
import pathlib, sys

p = pathlib.Path(sys.argv[1])
src = p.read_text(encoding="utf-8")

if '"fsr"' in src and "FILTRO EN VIVO (FSR / SGSR)" in src:
    print("v60-float-hubd.py already has FSR tab")
    sys.exit(0)

# 1. Add 4th tab button in tabs_row
old_tabs = 'for tid, tlbl in (("gamepad", tr("🎮 Mando")), ("keyboard", tr("⌨ Teclado")), ("telemetry", tr("📊 Monitor"))):'
new_tabs = 'for tid, tlbl in (("gamepad", tr("🎮 Mando")), ("keyboard", tr("⌨ Teclado")), ("telemetry", tr("📊 Monitor")), ("fsr", tr("⚡ FSR"))):'
assert old_tabs in src, "tabs_row pattern not found"
src = src.replace(old_tabs, new_tabs, 1)

# 2. Add FSR stack page right after telemetry stack page
old_tail = '        self.stack.add_named(p_tl, "telemetry")\n'
fsr_page = '''        self.stack.add_named(p_tl, "telemetry")

        # --- Section 4: Live FSR / SGSR / NIS / FPS / GPU Controls ---
        p_fsr = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        self.fsr_status_lbl = Gtk.Label(label=tr("Comprobando gamescope..."))
        self.fsr_status_lbl.set_xalign(0.0)
        self.fsr_status_lbl.get_style_context().add_class("menu-sub")
        p_fsr.pack_start(self.fsr_status_lbl, False, False, 0)

        def _fsr_card(title, items, cmd):
            card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
            card.get_style_context().add_class("menu-card")
            lb = Gtk.Label(label=tr(title))
            lb.set_xalign(0.0)
            lb.get_style_context().add_class("menu-sub")
            card.pack_start(lb, False, False, 0)
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
            row.set_homogeneous(True)
            btns = {}
            for k, txt in items:
                b = Gtk.Button(label=tr(txt))
                b.get_style_context().add_class("m-btn")
                b.connect("clicked", lambda _w, c=cmd, v=k: self._run_fsr(c, v))
                btns[k] = b
                row.pack_start(b, True, True, 0)
            card.pack_start(row, False, False, 0)
            p_fsr.pack_start(card, False, False, 0)
            return btns

        self.fsr_filter_btns = _fsr_card("FILTRO EN VIVO (FSR / SGSR)", [("fsr", "FSR"), ("sgsr", "SGSR"), ("nis", "NIS"), ("linear", "Lineal")], "filter")
        self.fsr_sharp_btns = _fsr_card("NITIDEZ (0-20)", [("0", "0"), ("5", "5"), ("10", "10"), ("15", "15"), ("20", "20")], "sharpness")
        self.fsr_fps_btns = _fsr_card("LÍMITE DE FPS", [("0", "Libre"), ("30", "30"), ("40", "40"), ("45", "45"), ("60", "60")], "fps")
        self.fsr_scaler_btns = _fsr_card("ESCALADO", [("fit", "Ajustar"), ("fill", "Llenar"), ("stretch", "Estirar"), ("integer", "Entero")], "scaler")
        self.fsr_perf_btns = _fsr_card("ENERGÍA / GPU", [("balanced", "Balanced"), ("performance", "Perf"), ("turbo", "Turbo")], "perf")
        self.stack.add_named(p_fsr, "fsr")
'''
assert old_tail in src, "telemetry stack end not found"
src = src.replace(old_tail, fsr_page, 1)

# 3. Add _run_fsr and _refresh_fsr helper methods right before _switch_tab
old_sw = '    def _switch_tab(self, tid):\n'
fsr_methods = '''    def _run_fsr(self, cmd, val):
        hub.run_bg(["/usr/local/bin/v60-fsr", cmd, val])
        GLib.timeout_add(250, lambda: (self._refresh_fsr(), False)[1])

    def _refresh_fsr(self):
        import json as _json
        st = {"gamescope_active": False, "display": "", "filter": "sgsr", "scaler": "fit", "sharpness": 5, "fps_limit": 0, "perf": "balanced", "gpu_mhz": 0}
        try:
            r = subprocess.run(["/usr/local/bin/v60-fsr", "status", "--json"], capture_output=True, text=True, timeout=1.5)
            if r.returncode == 0:
                st.update(_json.loads(r.stdout))
        except Exception:
            pass
        if st.get("gamescope_active"):
            self.fsr_status_lbl.set_text(f"● GAMESCOPE ({st['display']}) · GPU {st['gpu_mhz']}MHz")
        else:
            self.fsr_status_lbl.set_text(f"○ SIN GAMESCOPE · GPU {st['gpu_mhz']}MHz")
        for k, b in self.fsr_filter_btns.items():
            c = b.get_style_context()
            c.add_class("blue-on") if k == st.get("filter") else c.remove_class("blue-on")
        for k, b in self.fsr_sharp_btns.items():
            c = b.get_style_context()
            c.add_class("blue-on") if k == str(st.get("sharpness")) else c.remove_class("blue-on")
        for k, b in self.fsr_fps_btns.items():
            c = b.get_style_context()
            c.add_class("on") if k == str(st.get("fps_limit")) else c.remove_class("on")
        for k, b in self.fsr_scaler_btns.items():
            c = b.get_style_context()
            c.add_class("blue-on") if k == st.get("scaler") else c.remove_class("blue-on")
        for k, b in self.fsr_perf_btns.items():
            c = b.get_style_context()
            c.remove_class("on")
            c.remove_class("warn-on")
            if k == st.get("perf"):
                c.add_class("warn-on" if k == "turbo" else "on")

    def _switch_tab(self, tid):
'''
assert old_sw in src, "_switch_tab not found"
src = src.replace(old_sw, fsr_methods, 1)

# 4. Call _refresh_fsr() inside refresh_state() when FSR tab is open
old_dp_vis = '        self.dp_box.set_visible(hub.is_dp_connected())\n'
new_dp_vis = '        if self.active_tab == "fsr":\n            self._refresh_fsr()\n        self.dp_box.set_visible(hub.is_dp_connected())\n'
assert old_dp_vis in src, "dp_box.set_visible not found"
src = src.replace(old_dp_vis, new_dp_vis, 1)

p.write_text(src, encoding="utf-8")
print("Integrated ⚡ FSR 4th tab into v60-float-hubd.py OK")
PY
    chown "${USER_NAME}:${USER_NAME}" "$HUBD"
fi

update-desktop-database /usr/share/applications 2>/dev/null || true

# Disable LG Assistant key toggle in v60-mouse so Modo Raton never collides with Hub FSR
MOUSE_CFG="${USER_HOME}/.config/v60-mouse.json"
python3 - "$MOUSE_CFG" <<'PY'
import json, pathlib, sys
p = pathlib.Path(sys.argv[1])
p.parent.mkdir(parents=True, exist_ok=True)
data = {}
if p.is_file():
    try:
        data = json.loads(p.read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            data = {}
    except Exception:
        data = {}
data["assistant_key_toggle"] = False
p.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
PY
chown "${USER_NAME}:${USER_NAME}" "$MOUSE_CFG"
if [ -f /usr/local/sbin/mouse_touch.py ]; then
    sed -i 's/"assistant_key_toggle": True,/"assistant_key_toggle": False,/' /usr/local/sbin/mouse_touch.py
fi

echo "=== 4. Install /usr/local/bin/v60-mouse-close-pill (mini top '🖱 ✕' button while Modo Raton is active) ==="
cat > /usr/local/bin/v60-mouse-close-pill <<'EOF'
#!/usr/bin/env python3
"""Minimal top floating close button ('🖱 ✕') shown only while LG V60 Modo Ratón is active."""

import os
import socket
import sys

import gi
gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, GLib, Gtk

HAS_LAYER_SHELL = False
try:
    gi.require_version("GtkLayerShell", "0.1")
    from gi.repository import GtkLayerShell
    HAS_LAYER_SHELL = True
except Exception:
    HAS_LAYER_SHELL = False

STATE_PATH = "/run/v60-mouse.state"
SOCK_PATH = "/run/v60-mouse.sock"

CSS = b"""
window {
    background-color: transparent;
}
button.mouse-close-pill {
    background-image: none;
    box-shadow: none;
    text-shadow: none;
    -gtk-icon-shadow: none;
    outline: none;
    min-width: 0px;
    min-height: 0px;
    background-color: rgba(20, 24, 34, 0.92);
    border: 1.5px solid #FF453A;
    border-radius: 15px;
    color: #FF6961;
    font-size: 12px;
    font-weight: 800;
    padding: 4px 12px;
}
button.mouse-close-pill:hover {
    background-color: #4A151B;
    border-color: #FF6961;
    color: #FFFFFF;
}
button.mouse-close-pill:active {
    background-color: #FF453A;
    color: #FFFFFF;
}
"""


def is_mouse_active() -> bool:
    try:
        with open(STATE_PATH, "r", encoding="utf-8") as f:
            return f.read().strip() == "1"
    except OSError:
        return False


def turn_mouse_off():
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(1.5)
            s.connect(SOCK_PATH)
            s.sendall(b"off\n")
            s.recv(32)
    except OSError:
        pass


class MouseClosePill(Gtk.Window):
    def __init__(self):
        super().__init__(title="Cerrar Modo Ratón")
        self.shown = False
        self.set_decorated(False)
        self.set_resizable(False)
        self.set_keep_above(True)
        self.set_accept_focus(False)
        self.set_app_paintable(True)

        screen = self.get_screen()
        visual = screen.get_rgba_visual()
        if visual:
            self.set_visual(visual)

        if HAS_LAYER_SHELL and os.environ.get("WAYLAND_DISPLAY"):
            try:
                GtkLayerShell.init_for_window(self)
                GtkLayerShell.set_layer(self, GtkLayerShell.Layer.OVERLAY)
                GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.TOP, True)
                GtkLayerShell.set_margin(self, GtkLayerShell.Edge.TOP, 36)
                GtkLayerShell.set_exclusive_zone(self, 0)
                GtkLayerShell.set_keyboard_mode(self, GtkLayerShell.KeyboardMode.NONE)
            except Exception:
                pass

        prov = Gtk.CssProvider()
        prov.load_from_data(CSS)
        Gtk.StyleContext.add_provider_for_screen(screen, prov, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

        btn = Gtk.Button(label="🖱 ✕")
        btn.set_tooltip_text("Salir de Modo Ratón")
        btn.get_style_context().add_class("mouse-close-pill")
        btn.connect("clicked", self._on_close_click)
        self.add(btn)
        btn.show()

        self._poll_state()
        GLib.timeout_add(250, self._poll_state)

    def _on_close_click(self, _btn):
        turn_mouse_off()
        if self.shown:
            self.hide()
            self.shown = False

    def _poll_state(self):
        active = is_mouse_active()
        if active and not self.shown:
            self.show_all()
            self.shown = True
        elif not active and self.shown:
            self.hide()
            self.shown = False
        return True


def main():
    if not os.environ.get("WAYLAND_DISPLAY") and not os.environ.get("DISPLAY"):
        sys.exit(0)
    MouseClosePill()
    Gtk.main()


if __name__ == "__main__":
    main()
EOF
chown root:root /usr/local/bin/v60-mouse-close-pill
chmod 0755 /usr/local/bin/v60-mouse-close-pill

mkdir -p "${USER_HOME}/.config/systemd/user"
cat > "${USER_HOME}/.config/systemd/user/v60-mouse-close-pill.service" <<'EOF'
[Unit]
Description=V60 Modo Raton Floating Top Close Button
After=graphical-session.target
PartOf=graphical-session.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 /usr/local/bin/v60-mouse-close-pill
Restart=on-failure
RestartSec=2

[Install]
WantedBy=graphical-session.target
EOF
chown "${USER_NAME}:${USER_NAME}" "${USER_HOME}/.config/systemd/user/v60-mouse-close-pill.service"

echo "=== DONE install-v60-fsr-hub.sh ==="
