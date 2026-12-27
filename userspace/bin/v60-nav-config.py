#!/usr/bin/env python3
"""Navegación y Botón Atrás V60 - Interfaz moderna estilo iOS / Google Pixel.
Personalización completa de orden y visibilidad de botones en vivo, reglas por app e integración con Plasma Mobile.
"""

import glob
import json
import os
import subprocess
import sys
import urllib.request
from PyQt6.QtCore import QEvent, QSize, Qt, QTimer
from PyQt6.QtGui import QIcon, QKeySequence, QShortcut
from PyQt6.QtWidgets import (
    QApplication,
    QButtonGroup,
    QFrame,
    QHBoxLayout,
    QInputDialog,
    QLabel,
    QLineEdit,
    QMainWindow,
    QPushButton,
    QScrollArea,
    QScroller,
    QScrollerProperties,
    QSizePolicy,
    QStackedWidget,
    QVBoxLayout,
    QWidget,
)
from v60_i18n import bind_single_instance, install_qt_translator, tr, try_raise_existing

CONFIG_PATH = os.path.expanduser("~/.config/v60-nav-back.json")
CONSTANTS_QML = "/usr/lib/aarch64-linux-gnu/qt6/qml/org/kde/plasma/private/mobileshell/Constants.qml"

MODES = [
    ("universal", "Universal",   "Alt + ←  y  XF86Back",       "#0A84FF"),
    ("esc",       "Escape",      "Steam, juegos y menús",      "#BF5AF2"),
    ("alt+left",  "Alt + ←",     "Navegadores y archivos",     "#30D158"),
    ("back",      "XF86Back",    "Waydroid y apps Android",    "#FF9F0A"),
    ("backspace", "Backspace",   "Retroceso de texto / menú",  "#FF453A"),
    ("alt+f4",    "Cerrar App",  "Alt + F4 (cierra ventana)",  "#FF375F"),
    ("alt+tab",   "Cambiar App", "Alt + Tab (app anterior)",   "#5AC8FA"),
    ("ctrl+z",    "Deshacer",    "Ctrl + Z (editores/dibujo)", "#32D74B"),
    ("none",      "Bloquear",    "Ignorar toque accidental",   "#636366"),
]
MODE_INFO = {k: (short, desc, color) for k, short, desc, color in MODES}

PANEL_BUTTONS = {
    "tasks": ("▣", "Multitarea"),
    "home":  ("◯", "Inicio"),
    "back":  ("◀", "Atrás"),
    "close": ("✕", "Cerrar App"),
}
DEFAULT_PANEL = {
    "order": ["tasks", "home", "back", "close"],
    "visible": {
        "tasks": True,
        "home": True,
        "back": True,
        "close": True,
        "rotate": True,
        "keyboard": True,
    },
    "android_fixed_bar": False,
}

QSS = """
QMainWindow, QWidget#Root { background: #000000; color: #F2F2F7; font-family: sans-serif; font-size: 12px; }
QScrollArea, QWidget#ScrollBody { background: #000000; border: none; }
QScrollBar:vertical, QScrollBar:horizontal { width: 0px; height: 0px; background: transparent; }

QFrame#Card { background: #12141A; border: 1px solid #1F2430; border-radius: 20px; }
QFrame#Tile { background: #191D26; border: 1px solid #242A38; border-radius: 14px; }
QFrame#PreviewBar { background: #0A0D14; border: 1px solid #242A38; border-radius: 14px; }
QFrame#Divider { background: #1F2430; max-height: 1px; min-height: 1px; }
QFrame#NavBar { background: #0D0F14; border-top: 1px solid #1F2430; }

QLabel#HeroTitle { font-size: 20px; font-weight: 800; color: #FFFFFF; }
QLabel#Sec { font-size: 11px; font-weight: 700; color: #8E8E93; letter-spacing: 0.4px; }
QLabel#Sub { font-size: 11px; color: #8E8E93; }
QLabel#RowTitle { font-size: 13px; font-weight: 600; color: #F2F2F7; }
QLabel#RowVal { font-size: 12px; font-weight: 700; color: #FFFFFF; }

QLabel#PillOk { background: #0B2E1A; border: 1px solid #30D158; border-radius: 10px; padding: 3px 8px; font-size: 10px; font-weight: 700; color: #30D158; }
QLabel#PillNo { background: #330E0C; border: 1px solid #FF453A; border-radius: 10px; padding: 3px 8px; font-size: 10px; font-weight: 700; color: #FF453A; }
QLabel#PillInfo { background: #191D26; border: 1px solid #2C3344; border-radius: 10px; padding: 3px 8px; font-size: 10px; font-weight: 700; color: #5AC8FA; }

QLineEdit#SearchBox {
    background: #12141A; border: 1px solid #1F2430; border-radius: 14px;
    padding: 10px 14px; font-size: 13px; color: #FFFFFF;
}
QLineEdit#SearchBox:focus { border-color: #0A84FF; }

QPushButton#ActionBtn { background: #191D26; border: 1px solid #2C3344; border-radius: 12px; padding: 6px 10px; font-size: 11px; font-weight: 700; color: #F2F2F7; }
QPushButton#ActionBtn:pressed { background: #232938; }
QPushButton#MiniBtn { background: #202634; border: 1px solid #323B4F; border-radius: 9px; padding: 4px 8px; font-size: 11px; font-weight: 800; color: #F2F2F7; }
QPushButton#OnBtn { background: #0B2E1A; border: 1px solid #30D158; border-radius: 10px; padding: 5px 10px; font-size: 11px; font-weight: 700; color: #30D158; }
QPushButton#OffBtn { background: #2A1416; border: 1px solid #FF453A; border-radius: 10px; padding: 5px 10px; font-size: 11px; font-weight: 700; color: #FF6961; }
QPushButton#PrimaryBtn { background: #0A84FF; border: none; border-radius: 12px; padding: 8px 12px; font-size: 12px; font-weight: 700; color: #FFFFFF; }
QPushButton#SegBtn { background: #191D26; border: 1px solid #242A38; border-radius: 11px; padding: 7px 8px; font-size: 11px; font-weight: 700; color: #8E8E93; }
QPushButton#SegBtn:checked { background: #13253D; border-color: #0A84FF; color: #5AC8FA; }
QPushButton#CloseBtn { background: #2D1111; border: 1px solid #FF453A; border-radius: 12px; padding: 5px 10px; font-size: 11px; font-weight: 700; color: #FF6961; }

QPushButton#NavBtn { background: transparent; border: none; border-radius: 14px; padding: 6px 2px; font-size: 10px; font-weight: 700; color: #8E8E93; }
QPushButton#NavBtn:checked { background: #13253D; color: #5AC8FA; }
"""


