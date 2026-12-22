#!/usr/bin/env python3
"""V60 Mando y Hub Flotante - Estudio de personalización estilo iOS / Google Pixel."""

import copy
import os
import signal
import socket
import subprocess
import sys
import threading
import time

from PyQt6.QtCore import QPointF, QTimer, Qt, pyqtSignal
from PyQt6.QtGui import QColor, QFont, QKeySequence, QPainter, QPen, QShortcut
from PyQt6.QtWidgets import (
    QApplication,
    QButtonGroup,
    QComboBox,
    QDialog,
    QFrame,
    QGridLayout,
    QHBoxLayout,
    QInputDialog,
    QLabel,
    QLineEdit,
    QListWidget,
    QListWidgetItem,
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

import v60_hub_common as hub
from v60_i18n import install_qt_translator, tr

SERVICE_NAME = "v60-float-hub.service"

QSS = """
QMainWindow, QWidget#Root, QDialog { background: #000000; color: #F2F2F7; font-family: sans-serif; font-size: 12px; }
QScrollArea, QWidget#ScrollBody { background: #000000; border: none; }
QScrollBar:vertical, QScrollBar:horizontal { width: 0px; height: 0px; background: transparent; }
QFrame#Card { background: #12141A; border: 1px solid #1F2430; border-radius: 20px; }
QFrame#Tile { background: #191D26; border: 1px solid #242A38; border-radius: 14px; }
QFrame#Divider { background: #1F2430; max-height: 1px; min-height: 1px; }
QFrame#NavBar { background: #0D0F14; border-top: 1px solid #1F2430; }

QLabel#HeroTitle { font-size: 20px; font-weight: 800; color: #FFFFFF; }
QLabel#Sub { font-size: 11px; color: #8E8E93; }
QLabel#Sec { font-size: 11px; font-weight: 800; color: #8E8E93; letter-spacing: 0.7px; }
QLabel#RowTitle { font-size: 12px; font-weight: 700; color: #F2F2F7; }
QLabel#RowSub { font-size: 10px; color: #8E8E93; }
QLabel#RowVal { font-size: 12px; font-weight: 800; color: #5AC8FA; }

QLabel#PillOk { background: #0B2E1A; border: 1px solid #30D158; color: #30D158; font-size: 11px; font-weight: 700; border-radius: 10px; padding: 3px 9px; }
QLabel#PillNo { background: #2D1215; border: 1px solid #FF453A; color: #FF6961; font-size: 11px; font-weight: 700; border-radius: 10px; padding: 3px 9px; }

QPushButton#HeroBtnOn { background: #0A84FF; color: #FFFFFF; border: none; border-radius: 16px; padding: 13px 16px; font-size: 15px; font-weight: 800; }
QPushButton#HeroBtnOff { background: #2D1215; color: #FF6961; border: 1px solid #FF453A; border-radius: 16px; padding: 13px 16px; font-size: 15px; font-weight: 800; }
QPushButton#ActionBtn { background: #1C212E; border: 1px solid #2A3142; border-radius: 12px; color: #F2F2F7; padding: 9px 10px; font-weight: 700; font-size: 11px; }
QPushButton#ActionBtn:pressed { background: #2A3245; }
QPushButton#BlueBtn { background: #0E294B; border: 1px solid #0A84FF; border-radius: 12px; color: #5AC8FA; padding: 9px 10px; font-weight: 700; font-size: 11px; }
QPushButton#OkBtn { background: #0B2E1A; border: 1px solid #30D158; border-radius: 12px; color: #30D158; padding: 9px 10px; font-weight: 700; font-size: 11px; }
QPushButton#WarnBtn { background: #2F1F08; border: 1px solid #FF9F0A; border-radius: 12px; color: #FF9F0A; padding: 9px 10px; font-weight: 700; font-size: 11px; }
QPushButton#DangerBtn { background: #2D1215; border: 1px solid #FF453A; border-radius: 12px; color: #FF6961; padding: 9px 10px; font-weight: 700; font-size: 11px; }
QPushButton#CloseBtn { background: #1C212E; border: 1px solid #2A3142; border-radius: 12px; color: #FF6961; padding: 6px 11px; font-weight: 700; font-size: 11px; }

QPushButton#SegBtn { background: #191D26; border: 1px solid #242A38; border-radius: 11px; color: #8E8E93; padding: 7px 6px; font-size: 11px; font-weight: 700; }
QPushButton#SegBtn:checked { background: #0A84FF; border-color: #0A84FF; color: #FFFFFF; }
QPushButton#TogglePill { background: #191D26; border: 1px solid #242A38; border-radius: 11px; color: #8E8E93; padding: 7px 9px; font-size: 11px; font-weight: 700; }
QPushButton#TogglePill:checked { background: #0B2E1A; border-color: #30D158; color: #30D158; }

QPushButton#NavBtn { background: transparent; border: none; border-radius: 12px; color: #8E8E93; font-size: 11px; font-weight: 700; padding: 6px 2px; }
QPushButton#NavBtn:checked { background: #182235; color: #5AC8FA; }

QLineEdit, QComboBox { background: #191D26; border: 1px solid #2C3344; border-radius: 10px; color: #FFFFFF; padding: 7px 10px; font-size: 12px; font-weight: 700; }
QListWidget { background: #13161E; border: 1px solid #283044; border-radius: 12px; color: #F2F2F7; padding: 4px; font-size: 12px; font-weight: 700; outline: none; }
QListWidget::item { padding: 9px 10px; border-radius: 9px; margin: 2px 0px; }
QListWidget::item:selected { background: #0A84FF; color: #FFFFFF; }
QSlider::groove:horizontal { height: 6px; background: #242A38; border-radius: 3px; }
QSlider::sub-page:horizontal { background: #0A84FF; border-radius: 3px; }
QSlider::handle:horizontal { width: 18px; height: 18px; margin: -6px 0; border-radius: 9px; background: #FFFFFF; border: 2px solid #0A84FF; }
"""

COLOR_CHOICES = [
    ("#0A84FF", "Azul"),
    ("#30D158", "Verde"),
    ("#FF453A", "Rojo"),
    ("#FF9F0A", "Naranja"),
    ("#BF5AF2", "Morado"),
    ("#5AC8FA", "Cian"),
    ("#8E8E93", "Gris"),
]


def make_label(text, obj_name, align=Qt.AlignmentFlag.AlignLeft, wrap=False):
    lb = QLabel(text)
    lb.setObjectName(obj_name)
    lb.setAlignment(align | Qt.AlignmentFlag.AlignVCenter)
    lb.setWordWrap(wrap)
    lb.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Minimum if wrap else QSizePolicy.Policy.Preferred)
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
    QScroller.scroller(vp).setScrollerProperties(props)
    sc.setWidget(content)
    return sc


def repolish(w):
    w.style().unpolish(w)
    w.style().polish(w)


def is_autostart_enabled():
    return subprocess.run(
        ["systemctl", "--user", "is-enabled", "--quiet", SERVICE_NAME],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    ).returncode == 0


