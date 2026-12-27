#!/usr/bin/env python3
"""V60 Monitor - Estilo iOS / Google Pixel en tiempo real (LG V60 ThinQ 5G).
- Adaptacion real a cambios de escala/resolucion en Plasma Mobile ("Ajustar pantalla") y DisplayPort.
- Sin restricciones de ancho minimo que desborden en pantallas estrechas (funciona desde 320px).
- Ejecucion estrictamente bajo demanda: sin procesos en segundo plano al cerrar o minimizar.
"""

import glob
import os
import re
import signal
import subprocess
import sys
import time
from v60_i18n import bind_single_instance, install_qt_translator, tr, try_raise_existing
from PyQt6.QtCore import QEvent, QPointF, QRectF, Qt, QThread, QTimer, pyqtSignal
from PyQt6.QtGui import QColor, QFont, QGuiApplication, QLinearGradient, QPainter, QPainterPath, QPen
from PyQt6.QtWidgets import (
    QApplication,
    QButtonGroup,
    QFrame,
    QGridLayout,
    QHBoxLayout,
    QLabel,
    QMainWindow,
    QProgressBar,
    QPushButton,
    QScrollArea,
    QScroller,
    QScrollerProperties,
    QSizePolicy,
    QStackedWidget,
    QVBoxLayout,
    QWidget,
)

QSS = """
QMainWindow, QWidget#Root { background: #000000; color: #F2F2F7; font-family: sans-serif; font-size: 12px; }
QScrollArea, QWidget#ScrollBody { background: #000000; border: none; }
QScrollBar:vertical, QScrollBar:horizontal { width: 0px; height: 0px; background: transparent; }
QFrame#Card { background: #12141A; border: 1px solid #1F2430; border-radius: 20px; }
QFrame#Tile { background: #191D26; border: 1px solid #242A38; border-radius: 14px; }
QFrame#Divider { background: #1F2430; max-height: 1px; min-height: 1px; }
QFrame#NavBar { background: #0D0F14; border-top: 1px solid #1F2430; }

QLabel#HeroTitle { font-size: 20px; font-weight: 800; color: #FFFFFF; }
QLabel#Sub { font-size: 11px; color: #8E8E93; }
QLabel#Sec { font-size: 11px; font-weight: 700; color: #8E8E93; letter-spacing: 0.3px; }
QLabel#RowTitle { font-size: 12px; font-weight: 600; color: #E5E5EA; }
QLabel#RowVal { font-size: 12px; font-weight: 700; color: #FFFFFF; }
QLabel#TileTitle { font-size: 10px; font-weight: 700; color: #8E8E93; }
QLabel#TileVal { font-size: 16px; font-weight: 800; color: #FFFFFF; }
QLabel#TileSub { font-size: 10px; color: #8E8E93; }

QLabel#PillOk { background: #0B2E1A; border: 1px solid #30D158; border-radius: 10px; padding: 3px 8px; font-size: 10px; font-weight: 700; color: #30D158; }
QLabel#PillWarn { background: #332205; border: 1px solid #FF9F0A; border-radius: 10px; padding: 3px 8px; font-size: 10px; font-weight: 700; color: #FF9F0A; }
QLabel#PillNo { background: #330E0C; border: 1px solid #FF453A; border-radius: 10px; padding: 3px 8px; font-size: 10px; font-weight: 700; color: #FF453A; }
QLabel#PillInfo { background: #191D26; border: 1px solid #2C3344; border-radius: 10px; padding: 3px 8px; font-size: 10px; font-weight: 700; color: #5AC8FA; }

QPushButton#ActionBtn { background: #191D26; border: 1px solid #2C3344; border-radius: 12px; padding: 5px 9px; font-size: 11px; font-weight: 700; color: #F2F2F7; }
QPushButton#ActionBtn:hover { border-color: #0A84FF; color: #5AC8FA; }
QPushButton#CloseBtn { background: #2D1111; border: 1px solid #FF453A; border-radius: 12px; padding: 5px 9px; font-size: 11px; font-weight: 700; color: #FF6961; }

QPushButton#NavBtn { background: transparent; border: none; border-radius: 14px; padding: 6px 2px; font-size: 10px; font-weight: 700; color: #8E8E93; }
QPushButton#NavBtn:checked { background: #13253D; color: #5AC8FA; }

QProgressBar { background: #222734; border: none; border-radius: 3px; height: 6px; }
QProgressBar::chunk { background: #0A84FF; border-radius: 3px; }
"""

PAGE_SIZE = os.sysconf("SC_PAGE_SIZE") if hasattr(os, "sysconf") else 4096


def rsys(path, default=""):
    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            return f.read().strip()
    except Exception:
        return default


def rint(path, default=0):
    val = rsys(path, "")
    try:
        return int(val)
    except Exception:
        return default


def active_bracket(raw, default="--"):
    txt = (raw or "").strip()
    if not txt:
        return default
    m = re.search(r"\[([^\]]+)\]", txt)
    return m.group(1).strip() if m else txt


def set_bar_color(bar: QProgressBar, pct: float, default_col="#0A84FF"):
    if pct >= 85:
        col = "#FF453A"
    elif pct >= 65:
        col = "#FF9F0A"
    else:
        col = default_col
    if bar.property("last_col") != col:
        bar.setProperty("last_col", col)
        bar.setStyleSheet(f"QProgressBar::chunk {{ background: {col}; border-radius: 3px; }}")


def make_label(text="--", obj_name="RowVal", align=Qt.AlignmentFlag.AlignLeft, wrap=False):
    lb = QLabel(text)
    lb.setObjectName(obj_name)
    lb.setAlignment(align | Qt.AlignmentFlag.AlignVCenter)
    lb.setWordWrap(wrap)
    lb.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Minimum if wrap else QSizePolicy.Policy.Preferred)
    return lb


class RingGauge(QWidget):
    """Anillo de actividad estilo Apple Watch / Pixel Battery."""

    def __init__(self, title, col):
        super().__init__()
        self.title = title
        self.col = col
        self.val = 0
        self.sub = "--"
        self.setMinimumHeight(88)
        self.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)

    def set_data(self, val, sub, col=None):
        val = max(0, min(100, int(val)))
        new_col = col or self.col
        if val != self.val or sub != self.sub or new_col != self.col:
            self.val = val
            self.sub = sub
            self.col = new_col
            self.update()

    def paintEvent(self, _e):
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.Antialiasing)
        w, h = self.width(), self.height()
        sz = max(34, min(w - 12, h - 24))
        rc = QRectF((w - sz) / 2, 3, sz, sz)
        c = QColor(self.col)
        bg = QColor(c.red(), c.green(), c.blue(), 42)
        pen_w = 6.5 if sz >= 52 else 5.0
        p.setPen(QPen(bg, pen_w, Qt.PenStyle.SolidLine, Qt.PenCapStyle.RoundCap))
        p.drawArc(rc, 90 * 16, -360 * 16)
        p.setPen(QPen(c, pen_w, Qt.PenStyle.SolidLine, Qt.PenCapStyle.RoundCap))
        p.drawArc(rc, 90 * 16, int(-360 * 16 * (self.val / 100.0)))

        p.setPen(QColor("#FFFFFF"))
        p.setFont(QFont("sans-serif", 11 if sz >= 52 else 9, QFont.Weight.Bold))
        p.drawText(rc, Qt.AlignmentFlag.AlignCenter, f"{self.val}%")
        p.setPen(QColor("#8E8E93"))
        p.setFont(QFont("sans-serif", 8, QFont.Weight.Bold))
        p.drawText(QRectF(0, h - 18, w, 16), Qt.AlignmentFlag.AlignCenter, f"{self.title} · {self.sub}")


