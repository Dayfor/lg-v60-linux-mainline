#!/usr/bin/env python3
"""V60 Hub Flotante Overlay Daemon: Multi-touch Virtual Gamepad, PC Keyboard & Tools (Wayland)."""

import math
import os
import signal
import socket
import threading

import cairo
import gi

gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, GLib, Gtk, GtkLayerShell  # noqa: E402

import v60_hub_common as hub  # noqa: E402
from v60_i18n import tr  # noqa: E402

HUB_CSS = b"""
window.transparent-bg {
    background-color: transparent;
    background-image: none;
}
box.hub-menu {
    background-color: rgba(12, 15, 22, 0.92);
    background-image: none;
    border: 1px solid rgba(255, 255, 255, 0.22);
    border-radius: 22px;
    padding: 12px;
}
box.menu-card {
    background-color: rgba(255, 255, 255, 0.04);
    background-image: none;
    border: 1px solid rgba(255, 255, 255, 0.09);
    border-radius: 14px;
    padding: 8px;
}
label.menu-title {
    color: #FFFFFF;
    font-weight: 800;
    font-size: 13px;
}
label.menu-sub {
    color: #9AA6BC;
    font-weight: 800;
    font-size: 10px;
}
button.tab-btn {
    background-color: rgba(28, 34, 48, 0.82);
    background-image: none;
    box-shadow: none;
    text-shadow: none;
    border: 1px solid rgba(255, 255, 255, 0.16);
    border-radius: 11px;
    color: #D2DAE8;
    font-size: 11px;
    font-weight: 700;
    padding: 5px 6px;
    min-height: 28px;
}
button.tab-btn.active {
    background-color: rgba(10, 132, 255, 0.85);
    background-image: none;
    border-color: #5AC8FA;
    color: #FFFFFF;
}
button.m-btn {
    background-color: rgba(28, 34, 48, 0.86);
    background-image: none;
    box-shadow: none;
    text-shadow: none;
    border: 1px solid rgba(255, 255, 255, 0.16);
    border-radius: 12px;
    color: #F2F2F7;
    font-size: 11px;
    font-weight: 700;
    padding: 6px 8px;
    min-height: 35px;
}
button.gear-btn {
    background-color: rgba(28, 34, 48, 0.90);
    background-image: none;
    box-shadow: none;
    text-shadow: none;
    border: 1px solid rgba(90, 200, 250, 0.35);
    border-radius: 12px;
    color: #5AC8FA;
    font-size: 16px;
    font-weight: 800;
    padding: 4px 10px;
    min-height: 35px;
    min-width: 44px;
}
button.m-btn.on {
    background-color: rgba(48, 209, 88, 0.28);
    background-image: none;
    border-color: #30D158;
    color: #D7FFE4;
}
button.m-btn.blue-on {
    background-color: rgba(10, 132, 255, 0.36);
    background-image: none;
    border-color: #5AC8FA;
    color: #FFFFFF;
}
button.m-btn.warn-on {
    background-color: rgba(255, 159, 10, 0.30);
    background-image: none;
    border-color: #FF9F0A;
    color: #FFE0AE;
}
button.close-btn {
    background-color: rgba(65, 22, 28, 0.88);
    background-image: none;
    box-shadow: none;
    text-shadow: none;
    border: 1px solid #FF453A;
    border-radius: 12px;
    color: #FF6961;
    font-size: 11px;
    font-weight: 800;
    padding: 6px 10px;
    min-height: 35px;
}
entry.picker-entry {
    background-color: rgba(24, 29, 42, 0.96);
    background-image: none;
    color: #FFFFFF;
    border: 1px solid rgba(90, 200, 250, 0.45);
    border-radius: 10px;
    padding: 6px 10px;
    font-size: 12px;
    font-weight: 700;
}
"""


def hex_to_rgba(hx, alpha=1.0):
    hx = hx.lstrip("#")
    if len(hx) == 3:
        hx = "".join(c * 2 for c in hx)
    try:
        r = int(hx[0:2], 16) / 255.0
        g = int(hx[2:4], 16) / 255.0
        b = int(hx[4:6], 16) / 255.0
        return r, g, b, alpha
    except Exception:
        return 0.04, 0.52, 1.0, alpha


def get_screen_size(win=None):
    disp = Gdk.Display.get_default()
    if disp:
        mon = None
        if win is not None and win.get_window() is not None:
            mon = disp.get_monitor_at_window(win.get_window())
        if mon is None:
            mon = disp.get_primary_monitor() or disp.get_monitor(0)
        if mon:
            g = mon.get_geometry()
            if g.width > 100 and g.height > 100:
                return g.width, g.height
    return 408, 928


def make_layer_win(win, fullscreen=False, accept_focus=False):
    win.set_app_paintable(True)
    win.get_style_context().add_class("transparent-bg")
    vis = win.get_screen().get_rgba_visual()
    if vis is not None:
        win.set_visual(vis)
    win.set_decorated(False)
    win.set_accept_focus(bool(accept_focus))
    GtkLayerShell.init_for_window(win)
    GtkLayerShell.set_layer(win, GtkLayerShell.Layer.OVERLAY)
    GtkLayerShell.set_keyboard_mode(
        win,
        GtkLayerShell.KeyboardMode.ON_DEMAND if accept_focus else GtkLayerShell.KeyboardMode.NONE,
    )
    if fullscreen:
        GtkLayerShell.set_exclusive_zone(win, -1)
        for edge in (
            GtkLayerShell.Edge.TOP,
            GtkLayerShell.Edge.BOTTOM,
            GtkLayerShell.Edge.LEFT,
            GtkLayerShell.Edge.RIGHT,
        ):
            GtkLayerShell.set_anchor(win, edge, True)
    else:
        GtkLayerShell.set_exclusive_zone(win, 0)
        GtkLayerShell.set_anchor(win, GtkLayerShell.Edge.TOP, True)
        GtkLayerShell.set_anchor(win, GtkLayerShell.Edge.LEFT, True)