class GamepadPreviewCanvas(QWidget):
    """Interactive miniature landscape layout preview with centering grid & snap."""

    def __init__(self, on_moved, on_select):
        super().__init__()
        self.on_moved = on_moved
        self.on_select = on_select
        self.controls = []
        self.selected_id = None
        self.style_id = "white_glass"
        self.snap_grid = True
        self.grid_step = 0.05
        self._drag_cid = None
        self.setMinimumHeight(190)
        self.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)

    def set_controls(self, controls, selected_id=None, style_id="white_glass", snap_grid=True, grid_step=0.05):
        self.controls = controls
        self.selected_id = selected_id
        self.style_id = style_id
        self.snap_grid = bool(snap_grid)
        self.grid_step = float(grid_step or 0.05)
        self.update()

    def _ref_span(self) -> float:
        scr = self.screen() or QApplication.primaryScreen()
        if scr is not None:
            g = scr.geometry()
            return float(max(400, g.width(), g.height()))
        return 900.0

    def mousePressEvent(self, ev):
        w, h = max(1, self.width()), max(1, self.height())
        ref = self._ref_span()
        px, py = ev.position().x(), ev.position().y()
        for c in reversed(self.controls):
            cx, cy = c["xp"] * w, c["yp"] * h
            r = max(12.0, (c["size"] / ref) * w * 1.15)
            if ((px - cx) ** 2 + (py - cy) ** 2) <= (r * 1.35) ** 2:
                self._drag_cid = c["id"]
                self.selected_id = c["id"]
                self.on_select(c["id"])
                self.update()
                return

    def mouseMoveEvent(self, ev):
        if not self._drag_cid:
            return
        w, h = max(1, self.width()), max(1, self.height())
        cfg_snap = {"snap_grid": self.snap_grid, "grid_step": self.grid_step}
        nx, ny = hub.snap_position(
            ev.position().x() / w,
            ev.position().y() / h,
            cfg_snap,
            self.controls,
            self._drag_cid,
            lo_x=0.05,
            hi_x=0.95,
            lo_y=0.06,
            hi_y=0.94,
        )
        for c in self.controls:
            if c["id"] == self._drag_cid:
                c["xp"], c["yp"] = nx, ny
                self.update()
                break

    def mouseReleaseEvent(self, _ev):
        if self._drag_cid:
            self._drag_cid = None
            self.on_moved()

    def paintEvent(self, _ev):
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.Antialiasing)
        w, h = self.width(), self.height()

        p.setBrush(QColor("#0B0D13"))
        p.setPen(QPen(QColor("#283044"), 1.5))
        p.drawRoundedRect(1, 1, w - 2, h - 2, 16, 16)

        # Centering & alignment grid
        for val, kind in hub.grid_lines(self.grid_step):
            gx, gy = val * w, val * h
            if kind == "center":
                p.setPen(QPen(QColor(90, 200, 250, 145), 1.3, Qt.PenStyle.DashLine))
                p.drawLine(QPointF(gx, 6), QPointF(gx, h - 6))
                p.drawLine(QPointF(6, gy), QPointF(w - 6, gy))
            elif self.snap_grid and kind == "quarter":
                p.setPen(QPen(QColor(255, 255, 255, 42), 0.9, Qt.PenStyle.DotLine))
                p.drawLine(QPointF(gx, 6), QPointF(gx, h - 6))
                p.drawLine(QPointF(6, gy), QPointF(w - 6, gy))
            elif self.snap_grid:
                p.setPen(QPen(QColor(255, 255, 255, 20), 0.7))
                p.drawLine(QPointF(gx, 6), QPointF(gx, h - 6))
                p.drawLine(QPointF(6, gy), QPointF(w - 6, gy))

        # Center reticle target
        p.setBrush(Qt.BrushStyle.NoBrush)
        p.setPen(QPen(QColor(90, 200, 250, 140), 1.1))
        p.drawEllipse(QPointF(w / 2.0, h / 2.0), 6.0, 6.0)

        # Dynamic alignment highlights for selected control
        sel_c = next((c for c in self.controls if c["id"] == self.selected_id), None)
        if sel_c:
            ginfo = hub.alignment_guides(sel_c, self.controls)
            sx, sy = sel_c["xp"] * w, sel_c["yp"] * h
            if ginfo["center_x"] or ginfo["match_x"]:
                col_x = QColor(48, 209, 88, 210) if ginfo["center_x"] else QColor(255, 159, 10, 190)
                p.setPen(QPen(col_x, 1.5, Qt.PenStyle.DashLine))
                p.drawLine(QPointF(sx, 6), QPointF(sx, h - 6))
            if ginfo["center_y"] or ginfo["match_y"]:
                col_y = QColor(48, 209, 88, 210) if ginfo["center_y"] else QColor(255, 159, 10, 190)
                p.setPen(QPen(col_y, 1.5, Qt.PenStyle.DashLine))
                p.drawLine(QPointF(6, sy), QPointF(w - 6, sy))

        ref = self._ref_span()
        for c in self.controls:
            cx, cy = c["xp"] * w, c["yp"] * h
            r = max(10.0, (c["size"] / ref) * w * 0.95)
            if self.style_id == "xbox_color":
                col = QColor(c.get("color", "#0A84FF"))
                fill = QColor(col.red(), col.green(), col.blue(), 45)
            elif self.style_id == "cyan_neon":
                col = QColor("#5AC8FA")
                fill = QColor(90, 200, 250, 32)
            elif self.style_id == "dark_glass":
                col = QColor("#FFFFFF")
                fill = QColor(12, 16, 26, 120)
            else:
                col = QColor("#FFFFFF")
                fill = QColor(255, 255, 255, 10)
            p.setBrush(fill)
            sel = c["id"] == self.selected_id
            unassigned = c.get("bind") in ("none", "", None)
            pen = QPen(QColor("#FF9F0A") if sel else col, 2.2 if sel else 1.3)
            if unassigned and not sel:
                pen.setStyle(Qt.PenStyle.DashLine)
            p.setPen(pen)
            p.drawEllipse(QPointF(cx, cy), r, r)
            p.setPen(col)
            p.setFont(QFont("sans-serif", 7, QFont.Weight.Bold))
            p.drawText(int(cx - r), int(cy - 8), int(r * 2), 16, Qt.AlignmentFlag.AlignCenter, c["label"])

        if sel_c:
            badge = f"{sel_c['label']} · X {int(round(sel_c['xp'] * 100))}% · Y {int(round(sel_c['yp'] * 100))}%"
            p.setBrush(QColor(15, 20, 32, 215))
            p.setPen(QPen(QColor("#384664"), 1.0))
            bw = min(w - 16, 148)
            p.drawRoundedRect(w - bw - 8, 6, bw, 18, 9, 9)
            p.setPen(QColor("#E5E7EB"))
            p.setFont(QFont("sans-serif", 7, QFont.Weight.Bold))
            p.drawText(w - bw - 8, 6, bw, 18, Qt.AlignmentFlag.AlignCenter, badge)