class SmoothChart(QWidget):
    """Gráfica suave estilo Apple Health / Pixel con degradado translúcido y auto-ajuste."""

    def __init__(self, series_meta, fixed_max=100.0, unit="%", height=114, series_units=None, per_series_max=None):
        super().__init__()
        self.series_meta = series_meta
        self.fixed_max = fixed_max
        self.unit = unit
        self.series_units = series_units
        self.per_series_max = per_series_max
        self.n_pts = 50
        self.data = [[0.0] * self.n_pts for _ in series_meta]
        self.setMinimumHeight(height)
        self.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)

    def push(self, *vals):
        for i, v in enumerate(vals):
            if i < len(self.data):
                self.data[i] = (self.data[i] + [float(v)])[-self.n_pts :]
        self.update()

    def clear(self):
        self.data = [[0.0] * self.n_pts for _ in self.series_meta]
        self.update()

    def paintEvent(self, _e):
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.Antialiasing)
        w, h = self.width(), self.height()

        p.setPen(Qt.PenStyle.NoPen)
        p.setBrush(QColor("#161A23"))
        p.drawRoundedRect(QRectF(0, 0, w, h), 14, 14)

        top_pad = 24
        bot_pad = 10
        pad_x = 8
        plot_h = max(24, h - top_pad - bot_pad)
        plot_w = max(40, w - 2 * pad_x)

        # Leyenda que se reparte equitativamente para no salirse de cuadro nunca
        n_ser = max(1, len(self.series_meta))
        slot_w = (w - 16) / n_ser
        p.setFont(QFont("sans-serif", 8, QFont.Weight.Bold))
        for idx, (name, col) in enumerate(self.series_meta):
            arr = self.data[idx]
            cur_v = arr[-1]
            sx = 8 + idx * slot_w
            p.setBrush(QColor(col))
            p.setPen(Qt.PenStyle.NoPen)
            p.drawEllipse(QPointF(sx + 4, 12), 3.2, 3.2)
            u = self.series_units[idx] if (self.series_units and idx < len(self.series_units)) else self.unit
            txt = f"{name} {cur_v:.0f}%" if u == "%" else f"{name} {cur_v:.1f}{u}"
            p.setPen(QColor("#E5E5EA"))
            p.drawText(QRectF(sx + 10, 4, max(20, slot_w - 12), 16), Qt.AlignmentFlag.AlignVCenter, txt)

        shared_ymax = float(self.fixed_max) if self.fixed_max is not None else max(1.0, max((max(a) for a in self.data), default=1.0) * 1.2)

        p.setPen(QPen(QColor("#232938"), 1, Qt.PenStyle.DotLine))
        for g in (0.25, 0.5, 0.75):
            yg = int(top_pad + plot_h * g)
            p.drawLine(pad_x, yg, w - pad_x, yg)

        p.setPen(QColor("#636366"))
        p.setFont(QFont("sans-serif", 7))
        if self.per_series_max:
            lbl_parts = []
            for idx, base_m in enumerate(self.per_series_max):
                smax = max(float(base_m), max(self.data[idx], default=0.0) * 1.15)
                u = self.series_units[idx] if (self.series_units and idx < len(self.series_units)) else ""
                lbl_parts.append(f"{smax:.0f}{u}")
            p.drawText(QRectF(pad_x, top_pad + 1, plot_w - 2, 12), Qt.AlignmentFlag.AlignRight, " / ".join(lbl_parts))
        else:
            p.drawText(QRectF(pad_x, top_pad + 1, plot_w - 2, 12), Qt.AlignmentFlag.AlignRight, f"{shared_ymax:.0f}{self.unit}")

        for idx, (_name, col) in enumerate(self.series_meta):
            arr = self.data[idx]
            if self.per_series_max and idx < len(self.per_series_max):
                ymax = max(float(self.per_series_max[idx]), max(arr, default=0.0) * 1.15)
            else:
                ymax = shared_ymax
            pts = []
            for i, v in enumerate(arr):
                x = pad_x + plot_w * (i / (self.n_pts - 1))
                norm = max(0.0, min(1.0, v / max(0.001, ymax)))
                y = (top_pad + plot_h) - plot_h * norm
                pts.append(QPointF(x, y))

            path = QPainterPath()
            fill_path = QPainterPath()
            path.moveTo(pts[0])
            fill_path.moveTo(pts[0].x(), top_pad + plot_h)
            fill_path.lineTo(pts[0])
            for i in range(1, len(pts)):
                mid_x = (pts[i - 1].x() + pts[i].x()) / 2.0
                c1 = QPointF(mid_x, pts[i - 1].y())
                c2 = QPointF(mid_x, pts[i].y())
                path.cubicTo(c1, c2, pts[i])
                fill_path.cubicTo(c1, c2, pts[i])
            fill_path.lineTo(pts[-1].x(), top_pad + plot_h)
            fill_path.closeSubpath()

            c = QColor(col)
            grad = QLinearGradient(0, top_pad, 0, top_pad + plot_h)
            grad.setColorAt(0.0, QColor(c.red(), c.green(), c.blue(), 68))
            grad.setColorAt(1.0, QColor(c.red(), c.green(), c.blue(), 2))
            p.fillPath(fill_path, grad)
            p.setPen(QPen(c, 2.1))
            p.drawPath(path)

            p.setBrush(c)
            p.setPen(Qt.PenStyle.NoPen)
            p.drawEllipse(pts[-1], 3.2, 3.2)


class BatteryBar(QWidget):
    """Barra visual moderna estilo iOS / Pixel para estado de carga y salud."""

    def __init__(self):
        super().__init__()
        self.pct = 0
        self.mode = "BAT"
        self.label = "--"
        self.setFixedHeight(32)
        self.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)

    def set_state(self, pct, mode, label):
        self.pct = max(0, min(100, int(pct)))
        self.mode = mode
        self.label = label
        self.update()

    def paintEvent(self, _e):
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.Antialiasing)
        w, h = self.width(), self.height()
        p.setPen(Qt.PenStyle.NoPen)
        p.setBrush(QColor("#1B202C"))
        p.drawRoundedRect(QRectF(0, 0, w, h), 11, 11)

        col = (
            QColor("#30D158") if self.mode in ("CHG", "QI", "FULL")
            else (QColor("#5AC8FA") if self.mode == "BYP"
            else (QColor("#FF453A") if self.pct <= 20 else QColor("#0A84FF")))
        )
        fill_w = max(12.0, w * (self.pct / 100.0))
        p.setBrush(QColor(col.red(), col.green(), col.blue(), 95))
        p.drawRoundedRect(QRectF(0, 0, fill_w, h), 11, 11)

        p.setPen(QColor("#FFFFFF"))
        p.setFont(QFont("sans-serif", 9, QFont.Weight.Bold))
        p.drawText(QRectF(12, 0, max(20, w - 24), h), Qt.AlignmentFlag.AlignCenter, self.label)