class HubMenuWindow(Gtk.Window):
    """Compact 3-section Hub Popup (Gamepad / PC Keyboard / Utilities)."""

    def __init__(self, daemon):
        super().__init__()
        self.daemon = daemon
        self.active_tab = "gamepad"
        make_layer_win(self, fullscreen=False)

        self.root_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        self.root_box.get_style_context().add_class("hub-menu")
        self.add(self.root_box)
        self._build_ui()

    def _build_ui(self):
        for ch in list(self.root_box.get_children()):
            self.root_box.remove(ch)
            ch.destroy()

        sw, sh = get_screen_size()
        mw = min(max(276, sw - 24), 360 if sw < 600 else 420)
        self.root_box.set_size_request(mw, -1)

        # Top Action Bar (directly above Mando / Teclado / Monitor tabs)
        top_bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        b_off = Gtk.Button(label=tr("⏻ Cerrar Hub"))
        b_off.get_style_context().add_class("close-btn")
        b_off.connect("clicked", lambda *_: (self.daemon.set_menu(False), hub.run_bg(["/usr/local/bin/v60-float-hub-ctl", "off"])))
        b_app = Gtk.Button(label="⚙")
        b_app.get_style_context().add_class("gear-btn")
        b_app.connect("clicked", lambda *_: (self.daemon.set_menu(False), GLib.idle_add(lambda: (hub.open_hub_app(), False)[1])))
        b_cls = Gtk.Button(label=tr("Ocultar"))
        b_cls.get_style_context().add_class("m-btn")
        b_cls.connect("clicked", lambda *_: self.daemon.set_menu(False))
        top_bar.pack_start(b_off, True, True, 0)
        top_bar.pack_start(b_app, False, False, 0)
        top_bar.pack_start(b_cls, True, True, 0)
        self.root_box.pack_start(top_bar, False, False, 0)

        # 3 Section Tabs
        tabs_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        tabs_row.set_homogeneous(True)
        self.tab_btns = {}
        for tid, tlbl in (("gamepad", tr("🎮 Mando")), ("keyboard", tr("⌨ Teclado")), ("telemetry", tr("📊 Monitor")), ("fsr", tr("⚡ FSR"))):
            b = Gtk.Button(label=tlbl)
            b.get_style_context().add_class("tab-btn")
            b.connect("clicked", lambda _w, t=tid: self._switch_tab(t))
            self.tab_btns[tid] = b
            tabs_row.pack_start(b, True, True, 0)
        self.root_box.pack_start(tabs_row, False, False, 0)

        self.stack = Gtk.Stack()
        self.stack.set_homogeneous(False)
        self.root_box.pack_start(self.stack, False, False, 0)

        # --- Section 1: Gamepad & Profiles ---
        p_gp = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=7)
        c_prof = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
        c_prof.get_style_context().add_class("menu-card")
        l_p = Gtk.Label(label=tr("PERFIL DE MANDO"))
        l_p.set_xalign(0.0)
        l_p.get_style_context().add_class("menu-sub")
        c_prof.pack_start(l_p, False, False, 0)

        self.prof_grid = Gtk.Grid()
        self.prof_grid.set_row_spacing(5)
        self.prof_grid.set_column_spacing(5)
        self.prof_grid.set_column_homogeneous(True)
        c_prof.pack_start(self.prof_grid, False, False, 0)
        p_gp.pack_start(c_prof, False, False, 0)

        c_act = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
        c_act.get_style_context().add_class("menu-card")
        row_g_act = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=5)
        row_g_act.set_homogeneous(True)
        self.btn_vis = Gtk.Button(label=tr("Controles"))
        self.btn_vis.get_style_context().add_class("m-btn")
        self.btn_vis.connect("clicked", lambda *_: self.daemon.toggle_controls_visible())
        self.btn_edit = Gtk.Button(label=tr("Editar en pantalla"))
        self.btn_edit.get_style_context().add_class("m-btn")
        self.btn_edit.connect("clicked", lambda *_: self.daemon.start_edit_mode())
        self.btn_hud = Gtk.Button(label=tr("HUD"))
        self.btn_hud.get_style_context().add_class("m-btn")
        self.btn_hud.connect("clicked", lambda *_: self.daemon.toggle_hud())
        row_g_act.pack_start(self.btn_vis, True, True, 0)
        row_g_act.pack_start(self.btn_edit, True, True, 0)
        row_g_act.pack_start(self.btn_hud, True, True, 0)
        c_act.pack_start(row_g_act, False, False, 0)

        b_add_blank = Gtk.Button(label=tr("+ Tecla en blanco"))
        b_add_blank.get_style_context().add_class("m-btn")
        b_add_blank.get_style_context().add_class("blue-on")
        b_add_blank.connect("clicked", lambda *_: self.daemon.quick_add_blank_on_screen())
        c_act.pack_start(b_add_blank, False, False, 0)
        p_gp.pack_start(c_act, False, False, 0)

        c_sty = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
        c_sty.get_style_context().add_class("menu-card")
        l_st = Gtk.Label(label=tr("ESTILO DE BOTONES"))
        l_st.set_xalign(0.0)
        l_st.get_style_context().add_class("menu-sub")
        c_sty.pack_start(l_st, False, False, 0)
        self.style_grid = Gtk.Grid()
        self.style_grid.set_row_spacing(4)
        self.style_grid.set_column_spacing(4)
        self.style_grid.set_column_homogeneous(True)
        self.style_btns = {}
        for idx, (sid, slbl) in enumerate(hub.BUTTON_STYLES):
            b = Gtk.Button(label=tr(slbl))
            b.get_style_context().add_class("m-btn")
            b.connect("clicked", lambda _w, s=sid: self.daemon.select_style(s))
            self.style_btns[sid] = b
            self.style_grid.attach(b, idx % 2, idx // 2, 1, 1)
        c_sty.pack_start(self.style_grid, False, False, 0)
        p_gp.pack_start(c_sty, False, False, 0)
        self.stack.add_named(p_gp, "gamepad")

        # --- Section 2: PC Gaming Keyboard & Shortcuts ---
        p_kb = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        l_k = Gtk.Label(label=tr("TECLAS PC Y ATAJOS EN JUEGO"))
        l_k.set_xalign(0.0)
        l_k.get_style_context().add_class("menu-sub")
        p_kb.pack_start(l_k, False, False, 0)

        kb_rows = [
            [("Esc", ["esc"]), ("Tab", ["tab"]), ("Enter", ["enter"]), ("Space", ["space"])],
            [("Shift", ["shift"]), ("Ctrl", ["ctrl"]), ("Alt+Tab", ["alt", "tab"]), ("Alt+↵", ["alt", "enter"])],
            [("F1", ["f1"]), ("F4", ["f4"]), ("F5", ["f5"]), ("F11", ["f11"])],
            [("←", ["left"]), ("↑", ["up"]), ("↓", ["down"]), ("→", ["right"])],
        ]
        gk = Gtk.Grid()
        gk.set_row_spacing(5)
        gk.set_column_spacing(5)
        gk.set_column_homogeneous(True)
        for r_i, row_items in enumerate(kb_rows):
            for c_i, (klbl, seq) in enumerate(row_items):
                b = Gtk.Button(label=klbl)
                b.get_style_context().add_class("m-btn")
                b.connect("clicked", lambda _w, s=seq: self.daemon.send_pc_combo(s))
                gk.attach(b, c_i, r_i, 1, 1)
        p_kb.pack_start(gk, False, False, 0)

        row_kb2 = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        row_kb2.set_homogeneous(True)
        b_altf4 = Gtk.Button(label="Alt+F4")
        b_altf4.get_style_context().add_class("m-btn")
        b_altf4.connect("clicked", lambda *_: self.daemon.send_pc_combo(["alt", "f4"]))
        b_vkb = Gtk.Button(label=tr("Teclado Plasma"))
        b_vkb.get_style_context().add_class("m-btn")
        b_vkb.connect("clicked", lambda *_: (self.daemon.set_menu(False), hub.toggle_plasma_keyboard()))
        row_kb2.pack_start(b_altf4, True, True, 0)
        row_kb2.pack_start(b_vkb, True, True, 0)
        p_kb.pack_start(row_kb2, False, False, 0)

        b_kb_add = Gtk.Button(label=tr("+ Tecla en blanco"))
        b_kb_add.get_style_context().add_class("m-btn")
        b_kb_add.get_style_context().add_class("blue-on")
        b_kb_add.connect("clicked", lambda *_: self.daemon.quick_add_blank_on_screen())
        p_kb.pack_start(b_kb_add, False, False, 0)
        self.stack.add_named(p_kb, "keyboard")

        # --- Section 3: Dedicated Live Telemetry & HUD Section ---
        p_tl = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        l_tm = Gtk.Label(label=tr("MONITOR EN VIVO"))
        l_tm.set_xalign(0.0)
        l_tm.get_style_context().add_class("menu-sub")
        p_tl.pack_start(l_tm, False, False, 0)

        t_grid = Gtk.Grid()
        t_grid.set_row_spacing(5)
        t_grid.set_column_spacing(5)
        t_grid.set_column_homogeneous(True)
        self.tm_labels = {}
        for idx, (tk, tname) in enumerate((("cpu", "CPU"), ("gpu", "GPU"), ("ram", "RAM"), ("bat", tr("Batería")))):
            tile = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1)
            tile.get_style_context().add_class("m-btn")
            lt = Gtk.Label(label=tname)
            lt.set_xalign(0.0)
            lt.get_style_context().add_class("menu-sub")
            lv = Gtk.Label(label="--")
            lv.set_xalign(0.0)
            lv.get_style_context().add_class("menu-title")
            tile.pack_start(lt, False, False, 0)
            tile.pack_start(lv, False, False, 0)
            self.tm_labels[tk] = lv
            t_grid.attach(tile, idx % 2, idx // 2, 1, 1)
        p_tl.pack_start(t_grid, False, False, 0)

        l_hd = Gtk.Label(label=tr("MINI HUD EN PANTALLA"))
        l_hd.set_xalign(0.0)
        l_hd.get_style_context().add_class("menu-sub")
        p_tl.pack_start(l_hd, False, False, 0)

        hd_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=5)
        hd_row.set_homogeneous(True)
        self.btn_hud2 = Gtk.Button(label=tr("HUD"))
        self.btn_hud2.get_style_context().add_class("m-btn")
        self.btn_hud2.connect("clicked", lambda *_: self.daemon.toggle_hud())
        self.btn_hd_cmp = Gtk.Button(label=tr("Compacto"))
        self.btn_hd_cmp.get_style_context().add_class("m-btn")
        self.btn_hd_cmp.connect("clicked", lambda *_: self.daemon.set_hud_detail("compact"))
        self.btn_hd_ful = Gtk.Button(label=tr("Completo"))
        self.btn_hd_ful.get_style_context().add_class("m-btn")
        self.btn_hd_ful.connect("clicked", lambda *_: self.daemon.set_hud_detail("full"))
        hd_row.pack_start(self.btn_hud2, True, True, 0)
        hd_row.pack_start(self.btn_hd_cmp, True, True, 0)
        hd_row.pack_start(self.btn_hd_ful, True, True, 0)
        p_tl.pack_start(hd_row, False, False, 0)

        self.dp_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        l_dp = Gtk.Label(label=tr("SALIDA DISPLAYPORT / MONITOR"))
        l_dp.set_xalign(0.0)
        l_dp.get_style_context().add_class("menu-sub")
        self.dp_box.pack_start(l_dp, False, False, 0)
        dp_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=5)
        dp_row.set_homogeneous(True)
        for dm in ("720p60", "1080p60", "2k60", "4k30"):
            b = Gtk.Button(label=dm)
            b.get_style_context().add_class("m-btn")
            b.connect("clicked", lambda _w, m=dm: hub.set_dp_mode(m))
            dp_row.pack_start(b, True, True, 0)
        self.dp_box.pack_start(dp_row, False, False, 0)
        p_tl.pack_start(self.dp_box, False, False, 0)

        self.stack.add_named(p_tl, "telemetry")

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
        b_kill_g = Gtk.Button(label=tr("✕ Matar juego congelado"))
        b_kill_g.get_style_context().add_class("close-btn")
        b_kill_g.connect("clicked", lambda *_: hub.run_bg(["/usr/local/bin/v60-kill-game"]))
        p_fsr.pack_start(b_kill_g, False, False, 0)
        self.stack.add_named(p_fsr, "fsr")

    def _run_fsr(self, cmd, val):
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
        self.active_tab = tid
        self.stack.set_visible_child_name(tid)
        self.refresh_state()

    def refresh_telemetry_labels(self, snap):
        self.tm_labels["cpu"].set_text(f"{snap['cpu_pct']}% · {snap['cpu_temp']}°C")
        self.tm_labels["gpu"].set_text(f"{snap['gpu_pct']}% · {snap['gpu_mhz']}M")
        self.tm_labels["ram"].set_text(f"{snap['ram_used_gb']:.1f}/{snap['ram_tot_gb']:.0f}G")
        self.tm_labels["bat"].set_text(f"{snap['bat_pct']}% · {snap['pwr_w']:.1f}W")

    def refresh_state(self):
        self.refresh_telemetry_labels(self.daemon.last_snap)

        for tid, b in self.tab_btns.items():
            ctx = b.get_style_context()
            ctx.add_class("active") if tid == self.active_tab else ctx.remove_class("active")

        # Rebuild profile buttons
        for ch in list(self.prof_grid.get_children()):
            self.prof_grid.remove(ch)
            ch.destroy()
        profs = self.daemon.cfg.get("profiles", {})
        cur_p = self.daemon.cfg.get("active_profile", "xbox")
        for idx, (pid, pdata) in enumerate(profs.items()):
            b = Gtk.Button(label=tr(pdata.get("name", pid)))
            b.get_style_context().add_class("m-btn")
            if pid == cur_p:
                b.get_style_context().add_class("blue-on")
            b.connect("clicked", lambda _w, p=pid: self.daemon.select_profile(p))
            self.prof_grid.attach(b, idx % 2, idx // 2, 1, 1)
        self.prof_grid.show_all()

        # Toggles
        for btn, on, cls in (
            (self.btn_vis, self.daemon.cfg.get("controls_visible", True), "on"),
            (self.btn_edit, self.daemon.cfg.get("edit_mode", False), "warn-on"),
            (self.btn_hud, self.daemon.cfg.get("show_hud", True), "on"),
        ):
            c = btn.get_style_context()
            c.add_class(cls) if on else c.remove_class(cls)

        # HUD / Style
        show_hud = self.daemon.cfg.get("show_hud", True)
        hdet = self.daemon.cfg.get("hud_detail", "compact")
        for btn, on, cls in (
            (self.btn_hud2, show_hud, "on"),
            (self.btn_hd_cmp, hdet == "compact", "blue-on"),
            (self.btn_hd_ful, hdet == "full", "blue-on"),
        ):
            c = btn.get_style_context()
            c.add_class(cls) if on else c.remove_class(cls)

        cur_style = self.daemon.cfg.get("control_style", "white_glass")
        for sid, b in self.style_btns.items():
            c = b.get_style_context()
            c.add_class("blue-on") if sid == cur_style else c.remove_class("blue-on")

        if self.active_tab == "fsr":
            self._refresh_fsr()
        self.dp_box.set_visible(hub.is_dp_connected())
        self.position_on_screen()

    def position_on_screen(self):
        self.root_box.show_all()
        if not hub.is_dp_connected():
            self.dp_box.hide()
        _min_s, nat_s = self.root_box.get_preferred_size()
        sw, sh = get_screen_size()
        mw = max(240, nat_s.width)
        mh = max(180, nat_s.height)
        px = int(max(8, (sw - mw) / 2))
        py = int(hub.clamp(self.daemon.trigger_rect[1] + self.daemon.trigger_rect[3] + 10, 34, max(36, sh - mh - 42)))
        GtkLayerShell.set_margin(self, GtkLayerShell.Edge.LEFT, px)
        GtkLayerShell.set_margin(self, GtkLayerShell.Edge.TOP, py)


class ActionPickerWindow(Gtk.Window):
    """Searchable on-screen Key / Action / Label picker for blank & existing controls."""

    def __init__(self, daemon):
        super().__init__()
        self.daemon = daemon
        self.active_cat = "all"
        self.ctrl_id = None
        make_layer_win(self, fullscreen=False, accept_focus=True)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=7)
        box.get_style_context().add_class("hub-menu")
        self.box = box
        self.add(box)

        hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        self.lbl_title = Gtk.Label(label=tr("Asignar tecla o acción"))
        self.lbl_title.set_xalign(0.0)
        self.lbl_title.get_style_context().add_class("menu-title")
        b_x = Gtk.Button(label="✕")
        b_x.get_style_context().add_class("close-btn")
        b_x.connect("clicked", lambda *_: self.hide())
        hdr.pack_start(self.lbl_title, True, True, 0)
        hdr.pack_end(b_x, False, False, 0)
        box.pack_start(hdr, False, False, 0)

        self.search_entry = Gtk.SearchEntry()
        self.search_entry.set_placeholder_text(tr("Buscar tecla o acción..."))
        self.search_entry.get_style_context().add_class("picker-entry")
        self.search_entry.connect("search-changed", lambda *_: self._populate())
        box.pack_start(self.search_entry, False, False, 0)

        row_lbl = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        l_etq = Gtk.Label(label=tr("Etiqueta:"))
        l_etq.get_style_context().add_class("menu-sub")
        self.custom_lbl = Gtk.Entry()
        self.custom_lbl.set_max_length(6)
        self.custom_lbl.set_placeholder_text(tr("Auto"))
        self.custom_lbl.get_style_context().add_class("picker-entry")
        row_lbl.pack_start(l_etq, False, False, 0)
        row_lbl.pack_start(self.custom_lbl, True, True, 0)
        box.pack_start(row_lbl, False, False, 0)

        cats = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=5)
        cats.set_homogeneous(True)
        self.cat_btns = {}
        for cid, clbl in (("all", tr("Todas")), ("kbd", tr("Teclado")), ("xbox", tr("Mando")), ("mouse", tr("Ratón"))):
            b = Gtk.Button(label=clbl)
            b.get_style_context().add_class("tab-btn")
            b.connect("clicked", lambda _w, c=cid: self._set_cat(c))
            self.cat_btns[cid] = b
            cats.pack_start(b, True, True, 0)
        box.pack_start(cats, False, False, 0)

        sc = Gtk.ScrolledWindow()
        sc.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        sc.set_min_content_height(210)
        sc.set_max_content_height(280)
        self.res_grid = Gtk.Grid()
        self.res_grid.set_row_spacing(5)
        self.res_grid.set_column_spacing(5)
        self.res_grid.set_column_homogeneous(True)
        sc.add(self.res_grid)
        box.pack_start(sc, True, True, 0)

    def open_for(self, ctrl_id):
        self.ctrl_id = ctrl_id
        self.active_cat = "all"
        self.search_entry.set_text("")
        c = next((x for x in self.daemon._cur_controls() if x["id"] == ctrl_id), None)
        cur_l = c.get("label", "?") if c else "?"
        self.custom_lbl.set_text("" if cur_l == "?" else cur_l)
        sw, sh = get_screen_size()
        mw = min(max(276, sw - 20), 380)
        self.box.set_size_request(mw, -1)
        self._populate()
        self.box.show_all()
        _mn, nat_s = self.box.get_preferred_size()
        px = int(max(8, (sw - max(mw, nat_s.width)) / 2))
        py = int(max(24, (sh - max(280, nat_s.height)) / 2))
        GtkLayerShell.set_margin(self, GtkLayerShell.Edge.LEFT, px)
        GtkLayerShell.set_margin(self, GtkLayerShell.Edge.TOP, py)
        self.show()

    def _set_cat(self, cat):
        self.active_cat = cat
        self._populate()

    def _populate(self):
        for cid, b in self.cat_btns.items():
            ctx = b.get_style_context()
            ctx.add_class("active") if cid == self.active_cat else ctx.remove_class("active")
        for ch in list(self.res_grid.get_children()):
            self.res_grid.remove(ch)
            ch.destroy()
        matches = hub.search_actions(self.search_entry.get_text(), self.active_cat, tr_fn=tr)
        for idx, (bind, kind, _cat, short_lbl, disp) in enumerate(matches):
            b = Gtk.Button(label=f"{short_lbl} · {disp}")
            b.get_style_context().add_class("m-btn")
            b.connect("clicked", lambda _w, bd=bind, kd=kind, sl=short_lbl: self._pick(bd, kd, sl))
            self.res_grid.attach(b, idx % 2, idx // 2, 1, 1)
        self.res_grid.show_all()

    def _pick(self, bind, kind, short_lbl):
        lbl = self.custom_lbl.get_text().strip() or short_lbl
        self.hide()
        self.daemon.assign_control_action(self.ctrl_id, bind, kind, lbl)


class GamepadOverlayDaemon:
    def __init__(self):
        self.cfg = hub.load_cfg()
        self.gamepad = hub.VirtualGamepad()
        self.kbd = hub.VirtualKbdMouse()

        self.menu_open = False
        self.selected_cid = None
        self._prev_cpu = None
        self.last_snap, self._prev_cpu = hub.read_live_telemetry(self._prev_cpu)
        detail = self.cfg.get("hud_detail", "compact")
        self.hud_text = self.last_snap["full"] if detail == "full" else self.last_snap["compact"]
        self.trigger_rect = (160, 12, 88, 28)

        # Active multi-touch/mouse tracking: slot -> {cid, kind, bind, ...}
        self.active_slots = {}
        self.stick_vectors = {}  # cid -> (nx, ny) in -1..1
        self.dpad_states = {}    # cid -> (hx, hy)
        self.held_wasd = set()
        self.held_arrows = set()
        self._cam_vec = (0.0, 0.0)
        self._cam_timer = None
        self._edit_bar_rects = []

        self._load_css()
        self._build_canvas()
        self.menu_win = HubMenuWindow(self)
        self.picker_win = ActionPickerWindow(self)
        self._sync_virtual_devices()
        self._hook_screen()
        self._start_socket_server()
        GLib.timeout_add(1400, self._tick_hud)

    def _load_css(self):
        prov = Gtk.CssProvider()
        prov.load_from_data(HUB_CSS)
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), prov, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

    def _build_canvas(self):
        self.win = Gtk.Window()
        make_layer_win(self.win, fullscreen=True)
        self.area = Gtk.DrawingArea()
        self.area.add_events(
            Gdk.EventMask.TOUCH_MASK
            | Gdk.EventMask.BUTTON_PRESS_MASK
            | Gdk.EventMask.BUTTON_RELEASE_MASK
            | Gdk.EventMask.POINTER_MOTION_MASK
        )
        self.area.connect("draw", self._on_draw)
        self.area.connect("touch-event", self._on_touch)
        self.area.connect("button-press-event", self._on_btn_press)
        self.area.connect("motion-notify-event", self._on_motion)
        self.area.connect("button-release-event", self._on_btn_release)
        self.area.connect("grab-broken-event", self._on_grab_broken)
        self.win.add(self.area)
        self.win.show_all()
        GLib.idle_add(self._update_input_mask)

    def _on_grab_broken(self, _w, _ev):
        self._release_all_inputs()
        self.area.queue_draw()
        return False

    def _hook_screen(self):
        scr = Gdk.Screen.get_default()
        if scr:
            scr.connect("size-changed", lambda *_: GLib.idle_add(self._on_screen_changed))
        disp = Gdk.Display.get_default()
        if disp:
            disp.connect("monitor-added", lambda *_: GLib.idle_add(self._on_screen_changed))

    def _on_screen_changed(self):
        self._update_input_mask()
        self.area.queue_draw()
        if self.menu_open:
            self.menu_win.position_on_screen()
        return False

    def _cur_profile(self):
        profs = self.cfg.get("profiles", {})
        return profs.get(self.cfg.get("active_profile", "xbox")) or next(iter(profs.values()))

    def _cur_controls(self):
        return self._cur_profile().get("controls", [])

    def _sync_virtual_devices(self):
        mode = self._cur_profile().get("mode", "xbox")
        if mode in ("xbox", "hybrid"):
            self.gamepad.ensure_open()
        else:
            self.gamepad.close()
        self.kbd.ensure_open()

    def _trigger_geometry(self, sw, sh):
        tx = int(hub.clamp(self.cfg.get("trigger_xp", 0.50) * sw, 52, max(54, sw - 52)))
        ty = int(hub.clamp(self.cfg.get("trigger_yp", 0.03) * sh, 6, max(8, sh - 34)))
        if not self.cfg.get("show_hud", True):
            tw = 68
        elif self.cfg.get("hud_detail", "compact") == "full":
            tw = min(sw - 12, 268)
        else:
            tw = 156
        th = 26
        return (int(hub.clamp(tx - tw / 2, 6, max(8, sw - tw - 6))), ty, tw, th)

    def _ctrl_center_px(self, c, sw, sh):
        rad = self._ctrl_radius(c, sw, sh)
        cx = hub.clamp(c["xp"] * sw, rad + 8, max(rad + 10, sw - rad - 8))
        cy = hub.clamp(c["yp"] * sh, rad + 28, max(rad + 30, sh - rad - 8))
        return cx, cy

    @staticmethod
    def _ctrl_radius(c, sw, sh):
        base = float(c.get("size", 54))
        if sw < 480 and base > 64:
            base *= 0.80
        return base / 2.0

    def _update_input_mask(self):
        gdk_win = self.win.get_window()
        if not gdk_win:
            return False
        sw, sh = get_screen_size()
        self.trigger_rect = self._trigger_geometry(sw, sh)

        if self.menu_open or self.cfg.get("edit_mode"):
            reg = cairo.Region(cairo.RectangleInt(0, 0, sw, sh))
            gdk_win.input_shape_combine_region(reg, 0, 0)
            return False

        reg = cairo.Region()
        tx, ty, tw, th = self.trigger_rect
        reg.union(cairo.RectangleInt(tx - 4, ty - 4, tw + 8, th + 8))

        if self.cfg.get("controls_visible", True):
            for c in self._cur_controls():
                cx, cy = self._ctrl_center_px(c, sw, sh)
                r = int(self._ctrl_radius(c, sw, sh) + 8)
                reg.union(cairo.RectangleInt(int(cx - r), int(cy - r), r * 2, r * 2))

        gdk_win.input_shape_combine_region(reg, 0, 0)
        return False

    def _tick_hud(self):
        need_hud = bool(self.cfg.get("show_hud", True))
        need_tab = bool(self.menu_open and self.menu_win.active_tab == "telemetry")
        if need_hud or need_tab:
            self.last_snap, self._prev_cpu = hub.read_live_telemetry(self._prev_cpu)
            detail = self.cfg.get("hud_detail", "compact")
            self.hud_text = self.last_snap["full"] if detail == "full" else self.last_snap["compact"]
            if need_hud:
                tx, ty, tw, th = self.trigger_rect
                self.area.queue_draw_area(max(0, int(tx) - 6), max(0, int(ty) - 6), int(tw) + 12, int(th) + 12)
            if self.menu_open and need_tab:
                self.menu_win.refresh_telemetry_labels(self.last_snap)
        return True

    @staticmethod
    def _draw_pad_icon(cr, x, y):
        cr.new_path()
        cr.set_source_rgba(0.35, 0.78, 0.98, 0.92)
        cr.arc(x + 4, y + 6, 3.2, 0, 2 * math.pi)
        cr.new_sub_path()
        cr.arc(x + 11, y + 6, 3.2, 0, 2 * math.pi)
        cr.new_sub_path()
        cr.rectangle(x + 4, y + 3.2, 7, 5.2)
        cr.fill()
        cr.new_path()
        cr.set_source_rgba(0.05, 0.07, 0.12, 0.95)
        cr.rectangle(x + 2.7, y + 5.3, 2.6, 1.2)
        cr.rectangle(x + 3.4, y + 4.6, 1.2, 2.6)
        cr.fill()
        cr.new_path()
        cr.set_source_rgba(0.19, 0.82, 0.34, 0.95)
        cr.arc(x + 11.4, y + 5.9, 1.1, 0, 2 * math.pi)
        cr.fill()

    @staticmethod
    def _draw_tri(cr, cx, cy, sz, dx, dy):
        cr.new_path()
        if dy < 0:
            cr.move_to(cx, cy - sz)
            cr.line_to(cx - sz * 0.85, cy + sz * 0.65)
            cr.line_to(cx + sz * 0.85, cy + sz * 0.65)
        elif dy > 0:
            cr.move_to(cx, cy + sz)
            cr.line_to(cx - sz * 0.85, cy - sz * 0.65)
            cr.line_to(cx + sz * 0.85, cy - sz * 0.65)
        elif dx < 0:
            cr.move_to(cx - sz, cy)
            cr.line_to(cx + sz * 0.65, cy - sz * 0.85)
            cr.line_to(cx + sz * 0.65, cy + sz * 0.85)
        else:
            cr.move_to(cx + sz, cy)
            cr.line_to(cx - sz * 0.65, cy - sz * 0.85)
            cr.line_to(cx - sz * 0.65, cy + sz * 0.85)
        cr.close_path()
        cr.fill()

    def _on_draw(self, _widget, cr):
        sw, sh = get_screen_size()
        self.trigger_rect = self._trigger_geometry(sw, sh)

        edit_mode = bool(self.cfg.get("edit_mode", False))
        if edit_mode:
            cr.new_path()
            cr.set_source_rgba(0.0, 0.0, 0.0, 0.30)
            cr.paint()
            self._draw_edit_grid(cr, sw, sh)

        # Draw Trigger / HUD Pill (translucent glass)
        tx, ty, tw, th = self.trigger_rect
        r = th / 2.0
        cr.new_path()
        cr.arc(tx + tw - r, ty + r, r, -math.pi / 2, math.pi / 2)
        cr.arc(tx + r, ty + r, r, math.pi / 2, 3 * math.pi / 2)
        cr.close_path()
        if self.menu_open or edit_mode:
            cr.set_source_rgba(0.04, 0.52, 1.0, 0.70)
        else:
            cr.set_source_rgba(0.06, 0.08, 0.12, 0.45)
        cr.fill_preserve()
        cr.set_source_rgba(0.35, 0.78, 0.98, 0.50)
        cr.set_line_width(1.1)
        cr.stroke()

        self._draw_pad_icon(cr, tx + 9, ty + (th - 12) / 2.0)

        cr.new_path()
        cr.select_font_face("sans-serif", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
        cr.set_font_size(9.5)
        cr.set_source_rgba(1.0, 1.0, 1.0, 0.88)
        pill_txt = self.hud_text if self.cfg.get("show_hud", True) else "Hub"
        ext = cr.text_extents(pill_txt)
        cr.move_to(tx + 26 + max(0.0, (tw - 34 - ext.width) / 2.0), ty + (th + ext.height) / 2.0 - 1)
        cr.show_text(pill_txt)

        if not self.cfg.get("controls_visible", True) and not edit_mode:
            return False

        pressed_cids = {info["cid"] for info in self.active_slots.values() if info.get("cid")}
        style = self.cfg.get("control_style", "white_glass")
        g_op = float(self.cfg.get("global_opacity", 0.45))

        for c in self._cur_controls():
            cid = c["id"]
            cx, cy = self._ctrl_center_px(c, sw, sh)
            rad = self._ctrl_radius(c, sw, sh)
            op = hub.clamp((float(c.get("opacity", 0.45)) + g_op) / 2.0, 0.12, 0.95)
            pressed = cid in pressed_cids
            kind = c.get("kind", "button")
            selected = edit_mode and (cid == self.selected_cid)

            if style == "xbox_color":
                r_col, g_col, b_col, _ = hex_to_rgba(c.get("color", "#0A84FF"))
                base_fill = (r_col, g_col, b_col, op * 0.16)
                stroke_a = min(0.92, op + 0.25)
                lw = 1.6
            elif style == "cyan_neon":
                r_col, g_col, b_col = 0.35, 0.78, 0.98
                base_fill = (r_col, g_col, b_col, op * 0.10)
                stroke_a = min(0.92, op + 0.22)
                lw = 1.5
            elif style == "dark_glass":
                r_col, g_col, b_col = 1.0, 1.0, 1.0
                base_fill = (0.04, 0.06, 0.10, op * 0.42)
                stroke_a = min(0.92, op + 0.20)
                lw = 1.5
            elif style == "minimal_wire":
                r_col, g_col, b_col = 1.0, 1.0, 1.0
                base_fill = (1.0, 1.0, 1.0, 0.0)
                stroke_a = op * 0.85
                lw = 1.0
            else:  # white_glass (default: zero color, transparent interior)
                r_col, g_col, b_col = 1.0, 1.0, 1.0
                base_fill = (1.0, 1.0, 1.0, 0.02)
                stroke_a = min(0.92, op + 0.18)
                lw = 1.5

            if kind in ("lstick", "rstick"):
                cr.new_path()
                cr.arc(cx, cy, rad, 0, 2 * math.pi)
                if pressed:
                    cr.set_source_rgba(r_col, g_col, b_col, min(0.22, op * 0.25))
                else:
                    cr.set_source_rgba(*base_fill)
                cr.fill_preserve()
                cr.set_source_rgba(r_col, g_col, b_col, 0.95 if selected else stroke_a)
                cr.set_line_width(2.0 if selected else lw)
                cr.stroke()

                nx, ny = self.stick_vectors.get(cid, (0.0, 0.0))
                kx = cx + nx * (rad * 0.50)
                ky = cy + ny * (rad * 0.50)
                kr = rad * 0.38
                cr.new_path()
                cr.arc(kx, ky, kr, 0, 2 * math.pi)
                if pressed:
                    cr.set_source_rgba(r_col, g_col, b_col, min(0.45, op * 0.65))
                elif style == "dark_glass":
                    cr.set_source_rgba(0.06, 0.09, 0.14, op * 0.45)
                else:
                    cr.set_source_rgba(r_col, g_col, b_col, op * 0.14)
                cr.fill_preserve()
                cr.set_source_rgba(r_col, g_col, b_col, min(0.95, stroke_a + 0.12))
                cr.set_line_width(lw)
                cr.stroke()

                cr.new_path()
                cr.set_font_size(max(9.0, kr * 0.50))
                cr.set_source_rgba(r_col, g_col, b_col, min(0.95, stroke_a + 0.15))
                te = cr.text_extents(c["label"])
                cr.move_to(kx - te.width / 2.0, ky + te.height / 2.0)
                cr.show_text(c["label"])

            elif kind == "dpad":
                cr.new_path()
                cr.arc(cx, cy, rad, 0, 2 * math.pi)
                cr.set_source_rgba(*base_fill)
                cr.fill_preserve()
                cr.set_source_rgba(r_col, g_col, b_col, 0.95 if selected else stroke_a)
                cr.set_line_width(2.0 if selected else lw)
                cr.stroke()

                hx, hy = self.dpad_states.get(cid, (0, 0))
                tri_sz = max(4.5, rad * 0.15)
                for dx, dy, act in (
                    (0, -1, hy < 0), (0, 1, hy > 0), (-1, 0, hx < 0), (1, 0, hx > 0)
                ):
                    px = cx + dx * rad * 0.56
                    py = cy + dy * rad * 0.56
                    if act:
                        cr.new_path()
                        cr.arc(px, py, rad * 0.24, 0, 2 * math.pi)
                        cr.set_source_rgba(r_col, g_col, b_col, 0.35)
                        cr.fill()
                    cr.set_source_rgba(r_col, g_col, b_col, 0.95 if act else stroke_a)
                    self._draw_tri(cr, px, py, tri_sz, dx, dy)

            else:
                cr.new_path()
                cr.arc(cx, cy, rad, 0, 2 * math.pi)
                if pressed:
                    cr.set_source_rgba(r_col, g_col, b_col, min(0.45, op * 0.65))
                else:
                    cr.set_source_rgba(*base_fill)
                cr.fill_preserve()
                cr.set_source_rgba(r_col, g_col, b_col, 0.95 if (selected or pressed) else stroke_a)
                cr.set_line_width(2.5 if selected else lw)
                if c.get("bind") in ("none", "", None) and not selected:
                    cr.set_dash([4.0, 3.0])
                cr.stroke()
                cr.set_dash([])

                cr.new_path()
                cr.set_font_size(max(10.0, min(15.0, rad * 0.52)))
                cr.set_source_rgba(r_col, g_col, b_col, 0.98 if pressed else min(0.95, stroke_a + 0.15))
                te = cr.text_extents(c["label"])
                cr.move_to(cx - te.width / 2.0, cy + te.height / 2.0)
                cr.show_text(c["label"])

            if selected:
                cr.new_path()
                cr.arc(cx, cy, rad + 5, 0, 2 * math.pi)
                cr.set_source_rgba(1.0, 0.62, 0.04, 0.95)
                cr.set_line_width(2.0)
                cr.set_dash([5.0, 4.0])
                cr.stroke()
                cr.set_dash([])

        if edit_mode:
            self._draw_edit_bar(cr, sw, sh)
        return False

    def _draw_edit_grid(self, cr, sw, sh):
        snap_on = bool(self.cfg.get("snap_grid", True))
        step = float(self.cfg.get("grid_step", 0.05))
        for val, kind in hub.grid_lines(step):
            gx = val * sw
            gy = val * sh
            if kind == "center":
                cr.new_path()
                cr.set_source_rgba(0.35, 0.78, 0.98, 0.60)
                cr.set_line_width(1.4)
                cr.set_dash([6.0, 4.0])
                cr.move_to(gx, 0)
                cr.line_to(gx, sh)
                cr.move_to(0, gy)
                cr.line_to(sw, gy)
                cr.stroke()
            elif snap_on and kind == "quarter":
                cr.new_path()
                cr.set_source_rgba(1.0, 1.0, 1.0, 0.20)
                cr.set_line_width(0.9)
                cr.set_dash([3.0, 4.0])
                cr.move_to(gx, 0)
                cr.line_to(gx, sh)
                cr.move_to(0, gy)
                cr.line_to(sw, gy)
                cr.stroke()
            elif snap_on:
                cr.new_path()
                cr.set_source_rgba(1.0, 1.0, 1.0, 0.09)
                cr.set_line_width(0.75)
                cr.set_dash([])
                cr.move_to(gx, 0)
                cr.line_to(gx, sh)
                cr.move_to(0, gy)
                cr.line_to(sw, gy)
                cr.stroke()

        cr.set_dash([])
        # Center bullseye target
        cr.new_path()
        cr.set_source_rgba(0.35, 0.78, 0.98, 0.72)
        cr.set_line_width(1.3)
        cr.arc(sw / 2.0, sh / 2.0, 9.0, 0, 2 * math.pi)
        cr.stroke()

        # Dynamic alignment guides for selected button
        ctrls = self._cur_controls()
        sel_c = next((c for c in ctrls if c["id"] == self.selected_cid), None)
        if sel_c:
            ginfo = hub.alignment_guides(sel_c, ctrls)
            sx, sy = sel_c["xp"] * sw, sel_c["yp"] * sh
            if ginfo["center_x"] or ginfo["match_x"]:
                cr.new_path()
                cr.set_source_rgba(0.19, 0.82, 0.34, 0.88) if ginfo["center_x"] else cr.set_source_rgba(1.0, 0.62, 0.04, 0.85)
                cr.set_line_width(1.8)
                cr.set_dash([5.0, 3.0])
                cr.move_to(sx, 0)
                cr.line_to(sx, sh)
                cr.stroke()
            if ginfo["center_y"] or ginfo["match_y"]:
                cr.new_path()
                cr.set_source_rgba(0.19, 0.82, 0.34, 0.88) if ginfo["center_y"] else cr.set_source_rgba(1.0, 0.62, 0.04, 0.85)
                cr.set_line_width(1.8)
                cr.set_dash([5.0, 3.0])
                cr.move_to(0, sy)
                cr.line_to(sw, sy)
                cr.stroke()
            cr.set_dash([])

    @staticmethod
    def _round_rect(cr, x, y, w, h, r):
        r = min(r, w / 2.0, h / 2.0)
        cr.new_path()
        cr.arc(x + w - r, y + r, r, -math.pi / 2, 0)
        cr.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
        cr.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
        cr.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
        cr.close_path()

    def _draw_edit_bar(self, cr, sw, sh):
        self._edit_bar_rects.clear()
        bw = min(sw - 12, 356)
        bh = 108
        bx = (sw - bw) / 2.0
        by = sh - bh - 56 if (self.trigger_rect[1] < sh / 2.0) else 46

        sel_c = next((c for c in self._cur_controls() if c["id"] == self.selected_cid), None)
        if sel_c:
            tag = hub.short_bind_tag(sel_c.get("bind", ""))
            info_txt = f"{sel_c['label']} ({tr(tag)}) · X {int(round(sel_c['xp'] * 100))}% · Y {int(round(sel_c['yp'] * 100))}% · {sel_c['size']}px"
        else:
            info_txt = tr("Toca un botón o añade uno nuevo")
        cr.select_font_face("sans-serif", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
        cr.set_font_size(9.5)
        te = cr.text_extents(info_txt)
        pw = min(bw, max(160.0, te.width + 22.0))
        px = (sw - pw) / 2.0
        py = by - 25
        self._round_rect(cr, px, py, pw, 20, 10)
        cr.set_source_rgba(0.06, 0.08, 0.12, 0.90)
        cr.fill_preserve()
        cr.set_source_rgba(0.35, 0.78, 0.98, 0.75)
        cr.set_line_width(1.0)
        cr.stroke()
        cr.new_path()
        cr.set_source_rgba(1.0, 1.0, 1.0, 0.96)
        cr.move_to(px + (pw - te.width) / 2.0, py + 13.5)
        cr.show_text(info_txt)

        self._round_rect(cr, bx, by, bw, bh, 15)
        cr.set_source_rgba(0.07, 0.09, 0.14, 0.92)
        cr.fill_preserve()
        cr.set_source_rgba(1.0, 0.62, 0.04, 0.85)
        cr.set_line_width(1.4)
        cr.stroke()

        snap_on = bool(self.cfg.get("snap_grid", True))
        rows = [
            [
                ("add_blank", tr("+ Blanco")),
                ("assign", tr("🔍 Asignar")),
                ("del_ctrl", tr("✕ Quitar")),
            ],
            [
                ("sz_m", tr("Tam -")),
                ("sz_p", tr("Tam +")),
                ("op_m", tr("Opac -")),
                ("op_p", tr("Opac +")),
            ],
            [
                ("snap_tog", tr("⊞ Cuadrícula") if snap_on else tr("⊞ Libre")),
                ("done", tr("✓ Listo")),
            ],
        ]
        row_h = (bh - 16) / 3.0
        cr.select_font_face("sans-serif", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
        cr.set_font_size(9.8)
        for r_idx, items in enumerate(rows):
            slot_w = bw / len(items)
            for i, (aid, lbl) in enumerate(items):
                rx = bx + i * slot_w + 4
                ry = by + 5 + r_idx * (row_h + 3)
                rw = slot_w - 8
                rh = row_h - 1
                self._round_rect(cr, rx, ry, rw, rh, 9)
                if aid == "done":
                    cr.set_source_rgba(0.19, 0.82, 0.34, 0.88)
                elif aid == "del_ctrl":
                    cr.set_source_rgba(0.55, 0.14, 0.18, 0.88)
                elif aid in ("add_blank", "assign") or (aid == "snap_tog" and snap_on):
                    cr.set_source_rgba(0.04, 0.52, 1.0, 0.80)
                else:
                    cr.set_source_rgba(0.15, 0.18, 0.26, 0.92)
                cr.fill()
                cr.new_path()
                cr.set_source_rgba(1.0, 1.0, 1.0, 0.98)
                te = cr.text_extents(lbl)
                cr.move_to(rx + (rw - te.width) / 2.0, ry + (rh + te.height) / 2.0 - 1)
                cr.show_text(lbl)
                self._edit_bar_rects.append((aid, rx, ry, rw, rh))

    # ---------- Input Hit Testing & Multi-Touch Handling ----------

    def _hit_trigger(self, x, y):
        tx, ty, tw, th = self.trigger_rect
        return (tx - 6) <= x <= (tx + tw + 6) and (ty - 6) <= y <= (ty + th + 6)

    def _hit_control(self, x, y, sw, sh):
        if not self.cfg.get("controls_visible", True) and not self.cfg.get("edit_mode"):
            return None
        for c in reversed(self._cur_controls()):
            cx, cy = self._ctrl_center_px(c, sw, sh)
            rad = self._ctrl_radius(c, sw, sh) + 6.0
            if math.hypot(x - cx, y - cy) <= rad:
                return c
        return None

    def _slot_begin(self, slot, x, y):
        sw, sh = get_screen_size()

        if self.menu_open:
            self.set_menu(False)
            return

        if self.cfg.get("edit_mode"):
            for aid, rx, ry, rw, rh in self._edit_bar_rects:
                if rx <= x <= rx + rw and ry <= y <= ry + rh:
                    self._handle_edit_action(aid)
                    return

        if self._hit_trigger(x, y):
            self.active_slots[slot] = {"type": "trigger", "sx": x, "sy": y, "moved": False, "cid": None}
            return

        if self.cfg.get("edit_mode"):
            c = self._hit_control(x, y, sw, sh)
            if c:
                self.selected_cid = c["id"]
                cx, cy = self._ctrl_center_px(c, sw, sh)
                self.active_slots[slot] = {"type": "edit_drag", "cid": c["id"], "dx": cx - x, "dy": cy - y}
                self.area.queue_draw()
            return

        c = self._hit_control(x, y, sw, sh)
        if not c:
            return
        if self.cfg.get("haptic", True):
            hub.trigger_haptic(8)

        self.active_slots[slot] = {
            "type": "ctrl",
            "cid": c["id"],
            "kind": c["kind"],
            "bind": c["bind"],
            "size": c["size"],
        }
        self._apply_ctrl_touch(self.active_slots[slot], x, y, pressed=True, sw=sw, sh=sh)
        self.area.queue_draw()

    def _slot_update(self, slot, x, y):
        info = self.active_slots.get(slot)
        if not info:
            return
        sw, sh = get_screen_size()

        if info["type"] == "trigger":
            if math.hypot(x - info["sx"], y - info["sy"]) > 10:
                info["moved"] = True
            if info["moved"]:
                self.cfg["trigger_xp"] = round(hub.clamp(x / max(1, sw), 0.04, 0.96), 4)
                self.cfg["trigger_yp"] = round(hub.clamp((y - 14) / max(1, sh), 0.02, 0.92), 4)
                self.area.queue_draw()
            return

        if info["type"] == "edit_drag":
            cid = info["cid"]
            ctrls = self._cur_controls()
            for c in ctrls:
                if c["id"] == cid:
                    raw_x = (x + info["dx"]) / max(1, sw)
                    raw_y = (y + info["dy"]) / max(1, sh)
                    c["xp"], c["yp"] = hub.snap_position(raw_x, raw_y, self.cfg, ctrls, cid, lo_x=0.04, hi_x=0.96, lo_y=0.06, hi_y=0.94)
                    self.area.queue_draw()
                    break
            return

        if info["type"] == "ctrl":
            self._apply_ctrl_touch(info, x, y, pressed=True, sw=sw, sh=sh)
            self.area.queue_draw()

    def _slot_end(self, slot):
        info = self.active_slots.pop(slot, None)
        if not info:
            return
        if info["type"] == "trigger":
            if info["moved"]:
                self.cfg = hub.save_cfg(self.cfg)
                self._update_input_mask()
            else:
                self.set_menu(not self.menu_open)
            return
        if info["type"] == "edit_drag":
            self.cfg = hub.save_cfg(self.cfg)
            return
        if info["type"] == "ctrl":
            self._apply_ctrl_touch(info, 0, 0, pressed=False, sw=1, sh=1)
            self.area.queue_draw()

    def _apply_ctrl_touch(self, info, x, y, pressed, sw, sh):
        cid = info["cid"]
        kind = info["kind"]
        bind = info["bind"]

        if kind == "button":
            self._emit_button_bind(bind, pressed)
            return

        if kind in ("lstick", "rstick"):
            if not pressed:
                self.stick_vectors.pop(cid, None)
                nx, ny = 0.0, 0.0
            else:
                ctrl = next((c for c in self._cur_controls() if c["id"] == cid), None)
                if not ctrl:
                    return
                cx, cy = self._ctrl_center_px(ctrl, sw, sh)
                max_r = max(14.0, self._ctrl_radius(ctrl, sw, sh) * 0.90)
                dx = (x - cx) / max_r
                dy = (y - cy) / max_r
                mag = math.hypot(dx, dy)
                if mag > 1.0:
                    dx /= mag
                    dy /= mag
                    mag = 1.0
                dz = float(self.cfg.get("deadzone", 0.14))
                if mag < dz:
                    nx, ny = 0.0, 0.0
                else:
                    scale = (mag - dz) / max(0.01, 1.0 - dz)
                    nx = (dx / mag) * scale if mag > 0 else 0.0
                    ny = (dy / mag) * scale if mag > 0 else 0.0
                self.stick_vectors[cid] = (dx, dy)

            if bind == "xbox:lstick":
                self.gamepad.set_stick("lstick", nx, ny)
            elif bind == "xbox:rstick":
                self.gamepad.set_stick("rstick", nx, ny)
            elif bind in ("kbd:wasd", "kbd:arrows"):
                self._update_dir_keys(bind, nx, ny, thresh=0.32)
            elif bind == "mouse:cam":
                self._set_cam_vector(nx, ny)
            return

        if kind == "dpad":
            if not pressed:
                self.dpad_states.pop(cid, None)
                hx, hy = 0, 0
            else:
                ctrl = next((c for c in self._cur_controls() if c["id"] == cid), None)
                if not ctrl:
                    return
                cx, cy = self._ctrl_center_px(ctrl, sw, sh)
                dx = x - cx
                dy = y - cy
                rad = self._ctrl_radius(ctrl, sw, sh) * 0.32
                hx = -1 if dx < -rad else (1 if dx > rad else 0)
                hy = -1 if dy < -rad else (1 if dy > rad else 0)
                self.dpad_states[cid] = (hx, hy)

            if bind == "xbox:dpad":
                self.gamepad.set_hat(hx, hy)
            elif bind in ("kbd:wasd", "kbd:arrows"):
                self._update_dir_keys(bind, float(hx), float(hy), thresh=0.5)

    def _emit_button_bind(self, bind, pressed):
        if not bind or bind == "none":
            return
        if bind.startswith("xbox:"):
            btn = bind.split(":", 1)[1]
            if btn in ("LT", "RT"):
                self.gamepad.set_trigger(btn, 255 if pressed else 0)
            else:
                self.gamepad.set_button(btn, pressed)
        elif bind.startswith("key:") or bind.startswith("mouse:"):
            k = bind.split(":", 1)[1]
            self.kbd.set_key(k, pressed)
        elif bind.startswith("combo:") and pressed:
            parts = bind.split(":", 1)[1].split("+")
            self.kbd.tap_keys(parts)

    def _update_dir_keys(self, bind, nx, ny, thresh=0.35):
        if bind == "kbd:wasd":
            keymap = (("a", nx < -thresh), ("d", nx > thresh), ("w", ny < -thresh), ("s", ny > thresh))
            held = self.held_wasd
        else:
            keymap = (("left", nx < -thresh), ("right", nx > thresh), ("up", ny < -thresh), ("down", ny > thresh))
            held = self.held_arrows

        for k, want in keymap:
            if want and k not in held:
                held.add(k)
                self.kbd.set_key(k, True)
            elif not want and k in held:
                held.discard(k)
                self.kbd.set_key(k, False)

    def _set_cam_vector(self, nx, ny):
        self._cam_vec = (nx, ny)
        if abs(nx) > 0.01 or abs(ny) > 0.01:
            if self._cam_timer is None:
                self._cam_timer = GLib.timeout_add(16, self._cam_tick)
        else:
            if self._cam_timer is not None:
                GLib.source_remove(self._cam_timer)
                self._cam_timer = None

    def _cam_tick(self):
        nx, ny = self._cam_vec
        if abs(nx) < 0.01 and abs(ny) < 0.01:
            self._cam_timer = None
            return False
        sens = float(self.cfg.get("cam_sens", 14.0))
        self.kbd.move_rel(nx * sens, ny * sens)
        return True

    def _handle_edit_action(self, aid):
        if aid == "done":
            self.picker_win.hide()
            self.cfg["edit_mode"] = False
            self.selected_cid = None
            self.cfg = hub.save_cfg(self.cfg)
            self._update_input_mask()
            self.area.queue_draw()
            return

        if aid == "snap_tog":
            self.cfg["snap_grid"] = not bool(self.cfg.get("snap_grid", True))
            self.cfg = hub.save_cfg(self.cfg)
            self.area.queue_draw()
            return

        if aid == "add_blank":
            ctrls = self._cur_profile().setdefault("controls", [])
            if len(ctrls) < 24:
                nc = hub.new_blank_control(ctrls, kind="button", cfg=self.cfg)
                ctrls.append(nc)
                self.selected_cid = nc["id"]
                self.cfg = hub.save_cfg(self.cfg)
                self.area.queue_draw()
            return

        if not self.selected_cid:
            ctrls = self._cur_controls()
            if ctrls:
                self.selected_cid = ctrls[0]["id"]
        ctrls = self._cur_controls()
        c = next((x for x in ctrls if x["id"] == self.selected_cid), None)
        if not c:
            return
        if aid == "assign":
            self.picker_win.open_for(c["id"])
            return
        if aid == "del_ctrl":
            ctrls[:] = [x for x in ctrls if x["id"] != self.selected_cid]
            self.selected_cid = ctrls[0]["id"] if ctrls else None
        elif aid == "sz_m":
            c["size"] = hub.clamp(int(c["size"]) - 6, 36, 150)
        elif aid == "sz_p":
            c["size"] = hub.clamp(int(c["size"]) + 6, 36, 150)
        elif aid == "op_m":
            c["opacity"] = round(hub.clamp(float(c["opacity"]) - 0.10, 0.20, 0.95), 2)
        elif aid == "op_p":
            c["opacity"] = round(hub.clamp(float(c["opacity"]) + 0.10, 0.20, 0.95), 2)
        self.cfg = hub.save_cfg(self.cfg)
        self.area.queue_draw()

    # ---------- GTK Event Dispatch ----------

    def _on_touch(self, _w, ev):
        et = ev.get_event_type()
        slot = ev.get_event_sequence()
        if et == Gdk.EventType.TOUCH_BEGIN:
            self._slot_begin(slot, ev.touch.x, ev.touch.y)
        elif et == Gdk.EventType.TOUCH_UPDATE:
            self._slot_update(slot, ev.touch.x, ev.touch.y)
        elif et in (Gdk.EventType.TOUCH_END, Gdk.EventType.TOUCH_CANCEL):
            self._slot_end(slot)
        return True

    def _on_btn_press(self, _w, ev):
        if ev.button == 1:
            self._slot_begin("mouse", ev.x, ev.y)
        return True

    def _on_motion(self, _w, ev):
        if "mouse" in self.active_slots:
            self._slot_update("mouse", ev.x, ev.y)
        return True

    def _on_btn_release(self, _w, ev):
        if ev.button == 1:
            self._slot_end("mouse")
        return True

    # ---------- Control Methods ----------

    def set_menu(self, open_state):
        self.menu_open = bool(open_state)
        if self.menu_open:
            self.picker_win.hide()
            self.menu_win.refresh_state()
            self.menu_win.show()
        else:
            self.menu_win.hide()
        self._update_input_mask()
        self.area.queue_draw()

    def select_profile(self, pid):
        if pid in self.cfg.get("profiles", {}):
            self._release_all_inputs()
            self.cfg["active_profile"] = pid
            self.cfg = hub.save_cfg(self.cfg)
            self._sync_virtual_devices()
            self._update_input_mask()
            self.area.queue_draw()
            if self.menu_open:
                self.menu_win.refresh_state()

    def select_style(self, style_id):
        if style_id in hub.STYLE_LABELS:
            self.cfg["control_style"] = style_id
            self.cfg = hub.save_cfg(self.cfg)
            self.area.queue_draw()
            if self.menu_open:
                self.menu_win.refresh_state()

    def toggle_controls_visible(self):
        self._release_all_inputs()
        self.cfg["controls_visible"] = not self.cfg.get("controls_visible", True)
        self.cfg = hub.save_cfg(self.cfg)
        self._update_input_mask()
        self.area.queue_draw()
        if self.menu_open:
            self.menu_win.refresh_state()

    def toggle_hud(self):
        self.cfg["show_hud"] = not self.cfg.get("show_hud", True)
        self.cfg = hub.save_cfg(self.cfg)
        self._update_input_mask()
        self.area.queue_draw()
        if self.menu_open:
            self.menu_win.refresh_state()

    def set_hud_detail(self, detail):
        if detail in ("compact", "full"):
            self.cfg["hud_detail"] = detail
            self.cfg["show_hud"] = True
            self.cfg = hub.save_cfg(self.cfg)
            self.hud_text = self.last_snap["full"] if detail == "full" else self.last_snap["compact"]
            self._update_input_mask()
            self.area.queue_draw()
            if self.menu_open:
                self.menu_win.refresh_state()

    def start_edit_mode(self):
        self._release_all_inputs()
        self.cfg["controls_visible"] = True
        self.cfg["edit_mode"] = True
        self.cfg = hub.save_cfg(self.cfg)
        self.set_menu(False)

    def quick_add_blank_on_screen(self):
        self._release_all_inputs()
        ctrls = self._cur_profile().setdefault("controls", [])
        if len(ctrls) < 24:
            nc = hub.new_blank_control(ctrls, kind="button", cfg=self.cfg)
            ctrls.append(nc)
            self.selected_cid = nc["id"]
        self.cfg["controls_visible"] = True
        self.cfg["edit_mode"] = True
        self.cfg = hub.save_cfg(self.cfg)
        self.set_menu(False)

    def assign_control_action(self, cid, bind, kind, label):
        c = next((x for x in self._cur_controls() if x["id"] == cid), None)
        if not c:
            return
        c["bind"] = bind
        c["kind"] = kind
        c["label"] = (label.strip() or hub.short_label_for_bind(bind))[:6]
        if kind in ("lstick", "rstick", "dpad") and int(c.get("size", 56)) < 80:
            c["size"] = 106
        self.cfg = hub.save_cfg(self.cfg)
        self._sync_virtual_devices()
        self.area.queue_draw()

    def send_pc_combo(self, seq):
        if self.cfg.get("haptic", True):
            hub.trigger_haptic(8)
        self.kbd.tap_keys(seq)

    def _release_all_inputs(self):
        for slot in list(self.active_slots.keys()):
            info = self.active_slots.pop(slot, None)
            if info and info.get("type") == "ctrl":
                self._apply_ctrl_touch(info, 0, 0, pressed=False, sw=1, sh=1)
        self._set_cam_vector(0.0, 0.0)
        self.kbd.release_all()

    def reload_config(self):
        self._release_all_inputs()
        self.cfg = hub.load_cfg()
        self._sync_virtual_devices()
        self._update_input_mask()
        self.area.queue_draw()
        if self.menu_open:
            self.menu_win.refresh_state()
        return False

    def _start_socket_server(self):
        try:
            os.makedirs(os.path.dirname(hub.SOCK_PATH), exist_ok=True)
            if os.path.exists(hub.SOCK_PATH):
                os.unlink(hub.SOCK_PATH)
            srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            srv.bind(hub.SOCK_PATH)
            os.chmod(hub.SOCK_PATH, 0o600)
            srv.listen(8)
        except OSError:
            return

        def serve():
            while True:
                try:
                    conn, _ = srv.accept()
                except OSError:
                    break
                with conn:
                    cmd = conn.recv(128).decode("utf-8", errors="ignore").strip().lower()
                    if cmd == "ping":
                        conn.sendall(b"pong\n")
                    elif cmd == "status":
                        conn.sendall(b"1\n")
                    elif cmd == "reload":
                        GLib.idle_add(self.reload_config)
                        conn.sendall(b"ok\n")
                    elif cmd == "panel":
                        GLib.idle_add(lambda: (self.set_menu(True), False)[1])
                        conn.sendall(b"ok\n")
                    elif cmd == "toggle-panel":
                        GLib.idle_add(lambda: (self.set_menu(not self.menu_open), False)[1])
                        conn.sendall(b"ok\n")
                    elif cmd == "stop":
                        conn.sendall(b"bye\n")
                        GLib.idle_add(self.shutdown)
                        break
                    else:
                        conn.sendall(b"err\n")
            try:
                srv.close()
                if os.path.exists(hub.SOCK_PATH):
                    os.unlink(hub.SOCK_PATH)
            except OSError:
                pass

        threading.Thread(target=serve, daemon=True).start()

    def shutdown(self):
        self._release_all_inputs()
        if getattr(self, "_srv", None):
            try:
                self._srv.close()
            except OSError:
                pass
        try:
            if os.path.exists(hub.SOCK_PATH):
                os.unlink(hub.SOCK_PATH)
        except OSError:
            pass
        self.gamepad.close()
        self.kbd.close()
        self.picker_win.destroy()
        self.menu_win.destroy()
        self.win.destroy()
        Gtk.main_quit()
        return False


def main():
    os.environ.setdefault("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    os.environ.setdefault("WAYLAND_DISPLAY", "wayland-0")
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    d = GamepadOverlayDaemon()
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, d.shutdown)
    Gtk.main()


if __name__ == "__main__":
    main()