def make_label(text="--", obj_name="RowVal", align=Qt.AlignmentFlag.AlignLeft, wrap=False):
    lb = QLabel(text)
    lb.setObjectName(obj_name)
    lb.setAlignment(align | Qt.AlignmentFlag.AlignVCenter)
    lb.setWordWrap(wrap)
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
    wrap.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
    lay = QVBoxLayout(wrap)
    lay.setContentsMargins(10, 4, 10, 14)
    lay.setSpacing(10)
    lay.addWidget(content)
    lay.addStretch()
    sc.setWidget(wrap)
    return sc


def _desktop_exec_exists(exec_val, try_exec):
    import shutil
    if try_exec:
        return os.path.exists(try_exec) if os.path.isabs(try_exec) else bool(shutil.which(try_exec))
    for part in (exec_val or "").split():
        part = part.strip('"').strip("'")
        if not part or part.startswith(("%", "-")) or "=" in part or part in ("env", "/usr/bin/env"):
            continue
        if part in ("flatpak", "sh", "bash", "/bin/sh", "/bin/bash"):
            return True
        return os.path.exists(part) if os.path.isabs(part) else bool(shutil.which(part))
    return True


def scan_installed_apps():
    apps = {}
    dirs = [
        "/usr/share/applications",
        "/usr/local/share/applications",
        "/var/lib/flatpak/exports/share/applications",
        os.path.expanduser("~/.local/share/flatpak/exports/share/applications"),
        os.path.expanduser("~/.local/share/applications"),
    ]
    for d in dirs:
        if not os.path.isdir(d):
            continue
        for path in glob.glob(os.path.join(d, "*.desktop")):
            name, icon, hidden, exec_val, try_exec = None, "application-x-executable", False, "", ""
            key = os.path.splitext(os.path.basename(path))[0].lower()
            if "v60-nav-config" in key:
                continue
            try:
                with open(path, "r", encoding="utf-8", errors="ignore") as f:
                    for line in f:
                        if line.startswith(("NoDisplay=true", "Hidden=true")):
                            hidden = True
                            break
                        if line.startswith("Name=") and not name:
                            name = line.split("=", 1)[1].strip()
                        elif line.startswith("Icon="):
                            icon = line.split("=", 1)[1].strip()
                        elif line.startswith("Exec=") and not exec_val:
                            exec_val = line.split("=", 1)[1].strip()
                        elif line.startswith("TryExec=") and not try_exec:
                            try_exec = line.split("=", 1)[1].strip()
                if not hidden and name and _desktop_exec_exists(exec_val, try_exec):
                    apps[key.split(".")[-1]] = (name, icon)
            except Exception:
                pass
    return sorted(apps.items(), key=lambda x: x[1][0].lower())


def kread_mobile(group, key, default):
    try:
        out = subprocess.check_output(
            ["kreadconfig6", "--file", "plasmamobilerc", "--group", group, "--key", key, "--default", default],
            text=True,
            timeout=1.5,
        ).strip()
        return out
    except Exception:
        return default


