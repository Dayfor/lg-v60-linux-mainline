#!/usr/bin/env python3
"""Modo Ratón V60 - App de control y personalización completa estilo iOS / Google Pixel."""

import json
import os
import socket
import subprocess
import sys
from PyQt6.QtCore import QEvent, QPointF, Qt, QTimer
from PyQt6.QtGui import QColor, QKeySequence, QPainter, QPen, QRadialGradient, QShortcut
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
    QScrollerProperties,
    QSizePolicy,
    QSlider,
    QStackedWidget,
    QVBoxLayout,
    QWidget,
)
from v60_i18n import bind_single_instance, install_qt_translator, tr, try_raise_existing

SOCK_PATH = "/run/v60-mouse.sock"
CONFIG_PATH = os.path.expanduser("~/.config/v60-mouse.json")

DEFAULT_CONFIG = {
    "sens": 0.85,
    "acceleration": 0.0,
    "move_threshold": 26.0,
    "drag_hold": True,
    "drag_hold_time": 0.42,
    "tap_click": True,
    "tap_max_time": 0.30,
    "two_finger_right_click": True,
    "two_finger_scroll": True,
    "three_finger_middle_click": True,
    "natural_scroll": True,
    "scroll_horizontal": False,
    "scroll_factor": 1.0,
    "scroll_step": 18.0,
    "activate_delay": 0.15,
    "assistant_key_toggle": True,
    "notifications": True,
    "haptic_on_toggle": True,
    "rotation_mode": "auto",
}

PRESETS = [
    (
        "precision",
        "Precisión",
        "Movimientos finos y botones pequeños",
        "#0A84FF",
        {"sens": 0.55, "acceleration": 0.10, "move_threshold": 30.0, "scroll_factor": 0.85, "drag_hold": True, "drag_hold_time": 0.45},
    ),
    (
        "balanced",
        "Equilibrado",
        "Uso diario en pantalla móvil",
        "#30D158",
        {"sens": 0.85, "acceleration": 0.15, "move_threshold": 26.0, "scroll_factor": 1.0, "drag_hold": True, "drag_hold_time": 0.42},
    ),
    (
        "monitor",
        "Monitor / DP",
        "Rápido para pantallas grandes",
        "#5AC8FA",
        {"sens": 1.35, "acceleration": 0.40, "move_threshold": 22.0, "scroll_factor": 1.4, "drag_hold": True, "drag_hold_time": 0.38},
    ),
    (
        "gaming",
        "Juegos / Menús",
        "Respuesta directa sin arrastre accidental",
        "#BF5AF2",
        {"sens": 1.00, "acceleration": 0.0, "move_threshold": 20.0, "drag_hold": False, "activate_delay": 0.05},
    ),
]

ROTATION_LABELS = {
    "auto": "Auto",
    "1": "Vertical",
    "2": "Horiz. Izq",
    "8": "Horiz. Der",
    "4": "180°",
}

HW_ROT_NAMES = {
    1: "Vertical 0°",
    2: "Horiz. Izq 90°",
    4: "Invertida 180°",
    8: "Horiz. Der 270°",
}

QSS = """
QMainWindow, QWidget#Root { background: #000000; color: #F2F2F7; font-family: sans-serif; font-size: 12px; }
QScrollArea, QWidget#ScrollBody { background: #000000; border: none; }
QScrollBar:vertical, QScrollBar:horizontal { width: 0px; height: 0px; background: transparent; }

QFrame#Card { background: #12141A; border: 1px solid #1F2430; border-radius: 20px; }
QFrame#Tile { background: #191D26; border: 1px solid #242A38; border-radius: 14px; }
QFrame#Divider { background: #1F2430; max-height: 1px; min-height: 1px; }
QFrame#NavBar { background: #0D0F14; border-top: 1px solid #1F2430; }

QLabel#HeroTitle { font-size: 20px; font-weight: 800; color: #FFFFFF; }
QLabel#Sec { font-size: 11px; font-weight: 700; color: #8E8E93; letter-spacing: 0.4px; }
QLabel#Sub { font-size: 11px; color: #8E8E93; }
QLabel#RowTitle { font-size: 13px; font-weight: 600; color: #F2F2F7; }
QLabel#RowVal { font-size: 12px; font-weight: 700; color: #FFFFFF; }
QLabel#AccentVal { font-size: 12px; font-weight: 800; color: #5AC8FA; }

QLabel#PillOk { background: #0B2E1A; border: 1px solid #30D158; border-radius: 10px; padding: 3px 9px; font-size: 10px; font-weight: 700; color: #30D158; }
QLabel#PillOff { background: #1D2029; border: 1px solid #353B4B; border-radius: 10px; padding: 3px 9px; font-size: 10px; font-weight: 700; color: #A1A6B3; }
QLabel#PillInfo { background: #13253D; border: 1px solid #244775; border-radius: 10px; padding: 3px 9px; font-size: 10px; font-weight: 700; color: #5AC8FA; }

QPushButton#PowerOnBtn { background: #2D1111; border: 1px solid #FF453A; border-radius: 15px; padding: 13px 16px; font-size: 14px; font-weight: 800; color: #FF6961; }
QPushButton#PowerOnBtn:pressed { background: #3E1818; }
QPushButton#PowerOffBtn { background: #0A84FF; border: none; border-radius: 15px; padding: 13px 16px; font-size: 14px; font-weight: 800; color: #FFFFFF; }
QPushButton#PowerOffBtn:pressed { background: #006FE0; }

QPushButton#ActionBtn { background: #191D26; border: 1px solid #2C3344; border-radius: 12px; padding: 8px 12px; font-size: 12px; font-weight: 700; color: #F2F2F7; }
QPushButton#ActionBtn:pressed { background: #232938; }
QPushButton#StepBtn { background: #1E2430; border: 1px solid #2E374A; border-radius: 10px; min-width: 32px; max-width: 32px; min-height: 30px; max-height: 30px; font-size: 15px; font-weight: 800; color: #F2F2F7; }
QPushButton#StepBtn:pressed { background: #2A3244; }
QPushButton#OnBtn { background: #0B2E1A; border: 1px solid #30D158; border-radius: 10px; padding: 6px 12px; font-size: 11px; font-weight: 700; color: #30D158; min-width: 74px; }
QPushButton#OffBtn { background: #24191B; border: 1px solid #4A2D32; border-radius: 10px; padding: 6px 12px; font-size: 11px; font-weight: 700; color: #A1A6B3; min-width: 74px; }
QPushButton#SegBtn { background: #191D26; border: 1px solid #242A38; border-radius: 11px; padding: 8px 6px; font-size: 11px; font-weight: 700; color: #8E8E93; }
QPushButton#SegBtn:checked { background: #13253D; border-color: #0A84FF; color: #5AC8FA; }
QPushButton#DangerBtn { background: #2A1215; border: 1px solid #FF453A; border-radius: 12px; padding: 9px 12px; font-size: 12px; font-weight: 700; color: #FF6961; }

QPushButton#NavBtn { background: transparent; border: none; border-radius: 14px; padding: 6px 2px; font-size: 11px; font-weight: 700; color: #8E8E93; }
QPushButton#NavBtn:checked { background: #13253D; color: #5AC8FA; }

QSlider::groove:horizontal { height: 6px; background: #232938; border-radius: 3px; }
QSlider::sub-page:horizontal { background: #0A84FF; border-radius: 3px; }
QSlider::handle:horizontal { background: #FFFFFF; border: 2px solid #0A84FF; width: 20px; height: 20px; margin: -8px 0; border-radius: 11px; }
"""