class ControlEditorDialog(QDialog):
    def __init__(self, ctrl, is_new=False, prefer_cat=None, parent=None):
        super().__init__(parent)
        self.setWindowTitle(tr("Asignar tecla o acción") if not is_new else tr("Nuevo control en pantalla"))
        self.setModal(True)
        self.setMinimumSize(295, 420)
        self.ctrl = copy.deepcopy(ctrl)
        self._selected_bind = self.ctrl.get("bind", "none")
        self._selected_kind = self.ctrl.get("kind", "button")
        self._cat = prefer_cat or "all"
        self._lbl_touched = bool(not is_new and self.ctrl.get("label") not in ("?", ""))

        outer = QVBoxLayout(self)
        outer.setContentsMargins(10, 10, 10, 10)
        outer.setSpacing(8)

        body = QWidget()
        lay = QVBoxLayout(body)
        lay.setContentsMargins(4, 2, 4, 4)
        lay.setSpacing(8)

        self.lb_cur = make_label(
            tr("Asignado: {name}", name=hub.format_action_name(self._selected_bind, tr)),
            "RowVal",
            wrap=True,
        )
        lay.addWidget(self.lb_cur)

        self.ed_search = QLineEdit()
        self.ed_search.setPlaceholderText(tr("Buscar tecla o acción (ej. Espacio, W, A, F5, Clic)..."))
        self.ed_search.setClearButtonEnabled(True)
        self.ed_search.textChanged.connect(self._refresh_list)
        lay.addWidget(self.ed_search)

        cat_r = QHBoxLayout()
        cat_r.setSpacing(5)
        self.cat_grp = QButtonGroup(self)
        self.cat_grp.setExclusive(True)
        for cid, clbl in (("all", tr("Todas")), ("kbd", tr("Teclado")), ("xbox", tr("Mando")), ("mouse", tr("Ratón"))):
            cb = QPushButton(clbl)
            cb.setObjectName("SegBtn")
            cb.setCheckable(True)
            cb.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
            if cid == self._cat:
                cb.setChecked(True)
            cb.clicked.connect(lambda _, c=cid: self._set_cat(c))
            self.cat_grp.addButton(cb)
            cat_r.addWidget(cb, 1)
        lay.addLayout(cat_r)

        self.lst_actions = QListWidget()
        self.lst_actions.setMinimumHeight(185)
        vp = self.lst_actions.viewport()
        vp.setAttribute(Qt.WidgetAttribute.WA_AcceptTouchEvents, True)
        QScroller.grabGesture(vp, QScroller.ScrollerGestureType.LeftMouseButtonGesture)
        self.lst_actions.itemClicked.connect(self._on_item_picked)
        lay.addWidget(self.lst_actions)

        lay.addWidget(make_label(tr("Etiqueta corta (máx. 6 car.)"), "RowTitle"))
        self.ed_lbl = QLineEdit(self.ctrl.get("label", "?"))
        self.ed_lbl.setMaxLength(6)
        self.ed_lbl.textEdited.connect(lambda: setattr(self, "_lbl_touched", True))
        lay.addWidget(self.ed_lbl)

        self.lb_sz = make_label("", "RowTitle")
        self.sl_sz = QSlider(Qt.Orientation.Horizontal)
        self.sl_sz.setRange(36, 145)
        self.sl_sz.setValue(int(self.ctrl.get("size", 56)))
        self.sl_sz.valueChanged.connect(lambda v: self.lb_sz.setText(tr("Tamaño: {px} px", px=v)))
        self.lb_sz.setText(tr("Tamaño: {px} px", px=self.sl_sz.value()))
        lay.addWidget(self.lb_sz)
        lay.addWidget(self.sl_sz)

        self.lb_op = make_label("", "RowTitle")
        self.sl_op = QSlider(Qt.Orientation.Horizontal)
        self.sl_op.setRange(20, 95)
        self.sl_op.setValue(int(round(self.ctrl.get("opacity", 0.65) * 100)))
        self.sl_op.valueChanged.connect(lambda v: self.lb_op.setText(tr("Opacidad: {pct}%", pct=v)))
        self.lb_op.setText(tr("Opacidad: {pct}%", pct=self.sl_op.value()))
        lay.addWidget(self.lb_op)
        lay.addWidget(self.sl_op)

        lay.addWidget(make_label(tr("Color del control"), "RowTitle"))
        self.cb_color = QComboBox()
        for hx, cname in COLOR_CHOICES:
            self.cb_color.addItem(tr(cname), hx)
        self.cb_color.setCurrentIndex(max(0, self.cb_color.findData(self.ctrl.get("color", "#0A84FF"))))
        lay.addWidget(self.cb_color)

        outer.addWidget(make_touch_scroll(body), 1)

        btns = QHBoxLayout()
        b_c = QPushButton(tr("Cancelar"))
        b_c.setObjectName("ActionBtn")
        b_c.clicked.connect(self.reject)
        b_s = QPushButton(tr("Guardar"))
        b_s.setObjectName("HeroBtnOn")
        b_s.clicked.connect(self._accept)
        btns.addWidget(b_c, 1)
        btns.addWidget(b_s, 1)
        outer.addLayout(btns)

        self._refresh_list()

    def _set_cat(self, cat):
        self._cat = cat
        self._refresh_list()

    def _refresh_list(self):
        self.lst_actions.clear()
        matches = hub.search_actions(self.ed_search.text(), self._cat, tr_fn=tr)
        for bind, kind, _cat, short_lbl, disp in matches:
            it = QListWidgetItem(f"{short_lbl}  —  {disp}")
            it.setData(Qt.ItemDataRole.UserRole, (bind, kind))
            self.lst_actions.addItem(it)
            if bind == self._selected_bind:
                self.lst_actions.setCurrentItem(it)

    def _on_item_picked(self, item):
        bind, kind = item.data(Qt.ItemDataRole.UserRole)
        self._selected_bind = bind
        self._selected_kind = kind
        self.lb_cur.setText(tr("Asignado: {name}", name=hub.format_action_name(bind, tr)))
        if not self._lbl_touched:
            self.ed_lbl.setText(hub.short_label_for_bind(bind))

    def _accept(self):
        self.ctrl["bind"] = self._selected_bind
        self.ctrl["kind"] = self._selected_kind
        self.ctrl["label"] = (self.ed_lbl.text().strip() or hub.short_label_for_bind(self._selected_bind))[:6]
        self.ctrl["color"] = self.cb_color.currentData()
        self.ctrl["size"] = int(self.sl_sz.value())
        self.ctrl["opacity"] = round(self.sl_op.value() / 100.0, 2)
        self.accept()