def kwrite_mobile(group, key, val):
    try:
        subprocess.run(
            ["kwriteconfig6", "--file", "plasmamobilerc", "--group", group, "--key", key, "--notify", str(val)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=2.0,
        )
        return True
    except Exception:
        return False


class AppCardButton(QPushButton):
    def __init__(self, key, title, icon_name, badge_text, badge_color, is_custom, callback):
        super().__init__()
        self.setCursor(Qt.CursorShape.PointingHandCursor)
        self.setMinimumHeight(58)
        self.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        self.setStyleSheet(f"""
            QPushButton {{
                background: {'#181D28' if is_custom else '#12141A'};
                border: 1px solid {'#2C3A52' if is_custom else '#1F2430'};
                border-radius: 16px;
                padding: 8px 12px;
            }}
            QPushButton:pressed {{ background: #222836; }}
        """)
        row = QHBoxLayout(self)
        row.setContentsMargins(6, 4, 6, 4)
        row.setSpacing(10)

        ico_lbl = QLabel()
        ico_lbl.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        ico_lbl.setStyleSheet("background: transparent; border: none;")
        ico = QIcon.fromTheme(icon_name)
        if ico.isNull():
            ico = QIcon.fromTheme("application-x-executable")
        ico_lbl.setPixmap(ico.pixmap(QSize(26, 26)))
        row.addWidget(ico_lbl, 0)

        text_col = QVBoxLayout()
        text_col.setSpacing(1)
        lbl = make_label(title, "RowTitle", wrap=True)
        lbl.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        lbl.setStyleSheet(f"background: transparent; border: none; font-weight: {'700' if is_custom else '600'}; color: {'#FFFFFF' if is_custom else '#D1D1D6'};")
        sub = make_label(key, "Sub")
        sub.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        sub.setStyleSheet("background: transparent; border: none; font-size: 10px; color: #8E8E93;")
        text_col.addWidget(lbl)
        text_col.addWidget(sub)
        row.addLayout(text_col, 1)

        badge = QLabel(badge_text)
        badge.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        badge.setStyleSheet(f"background: {badge_color}; border: none; color: #FFFFFF; font-size: 11px; font-weight: 700; border-radius: 9px; padding: 4px 10px;")
        row.addWidget(badge, 0)

        self.clicked.connect(lambda: callback(key, title))


class NavConfigApp(QMainWindow):
    def __init__(self):
        super().__init__()
        self.setWindowTitle(tr("Navegación V60"))
        self.setStyleSheet(QSS)
        self.setMinimumSize(280, 360)

        self.cfg = self._load_cfg()
        self.installed = scan_installed_apps()
        self.app_meta = dict(self.installed)
        self.only_custom = False
        self._active_picker = None

        self._build_ui()
        for seq in (Qt.Key.Key_Back, Qt.Key.Key_Escape, "Alt+Left"):
            QShortcut(QKeySequence(seq), self, activated=self._handle_back)
        self.refresh_list()
        self._refresh_panel_editor()
        self._refresh_system_controls()

        self.status_timer = QTimer(self)
        self.status_timer.timeout.connect(self._poll_status)
        self.status_timer.start(2000)
        self._poll_status()

    def _load_cfg(self):
        default_cfg = {
            "global": "universal",
            "haptic": True,
            "haptic_ms": 18,
            "apps": {"steam": "esc", "waydroid": "back"},
            "panel": json.loads(json.dumps(DEFAULT_PANEL)),
        }
        if os.path.exists(CONFIG_PATH):
            try:
                with open(CONFIG_PATH, "r", encoding="utf-8") as f:
                    data = json.load(f)
                if isinstance(data, dict):
                    data.setdefault("global", "universal")
                    data.setdefault("haptic", True)
                    data.setdefault("haptic_ms", 18)
                    data.setdefault("apps", {})
                    panel = data.setdefault("panel", {})
                    order = [x for x in panel.get("order", DEFAULT_PANEL["order"]) if x in PANEL_BUTTONS]
                    for x in DEFAULT_PANEL["order"]:
                        if x not in order:
                            order.append(x)
                    vis = {k: bool(panel.get("visible", {}).get(k, dv)) for k, dv in DEFAULT_PANEL["visible"].items()}
                    data["panel"] = {
                        "order": order,
                        "visible": vis,
                        "android_fixed_bar": bool(panel.get("android_fixed_bar", False)),
                    }
                    return data
            except Exception:
                pass
        return default_cfg

    @staticmethod
    def _nav_req(path):
        url = f"http://127.0.0.1:18923{path}"
        headers = {}
        try:
            tok_path = os.path.join(
                os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}",
                "v60-nav-back.token",
            )
            with open(tok_path, "r", encoding="utf-8") as tf:
                tok = tf.read().strip()
            if tok:
                headers["X-V60-Token"] = tok
        except OSError:
            pass
        return urllib.request.Request(url, headers=headers)

    def save_cfg(self, reload_panel=False):
        os.makedirs(os.path.dirname(CONFIG_PATH), exist_ok=True)
        with open(CONFIG_PATH, "w", encoding="utf-8") as f:
            json.dump(self.cfg, f, indent=2)
        if reload_panel:
            try:
                urllib.request.urlopen(self._nav_req("/panel-reload"), timeout=0.35)
            except Exception:
                pass

    @staticmethod
    def _card(title):
        f = QFrame()
        f.setObjectName("Card")
        f.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        l = QVBoxLayout(f)
        l.setContentsMargins(14, 12, 14, 12)
        l.setSpacing(8)
        l.addWidget(make_label(tr(title), "Sec"))
        return f, l

    @staticmethod
    def _add_row(lay, title, widget_right=None, add_divider=True):
        row = QHBoxLayout()
        row.setSpacing(8)
        lt = make_label(tr(title), "RowTitle", wrap=True)
        row.addWidget(lt, 1)
        if widget_right is None:
            lv = make_label("--", "RowVal", align=Qt.AlignmentFlag.AlignRight)
            row.addWidget(lv, 1)
        else:
            row.addWidget(widget_right, 0)
            lv = widget_right
        lay.addLayout(row)
        if add_divider:
            d = QFrame()
            d.setObjectName("Divider")
            lay.addWidget(d)
        return lv

    def _build_ui(self):
        root = QWidget()
        root.setObjectName("Root")
        self.setCentralWidget(root)
        main_lay = QVBoxLayout(root)
        main_lay.setContentsMargins(0, 8, 0, 0)
        main_lay.setSpacing(6)

        hdr_w = QWidget()
        hdr_w.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        hdr = QHBoxLayout(hdr_w)
        hdr.setContentsMargins(14, 0, 14, 2)
        hdr.setSpacing(8)

        tb = QVBoxLayout()
        tb.setSpacing(1)
        tb.addWidget(make_label(tr("Navegación V60"), "HeroTitle"))
        self.lb_hdr_sub = make_label(tr("Comprobando daemon..."), "Sub")
        tb.addWidget(self.lb_hdr_sub)

        self.pill_daemon = make_label("● --", "PillInfo")
        self.pill_daemon.setSizePolicy(QSizePolicy.Policy.Fixed, QSizePolicy.Policy.Fixed)
        btn_exit = QPushButton(tr("Salir"))
        btn_exit.setObjectName("CloseBtn")
        btn_exit.clicked.connect(self.close)

        hdr.addLayout(tb, 1)
        hdr.addWidget(self.pill_daemon)
        hdr.addWidget(btn_exit)
        main_lay.addWidget(hdr_w)

        self.main_stack = QStackedWidget()
        self.main_stack.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Expanding)
        main_lay.addWidget(self.main_stack, 1)

        # ---------------- PÁGINA 0: BOTÓN ATRÁS ----------------
        rules_box = QWidget()
        rules_box.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        rl = QVBoxLayout(rules_box)
        rl.setContentsMargins(0, 0, 0, 0)
        rl.setSpacing(10)

        c_glob, l_glob = self._card("ACCIÓN GLOBAL DEL SISTEMA")
        self.global_btn = QPushButton()
        self.global_btn.setObjectName("ActionBtn")
        self.global_btn.setMinimumHeight(46)
        self.global_btn.clicked.connect(self.pick_global)
        l_glob.addWidget(self.global_btn)
        self.update_global_btn()
        rl.addWidget(c_glob)

        c_apps, l_apps = self._card("REGLAS POR APLICACIÓN")
        self.search = QLineEdit()
        self.search.setObjectName("SearchBox")
        self.search.setPlaceholderText(tr("Buscar app, juego o paquete..."))
        self.search.textChanged.connect(self.refresh_list)
        l_apps.addWidget(self.search)

        act_row = QHBoxLayout()
        act_row.setSpacing(6)
        self.btn_filter = QPushButton(tr("Mostrar: Todas"))
        self.btn_filter.setObjectName("ActionBtn")
        self.btn_filter.clicked.connect(self.toggle_filter)
        btn_add_custom = QPushButton(tr("+ Regla manual"))
        btn_add_custom.setObjectName("PrimaryBtn")
        btn_add_custom.clicked.connect(self.add_manual_rule)
        act_row.addWidget(self.btn_filter, 1)
        act_row.addWidget(btn_add_custom, 1)
        l_apps.addLayout(act_row)

        self.cards_container = QWidget()
        self.cards_container.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        self.cards_layout = QVBoxLayout(self.cards_container)
        self.cards_layout.setContentsMargins(0, 2, 0, 2)
        self.cards_layout.setSpacing(8)
        l_apps.addWidget(self.cards_container)
        rl.addWidget(c_apps)

        self.page_rules = make_touch_scroll(rules_box)
        self.main_stack.addWidget(self.page_rules)

        # ---------------- PÁGINA 1: PERSONALIZAR BARRA ----------------
        bar_box = QWidget()
        bar_box.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        bl = QVBoxLayout(bar_box)
        bl.setContentsMargins(0, 0, 0, 0)
        bl.setSpacing(10)

        c_prev, l_prev = self._card("VISTA PREVIA EN VIVO DE TU BARRA")
        prev_frame = QFrame()
        prev_frame.setObjectName("PreviewBar")
        prev_frame.setMinimumHeight(46)
        self.prev_layout = QHBoxLayout(prev_frame)
        self.prev_layout.setContentsMargins(10, 6, 10, 6)
        self.prev_layout.setSpacing(6)
        l_prev.addWidget(prev_frame)

        pre_row = QHBoxLayout()
        pre_row.setSpacing(6)
        btn_p_v60 = QPushButton(tr("4 Botones V60"))
        btn_p_v60.setObjectName("ActionBtn")
        btn_p_v60.clicked.connect(lambda: self._apply_panel_preset(["tasks", "home", "back", "close"], True))
        btn_p_and = QPushButton(tr("Android (◀ ◯ ▣)"))
        btn_p_and.setObjectName("ActionBtn")
        btn_p_and.clicked.connect(lambda: self._apply_panel_preset(["back", "home", "tasks", "close"], False))
        btn_p_inv = QPushButton(tr("Invertido (▣ ◯ ◀)"))
        btn_p_inv.setObjectName("ActionBtn")
        btn_p_inv.clicked.connect(lambda: self._apply_panel_preset(["tasks", "home", "back", "close"], False))
        pre_row.addWidget(btn_p_v60, 1)
        pre_row.addWidget(btn_p_and, 1)
        pre_row.addWidget(btn_p_inv, 1)
        l_prev.addLayout(pre_row)
        bl.addWidget(c_prev)

        c_ord, l_ord = self._card("ORDEN Y VISIBILIDAD DE BOTONES")
        self.panel_rows_box = QWidget()
        self.panel_rows_box.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        self.panel_rows_lay = QVBoxLayout(self.panel_rows_box)
        self.panel_rows_lay.setContentsMargins(0, 0, 0, 0)
        self.panel_rows_lay.setSpacing(6)
        l_ord.addWidget(self.panel_rows_box)

        div_c = QFrame()
        div_c.setObjectName("Divider")
        l_ord.addWidget(div_c)

        self.btn_vis_rotate = QPushButton()
        self.btn_vis_rotate.clicked.connect(lambda: self._toggle_panel_vis("rotate"))
        self._add_row(l_ord, "Botón esquina: Rotar pantalla", self.btn_vis_rotate)

        self.btn_vis_kbd = QPushButton()
        self.btn_vis_kbd.clicked.connect(lambda: self._toggle_panel_vis("keyboard"))
        self._add_row(l_ord, "Botón esquina: Teclado virtual", self.btn_vis_kbd, add_divider=False)
        bl.addWidget(c_ord)

        self.page_bar = make_touch_scroll(bar_box)
        self.main_stack.addWidget(self.page_bar)

        # ---------------- PÁGINA 2: SISTEMA & VIBRACIÓN ----------------
        sys_box = QWidget()
        sys_box.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        sl = QVBoxLayout(sys_box)
        sl.setContentsMargins(0, 0, 0, 0)
        sl.setSpacing(10)

        c_mode, l_mode = self._card("COMPORTAMIENTO DEL SISTEMA")
        seg_row = QHBoxLayout()
        seg_row.setSpacing(6)
        self.btn_mode_btns = QPushButton(tr("Botones"))
        self.btn_mode_btns.setObjectName("SegBtn")
        self.btn_mode_btns.setCheckable(True)
        self.btn_mode_gest = QPushButton(tr("Gestos"))
        self.btn_mode_gest.setObjectName("SegBtn")
        self.btn_mode_gest.setCheckable(True)
        self.mode_grp = QButtonGroup(self)
        self.mode_grp.setExclusive(True)
        self.mode_grp.addButton(self.btn_mode_btns, 0)
        self.mode_grp.addButton(self.btn_mode_gest, 1)
        self.mode_grp.idClicked.connect(self._set_nav_mode)
        seg_row.addWidget(self.btn_mode_btns, 1)
        seg_row.addWidget(self.btn_mode_gest, 1)
        l_mode.addLayout(seg_row)

        self.btn_autohide = QPushButton()
        self.btn_autohide.setObjectName("ActionBtn")
        self.btn_autohide.clicked.connect(self._toggle_autohide)
        self._add_row(l_mode, "Ocultar automáticamente", self.btn_autohide)

        self.btn_kbd = QPushButton()
        self.btn_kbd.setObjectName("ActionBtn")
        self.btn_kbd.clicked.connect(self._toggle_kbd_btn)
        self._add_row(l_mode, "Forzar botón teclado siempre", self.btn_kbd)

        self.btn_android_rot = QPushButton()
        self.btn_android_rot.clicked.connect(self._toggle_android_fixed_bar)
        self._add_row(l_mode, "Barra fija estilo Android (layer-shell)", self.btn_android_rot, add_divider=False)
        sl.addWidget(c_mode)

        c_hap, l_hap = self._card("VIBRACIÓN DEL BOTÓN ATRÁS")
        self.btn_haptic = QPushButton()
        self.btn_haptic.setObjectName("ActionBtn")
        self.btn_haptic.clicked.connect(self.toggle_haptic)
        self._add_row(l_hap, "Respuesta háptica", self.btn_haptic)

        int_row = QHBoxLayout()
        int_row.setSpacing(6)
        self.hap_grp = QButtonGroup(self)
        self.hap_grp.setExclusive(True)
        for label, ms in (("Suave", 12), ("Media", 18), ("Fuerte", 30)):
            b = QPushButton(f"{tr(label)} ({ms}ms)")
            b.setObjectName("SegBtn")
            b.setCheckable(True)
            self.hap_grp.addButton(b, ms)
            int_row.addWidget(b, 1)
        self.hap_grp.idClicked.connect(self._set_haptic_ms)
        l_hap.addLayout(int_row)

        btn_vib_test = QPushButton(tr("Probar vibración ahora"))
        btn_vib_test.setObjectName("PrimaryBtn")
        btn_vib_test.clicked.connect(self.test_vibrate)
        l_hap.addWidget(btn_vib_test)
        sl.addWidget(c_hap)

        self.page_system = make_touch_scroll(sys_box)
        self.main_stack.addWidget(self.page_system)

        # ---------------- PÁGINA 3: ESTADO & PRESETS ----------------
        st_box = QWidget()
        st_box.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        stl = QVBoxLayout(st_box)
        stl.setContentsMargins(0, 0, 0, 0)
        stl.setSpacing(10)

        c_diag, l_diag = self._card("INTEGRACIÓN Y ESTADO EN VIVO")
        self.r_srv = self._add_row(l_diag, "Servicio v60-nav-back")
        self.r_ydo = self._add_row(l_diag, "Socket ydotool")
        self.r_hfd = self._add_row(l_diag, "Vibrador hfd-service")
        self.r_win = self._add_row(l_diag, "Ventana activa (KWin)")
        self.r_act = self._add_row(l_diag, "Regla aplicada", add_divider=False)

        diag_btns = QHBoxLayout()
        diag_btns.setSpacing(6)
        btn_rst_srv = QPushButton(tr("Reiniciar servicio"))
        btn_rst_srv.setObjectName("ActionBtn")
        btn_rst_srv.clicked.connect(self.restart_daemon)
        self.btn_test_delay = QPushButton(tr("Probar Atrás en 3s"))
        self.btn_test_delay.setObjectName("PrimaryBtn")
        self.btn_test_delay.clicked.connect(self.schedule_back_test)
        diag_btns.addWidget(btn_rst_srv, 1)
        diag_btns.addWidget(self.btn_test_delay, 1)
        l_diag.addLayout(diag_btns)
        stl.addWidget(c_diag)

        c_pre, l_pre = self._card("PERFILES Y MANTENIMIENTO")
        btn_rec = QPushButton(tr("Aplicar reglas recomendadas (Steam, Waydroid, Navegadores)"))
        btn_rec.setObjectName("ActionBtn")
        btn_rec.clicked.connect(self.apply_recommended)
        btn_clr = QPushButton(tr("Limpiar todas las reglas personalizadas"))
        btn_clr.setObjectName("ActionBtn")
        btn_clr.clicked.connect(self.clear_rules)
        l_pre.addWidget(btn_rec)
        l_pre.addWidget(btn_clr)
        stl.addWidget(c_pre)

        self.page_status = make_touch_scroll(st_box)
        self.main_stack.addWidget(self.page_status)

        # Barra inferior estilo iOS / Pixel (4 pestañas)
        self.nav_bar = QFrame()
        self.nav_bar.setObjectName("NavBar")
        self.nav_bar.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        nl = QHBoxLayout(self.nav_bar)
        nl.setContentsMargins(8, 6, 8, 8)
        nl.setSpacing(4)
        self.nav_grp = QButtonGroup(self)
        self.nav_grp.setExclusive(True)
        for txt, idx in (("◀\nAtrás", 0), ("⊞\nBarra", 1), ("⚙\nSistema", 2), ("●\nEstado", 3)):
            b = QPushButton(tr(txt))
            b.setObjectName("NavBtn")
            b.setCheckable(True)
            b.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
            if idx == 0:
                b.setChecked(True)
            self.nav_grp.addButton(b, idx)
            nl.addWidget(b, 1)
        self.nav_grp.idClicked.connect(self._switch_tab)
        main_lay.addWidget(self.nav_bar)

    def _switch_tab(self, idx):
        self._close_picker()
        self.main_stack.setCurrentIndex(idx)
        if idx == 1:
            self._refresh_panel_editor()
        elif idx == 2:
            self._refresh_system_controls()
        elif idx == 3:
            self._poll_status()

    def _close_picker(self):
        if self._active_picker is not None:
            self.main_stack.removeWidget(self._active_picker)
            self._active_picker.deleteLater()
            self._active_picker = None
        self.nav_bar.show()

    def _refresh_panel_editor(self):
        panel = self.cfg.setdefault("panel", json.loads(json.dumps(DEFAULT_PANEL)))
        order = panel["order"]
        vis = panel["visible"]

        # Actualizar vista previa
        while self.prev_layout.count():
            it = self.prev_layout.takeAt(0)
            if it.widget():
                it.widget().deleteLater()
        if vis.get("rotate", True):
            self.prev_layout.addWidget(make_label("⟳", "Sub", Qt.AlignmentFlag.AlignLeft), 0)
        self.prev_layout.addStretch(1)
        for bid in order:
            if vis.get(bid, True):
                ico_txt, _nm = PANEL_BUTTONS[bid]
                pill = QLabel(ico_txt)
                pill.setAlignment(Qt.AlignmentFlag.AlignCenter)
                pill.setMinimumWidth(36)
                pill.setStyleSheet("background:#191D26;border:1px solid #2C3A52;border-radius:10px;padding:5px 8px;font-size:13px;font-weight:800;color:#FFFFFF;")
                self.prev_layout.addWidget(pill)
        self.prev_layout.addStretch(1)
        if vis.get("keyboard", True):
            self.prev_layout.addWidget(make_label("⌨", "Sub", Qt.AlignmentFlag.AlignRight), 0)

        # Reconstruir filas interactivas de orden y visibilidad
        while self.panel_rows_lay.count():
            it = self.panel_rows_lay.takeAt(0)
            if it.widget():
                it.widget().deleteLater()

        for idx, bid in enumerate(order):
            ico_txt, name = PANEL_BUTTONS[bid]
            is_on = vis.get(bid, True)

            row_f = QFrame()
            row_f.setObjectName("Tile")
            row_f.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
            rl = QHBoxLayout(row_f)
            rl.setContentsMargins(10, 7, 10, 7)
            rl.setSpacing(6)

            lbl = make_label(f"{ico_txt}  {tr(name)}", "RowTitle")
            rl.addWidget(lbl, 1)

            btn_up = QPushButton("↑")
            btn_up.setObjectName("MiniBtn")
            btn_up.setEnabled(idx > 0)
            btn_up.clicked.connect(lambda _=False, i=idx: self._move_panel_btn(i, -1))

            btn_dn = QPushButton("↓")
            btn_dn.setObjectName("MiniBtn")
            btn_dn.setEnabled(idx < len(order) - 1)
            btn_dn.clicked.connect(lambda _=False, i=idx: self._move_panel_btn(i, 1))

            btn_vis = QPushButton(tr("Visible" if is_on else "Oculto"))
            btn_vis.setObjectName("OnBtn" if is_on else "OffBtn")
            btn_vis.clicked.connect(lambda _=False, b=bid: self._toggle_panel_vis(b))

            rl.addWidget(btn_up)
            rl.addWidget(btn_dn)
            rl.addWidget(btn_vis)
            self.panel_rows_lay.addWidget(row_f)

        for key, btn in (("rotate", self.btn_vis_rotate), ("keyboard", self.btn_vis_kbd)):
            on = vis.get(key, True)
            btn.setText(tr("Visible" if on else "Oculto"))
            btn.setObjectName("OnBtn" if on else "OffBtn")
            btn.style().unpolish(btn)
            btn.style().polish(btn)

    def _move_panel_btn(self, idx, delta):
        order = self.cfg["panel"]["order"]
        ni = idx + delta
        if 0 <= ni < len(order):
            order[idx], order[ni] = order[ni], order[idx]
            self.save_cfg(reload_panel=True)
            self._refresh_panel_editor()

    def _toggle_panel_vis(self, bid):
        vis = self.cfg["panel"]["visible"]
        if bid in PANEL_BUTTONS and vis.get(bid, True):
            active_main = sum(1 for k in PANEL_BUTTONS if vis.get(k, True))
            if active_main <= 1:
                return  # Mantener al menos 1 botón principal
        vis[bid] = not vis.get(bid, True)
        self.save_cfg(reload_panel=True)
        self._refresh_panel_editor()

    def _apply_panel_preset(self, order, show_close):
        self.cfg["panel"]["order"] = list(order)
        vis = self.cfg["panel"]["visible"]
        vis["tasks"] = True
        vis["home"] = True
        vis["back"] = True
        vis["close"] = bool(show_close)
        self.save_cfg(reload_panel=True)
        self._refresh_panel_editor()

    def _poll_status(self):
        try:
            with urllib.request.urlopen(self._nav_req("/status"), timeout=0.45) as resp:
                data = json.loads(resp.read().decode("utf-8"))
            ok = bool(data.get("ok"))
            ydo = bool(data.get("ydotool"))
            hfd = bool(data.get("hfd"))
            wl = data.get("active_wayland") or tr("ninguna")
            act = data.get("resolved_action") or "--"
            rule = data.get("matched_rule") or "global"
            self.pill_daemon.setText(tr("● Activo" if (ok and ydo) else "● Parcial"))
            self.pill_daemon.setObjectName("PillOk" if (ok and ydo) else "PillNo")
            self.pill_daemon.style().unpolish(self.pill_daemon)
            self.pill_daemon.style().polish(self.pill_daemon)
            self.lb_hdr_sub.setText(tr("Ventana: {wl} · Regla: {act}", wl=wl, act=act))
            self.r_srv.setText(tr("En línea (127.0.0.1:18923)"))
            self.r_ydo.setText(tr("Conectado" if ydo else "Sin socket"))
            self.r_hfd.setText(tr("Disponible" if hfd else "No detectado"))
            self.r_win.setText(wl)
            self.r_act.setText(f"{act} ({rule})")
        except Exception:
            self.pill_daemon.setText(tr("● Detenido"))
            self.pill_daemon.setObjectName("PillNo")
            self.pill_daemon.style().unpolish(self.pill_daemon)
            self.pill_daemon.style().polish(self.pill_daemon)
            self.lb_hdr_sub.setText(tr("Daemon v60-nav-back detenido"))
            self.r_srv.setText(tr("Inactivo"))
            self.r_ydo.setText(tr("Conectado" if os.path.exists("/run/ydotool.socket") else "Sin socket"))
            self.r_hfd.setText("--")
            self.r_win.setText("--")
            self.r_act.setText("--")

    def _refresh_system_controls(self):
        nav_on = kread_mobile("General", "navigationPanelEnabled", "true") == "true"
        self.btn_mode_btns.setChecked(nav_on)
        self.btn_mode_gest.setChecked(not nav_on)

        ah = kread_mobile("General", "autoHidePanelsEnabled", "true") == "true"
        self.btn_autohide.setText(tr("Activado" if ah else "Desactivado"))

        kb = kread_mobile("General", "alwaysShowKeyboardToggleOnNavigationPanel", "false") == "true"
        self.btn_kbd.setText(tr("Siempre" if kb else "Automático"))

        android_fixed = bool(self.cfg.setdefault("panel", json.loads(json.dumps(DEFAULT_PANEL))).get("android_fixed_bar", False))
        self.btn_android_rot.setText(tr("Activada (fija)" if android_fixed else "Desactivada"))
        self.btn_android_rot.setObjectName("OnBtn" if android_fixed else "OffBtn")
        self.btn_android_rot.style().unpolish(self.btn_android_rot)
        self.btn_android_rot.style().polish(self.btn_android_rot)

        hap_on = self.cfg.get("haptic", True)
        self.btn_haptic.setText(tr("Activada" if hap_on else "Desactivada"))
        ms = int(self.cfg.get("haptic_ms", 18))
        btn = self.hap_grp.button(ms) or self.hap_grp.button(18)
        if btn:
            btn.setChecked(True)

    def _set_nav_mode(self, idx):
        use_buttons = idx == 0
        kwrite_mobile("General", "navigationPanelEnabled", "true" if use_buttons else "false")
        kwrite_mobile("General", "gesturePanelEnabled", "false" if use_buttons else "true")

    def _toggle_autohide(self):
        cur = kread_mobile("General", "autoHidePanelsEnabled", "true") == "true"
        kwrite_mobile("General", "autoHidePanelsEnabled", "false" if cur else "true")
        self._refresh_system_controls()

    def _toggle_kbd_btn(self):
        cur = kread_mobile("General", "alwaysShowKeyboardToggleOnNavigationPanel", "false") == "true"
        kwrite_mobile("General", "alwaysShowKeyboardToggleOnNavigationPanel", "false" if cur else "true")
        self._refresh_system_controls()

    def _toggle_android_fixed_bar(self):
        panel = self.cfg.setdefault("panel", json.loads(json.dumps(DEFAULT_PANEL)))
        want = not bool(panel.get("android_fixed_bar", False))
        panel["android_fixed_bar"] = want
        self.save_cfg(reload_panel=False)
        if want:
            kwrite_mobile("General", "navigationPanelEnabled", "false")
            kwrite_mobile("General", "gesturePanelEnabled", "false")
            subprocess.run(["systemctl", "--user", "restart", "plasma-plasmashell.service"],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            subprocess.run(["systemctl", "--user", "enable", "--now", "v60-android-navbar.service"],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        else:
            subprocess.run(["systemctl", "--user", "disable", "--now", "v60-android-navbar.service"],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            kwrite_mobile("General", "navigationPanelEnabled", "true")
            subprocess.run(["systemctl", "--user", "restart", "plasma-plasmashell.service"],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self._refresh_system_controls()

    def _set_haptic_ms(self, ms):
        self.cfg["haptic_ms"] = ms
        self.save_cfg()

    def toggle_haptic(self):
        self.cfg["haptic"] = not self.cfg.get("haptic", True)
        self.save_cfg()
        self._refresh_system_controls()

    def test_vibrate(self):
        ms = int(self.cfg.get("haptic_ms", 18))
        try:
            urllib.request.urlopen(self._nav_req(f"/vibrate?ms={ms}"), timeout=0.5)
        except Exception:
            try:
                subprocess.run(["busctl", "call", "com.lomiri.hfd", "/com/lomiri/hfd", "com.lomiri.hfd.Vibrator", "vibrate", "i", str(ms)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=1.0)
            except Exception:
                pass

    def restart_daemon(self):
        try:
            subprocess.run(["systemctl", "--user", "restart", "v60-nav-back.service"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3.0)
        except Exception:
            pass
        QTimer.singleShot(400, self._poll_status)

    def schedule_back_test(self):
        self.btn_test_delay.setEnabled(False)
        self.btn_test_delay.setText(tr("Cambia de app (3s)..."))
        def fire():
            try:
                urllib.request.urlopen(self._nav_req("/back"), timeout=0.5)
            except Exception:
                pass
            self.btn_test_delay.setEnabled(True)
            self.btn_test_delay.setText(tr("Probar Atrás en 3s"))
        QTimer.singleShot(3000, fire)

    def update_global_btn(self):
        g = self.cfg.get("global", "universal")
        short, desc, _ = MODE_INFO.get(g, ("Universal", "", "#0A84FF"))
        self.global_btn.setText(f"{tr(short)}  ·  {tr(desc)}   ▾")

    def toggle_filter(self):
        self.only_custom = not self.only_custom
        self.btn_filter.setText(tr("Mostrar: Con regla" if self.only_custom else "Mostrar: Todas"))
        self.refresh_list()

    def add_manual_rule(self):
        pat, ok = QInputDialog.getText(
            self,
            tr("Nueva regla manual"),
            tr("Escribe el nombre o clase de ventana (ej: steam_app, gamescope, retroarch, waydroid):"),
        )
        if not ok or not pat.strip():
            return
        key = pat.strip().lower()
        manual = set(self.cfg.get("manual_rules", []))
        manual.add(key)
        self.cfg["manual_rules"] = sorted(manual)
        self.open_picker(key, key)

    def apply_recommended(self):
        self.installed = scan_installed_apps()
        self.app_meta = dict(self.installed)
        recs = {
            "steam": "esc",
            "v60-steam": "esc",
            "gamescope": "esc",
            "waydroid": "back",
            "chromium": "alt+left",
            "firefox": "alt+left",
            "dolphin": "alt+left",
        }
        apps = self.cfg.setdefault("apps", {})
        for k, v in recs.items():
            if k in self.app_meta:
                apps[k] = v
        self.save_cfg()
        self.refresh_list()

    def clear_rules(self):
        self.cfg["apps"] = {}
        self.save_cfg()
        self.refresh_list()

    def open_picker_page(self, title, current_mode, allow_global, on_done):
        self._close_picker()
        box = QWidget()
        box.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        lay = QVBoxLayout(box)
        lay.setContentsMargins(0, 0, 0, 0)
        lay.setSpacing(8)

        def finish(val):
            idx = self.nav_grp.checkedId()
            self._close_picker()
            self.main_stack.setCurrentIndex(max(0, idx))
            on_done(val)

        c_pk, l_pk = self._card(tr("ACCIÓN PARA: {title}", title=title.upper()))
        if allow_global:
            bg = QPushButton(tr("Usar acción Global  (Quitar regla propia)"))
            bg.setObjectName("ActionBtn")
            bg.setMinimumHeight(46)
            bg.clicked.connect(lambda: finish("__global__"))
            l_pk.addWidget(bg)

        for key, short, desc, color in MODES:
            act = key == current_mode
            b = QPushButton(f"{'✓  ' if act else ''}{tr(short)}  —  {tr(desc)}")
            b.setMinimumHeight(46)
            b.setStyleSheet(
                f"background: {'#182232' if act else '#191D26'}; border: 2px solid {color if act else '#242A38'};"
                f"border-radius: 13px; padding: 8px 12px; text-align: left; font-size: 13px; font-weight: {'700' if act else '600'}; color: #FFFFFF;"
            )
            b.clicked.connect(lambda _, k=key: finish(k))
            l_pk.addWidget(b)

        lay.addWidget(c_pk)
        picker_page = make_touch_scroll(box)
        self._active_picker = picker_page
        self.nav_bar.hide()
        self.main_stack.addWidget(picker_page)
        self.main_stack.setCurrentWidget(picker_page)

    def pick_global(self):
        def done(sel):
            if sel:
                self.cfg["global"] = sel
                self.save_cfg()
                self.update_global_btn()
        self.open_picker_page(tr("Acción Global del Sistema"), self.cfg.get("global", "universal"), False, done)

    def refresh_list(self):
        while self.cards_layout.count():
            item = self.cards_layout.takeAt(0)
            if item.widget():
                item.widget().deleteLater()

        # Re-escanear dinámicamente las apps realmente instaladas (conservando siempre las reglas manuales)
        self.installed = scan_installed_apps()
        self.app_meta = dict(self.installed)
        rules = self.cfg.get("apps", {})
        manual = set(self.cfg.get("manual_rules", []))
        stale = [k for k in list(rules.keys()) if k not in self.app_meta and k not in manual]
        if stale:
            for k in stale:
                rules.pop(k, None)
            self.save_cfg()

        q = self.search.text().strip().lower()
        shown = set()

        for key, mode in sorted(rules.items()):
            dn, ico = self.app_meta.get(key, (key.title(), key))
            if q and q not in key and q not in dn.lower():
                continue
            short, _, color = MODE_INFO.get(mode, (mode, "", "#0A84FF"))
            self.cards_layout.addWidget(AppCardButton(key, dn, ico, tr(short), color, True, self.open_picker))
            shown.add(key)

        if not self.only_custom:
            for key, (name, ico) in self.installed:
                if key not in shown and (not q or q in name.lower() or q in key):
                    self.cards_layout.addWidget(AppCardButton(key, name, ico, tr("Global"), "#2C3344", False, self.open_picker))

    def open_picker(self, key, name):
        rules = self.cfg.setdefault("apps", {})
        def done(sel):
            if sel:
                if sel == "__global__":
                    rules.pop(key, None)
                else:
                    rules[key] = sel
                self.save_cfg()
                self.refresh_list()
        self.open_picker_page(name, rules.get(key), True, done)

    def changeEvent(self, event):
        if event.type() == QEvent.Type.WindowStateChange:
            minimized = bool(self.windowState() & Qt.WindowState.WindowMinimized)
            if minimized:
                self.status_timer.stop()
            else:
                self.status_timer.start(2000)
        super().changeEvent(event)

    def closeEvent(self, event):
        self.status_timer.stop()
        event.accept()

    def _handle_back(self):
        if self._active_picker is not None:
            idx = max(0, self.nav_grp.checkedId())
            self._close_picker()
            self.main_stack.setCurrentIndex(idx)

    def keyPressEvent(self, event):
        is_back = (
            event.key() in (Qt.Key.Key_Escape, Qt.Key.Key_Back)
            or (event.key() == Qt.Key.Key_Left and bool(event.modifiers() & Qt.KeyboardModifier.AltModifier))
        )
        if is_back and self._active_picker is not None:
            self._handle_back()
            return
        super().keyPressEvent(event)


if __name__ == "__main__":
    if try_raise_existing("v60-nav-config"):
        sys.exit(0)
    app = QApplication(sys.argv)
    install_qt_translator(app)
    app.setQuitOnLastWindowClosed(True)
    w = NavConfigApp()
    bind_single_instance(app, "v60-nav-config", w)
    w.showMaximized()
    sys.exit(app.exec())