def make_label(text="--", obj_name="RowVal", align=Qt.AlignmentFlag.AlignLeft, wrap=False):
    lb = QLabel(text)
    lb.setObjectName(obj_name)
    lb.setAlignment(align | Qt.AlignmentFlag.AlignVCenter)
    lb.setWordWrap(wrap)
    if wrap:
        lb.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Minimum)
    else:
        lb.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
    return lb


def make_touch_scroll(content):
    sc = QScrollArea()
    sc.setWidgetResizable(True)
    sc.setFrameShape(QFrame.Shape.NoFrame)
    sc.setHorizontalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
    sc.setVerticalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)

    vp = sc.viewport()
    vp.setAttribute(Qt.WidgetAttribute.WA_AcceptTouchEvents, True)
    QScroller.grabGesture(vp, QScroller.ScrollerGestureType.LeftMouseButtonGesture)
    props = QScroller.scroller(vp).scrollerProperties()
    props.setScrollMetric(QScrollerProperties.ScrollMetric.DragStartDistance, 0.004)
    props.setScrollMetric(QScrollerProperties.ScrollMetric.DecelerationFactor, 0.88)
    props.setScrollMetric(
        QScrollerProperties.ScrollMetric.HorizontalOvershootPolicy,
        QScrollerProperties.OvershootPolicy.OvershootAlwaysOff,
    )
    QScroller.scroller(vp).setScrollerProperties(props)

    wrap = QWidget()
    wrap.setObjectName("ScrollBody")
    wrap.setSizePolicy(QSizePolicy.Policy.Expanding, QSizePolicy.Policy.Preferred)
    lay = QVBoxLayout(wrap)
    lay.setContentsMargins(10, 4, 10, 14)
    lay.setSpacing(10)
    lay.addWidget(content)
    lay.addStretch()
    sc.setWidget(wrap)
    return sc


def sock_cmd(cmd: str, timeout: float = 0.6) -> str:
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(timeout)
            s.connect(SOCK_PATH)
            s.sendall((cmd + "\n").encode("utf-8"))
            return s.recv(4096).decode("utf-8", errors="ignore").strip()
    except OSError:
        return ""


def load_config():
    cfg = dict(DEFAULT_CONFIG)
    try:
        with open(CONFIG_PATH, "r", encoding="utf-8") as f:
            raw = json.load(f)
        if isinstance(raw, dict):
            cfg.update({k: raw[k] for k in DEFAULT_CONFIG if k in raw})
    except (OSError, ValueError):
        pass
    return cfg


def save_config(cfg):
    os.makedirs(os.path.dirname(CONFIG_PATH), exist_ok=True)
    tmp = CONFIG_PATH + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(cfg, f, indent=2)
    os.replace(tmp, CONFIG_PATH)
    sock_cmd("reload", timeout=0.4)


