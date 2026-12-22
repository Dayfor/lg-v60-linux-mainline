#!/usr/bin/env python3
"""V60 DisplayPort / HDMI Control — Native PyQt6 GUI (no terminal).

Supports all LG V60 ThinQ stock USB-C DisplayPort Alt Mode (DP 1.4 HBR3) capabilities:
- Resolutions up to 4K UHD (3840x2160@60/30), 2K QHD (2560x1440), Ultrawide (2560x1080),
  1080p FHD (60/120Hz), 720p HD, plus full live EDID mode selector.
- Modes: Desktop PC (with optional OLED blanking & built-in Touchpad toggle), Mirror, Extend, Phone-only.
- External monitor scale (0.75x..2.0x) and rotation (0/90/180/270 deg).
- HDMI/DisplayPort audio routing via wpctl / pactl (works even without pactl installed).
"""

import os
import re
import shutil
import subprocess
import sys

for _lp in ("/usr/local/lib/v60-python", os.path.expanduser("~/.local/lib/v60-python")):
    if os.path.isdir(_lp) and _lp not in sys.path:
        sys.path.insert(0, _lp)

from v60_i18n import tr, install_qt_translator

from PyQt6.QtCore import QRectF, Qt, QTimer
from PyQt6.QtGui import QColor, QPainter, QPen
from PyQt6.QtWidgets import (
    QApplication,
    QButtonGroup,
    QFrame,
    QGridLayout,
    QHBoxLayout,
    QLabel,
    QMainWindow,
    QPushButton,
    QScrollArea,
    QScroller,
    QVBoxLayout,
    QWidget,
)

uid = os.getuid()
os.environ.setdefault("XDG_RUNTIME_DIR", f"/run/user/{uid}")
os.environ.setdefault("WAYLAND_DISPLAY", "wayland-0")
os.environ.setdefault("DBUS_SESSION_BUS_ADDRESS", f"unix:path=/run/user/{uid}/bus")
os.environ.setdefault("QT_QPA_PLATFORM", "wayland")

ANSI_RE = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")
BACKLIGHT_PATH = "/sys/class/backlight/ae94000.dsi.0/brightness"
MAX_BACKLIGHT_PATH = "/sys/class/backlight/ae94000.dsi.0/max_brightness"
SAVED_BRI_PATH = os.path.join(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{uid}"), "v60-dp-saved-bri")

STOCK_PRESETS = [
    ("4K 60Hz", "3840×2160 @ 60", 3840, 2160, 60),
    ("4K 30Hz", "3840×2160 @ 30", 3840, 2160, 30),
    ("2K QHD", "2560×1440 @ 60", 2560, 1440, 60),
    ("Ultrawide", "2560×1080 @ 60", 2560, 1080, 60),
    ("1080p 60", "1920×1080 @ 60", 1920, 1080, 60),
    ("720p 60", "1280×720 @ 60", 1280, 720, 60),
]


def run_cmd(cmd, timeout=5.0):
    env = os.environ.copy()
    env["LC_ALL"] = "C.UTF-8"
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, env=env, timeout=timeout)
        return p.returncode, ANSI_RE.sub("", (p.stdout or "") + "\n" + (p.stderr or "")).strip()
    except Exception as exc:
        return 1, str(exc)


def read_int(path, default=0):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return int(f.read().strip())
    except Exception:
        return default


def write_backlight(val):
    try:
        with open(BACKLIGHT_PATH, "w", encoding="utf-8") as f:
            f.write(f"{int(val)}\n")
        return True
    except OSError:
        rc, _ = run_cmd(["brightnessctl", "set", str(int(val))])
        return rc == 0


