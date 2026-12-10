#!/usr/bin/env python3
import sys, os, json, glob
from PyQt6.QtWidgets import (
    QApplication, QWidget, QVBoxLayout, QHBoxLayout, QLabel,
    QPushButton, QLineEdit, QDialog, QScrollArea, QFrame, QScroller
)
from PyQt6.QtCore import Qt, QSize
from PyQt6.QtGui import QIcon

CONFIG_PATH = os.path.expanduser("~/.config/v60-nav-back.json")

MODES = [
    ("universal", "Universal",  "Alt + ←  y  XF86Back", "#2980b9"),
    ("esc",       "Escape",     "Steam, juegos y menús", "#8e44ad"),
    ("alt+left",  "Alt + ←",    "Navegadores y carpetas", "#16a085"),
    ("back",      "XF86Back",   "Waydroid y apps Android", "#d35400"),
    ("backspace", "Backspace",  "Retroceso de texto/menú", "#c0392b"),
]
MODE_INFO = {k: (short, desc, color) for k, short, desc, color in MODES}

APP_CSS = """
QWidget { background-color: #111317; color: #eff0f1; font-family: sans-serif; }
QLabel#HeaderTitle { font-size: 22px; font-weight: bold; color: #ffffff; }
QLabel#SectionLabel { font-size: 11px; font-weight: bold; color: #8c939d; letter-spacing: 1px; margin-top: 4px; }
QPushButton#GlobalCard {
    background-color: #1c2026; border: 1px solid #2e3440; border-radius: 14px;
    padding: 14px 16px; text-align: left; font-size: 15px; font-weight: bold; color: #ffffff;
}
QLineEdit#SearchBox {
    background-color: #1c2026; border: 1px solid #2e3440; border-radius: 14px;
    padding: 11px 16px; font-size: 15px; color: #ffffff;
}
QScrollArea { border: none; background: transparent; }
QFrame#AppCard {
    background-color: #191d23; border: 1px solid #262b34; border-radius: 14px;
}
"""

def scan_installed_apps():
    apps = {}
    for d in ["/usr/share/applications", os.path.expanduser("~/.local/share/applications")]:
        for path in glob.glob(os.path.join(d, "*.desktop")):
            name, icon, hidden = None, "application-x-executable", False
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
                if not hidden and name:
                    apps[key.split(".")[-1]] = (name, icon)
            except Exception:
                pass
    return sorted(apps.items(), key=lambda x: x[1][0].lower())

class KeyPickerDialog(QDialog):
    def __init__(self, app_name, current_mode, allow_global=True, parent=None):
        super().__init__(parent)
        self.setWindowTitle(app_name)
        self.setStyleSheet(APP_CSS)
        self.selected = None
        layout = QVBoxLayout(self)
        layout.setSpacing(10)
        layout.setContentsMargins(16, 16, 16, 16)
        title = QLabel(app_name)
        title.setWordWrap(True)
        title.setStyleSheet("font-size: 18px; font-weight: bold; color: #fff;")
        layout.addWidget(title)
        if allow_global:
            btn_g = QPushButton("Usar acción Global  (Sin regla propia)")
            btn_g.setMinimumHeight(48)
            btn_g.setStyleSheet("background-color: #232730; border: 1px solid #3a404c; border-radius: 12px; padding: 10px 14px; text-align: left; font-size: 14px;")
            btn_g.clicked.connect(lambda: self.pick("__global__"))
            layout.addWidget(btn_g)
        for key, short, desc, color in MODES:
            act = (key == current_mode)
            btn = QPushButton(f"{'✓  ' if act else ''}{short}  —  {desc}")
            btn.setMinimumHeight(50)
            btn.setStyleSheet(f"background-color: {'#252c38' if act else '#1c2026'}; border: 2px solid {color if act else '#2e333d'}; border-radius: 12px; padding: 10px 14px; text-align: left; font-size: 14px; font-weight: {'bold' if act else 'normal'};")
            btn.clicked.connect(lambda _, k=key: self.pick(k))
            layout.addWidget(btn)
        btn_c = QPushButton("Cancelar")
        btn_c.setMinimumHeight(44)
        btn_c.setStyleSheet("background-color: transparent; border: 1px solid #31363f; border-radius: 12px; color: #9aa0a6; font-size: 14px;")
        btn_c.clicked.connect(self.reject)
        layout.addWidget(btn_c)

    def pick(self, val):
        self.selected = val
        self.accept()