class TouchTestPad(QWidget):
    """Área interactiva dedicada para probar sensibilidad y aceleración en vivo."""

    def __init__(self, get_cfg):
        super().__init__()
        self.get_cfg = get_cfg
        self.setMinimumHeight(210)
        self.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        self.setMouseTracking(True)
        self._cursor = QPointF(0.5, 0.5)
        self._last = None
        self._press_pos = None
        self._moved = False
        self._status = tr("Arrastra aquí para probar velocidad y aceleración")

    def _clamp_cursor(self):
        self._cursor.setX(max(0.05, min(0.95, self._cursor.x())))
        self._cursor.setY(max(0.08, min(0.92, self._cursor.y())))

    def mousePressEvent(self, ev):
        self._last = ev.position()
        self._press_pos = ev.position()
        self._moved = False
        ev.accept()

    def mouseMoveEvent(self, ev):
        if self._last is None:
            return
        dx = ev.position().x() - self._last.x()
        dy = ev.position().y() - self._last.y()
        self._last = ev.position()
        if self._press_pos is not None:
            dist = ((ev.position().x() - self._press_pos.x()) ** 2 + (ev.position().y() - self._press_pos.y()) ** 2) ** 0.5
            if dist > 6.0:
                self._moved = True
        cfg = self.get_cfg()
        sens = float(cfg.get("sens", 0.85))
        accel = float(cfg.get("acceleration", 0.0))
        mag = (dx * dx + dy * dy) ** 0.5
        gain = sens * (1.0 + accel * min(2.0, mag / 12.0))
        w = max(1, self.width())
        h = max(1, self.height())
        self._cursor.setX(self._cursor.x() + (dx * gain) / w)
        self._cursor.setY(self._cursor.y() + (dy * gain) / h)
        self._clamp_cursor()
        self._status = tr("Movimiento {sens:.2f}x · ganancia {gain:.2f}x", sens=sens, gain=gain)
        self.update()
        ev.accept()

    def mouseReleaseEvent(self, ev):
        if not self._moved:
            self._status = tr("Toque detectado (Clic izquierdo)") if self.get_cfg().get("tap_click", True) else tr("Toque ignorado (clic desactivado)")
            self.update()
        self._last = None
        self._press_pos = None
        ev.accept()

    def wheelEvent(self, ev):
        cfg = self.get_cfg()
        delta = ev.angleDelta().y()
        nat = cfg.get("natural_scroll", True)
        sf = float(cfg.get("scroll_factor", 1.0))
        direction = tr("Arriba" if (delta > 0) == nat else "Abajo")
        self._status = tr("Scroll {direction} · {sf:.1f}x", direction=direction, sf=sf)
        self.update()
        ev.accept()

    def paintEvent(self, ev):
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.Antialiasing)
        r = self.rect().adjusted(1, 1, -1, -1)
        p.setPen(QPen(QColor("#242A38"), 1))
        p.setBrush(QColor("#0B0E14"))
        p.drawRoundedRect(r, 16, 16)

        # Subtle dot grid
        p.setPen(QPen(QColor("#1D2330"), 1.5))
        for gx in range(18, r.width() - 10, 26):
            for gy in range(18, r.height() - 18, 26):
                p.drawPoint(gx, gy)

        cx = r.x() + self._cursor.x() * r.width()
        cy = r.y() + self._cursor.y() * r.height()
        grad = QRadialGradient(cx, cy, 24)
        grad.setColorAt(0.0, QColor(90, 200, 250, 90))
        grad.setColorAt(1.0, QColor(90, 200, 250, 0))
        p.setPen(Qt.PenStyle.NoPen)
        p.setBrush(grad)
        p.drawEllipse(QPointF(cx, cy), 24, 24)

        p.setBrush(QColor("#0A84FF"))
        p.setPen(QPen(QColor("#FFFFFF"), 2))
        p.drawEllipse(QPointF(cx, cy), 8, 8)

        p.setPen(QColor("#8E8E93"))
        f = p.font()
        f.setPointSize(9)
        f.setBold(True)
        p.setFont(f)
        p.drawText(r.adjusted(12, 8, -12, -10), Qt.AlignmentFlag.AlignBottom | Qt.AlignmentFlag.AlignHCenter, self._status)


class GestureVisualBadge(QWidget):
    """Icono vectorial claro para los avisos visuales de cada gesto."""

    def __init__(self, kind: str, color: str):
        super().__init__()
        self.kind = kind
        self.accent = QColor(color)
        self.active = True
        self.setFixedSize(46, 46)

    def set_active(self, active: bool):
        if self.active != active:
            self.active = active
            self.update()

    def paintEvent(self, _ev):
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.Antialiasing)
        col = QColor(self.accent) if self.active else QColor("#636366")
        bg = QColor(col.red(), col.green(), col.blue(), 34)
        border = QColor(col.red(), col.green(), col.blue(), 110)

        r = self.rect().adjusted(2, 2, -2, -2)
        p.setPen(QPen(border, 1.3))
        p.setBrush(bg)
        p.drawRoundedRect(r, 12, 12)

        p.setPen(QPen(col, 2.0, Qt.PenStyle.SolidLine, Qt.PenCapStyle.RoundCap, Qt.PenJoinStyle.RoundJoin))
        p.setBrush(col)
        cx, cy = self.width() / 2.0, self.height() / 2.0

        if self.kind == "one":
            p.drawEllipse(QPointF(cx - 5, cy + 3), 4.5, 4.5)
            p.setBrush(Qt.BrushStyle.NoBrush)
            p.drawLine(QPointF(cx - 1, cy - 1), QPointF(cx + 9, cy - 9))
            p.drawLine(QPointF(cx + 9, cy - 9), QPointF(cx + 3, cy - 9))
            p.drawLine(QPointF(cx + 9, cy - 9), QPointF(cx + 9, cy - 3))
        elif self.kind == "hold":
            p.setBrush(Qt.BrushStyle.NoBrush)
            p.drawEllipse(QPointF(cx, cy), 11.5, 11.5)
            p.setPen(QPen(col, 1.4, Qt.PenStyle.DotLine))
            p.drawEllipse(QPointF(cx, cy), 7.5, 7.5)
            p.setPen(Qt.PenStyle.NoPen)
            p.setBrush(col)
            p.drawEllipse(QPointF(cx, cy), 4.2, 4.2)
        elif self.kind == "two":
            p.drawEllipse(QPointF(cx - 6, cy), 4.0, 4.0)
            p.drawEllipse(QPointF(cx + 5, cy), 4.0, 4.0)
            p.setBrush(Qt.BrushStyle.NoBrush)
            p.drawLine(QPointF(cx, cy - 12), QPointF(cx, cy - 7))
            p.drawLine(QPointF(cx - 3, cy - 9), QPointF(cx, cy - 12))
            p.drawLine(QPointF(cx + 3, cy - 9), QPointF(cx, cy - 12))
            p.drawLine(QPointF(cx, cy + 7), QPointF(cx, cy + 12))
            p.drawLine(QPointF(cx - 3, cy + 9), QPointF(cx, cy + 12))
            p.drawLine(QPointF(cx + 3, cy + 9), QPointF(cx, cy + 12))
        elif self.kind == "three":
            p.drawEllipse(QPointF(cx - 9, cy + 2), 3.4, 3.4)
            p.drawEllipse(QPointF(cx, cy - 4), 3.4, 3.4)
            p.drawEllipse(QPointF(cx + 9, cy + 2), 3.4, 3.4)
        elif self.kind == "assistant":
            p.setBrush(Qt.BrushStyle.NoBrush)
            p.drawRoundedRect(int(cx - 8), int(cy - 12), 16, 24, 3, 3)
            p.setPen(QPen(QColor("#FFFFFF") if self.active else col, 2.8, Qt.PenStyle.SolidLine, Qt.PenCapStyle.RoundCap))
            p.drawLine(QPointF(cx - 10.5, cy - 3), QPointF(cx - 10.5, cy + 4))