def parse_outputs():
    _, out = run_cmd(["kscreen-doctor", "-o"])
    outputs, cur = {}, None
    for line in out.splitlines():
        m = re.match(r"^Output:\s+(\d+)\s+(\S+)", line.strip())
        if m:
            cur = m.group(2)
            outputs[cur] = {
                "id": m.group(1),
                "name": cur,
                "connected": False,
                "enabled": False,
                "rotation": "1",
                "scale": "1",
                "modes": [],
                "current_mode": None,
            }
            continue
        if not cur:
            continue
        s = line.strip()
        if s == "connected":
            outputs[cur]["connected"] = True
        elif s == "enabled":
            outputs[cur]["enabled"] = True
        elif s.startswith("Rotation:"):
            outputs[cur]["rotation"] = s.split(":", 1)[1].strip()
        elif s.startswith("Scale:"):
            outputs[cur]["scale"] = s.split(":", 1)[1].strip()
        elif s.startswith("Modes:"):
            for tok in s.split(":", 1)[1].split():
                mm = re.match(r"^(\d+):(\d+)x(\d+)@([0-9.]+)([*!]*)$", tok)
                if mm:
                    mid, w, h, hz, flags = mm.groups()
                    obj = {
                        "id": mid,
                        "w": int(w),
                        "h": int(h),
                        "hz": float(hz),
                        "current": "*" in flags,
                        "preferred": "!" in flags,
                    }
                    outputs[cur]["modes"].append(obj)
                    if "*" in flags:
                        outputs[cur]["current_mode"] = obj
    return outputs


def detect_hdmi_audio_active():
    if shutil.which("pactl"):
        rc, ds = run_cmd(["pactl", "get-default-sink"])
        if rc == 0:
            return "HDMI__HDMI__sink" in ds
    rc, ds = run_cmd(["wpctl", "inspect", "@DEFAULT_AUDIO_SINK@"])
    return rc == 0 and ("HDMI__HDMI__sink" in ds or "HDMI" in ds)


def switch_audio_route(to_tv: bool):
    if shutil.which("pactl"):
        prof = "HDMI" if to_tv else "HiFi (Headphones2, Mic, Speaker)"
        sink = (
            "alsa_output.platform-sound.HDMI__HDMI__sink"
            if to_tv
            else "effect_input.v60_speaker_dsp"
        )
        run_cmd(["pactl", "set-card-profile", "alsa_card.platform-sound", prof])
        run_cmd(["pactl", "set-default-sink", sink])
        return
    # Fallback via wpctl (when pulseaudio-utils/pactl is absent)
    rc, out = run_cmd(["wpctl", "status"])
    if rc != 0:
        return
    target_key = "HDMI" if to_tv else "effect_input.v60_speaker_dsp"
    for line in out.splitlines():
        if target_key in line:
            m = re.search(r"(\d+)\.", line)
            if m:
                run_cmd(["wpctl", "set-default", m.group(1)])
                return


QSS = """
QMainWindow, QWidget#root { background-color: #0E1117; color: #E6EDF3; font-family: 'Noto Sans', sans-serif; }
QFrame#card { background-color: #161B22; border-radius: 16px; border: 1px solid #262E3D; }
QFrame#optcard { background-color: #161B22; border-radius: 14px; border: 1px solid #262E3D; }
QFrame#optcard[active="true"] { background-color: #1A2639; border: 1.5px solid #58A6FF; }
QLabel#h1 { font-size: 21px; font-weight: 700; color: #F0F6FC; }
QLabel#sub { font-size: 12px; color: #8B949E; }
QLabel#sec { font-size: 11px; font-weight: 700; color: #8B949E; letter-spacing: 0.8px; }
QLabel#pill_ok { background-color: #133926; color: #56D364; border-radius: 12px; padding: 5px 11px; font-size: 11px; font-weight: 700; }
QLabel#pill_no { background-color: #3D1A1F; color: #FF7B72; border-radius: 12px; padding: 5px 11px; font-size: 11px; font-weight: 700; }
QPushButton#pillbtn { background-color: #1F2633; color: #C9D1D9; border-radius: 12px; padding: 10px 8px; font-size: 12px; font-weight: 600; border: 1px solid #303A4D; }
QPushButton#pillbtn:checked { background-color: #58A6FF; color: #0B1220; border: none; font-weight: 700; }
QPushButton#pillbtn:disabled { background-color: #141922; color: #525B68; border-color: #202734; }
QPushButton#actionbtn { background-color: #1D2D44; color: #79C0FF; border-radius: 12px; padding: 11px 12px; font-size: 12px; font-weight: 700; border: 1px solid #2D4A6E; }
QPushButton#actionbtn:pressed { background-color: #294162; }
"""