class AppCardButton(QPushButton):
    def __init__(self, key, title, icon_name, badge_text, badge_color, is_custom, callback):
        super().__init__()
        self.setCursor(Qt.CursorShape.PointingHandCursor)
        self.setMinimumHeight(60)
        self.setStyleSheet(f"""
            QPushButton {{
                background-color: {'#1e232b' if is_custom else '#181b21'};
                border: 1px solid {'#363e4d' if is_custom else '#242830'};
                border-radius: 14px;
                padding: 8px 12px;
            }}
            QPushButton:pressed {{ background-color: #262c36; }}
        """)
        row = QHBoxLayout(self)
        row.setContentsMargins(10, 8, 12, 8)
        row.setSpacing(12)

        ico_lbl = QLabel()
        ico_lbl.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        ico_lbl.setStyleSheet("background: transparent; border: none;")
        ico = QIcon.fromTheme(icon_name)
        if ico.isNull():
            ico = QIcon.fromTheme("application-x-executable")
        ico_lbl.setPixmap(ico.pixmap(QSize(28, 28)))
        row.addWidget(ico_lbl, 0)

        lbl = QLabel(title)
        lbl.setWordWrap(True)
        lbl.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        lbl.setStyleSheet(f"background: transparent; border: none; font-size: 15px; font-weight: {'bold' if is_custom else 'normal'}; color: {'#ffffff' if is_custom else '#cfd4dc'};")
        row.addWidget(lbl, 1)

        badge = QLabel(badge_text)
        badge.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        badge.setStyleSheet(f"background-color: {badge_color}; border: none; color: #fff; font-size: 12px; font-weight: bold; border-radius: 9px; padding: 5px 11px;")
        row.addWidget(badge, 0)

        self.clicked.connect(lambda: callback(key, title))

class NavConfigApp(QWidget):
    def __init__(self):
        super().__init__()
        self.setWindowTitle("Botón Atrás V60")
        self.setStyleSheet(APP_CSS)
        self.cfg = json.load(open(CONFIG_PATH)) if os.path.exists(CONFIG_PATH) else {"global": "universal", "apps": {"steam": "esc"}}
        self.installed = scan_installed_apps()
        self.app_meta = dict(self.installed)

        layout = QVBoxLayout(self)
        layout.setSpacing(10)
        layout.setContentsMargins(14, 14, 14, 14)

        h = QLabel("Botón Atrás V60")
        h.setObjectName("HeaderTitle")
        layout.addWidget(h)

        lg = QLabel("ACCIÓN GLOBAL DEL SISTEMA")
        lg.setObjectName("SectionLabel")
        layout.addWidget(lg)

        self.global_btn = QPushButton()
        self.global_btn.setObjectName("GlobalCard")
        self.global_btn.setMinimumHeight(54)
        self.global_btn.clicked.connect(self.pick_global)
        layout.addWidget(self.global_btn)
        self.update_global_btn()

        la = QLabel("REGLAS POR APLICACIÓN")
        la.setObjectName("SectionLabel")
        layout.addWidget(la)

        self.search = QLineEdit()
        self.search.setObjectName("SearchBox")
        self.search.setPlaceholderText("Buscar app o juego...")
        self.search.setMinimumHeight(46)
        self.search.textChanged.connect(self.refresh_list)
        layout.addWidget(self.search)

        self.scroll = QScrollArea()
        self.scroll.setWidgetResizable(True)
        self.scroll.setHorizontalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
        self.scroll.setVerticalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
        QScroller.grabGesture(self.scroll.viewport(), QScroller.ScrollerGestureType.LeftMouseButtonGesture)

        self.cards_container = QWidget()
        self.cards_layout = QVBoxLayout(self.cards_container)
        self.cards_layout.setSpacing(8)
        self.cards_layout.setContentsMargins(0, 2, 0, 12)
        self.cards_layout.addStretch(1)
        self.scroll.setWidget(self.cards_container)
        layout.addWidget(self.scroll, 1)

        self.refresh_list()

    def save_cfg(self):
        json.dump(self.cfg, open(CONFIG_PATH, "w"), indent=2)

    def update_global_btn(self):
        g = self.cfg.get("global", "universal")
        short, desc, _ = MODE_INFO.get(g, ("Universal", "", "#2980b9"))
        self.global_btn.setText(f"{short}  ({desc})   ▾")

    def pick_global(self):
        dlg = KeyPickerDialog("Acción Global del Sistema", self.cfg.get("global", "universal"), False, self)
        if dlg.exec() and dlg.selected:
            self.cfg["global"] = dlg.selected
            self.save_cfg()
            self.update_global_btn()

    def refresh_list(self):
        while self.cards_layout.count() > 1:
            item = self.cards_layout.takeAt(0)
            if item.widget():
                item.widget().deleteLater()

        q = self.search.text().strip().lower()
        rules = self.cfg.get("apps", {})
        shown = set()

        for key, mode in sorted(rules.items()):
            dn, ico = self.app_meta.get(key, (key.title(), key))
            if q and q not in key and q not in dn.lower():
                continue
            short, _, color = MODE_INFO.get(mode, (mode, "", "#3daee9"))
            card = AppCardButton(key, dn, ico, short, color, True, self.open_picker)
            self.cards_layout.insertWidget(self.cards_layout.count() - 1, card)
            shown.add(key)

        for key, (name, ico) in self.installed:
            if key not in shown and (not q or q in name.lower() or q in key):
                card = AppCardButton(key, name, ico, "Global", "#2b303b", False, self.open_picker)
                self.cards_layout.insertWidget(self.cards_layout.count() - 1, card)

    def open_picker(self, key, name):
        rules = self.cfg.setdefault("apps", {})
        dlg = KeyPickerDialog(name, rules.get(key), True, self)
        if dlg.exec() and dlg.selected:
            if dlg.selected == "__global__":
                rules.pop(key, None)
            else:
                rules[key] = dlg.selected
            self.save_cfg()
            self.refresh_list()

if __name__ == "__main__":
    app = QApplication(sys.argv)
    w = NavConfigApp()
    w.show()
    sys.exit(app.exec())