class ResponsiveGrid(QWidget):
    """Reorganiza tarjetas limpiamente en 1, 2 o 4 columnas sin forzar ancho mínimo."""

    def __init__(self, items, spacing=8):
        super().__init__()
        self.items = list(items)
        self.cols = 0
        self.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        self.grid = QGridLayout(self)
        self.grid.setContentsMargins(0, 0, 0, 0)
        self.grid.setSpacing(spacing)
        self.relayout(1)

    def relayout(self, cols):
        cols = max(1, cols)
        if cols == self.cols:
            return
        self.cols = cols
        while self.grid.count():
            self.grid.takeAt(0)
        for idx, w in enumerate(self.items):
            self.grid.addWidget(w, idx // cols, idx % cols)
        for c in range(6):
            self.grid.setColumnStretch(c, 1 if c < cols else 0)


class SlowProbeWorker(QThread):
    data_ready = pyqtSignal(dict)
    SYS_SERVICES = (
        "v60-thermal-manager", "v60-mouse", "v60-sdx55-rfsd", "v60-power-tune",
        "iio-sensor-proxy", "hexagonrpcd", "NetworkManager", "ModemManager", "bluetooth", "sshd",
    )
    USR_SERVICES = ("v60-jack-switch", "v60-hdmi-dock", "v60-mouse-close-pill", "pipewire")

    def __init__(self):
        super().__init__()
        self._running = True
        self._paused = False

    def set_paused(self, paused: bool):
        self._paused = paused

    def stop(self):
        self._running = False
        self.wait(3000)

    @staticmethod
    def _run(cmd, timeout=1.0):
        try:
            r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
            return r.stdout.strip() if r.returncode == 0 else ""
        except Exception:
            return ""

    @staticmethod
    def _probe_services(services, user=False):
        cmd = ["systemctl"] + (["--user"] if user else []) + ["is-active"] + list(services)
        try:
            r = subprocess.run(cmd, capture_output=True, text=True, timeout=1.2)
            lines = r.stdout.splitlines()
            return {s: (i < len(lines) and lines[i].strip() == "active") for i, s in enumerate(services)}
        except Exception:
            return {s: False for s in services}

    def run(self):
        while self._running:
            if not self._paused:
                info = {}
                wl = self._run(["/usr/sbin/iw", "dev", "wlp1s0", "link"])
                if not self._running:
                    break
                ssid = next((l.split("SSID:", 1)[1].strip() for l in wl.splitlines() if "SSID:" in l), tr("Sin conexión"))
                sig = next((l.split("signal:", 1)[1].strip() for l in wl.splitlines() if "signal:" in l), "")
                txr = next((l.split("tx bitrate:", 1)[1].split()[0] + " Mbps" for l in wl.splitlines() if "tx bitrate:" in l), "")
                info["wifi"] = f"{ssid} {sig} {txr}".strip()

                ip_out = self._run(["ip", "-4", "-br", "addr"])
                if not self._running:
                    break
                ips = " · ".join(
                    f"{ln.split()[0]} {ln.split()[2].split('/')[0]}"
                    for ln in ip_out.splitlines()
                    if not ln.startswith("lo ") and len(ln.split()) >= 3
                )
                info["ips"] = ips or tr("Sin IP")

                srvs = self._probe_services(self.SYS_SERVICES, user=False)
                if not self._running:
                    break
                srvs.update(self._probe_services(self.USR_SERVICES, user=True))
                info["services"] = srvs
                if not self._running:
                    break

                orient_raw = self._run([
                    "busctl", "get-property",
                    "net.hadess.SensorProxy", "/net/hadess/SensorProxy",
                    "net.hadess.SensorProxy", "AccelerometerOrientation",
                ])
                info["orient"] = orient_raw.split('"')[1] if '"' in orient_raw else "--"
                if not self._running:
                    break

                amx = self._run(["sh", "-c", "amixer -c 0 contents 2>/dev/null | grep -A2 \"name='Headphone Jack'\""])
                info["jack"] = tr("Conectado") if "values=on" in amx else tr("Desconectado")
                try:
                    info["waydroid"] = subprocess.run(["pgrep", "-f", "lxc-start.*waydroid"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2.0).returncode == 0
                except Exception:
                    info["waydroid"] = False
                if self._running:
                    self.data_ready.emit(info)

            for _ in range(30):
                if not self._running:
                    break
                self.msleep(100)


class V60Telemetry(QMainWindow):
    def __init__(self):
        super().__init__()
        self.setWindowTitle(tr("V60 Monitor"))
        self.setStyleSheet(QSS)
        self.setMinimumSize(280, 360)

        self.pcpu = {}
        self.pdsk = None
        self.psd = None
        self.pgpu_ns = None
        self.pnet = {}
        self.pproc = {}
        self.pproc_all_cpu = None
        self.ptm = time.time()
        self.paused = False
        self._bg_paused = False
        self.sort_by_ram = False
        self.proc_filter = "all"
        self.interval_ms = 1000
        self._hooked_screen = None
        self._reset_session_stats()

        self.slow_info = {
            "wifi": tr("Buscando..."),
            "ips": "--",
            "services": {},
            "orient": "--",
            "jack": "--",
            "waydroid": False,
        }

        self._build_ui()

        self.worker = SlowProbeWorker()
        self.worker.data_ready.connect(self._on_slow_data)
        self.worker.start()

        self.timer = QTimer(self)
        self.timer.timeout.connect(self.tick)
        self.timer.start(self.interval_ms)

        self._hook_screen_signals()
        self._apply_responsive_layout()
        app_inst = QGuiApplication.instance()
        if app_inst:
            app_inst.applicationStateChanged.connect(self._on_app_state_changed)
        self.tick()

    def _reset_session_stats(self):
        self.stats = {
            "start_t": time.time(),
            "samples": 0,
            "cpu_sum": 0.0,
            "cpu_max": 0.0,
            "gpu_max": 0.0,
            "ram_max_mb": 0,
            "temp_max": 0,
            "pwr_max_w": 0.0,
            "disk_r_max": 0.0,
            "disk_w_max": 0.0,
            "net_rx_max": 0.0,
            "net_tx_max": 0.0,
            "net_rx_total_mb": 0.0,
            "net_tx_total_mb": 0.0,
        }

    def _card(self, title):
        f = QFrame()
        f.setObjectName("Card")
        f.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        l = QVBoxLayout(f)
        l.setContentsMargins(14, 12, 14, 12)
        l.setSpacing(8)
        lb = make_label(title, "Sec")
        l.addWidget(lb)
        return f, l

    def _tile(self, title):
        f = QFrame()
        f.setObjectName("Tile")
        f.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        l = QVBoxLayout(f)
        l.setContentsMargins(10, 8, 10, 8)
        l.setSpacing(2)
        lt = make_label(title, "TileTitle")
        lv = make_label("--", "TileVal")
        ls = make_label("--", "TileSub")
        l.addWidget(lt)
        l.addWidget(lv)
        l.addWidget(ls)
        return f, lv, ls

    @staticmethod
    def _add_row(lay, title, add_divider=True):
        row = QHBoxLayout()
        row.setSpacing(6)
        lt = make_label(title, "RowTitle", wrap=True)
        lv = make_label("--", "RowVal", align=Qt.AlignmentFlag.AlignRight, wrap=True)
        row.addWidget(lt, 1)
        row.addWidget(lv, 1)
        lay.addLayout(row)
        if add_divider:
            div = QFrame()
            div.setObjectName("Divider")
            lay.addWidget(div)
        return lv

    def _scroll_page(self, content):
        sc = QScrollArea()
        sc.setWidgetResizable(True)
        sc.setFrameShape(QFrame.Shape.NoFrame)
        sc.setHorizontalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
        sc.setVerticalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)

        # Deslizamiento táctil con inercia estilo Android/iOS sin barra lateral
        vp = sc.viewport()
        vp.setAttribute(Qt.WidgetAttribute.WA_AcceptTouchEvents, True)
        QScroller.grabGesture(vp, QScroller.ScrollerGestureType.LeftMouseButtonGesture)
        props = QScroller.scroller(vp).scrollerProperties()
        props.setScrollMetric(QScrollerProperties.ScrollMetric.DragStartDistance, 0.004)
        props.setScrollMetric(QScrollerProperties.ScrollMetric.DecelerationFactor, 0.88)
        props.setScrollMetric(QScrollerProperties.ScrollMetric.MaximumVelocity, 0.65)
        props.setScrollMetric(QScrollerProperties.ScrollMetric.OvershootDragResistanceFactor, 0.25)
        props.setScrollMetric(
            QScrollerProperties.ScrollMetric.HorizontalOvershootPolicy,
            QScrollerProperties.OvershootPolicy.OvershootAlwaysOff,
        )
        QScroller.scroller(vp).setScrollerProperties(props)

        wrap = QWidget()
        wrap.setObjectName("ScrollBody")
        wrap.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        lay = QVBoxLayout(wrap)
        lay.setContentsMargins(8, 4, 8, 12)
        lay.setSpacing(10)
        lay.addWidget(content)
        lay.addStretch()
        sc.setWidget(wrap)
        return sc

    def _build_ui(self):
        root = QWidget()
        root.setObjectName("Root")
        self.setCentralWidget(root)
        main_lay = QVBoxLayout(root)
        main_lay.setContentsMargins(0, 8, 0, 0)
        main_lay.setSpacing(6)

        # Cabecera estilo iOS / Pixel
        hdr_w = QWidget()
        hdr_w.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        hdr = QHBoxLayout(hdr_w)
        hdr.setContentsMargins(12, 0, 12, 2)
        hdr.setSpacing(6)

        title_box = QVBoxLayout()
        title_box.setSpacing(1)
        t = make_label(tr("Monitor V60"), "HeroTitle")
        self.lb_up = make_label(tr("Iniciando..."), "Sub")
        title_box.addWidget(t)
        title_box.addWidget(self.lb_up)

        self.btn_rate = QPushButton("1s")
        self.btn_rate.setObjectName("ActionBtn")
        self.btn_rate.clicked.connect(self._cycle_rate)
        self.btn_pause = QPushButton(tr("Pausar"))
        self.btn_pause.setObjectName("ActionBtn")
        self.btn_pause.clicked.connect(self._toggle_pause)
        btn_exit = QPushButton(tr("Salir"))
        btn_exit.setObjectName("CloseBtn")
        btn_exit.clicked.connect(self.close)

        hdr.addLayout(title_box, 1)
        hdr.addWidget(self.btn_rate)
        hdr.addWidget(self.btn_pause)
        hdr.addWidget(btn_exit)
        main_lay.addWidget(hdr_w)

        # 4 anillos globales
        rings_wrap = QWidget()
        rings_wrap.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        rw_l = QVBoxLayout(rings_wrap)
        rw_l.setContentsMargins(10, 0, 10, 0)
        c_rings, l_rings = self._card(tr("ESTADO ACTUAL"))
        l_rings.setContentsMargins(10, 8, 10, 8)
        self.g_cpu = RingGauge("CPU", "#5AC8FA")
        self.g_gpu = RingGauge("GPU", "#30D158")
        self.g_ram = RingGauge("RAM", "#BF5AF2")
        self.g_bat = RingGauge("BAT", "#30D158")
        self.gauge_grid = ResponsiveGrid([self.g_cpu, self.g_gpu, self.g_ram, self.g_bat], spacing=4)
        l_rings.addWidget(self.gauge_grid)
        rw_l.addWidget(c_rings)
        main_lay.addWidget(rings_wrap)

        # Pila de páginas
        self.stack = QStackedWidget()
        self.stack.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Expanding)
        main_lay.addWidget(self.stack, 1)

        # ---------------- PÁGINA 0: RESUMEN ----------------
        c_perf, l_perf = self._card(tr("RENDIMIENTO EN TIEMPO REAL"))
        self.ch_perf = SmoothChart([("CPU", "#5AC8FA"), ("GPU", "#30D158"), ("RAM", "#BF5AF2")], fixed_max=100.0, unit="%", height=118)
        self.lb_live_perf = make_label("--", "Sub", wrap=True)
        l_perf.addWidget(self.ch_perf)
        l_perf.addWidget(self.lb_live_perf)

        c_pwr, l_pwr = self._card(tr("BATERÍA Y TEMPERATURA"))
        self.ch_pwr = SmoothChart(
            [(tr("Vatios"), "#FF9F0A"), (tr("Temp"), "#FF453A")],
            fixed_max=None,
            unit="",
            height=106,
            series_units=["W", "°C"],
            per_series_max=[20.0, 90.0],
        )
        self.bat_bar = BatteryBar()
        self.r_bat_est = self._add_row(l_pwr, tr("Estado de energía"))
        self.r_bat_vi = self._add_row(l_pwr, tr("Voltaje y corriente"), add_divider=False)
        l_pwr.insertWidget(1, self.ch_pwr)
        l_pwr.insertWidget(2, self.bat_bar)

        c_stats, l_stats = self._card(tr("ESTADÍSTICAS DE ESTA SESIÓN"))
        st_hdr = QHBoxLayout()
        self.lb_sess_time = make_label("0m 00s", "Sub")
        btn_rst = QPushButton(tr("Reiniciar"))
        btn_rst.setObjectName("ActionBtn")
        btn_rst.clicked.connect(self._on_reset_stats)
        st_hdr.addWidget(self.lb_sess_time, 1)
        st_hdr.addWidget(btn_rst)
        l_stats.addLayout(st_hdr)

        t_cpu, self.tv_cpu, self.ts_cpu = self._tile(tr("CPU Prom / Pico"))
        t_tmp, self.tv_tmp, self.ts_tmp = self._tile(tr("Calor / Potencia"))
        t_dsk, self.tv_dsk, self.ts_dsk = self._tile(tr("Disco Máx R / W"))
        t_net, self.tv_net, self.ts_net = self._tile(tr("Datos Sesión"))
        self.stats_grid = ResponsiveGrid([t_cpu, t_tmp, t_dsk, t_net], spacing=6)
        l_stats.addWidget(self.stats_grid)

        c_top, l_top = self._card(tr("ACTIVIDAD PRINCIPAL AHORA"))
        self.r_now_io = self._add_row(l_top, tr("Disco y Red"))
        self.top_rows = []
        for idx in range(5):
            r = self._add_row(l_top, f"App #{idx + 1}", add_divider=(idx < 4))
            self.top_rows.append((l_top.itemAt(l_top.count() - (2 if idx < 4 else 1)).layout().itemAt(0).widget(), r))

        self.grid_live = ResponsiveGrid([c_perf, c_pwr, c_stats, c_top])
        self.stack.addWidget(self._scroll_page(self.grid_live))

        # ---------------- PÁGINA 1: CPU / GPU ----------------
        c_cores, lc_cores = self._card(tr("NÚCLEOS DEL PROCESADOR (KRYO 585)"))
        b2 = QHBoxLayout()
        self.p_gov = make_label(tr("Perfil: --"), "PillInfo")
        self.p_tr = make_label(tr("Térmica: --"), "PillOk")
        b2.addWidget(self.p_gov, 1)
        b2.addWidget(self.p_tr, 1)
        lc_cores.addLayout(b2)

        self.cores = []
        core_cards = []
        for i in range(8):
            bx = QFrame()
            bx.setObjectName("Tile")
            bx.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
            bl = QVBoxLayout(bx)
            bl.setContentsMargins(8, 7, 8, 7)
            bl.setSpacing(3)
            tag = "Prime" if i == 7 else ("Big" if i >= 4 else "Little")
            lt = make_label(tr("Núcleo {i} · {tag}", i=i, tag=tag), "TileTitle")
            lv = make_label("--%", "RowVal")
            pb = QProgressBar()
            pb.setTextVisible(False)
            bl.addWidget(lt)
            bl.addWidget(lv)
            bl.addWidget(pb)
            core_cards.append(bx)
            self.cores.append((lv, pb))
        self.core_grid = ResponsiveGrid(core_cards, spacing=6)
        lc_cores.addWidget(self.core_grid)

        c_gpu, lc_gpu = self._card(tr("GRÁFICOS ADRENO 650"))
        self.ch_gpu = SmoothChart([("GPU", "#30D158"), ("CPU", "#5AC8FA")], fixed_max=100.0, unit="%", height=108)
        self.r_gpu_freq = self._add_row(lc_gpu, tr("Frecuencia actual"))
        self.r_cpu_caps = self._add_row(lc_gpu, tr("Límites CPU (LTL/BIG/PRM)"), add_divider=False)
        lc_gpu.insertWidget(1, self.ch_gpu)

        c_th, lc_th = self._card(tr("SENSORES DE TEMPERATURA"))
        self.therm_rows = {}
        therm_items = [
            (tr("Procesador Prime"), "cpu7-top-thermal"),
            (tr("Núcleos Grandes"), "cluster1-thermal"),
            (tr("Gráficos GPU"), "gpu-top-thermal"),
            (tr("Chasis (Skin)"), "skin-thermal"),
            (tr("Chip de Carga"), "pm8150b-thermal"),
            (tr("PMIC Auxiliar"), "pm8150l-thermal"),
            (tr("Batería"), "qcom-battery"),
            (tr("Antena Wi-Fi"), "wlan-thermal"),
            (tr("Memoria RAM"), "mem-thermal"),
        ]
        for label, key in therm_items:
            row = QHBoxLayout()
            row.setSpacing(8)
            ln = make_label(label, "RowTitle")
            pb = QProgressBar()
            pb.setTextVisible(False)
            lv = make_label("--°C", "RowVal", align=Qt.AlignmentFlag.AlignRight)
            row.addWidget(ln, 2)
            row.addWidget(pb, 2)
            row.addWidget(lv, 1)
            lc_th.addLayout(row)
            self.therm_rows[key] = (pb, lv)

        self.grid_cpu = ResponsiveGrid([c_cores, c_gpu, c_th])
        self.stack.addWidget(self._scroll_page(self.grid_cpu))

        # ---------------- PÁGINA 2: RED / DISCO / RAM ----------------
        c_net, lc_net = self._card(tr("TRÁFICO DE RED EN VIVO"))
        self.ch_net = SmoothChart([(tr("Bajada KB/s"), "#5AC8FA"), (tr("Subida KB/s"), "#BF5AF2")], fixed_max=None, unit="", height=108)
        lc_net.addWidget(self.ch_net)
        self.r_wifi = self._add_row(lc_net, tr("Red Wi-Fi"))
        self.r_ip = self._add_row(lc_net, tr("Dirección IP"))
        self.r_sock = self._add_row(lc_net, tr("Conexiones activas"), add_divider=False)
        self.lb_ifaces = make_label("--", "Sub", wrap=True)
        lc_net.addWidget(self.lb_ifaces)

        c_dsk, lc_dsk = self._card(tr("ALMACENAMIENTO UFS 3.0"))
        self.ch_dsk = SmoothChart([(tr("Lectura MB/s"), "#30D158"), (tr("Escritura MB/s"), "#FF9F0A")], fixed_max=None, unit="", height=108)
        lc_dsk.addWidget(self.ch_dsk)
        self.r_ufs_sp = self._add_row(lc_dsk, tr("Espacio interno"))
        self.pb_ufs = QProgressBar()
        self.pb_ufs.setTextVisible(False)
        lc_dsk.addWidget(self.pb_ufs)
        self.r_ufs_vel = self._add_row(lc_dsk, tr("Velocidad / Caché"))
        self.r_sd = self._add_row(lc_dsk, tr("Tarjeta microSD"), add_divider=False)

        c_mem, lc_mem = self._card(tr("MEMORIA RAM & ZRAM"))
        self.r_ram = self._add_row(lc_mem, tr("Memoria RAM usada"))
        self.pb_ram = QProgressBar()
        self.pb_ram.setTextVisible(False)
        lc_mem.addWidget(self.pb_ram)
        self.r_swap = self._add_row(lc_mem, tr("Memoria ZRAM / Swap"))
        self.pb_zrm = QProgressBar()
        self.pb_zrm.setTextVisible(False)
        lc_mem.addWidget(self.pb_zrm)
        self.r_swap_cfg = self._add_row(lc_mem, tr("Swappiness / Caché"), add_divider=False)

        self.grid_net = ResponsiveGrid([c_net, c_dsk, c_mem])
        self.stack.addWidget(self._scroll_page(self.grid_net))

        # ---------------- PÁGINA 3: MÓVIL / PUERTOS / SERVICIOS ----------------
        c_bat, lc_bat = self._card(tr("CARGA, BATERÍA Y USB-C"))
        self.r_b_st = self._add_row(lc_bat, tr("Estado de carga"))
        self.r_b_cap = self._add_row(lc_bat, tr("Capacidad / Salud"))
        self.r_b_usb = self._add_row(lc_bat, tr("Protocolo / Límite"))
        self.r_b_rol = self._add_row(lc_bat, tr("Rol USB-C"))
        self.r_b_dp = self._add_row(lc_bat, tr("DisplayPort Alt Mode"), add_divider=False)

        c_disp, lc_disp = self._card(tr("PANTALLA, AUDIO Y HARDWARE"))
        self.r_res_scr = self._add_row(lc_disp, tr("Pantalla / Escala"))
        self.r_oled = self._add_row(lc_disp, tr("Brillo OLED"))
        self.r_dp = self._add_row(lc_disp, tr("Monitor externo"))
        self.r_ori = self._add_row(lc_disp, tr("Orientación"))
        self.r_dac = self._add_row(lc_disp, tr("Quad DAC / Jack 3.5"))
        self.r_hw = self._add_row(lc_disp, tr("Sensores / Cámaras / USB"), add_divider=False)

        c_srv, lc_srv = self._card(tr("SERVICIOS Y ENTORNOS"))
        self.r_env = self._add_row(lc_srv, tr("Waydroid (Android)"))
        srv_grid = QGridLayout()
        srv_grid.setSpacing(5)
        self.srv_pills = {}
        all_srvs = SlowProbeWorker.SYS_SERVICES + SlowProbeWorker.USR_SERVICES
        for idx, s in enumerate(all_srvs):
            lb = make_label(s, "PillInfo", align=Qt.AlignmentFlag.AlignCenter)
            srv_grid.addWidget(lb, idx // 2, idx % 2)
            self.srv_pills[s] = lb
        lc_srv.addLayout(srv_grid)

        self.grid_hw = ResponsiveGrid([c_bat, c_disp, c_srv])
        self.stack.addWidget(self._scroll_page(self.grid_hw))

        # ---------------- PÁGINA 4: APPS / PROCESOS ----------------
        c_pr, lc_pr = self._card(tr("APLICACIONES Y PROCESOS ACTIVOS"))
        row_btn = QHBoxLayout()
        row_btn.setSpacing(6)
        self.lb_proc_cnt = make_label("--", "Sub")
        self.btn_filt = QPushButton(tr("Todos"))
        self.btn_filt.setObjectName("ActionBtn")
        self.btn_filt.clicked.connect(self._toggle_filter)
        self.btn_sort = QPushButton(tr("Por CPU"))
        self.btn_sort.setObjectName("ActionBtn")
        self.btn_sort.clicked.connect(self._toggle_sort)
        row_btn.addWidget(self.lb_proc_cnt, 1)
        row_btn.addWidget(self.btn_filt)
        row_btn.addWidget(self.btn_sort)
        lc_pr.addLayout(row_btn)

        self.proc_rows = []
        for _ in range(16):
            r_w = QFrame()
            r_w.setObjectName("Tile")
            r_w.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
            r_l = QVBoxLayout(r_w)
            r_l.setContentsMargins(10, 6, 10, 6)
            r_l.setSpacing(4)
            top_r = QHBoxLayout()
            nm_l = make_label("--", "RowTitle")
            val_l = make_label("--", "RowVal", align=Qt.AlignmentFlag.AlignRight)
            top_r.addWidget(nm_l, 3)
            top_r.addWidget(val_l, 2)
            pb = QProgressBar()
            pb.setTextVisible(False)
            pb.setFixedHeight(5)
            r_l.addLayout(top_r)
            r_l.addWidget(pb)
            lc_pr.addWidget(r_w)
            self.proc_rows.append((r_w, nm_l, pb, val_l))

        self.grid_proc = ResponsiveGrid([c_pr])
        self.stack.addWidget(self._scroll_page(self.grid_proc))

        # Barra de navegación inferior estilo iOS / Google Pixel
        nav_bar = QFrame()
        nav_bar.setObjectName("NavBar")
        nav_bar.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        nav_l = QHBoxLayout(nav_bar)
        nav_l.setContentsMargins(6, 6, 6, 8)
        nav_l.setSpacing(4)
        self.nav_group = QButtonGroup(self)
        self.nav_group.setExclusive(True)
        nav_items = [
            (tr("◉\nResumen"), 0),
            (tr("⚡\nMotor"), 1),
            (tr("⇅\nRed/Disco"), 2),
            (tr("◈\nMóvil"), 3),
            (tr("☰\nApps"), 4),
        ]
        for label, idx in nav_items:
            b = QPushButton(label)
            b.setObjectName("NavBtn")
            b.setCheckable(True)
            b.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
            if idx == 0:
                b.setChecked(True)
            self.nav_group.addButton(b, idx)
            nav_l.addWidget(b, 1)
        self.nav_group.idClicked.connect(self._on_nav_changed)
        main_lay.addWidget(nav_bar)

    def _on_nav_changed(self, idx):
        self.stack.setCurrentIndex(idx)
        if not self.paused:
            self.tick()

    def _hook_screen_signals(self):
        app = QGuiApplication.instance()
        if app:
            app.primaryScreenChanged.connect(self._on_screen_event)
        scr = self.screen() or QGuiApplication.primaryScreen()
        if scr and scr != self._hooked_screen:
            self._hooked_screen = scr
            scr.geometryChanged.connect(self._on_screen_event)
            scr.availableGeometryChanged.connect(self._on_screen_event)
            scr.logicalDotsPerInchChanged.connect(self._on_screen_event)

    def _on_screen_event(self, *_args):
        self._hook_screen_signals()
        QTimer.singleShot(50, self._sync_to_screen)

    def _sync_to_screen(self):
        # Never call setGeometry(availableGeometry()) on Wayland: it strips WindowMaximized
        # and ignores Plasma Mobile navigation/status panel margins. KWin sends resizeEvent.
        self._apply_responsive_layout()

    def _apply_responsive_layout(self):
        w = max(280, self.width())
        self.gauge_grid.relayout(2 if w < 410 else 4)
        card_cols = 2 if w >= 740 else 1
        self.grid_live.relayout(card_cols)
        self.grid_cpu.relayout(card_cols)
        self.grid_net.relayout(card_cols)
        self.grid_hw.relayout(card_cols)
        self.stats_grid.relayout(4 if w >= 900 else 2)
        self.core_grid.relayout(4 if w >= 480 else 2)

    def showEvent(self, event):
        super().showEvent(event)
        wh = self.windowHandle()
        if wh:
            wh.screenChanged.connect(self._on_screen_event)
        self._hook_screen_signals()
        self._apply_responsive_layout()

    def resizeEvent(self, event):
        super().resizeEvent(event)
        self._apply_responsive_layout()

    def _on_app_state_changed(self, state):
        # En Wayland / Plasma Mobile cambiar de app no dispara WindowMinimized:
        # pausar timer y worker cuando la app pierde foco/visibilidad (0% CPU en fondo).
        active = state == Qt.ApplicationState.ApplicationActive
        if not active:
            if not self._bg_paused:
                self._bg_paused = True
                self.timer.stop()
                self.worker.set_paused(True)
        else:
            if self._bg_paused:
                self._bg_paused = False
                if not self.paused:
                    self.worker.set_paused(False)
                    self.ptm = time.time()
                    self.pgpu_ns = None
                    self.timer.start(self.interval_ms)
                    self.tick()

    def changeEvent(self, event):
        if event.type() == QEvent.Type.WindowStateChange:
            minimized = bool(self.windowState() & Qt.WindowState.WindowMinimized)
            if minimized:
                self._bg_paused = True
                self.timer.stop()
                self.worker.set_paused(True)
            elif not self.paused:
                self._bg_paused = False
                self.worker.set_paused(False)
                self.ptm = time.time()
                self.pgpu_ns = None
                self.timer.start(self.interval_ms)
                self._sync_to_screen()
        super().changeEvent(event)

    def closeEvent(self, event):
        self.timer.stop()
        try:
            self.worker.data_ready.disconnect(self._on_slow_data)
        except Exception:
            pass
        self.worker.stop()
        event.accept()

    def _toggle_pause(self):
        self.paused = not self.paused
        self.btn_pause.setText(tr("Seguir") if self.paused else tr("Pausar"))
        self.worker.set_paused(self.paused)
        if self.paused:
            self.timer.stop()
        else:
            self.ptm = time.time()
            self.timer.start(self.interval_ms)
            self.tick()

    def _cycle_rate(self):
        rates = (500, 1000, 2000)
        idx = (rates.index(self.interval_ms) + 1) % len(rates) if self.interval_ms in rates else 1
        self.interval_ms = rates[idx]
        self.btn_rate.setText(f"{self.interval_ms / 1000:.1f}s" if self.interval_ms == 500 else f"{self.interval_ms // 1000}s")
        if not self.paused:
            self.timer.start(self.interval_ms)

    def _toggle_sort(self):
        self.sort_by_ram = not self.sort_by_ram
        self.btn_sort.setText(tr("Por RAM") if self.sort_by_ram else tr("Por CPU"))
        self.tick()

    def _toggle_filter(self):
        self.proc_filter = "heavy" if self.proc_filter == "all" else "all"
        self.btn_filt.setText(tr("Activas") if self.proc_filter == "heavy" else tr("Todos"))
        self.tick()

    def _on_reset_stats(self):
        self._reset_session_stats()
        self.ch_perf.clear()
        self.ch_pwr.clear()
        self.ch_gpu.clear()
        self.ch_net.clear()
        self.ch_dsk.clear()
        self.tick()

    def _on_slow_data(self, info):
        self.slow_info = info

    def _read_thermals(self):
        zones = {}
        for p in glob.glob("/sys/class/thermal/thermal_zone*/type"):
            tname = rsys(p)
            if tname:
                val = rint(p.replace("/type", "/temp"), 0)
                zones[tname] = val / 1000.0
        return zones

    @staticmethod
    def _read_gpu_engine_ns():
        """Lee tiempo real acumulado de GPU Adreno (ns) vía DRM fdinfo deduplicado por cliente."""
        total_ns = 0
        seen_clients = set()
        for path in glob.glob("/proc/[0-9]*/fdinfo/*"):
            try:
                with open(path, "r", encoding="utf-8", errors="ignore") as f:
                    txt = f.read()
                if "drm-engine-gpu:" not in txt:
                    continue
                cid = None
                eng_ns = 0
                for ln in txt.splitlines():
                    if ln.startswith("drm-client-id:"):
                        cid = ln.split(":", 1)[1].strip()
                    elif ln.startswith("drm-engine-gpu:"):
                        eng_ns = int(ln.split(":", 1)[1].strip().split()[0])
                if cid and cid not in seen_clients:
                    seen_clients.add(cid)
                    total_ns += eng_ns
            except Exception:
                continue
        return total_ns

    @staticmethod
    def _count_cameras():
        """Cuenta sensores físicos de cámara (excluye nodos internos CAMSS/VCM/flash)."""
        ignore = ("msm_", "dw98", "lc898", "white:", "flash", "led", "vcm", "ois")
        cnt = 0
        for p in glob.glob("/sys/class/video4linux/v4l-subdev*/name"):
            nm = rsys(p).lower()
            if nm and not any(nm.startswith(pref) or pref in nm for pref in ignore):
                cnt += 1
        return cnt

    @staticmethod
    def _count_usb_devices():
        """Cuenta dispositivos USB físicos (excluye interfaces como 1-1:1.0)."""
        return sum(1 for p in glob.glob("/sys/bus/usb/devices/*-*") if ":" not in os.path.basename(p))

    @staticmethod
    def _dp_altmode_active():
        """Detecta DisplayPort Alt Mode real sobre partner conectado o conector DRM DP-1."""
        for p in glob.glob("/sys/class/typec/port0-partner/port0-partner.*/active"):
            svid = rsys(p.replace("/active", "/svid"), "").lower()
            if svid == "ff01" and rsys(p, "no") == "yes":
                return True
        return rsys("/sys/class/drm/card1-DP-1/status", "disconnected") == "connected"

    def _read_procs(self, tt_all):
        procs = []
        new_pproc = {}
        first_run = self.pproc_all_cpu is None
        denom = max(1, tt_all - (self.pproc_all_cpu if self.pproc_all_cpu is not None else tt_all))
        self.pproc_all_cpu = tt_all
        try:
            pids = [d for d in os.listdir("/proc") if d.isdigit()]
        except OSError:
            return [], 0

        for pid in pids:
            try:
                with open(f"/proc/{pid}/stat", "r", encoding="utf-8", errors="ignore") as f:
                    st = f.read()
                rp = st.rfind(")")
                if rp <= 0:
                    continue
                comm = st[st.find("(") + 1 : rp]
                rest = st[rp + 2 :].split()
                state = rest[0]
                tot_t = int(rest[11]) + int(rest[12])
                rss_pages = int(rest[21])
                new_pproc[pid] = tot_t
                if first_run or pid not in self.pproc:
                    cpu_pct = 0.0
                else:
                    cpu_pct = max(0.0, min(100.0, (tot_t - self.pproc[pid]) * 100.0 / denom))
                rss_mb = (rss_pages * PAGE_SIZE) // (1024 * 1024)
                procs.append((cpu_pct, rss_mb, pid, state, comm))
            except Exception:
                continue

        self.pproc = new_pproc
        if self.sort_by_ram:
            procs.sort(key=lambda x: (x[1], x[0]), reverse=True)
        else:
            procs.sort(key=lambda x: (x[0], x[1]), reverse=True)
        return procs, len(pids)

    @staticmethod
    def _set_pill(lb, cls_name, text=None):
        if text is not None:
            lb.setText(text)
        if lb.objectName() != cls_name:
            lb.setObjectName(cls_name)
            lb.style().unpolish(lb)
            lb.style().polish(lb)

    def tick(self):
        now = time.time()
        dt = max(0.15, now - self.ptm)
        self.ptm = now
        cur_tab = self.stack.currentIndex()

        up = int(float(rsys("/proc/uptime", "0").split()[0]))
        scr = self.screen() or QGuiApplication.primaryScreen()
        dpr = scr.devicePixelRatio() if scr else 1.0
        dsi_mode = rsys("/sys/class/drm/card1-DSI-1/modes", "").splitlines()
        if dsi_mode and "x" in dsi_mode[0]:
            try:
                pw_s, ph_s = dsi_mode[0].split("x", 1)
                phys_w, phys_h = int(pw_s), int(re.match(r"\d+", ph_s).group(0))
                if scr and scr.size().width() > 0:
                    # En Wayland con escala fraccionaria (2.65x), Qt redondea dpr a 3: calcular real
                    real_scale = phys_w / float(min(scr.size().width(), scr.size().height()))
                    if 0.5 <= real_scale <= 6.0:
                        dpr = round(real_scale, 2)
            except Exception:
                phys_w = int(round(scr.size().width() * dpr)) if scr else self.width()
                phys_h = int(round(scr.size().height() * dpr)) if scr else self.height()
        else:
            phys_w = int(round(scr.size().width() * dpr)) if scr else self.width()
            phys_h = int(round(scr.size().height() * dpr)) if scr else self.height()
        self.lb_up.setText(tr("Activo {h}h{m:02d}m · {w}×{hpx} (x{dpr:.3g})", h=up // 3600, m=(up % 3600) // 60, w=phys_w, hpx=phys_h, dpr=dpr))

        # CPU (incluye iowait en idle y usa línea agregada 'cpu ' para evitar truncado //8)
        cpu_avg = 0
        tt_all = 0
        core_stats = []
        try:
            with open("/proc/stat", "r", encoding="utf-8") as f:
                for ln in f:
                    if ln.startswith("cpu "):
                        ps = [int(x) for x in ln.split()[1:8]]
                        idl_all = ps[3] + ps[4]
                        tt_all = sum(ps)
                        pi_all, pt_all = self.pcpu.get("all", (idl_all, tt_all))
                        cpu_avg = max(0, min(100, int(round((1.0 - (idl_all - pi_all) / max(1, tt_all - pt_all)) * 100.0)))) if tt_all > pt_all else 0
                        self.pcpu["all"] = (idl_all, tt_all)
                    elif ln.startswith("cpu") and ln[3:4].isdigit():
                        idx = int(ln[3:4])
                        ps = [int(x) for x in ln.split()[1:8]]
                        idl, tt = ps[3] + ps[4], sum(ps)
                        pi, pt = self.pcpu.get(idx, (idl, tt))
                        pct = max(0, min(100, int(round((1.0 - (idl - pi) / max(1, tt - pt)) * 100.0)))) if tt > pt else 0
                        self.pcpu[idx] = (idl, tt)
                        fq = rint(f"/sys/devices/system/cpu/cpu{idx}/cpufreq/scaling_cur_freq", 0) // 1000
                        core_stats.append((idx, pct, fq))
        except Exception:
            pass

        # Thermals (con decimales reales en °C)
        th = self._read_thermals()
        tc = th.get("cpu7-top-thermal", th.get("cluster1-thermal", 0.0))
        tg = th.get("gpu-top-thermal", 0.0)

        # GPU (carga REAL vía DRM fdinfo drm-engine-gpu, NO cur_freq/max_freq!)
        gc = rint("/sys/class/devfreq/3d00000.gpu/cur_freq", 0) // 1000000
        gm = max(1, rint("/sys/class/devfreq/3d00000.gpu/max_freq", 587000000) // 1000000)
        cur_gpu_ns = self._read_gpu_engine_ns()
        if self.pgpu_ns is not None and cur_gpu_ns >= self.pgpu_ns:
            gp = max(0, min(100, int(round((cur_gpu_ns - self.pgpu_ns) / (dt * 1e9) * 100.0))))
        else:
            gp = 0
        self.pgpu_ns = cur_gpu_ns

        # RAM
        mem = {}
        try:
            with open("/proc/meminfo", "r", encoding="utf-8") as f:
                for ln in f:
                    k, v = ln.split(":", 1)
                    mem[k] = int(v.strip().split()[0])
        except Exception:
            pass
        rt = max(1, mem.get("MemTotal", 1) // 1024)
        ra = mem.get("MemAvailable", 0) // 1024
        ru = max(0, rt - ra)
        rp = int(ru * 100 / rt)

        # Battery
        cap = rint("/sys/class/power_supply/qcom-battery/capacity", 0)
        st = rsys("/sys/class/power_supply/qcom-battery/status", "--")
        ce = rsys("/sys/class/power_supply/pm8150b-charger/charging_enabled", "1")
        on = rsys("/sys/class/power_supply/pm8150b-charger/online", "0")
        qi_on = rsys("/sys/class/power_supply/wireless/online", "0")
        v = rint("/sys/class/power_supply/qcom-battery/voltage_now", 0) / 1e6
        ua = rint("/sys/class/power_supply/qcom-battery/current_now", 0)
        ma = ua / 1000.0
        w_signed = v * ua / 1e6
        if ce == "0":
            mode = "BYP"
        elif st == "Full":
            mode = "FULL"
        elif qi_on == "1" and on != "1":
            mode = "QI"
        elif (on == "1" or st == "Charging") and ua >= -50000:
            mode = "CHG"
        else:
            mode = "BAT"

        # En Bypass USB-C medir potencia desde el cargador USB si está disponible
        if mode == "BYP":
            v_usb = rint("/sys/class/power_supply/pm8150b-charger/voltage_now", 0) / 1e6
            i_usb = rint("/sys/class/power_supply/pm8150b-charger/current_now", 0) / 1e6
            w_pwr = abs(v_usb * i_usb) if (v_usb > 0 and i_usb > 0) else abs(w_signed)
        else:
            w_pwr = abs(w_signed)
        w_drain = max(0.0, -w_signed) if mode == "BAT" else 0.0

        cf = max(1, rint("/sys/class/power_supply/qcom-battery/charge_full", 5000000))
        cd = max(1, rint("/sys/class/power_supply/qcom-battery/charge_full_design", 5000000))
        cn = rint("/sys/class/power_supply/qcom-battery/charge_now", 0) // 1000
        bt = rint("/sys/class/power_supply/qcom-battery/temp", 300) / 10.0
        hl = min(100, int(cf * 100 / cd))
        hl_txt = tr("N/D (FG)") if cf == cd else f"{hl}%"

        # Disk (UFS sda + microSD mmcblk0)
        ds = [int(x) for x in rsys("/sys/block/sda/stat", "0 0 0 0 0 0 0 0").split()]
        if self.pdsk and len(ds) >= 7:
            rb = max(0.0, (ds[2] - self.pdsk[0]) * 512 / dt / 1e6)
            wb = max(0.0, (ds[6] - self.pdsk[1]) * 512 / dt / 1e6)
        else:
            rb = wb = 0.0
        if len(ds) >= 7:
            self.pdsk = (ds[2], ds[6], ds[0], ds[4])

        sd_rb = sd_wb = 0.0
        sd_raw = rsys("/sys/block/mmcblk0/stat", "")
        if sd_raw:
            sds_st = [int(x) for x in sd_raw.split()]
            if self.psd and len(sds_st) >= 7:
                sd_rb = max(0.0, (sds_st[2] - self.psd[0]) * 512 / dt / 1e6)
                sd_wb = max(0.0, (sds_st[6] - self.psd[1]) * 512 / dt / 1e6)
            if len(sds_st) >= 7:
                self.psd = (sds_st[2], sds_st[6])
        tot_rb = rb + sd_rb
        tot_wb = wb + sd_wb

        # Network (excluye interfaces virtuales/bridges del total de sesión para evitar doble conteo)
        net_lines = []
        tot_rx_kb = tot_tx_kb = 0.0
        virt_prefixes = ("lo", "waydroid", "veth", "docker", "virbr", "br-", "tun", "tailscale")
        for iface_p in sorted(glob.glob("/sys/class/net/*")):
            iface = os.path.basename(iface_p)
            if iface == "lo":
                continue
            state = rsys(f"{iface_p}/operstate", "down")
            rx = rint(f"{iface_p}/statistics/rx_bytes", 0)
            tx = rint(f"{iface_p}/statistics/tx_bytes", 0)
            is_virt = iface.startswith(virt_prefixes)
            if iface in self.pnet:
                drx = max(0.0, (rx - self.pnet[iface][0]) / dt / 1024.0)
                dtx = max(0.0, (tx - self.pnet[iface][1]) / dt / 1024.0)
                if not is_virt:
                    self.stats["net_rx_total_mb"] += max(0, rx - self.pnet[iface][0]) / (1024.0 * 1024.0)
                    self.stats["net_tx_total_mb"] += max(0, tx - self.pnet[iface][1]) / (1024.0 * 1024.0)
            else:
                drx = dtx = 0.0
            self.pnet[iface] = (rx, tx)
            if not is_virt:
                tot_rx_kb += drx
                tot_tx_kb += dtx
            if state == "up" or drx > 0.1 or dtx > 0.1:
                net_lines.append(f"{iface} ({state}): ↓{drx:.1f} ↑{dtx:.1f} KB/s")
        if not net_lines:
            net_lines.append(tr("Sin interfaces activas"))

        # Stats + Charts
        self.stats["samples"] += 1
        self.stats["cpu_sum"] += cpu_avg
        self.stats["cpu_max"] = max(self.stats["cpu_max"], cpu_avg)
        self.stats["gpu_max"] = max(self.stats["gpu_max"], gp)
        self.stats["ram_max_mb"] = max(self.stats["ram_max_mb"], ru)
        self.stats["temp_max"] = max(self.stats["temp_max"], tc)
        self.stats["pwr_max_w"] = max(self.stats["pwr_max_w"], w_drain if w_drain > 0 else w_pwr)
        self.stats["disk_r_max"] = max(self.stats["disk_r_max"], tot_rb)
        self.stats["disk_w_max"] = max(self.stats["disk_w_max"], tot_wb)
        self.stats["net_rx_max"] = max(self.stats["net_rx_max"], tot_rx_kb)
        self.stats["net_tx_max"] = max(self.stats["net_tx_max"], tot_tx_kb)

        self.ch_perf.push(cpu_avg, gp, rp)
        self.ch_pwr.push(w_pwr, tc)
        self.ch_gpu.push(gp, cpu_avg)
        self.ch_net.push(tot_rx_kb, tot_tx_kb)
        self.ch_dsk.push(tot_rb, tot_wb)

        cpu_col = "#FF453A" if cpu_avg >= 85 else ("#FF9F0A" if cpu_avg >= 65 else "#5AC8FA")
        bat_col = "#FF453A" if cap <= 15 else ("#FF9F0A" if cap <= 30 else "#30D158")
        w_lbl = f"{w_signed:+.1f}W" if mode != "BYP" else f"{w_pwr:.1f}W"
        self.g_cpu.set_data(cpu_avg, f"{tc:.0f}°C", cpu_col)
        self.g_gpu.set_data(gp, f"{gc}M", "#30D158")
        self.g_ram.set_data(rp, f"{ru / 1024:.1f}G", "#BF5AF2")
        self.g_bat.set_data(cap, w_lbl, bat_col)

        procs, proc_cnt = self._read_procs(tt_all) if cur_tab in (0, 4) else ([], 0)

        estado_txt = (
            tr("Bypass USB-C") if mode == "BYP"
            else (tr("Completa") if mode == "FULL"
            else (tr("Carga Qi") if mode == "QI"
            else (tr("Cargando") if mode == "CHG" else tr("Descarga"))))
        )

        if cur_tab == 0:
            self.lb_live_perf.setText(f"CPU {cpu_avg}% ({tc:.1f}°C) · GPU {gp}% {gc}/{gm} MHz ({tg:.1f}°C) · RAM {ru}/{rt} MB")
            if mode == "BAT" and ua < -50000 and cn > 0:
                hrs = cn / abs(ma)
                est = f" · ~{int(hrs)}h{int((hrs % 1) * 60):02d}m"
            elif mode in ("CHG", "QI") and ua > 100000 and (cf // 1000) > cn:
                hrs = ((cf // 1000) - cn) / ma
                est = f" · ~{int(hrs)}h{int((hrs % 1) * 60):02d}m"
            else:
                est = ""
            self.bat_bar.set_state(cap, mode, tr("{cap}% · {estado} · {w_lbl}{est}", cap=cap, estado=estado_txt, w_lbl=w_lbl, est=est))
            self.r_bat_est.setText(tr("{estado} ({bt:.1f}°C)", estado=estado_txt, bt=bt))
            self.r_bat_vi.setText(tr("{v:.2f}V · {ma:+.0f}mA · Salud {hl_txt}", v=v, ma=ma, hl_txt=hl_txt))

            dur = int(now - self.stats["start_t"])
            cpu_prom = self.stats["cpu_sum"] / max(1, self.stats["samples"])
            self.lb_sess_time.setText(tr("Tiempo: {m}m {s:02d}s", m=dur // 60, s=dur % 60))
            self.tv_cpu.setText(f"{cpu_prom:.0f}% / {self.stats['cpu_max']:.0f}%")
            self.ts_cpu.setText(tr("GPU máx {val:.0f}%", val=self.stats["gpu_max"]))
            self.tv_tmp.setText(f"{self.stats['temp_max']:.1f}°C")
            self.ts_tmp.setText(tr("Pico {val:.1f} W", val=self.stats["pwr_max_w"]))
            self.tv_dsk.setText(f"{self.stats['disk_r_max']:.0f} / {self.stats['disk_w_max']:.0f}")
            self.ts_dsk.setText(tr("MB/s lectura / esc."))
            self.tv_net.setText(f"↓{self.stats['net_rx_total_mb']:.1f}M")
            self.ts_net.setText(tr("↑{val:.1f}M subidos", val=self.stats["net_tx_total_mb"]))

            self.r_now_io.setText(f"R:{tot_rb:.1f} W:{tot_wb:.1f} MB/s · ↓{tot_rx_kb:.0f}K")
            for idx, (lbl_nm, lbl_val) in enumerate(self.top_rows):
                if idx < len(procs):
                    c, m, _pid, _s, nm = procs[idx]
                    lbl_nm.setText(nm)
                    lbl_val.setText(f"{c:.1f}% · {m} MB")
                else:
                    lbl_nm.setText("--")
                    lbl_val.setText("--")

        elif cur_tab == 1:
            for idx, pct, fq in core_stats:
                lv, pb = self.cores[idx]
                lv.setText(f"{pct}% · {fq}M")
                pb.setValue(pct)
                set_bar_color(pb, pct, "#5AC8FA")
            gov_cpu = rsys("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor", "--")
            gov_gpu = rsys("/sys/class/devfreq/3d00000.gpu/governor", "--")
            self.p_gov.setText(f"CPU {gov_cpu} · GPU {gov_gpu}")
            skin_t = th.get("skin-thermal", 0.0)
            pmic_t = th.get("pm8150l-thermal", 0.0)
            hot_val = max(tc, bt, skin_t, pmic_t)
            if tc >= 85 or bt >= 46.0 or skin_t >= 54 or pmic_t >= 60:
                self._set_pill(self.p_tr, "PillNo", tr("Caliente ({tc:.0f}°C)", tc=hot_val))
            elif tc >= 75 or bt >= 43.0 or skin_t >= 50 or pmic_t >= 55:
                self._set_pill(self.p_tr, "PillWarn", tr("Templado ({tc:.0f}°C)", tc=hot_val))
            else:
                self._set_pill(self.p_tr, "PillOk", tr("Fresco ({tc:.0f}°C)", tc=tc))

            p0 = rint("/sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq", 0) // 1000
            p4 = rint("/sys/devices/system/cpu/cpu4/cpufreq/scaling_max_freq", 0) // 1000
            p7 = rint("/sys/devices/system/cpu/cpu7/cpufreq/scaling_max_freq", 0) // 1000
            self.r_gpu_freq.setText(f"{gc} / {gm} MHz (Uso {gp}%)")
            self.r_cpu_caps.setText(f"{p0} / {p4} / {p7} MHz")

            for key, (pb, lv) in self.therm_rows.items():
                tval = th.get(key, 0.0)
                lv.setText(f"{tval:.1f}°C")
                pb.setValue(max(0, min(100, int(round(tval)))))
                set_bar_color(pb, tval, "#30D158")

        elif cur_tab == 2:
            self.r_wifi.setText(self.slow_info["wifi"])
            self.r_ip.setText(self.slow_info["ips"])
            tcp_cnt = max(0, len(rsys("/proc/net/tcp", "").splitlines()) - 1) + max(0, len(rsys("/proc/net/tcp6", "").splitlines()) - 1)
            udp_cnt = max(0, len(rsys("/proc/net/udp", "").splitlines()) - 1) + max(0, len(rsys("/proc/net/udp6", "").splitlines()) - 1)
            self.r_sock.setText(f"TCP {tcp_cnt} · UDP {udp_cnt}")
            self.lb_ifaces.setText("  |  ".join(net_lines))

            sv = os.statvfs("/")
            gbt = (sv.f_blocks * sv.f_frsize) / (1024 ** 3)
            gbu = max(0.0, (sv.f_blocks - sv.f_bfree) * sv.f_frsize / (1024 ** 3))
            gba = (sv.f_bavail * sv.f_frsize) / (1024 ** 3)
            upc = int(round(gbu * 100.0 / max(0.1, gbu + gba)))
            self.r_ufs_sp.setText(f"{gbu:.1f} / {gbt:.0f} GB ({upc}%)")
            self.pb_ufs.setValue(upc)
            set_bar_color(self.pb_ufs, upc, "#30D158")
            ufs_mhz = rint("/sys/class/devfreq/1d84000.ufshc/cur_freq", 0) // 1000000
            wc = rsys("/sys/class/block/sda/queue/write_cache", "--")
            self.r_ufs_vel.setText(f"{ufs_mhz} MHz · {wc} · R:{rb:.1f} W:{wb:.1f} MB/s")

            sds = sorted(glob.glob("/dev/mmcblk*p*"))
            sd_txt = tr("No insertada")
            if sds:
                mp = ""
                try:
                    with open("/proc/mounts", "r", encoding="utf-8") as f:
                        mp = next((l.split()[1] for l in f if l.startswith(sds[0] + " ")), "")
                except Exception:
                    pass
                if mp:
                    try:
                        sv2 = os.statvfs(mp)
                        st_gb = (sv2.f_blocks * sv2.f_frsize) / (1024 ** 3)
                        su_gb = max(0.0, (sv2.f_blocks - sv2.f_bfree) * sv2.f_frsize / (1024 ** 3))
                        io_s = f" · R:{sd_rb:.1f} W:{sd_wb:.1f}" if (sd_rb > 0.05 or sd_wb > 0.05) else ""
                        sd_txt = f"{su_gb:.1f} / {st_gb:.0f} GB{io_s}"
                    except Exception:
                        sd_txt = tr("Sin montar")
                else:
                    sd_txt = tr("Sin montar")
            self.r_sd.setText(sd_txt)

            self.r_ram.setText(f"{ru} / {rt} MB ({rp}%)")
            self.pb_ram.setValue(rp)
            set_bar_color(self.pb_ram, rp, "#BF5AF2")
            st2 = mem.get("SwapTotal", 0) // 1024
            sf = mem.get("SwapFree", 0) // 1024
            su = max(0, st2 - sf)
            sw_pct = int(su * 100 / max(1, st2))
            zmm = rsys("/sys/block/zram0/mm_stat", "").split()
            if len(zmm) >= 2 and int(zmm[1]) > 0:
                z_orig_mb = int(zmm[0]) / (1024 * 1024)
                z_comp_mb = int(zmm[1]) / (1024 * 1024)
                z_ratio = z_orig_mb / max(0.01, z_comp_mb)
                self.r_swap.setText(f"{su}/{st2} MB · {z_orig_mb:.0f}→{z_comp_mb:.0f}MB ({z_ratio:.1f}x)")
            else:
                self.r_swap.setText(f"{su} / {st2} MB ({sw_pct}%)")
            self.pb_zrm.setValue(sw_pct)
            set_bar_color(self.pb_zrm, sw_pct, "#0A84FF")
            self.r_swap_cfg.setText(
                f"{rsys('/proc/sys/vm/swappiness', '--')} / {rsys('/proc/sys/vm/vfs_cache_pressure', '--')}"
            )

        elif cur_tab == 3:
            utype = active_bracket(rsys("/sys/class/power_supply/pm8150b-charger/usb_type", "--"))
            cmax = rint("/sys/class/power_supply/pm8150b-charger/current_max", 0) // 1000
            pr = active_bracket(rsys("/sys/class/typec/port0/power_role", "--"))
            dr = active_bracket(rsys("/sys/class/typec/port0/data_role", "--"))
            dp_act = self._dp_altmode_active()
            self.r_b_st.setText(tr("{st} ({mode})", st=estado_txt, mode="Bypass" if ce == "0" else "Normal"))
            self.r_b_cap.setText(tr("{cap}% · {cn}/{cf} mAh (Salud {hl_txt})", cap=cap, cn=cn, cf=cf // 1000, hl_txt=hl_txt))
            if on == "1":
                usb_txt = f"{cmax} mA · {utype}"
            elif qi_on == "1":
                usb_txt = tr("Inalámbrico Qi")
            else:
                usb_txt = tr("Sin cargador")
            self.r_b_usb.setText(usb_txt)
            self.r_b_rol.setText(f"{pr} / {dr}")
            self.r_b_dp.setText(tr("Activo") if dp_act else tr("Inactivo"))

            br = rint("/sys/class/backlight/ae94000.dsi.0/brightness", 0)
            bm = max(1, rint("/sys/class/backlight/ae94000.dsi.0/max_brightness", 255))
            dp_st = rsys("/sys/class/drm/card1-DP-1/status", "disconnected")
            dp_m = rsys("/sys/class/drm/card1-DP-1/modes", "").splitlines()
            self.r_res_scr.setText(tr("{w}×{h} (escala x{dpr:.3g})", w=phys_w, h=phys_h, dpr=dpr))
            self.r_oled.setText(f"{int(br * 100 / bm)}% ({br}/{bm})")
            self.r_dp.setText(tr("Conectado ({mode})", mode=dp_m[0]) if dp_st == "connected" and dp_m else (tr("Conectado") if dp_st == "connected" else tr("Desconectado")))
            self.r_ori.setText(self.slow_info["orient"])

            pcm = tr("Reposo")
            for hp in sorted(glob.glob("/proc/asound/card0/pcm*p/sub0/hw_params")):
                tx = rsys(hp)
                if tx and tx != "closed":
                    d = dict(x.split(": ", 1) for x in tx.splitlines() if ": " in x)
                    pcm = f"{d.get('rate', '')}Hz"
                    break
            self.r_dac.setText(f"{pcm} · Jack: {self.slow_info['jack']}")
            self.r_hw.setText(tr("{cam} cám · {usb} USB", cam=self._count_cameras(), usb=self._count_usb_devices()))

            wd = tr("Activo") if self.slow_info["waydroid"] else tr("Detenido")
            self.r_env.setText(wd)
            for s, lb in self.srv_pills.items():
                ok = self.slow_info["services"].get(s, False)
                self._set_pill(lb, "PillOk" if ok else "PillNo")

        elif cur_tab == 4:
            filtered = [p for p in procs if p[0] >= 1.0 or p[1] >= 40] if self.proc_filter == "heavy" else procs
            self.lb_proc_cnt.setText(tr("{cnt} procesos activos", cnt=proc_cnt))
            for idx, (r_w, nm_l, pb, val_l) in enumerate(self.proc_rows):
                if idx < len(filtered):
                    c, m, pid, _st_p, nm = filtered[idx]
                    r_w.show()
                    nm_l.setText(f"{nm} ({pid})")
                    val_l.setText(f"{c:.1f}% · {m} MB")
                    bar_v = int(min(100, (m * 100 / max(1, rt)) if self.sort_by_ram else c))
                    pb.setValue(bar_v)
                    set_bar_color(pb, bar_v, "#5AC8FA")
                else:
                    r_w.hide()


if __name__ == "__main__":
    if try_raise_existing("v60-telemetry"):
        sys.exit(0)
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    app = QApplication(sys.argv)
    install_qt_translator(app)
    app.setQuitOnLastWindowClosed(True)
    w = V60Telemetry()
    bind_single_instance(app, "v60-telemetry", w)
    w.showMaximized()
    sys.exit(app.exec())