class FloatHubConfigApp(QMainWindow):
    raise_signal = pyqtSignal()

    def __init__(self):
        super().__init__()
        self.setWindowTitle(tr("V60 Hub Flotante"))
        self.setStyleSheet(QSS)
        self.setMinimumSize(280, 360)

        self.cfg = hub.load_cfg()
        self.hub_active = hub.is_hub_running()
        self._syncing = False
        self.selected_cid = None
        self.ctrl_filter = "all"
        self._prev_cpu = None
        self._srv_sock = None

        self.raise_signal.connect(self._bring_to_front)
        self._start_app_socket()

        self._build_ui()
        for seq in (Qt.Key.Key_Back, Qt.Key.Key_Escape, "Alt+Left"):
            QShortcut(QKeySequence(seq), self, activated=self.close)

        self._sync_ui()
        self._refresh_live()
        self.timer = QTimer(self)
        self.timer.timeout.connect(self._refresh_live)
        self.timer.start(1600)

    @staticmethod
    def _card(title):
        f = QFrame()
        f.setObjectName("Card")
        f.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        l = QVBoxLayout(f)
        l.setContentsMargins(14, 12, 14, 12)
        l.setSpacing(8)
        l.addWidget(make_label(title, "Sec"))
        return f, l

    @staticmethod
    def _divider(lay):
        d = QFrame()
        d.setObjectName("Divider")
        lay.addWidget(d)

    def _build_ui(self):
        root = QWidget()
        root.setObjectName("Root")
        self.setCentralWidget(root)
        main_lay = QVBoxLayout(root)
        main_lay.setContentsMargins(0, 8, 0, 0)
        main_lay.setSpacing(6)

        # Header
        hw = QWidget()
        hw.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        hdr = QHBoxLayout(hw)
        hdr.setContentsMargins(14, 0, 14, 2)
        hdr.setSpacing(8)
        tb = QVBoxLayout()
        tb.setSpacing(1)
        tb.addWidget(make_label(tr("V60 Mando y Hub"), "HeroTitle"))
        self.lb_sub = make_label("--", "Sub", wrap=True)
        tb.addWidget(self.lb_sub)
        hdr.addLayout(tb, 1)

        self.pill_state = make_label(tr("● Inactivo"), "PillNo", Qt.AlignmentFlag.AlignCenter)
        hdr.addWidget(self.pill_state)
        b_ex = QPushButton(tr("Salir"))
        b_ex.setObjectName("CloseBtn")
        b_ex.clicked.connect(self.close)
        hdr.addWidget(b_ex)
        main_lay.addWidget(hw)

        self.stack = QStackedWidget()
        self.stack.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Expanding)
        main_lay.addWidget(self.stack, 1)

        # ==================== TAB 0: MANDO & PERFILES ====================
        p0 = QWidget()
        p0.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        l0 = QVBoxLayout(p0)
        l0.setContentsMargins(10, 4, 10, 10)
        l0.setSpacing(10)

        c_main, lc_main = self._card(tr("MANDO VIRTUAL EN PANTALLA"))
        self.btn_hero = QPushButton(tr("Activar Mando Flotante"))
        self.btn_hero.setObjectName("HeroBtnOn")
        self.btn_hero.clicked.connect(self._toggle_hub)
        lc_main.addWidget(self.btn_hero)

        self.lb_fb = make_label(tr("Mando Xbox 360 virtual + Teclado/Ratón multitáctil sobre Wayland"), "Sub", wrap=True)
        lc_main.addWidget(self.lb_fb)

        rq = QHBoxLayout()
        rq.setSpacing(6)
        b_menu = QPushButton(tr("Abrir Hub"))
        b_menu.setObjectName("ActionBtn")
        b_menu.clicked.connect(lambda: hub.run_bg(["/usr/local/bin/v60-float-hub-ctl", "panel"]))
        b_ed_scr = QPushButton(tr("Editar en pantalla"))
        b_ed_scr.setObjectName("WarnBtn")
        b_ed_scr.clicked.connect(self._edit_on_screen)
        self.btn_vis_tog = QPushButton(tr("Controles"))
        self.btn_vis_tog.setObjectName("ActionBtn")
        self.btn_vis_tog.clicked.connect(self._toggle_controls_vis)
        rq.addWidget(b_menu, 1)
        rq.addWidget(b_ed_scr, 1)
        rq.addWidget(self.btn_vis_tog, 1)
        lc_main.addLayout(rq)
        l0.addWidget(c_main)

        c_prof, lc_prof = self._card(tr("PERFILES DE MANDO"))
        self.prof_grid = QGridLayout()
        self.prof_grid.setSpacing(6)
        lc_prof.addLayout(self.prof_grid)

        pr_act = QHBoxLayout()
        pr_act.setSpacing(6)
        b_new_p = QPushButton(tr("+ Nuevo perfil"))
        b_new_p.setObjectName("OkBtn")
        b_new_p.clicked.connect(self._create_profile)
        b_rst_p = QPushButton(tr("Restaurar perfil"))
        b_rst_p.setObjectName("ActionBtn")
        b_rst_p.clicked.connect(self._reset_current_profile)
        b_del_p = QPushButton(tr("Borrar"))
        b_del_p.setObjectName("DangerBtn")
        b_del_p.clicked.connect(self._delete_current_profile)
        self.btn_del_profile = b_del_p
        pr_act.addWidget(b_new_p, 1)
        pr_act.addWidget(b_rst_p, 1)
        pr_act.addWidget(b_del_p)
        lc_prof.addLayout(pr_act)
        l0.addWidget(c_prof)

        c_cal, lc_cal = self._card(tr("MODO DE ENTRADA Y SENSIBILIDAD"))
        lc_cal.addWidget(make_label(tr("Modo del dispositivo virtual"), "RowTitle"))
        mr = QHBoxLayout()
        mr.setSpacing(5)
        self.mode_grp = QButtonGroup(self)
        self.mode_grp.setExclusive(True)
        self.mode_btns = {}
        for mid, mlbl in (("xbox", tr("Xbox 360")), ("hybrid", tr("Híbrido")), ("kbd", tr("Teclado"))):
            b = QPushButton(mlbl)
            b.setObjectName("SegBtn")
            b.setCheckable(True)
            b.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
            b.clicked.connect(lambda _, m=mid: self._set_profile_mode(m))
            self.mode_btns[mid] = b
            self.mode_grp.addButton(b)
            mr.addWidget(b, 1)
        lc_cal.addLayout(mr)

        self._divider(lc_cal)
        lc_cal.addWidget(make_label(tr("Estilo visual de los botones"), "RowTitle"))
        sg = QGridLayout()
        sg.setSpacing(5)
        self.style_grp = QButtonGroup(self)
        self.style_grp.setExclusive(True)
        self.style_btns = {}
        for idx, (sid, slbl) in enumerate(hub.BUTTON_STYLES):
            b = QPushButton(tr(slbl))
            b.setObjectName("SegBtn")
            b.setCheckable(True)
            b.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
            b.clicked.connect(lambda _, s=sid: self._set_control_style(s))
            self.style_btns[sid] = b
            self.style_grp.addButton(b)
            sg.addWidget(b, idx // 2, idx % 2)
        lc_cal.addLayout(sg)

        self._divider(lc_cal)
        self.lb_gop = make_label(tr("Opacidad global del mando"), "RowTitle")
        self.sl_gop = QSlider(Qt.Orientation.Horizontal)
        self.sl_gop.setRange(15, 95)
        self.sl_gop.valueChanged.connect(self._on_tuning_changed)
        lc_cal.addWidget(self.lb_gop)
        lc_cal.addWidget(self.sl_gop)

        self._divider(lc_cal)
        self.lb_dz = make_label(tr("Zona muerta sticks"), "RowTitle")
        self.sl_dz = QSlider(Qt.Orientation.Horizontal)
        self.sl_dz.setRange(4, 40)
        self.sl_dz.valueChanged.connect(self._on_tuning_changed)
        lc_cal.addWidget(self.lb_dz)
        lc_cal.addWidget(self.sl_dz)

        self._divider(lc_cal)
        self.lb_cs = make_label(tr("Sensibilidad cámara"), "RowTitle")
        self.sl_cs = QSlider(Qt.Orientation.Horizontal)
        self.sl_cs.setRange(4, 40)
        self.sl_cs.valueChanged.connect(self._on_tuning_changed)
        lc_cal.addWidget(self.lb_cs)
        lc_cal.addWidget(self.sl_cs)

        self._divider(lc_cal)
        rh = QHBoxLayout()
        rh.addWidget(make_label(tr("Vibración háptica al pulsar"), "RowTitle", wrap=True), 1)
        self.btn_haptic = QPushButton()
        self.btn_haptic.setCheckable(True)
        self.btn_haptic.setObjectName("TogglePill")
        self.btn_haptic.clicked.connect(self._toggle_haptic)
        rh.addWidget(self.btn_haptic, 0)
        lc_cal.addLayout(rh)

        l0.addWidget(c_cal)
        l0.addStretch(1)
        self.stack.addWidget(make_touch_scroll(p0))

        # ==================== TAB 1: EDITOR DE DISEÑO ====================
        p1 = QWidget()
        p1.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        l1 = QVBoxLayout(p1)
        l1.setContentsMargins(10, 4, 10, 10)
        l1.setSpacing(10)

        c_prev, lc_prev = self._card(tr("VISTA PREVIA EN VIVO (ARRASTRA CONTROLES)"))
        self.preview = GamepadPreviewCanvas(self._on_preview_moved, self._on_preview_select)
        lc_prev.addWidget(self.preview)

        grid_r = QHBoxLayout()
        grid_r.setSpacing(6)
        self.btn_grid = QPushButton()
        self.btn_grid.setCheckable(True)
        self.btn_grid.setObjectName("OkBtn")
        self.btn_grid.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        self.btn_grid.clicked.connect(self._toggle_snap_grid)
        grid_r.addWidget(self.btn_grid, 2)

        self.step_grp = QButtonGroup(self)
        self.step_grp.setExclusive(True)
        self.step_btns = {}
        for st_val, st_lbl in ((0.025, "2.5%"), (0.05, "5%"), (0.10, "10%")):
            sb = QPushButton(st_lbl)
            sb.setObjectName("SegBtn")
            sb.setCheckable(True)
            sb.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
            sb.clicked.connect(lambda _, sv=st_val: self._set_grid_step(sv))
            self.step_btns[st_val] = sb
            self.step_grp.addButton(sb)
            grid_r.addWidget(sb, 1)
        lc_prev.addLayout(grid_r)

        add_g = QGridLayout()
        add_g.setSpacing(6)
        b_add_blank = QPushButton(tr("+ Tecla en blanco"))
        b_add_blank.setObjectName("OkBtn")
        b_add_blank.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        b_add_blank.clicked.connect(self._add_blank_ctrl)
        b_assign = QPushButton(tr("🔍 Buscar / Asignar"))
        b_assign.setObjectName("BlueBtn")
        b_assign.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        b_assign.clicked.connect(self._assign_selected_ctrl)
        b_add_stk = QPushButton(tr("+ Stick / Cruceta"))
        b_add_stk.setObjectName("ActionBtn")
        b_add_stk.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        b_add_stk.clicked.connect(lambda: self._add_ctrl_dialog("lstick", "all"))
        b_del_sel = QPushButton(tr("✕ Quitar"))
        b_del_sel.setObjectName("DangerBtn")
        b_del_sel.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        b_del_sel.clicked.connect(self._remove_selected_ctrl)
        add_g.addWidget(b_add_blank, 0, 0)
        add_g.addWidget(b_assign, 0, 1)
        add_g.addWidget(b_add_stk, 1, 0)
        add_g.addWidget(b_del_sel, 1, 1)
        lc_prev.addLayout(add_g)
        l1.addWidget(c_prev)

        c_lst, lc_lst = self._card(tr("CONTROLES DEL PERFIL"))
        flt_r = QHBoxLayout()
        flt_r.setSpacing(5)
        self.flt_grp = QButtonGroup(self)
        self.flt_grp.setExclusive(True)
        self.flt_btns = {}
        for fid, flbl in (("all", tr("Todos")), ("xbox", tr("Mando")), ("kbd", tr("Teclado"))):
            fb = QPushButton(flbl)
            fb.setObjectName("SegBtn")
            fb.setCheckable(True)
            fb.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
            if fid == "all":
                fb.setChecked(True)
            fb.clicked.connect(lambda _, f=fid: self._set_ctrl_filter(f))
            self.flt_btns[fid] = fb
            self.flt_grp.addButton(fb)
            flt_r.addWidget(fb, 1)
        lc_lst.addLayout(flt_r)
        self.ctrls_lay = QVBoxLayout()
        self.ctrls_lay.setSpacing(6)
        lc_lst.addLayout(self.ctrls_lay)
        l1.addWidget(c_lst)
        l1.addStretch(1)
        self.stack.addWidget(make_touch_scroll(p1))

        # ==================== TAB 2: MONITOR Y TECLADO ====================
        p2 = QWidget()
        p2.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        l2 = QVBoxLayout(p2)
        l2.setContentsMargins(10, 4, 10, 10)
        l2.setSpacing(10)

        c_tm, lc_tm = self._card(tr("MONITOR EN VIVO Y MINI HUD"))
        gtm = QGridLayout()
        gtm.setSpacing(6)
        self.tm_vals = {}
        for idx, (tk, tname) in enumerate((("cpu", "CPU"), ("gpu", "GPU"), ("ram", "RAM"), ("bat", tr("Batería")))):
            bx = QFrame()
            bx.setObjectName("Tile")
            bx.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
            bl = QVBoxLayout(bx)
            bl.setContentsMargins(9, 7, 9, 7)
            bl.setSpacing(2)
            bl.addWidget(make_label(tname, "RowSub"))
            lv = make_label("--", "RowVal", wrap=True)
            bl.addWidget(lv)
            self.tm_vals[tk] = lv
            gtm.addWidget(bx, idx // 2, idx % 2)
        lc_tm.addLayout(gtm)

        self._divider(lc_tm)
        rhud = QHBoxLayout()
        rhud.addWidget(make_label(tr("Mostrar mini HUD en pantalla"), "RowTitle", wrap=True), 1)
        self.btn_hud = QPushButton()
        self.btn_hud.setCheckable(True)
        self.btn_hud.setObjectName("TogglePill")
        self.btn_hud.clicked.connect(self._toggle_hud)
        rhud.addWidget(self.btn_hud, 0)
        lc_tm.addLayout(rhud)

        lc_tm.addWidget(make_label(tr("Detalle del mini HUD"), "RowTitle"))
        hd_r = QHBoxLayout()
        hd_r.setSpacing(5)
        self.hd_grp = QButtonGroup(self)
        self.hd_grp.setExclusive(True)
        self.hd_btns = {}
        for hid, hlbl in (("compact", tr("Compacto (Bat · W · °C)")), ("full", tr("Completo (CPU · GPU · °C · Bat)"))):
            b = QPushButton(hlbl)
            b.setObjectName("SegBtn")
            b.setCheckable(True)
            b.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
            b.clicked.connect(lambda _, d=hid: self._set_hud_detail(d))
            self.hd_btns[hid] = b
            self.hd_grp.addButton(b)
            hd_r.addWidget(b, 1)
        lc_tm.addLayout(hd_r)
        l2.addWidget(c_tm)

        c_kb, lc_kb = self._card(tr("SECCIÓN TECLADO Y ATAJOS PC"))
        lc_kb.addWidget(make_label(tr("El Hub flotante incluye una pestaña dedicada de teclado PC (Esc, Tab, F1-F12, Alt+Tab, Alt+Enter, Ctrl, flechas) y teclado Plasma."), "Sub", wrap=True))
        b_vkb = QPushButton(tr("Alternar Teclado Virtual Plasma"))
        b_vkb.setObjectName("ActionBtn")
        b_vkb.clicked.connect(hub.toggle_plasma_keyboard)
        lc_kb.addWidget(b_vkb)
        l2.addWidget(c_kb)

        c_sys, lc_sys = self._card(tr("INTEGRACIÓN CON EL SISTEMA"))
        ras = QHBoxLayout()
        ras.addWidget(make_label(tr("Iniciar Hub al abrir sesión"), "RowTitle", wrap=True), 1)
        self.btn_autostart = QPushButton()
        self.btn_autostart.setCheckable(True)
        self.btn_autostart.setObjectName("TogglePill")
        self.btn_autostart.clicked.connect(self._toggle_autostart)
        ras.addWidget(self.btn_autostart, 0)
        lc_sys.addLayout(ras)
        self._divider(lc_sys)

        sr = QHBoxLayout()
        sr.setSpacing(6)
        b_rst_all = QPushButton(tr("Restablecer todo"))
        b_rst_all.setObjectName("WarnBtn")
        b_rst_all.clicked.connect(self._reset_all)
        b_svc = QPushButton(tr("Reiniciar servicio"))
        b_svc.setObjectName("ActionBtn")
        b_svc.clicked.connect(self._restart_service)
        sr.addWidget(b_rst_all, 1)
        sr.addWidget(b_svc, 1)
        lc_sys.addLayout(sr)
        l2.addWidget(c_sys)
        l2.addStretch(1)
        self.stack.addWidget(make_touch_scroll(p2))

        # Bottom Navigation Bar
        nav_bar = QFrame()
        nav_bar.setObjectName("NavBar")
        nav_bar.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        nl = QHBoxLayout(nav_bar)
        nl.setContentsMargins(8, 6, 8, 8)
        nl.setSpacing(4)
        self.nav_grp = QButtonGroup(self)
        self.nav_grp.setExclusive(True)
        for idx, txt in enumerate((tr("🎮\nMando"), tr("✦\nEditor"), tr("📊\nMonitor"))):
            b = QPushButton(txt)
            b.setObjectName("NavBtn")
            b.setCheckable(True)
            b.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
            if idx == 0:
                b.setChecked(True)
            self.nav_grp.addButton(b, idx)
            nl.addWidget(b, 1)
        self.nav_grp.idClicked.connect(self.stack.setCurrentIndex)
        main_lay.addWidget(nav_bar)

    def _cur_profile(self):
        profs = self.cfg.get("profiles", {})
        return profs.get(self.cfg.get("active_profile", "xbox")) or next(iter(profs.values()))

    def _style_bool(self, btn, on):
        btn.setChecked(bool(on))
        btn.setText(tr("Activado") if on else tr("Desactivado"))

    def _save_and_reload(self):
        self.cfg = hub.save_cfg(self.cfg)
        self._update_sub()
        hub.send_socket_cmd("reload")

    def _update_sub(self):
        p = self._cur_profile()
        n = len(p.get("controls", []))
        self.lb_sub.setText(tr("Perfil: {name} · {n} controles", name=tr(p.get("name", "")), n=n))

    def _sync_ui(self):
        self._syncing = True
        p = self._cur_profile()

        # Profile grid
        while self.prof_grid.count():
            it = self.prof_grid.takeAt(0)
            if it.widget():
                it.widget().deleteLater()
        profs = self.cfg.get("profiles", {})
        ap = self.cfg.get("active_profile", "xbox")
        for idx, (pid, pdata) in enumerate(profs.items()):
            b = QPushButton(tr(pdata.get("name", pid)))
            b.setObjectName("OkBtn" if pid == ap else "ActionBtn")
            b.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
            b.clicked.connect(lambda _, pr=pid: self._select_profile(pr))
            self.prof_grid.addWidget(b, idx // 2, idx % 2)

        pmode = p.get("mode", "xbox")
        if pmode in self.mode_btns:
            self.mode_btns[pmode].setChecked(True)

        cstyle = self.cfg.get("control_style", "white_glass")
        if cstyle in self.style_btns:
            self.style_btns[cstyle].setChecked(True)

        gop = int(round(self.cfg.get("global_opacity", 0.45) * 100))
        self.sl_gop.setValue(gop)
        self.lb_gop.setText(tr("Opacidad global del mando: {pct}%", pct=gop))

        dz = int(round(self.cfg.get("deadzone", 0.14) * 100))
        cs = int(round(self.cfg.get("cam_sens", 14.0)))
        self.sl_dz.setValue(dz)
        self.lb_dz.setText(tr("Zona muerta sticks: {pct}%", pct=dz))
        self.sl_cs.setValue(cs)
        self.lb_cs.setText(tr("Sensibilidad cámara: {val}", val=cs))
        self._style_bool(self.btn_haptic, self.cfg.get("haptic", True))
        self._style_bool(self.btn_hud, self.cfg.get("show_hud", True))
        hd = self.cfg.get("hud_detail", "compact")
        if hd in self.hd_btns:
            self.hd_btns[hd].setChecked(True)
        self._style_bool(self.btn_autostart, is_autostart_enabled())

        vis = self.cfg.get("controls_visible", True)
        self.btn_vis_tog.setObjectName("OkBtn" if vis else "ActionBtn")
        repolish(self.btn_vis_tog)

        snap_on = self.cfg.get("snap_grid", True)
        g_step = float(self.cfg.get("grid_step", 0.05))
        self.btn_grid.setChecked(snap_on)
        self.btn_grid.setText(tr("⊞ Cuadrícula: ON") if snap_on else tr("⊞ Cuadrícula: OFF"))
        self.btn_grid.setObjectName("OkBtn" if snap_on else "ActionBtn")
        repolish(self.btn_grid)
        best_step = min(self.step_btns, key=lambda s: abs(s - g_step))
        self.step_btns[best_step].setChecked(True)

        self.preview.set_controls(p.get("controls", []), self.selected_cid, cstyle, snap_on, g_step)
        self._rebuild_ctrl_list()
        self._update_sub()
        self._syncing = False

    def _set_ctrl_filter(self, flt):
        self.ctrl_filter = flt
        self._rebuild_ctrl_list()

    def _select_ctrl(self, cid):
        self.selected_cid = cid
        self.preview.set_controls(
            self._cur_profile().get("controls", []),
            self.selected_cid,
            self.cfg.get("control_style", "white_glass"),
            self.cfg.get("snap_grid", True),
            self.cfg.get("grid_step", 0.05),
        )

    def _rebuild_ctrl_list(self):
        while self.ctrls_lay.count():
            it = self.ctrls_lay.takeAt(0)
            if it.widget():
                it.widget().deleteLater()
        ctrls = self._cur_profile().get("controls", [])
        shown = [
            (idx, c) for idx, c in enumerate(ctrls)
            if self.ctrl_filter == "all"
            or (self.ctrl_filter == "xbox" and str(c.get("bind", "")).startswith("xbox:"))
            or (self.ctrl_filter == "kbd" and not str(c.get("bind", "")).startswith("xbox:"))
        ]
        if not shown:
            self.ctrls_lay.addWidget(make_label(tr("No hay controles en esta vista."), "Sub", wrap=True))
            return
        for idx, c in shown:
            tile = QFrame()
            tile.setObjectName("Tile")
            tile.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
            hl = QHBoxLayout(tile)
            hl.setContentsMargins(10, 7, 10, 7)
            hl.setSpacing(6)
            col = QVBoxLayout()
            col.setSpacing(1)
            tag = hub.short_bind_tag(c.get("bind", ""))
            col.addWidget(make_label(f"{c['label']}  ·  {tr(tag)}", "RowTitle"))
            b_lbl = hub.format_action_name(c.get("bind", "none"), tr)
            col.addWidget(make_label(
                f"{b_lbl} · {c['size']}px · X {int(round(c['xp'] * 100))}% · Y {int(round(c['yp'] * 100))}%",
                "RowSub",
                wrap=True,
            ))
            hl.addLayout(col, 1)

            b_sel = QPushButton("⌖")
            b_sel.setObjectName("ActionBtn")
            b_sel.clicked.connect(lambda _, cid=c["id"]: self._select_ctrl(cid))
            b_ed = QPushButton(tr("Asignar"))
            b_ed.setObjectName("BlueBtn" if c.get("bind") in ("none", "", None) else "ActionBtn")
            b_ed.clicked.connect(lambda _, i=idx: self._edit_ctrl_dialog(i))
            b_rm = QPushButton(tr("Quitar"))
            b_rm.setObjectName("DangerBtn")
            b_rm.clicked.connect(lambda _, i=idx: self._remove_ctrl(i))
            hl.addWidget(b_sel)
            hl.addWidget(b_ed)
            hl.addWidget(b_rm)
            self.ctrls_lay.addWidget(tile)

    def _refresh_live(self):
        self.hub_active = hub.is_hub_running()
        if self.hub_active:
            self.pill_state.setText(tr("● Activo"))
            self.pill_state.setObjectName("PillOk")
            self.btn_hero.setText(tr("Desactivar Mando Flotante"))
            self.btn_hero.setObjectName("HeroBtnOff")
        else:
            self.pill_state.setText(tr("● Inactivo"))
            self.pill_state.setObjectName("PillNo")
            self.btn_hero.setText(tr("Activar Mando Flotante"))
            self.btn_hero.setObjectName("HeroBtnOn")
        repolish(self.pill_state)
        repolish(self.btn_hero)

        snap, self._prev_cpu = hub.read_live_telemetry(self._prev_cpu)
        self.tm_vals["cpu"].setText(f"{snap['cpu_pct']}% · {snap['cpu_mhz']}M · {snap['cpu_temp']}°C")
        self.tm_vals["gpu"].setText(f"{snap['gpu_pct']}% · {snap['gpu_mhz']}M · {snap['gpu_temp']}°C")
        self.tm_vals["ram"].setText(f"{snap['ram_used_gb']:.1f}/{snap['ram_tot_gb']:.1f} GB ({snap['ram_pct']}%)")
        self.tm_vals["bat"].setText(f"{snap['bat_pct']}% · {snap['pwr_w']:.1f}W · {snap['bat_temp']:.1f}°C")

    def _toggle_hub(self):
        hub.run_bg(["/usr/local/bin/v60-float-hub-ctl", "off" if self.hub_active else "on"])
        QTimer.singleShot(350, self._refresh_live)
        QTimer.singleShot(900, self._refresh_live)

    def _edit_on_screen(self):
        self.cfg["controls_visible"] = True
        self.cfg["edit_mode"] = True
        self.cfg = hub.save_cfg(self.cfg)
        self._update_sub()
        if not hub.is_hub_running():
            subprocess.run(["/usr/local/bin/v60-float-hub-ctl", "on"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        else:
            hub.send_socket_cmd("reload")
        self.lb_fb.setText(tr("Modo edición activado sobre la pantalla"))
        self.showMinimized()

    def _toggle_controls_vis(self):
        self.cfg["controls_visible"] = not self.cfg.get("controls_visible", True)
        self._save_and_reload()
        self._sync_ui()

    def _select_profile(self, pid):
        self.cfg["active_profile"] = pid
        self.selected_cid = None
        self._save_and_reload()
        self._sync_ui()

    def _create_profile(self):
        name, ok = QInputDialog.getText(self, tr("Nuevo perfil"), tr("Nombre del perfil:"))
        if not ok or not name.strip():
            return
        pid = f"custom_{int(time.time())}"
        base = copy.deepcopy(self._cur_profile())
        base["name"] = name.strip()[:24]
        self.cfg["profiles"][pid] = base
        self.cfg["active_profile"] = pid
        self._save_and_reload()
        self._sync_ui()

    def _reset_current_profile(self):
        ap = self.cfg.get("active_profile", "xbox")
        if ap in hub.BUILTIN_PROFILES:
            self.cfg["profiles"][ap] = copy.deepcopy(hub.BUILTIN_PROFILES[ap])
            self._save_and_reload()
            self._sync_ui()
            self.lb_fb.setText(tr("Perfil restaurado"))

    def _delete_current_profile(self):
        ap = self.cfg.get("active_profile", "xbox")
        if ap in hub.BUILTIN_PROFILES:
            self.lb_fb.setText(tr("No se puede borrar un perfil integrado"))
            return
        if ap in self.cfg.get("profiles", {}):
            del self.cfg["profiles"][ap]
            self.cfg["active_profile"] = "xbox"
            self.selected_cid = None
            self._save_and_reload()
            self._sync_ui()
            self.lb_fb.setText(tr("Perfil eliminado"))

    def keyPressEvent(self, ev):
        if ev.key() in (Qt.Key.Key_Back, Qt.Key.Key_Escape) and hasattr(self, "stack") and self.stack.currentIndex() != 0:
            self._set_tab(0)
            ev.accept()
            return
        super().keyPressEvent(ev)

    def _set_profile_mode(self, mode):
        self._cur_profile()["mode"] = mode
        self._save_and_reload()

    def _set_control_style(self, style_id):
        self.cfg["control_style"] = style_id
        self._save_and_reload()
        self.preview.set_controls(
            self._cur_profile().get("controls", []),
            self.selected_cid,
            style_id,
            self.cfg.get("snap_grid", True),
            self.cfg.get("grid_step", 0.05),
        )

    def _on_tuning_changed(self):
        if self._syncing:
            return
        gop = self.sl_gop.value()
        dz = self.sl_dz.value()
        cs = self.sl_cs.value()
        self.cfg["global_opacity"] = round(gop / 100.0, 2)
        self.cfg["deadzone"] = round(dz / 100.0, 2)
        self.cfg["cam_sens"] = float(cs)
        self.lb_gop.setText(tr("Opacidad global del mando: {pct}%", pct=gop))
        self.lb_dz.setText(tr("Zona muerta sticks: {pct}%", pct=dz))
        self.lb_cs.setText(tr("Sensibilidad cámara: {val}", val=cs))
        if not hasattr(self, "_tuning_timer"):
            self._tuning_timer = QTimer(self)
            self._tuning_timer.setSingleShot(True)
            self._tuning_timer.setInterval(120)
            self._tuning_timer.timeout.connect(self._save_and_reload)
        self._tuning_timer.start()

    def _toggle_haptic(self, checked):
        self.cfg["haptic"] = bool(checked)
        self._style_bool(self.btn_haptic, checked)
        self._save_and_reload()

    def _toggle_hud(self, checked):
        self.cfg["show_hud"] = bool(checked)
        self._style_bool(self.btn_hud, checked)
        self._save_and_reload()

    def _on_preview_select(self, cid):
        self.selected_cid = cid

    def _on_preview_moved(self):
        self._save_and_reload()
        self._rebuild_ctrl_list()

    def _toggle_snap_grid(self, checked):
        self.cfg["snap_grid"] = bool(checked)
        self._save_and_reload()
        self._sync_ui()

    def _set_grid_step(self, step):
        self.cfg["grid_step"] = float(step)
        self.cfg["snap_grid"] = True
        self._save_and_reload()
        self._sync_ui()

    def _add_blank_ctrl(self):
        ctrls = self._cur_profile().setdefault("controls", [])
        if len(ctrls) >= 24:
            return
        nc = hub.new_blank_control(ctrls, kind="button", cfg=self.cfg)
        ctrls.append(nc)
        self.selected_cid = nc["id"]
        self._save_and_reload()
        self._sync_ui()
        self.lb_fb.setText(tr("Tecla en blanco añadida; muévela y pulsa Buscar / Asignar"))

    def _assign_selected_ctrl(self):
        ctrls = self._cur_profile().get("controls", [])
        if not ctrls:
            self._add_blank_ctrl()
            ctrls = self._cur_profile().get("controls", [])
        idx = next((i for i, c in enumerate(ctrls) if c["id"] == self.selected_cid), 0)
        self._edit_ctrl_dialog(idx)

    def _remove_selected_ctrl(self):
        ctrls = self._cur_profile().get("controls", [])
        if not ctrls:
            return
        idx = next((i for i, c in enumerate(ctrls) if c["id"] == self.selected_cid), None)
        if idx is None:
            idx = len(ctrls) - 1
        self._remove_ctrl(idx)
        ctrls = self._cur_profile().get("controls", [])
        self.selected_cid = ctrls[0]["id"] if ctrls else None
        self._sync_ui()

    def _add_ctrl_dialog(self, kind, prefer_cat="all"):
        ctrls = self._cur_profile().setdefault("controls", [])
        if len(ctrls) >= 24:
            return
        if kind == "button":
            nc = hub.next_free_control(ctrls, category=prefer_cat, cfg=self.cfg)
            nc["kind"] = "button"
            if nc["bind"] in ("xbox:lstick", "xbox:rstick", "xbox:dpad", "kbd:wasd", "kbd:arrows", "mouse:cam"):
                nc["bind"] = "key:space" if prefer_cat == "kbd" else "xbox:A"
                nc["label"] = hub.short_label_for_bind(nc["bind"])
                nc["size"] = 56
        elif kind == "lstick":
            nc = hub.normalize_control({
                "id": f"c_{int(time.time() * 1000) % 100000}",
                "kind": "lstick",
                "label": "WASD" if prefer_cat == "kbd" else "LS",
                "bind": "kbd:wasd" if prefer_cat == "kbd" else "xbox:lstick",
                "xp": 0.50, "yp": 0.50, "size": 110, "opacity": 0.68, "color": "#5AC8FA",
            })
        else:
            nc = hub.normalize_control({
                "id": f"c_{int(time.time() * 1000) % 100000}",
                "kind": "dpad",
                "label": "D",
                "bind": "xbox:dpad",
                "xp": 0.50, "yp": 0.50, "size": 104, "opacity": 0.68, "color": "#8E8E93",
            })
        dlg = ControlEditorDialog(nc, is_new=True, prefer_cat=prefer_cat, parent=self)
        if dlg.exec() == QDialog.DialogCode.Accepted:
            ctrls.append(dlg.ctrl)
            self.selected_cid = dlg.ctrl["id"]
            self._save_and_reload()
            self._sync_ui()

    def _edit_ctrl_dialog(self, idx):
        ctrls = self._cur_profile().get("controls", [])
        if not (0 <= idx < len(ctrls)):
            return
        dlg = ControlEditorDialog(ctrls[idx], is_new=False, parent=self)
        if dlg.exec() == QDialog.DialogCode.Accepted:
            ctrls[idx] = dlg.ctrl
            self._save_and_reload()
            self._sync_ui()

    def _remove_ctrl(self, idx):
        ctrls = self._cur_profile().get("controls", [])
        if 0 <= idx < len(ctrls):
            ctrls.pop(idx)
            self._save_and_reload()
            self._sync_ui()

    def _set_hud_detail(self, detail):
        self.cfg["hud_detail"] = detail
        self.cfg["show_hud"] = True
        self._style_bool(self.btn_hud, True)
        self._save_and_reload()

    def _toggle_autostart(self, checked):
        subprocess.run(["systemctl", "--user", "enable" if checked else "disable", SERVICE_NAME], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self._style_bool(self.btn_autostart, is_autostart_enabled())

    def _reset_all(self):
        self.cfg = copy.deepcopy(hub.DEFAULT_CFG)
        self.selected_cid = None
        self._save_and_reload()
        self._sync_ui()
        self.lb_fb.setText(tr("Valores predeterminados restaurados"))

    def _restart_service(self):
        hub.run_bg(["/usr/local/bin/v60-float-hub-ctl", "restart"])
        self.lb_fb.setText(tr("Reiniciando v60-float-hub.service..."))
        QTimer.singleShot(800, self._refresh_live)

    def changeEvent(self, event):
        if event.type() == event.Type.WindowStateChange:
            if bool(self.windowState() & Qt.WindowState.WindowMinimized):
                self.timer.stop()
            else:
                self.timer.start(1600)
                self._refresh_live()
        super().changeEvent(event)

    def _start_app_socket(self):
        try:
            os.makedirs(os.path.dirname(hub.APP_SOCK_PATH), exist_ok=True)
            if os.path.exists(hub.APP_SOCK_PATH):
                os.unlink(hub.APP_SOCK_PATH)
            srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            srv.bind(hub.APP_SOCK_PATH)
            os.chmod(hub.APP_SOCK_PATH, 0o600)
            srv.listen(4)
            self._srv_sock = srv
        except OSError:
            return

        def serve():
            while True:
                try:
                    conn, _ = srv.accept()
                except OSError:
                    break
                with conn:
                    cmd = conn.recv(64).decode("utf-8", errors="ignore").strip().lower()
                    if cmd == "raise":
                        self.raise_signal.emit()
                        conn.sendall(b"ok\n")
                    else:
                        conn.sendall(b"err\n")

        threading.Thread(target=serve, daemon=True).start()

    def _bring_to_front(self):
        self.setWindowState((self.windowState() & ~Qt.WindowState.WindowMinimized) | Qt.WindowState.WindowActive)
        self.show()
        self.raise_()
        self.activateWindow()

    def closeEvent(self, event):
        self.timer.stop()
        if self._srv_sock:
            try:
                self._srv_sock.close()
            except OSError:
                pass
            self._srv_sock = None
        try:
            if os.path.exists(hub.APP_SOCK_PATH):
                os.unlink(hub.APP_SOCK_PATH)
        except OSError:
            pass
        event.accept()


def main():
    if os.path.exists(hub.APP_SOCK_PATH):
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                s.settimeout(0.4)
                s.connect(hub.APP_SOCK_PATH)
                s.sendall(b"raise\n")
                if s.recv(64).decode("utf-8", errors="ignore").strip() == "ok":
                    return
        except OSError:
            pass
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    app = QApplication(sys.argv)
    app.setDesktopFileName("v60-float-hub")
    install_qt_translator(app)
    app.setQuitOnLastWindowClosed(True)
    w = FloatHubConfigApp()
    w.showMaximized()
    sys.exit(app.exec())


if __name__ == "__main__":
    main()
