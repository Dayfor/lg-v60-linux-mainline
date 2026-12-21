#!/usr/bin/env python3
import os, re, subprocess, sys
from PyQt6.QtCore import QRectF, Qt, QTimer
from PyQt6.QtGui import QColor, QPainter, QPen
from PyQt6.QtWidgets import (
    QApplication, QButtonGroup, QFrame, QHBoxLayout, QLabel,
    QMainWindow, QPushButton, QScrollArea, QScroller, QVBoxLayout, QWidget
)

uid = os.getuid()
os.environ["XDG_RUNTIME_DIR"] = f"/run/user/{uid}"
os.environ["WAYLAND_DISPLAY"] = "wayland-0"
os.environ["DBUS_SESSION_BUS_ADDRESS"] = f"unix:path=/run/user/{uid}/bus"
os.environ["QT_QPA_PLATFORM"] = "wayland"
ANSI_RE = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")

def run_cmd(cmd):
    env = os.environ.copy(); env["LC_ALL"] = "C.UTF-8"
    p = subprocess.run(cmd, capture_output=True, text=True, env=env)
    return p.returncode, ANSI_RE.sub("", (p.stdout or "") + "\n" + (p.stderr or "")).strip()

def parse_outputs():
    _, out = run_cmd(["kscreen-doctor", "-o"])
    outputs, cur = {}, None
    for line in out.splitlines():
        m = re.match(r"^Output:\s+(\d+)\s+(\S+)", line.strip())
        if m:
            cur = m.group(2)
            outputs[cur] = {"id": m.group(1), "name": cur, "connected": False, "rotation": "1", "modes": [], "current_mode": None}
            continue
        if not cur: continue
        s = line.strip()
        if s == "connected": outputs[cur]["connected"] = True
        elif s.startswith("Rotation:"): outputs[cur]["rotation"] = s.split(":", 1)[1].strip()
        elif s.startswith("Modes:"):
            for tok in s.split(":", 1)[1].split():
                mm = re.match(r"^(\d+):(\d+)x(\d+)@([0-9.]+)([*!]*)$", tok)
                if mm:
                    mid, w, h, hz, flags = mm.groups()
                    obj = {"id": mid, "w": int(w), "h": int(h), "hz": float(hz), "current": "*" in flags}
                    outputs[cur]["modes"].append(obj)
                    if "*" in flags: outputs[cur]["current_mode"] = obj
    return outputs

QSS = """
QMainWindow, QWidget#root { background-color: #111318; color: #e2e5ec; font-family: 'Noto Sans', sans-serif; }
QFrame#card { background-color: #191c22; border-radius: 16px; border: 1px solid #262a33; }
QFrame#optcard { background-color: #191c22; border-radius: 14px; border: 1px solid #2f3542; }
QFrame#optcard[active="true"] { background-color: #1e2636; border: 1.5px solid #a8c7fa; }
QLabel#h1 { font-size: 22px; font-weight: 700; color: #f1f4f9; }
QLabel#sub { font-size: 12px; color: #9aa0ac; }
QLabel#sec { font-size: 13px; font-weight: 600; color: #9aa0ac; }
QLabel#pill_ok { background-color: #173826; color: #7ee2a8; border-radius: 13px; padding: 5px 12px; font-size: 12px; font-weight: 600; }
QLabel#pill_no { background-color: #3c1e22; color: #f69ca2; border-radius: 13px; padding: 5px 12px; font-size: 12px; font-weight: 600; }
QPushButton#pillbtn { background-color: #21252e; color: #c4c9d4; border-radius: 12px; padding: 10px 8px; font-size: 12px; font-weight: 600; border: 1px solid #2f3542; }
QPushButton#pillbtn:checked { background-color: #a8c7fa; color: #062e6f; border: none; font-weight: 700; }
"""

class MaterialSwitch(QPushButton):
    def __init__(self, checked=False):
        super().__init__()
        self.setCheckable(True); self.setChecked(checked); self.setFixedSize(48, 28)

    def paintEvent(self, _):
        p = QPainter(self); p.setRenderHint(QPainter.RenderHint.Antialiasing)
        on = self.isChecked()
        p.setBrush(QColor("#a8c7fa" if on else "#2d323e"))
        p.setPen(QPen(QColor("#a8c7fa" if on else "#5a6272"), 1.5))
        p.drawRoundedRect(QRectF(1, 1, 46, 26), 13, 13)
        p.setBrush(QColor("#062e6f" if on else "#9aa0ac"))
        p.setPen(Qt.PenStyle.NoPen)
        p.drawEllipse(QRectF(24 if on else 5, 4, 20, 20))