class MouseConfigApp(QMainWindow):
    def __init__(self):
        super().__init__()
        self.setWindowTitle(tr("Modo Ratón V60"))
        self.resize(410, 820)
        self.setMinimumSize(300, 480)
        self.setStyleSheet(QSS)

        self.cfg = load_config()
        self.daemon_active = False
        self.hw_rotation = 1
        self.touch_name = "LG SW42902"
        self.save_timer = QTimer(self)
        self.save_timer.setSingleShot(True)
        self.save_timer.setInterval(120)
        self.save_timer.timeout.connect(self._flush_save)

        root = QWidget()
        root.setObjectName("Root")
        self.setCentralWidget(root)
        outer = QVBoxLayout(root)
        outer.setContentsMargins(0, 0, 0, 0)
        outer.setSpacing(0)

        # Compact Header
        hdr = QWidget()
        hl = QHBoxLayout(hdr)
        hl.setContentsMargins(14, 10, 14, 6)
        hl.setSpacing(8)
        tbox = QVBoxLayout()
        tbox.setSpacing(1)
        tbox.addWidget(make_label(tr("Modo Ratón"), "HeroTitle"))
        self.sub_lbl = make_label(tr("Personalización y control táctil"), "Sub")
        tbox.addWidget(self.sub_lbl)
        hl.addLayout(tbox, 1)

        self.rot_pill = make_label(tr("Vertical 0°"), "PillInfo", Qt.AlignmentFlag.AlignCenter)
        self.rot_pill.setSizePolicy(QSizePolicy.Policy.Maximum, QSizePolicy.Policy.Fixed)
        self.state_pill = make_label(tr("● Inactivo"), "PillOff", Qt.AlignmentFlag.AlignCenter)
        self.state_pill.setSizePolicy(QSizePolicy.Policy.Maximum, QSizePolicy.Policy.Fixed)
        hl.addWidget(self.rot_pill)
        hl.addWidget(self.state_pill)
        outer.addWidget(hdr)

        self.stack = QStackedWidget()
        outer.addWidget(self.stack, 1)

        self._build_control_page()
        self._build_pointer_page()
        self._build_gestures_page()

        # Bottom Navigation Bar
        nav = QFrame()
        nav.setObjectName("NavBar")
        nl = QHBoxLayout(nav)
        nl.setContentsMargins(8, 6, 8, 8)
        nl.setSpacing(6)
        self.nav_grp = QButtonGroup(self)
        self.nav_grp.setExclusive(True)
        for idx, (ico, title) in enumerate([("●", tr("Control")), ("⌖", tr("Puntero")), ("✋", tr("Gestos"))]):
            b = QPushButton(f"{ico}  {title}")
            b.setObjectName("NavBtn")
            b.setCheckable(True)
            b.setMinimumHeight(40)
            b.clicked.connect(lambda _c, i=idx: self._switch_tab(i))
            self.nav_grp.addButton(b, idx)
            nl.addWidget(b, 1)
        self.nav_grp.button(0).setChecked(True)
        outer.addWidget(nav)

        # Native Android/Plasma Back shortcuts
        for seq in (QKeySequence.StandardKey.Back, "Escape", "Alt+Left"):
            sc = QShortcut(QKeySequence(seq), self)
            sc.activated.connect(self._handle_back)

        self.poll_timer = QTimer(self)
        self.poll_timer.setInterval(1200)
        self.poll_timer.timeout.connect(self.refresh_status)
        self.poll_timer.start()

        self._sync_ui_from_cfg()
        self.refresh_status()

    def _card(self, title: str):
        c = QFrame()
        c.setObjectName("Card")
        c.setSizePolicy(QSizePolicy.Policy.Expanding, QSizePolicy.Policy.Preferred)
        l = QVBoxLayout(c)
        l.setContentsMargins(14, 12, 14, 14)
        l.setSpacing(10)
        if title:
            l.addWidget(make_label(tr(title).upper(), "Sec"))
        return c, l

    def _divider(self):
        d = QFrame()
        d.setObjectName("Divider")
        return d

    def _make_slider_row(self, title: str, desc: str, lo: int, hi: int, step: int, fmt_fn, key: str, scale: float = 1.0):
        box = QWidget()
        vl = QVBoxLayout(box)
        vl.setContentsMargins(0, 2, 0, 2)
        vl.setSpacing(6)

        top = QHBoxLayout()
        top.setSpacing(8)
        tb = QVBoxLayout()
        tb.setSpacing(1)
        tb.addWidget(make_label(tr(title), "RowTitle"))
        tb.addWidget(make_label(tr(desc), "Sub", wrap=True))
        top.addLayout(tb, 1)
        val_lbl = make_label("--", "AccentVal", Qt.AlignmentFlag.AlignRight)
        val_lbl.setSizePolicy(QSizePolicy.Policy.Maximum, QSizePolicy.Policy.Preferred)
        top.addWidget(val_lbl)
        vl.addLayout(top)

        ctrl = QHBoxLayout()
        ctrl.setSpacing(8)
        b_minus = QPushButton("−")
        b_minus.setObjectName("StepBtn")
        sl = QSlider(Qt.Orientation.Horizontal)
        sl.setRange(lo, hi)
        sl.setSingleStep(step)
        sl.setPageStep(step)
        b_plus = QPushButton("+")
        b_plus.setObjectName("StepBtn")
        ctrl.addWidget(b_minus)
        ctrl.addWidget(sl, 1)
        ctrl.addWidget(b_plus)
        vl.addLayout(ctrl)

        def on_val(iv: int):
            real_v = round(iv * scale, 4)
            self.cfg[key] = real_v
            val_lbl.setText(fmt_fn(real_v))
            if hasattr(self, "preset_summary"):
                self._update_summary()
            self.save_timer.start()

        sl.valueChanged.connect(on_val)
        b_minus.clicked.connect(lambda: sl.setValue(max(lo, sl.value() - step)))
        b_plus.clicked.connect(lambda: sl.setValue(min(hi, sl.value() + step)))

        self._sliders[key] = (sl, scale, fmt_fn, val_lbl)
        return box

    def _make_toggle_row(self, title: str, desc: str, key: str):
        row = QWidget()
        hl = QHBoxLayout(row)
        hl.setContentsMargins(0, 2, 0, 2)
        hl.setSpacing(10)
        tb = QVBoxLayout()
        tb.setSpacing(1)
        tb.addWidget(make_label(tr(title), "RowTitle"))
        tb.addWidget(make_label(tr(desc), "Sub", wrap=True))
        hl.addLayout(tb, 1)

        btn = QPushButton(tr("Activado"))
        btn.setCheckable(True)
        btn.clicked.connect(lambda checked: self._on_toggle(key, checked, btn))
        hl.addWidget(btn)
        self._toggles[key] = btn
        return row

    def _on_toggle(self, key: str, checked: bool, btn: QPushButton):
        self.cfg[key] = bool(checked)
        self._style_toggle_btn(btn, checked)
        self._update_summary()
        self._flush_save()

    @staticmethod
    def _style_toggle_btn(btn: QPushButton, checked: bool):
        btn.setChecked(checked)
        btn.setText(tr("Activado") if checked else tr("Desactivado"))
        btn.setObjectName("OnBtn" if checked else "OffBtn")
        btn.style().unpolish(btn)
        btn.style().polish(btn)

    def _build_control_page(self):
        self._sliders = {}
        self._toggles = {}

        cont = QWidget()
        lay = QVBoxLayout(cont)
        lay.setContentsMargins(0, 0, 0, 0)
        lay.setSpacing(10)

        # Hero Power Card
        c_hero, l_hero = self._card("Control principal")
        self.power_btn = QPushButton(tr("Activar Modo Ratón"))
        self.power_btn.setObjectName("PowerOffBtn")
        self.power_btn.clicked.connect(self._toggle_mouse_mode)
        l_hero.addWidget(self.power_btn)

        self.hero_info = make_label(tr("Panel táctil listo · Botón Asistente también alterna el ratón"), "Sub", wrap=True)
        l_hero.addWidget(self.hero_info)

        self.preset_summary = make_label("--", "RowVal", wrap=True)
        l_hero.addWidget(self.preset_summary)
        lay.addWidget(c_hero)

        # Quick Profiles Card
        c_prof, l_prof = self._card("Perfiles rápidos")
        self.prof_grid = QGridLayout()
        self.prof_grid.setSpacing(8)
        self.preset_btns = []
        for pid, name, desc, color, pvals in PRESETS:
            tile = QFrame()
            tile.setObjectName("Tile")
            tl = QVBoxLayout(tile)
            tl.setContentsMargins(10, 9, 10, 9)
            tl.setSpacing(3)
            t_name = tr(name)
            b = QPushButton(t_name)
            b.setStyleSheet(f"QPushButton {{ background: transparent; border: none; text-align: left; font-size: 13px; font-weight: 800; color: {color}; padding: 0px; }}")
            b.clicked.connect(lambda _c, vals=pvals, pname=t_name: self._apply_preset(vals, pname))
            d_lbl = make_label(tr(desc), "Sub", wrap=True)
            tl.addWidget(b)
            tl.addWidget(d_lbl)
            # Make whole tile clickable via overlay button behavior or click filter
            tile.mouseReleaseEvent = lambda ev, vals=pvals, pname=t_name: self._apply_preset(vals, pname)
            self.preset_btns.append(tile)
        l_prof.addLayout(self.prof_grid)
        lay.addWidget(c_prof)

        # Interactive Test Pad Card
        c_test, l_test = self._card("Zona de prueba táctil")
        row_t = QHBoxLayout()
        row_t.addWidget(make_label(tr("Prueba el movimiento sin activar el ratón global"), "Sub", wrap=True), 1)
        self.test_open_btn = QPushButton(tr("Abrir probador"))
        self.test_open_btn.setObjectName("ActionBtn")
        self.test_open_btn.clicked.connect(self._toggle_test_pad)
        row_t.addWidget(self.test_open_btn)
        l_test.addLayout(row_t)

        self.test_pad = TouchTestPad(lambda: self.cfg)
        self.test_pad.setVisible(False)
        l_test.addWidget(self.test_pad)
        lay.addWidget(c_test)

        # Gesture Cheat Sheet with visual badges & zero text overlap
        c_guide, l_guide = self._card("Guía rápida de gestos")
        l_guide.addWidget(make_label(tr("Avisos visuales sincronizados con tu configuración actual"), "Sub", wrap=True))
        self.guide_items = []
        guides = [
            ("one", "#0A84FF", tr("1 dedo · Puntero y clic"), tr("Desliza para mover el puntero; toque rápido hace clic izquierdo.")),
            ("hold", "#FF9F0A", tr("Mantener 1 dedo · Arrastrar"), tr("Sostiene clic izquierdo para mover ventanas o seleccionar.")),
            ("two", "#30D158", tr("2 dedos · Clic der. y scroll"), tr("Toque abre menú contextual; deslizar desplaza páginas.")),
            ("three", "#BF5AF2", tr("3 dedos · Clic central"), tr("Toque simultáneo abre enlaces en una pestaña nueva.")),
            ("assistant", "#5AC8FA", tr("Botón físico Asistente"), tr("Activa o desactiva el Modo Ratón al instante en cualquier pantalla.")),
        ]
        for kind, color, title, desc in guides:
            tile = QFrame()
            tile.setObjectName("Tile")
            tl = QHBoxLayout(tile)
            tl.setContentsMargins(10, 10, 10, 10)
            tl.setSpacing(10)

            badge = GestureVisualBadge(kind, color)
            tl.addWidget(badge, 0, Qt.AlignmentFlag.AlignTop)

            txt_col = QVBoxLayout()
            txt_col.setContentsMargins(0, 0, 0, 0)
            txt_col.setSpacing(4)

            top_row = QHBoxLayout()
            top_row.setSpacing(6)
            t_lbl = QLabel(title)
            t_lbl.setObjectName("RowTitle")
            t_lbl.setWordWrap(True)
            t_lbl.setSizePolicy(QSizePolicy.Policy.Expanding, QSizePolicy.Policy.Minimum)
            pill = QLabel("Activo")
            pill.setAlignment(Qt.AlignmentFlag.AlignCenter)
            pill.setSizePolicy(QSizePolicy.Policy.Maximum, QSizePolicy.Policy.Fixed)
            top_row.addWidget(t_lbl, 1)
            top_row.addWidget(pill, 0, Qt.AlignmentFlag.AlignTop)
            txt_col.addLayout(top_row)

            d_lbl = QLabel(desc)
            d_lbl.setObjectName("Sub")
            d_lbl.setWordWrap(True)
            d_lbl.setSizePolicy(QSizePolicy.Policy.Expanding, QSizePolicy.Policy.Minimum)
            txt_col.addWidget(d_lbl)

            tl.addLayout(txt_col, 1)
            l_guide.addWidget(tile)
            self.guide_items.append((kind, color, badge, pill, d_lbl))
        lay.addWidget(c_guide)

        self.control_scroll = make_touch_scroll(cont)
        self.stack.addWidget(self.control_scroll)

    def _build_pointer_page(self):
        cont = QWidget()
        lay = QVBoxLayout(cont)
        lay.setContentsMargins(0, 0, 0, 0)
        lay.setSpacing(10)

        c_spd, l_spd = self._card("Velocidad y precisión")
        l_spd.addWidget(self._make_slider_row(
            "Sensibilidad del puntero",
            "Velocidad base del cursor al mover el dedo",
            20, 250, 5, lambda v: f"{v:.2f}x", "sens", 0.01,
        ))
        l_spd.addWidget(self._divider())
        l_spd.addWidget(self._make_slider_row(
            "Aceleración dinámica",
            "Impulso extra al deslizar rápido en pantallas grandes",
            0, 100, 5, lambda v: f"{int(round(v * 100))}%", "acceleration", 0.01,
        ))
        l_spd.addWidget(self._divider())
        l_spd.addWidget(self._make_slider_row(
            "Umbral anti-movimiento",
            "Distancia mínima antes de pasar de toque a movimiento",
            8, 60, 2, lambda v: f"{int(round(v))} px", "move_threshold", 1.0,
        ))
        lay.addWidget(c_spd)

        c_tm, l_tm = self._card("Tiempos de respuesta")
        l_tm.addWidget(self._make_slider_row(
            "Tiempo máximo de clic rápido",
            "Duración máxima de un toque para contar como clic",
            14, 60, 2, lambda v: f"{int(round(v * 1000))} ms", "tap_max_time", 0.01,
        ))
        l_tm.addWidget(self._divider())
        l_tm.addWidget(self._make_slider_row(
            "Mantener para arrastrar",
            "Espera con 1 dedo quieto antes de sujetar el clic izquierdo",
            20, 100, 2, lambda v: f"{int(round(v * 1000))} ms", "drag_hold_time", 0.01,
        ))
        l_tm.addWidget(self._divider())
        l_tm.addWidget(self._make_slider_row(
            "Retardo al activar desde botón",
            "Espera breve para evitar toques accidentales al encender",
            0, 50, 5, lambda v: f"{int(round(v * 1000))} ms", "activate_delay", 0.01,
        ))
        lay.addWidget(c_tm)

        c_rot, l_rot = self._card("Orientación de ejes")
        l_rot.addWidget(make_label(tr("Auto sigue la pantalla DSI-1 en tiempo real (útil fijarlo solo si una app fuerza ejes)."), "Sub", wrap=True))
        rot_grid = QGridLayout()
        rot_grid.setSpacing(6)
        self.rot_grp = QButtonGroup(self)
        self.rot_grp.setExclusive(True)
        for i, key in enumerate(["auto", "1", "2", "8", "4"]):
            b = QPushButton(tr(ROTATION_LABELS[key]))
            b.setObjectName("SegBtn")
            b.setCheckable(True)
            b.clicked.connect(lambda _c, k=key: self._set_rot_mode(k))
            self.rot_grp.addButton(b)
            b.setProperty("rot_key", key)
            rot_grid.addWidget(b, i // 3, i % 3)
        l_rot.addLayout(rot_grid)
        lay.addWidget(c_rot)

        self.pointer_scroll = make_touch_scroll(cont)
        self.stack.addWidget(self.pointer_scroll)

    def _build_gestures_page(self):
        cont = QWidget()
        lay = QVBoxLayout(cont)
        lay.setContentsMargins(0, 0, 0, 0)
        lay.setSpacing(10)

        c_clk, l_clk = self._card("Clics y arrastre")
        l_clk.addWidget(self._make_toggle_row("Toque 1 dedo = Clic izquierdo", "Tocar brevemente hace clic", "tap_click"))
        l_clk.addWidget(self._divider())
        l_clk.addWidget(self._make_toggle_row("Mantener 1 dedo = Arrastrar", "Sostiene clic izquierdo para mover ventanas o seleccionar", "drag_hold"))
        l_clk.addWidget(self._divider())
        l_clk.addWidget(self._make_toggle_row("Toque 2 dedos = Clic derecho", "Abre menús contextuales al instante", "two_finger_right_click"))
        l_clk.addWidget(self._divider())
        l_clk.addWidget(self._make_toggle_row("Toque 3 dedos = Clic central", "Útil para abrir enlaces en pestaña nueva", "three_finger_middle_click"))
        lay.addWidget(c_clk)

        c_scr, l_scr = self._card("Scroll con dos dedos")
        l_scr.addWidget(self._make_toggle_row("Deslizar 2 dedos = Scroll", "Desplazamiento vertical suave", "two_finger_scroll"))
        l_scr.addWidget(self._divider())
        l_scr.addWidget(self._make_toggle_row("Scroll natural (estilo móvil)", "Deslizar abajo sube el contenido", "natural_scroll"))
        l_scr.addWidget(self._divider())
        l_scr.addWidget(self._make_toggle_row("Scroll horizontal", "Deslizar de lado con 2 dedos", "scroll_horizontal"))
        l_scr.addWidget(self._divider())
        l_scr.addWidget(self._make_slider_row(
            "Velocidad de scroll",
            "Cuánto avanza cada movimiento de 2 dedos",
            3, 30, 1, lambda v: f"{v:.1f}x", "scroll_factor", 0.1,
        ))
        l_scr.addWidget(self._divider())
        l_scr.addWidget(self._make_slider_row(
            "Paso de scroll",
            "Menor valor = más ticks por centímetro",
            8, 40, 2, lambda v: f"{int(round(v))} px", "scroll_step", 1.0,
        ))
        lay.addWidget(c_scr)

        c_sys, l_sys = self._card("Integración con el sistema")
        l_sys.addWidget(self._make_toggle_row("Botón Asistente alterna ratón", "Usa la tecla física lateral para activar/desactivar", "assistant_key_toggle"))
        l_sys.addWidget(self._divider())
        l_sys.addWidget(self._make_toggle_row("Vibración háptica al cambiar", "Pulso háptico corto al activar o desactivar", "haptic_on_toggle"))
        l_sys.addWidget(self._divider())
        l_sys.addWidget(self._make_toggle_row("Notificaciones en pantalla", "Aviso breve al entrar o salir del modo ratón", "notifications"))
        lay.addWidget(c_sys)

        c_rst, l_rst = self._card("Mantenimiento")
        row_b = QHBoxLayout()
        row_b.setSpacing(8)
        b_rst = QPushButton(tr("Restablecer valores"))
        b_rst.setObjectName("DangerBtn")
        b_rst.clicked.connect(self._reset_defaults)
        b_svc = QPushButton(tr("Reiniciar servicio"))
        b_svc.setObjectName("ActionBtn")
        b_svc.clicked.connect(self._restart_service)
        row_b.addWidget(b_rst, 1)
        row_b.addWidget(b_svc, 1)
        l_rst.addLayout(row_b)
        lay.addWidget(c_rst)

        self.gestures_scroll = make_touch_scroll(cont)
        self.stack.addWidget(self.gestures_scroll)

    def _reflow_presets(self):
        while self.prof_grid.count():
            self.prof_grid.takeAt(0)
        cols = 2 if self.width() >= 340 else 1
        if self.width() >= 820:
            cols = 4
        for idx, tile in enumerate(self.preset_btns):
            self.prof_grid.addWidget(tile, idx // cols, idx % cols)

    def _sync_ui_from_cfg(self):
        for key, (sl, scale, fmt_fn, val_lbl) in self._sliders.items():
            sl.blockSignals(True)
            real_v = float(self.cfg.get(key, DEFAULT_CONFIG[key]))
            sl.setValue(int(round(real_v / scale)))
            val_lbl.setText(fmt_fn(real_v))
            sl.blockSignals(False)
        for key, btn in self._toggles.items():
            btn.blockSignals(True)
            self._style_toggle_btn(btn, bool(self.cfg.get(key, DEFAULT_CONFIG[key])))
            btn.blockSignals(False)
        rmode = str(self.cfg.get("rotation_mode", "auto"))
        for b in self.rot_grp.buttons():
            b.setChecked(b.property("rot_key") == rmode)
        self._update_summary()
        self._reflow_presets()

    def _update_summary(self):
        sens = float(self.cfg.get("sens", 0.85))
        acc = int(round(float(self.cfg.get("acceleration", 0.0)) * 100))
        sf = float(self.cfg.get("scroll_factor", 1.0))
        nat = tr("Natural" if self.cfg.get("natural_scroll", True) else "Clásico")
        rm = tr(ROTATION_LABELS.get(str(self.cfg.get("rotation_mode", "auto")), "Auto"))
        self.preset_summary.setText(tr(
            "Sensibilidad {sens:.2f}x  ·  Aceleración {acc}%  ·  Scroll {sf:.1f}x ({nat})  ·  Ejes {rm}",
            sens=sens, acc=acc, sf=sf, nat=nat, rm=rm,
        ))
        self._update_guide_badges()

    def _update_guide_badges(self):
        if not hasattr(self, "guide_items"):
            return
        tap_on = bool(self.cfg.get("tap_click", True))
        drag_on = bool(self.cfg.get("drag_hold", True))
        rc_on = bool(self.cfg.get("two_finger_right_click", True))
        sc_on = bool(self.cfg.get("two_finger_scroll", True))
        nat_on = bool(self.cfg.get("natural_scroll", True))
        mid_on = bool(self.cfg.get("three_finger_middle_click", True))
        asst_on = bool(self.cfg.get("assistant_key_toggle", True))
        hold_ms = int(round(float(self.cfg.get("drag_hold_time", 0.42)) * 1000))

        for kind, color, badge, pill, d_lbl in self.guide_items:
            active = True
            text = tr("Activo")
            if kind == "one":
                text = tr("Clic izq. ON" if tap_on else "Solo puntero")
                d_lbl.setText(
                    tr("Desliza para mover el puntero; toque rápido hace clic izquierdo.")
                    if tap_on
                    else tr("Desliza para mover el puntero (clic por toque desactivado).")
                )
            elif kind == "hold":
                active = drag_on
                text = f"{hold_ms} ms" if drag_on else tr("Desactivado")
                d_lbl.setText(
                    tr("Mantén quieto {hold_ms} ms para sostener el clic izquierdo y arrastrar.", hold_ms=hold_ms)
                    if drag_on
                    else tr("Arrastre automático desactivado (actívalo en la pestaña Gestos).")
                )
            elif kind == "two":
                active = rc_on or sc_on
                if rc_on and sc_on:
                    text = tr("Clic + Scroll")
                elif rc_on:
                    text = tr("Solo clic der.")
                elif sc_on:
                    text = tr("Solo scroll")
                else:
                    text = tr("Desactivado")
                click_txt = tr("clic derecho" if rc_on else "sin clic")
                scroll_txt = tr("scroll natural" if nat_on else "scroll clásico") if sc_on else tr("desactivado")
                d_lbl.setText(tr("Toque = {click_txt} · Deslizar = {scroll_txt}.", click_txt=click_txt, scroll_txt=scroll_txt))
            elif kind == "three":
                active = mid_on
                text = tr("Clic central" if mid_on else "Desactivado")
            elif kind == "assistant":
                active = asst_on
                text = tr("Botón activo" if asst_on else "Bloqueado")

            badge.set_active(active)
            pill.setText(text)
            if active:
                pill.setStyleSheet(
                    f"QLabel {{ background: #13253D; border: 1px solid {color}; border-radius: 9px; "
                    f"padding: 2px 8px; font-size: 10px; font-weight: 700; color: {color}; }}"
                )
            else:
                pill.setStyleSheet(
                    "QLabel { background: #1D2029; border: 1px solid #353B4B; border-radius: 9px; "
                    "padding: 2px 8px; font-size: 10px; font-weight: 700; color: #8E8E93; }"
                )

    def _flush_save(self):
        save_config(self.cfg)

    def _apply_preset(self, vals: dict, pname: str):
        self.cfg.update(vals)
        self._sync_ui_from_cfg()
        self._flush_save()
        self.sub_lbl.setText(tr("Perfil aplicado: {pname}", pname=pname))

    def _set_rot_mode(self, key: str):
        self.cfg["rotation_mode"] = key
        self._update_summary()
        self._flush_save()

    def _toggle_test_pad(self):
        vis = not self.test_pad.isVisible()
        self.test_pad.setVisible(vis)
        self.test_open_btn.setText(tr("Ocultar probador" if vis else "Abrir probador"))
        # Pause kinetic scroller only while test pad is open so dragging works inside the pad
        sc = self.control_scroll
        vp = sc.viewport()
        if vis:
            QScroller.ungrabGesture(vp)
        else:
            QScroller.grabGesture(vp, QScroller.ScrollerGestureType.LeftMouseButtonGesture)
            props = QScroller.scroller(vp).scrollerProperties()
            props.setScrollMetric(QScrollerProperties.ScrollMetric.DragStartDistance, 0.004)
            props.setScrollMetric(QScrollerProperties.ScrollMetric.DecelerationFactor, 0.88)
            props.setScrollMetric(
                QScrollerProperties.ScrollMetric.HorizontalOvershootPolicy,
                QScrollerProperties.OvershootPolicy.OvershootAlwaysOff,
            )
            QScroller.scroller(vp).setScrollerProperties(props)

    def _toggle_mouse_mode(self):
        target = "off" if self.daemon_active else "on"
        sock_cmd(target, timeout=1.0)
        QTimer.singleShot(220, self.refresh_status)

    def _reset_defaults(self):
        self.cfg = dict(DEFAULT_CONFIG)
        self._sync_ui_from_cfg()
        self._flush_save()
        self.sub_lbl.setText(tr("Valores predeterminados restaurados"))

    def _restart_service(self):
        self.sub_lbl.setText(tr("Reiniciando v60-mouse.service..."))
        import threading
        def _do():
            try:
                subprocess.run(["pkexec", "systemctl", "restart", "v60-mouse.service"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=15.0)
            except Exception:
                pass
        threading.Thread(target=_do, daemon=True).start()
        QTimer.singleShot(1400, self.refresh_status)

    def refresh_status(self):
        raw = sock_cmd("info", timeout=0.5)
        if raw.startswith("{"):
            try:
                data = json.loads(raw)
                self.daemon_active = bool(data.get("active", False))
                self.hw_rotation = int(data.get("effective_rotation", data.get("rotation", 1)))
                ts = data.get("touchscreen", "")
                if ts:
                    self.touch_name = ts
            except ValueError:
                pass
        else:
            st = sock_cmd("status", timeout=0.4)
            self.daemon_active = (st == "1")

        self.state_pill.setText(tr("● Activo" if self.daemon_active else "● Inactivo"))
        self.state_pill.setObjectName("PillOk" if self.daemon_active else "PillOff")
        self.state_pill.style().unpolish(self.state_pill)
        self.state_pill.style().polish(self.state_pill)

        self.rot_pill.setText(tr(HW_ROT_NAMES.get(self.hw_rotation, f"Rot {self.hw_rotation}")))

        if self.daemon_active:
            self.power_btn.setText(tr("Desactivar Modo Ratón"))
            self.power_btn.setObjectName("PowerOnBtn")
        else:
            self.power_btn.setText(tr("Activar Modo Ratón"))
            self.power_btn.setObjectName("PowerOffBtn")
        self.power_btn.style().unpolish(self.power_btn)
        self.power_btn.style().polish(self.power_btn)

        self.hero_info.setText(tr("{touch_name}  ·  Ajustes aplicados en vivo", touch_name=self.touch_name))

    def _switch_tab(self, idx: int):
        self.stack.setCurrentIndex(idx)
        btn = self.nav_grp.button(idx)
        if btn:
            btn.setChecked(True)

    def _handle_back(self):
        if self.stack.currentIndex() != 0:
            self._switch_tab(0)
        else:
            self.close()

    def keyPressEvent(self, ev):
        if ev.key() in (Qt.Key.Key_Back, Qt.Key.Key_Escape) or (
            ev.key() == Qt.Key.Key_Left and bool(ev.modifiers() & Qt.KeyboardModifier.AltModifier)
        ):
            self._handle_back()
            ev.accept()
            return
        super().keyPressEvent(ev)

    def resizeEvent(self, ev):
        super().resizeEvent(ev)
        self._reflow_presets()

    def changeEvent(self, ev):
        super().changeEvent(ev)
        if ev.type() == QEvent.Type.WindowStateChange:
            if self.isMinimized():
                self.poll_timer.stop()
            elif self.isVisible():
                self.poll_timer.start()
                self.refresh_status()

    def closeEvent(self, ev):
        if self.save_timer.isActive():
            self.save_timer.stop()
            self._flush_save()
        self.poll_timer.stop()
        super().closeEvent(ev)


def main():
    if try_raise_existing("v60-mouse"):
        sys.exit(0)
    app = QApplication(sys.argv)
    install_qt_translator(app)
    app.setQuitOnLastWindowClosed(True)
    win = MouseConfigApp()
    bind_single_instance(app, "v60-mouse", win)
    win.show()
    sys.exit(app.exec())


if __name__ == "__main__":
    main()