class MaterialSwitch(QPushButton):
    def __init__(self, checked=False):
        super().__init__()
        self.setCheckable(True)
        self.setChecked(checked)
        self.setFixedSize(48, 28)

    def paintEvent(self, _):
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.Antialiasing)
        on = self.isChecked()
        p.setBrush(QColor("#58A6FF" if on else "#2B3240"))
        p.setPen(QPen(QColor("#58A6FF" if on else "#4B5567"), 1.5))
        p.drawRoundedRect(QRectF(1, 1, 46, 26), 13, 13)
        p.setBrush(QColor("#0B1220" if on else "#8B949E"))
        p.setPen(Qt.PenStyle.NoPen)
        p.drawEllipse(QRectF(24 if on else 5, 4, 20, 20))


class ModeOptionCard(QFrame):
    def __init__(self, mode_obj, title, sub, active, on_click):
        super().__init__(objectName="optcard")
        self.mode_obj = mode_obj
        self.on_click = on_click
        self.setProperty("active", "true" if active else "false")
        lay = QHBoxLayout(self)
        lay.setContentsMargins(14, 11, 14, 11)
        tb = QVBoxLayout()
        tb.setSpacing(2)
        t1 = QLabel(title)
        t1.setStyleSheet("font-size:14px;font-weight:700;color:#F0F6FC;")
        t2 = QLabel(sub)
        t2.setStyleSheet("font-size:11px;color:#8B949E;")
        tb.addWidget(t1)
        tb.addWidget(t2)
        lay.addLayout(tb, 1)
        chk = QLabel("✓" if active else "")
        chk.setFixedSize(22, 22)
        chk.setAlignment(Qt.AlignmentFlag.AlignCenter)
        chk.setStyleSheet(
            "background:#58A6FF;color:#0B1220;border-radius:11px;font-weight:800;font-size:12px;"
            if active
            else "border:1.5px solid #4B5567;border-radius:11px;"
        )
        lay.addWidget(chk)

    def mousePressEvent(self, _):
        if self.on_click:
            self.on_click(self.mode_obj)


def dsi_logical_width(outputs, landscape: bool, scale_override: float | None = None) -> int:
    dsi = outputs.get("DSI-1", {})
    cur = dsi.get("current_mode") or {}
    phys_w = int(cur.get("w") or 1080)
    phys_h = int(cur.get("h") or 2460)
    try:
        sc = float(scale_override if scale_override is not None else (dsi.get("scale") or (1.5 if landscape else 2.0)))
    except (TypeError, ValueError):
        sc = 1.5 if landscape else 2.0
    span = max(phys_w, phys_h) if landscape else min(phys_w, phys_h)
    return max(360, int(round(span / max(0.5, sc))))