class ModeOptionCard(QFrame):
    def __init__(self, mode_obj, title, sub, active, on_click):
        super().__init__(objectName="optcard")
        self.mode_obj = mode_obj; self.on_click = on_click
        self.setProperty("active", "true" if active else "false")
        lay = QHBoxLayout(self); lay.setContentsMargins(14, 11, 14, 11)
        tb = QVBoxLayout(); tb.setSpacing(2)
        t1 = QLabel(title); t1.setStyleSheet("font-size:14px;font-weight:700;color:#f1f4f9;")
        t2 = QLabel(sub); t2.setStyleSheet("font-size:11px;color:#9aa0ac;")
        tb.addWidget(t1); tb.addWidget(t2); lay.addLayout(tb, 1)
        chk = QLabel("✓" if active else ""); chk.setFixedSize(22, 22); chk.setAlignment(Qt.AlignmentFlag.AlignCenter)
        chk.setStyleSheet("background:#a8c7fa;color:#062e6f;border-radius:11px;font-weight:800;font-size:12px;" if active else "border:1.5px solid #5a6272;border-radius:11px;")
        lay.addWidget(chk)

    def mousePressEvent(self, _):
        if self.on_click: self.on_click(self.mode_obj)

class DisplayPortWin(QMainWindow):
    def __init__(self):
        super().__init__()
        self.setWindowTitle("DisplayPort")
        self.outputs, self.ext_name, self.scale_val, self.dmode = {}, None, "1", "desktop"
        self.setStyleSheet(QSS)

        sc = QScrollArea(); sc.setWidgetResizable(True); sc.setFrameShape(QFrame.Shape.NoFrame)
        QScroller.grabGesture(sc.viewport(), QScroller.ScrollerGestureType.LeftMouseButtonGesture)
        root = QWidget(objectName="root"); sc.setWidget(root); self.setCentralWidget(sc)
        lay = QVBoxLayout(root); lay.setContentsMargins(16, 14, 16, 18); lay.setSpacing(12)

        hdr = QHBoxLayout()
        tl = QVBoxLayout(); tl.setSpacing(2)
        tl.addWidget(QLabel("DisplayPort", objectName="h1"))
        self.sub_lbl = QLabel("DP-1 • USB-C Alt Mode", objectName="sub"); tl.addWidget(self.sub_lbl)
        hdr.addLayout(tl, 1)
        self.conn_pill = QLabel("● Connected", objectName="pill_ok"); hdr.addWidget(self.conn_pill)
        b_rf = QPushButton("↻", objectName="pillbtn"); b_rf.setFixedWidth(40); b_rf.clicked.connect(self.refresh)
        hdr.addWidget(b_rf); lay.addLayout(hdr)

        sw_row = QHBoxLayout(); sw_row.setSpacing(8)
        self.sw_audio = self._make_switch("Audio TV (HDMI)", False, lambda: self._set_audio(self.sw_audio[1].isChecked()))
        self.sw_land = self._make_switch("Móvil Horizontal", True, self.on_toggle_landscape)
        sw_row.addWidget(self.sw_audio[0], 1); sw_row.addWidget(self.sw_land[0], 1)
        lay.addLayout(sw_row)

        lay.addWidget(QLabel("Display Mode", objectName="sec"))
        dm_row = QHBoxLayout(); dm_row.setSpacing(8)
        self.dm_grp = QButtonGroup(self)
        for idx, (lbl, key) in enumerate([("Desktop (PC)", "desktop"), ("Mirror", "mirror"), ("Extend", "extend")]):
            b = QPushButton(lbl, objectName="pillbtn"); b.setCheckable(True)
            if idx == 0: b.setChecked(True)
            b.clicked.connect(lambda _, k=key: self.set_display_mode(k))
            self.dm_grp.addButton(b, idx); dm_row.addWidget(b)
        lay.addLayout(dm_row)

        sc_row = QHBoxLayout(); sc_row.setSpacing(8)
        self.sc_grp = QButtonGroup(self)
        for idx, s in enumerate(("1", "1.25", "1.5")):
            b = QPushButton(f"Escala {s}x", objectName="pillbtn"); b.setCheckable(True)
            if s == "1": b.setChecked(True)
            b.clicked.connect(lambda _, ss=s: self.set_scale(ss))
            self.sc_grp.addButton(b, idx); sc_row.addWidget(b)
        lay.addLayout(sc_row)

        lay.addWidget(QLabel("Display Output", objectName="sec"))
        self.modes_box = QVBoxLayout(); self.modes_box.setSpacing(8)
        lay.addLayout(self.modes_box); lay.addStretch(1)
        self.refresh()

    def _make_switch(self, title, checked, cb):
        f = QFrame(objectName="card"); l = QHBoxLayout(f); l.setContentsMargins(12, 10, 12, 10)
        lbl = QLabel(title); lbl.setStyleSheet("font-size:13px;font-weight:600;color:#e2e5ec;")
        sw = MaterialSwitch(checked); sw.clicked.connect(cb)
        l.addWidget(lbl, 1); l.addWidget(sw)
        return f, sw

    def set_scale(self, s):
        self.scale_val = s
        if self.ext_name and self.outputs.get(self.ext_name, {}).get("current_mode"):
            self.apply_mode(self.outputs[self.ext_name]["current_mode"])

    def _set_audio(self, to_tv):
        if to_tv:
<<<<<<< HEAD
            run_cmd(["pactl", "set-card-profile", "alsa_card.platform-sound", "HDMI"])
            QTimer.singleShot(600, lambda: self._finish_audio("alsa_output.platform-sound.HDMI__HDMI__sink"))
        else:
            run_cmd(["pactl", "set-card-profile", "alsa_card.platform-sound", "HiFi (Headphones2, Mic, Speaker)"])
            QTimer.singleShot(600, lambda: self._finish_audio("effect_input.v60_speaker_dsp"))
=======
            run_cmd(["amixer", "-c", "0", "cset", "name=TERT_MI2S_RX Audio Mixer MultiMedia4", "0"])
            run_cmd(["amixer", "-c", "0", "cset", "name=DISPLAY_PORT_RX Audio Mixer MultiMedia4", "1"])
            run_cmd(["pactl", "set-card-profile", "alsa_card.platform-sound", "pro-audio"])
            QTimer.singleShot(900, lambda: self._finish_audio("alsa_output.platform-sound.pro-output-3"))
        else:
            run_cmd(["amixer", "-c", "0", "cset", "name=DISPLAY_PORT_RX Audio Mixer MultiMedia4", "0"])
            run_cmd(["amixer", "-c", "0", "cset", "name=TERT_MI2S_RX Audio Mixer MultiMedia4", "1"])
            run_cmd(["pactl", "set-card-profile", "alsa_card.platform-sound", "HiFi (Mic, Speaker)"])
            QTimer.singleShot(900, lambda: self._finish_audio("alsa_output.platform-sound.HiFi__Speaker__sink"))
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6

    def _finish_audio(self, sink):
        run_cmd(["pactl", "set-default-sink", sink])
        _, ins = run_cmd(["pactl", "list", "short", "sink-inputs"])
        for l in ins.splitlines():
            if l.strip(): run_cmd(["pactl", "move-sink-input", l.split()[0], sink])
        self.refresh()

    def on_toggle_landscape(self):
<<<<<<< HEAD
        rot = "left" if self.sw_land[1].isChecked() else "none"
=======
        rot = "left" if self.sw_land[1].isChecked() else "normal"
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
        args = ["kscreen-doctor", "output.DSI-1.enable", f"output.DSI-1.rotation.{rot}", "output.DSI-1.scale.1.5", "output.DSI-1.position.0,0"]
        if self.ext_name: args.append(f"output.{self.ext_name}.position.1640,0")
        run_cmd(args); QTimer.singleShot(350, self.refresh)

    def set_display_mode(self, mode_key):
        self.dmode = mode_key
        if not self.ext_name: return
        if mode_key == "mirror":
            run_cmd(["kscreen-doctor", f"output.{self.ext_name}.enable", f"output.{self.ext_name}.position.0,0", "output.DSI-1.enable", "output.DSI-1.position.0,0"])
        elif mode_key == "desktop":
            self.sw_land[1].setChecked(True)
            run_cmd(["kscreen-doctor", "output.DSI-1.enable", "output.DSI-1.rotation.left", "output.DSI-1.scale.1.5", "output.DSI-1.position.0,0", f"output.{self.ext_name}.enable", f"output.{self.ext_name}.position.1640,0"])
        else:
<<<<<<< HEAD
            run_cmd(["kscreen-doctor", "output.DSI-1.enable", "output.DSI-1.rotation.none", "output.DSI-1.scale.1.5", "output.DSI-1.position.0,0", f"output.{self.ext_name}.enable", f"output.{self.ext_name}.position.720,0"])
=======
            run_cmd(["kscreen-doctor", "output.DSI-1.enable", "output.DSI-1.rotation.normal", "output.DSI-1.scale.1.5", "output.DSI-1.position.0,0", f"output.{self.ext_name}.enable", f"output.{self.ext_name}.position.720,0"])
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
        QTimer.singleShot(400, self.refresh)

    def apply_mode(self, m):
        if not self.ext_name or not m: return
<<<<<<< HEAD
        rot = "left" if self.sw_land[1].isChecked() else "none"
=======
        rot = "left" if self.sw_land[1].isChecked() else "normal"
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
        pos = "0,0" if self.dmode == "mirror" else ("1640,0" if rot == "left" else "720,0")
        run_cmd(["kscreen-doctor", f"output.{self.ext_name}.enable", f"output.{self.ext_name}.mode.{m['id']}", f"output.{self.ext_name}.scale.{self.scale_val}", f"output.{self.ext_name}.position.{pos}", "output.DSI-1.enable", f"output.DSI-1.rotation.{rot}", "output.DSI-1.scale.1.5", "output.DSI-1.position.0,0"])
        QTimer.singleShot(450, self.refresh)

    def refresh(self):
        self.outputs = parse_outputs()
        _, ds = run_cmd(["pactl", "get-default-sink"])
<<<<<<< HEAD
        self.sw_audio[1].setChecked("HDMI__HDMI__sink" in ds)
=======
        self.sw_audio[1].setChecked("pro-output-3" in ds)
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
        self.sw_land[1].setChecked(self.outputs.get("DSI-1", {}).get("rotation") in ("2", "8"))

        while self.modes_box.count():
            it = self.modes_box.takeAt(0)
            if it.widget(): it.widget().deleteLater()

        self.ext_name = next((n for n, i in self.outputs.items() if n != "DSI-1" and i["connected"]), None)
        if not self.ext_name:
            self.conn_pill.setObjectName("pill_no"); self.conn_pill.setText("● Disconnected")
            self.conn_pill.style().unpolish(self.conn_pill); self.conn_pill.style().polish(self.conn_pill)
            self.sub_lbl.setText("No External Display • USB-C Alt Mode")
            return

        self.conn_pill.setObjectName("pill_ok"); self.conn_pill.setText("● Connected")
        self.conn_pill.style().unpolish(self.conn_pill); self.conn_pill.style().polish(self.conn_pill)
        self.sub_lbl.setText(f"{self.ext_name} • USB-C Alt Mode")

        for m in sorted(self.outputs[self.ext_name]["modes"], key=lambda x: (x["w"] * x["h"], x["hz"]), reverse=True):
            tag = "4K UHD" if m["w"] >= 3840 else ("2K QHD" if m["w"] >= 2560 else ("1080p FHD" if m["w"] >= 1920 else "720p HD"))
            sub = f"{tag} • {m['hz']:.2f} Hz" + (" • Current" if m["current"] else "")
            self.modes_box.addWidget(ModeOptionCard(m, f"{m['w']} × {m['h']} @ {m['hz']:.0f}Hz", sub, m["current"], self.apply_mode))

if __name__ == "__main__":
    if "--cli-landscape" in sys.argv:
        outs = parse_outputs()
        args = ["kscreen-doctor", "output.DSI-1.enable", "output.DSI-1.rotation.left", "output.DSI-1.scale.1.5", "output.DSI-1.position.0,0"]
        for n, i in outs.items():
            if n != "DSI-1" and i["connected"]: args += [f"output.{n}.enable", f"output.{n}.position.1640,0"]
        run_cmd(args); sys.exit(0)
    app = QApplication(sys.argv); w = DisplayPortWin(); w.show(); sys.exit(app.exec())