class DisplayPortWin(QMainWindow):
    def __init__(self):
        super().__init__()
        self.setWindowTitle(tr("V60 DisplayPort / HDMI"))
        self.outputs = {}
        self.ext_name = None
        self.scale_val = "1"
        self.ext_rot = "none"
        self.dmode = "desktop"
        self.setStyleSheet(QSS)

        sc = QScrollArea()
        sc.setWidgetResizable(True)
        sc.setFrameShape(QFrame.Shape.NoFrame)
        QScroller.grabGesture(sc.viewport(), QScroller.ScrollerGestureType.LeftMouseButtonGesture)
        root = QWidget(objectName="root")
        sc.setWidget(root)
        self.setCentralWidget(sc)
        lay = QVBoxLayout(root)
        lay.setContentsMargins(16, 14, 16, 22)
        lay.setSpacing(12)

        # Header
        hdr = QHBoxLayout()
        tl = QVBoxLayout()
        tl.setSpacing(2)
        tl.addWidget(QLabel(tr("V60 DisplayPort / HDMI"), objectName="h1"))
        self.sub_lbl = QLabel(tr("USB-C Alt Mode • DP 1.4 HBR3 (hasta 4K@60Hz)"), objectName="sub")
        tl.addWidget(self.sub_lbl)
        hdr.addLayout(tl, 1)
        self.conn_pill = QLabel(tr("● Desconectado"), objectName="pill_no")
        hdr.addWidget(self.conn_pill)
        b_rf = QPushButton("↻", objectName="pillbtn")
        b_rf.setFixedWidth(40)
        b_rf.clicked.connect(self.refresh)
        hdr.addWidget(b_rf)
        lay.addLayout(hdr)

        # Status summary card
        st_card = QFrame(objectName="card")
        st_lay = QVBoxLayout(st_card)
        st_lay.setContentsMargins(14, 10, 14, 10)
        st_lay.setSpacing(4)
        self.info_lbl = QLabel(tr("Conecta un monitor o TV por USB-C DisplayPort / HDMI."), objectName="sub")
        self.info_lbl.setWordWrap(True)
        st_lay.addWidget(self.info_lbl)
        lay.addWidget(st_card)

        # Quick toggles (Audio HDMI, Móvil Horizontal, Apagar OLED)
        sw_grid = QGridLayout()
        sw_grid.setSpacing(8)
        self.sw_audio = self._make_switch(tr("Audio TV (HDMI)"), False, lambda: self._set_audio(self.sw_audio[1].isChecked()))
        self.sw_land = self._make_switch(tr("Móvil Horizontal"), False, self.on_toggle_landscape)
        self.sw_oled = self._make_switch(tr("Apagar OLED (PC)"), False, self.on_toggle_oled)
        sw_grid.addWidget(self.sw_audio[0], 0, 0)
        sw_grid.addWidget(self.sw_land[0], 0, 1)
        sw_grid.addWidget(self.sw_oled[0], 1, 0)

        self.btn_touchpad = QPushButton(tr("Modo Touchpad (Ratón)"), objectName="actionbtn")
        self.btn_touchpad.clicked.connect(self.on_toggle_touchpad)
        sw_grid.addWidget(self.btn_touchpad, 1, 1)
        lay.addLayout(sw_grid)

        # Display Mode (LG Desktop / Mirror / Extend / Phone only)
        lay.addWidget(QLabel(tr("MODO DE PANTALLA"), objectName="sec"))
        dm_row = QHBoxLayout()
        dm_row.setSpacing(6)
        self.dm_grp = QButtonGroup(self)
        for idx, (lbl, key) in enumerate([
            (tr("Escritorio PC"), "desktop"),
            (tr("Espejo"), "mirror"),
            (tr("Extendido"), "extend"),
            (tr("Solo Móvil"), "phone"),
        ]):
            b = QPushButton(lbl, objectName="pillbtn")
            b.setCheckable(True)
            if idx == 0:
                b.setChecked(True)
            b.clicked.connect(lambda _, k=key: self.set_display_mode(k))
            self.dm_grp.addButton(b, idx)
            dm_row.addWidget(b)
        lay.addLayout(dm_row)

        # External scale
        lay.addWidget(QLabel(tr("ESCALA DEL MONITOR EXTERNO"), objectName="sec"))
        sc_row = QHBoxLayout()
        sc_row.setSpacing(6)
        self.sc_grp = QButtonGroup(self)
        for idx, s in enumerate(("0.75", "1", "1.25", "1.5", "2")):
            b = QPushButton(f"{s}x", objectName="pillbtn")
            b.setCheckable(True)
            if s == "1":
                b.setChecked(True)
            b.clicked.connect(lambda _, ss=s: self.set_scale(ss))
            self.sc_grp.addButton(b, idx)
            sc_row.addWidget(b)
        lay.addLayout(sc_row)

        # External rotation
        lay.addWidget(QLabel(tr("ROTACIÓN DEL MONITOR EXTERNO"), objectName="sec"))
        rot_row = QHBoxLayout()
        rot_row.setSpacing(6)
        self.rot_grp = QButtonGroup(self)
        for idx, (lbl, rkey) in enumerate([("0°", "none"), ("90°", "left"), ("180°", "inverted"), ("270°", "right")]):
            b = QPushButton(lbl, objectName="pillbtn")
            b.setCheckable(True)
            if rkey == "none":
                b.setChecked(True)
            b.clicked.connect(lambda _, rk=rkey: self.set_ext_rotation(rk))
            self.rot_grp.addButton(b, idx)
            rot_row.addWidget(b)
        lay.addLayout(rot_row)

        # Quick stock presets (DP 1.4 HBR3: 4K60, 4K30, 2K, Ultrawide, 1080p, 720p)
        lay.addWidget(QLabel(tr("PRESETS RÁPIDOS LG V60 (DP 1.4 HBR3)"), objectName="sec"))
        pr_grid = QGridLayout()
        pr_grid.setSpacing(6)
        self.preset_btns = []
        for idx, (title, sub, pw, ph, phz) in enumerate(STOCK_PRESETS):
            b = QPushButton(f"{title}\n{sub}", objectName="pillbtn")
            b.setMinimumHeight(46)
            b.clicked.connect(lambda _, w=pw, h=ph, hz=phz: self.apply_preset(w, h, hz))
            pr_grid.addWidget(b, idx // 3, idx % 3)
            self.preset_btns.append((b, pw, ph, phz))
        lay.addLayout(pr_grid)

        # Full EDID modes list
        lay.addWidget(QLabel(tr("TODAS LAS RESOLUCIONES EDID DEL MONITOR"), objectName="sec"))
        self.modes_box = QVBoxLayout()
        self.modes_box.setSpacing(8)
        lay.addLayout(self.modes_box)
        lay.addStretch(1)

        self.auto_timer = QTimer(self)
        self.auto_timer.timeout.connect(self.refresh)
        self.auto_timer.start(4000)
        self.refresh()

    def _make_switch(self, title, checked, cb):
        f = QFrame(objectName="card")
        l = QHBoxLayout(f)
        l.setContentsMargins(12, 10, 12, 10)
        lbl = QLabel(title)
        lbl.setStyleSheet("font-size:12px;font-weight:600;color:#E6EDF3;")
        sw = MaterialSwitch(checked)
        sw.clicked.connect(cb)
        l.addWidget(lbl, 1)
        l.addWidget(sw)
        return f, sw

    def _set_audio(self, to_tv):
        switch_audio_route(to_tv)
        QTimer.singleShot(600, self.refresh)

    def on_toggle_oled(self):
        blank = self.sw_oled[1].isChecked()
        if blank:
            cur = read_int(BACKLIGHT_PATH, 0)
            if cur > 0:
                try:
                    with open(SAVED_BRI_PATH, "w", encoding="utf-8") as f:
                        f.write(f"{cur}\n")
                except OSError:
                    pass
            write_backlight(0)
        else:
            prev = read_int(SAVED_BRI_PATH, 0)
            if prev <= 0:
                prev = max(100, read_int(MAX_BACKLIGHT_PATH, 255) // 2)
            write_backlight(prev)

    def on_toggle_touchpad(self):
        if shutil.which("v60-mouse-ctl"):
            run_cmd(["v60-mouse-ctl", "toggle"])
        else:
            self.info_lbl.setText(tr("Instala el módulo 'mouse' (install-v60-apps.sh mouse) para usar el Touchpad táctil."))

    def on_toggle_landscape(self):
        land = self.sw_land[1].isChecked()
        rot = "right" if land else "none"
        args = ["kscreen-doctor", "output.DSI-1.enable", f"output.DSI-1.rotation.{rot}", "output.DSI-1.position.0,0"]
        if self.ext_name and self.dmode != "mirror":
            dsi_w = dsi_logical_width(self.outputs, land)
            args.append(f"output.{self.ext_name}.position.{dsi_w},0")
        run_cmd(args)
        QTimer.singleShot(350, self.refresh)

    def set_scale(self, s):
        self.scale_val = s
        if self.ext_name and self.outputs.get(self.ext_name, {}).get("current_mode"):
            self.apply_mode(self.outputs[self.ext_name]["current_mode"])

    def set_ext_rotation(self, rkey):
        self.ext_rot = rkey
        if self.ext_name:
            run_cmd(["kscreen-doctor", f"output.{self.ext_name}.rotation.{rkey}"])
            QTimer.singleShot(350, self.refresh)

    def set_display_mode(self, mode_key):
        self.dmode = mode_key
        if mode_key == "phone":
            self.sw_oled[1].setChecked(False)
            self.on_toggle_oled()
            args = ["kscreen-doctor", "output.DSI-1.enable", "output.DSI-1.rotation.none", "output.DSI-1.scale.2.65", "output.DSI-1.position.0,0"]
            if self.ext_name:
                args.append(f"output.{self.ext_name}.disable")
            run_cmd(args)
            QTimer.singleShot(400, self.refresh)
            return
        if not self.ext_name:
            return
        if mode_key == "mirror":
            run_cmd([
                "kscreen-doctor",
                f"output.{self.ext_name}.enable",
                f"output.{self.ext_name}.position.0,0",
                "output.DSI-1.enable",
                "output.DSI-1.position.0,0",
            ])
        elif mode_key == "desktop":
            self.sw_land[1].setChecked(True)
            dsi_w = dsi_logical_width(self.outputs, True, scale_override=1.5)
            run_cmd([
                "kscreen-doctor",
                "output.DSI-1.enable",
                "output.DSI-1.rotation.right",
                "output.DSI-1.scale.1.5",
                "output.DSI-1.position.0,0",
                f"output.{self.ext_name}.enable",
                f"output.{self.ext_name}.scale.{self.scale_val}",
                f"output.{self.ext_name}.rotation.{self.ext_rot}",
                f"output.{self.ext_name}.position.{dsi_w},0",
            ])
        else:
            dsi_w = dsi_logical_width(self.outputs, False, scale_override=2.0)
            run_cmd([
                "kscreen-doctor",
                "output.DSI-1.enable",
                "output.DSI-1.rotation.none",
                "output.DSI-1.scale.2.0",
                "output.DSI-1.position.0,0",
                f"output.{self.ext_name}.enable",
                f"output.{self.ext_name}.scale.{self.scale_val}",
                f"output.{self.ext_name}.rotation.{self.ext_rot}",
                f"output.{self.ext_name}.position.{dsi_w},0",
            ])
        QTimer.singleShot(400, self.refresh)

    def apply_preset(self, w, h, hz):
        if not self.ext_name:
            return
        modes = self.outputs.get(self.ext_name, {}).get("modes", [])
        best = None
        for m in modes:
            if m["w"] == w and m["h"] == h and abs(m["hz"] - hz) <= 2.5:
                best = m
                break
        if best is None:
            for m in modes:
                if m["w"] == w and m["h"] == h:
                    best = m
                    break
        if best:
            self.apply_mode(best)

    def apply_mode(self, m):
        if not self.ext_name or not m:
            return
        land = self.sw_land[1].isChecked()
        rot = "right" if land else "none"
        pos = "0,0" if self.dmode == "mirror" else f"{dsi_logical_width(self.outputs, land)},0"
        run_cmd([
            "kscreen-doctor",
            f"output.{self.ext_name}.enable",
            f"output.{self.ext_name}.mode.{m['id']}",
            f"output.{self.ext_name}.scale.{self.scale_val}",
            f"output.{self.ext_name}.rotation.{self.ext_rot}",
            f"output.{self.ext_name}.position.{pos}",
            "output.DSI-1.enable",
            f"output.DSI-1.rotation.{rot}",
            "output.DSI-1.position.0,0",
        ])
        QTimer.singleShot(450, self.refresh)

    def refresh(self):
        self.outputs = parse_outputs()
        self.sw_audio[1].setChecked(detect_hdmi_audio_active())
        self.sw_land[1].setChecked(self.outputs.get("DSI-1", {}).get("rotation") in ("2", "8"))
        self.sw_oled[1].setChecked(read_int(BACKLIGHT_PATH, 1) == 0)

        while self.modes_box.count():
            it = self.modes_box.takeAt(0)
            if it.widget():
                it.widget().deleteLater()

        self.ext_name = next((n for n, i in self.outputs.items() if n != "DSI-1" and i["connected"]), None)
        if not self.ext_name:
            self.conn_pill.setObjectName("pill_no")
            self.conn_pill.setText(tr("● Desconectado"))
            self.conn_pill.style().unpolish(self.conn_pill)
            self.conn_pill.style().polish(self.conn_pill)
            self.sub_lbl.setText(tr("Sin monitor externo • USB-C DP 1.4 HBR3 listo"))
            self.info_lbl.setText(tr("Conecta un cable o hub USB-C a HDMI/DisplayPort para activar 4K@60Hz, Escritorio PC y audio HDMI."))
            for b, *_ in self.preset_btns:
                b.setEnabled(False)
            return

        ext = self.outputs[self.ext_name]
        cur = ext.get("current_mode")
        cur_txt = f"{cur['w']}×{cur['h']} @ {cur['hz']:.0f}Hz" if cur else tr("Modo automático")
        self.conn_pill.setObjectName("pill_ok")
        self.conn_pill.setText(tr("● Conectado"))
        self.conn_pill.style().unpolish(self.conn_pill)
        self.conn_pill.style().polish(self.conn_pill)
        self.sub_lbl.setText(tr("{ext} • {cur} • DP 1.4 Alt Mode", ext=self.ext_name, cur=cur_txt))
        self.info_lbl.setText(
            tr("Monitor activo: {ext} ({cur}) · {n} modos EDID detectados.", ext=self.ext_name, cur=cur_txt, n=len(ext['modes']))
        )

        modes = ext.get("modes", [])
        for b, pw, ph, phz in self.preset_btns:
            avail = any(m["w"] == pw and m["h"] == ph and abs(m["hz"] - phz) <= 2.5 for m in modes)
            b.setEnabled(avail)

        seen = set()
        for m in sorted(modes, key=lambda x: (x["w"] * x["h"], x["hz"]), reverse=True):
            sig = (m["w"], m["h"], round(m["hz"]))
            if sig in seen and not m["current"]:
                continue
            seen.add(sig)
            if m["w"] >= 3840:
                tag = "4K UHD"
            elif m["w"] == 2560 and m["h"] == 1080:
                tag = "Ultrawide 21:9"
            elif m["w"] >= 2560:
                tag = "2K QHD"
            elif m["w"] >= 1920:
                tag = "1080p FHD"
            else:
                tag = "720p HD"
            sub = f"{tag} • {m['hz']:.2f} Hz" + (tr(" • Activo") if m["current"] else (tr(" • Preferido") if m["preferred"] else ""))
            self.modes_box.addWidget(
                ModeOptionCard(m, f"{m['w']} × {m['h']} @ {m['hz']:.0f}Hz", sub, m["current"], self.apply_mode)
            )


if __name__ == "__main__":
    if "--cli-landscape" in sys.argv:
        outs = parse_outputs()
        dsi_w = dsi_logical_width(outs, True, scale_override=1.5)
        args = ["kscreen-doctor", "output.DSI-1.enable", "output.DSI-1.rotation.right", "output.DSI-1.scale.1.5", "output.DSI-1.position.0,0"]
        for n, i in outs.items():
            if n != "DSI-1" and i["connected"]:
                args += [f"output.{n}.enable", f"output.{n}.position.{dsi_w},0"]
        run_cmd(args)
        sys.exit(0)
    app = QApplication(sys.argv)
    install_qt_translator(app)
    w = DisplayPortWin()
    w.showMaximized()
    sys.exit(app.exec())
