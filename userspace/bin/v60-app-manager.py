#!/usr/bin/env python3
"""Gestor de Apps V60 - Estilo iOS / Google Pixel en tiempo real.
Control de procesos, RAM, caché, datos, permisos Flatpak, respaldo, autostart y botón Atrás integrado.
"""

import glob
import json
import os
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
import v60_phoc_common as phoc
from v60_i18n import bind_single_instance, get_lang, install_qt_translator, tr, try_raise_existing
from PyQt6.QtCore import QEvent, QSize, Qt, QThread, QTimer, pyqtSignal
from PyQt6.QtGui import QGuiApplication, QIcon, QKeySequence, QShortcut
from PyQt6.QtWidgets import (
    QApplication,
    QButtonGroup,
    QFrame,
    QGridLayout,
    QHBoxLayout,
    QLabel,
    QLineEdit,
    QMainWindow,
    QMessageBox,
    QProgressBar,
    QPushButton,
    QScrollArea,
    QScroller,
    QScrollerProperties,
    QSizePolicy,
    QStackedWidget,
    QTextEdit,
    QVBoxLayout,
    QWidget,
)

NAV_CFG_PATH = os.path.expanduser("~/.config/v60-nav-back.json")
BACKUP_DIR = os.path.expanduser("~/Respaldos-Apps")

NAV_MODES = [
    ("global",    tr("Usar Global")),
    ("universal", tr("Universal (Alt+← / Back)")),
    ("esc",       tr("Escape (Juegos / Steam)")),
    ("alt+left",  tr("Alt + ← (Navegadores)")),
    ("back",      tr("XF86Back (Android)")),
    ("backspace", tr("Backspace")),
    ("alt+f4",    tr("Cerrar App (Alt+F4)")),
    ("none",      tr("Bloquear toque")),
]
NAV_LABELS = dict(NAV_MODES)


def ask_yes_no(parent, title, text):
    box = QMessageBox(QMessageBox.Icon.Question, title, text, parent=parent)
    btn_yes = box.addButton(tr("Sí"), QMessageBox.ButtonRole.YesRole)
    box.addButton(tr("No"), QMessageBox.ButtonRole.NoRole)
    box.exec()
    return box.clickedButton() == btn_yes


def show_info(parent, title, text):
    box = QMessageBox(QMessageBox.Icon.Information, title, text, parent=parent)
    box.addButton(tr("Aceptar"), QMessageBox.ButtonRole.AcceptRole)
    box.exec()

SYSTEM_IDS = {
    "sm.puri.phosh", "sm.puri.calls", "sm.puri.chatty", "sm.puri.squeekboard",
    "org.gnome.settings", "org.gnome.nautilus", "org.gnome.console", "org.gnome.terminal",
    "org.mobian.tweaks", "mobi.phosh.phosh", "org.freedesktop.fwupd", "org.kde.konsole",
    "org.kde.qmlkonsole", "org.kde.dolphin", "org.kde.plasma.settings", "org.kde.kinfocenter",
    "org.kde.discover", "org.gnome.software", "org.kde.plasma.dialer", "org.kde.spacebar",
    "org.kde.kclock", "org.kde.kalk", "org.kde.plasma.camera", "org.kde.plasma.keyboard",
    "v60-telemetry", "v60-nav-config", "v60-display-ctl", "v60-camera",
    "v60-mouse", "v60-float-hub", "v60-fsr-hub", "v60-core-engine", "v60-first-boot",
}

PROTECTED_PROCS = {
    "kwin_wayland", "kwin_wayland_wrapper", "plasmashell", "kded6", "systemd", "dbus-daemon",
    "pipewire", "wireplumber", "sddm", "v60-app-manager", "v60-nav-backd",
    "v60-autorotate", "v60-hdmi-dock", "v60-thermal-manager", "iio-sensor-proxy",
    "v60-phoc-fitd", "v60-mouse-close", "mouse_touch.py", "flatpak-portal",
    "flatpak-session", "flatpak-dbus-pr", "xdg-desktop-por", "xdg-document-po",
    "xdg-dbus-proxy", "plasma-keyboard", "maliit-keyboard", "bwrap",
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
QLabel#TileTitle { font-size: 10px; font-weight: 700; color: #8E8E93; }
QLabel#TileVal { font-size: 15px; font-weight: 800; color: #FFFFFF; }

QLineEdit#SearchBox {
    background: #12141A; border: 1px solid #1F2430; border-radius: 14px;
    padding: 10px 14px; font-size: 13px; color: #FFFFFF;
}
QLineEdit#SearchBox:focus { border-color: #0A84FF; }

QTextEdit#LogBox {
    background: #090C12; border: 1px solid #1F2430; border-radius: 14px;
    padding: 8px; font-family: monospace; font-size: 10px; color: #CBD5E1;
}

QPushButton#ActionBtn { background: #191D26; border: 1px solid #2C3344; border-radius: 12px; padding: 7px 10px; font-size: 11px; font-weight: 700; color: #F2F2F7; }
QPushButton#ActionBtn:pressed { background: #232938; }
QPushButton#ActionBtn:disabled { background: #101319; border-color: #1A1F2B; color: #5A6070; }
QPushButton#PrimaryBtn { background: #0A84FF; border: none; border-radius: 12px; padding: 8px 12px; font-size: 12px; font-weight: 700; color: #FFFFFF; }
QPushButton#OkBtn { background: #0B2E1A; border: 1px solid #30D158; border-radius: 12px; padding: 8px 10px; font-size: 12px; font-weight: 700; color: #30D158; }
QPushButton#OkBtn:disabled { background: #091F12; border-color: #1A5C30; color: #248F44; }
QPushButton#WarnBtn { background: #332205; border: 1px solid #FF9F0A; border-radius: 12px; padding: 8px 10px; font-size: 12px; font-weight: 700; color: #FF9F0A; }
QPushButton#DangerBtn { background: #330E0C; border: 1px solid #FF453A; border-radius: 12px; padding: 8px 10px; font-size: 12px; font-weight: 700; color: #FF6961; }
QPushButton#CloseBtn { background: #2D1111; border: 1px solid #FF453A; border-radius: 12px; padding: 5px 10px; font-size: 11px; font-weight: 700; color: #FF6961; }

QPushButton#NavBtn { background: transparent; border: none; border-radius: 14px; padding: 6px 2px; font-size: 10px; font-weight: 700; color: #8E8E93; }
QPushButton#NavBtn:checked { background: #13253D; color: #5AC8FA; }

QProgressBar { background: #222734; border: none; border-radius: 3px; height: 6px; }
QProgressBar::chunk { background: #0A84FF; border-radius: 3px; }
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
    props.setScrollMetric(QScrollerProperties.ScrollMetric.FrameRate, QScrollerProperties.FrameRates.Fps60)
    props.setScrollMetric(QScrollerProperties.ScrollMetric.DragStartDistance, 0.0025)
    props.setScrollMetric(QScrollerProperties.ScrollMetric.MousePressEventDelay, 0.08)
    props.setScrollMetric(QScrollerProperties.ScrollMetric.DecelerationFactor, 0.19)
    props.setScrollMetric(QScrollerProperties.ScrollMetric.MaximumVelocity, 1.6)
    props.setScrollMetric(QScrollerProperties.ScrollMetric.MinimumVelocity, 0.03)
    props.setScrollMetric(QScrollerProperties.ScrollMetric.DragVelocitySmoothingFactor, 0.7)
    props.setScrollMetric(QScrollerProperties.ScrollMetric.AcceleratingFlickSpeedupFactor, 1.8)
    props.setScrollMetric(QScrollerProperties.ScrollMetric.AxisLockThreshold, 0.75)
    props.setScrollMetric(QScrollerProperties.ScrollMetric.OvershootDragResistanceFactor, 0.25)
    props.setScrollMetric(QScrollerProperties.ScrollMetric.OvershootScrollTime, 0.35)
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


def detect_launcher(exec_cmd, base_id):
    low = (exec_cmd + " " + base_id).lower()
    if "steam://rungameid/" in low or base_id.lower().startswith("steam_app_"):
        appid = ""
        for token in low.replace("/", " ").replace("_", " ").split():
            if token.isdigit():
                appid = token
        return "Steam", appid
    if "heroic://" in low:
        return "Heroic", ""
    if "lutris:" in low:
        return "Lutris", ""
    if "bottles" in low and ("-b " in low or "run" in low):
        return "Bottles", ""
    if "waydroid" in base_id.lower() or "waydroid app launch" in low:
        return "Waydroid", ""
    return "", ""


def is_system_app(info):
    aid = info["id"].lower()
    if aid in SYSTEM_IDS:
        return True
    return any(k in aid for k in ("phosh", "squeekboard", "calls", "chatty", "control-center", "settings", "v60-", "plasma-", "kcm_", "kinfocenter"))


def dir_size_mb(paths):
    total = 0
    for p in paths:
        if not p or not os.path.exists(p):
            continue
        if os.path.isfile(p):
            try:
                total += os.path.getsize(p)
            except OSError:
                pass
            continue
        for root, _, files in os.walk(p):
            for f in files:
                try:
                    total += os.path.getsize(os.path.join(root, f))
                except OSError:
                    pass
    return round(total / (1024 * 1024), 1)


def get_live_processes():
    procs = []
    # Mapear procesos dentro de sandbox Flatpak por app_id real (lee /.flatpak-info del cgroup/scope o cmdline)
    for pid_dir in glob.glob("/proc/[0-9]*"):
        try:
            pid = os.path.basename(pid_dir)
            with open(os.path.join(pid_dir, "comm"), "r", encoding="utf-8", errors="ignore") as f:
                comm = f.read().strip().lower()
            with open(os.path.join(pid_dir, "cmdline"), "rb") as f:
                cmd = f.read().replace(b"\x00", b" ").decode("utf-8", errors="ignore").strip().lower()
            rss_kb = 0
            with open(os.path.join(pid_dir, "status"), "r", encoding="utf-8", errors="ignore") as f:
                for line in f:
                    if line.startswith("VmRSS:"):
                        rss_kb = int(line.split()[1])
                        break
            fp_app = ""
            try:
                with open(os.path.join(pid_dir, "cgroup"), "r", encoding="utf-8", errors="ignore") as f:
                    cg = f.read()
                if "app-flatpak-" in cg:
                    seg = cg.split("app-flatpak-", 1)[1].split(".scope", 1)[0]
                    if "-" in seg:
                        fp_app = seg.rsplit("-", 1)[0].replace("\\x2d", "-").lower()
            except Exception:
                pass
            if rss_kb > 0 and (cmd or comm):
                procs.append((pid, comm, cmd or comm, rss_kb / 1024.0, fp_app))
        except Exception:
            pass
    return procs


def get_app_tokens(info):
    aid_low = info["id"].lower()
    tokens = {aid_low}
    last_seg = aid_low.split(".")[-1]
    if last_seg:
        tokens.add(last_seg)
    nm_tok = info["name"].lower().replace(" ", "")
    if nm_tok:
        tokens.add(nm_tok)
    if info.get("bin"):
        tokens.add(info["bin"].lower())
    stop = {
        "org", "com", "net", "kde", "gnome", "app", "run", "sh", "bash", "python", "python3",
        "env", "gtk", "qt", "files", "text", "clock", "flatpak", "sudo", "pkexec",
        "browser", "default", "window", "nuevaventana", "newwindow", "start.sh", "start",
    }
    return {t for t in tokens if len(t) >= 4 and t not in stop}


def calc_app_ram(info, procs):
    total_mb = 0.0
    pids = []
    my_pid = str(os.getpid())
    aid_low = info["id"].lower()
    bin_low = (info.get("bin") or "").lower()
    appid = info.get("appid") or ""
    is_flatpak = info.get("base_kind") == "Flatpak"
    tokens = get_app_tokens(info)
    generic_bins = {
        "python", "python3", "bash", "sh", "dash", "java", "node", "env",
        "flatpak", "perl", "ruby", "sudo", "pkexec", "start.sh",
    }
    for proc in procs:
        pid, comm, cmd, mb = proc[0], proc[1], proc[2], proc[3]
        fp_app = proc[4] if len(proc) > 4 else ""
        if pid == my_pid or comm in PROTECTED_PROCS:
            continue
        if "v60-mouse-close-pill" in cmd or "mouse_touch.py" in cmd:
            continue
        matched = False
        if appid and f"appid={appid}" in cmd:
            matched = True
        elif is_flatpak:
            # Coincidencia exacta por scope Flatpak (evita falsos positivos con flatpak-portal/session-helper!)
            if fp_app == aid_low:
                matched = True
            elif f"--app-id={aid_low}" in cmd or f" {aid_low}" in cmd:
                matched = True
        elif bin_low and len(bin_low) >= 4 and bin_low not in generic_bins:
            if comm == bin_low[:15] or f"/{bin_low} " in cmd or cmd.endswith(f"/{bin_low}") or cmd.startswith(bin_low + " ") or cmd == bin_low:
                matched = True
        elif any(comm == t[:15] or f"/{t} " in cmd or cmd.endswith(f"/{t}") for t in tokens):
            matched = True
        if matched:
            total_mb += mb
            pids.append(pid)
    return round(total_mb, 1), pids


def find_app_paths(info):
    home = os.path.expanduser("~")
    aid = info["id"]
    # Apps gestionadas por otro programa (Steam, Heroic, Lutris, Bottles, Waydroid) no se tocan desde aqui
    if info.get("launcher"):
        return [], []
    if info.get("base_kind") == "Flatpak":
        base = os.path.join(home, ".var/app", aid)
        return [os.path.join(base, "cache")], [os.path.join(base, "config"), os.path.join(base, "data")]
    tokens = get_app_tokens(info)
    caches, datas = set(), set()
    scan_dirs = [
        (os.path.join(home, ".cache"), caches),
        (os.path.join(home, ".cache/KDE"), caches),
        (os.path.join(home, ".config"), datas),
        (os.path.join(home, ".local/share"), datas),
        (os.path.join(home, ".local/share/KDE"), datas),
        (os.path.join(home, ".local/state"), datas),
    ]
    for base_dir, target_set in scan_dirs:
        if not os.path.isdir(base_dir):
            continue
        for entry in os.listdir(base_dir):
            el = entry.lower()
            if el in tokens or any(el.startswith(t + ".") or el.startswith(t + "-") or el == t + "rc" for t in tokens):
                target_set.add(os.path.join(base_dir, entry))
    return sorted(caches), sorted(datas)


def scan_apps():
    apps = {}
    dirs = [
        ("/usr/share/applications", "APT"),
        ("/usr/local/share/applications", "Local"),
        ("/var/lib/flatpak/exports/share/applications", "Flatpak"),
        (os.path.expanduser("~/.local/share/flatpak/exports/share/applications"), "Flatpak"),
        (os.path.expanduser("~/.local/share/applications"), "Local"),
    ]
    lang = get_lang()
    for d, kind in dirs:
        for path in glob.glob(os.path.join(d, "*.desktop")):
            base_id = os.path.splitext(os.path.basename(path))[0]
            if base_id == "v60-app-manager":
                continue
            name, name_loc, icon, exec_cmd, cats, hidden = None, None, "application-x-executable", "", "", False
            try:
                with open(path, "r", encoding="utf-8", errors="ignore") as f:
                    first_line = f.readline()
                    if first_line.strip() == phoc.OVERRIDE_MARKER and base_id in apps:
                        continue
                    in_main = False
                    icon_set = False
                    for line in [first_line] + list(f):
                        s = line.strip()
                        if s.startswith("[") and s.endswith("]"):
                            if s == "[Desktop Entry]":
                                in_main = True
                                continue
                            elif in_main:
                                # Detener al entrar en [Desktop Action ...] para no pisar Name=Brave con "Nueva ventana"!
                                break
                            continue
                        if not in_main:
                            continue
                        if s in ("NoDisplay=true", "Hidden=true"):
                            hidden = True
                            break
                        if s.startswith(f"Name[{lang}]=") and not name_loc:
                            name_loc = s.split("=", 1)[1].strip()
                        elif s.startswith("Name=") and not name:
                            name = s.split("=", 1)[1].strip()
                        elif s.startswith("Icon=") and not icon_set:
                            icon = s.split("=", 1)[1].strip()
                            icon_set = True
                        elif s.startswith("Exec=") and not exec_cmd:
                            exec_cmd = s.split("=", 1)[1].strip()
                        elif s.startswith("Categories=") and not cats:
                            cats = s.split("=", 1)[1].strip()
                name = name_loc or name
                if hidden or not name:
                    continue
                bin_name = ""
                try:
                    parts = shlex.split(exec_cmd)
                except ValueError:
                    parts = exec_cmd.split()
                skip_bins = {"env", "flatpak", "run", "sh", "bash", "sudo", "pkexec", "python", "python3"}
                for part in parts:
                    if part.startswith(("%", "-")) or "=" in part:
                        continue
                    bn = os.path.basename(part).strip("'\"")
                    if bn.lower() in skip_bins:
                        continue
                    bin_name = bn
                    break
                launcher, appid = detect_launcher(exec_cmd, base_id)
                manager_ids = {
                    "steam", "steam-bigpicture", "com.valvesoftware.steam",
                    "v60-steam", "v60-gamemode", "v60-fsr-hub",
                    "heroic", "com.heroicgameslauncher.hgl",
                    "lutris", "net.lutris.lutris",
                    "bottles", "com.usebottles.bottles",
                    "waydroid",
                }
                is_manager = base_id.lower() in manager_ids
                is_game = (not is_manager) and (bool(launcher and launcher != "Waydroid") or ("game" in cats.lower().split(";")))
                eff_kind = tr("Gestionado por {launcher}", launcher=launcher) if launcher else kind
                apps[base_id] = {
                    "id": base_id,
                    "name": name,
                    "icon": icon,
                    "kind": eff_kind,
                    "base_kind": kind,
                    "desktop": path,
                    "exec": exec_cmd,
                    "bin": bin_name,
                    "launcher": launcher,
                    "is_game": is_game,
                    "appid": appid,
                }
            except Exception:
                pass
    return sorted(apps.values(), key=lambda x: x["name"].lower())


def open_in_terminal(shell_cmd):
    if shutil.which("kgx"):
        subprocess.Popen(["kgx", "--", "bash", "-c", shell_cmd], start_new_session=True)
    elif shutil.which("qmlkonsole"):
        # qmlkonsole -e espera un solo comando ejecutable; usar script temporal evita perder argumentos
        fd, tmp_sh = tempfile.mkstemp(prefix="v60-apm-", suffix=".sh")
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(f"#!/usr/bin/env bash\n{shell_cmd}\nrm -f {shlex.quote(tmp_sh)}\n")
        os.chmod(tmp_sh, 0o700)
        subprocess.Popen(["qmlkonsole", "-e", tmp_sh], start_new_session=True)
    elif shutil.which("konsole"):
        subprocess.Popen(["konsole", "-e", "bash", "-c", shell_cmd], start_new_session=True)
    elif shutil.which("x-terminal-emulator"):
        subprocess.Popen(["x-terminal-emulator", "-e", "bash", "-c", shell_cmd], start_new_session=True)
    else:
        subprocess.Popen(["bash", "-c", shell_cmd], start_new_session=True)


class _BackupWorker(QThread):
    finished_res = pyqtSignal(bool, str)

    def __init__(self, out_tgz, targets, parent=None):
        super().__init__(parent)
        self.out_tgz = out_tgz
        self.targets = targets

    def run(self):
        try:
            rel_targets = [os.path.relpath(p, "/") for p in self.targets]
            r = subprocess.run(
                ["tar", "-czf", self.out_tgz, "-C", "/", *rel_targets],
                capture_output=True,
                text=True,
            )
            ok = r.returncode == 0 and os.path.isfile(self.out_tgz) and os.path.getsize(self.out_tgz) > 0
            msg = self.out_tgz if ok else (r.stderr.strip() or f"tar exit {r.returncode}")
            self.finished_res.emit(ok, msg)
        except Exception as e:
            self.finished_res.emit(False, str(e))


class AppDetailView(QWidget):
    def __init__(self, app_info, on_back, parent=None):
        super().__init__(parent)
        self.info = app_info
        self.on_back = on_back
        self.changed = False

        outer = QVBoxLayout(self)
        outer.setContentsMargins(0, 0, 0, 0)
        outer.setSpacing(6)

        # Botón visible "← Volver" (nav_bar se oculta en detalle)
        back_bar = QHBoxLayout()
        back_bar.setContentsMargins(10, 0, 10, 0)
        btn_back = QPushButton(tr("← Volver"))
        btn_back.setObjectName("ActionBtn")
        btn_back.clicked.connect(self.go_back)
        back_bar.addWidget(btn_back, 0)
        back_bar.addStretch(1)
        outer.addLayout(back_bar)

        body = QWidget()
        body.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        layout = QVBoxLayout(body)
        layout.setSpacing(10)
        layout.setContentsMargins(0, 0, 0, 0)

        # Cabecera de la App
        c_head = QFrame()
        c_head.setObjectName("Card")
        c_head.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        hl = QHBoxLayout(c_head)
        hl.setContentsMargins(14, 12, 14, 12)
        hl.setSpacing(12)

        ico_lbl = QLabel()
        ico = QIcon.fromTheme(app_info["icon"])
        if ico.isNull():
            ico = QIcon.fromTheme("application-x-executable")
        ico_lbl.setPixmap(ico.pixmap(QSize(44, 44)))
        hl.addWidget(ico_lbl, 0)

        tbox = QVBoxLayout()
        tbox.setSpacing(2)
        tbox.addWidget(make_label(app_info["name"], "HeroTitle", wrap=True))
        tbox.addWidget(make_label(f"{app_info['kind']} · {app_info['id']}", "Sub", wrap=True))
        self.lb_ram_status = make_label(tr("Inactiva · 0.0 MB"), "RowVal")
        tbox.addWidget(self.lb_ram_status)
        hl.addLayout(tbox, 1)
        layout.addWidget(c_head)

        # Tarjeta Procesos
        c_proc, l_proc = self._card(tr("PROCESOS Y CONTROL"))
        grid_p = QGridLayout()
        grid_p.setSpacing(6)
        btn_open = QPushButton(tr("Abrir app"))
        btn_open.setObjectName("OkBtn")
        btn_open.clicked.connect(self.launch_app)
        btn_close = QPushButton(tr("Cerrar"))
        btn_close.setObjectName("ActionBtn")
        btn_close.clicked.connect(self.graceful_stop)
        btn_stop = QPushButton(tr("Forzar cierre"))
        btn_stop.setObjectName("DangerBtn")
        btn_stop.clicked.connect(self.force_stop)
        self.btn_freeze = QPushButton(tr("Congelar CPU"))
        self.btn_freeze.setObjectName("WarnBtn")
        self.btn_freeze.clicked.connect(self.toggle_freeze)
        grid_p.addWidget(btn_open, 0, 0)
        grid_p.addWidget(btn_close, 0, 1)
        grid_p.addWidget(btn_stop, 1, 0)
        grid_p.addWidget(self.btn_freeze, 1, 1)
        l_proc.addLayout(grid_p)
        layout.addWidget(c_proc)

        # Tarjeta Almacenamiento (delegada si pertenece a Steam/Heroic/Lutris/Bottles/Waydroid)
        self.cache_paths, self.data_paths = find_app_paths(app_info)
        launcher = app_info.get("launcher")
        if launcher:
            c_st, l_st = self._card(tr("GESTIONADA POR {launcher}", launcher=launcher.upper()))
            l_st.addWidget(make_label(
                tr("Esta app es instalada y gestionada por {launcher}, no por el sistema. Puedes abrirla o cerrarla desde aquí, pero su caché, datos, actualizaciones y desinstalación pertenecen a {launcher}.", launcher=launcher),
                "Sub",
                wrap=True,
            ))
            btn_mgr = QPushButton(tr("Gestionar en {launcher}", launcher=launcher))
            btn_mgr.setObjectName("PrimaryBtn")
            btn_mgr.clicked.connect(lambda: self._launch_manager(launcher))
            l_st.addWidget(btn_mgr)
            layout.addWidget(c_st)

            c_int, l_int = self._card(tr("BOTÓN ATRÁS Y REGISTROS"))
            self.btn_nav_rule = QPushButton()
            self.btn_nav_rule.setObjectName("ActionBtn")
            self.btn_nav_rule.clicked.connect(self.cycle_nav_rule)
            self._add_row_widget(l_int, tr("Botón Atrás en esta app"), self.btn_nav_rule, add_divider=True)
            self.refresh_nav_rule_btn()

            self.btn_phoc_rule = QPushButton()
            self.btn_phoc_rule.setObjectName("ActionBtn")
            self.btn_phoc_rule.clicked.connect(self.toggle_phoc_rule)
            self._add_row_widget(l_int, tr("Compactador de ventanas"), self.btn_phoc_rule, add_divider=False)
            self.refresh_phoc_rule_btn()

            self.log_box = QTextEdit()
            self.log_box.setObjectName("LogBox")
            self.log_box.setReadOnly(True)
            self.log_box.setFixedHeight(96)
            self.log_box.hide()
            l_int.addWidget(self.log_box)
            btn_logs = QPushButton(tr("Ver logs"))
            btn_logs.setObjectName("ActionBtn")
            btn_logs.clicked.connect(self.toggle_logs)
            l_int.addWidget(btn_logs)
            layout.addWidget(c_int)
        else:
            c_st, l_st = self._card(tr("ALMACENAMIENTO Y DATOS"))
            self.lb_cache = self._add_row(l_st, tr("Caché"))
            self.lb_data = self._add_row(l_st, tr("Datos de usuario"))
            self.lb_routes = make_label("--", "Sub", wrap=True)
            l_st.addWidget(self.lb_routes)
            self.update_storage_label()

            grid_s = QGridLayout()
            grid_s.setSpacing(6)
            btn_cache = QPushButton(tr("Borrar caché"))
            btn_cache.setObjectName("ActionBtn")
            btn_cache.clicked.connect(self.clear_cache)
            btn_data = QPushButton(tr("Restablecer datos"))
            btn_data.setObjectName("DangerBtn")
            btn_data.clicked.connect(self.clear_data)
            btn_dir = QPushButton(tr("Abrir carpeta"))
            btn_dir.setObjectName("ActionBtn")
            btn_dir.clicked.connect(self.open_data_dir)
            btn_bkp = QPushButton(tr("Respaldar"))
            btn_bkp.setObjectName("OkBtn")
            btn_bkp.clicked.connect(self.backup_app_data)
            self.btn_bkp = btn_bkp
            self._bkp_worker = None
            grid_s.addWidget(btn_cache, 0, 0)
            grid_s.addWidget(btn_data, 0, 1)
            grid_s.addWidget(btn_dir, 1, 0)
            grid_s.addWidget(btn_bkp, 1, 1)
            l_st.addLayout(grid_s)
            layout.addWidget(c_st)

            # Tarjeta Integración con el Sistema
            c_int, l_int = self._card(tr("INTEGRACIÓN CON EL SISTEMA"))
            self.btn_autostart = QPushButton()
            self.btn_autostart.setObjectName("ActionBtn")
            self.btn_autostart.clicked.connect(self.toggle_autostart)
            self._add_row_widget(l_int, tr("Iniciar al encender (Autostart)"), self.btn_autostart)
            self.refresh_autostart_btn()

            self.btn_nav_rule = QPushButton()
            self.btn_nav_rule.setObjectName("ActionBtn")
            self.btn_nav_rule.clicked.connect(self.cycle_nav_rule)
            self._add_row_widget(l_int, tr("Botón Atrás en esta app"), self.btn_nav_rule, add_divider=True)
            self.refresh_nav_rule_btn()

            self.btn_phoc_rule = QPushButton()
            self.btn_phoc_rule.setObjectName("ActionBtn")
            self.btn_phoc_rule.clicked.connect(self.toggle_phoc_rule)
            self._add_row_widget(l_int, tr("Compactador de ventanas"), self.btn_phoc_rule, add_divider=(app_info["base_kind"] == "Flatpak"))
            self.refresh_phoc_rule_btn()

            if app_info["base_kind"] == "Flatpak":
                self.perm_btns = {}
                gp = QGridLayout()
                gp.setSpacing(6)
                for idx, (perm, label) in enumerate([("network", tr("Red")), ("host", tr("Archivos")), ("pulseaudio", tr("Audio")), ("device=all", tr("Dispositivos"))]):
                    b = QPushButton(label)
                    b.setObjectName("ActionBtn")
                    b.clicked.connect(lambda _, p=perm: self.toggle_flatpak_perm(p))
                    self.perm_btns[perm] = b
                    gp.addWidget(b, idx // 2, idx % 2)
                l_int.addLayout(gp)
                self.refresh_flatpak_perms()
            else:
                pkg = self.get_apt_pkg()
                if pkg:
                    self._add_row(l_int, tr("Paquete APT"), add_divider=False).setText(pkg)
            layout.addWidget(c_int)

            # Tarjeta Mantenimiento y Logs
            c_mnt, l_mnt = self._card(tr("LOGS Y MANTENIMIENTO"))
            self.log_box = QTextEdit()
            self.log_box.setObjectName("LogBox")
            self.log_box.setReadOnly(True)
            self.log_box.setFixedHeight(96)
            self.log_box.hide()
            l_mnt.addWidget(self.log_box)

            row_m = QHBoxLayout()
            row_m.setSpacing(6)
            btn_logs = QPushButton(tr("Ver logs"))
            btn_logs.setObjectName("ActionBtn")
            btn_logs.clicked.connect(self.toggle_logs)
            btn_rep = QPushButton(tr("Reparar"))
            btn_rep.setObjectName("ActionBtn")
            btn_rep.clicked.connect(self.repair_app)
            row_m.addWidget(btn_logs, 1)
            row_m.addWidget(btn_rep, 1)

            if is_system_app(app_info):
                btn_un = QPushButton(tr("Protegida"))
                btn_un.setObjectName("ActionBtn")
                btn_un.setEnabled(False)
            else:
                btn_un = QPushButton(tr("Desinstalar"))
                btn_un.setObjectName("DangerBtn")
                btn_un.clicked.connect(self.uninstall_app)
            row_m.addWidget(btn_un, 1)
            l_mnt.addLayout(row_m)
            layout.addWidget(c_mnt)

        outer.addWidget(make_touch_scroll(body))

        self.refresh_live_ram()
        self.timer = QTimer(self)
        self.timer.timeout.connect(self.refresh_live_ram)
        self.timer.start(2000)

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
    def _add_row(lay, title, add_divider=True):
        row = QHBoxLayout()
        lt = make_label(title, "RowTitle")
        lv = make_label("--", "RowVal", Qt.AlignmentFlag.AlignRight)
        row.addWidget(lt, 1)
        row.addWidget(lv, 1)
        lay.addLayout(row)
        if add_divider:
            d = QFrame()
            d.setObjectName("Divider")
            lay.addWidget(d)
        return lv

    @staticmethod
    def _add_row_widget(lay, title, w, add_divider=True):
        row = QHBoxLayout()
        row.addWidget(make_label(title, "RowTitle", wrap=True), 1)
        row.addWidget(w, 0)
        lay.addLayout(row)
        if add_divider:
            d = QFrame()
            d.setObjectName("Divider")
            lay.addWidget(d)

    def _safe_app_pids(self):
        procs = get_live_processes()
        _, pids = calc_app_ram(self.info, procs)
        my_pid = os.getpid()
        safe = []
        for raw_pid in pids:
            try:
                pid = int(raw_pid)
            except Exception:
                continue
            if pid <= 1 or pid == my_pid:
                continue
            try:
                with open(f"/proc/{pid}/comm", "r", encoding="utf-8", errors="ignore") as f:
                    comm = f.read().strip().lower()
                if comm in PROTECTED_PROCS:
                    continue
                safe.append(pid)
            except Exception:
                pass
        return safe

    @staticmethod
    def _is_frozen(pids):
        for pid in pids:
            try:
                with open(f"/proc/{pid}/stat", "r", encoding="utf-8", errors="ignore") as f:
                    st = f.read().split(") ")[1].split()[0]
                if st == "T":
                    return True
            except Exception:
                pass
        return False

    def refresh_live_ram(self):
        ram_mb, pids = calc_app_ram(self.info, get_live_processes())
        safe_pids = [int(p) for p in pids if p.isdigit()]
        frozen = self._is_frozen(safe_pids)
        if ram_mb > 0.5:
            state = tr("Congelada") if frozen else tr("En ejecución")
            col = "#FF9F0A" if frozen else "#30D158"
            self.lb_ram_status.setText(tr("{state} · {ram_mb:.1f} MB ({n} proc)", state=state, ram_mb=ram_mb, n=len(pids)))
            self.lb_ram_status.setStyleSheet(f"font-size:12px;font-weight:700;color:{col};")
        else:
            self.lb_ram_status.setText(tr("Inactiva · 0.0 MB"))
            self.lb_ram_status.setStyleSheet("font-size:12px;font-weight:700;color:#8E8E93;")
        self.btn_freeze.setText(tr("Reanudar CPU") if frozen else tr("Congelar CPU"))

    def toggle_freeze(self):
        pids = self._safe_app_pids()
        if not pids:
            show_info(self, tr("Sin procesos"), tr("No hay procesos seguros en ejecución para esta app."))
            return
        frozen = self._is_frozen(pids)
        sig = signal.SIGCONT if frozen else signal.SIGSTOP
        for pid in pids:
            try:
                os.kill(pid, sig)
            except OSError:
                pass
        self.refresh_live_ram()

    def _autostart_path(self):
        d = os.path.expanduser("~/.config/autostart")
        os.makedirs(d, exist_ok=True)
        return os.path.join(d, f"v60-{self.info['id']}.desktop")

    def refresh_autostart_btn(self):
        on = os.path.exists(self._autostart_path())
        self.btn_autostart.setText(tr("Activado") if on else tr("Desactivado"))
        self.btn_autostart.setObjectName("OkBtn" if on else "ActionBtn")
        self.btn_autostart.style().unpolish(self.btn_autostart)
        self.btn_autostart.style().polish(self.btn_autostart)

    def toggle_autostart(self):
        ap = self._autostart_path()
        if os.path.exists(ap):
            os.remove(ap)
        else:
            src = self.info.get("desktop", "")
            if src and os.path.exists(src):
                shutil.copy2(src, ap)
            else:
                with open(ap, "w", encoding="utf-8") as f:
                    f.write(f"[Desktop Entry]\nType=Application\nName={self.info['name']}\nExec={self.info.get('exec') or self.info['bin']}\n")
        self.refresh_autostart_btn()

    def _nav_key(self):
        return self.info["id"].split(".")[-1].lower()

    def refresh_nav_rule_btn(self):
        cur = "global"
        try:
            with open(NAV_CFG_PATH, "r", encoding="utf-8") as f:
                cfg = json.load(f)
            cur = cfg.get("apps", {}).get(self._nav_key(), "global")
        except Exception:
            pass
        self.btn_nav_rule.setText(NAV_LABELS.get(cur, cur).split(" ")[0])

    def cycle_nav_rule(self):
        try:
            with open(NAV_CFG_PATH, "r", encoding="utf-8") as f:
                cfg = json.load(f)
        except Exception:
            cfg = {"global": "universal", "haptic": True, "apps": {}}
        apps = cfg.setdefault("apps", {})
        nk = self._nav_key()
        cur = apps.get(nk, "global")
        keys = [k for k, _ in NAV_MODES]
        nxt = keys[(keys.index(cur) + 1) % len(keys)] if cur in keys else "esc"
        if nxt == "global":
            apps.pop(nk, None)
        else:
            apps[nk] = nxt
        os.makedirs(os.path.dirname(NAV_CFG_PATH), exist_ok=True)
        with open(NAV_CFG_PATH, "w", encoding="utf-8") as f:
            json.dump(cfg, f, indent=2)
        self.refresh_nav_rule_btn()

    def refresh_phoc_rule_btn(self):
        cfg = phoc.load_cfg()
        on = phoc.is_app_fit_enabled(cfg, self.info["id"])
        self.btn_phoc_rule.setText(tr("Activado") if on else tr("Desactivado"))
        self.btn_phoc_rule.setObjectName("OkBtn" if on else "ActionBtn")
        self.btn_phoc_rule.setEnabled(True)
        self.btn_phoc_rule.style().unpolish(self.btn_phoc_rule)
        self.btn_phoc_rule.style().polish(self.btn_phoc_rule)

    def toggle_phoc_rule(self):
        cfg = phoc.load_cfg()
        cur_on = phoc.is_app_fit_enabled(cfg, self.info["id"])
        phoc.set_app_fit_enabled(cfg, self.info["id"], not cur_on)
        threading.Thread(
            target=lambda: subprocess.run(["/usr/local/bin/v60-phoc-ctl", "sync"], env=phoc.session_env(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL),
            daemon=True,
        ).start()
        self.refresh_phoc_rule_btn()

    def open_data_dir(self):
        targets = [d for d in (self.data_paths + self.cache_paths) if os.path.exists(d)]
        if not targets:
            show_info(self, tr("Sin carpeta"), tr("Esta app aún no tiene carpeta local."))
            return
        subprocess.Popen(["xdg-open", targets[0]], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)

    def toggle_logs(self):
        if self.log_box.isVisible():
            self.log_box.hide()
            return
        keys = {self.info["id"].lower(), self.info["id"].split(".")[-1].lower()}
        if self.info.get("bin") and self.info["bin"].lower() not in ("flatpak", "sudo", "python3", "bash", "sh"):
            keys.add(self.info["bin"].lower())
        keys = {k for k in keys if len(k) >= 3}
        raw = subprocess.run(["journalctl", "--user", "-n", "400", "--no-pager"], capture_output=True, text=True).stdout
        matched = [ln for ln in raw.splitlines() if any(k in ln.lower() for k in keys)][-40:]
        out = "\n".join(matched).strip()
        tok_lbl = self.info["id"]
        self.log_box.setPlainText(out or tr("Sin registros recientes en journalctl --user para '{token}'.", token=tok_lbl))
        self.log_box.show()

    def backup_app_data(self):
        targets = [d for d in self.data_paths if os.path.exists(d)]
        if not targets:
            show_info(self, tr("Sin datos"), tr("No hay carpetas de datos para respaldar."))
            return
        if getattr(self, "_bkp_worker", None) is not None and self._bkp_worker.isRunning():
            return
        os.makedirs(BACKUP_DIR, exist_ok=True)
        out_tgz = os.path.join(BACKUP_DIR, f"{self.info['id']}-{int(time.time())}.tar.gz")
        if hasattr(self, "btn_bkp"):
            self.btn_bkp.setEnabled(False)
            self.btn_bkp.setText(tr("Respaldando..."))
        worker = _BackupWorker(out_tgz, targets, self)
        worker.finished_res.connect(self._on_backup_done)
        self._bkp_worker = worker
        worker.start()

    def _on_backup_done(self, ok, msg):
        if hasattr(self, "btn_bkp"):
            self.btn_bkp.setEnabled(True)
            self.btn_bkp.setText(tr("Respaldar"))
        if ok:
            sz_mb = os.path.getsize(msg) / (1024 * 1024)
            show_info(self, tr("Respaldo creado"), tr("Guardado en:\n{out_tgz}\n({sz:.1f} MB)", out_tgz=msg, sz=sz_mb))
        else:
            show_info(self, tr("Error de respaldo"), msg)

    def go_back(self):
        self.timer.stop()
        self.on_back(self.changed)

    @staticmethod
    def _launch_manager(launcher):
        cmd_map = {
            "Steam": ["v60-steam"] if shutil.which("v60-steam") else (["steam"] if shutil.which("steam") else ["gtk-launch", "v60-steam"]),
            "Waydroid": ["waydroid", "show-full-ui"],
            "Heroic": ["gtk-launch", "heroic"],
            "Lutris": ["gtk-launch", "lutris"],
            "Bottles": ["gtk-launch", "bottles"],
        }
        cmd = cmd_map.get(launcher, ["gtk-launch", launcher.lower()])
        try:
            subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        except OSError:
            pass

    def get_apt_pkg(self):
        if self.info.get("base_kind") != "APT":
            return ""
        try:
            r = subprocess.run(["dpkg", "-S", self.info["desktop"]], capture_output=True, text=True, timeout=5)
            if r.returncode != 0:
                return ""
            return r.stdout.split(":")[0].strip()
        except Exception:
            return ""

    def update_storage_label(self):
        c_mb = dir_size_mb(self.cache_paths)
        d_mb = dir_size_mb(self.data_paths)
        home = os.path.expanduser("~")
        found = [p.replace(home, "~") for p in (self.cache_paths + self.data_paths) if os.path.exists(p)]
        self.lb_cache.setText(f"{c_mb:.1f} MB")
        self.lb_data.setText(f"{d_mb:.1f} MB")
        self.lb_routes.setText(tr("Rutas: ") + (", ".join(found[:3]) if found else tr("ninguna")))

    def launch_app(self):
        desk = self.info.get("desktop", "")
        if shutil.which("kioclient") and desk:
            cmd = ["kioclient", "exec", desk]
        elif shutil.which("gtk-launch"):
            cmd = ["gtk-launch", self.info["id"]]
        elif self.info.get("bin"):
            cmd = [self.info["bin"]]
        else:
            show_info(self, tr("Error"), tr("No se encontró ejecutable para esta app."))
            return
        try:
            subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL, start_new_session=True)
        except OSError as e:
            show_info(self, tr("Error"), str(e))

    def graceful_stop(self):
        for pid in self._safe_app_pids():
            try:
                os.kill(pid, signal.SIGTERM)
            except OSError:
                pass
        QTimer.singleShot(700, self.refresh_live_ram)
        self.changed = True

    def force_stop(self):
        if self.info.get("base_kind") == "Flatpak" and shutil.which("flatpak"):
            subprocess.run(["flatpak", "kill", self.info["id"]], stderr=subprocess.DEVNULL, timeout=5)
        pids = self._safe_app_pids()
        for pid in pids:
            try:
                os.kill(pid, signal.SIGTERM)
            except OSError:
                pass
        if pids:
            time.sleep(0.4)
            for pid in self._safe_app_pids():
                try:
                    os.kill(pid, signal.SIGKILL)
                except OSError:
                    pass
        self.refresh_live_ram()
        self.changed = True

    @staticmethod
    def _wipe_paths(paths):
        removed = 0
        home = os.path.realpath(os.path.expanduser("~"))
        for p in paths:
            if not p or not (os.path.exists(p) or os.path.islink(p)):
                continue
            rp = os.path.realpath(p)
            if rp.startswith(home + os.sep) and rp != home:
                try:
                    if os.path.isfile(rp) or os.path.islink(rp):
                        os.remove(rp)
                    elif os.path.isdir(rp):
                        shutil.rmtree(rp, ignore_errors=True)
                except OSError:
                    pass
            if not (os.path.exists(p) or os.path.islink(p)):
                removed += 1
        return removed

    def clear_cache(self):
        self.force_stop()
        time.sleep(0.25)
        n = self._wipe_paths(self.cache_paths)
        self.update_storage_label()
        self.changed = True
        show_info(self, tr("Caché borrada"), tr("App detenida y {n} carpeta(s) eliminadas.", n=n))

    def clear_data(self):
        if not ask_yes_no(self, tr("Restablecer datos"), tr("Se detendrá {name} y se borrarán sus datos y caché. ¿Continuar?", name=self.info["name"])):
            return
        self.force_stop()
        time.sleep(0.25)
        n = self._wipe_paths(self.cache_paths + self.data_paths)
        if self.info.get("base_kind") == "Flatpak" and shutil.which("flatpak"):
            subprocess.run(["flatpak", "permission-reset", self.info["id"]], stderr=subprocess.DEVNULL, timeout=5)
        elif shutil.which("dconf"):
            parts = [p for p in self.info["id"].split(".") if p]
            if len(parts) >= 3:
                subprocess.run(["dconf", "reset", "-f", "/" + "/".join(parts) + "/"], stderr=subprocess.DEVNULL, timeout=5)
        self.update_storage_label()
        self.changed = True
        show_info(self, tr("Restablecida"), tr("{n} ruta(s) limpiadas.", n=n))

    @staticmethod
    def _parse_flatpak_context(raw: str) -> dict:
        ctx = {"shared": set(), "sockets": set(), "devices": set(), "filesystems": set()}
        in_ctx = False
        for ln in raw.splitlines():
            s = ln.strip()
            if s.startswith("[") and s.endswith("]"):
                in_ctx = (s == "[Context]")
                continue
            if in_ctx and "=" in s:
                k, v = s.split("=", 1)
                k = k.strip()
                if k in ctx:
                    ctx[k] = {x.strip() for x in v.split(";") if x.strip()}
        return ctx

    def _is_flatpak_perm_on(self, ctx: dict, perm: str) -> bool:
        if perm == "network":
            return "network" in ctx["shared"]
        if perm == "host":
            return any(f in ("host", "host:rw", "host:ro") for f in ctx["filesystems"])
        if perm == "pulseaudio":
            return "pulseaudio" in ctx["sockets"]
        if perm == "device=all":
            return "all" in ctx["devices"]
        return False

    def refresh_flatpak_perms(self):
        if not shutil.which("flatpak"):
            return
        cur = subprocess.run(["flatpak", "info", "--show-permissions", self.info["id"]], capture_output=True, text=True, timeout=5).stdout
        ctx = self._parse_flatpak_context(cur)
        for perm, btn in self.perm_btns.items():
            on = self._is_flatpak_perm_on(ctx, perm)
            btn.setObjectName("OkBtn" if on else "ActionBtn")
            btn.style().unpolish(btn)
            btn.style().polish(btn)

    def toggle_flatpak_perm(self, perm):
        if not shutil.which("flatpak"):
            return
        aid = self.info["id"]
        cur = subprocess.run(["flatpak", "info", "--show-permissions", aid], capture_output=True, text=True, timeout=5).stdout
        ctx = self._parse_flatpak_context(cur)
        on = self._is_flatpak_perm_on(ctx, perm)
        if perm == "host":
            flag = "--nofilesystem=host" if on else "--filesystem=host"
        elif perm == "device=all":
            flag = "--nodevice=all" if on else "--device=all"
        elif perm == "pulseaudio":
            flag = "--nosocket=pulseaudio" if on else "--socket=pulseaudio"
        else:
            flag = f"--unshare={perm}" if on else f"--share={perm}"
        subprocess.run(["flatpak", "override", "--user", flag, aid], stderr=subprocess.DEVNULL, timeout=5)
        self.refresh_flatpak_perms()

    def repair_app(self):
        done_msg = tr("Listo. Pulsa Enter...")
        if self.info.get("base_kind") == "Flatpak" and shutil.which("flatpak"):
            open_in_terminal(f"flatpak repair --user; flatpak update -y {shlex.quote(self.info['id'])}; read -p {shlex.quote(done_msg)}")
        elif self.info.get("base_kind") == "APT":
            pkg = self.get_apt_pkg()
            if pkg:
                open_in_terminal(f"pkexec apt install --reinstall -y {shlex.quote(pkg)}; read -p {shlex.quote(done_msg)}")
            else:
                show_info(self, tr("Sin paquete APT"), tr("No se pudo asociar un paquete APT a esta app."))
        else:
            show_info(self, tr("App Local"), tr("Es un lanzador local; usa 'Restablecer datos' si falló."))

    def uninstall_app(self):
        if not ask_yes_no(self, tr("Desinstalar"), tr("¿Desinstalar por completo {name}?", name=self.info["name"])):
            return
        done_msg = tr("Listo. Pulsa Enter...")
        self.force_stop()
        if self.info.get("base_kind") == "Flatpak" and shutil.which("flatpak"):
            open_in_terminal(f"flatpak uninstall -y {shlex.quote(self.info['id'])}; read -p {shlex.quote(done_msg)}")
        elif self.info.get("base_kind") == "APT":
            pkg = self.get_apt_pkg()
            if pkg:
                open_in_terminal(f"pkexec apt purge -y {shlex.quote(pkg)}; read -p {shlex.quote(done_msg)}")
            else:
                show_info(self, tr("Sin paquete APT"), tr("No se encontró paquete APT para desinstalar."))
                return
        elif os.path.exists(self.info["desktop"]):
            try:
                os.remove(self.info["desktop"])
            except PermissionError:
                open_in_terminal(f"pkexec rm -f {shlex.quote(self.info['desktop'])}; read -p {shlex.quote(done_msg)}")
        self.changed = True
        self.go_back()


_ICON_CACHE = {}


def _get_app_pixmap(icon_name: str):
    key = icon_name or "application-x-executable"
    pix = _ICON_CACHE.get(key)
    if pix is None:
        ico = QIcon.fromTheme(key)
        if ico.isNull():
            ico = QIcon.fromTheme("application-x-executable")
        pix = ico.pixmap(QSize(30, 30))
        _ICON_CACHE[key] = pix
    return pix


class AppItemCard(QFrame):
    def __init__(self, info, callback, action_btn=None):
        super().__init__()
        self.info = info
        self._cb = callback
        self._press_pos = None
        self._last_ram_key = None
        self.setMinimumHeight(62)
        self.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        self.setStyleSheet("AppItemCard { background: #12141A; border: 1px solid #1F2430; border-radius: 16px; }")
        row = QHBoxLayout(self)
        row.setContentsMargins(12, 8, 12, 8)
        row.setSpacing(10)

        ico_lbl = QLabel()
        ico_lbl.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        ico_lbl.setPixmap(_get_app_pixmap(info["icon"]))
        row.addWidget(ico_lbl, 0)

        col = QVBoxLayout()
        col.setSpacing(2)
        lbl = make_label(info["name"], "RowTitle", wrap=True)
        lbl.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        sub_txt = tr("Sistema · {kind}", kind=info["kind"]) if is_system_app(info) else info["kind"]
        sub = make_label(sub_txt, "Sub")
        sub.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        col.addWidget(lbl)
        col.addWidget(sub)
        row.addLayout(col, 1)

        if action_btn is not None:
            self.badge = None
            row.addWidget(action_btn, 0)
        else:
            self.badge = QLabel(tr("Inactiva"))
            self.badge.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
            row.addWidget(self.badge, 0)

    def mousePressEvent(self, ev):
        self._press_pos = ev.globalPosition()
        super().mousePressEvent(ev)

    def mouseReleaseEvent(self, ev):
        if self._press_pos is not None:
            dist = (ev.globalPosition() - self._press_pos).manhattanLength()
            self._press_pos = None
            if dist < 16:
                self._cb(self.info)
                return
        super().mouseReleaseEvent(ev)

    def set_ram(self, ram_mb):
        if self.badge is None:
            return
        ram_key = int(ram_mb) if ram_mb > 0.5 else 0
        if ram_key == self._last_ram_key:
            return
        prev_was_none = self._last_ram_key is None
        prev_active = bool(self._last_ram_key)
        self._last_ram_key = ram_key
        if ram_key > 0:
            self.badge.setText(f"{ram_key} MB")
            if prev_was_none or not prev_active:
                self.badge.setStyleSheet("background:#0B2E1A;border:1px solid #30D158;color:#30D158;font-size:11px;font-weight:700;border-radius:9px;padding:4px 9px;")
        else:
            self.badge.setText(tr("Inactiva"))
            if prev_was_none or prev_active:
                self.badge.setStyleSheet("background:#191D26;border:1px solid #242A38;color:#8E8E93;font-size:11px;font-weight:700;border-radius:9px;padding:4px 9px;")


class _PhocToggleWorker(QThread):
    """Apply window-compactor service state off the UI thread."""

    finished_state = pyqtSignal(bool)

    def __init__(self, action: str, parent=None):
        super().__init__(parent)
        self.action = action

    def run(self):
        subprocess.run(
            ["/usr/local/bin/v60-phoc-ctl", self.action],
            env=phoc.session_env(),
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        cfg = phoc.load_cfg()
        self.finished_state.emit(bool(cfg.get("global", False)))


class AppManagerWindow(QMainWindow):
    def __init__(self):
        super().__init__()
        self.setWindowTitle(tr("Gestor de Apps V60"))
        self.setStyleSheet(QSS)
        self.setMinimumSize(280, 360)

        self.apps = scan_apps()
        self.card_widgets = []
        self._phoc_app_btns = []
        self._phoc_cards = []
        self._phoc_built = False
        self.active_tab = "apps"
        self.sort_mode = "name"
        self.detail_view = None
        self._phoc_worker = None
        self._phoc_pending = None

        self._build_ui()
        for seq in (Qt.Key.Key_Back, Qt.Key.Key_Escape, "Alt+Left"):
            QShortcut(QKeySequence(seq), self, activated=self._handle_back)
        self.refresh_list()
        self.update_live_badges()

        self.timer = QTimer(self)
        self.timer.timeout.connect(self.update_live_badges)
        self.timer.start(2000)
        app_inst = QGuiApplication.instance()
        if app_inst:
            app_inst.applicationStateChanged.connect(self._on_app_state_changed)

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
        hdr.setSpacing(6)

        tb = QVBoxLayout()
        tb.setSpacing(1)
        tb.addWidget(make_label(tr("Apps V60"), "HeroTitle"))
        self.lbl_sys_ram = make_label(tr("RAM libre: --"), "Sub")
        tb.addWidget(self.lbl_sys_ram)

        btn_ref = QPushButton("↻")
        btn_ref.setObjectName("ActionBtn")
        btn_ref.clicked.connect(self.reload_all)
        btn_exit = QPushButton(tr("Salir"))
        btn_exit.setObjectName("CloseBtn")
        btn_exit.clicked.connect(self.close)

        hdr.addLayout(tb, 1)
        hdr.addWidget(btn_ref)
        hdr.addWidget(btn_exit)
        main_lay.addWidget(hdr_w)

        self.stack = QStackedWidget()
        self.stack.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Expanding)
        main_lay.addWidget(self.stack, 1)

        # Página principal (lista + mantenimiento)
        self.page_main = QWidget()
        self.page_main.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        pl = QVBoxLayout(self.page_main)
        pl.setContentsMargins(0, 0, 0, 0)
        pl.setSpacing(8)

        # Barra de búsqueda y orden (oculta en pestaña Mantenimiento)
        self.filter_bar = QWidget()
        self.filter_bar.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        fl = QVBoxLayout(self.filter_bar)
        fl.setContentsMargins(10, 0, 10, 0)
        fl.setSpacing(6)
        self.search = QLineEdit()
        self.search.setObjectName("SearchBox")
        self.search.setPlaceholderText(tr("Buscar app, juego o paquete..."))
        self.search.textChanged.connect(self.refresh_list)
        fl.addWidget(self.search)

        srow = QHBoxLayout()
        srow.setSpacing(6)
        self.lbl_count = make_label("--", "Sub")
        self.btn_sort = QPushButton(tr("Orden: A-Z"))
        self.btn_sort.setObjectName("ActionBtn")
        self.btn_sort.clicked.connect(self.cycle_sort)
        srow.addWidget(self.lbl_count, 1)
        srow.addWidget(self.btn_sort)
        fl.addLayout(srow)
        pl.addWidget(self.filter_bar)

        self.cards = QWidget()
        self.cards.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        self.cards_layout = QVBoxLayout(self.cards)
        self.cards_layout.setContentsMargins(0, 0, 0, 0)
        self.cards_layout.setSpacing(8)
        self.list_scroll = make_touch_scroll(self.cards)
        pl.addWidget(self.list_scroll, 1)

        self.stack.addWidget(self.page_main)

        # Página Mantenimiento
        mnt_box = QWidget()
        mnt_box.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        ml = QVBoxLayout(mnt_box)
        ml.setContentsMargins(0, 0, 0, 0)
        ml.setSpacing(10)

        c_ram, l_ram = self._card(tr("MEMORIA DEL SISTEMA"))
        self.lb_mnt_ram = make_label("--", "TileVal")
        self.pb_mnt_ram = QProgressBar()
        self.pb_mnt_ram.setTextVisible(False)
        self.lb_mnt_act = make_label("--", "Sub")
        l_ram.addWidget(self.lb_mnt_ram)
        l_ram.addWidget(self.pb_mnt_ram)
        l_ram.addWidget(self.lb_mnt_act)
        ml.addWidget(c_ram)

        c_cln, l_cln = self._card(tr("LIMPIEZA GLOBAL DE CACHÉS"))
        self.lb_cache_est = make_label(tr("Pulsa para analizar o limpiar cachés reales de usuario."), "Sub", wrap=True)
        l_cln.addWidget(self.lb_cache_est)
        row_c = QHBoxLayout()
        row_c.setSpacing(6)
        btn_scan_c = QPushButton(tr("Calcular cachés"))
        btn_scan_c.setObjectName("ActionBtn")
        btn_scan_c.clicked.connect(self.calc_all_caches)
        btn_clean_c = QPushButton(tr("Limpiar todas"))
        btn_clean_c.setObjectName("PrimaryBtn")
        btn_clean_c.clicked.connect(self.clean_all_caches)
        row_c.addWidget(btn_scan_c, 1)
        row_c.addWidget(btn_clean_c, 1)
        l_cln.addLayout(row_c)
        ml.addWidget(c_cln)

        c_bkp, l_bkp = self._card(tr("RESPALDOS Y ACCESOS"))
        self.lb_bkp_info = make_label(tr("Carpeta: {path}", path=BACKUP_DIR), "Sub", wrap=True)
        btn_open_bkp = QPushButton(tr("Abrir carpeta de respaldos"))
        btn_open_bkp.setObjectName("ActionBtn")
        btn_open_bkp.clicked.connect(self.open_backup_dir)
        l_bkp.addWidget(self.lb_bkp_info)
        l_bkp.addWidget(btn_open_bkp)
        ml.addWidget(c_bkp)

        self.page_maint = make_touch_scroll(mnt_box)
        self.stack.addWidget(self.page_maint)

        # Página Compactador de Ventanas (global y por app: Encendido / Apagado)
        win_box = QWidget()
        win_box.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Preferred)
        wl = QVBoxLayout(win_box)
        wl.setContentsMargins(0, 0, 0, 0)
        wl.setSpacing(10)

        c_ph_g, l_ph_g = self._card(tr("COMPACTADOR DE VENTANAS"))
        row_pg = QHBoxLayout()
        row_pg.setSpacing(8)
        row_pg.addWidget(make_label(tr("Compactador global"), "RowTitle", wrap=True), 1)
        self.btn_phoc_global = QPushButton()
        self.btn_phoc_global.setCheckable(True)
        self.btn_phoc_global.clicked.connect(self._toggle_phoc_global)
        row_pg.addWidget(self.btn_phoc_global, 0)
        l_ph_g.addLayout(row_pg)
        l_ph_g.addWidget(make_label(tr("Adapta el tamaño y encuadre de cada ventana al área útil de la pantalla sin cambiar la escala global."), "Sub", wrap=True))
        wl.addWidget(c_ph_g)

        self.phoc_search = QLineEdit()
        self.phoc_search.setObjectName("SearchBox")
        self.phoc_search.setPlaceholderText(tr("Buscar aplicación..."))
        self.phoc_search.setClearButtonEnabled(True)
        self.phoc_search.textChanged.connect(self._filter_phoc_apps)
        wl.addWidget(self.phoc_search)

        wl.addWidget(make_label(tr("POR APLICACIÓN (ENCENDIDO / APAGADO)"), "Sec"))
        self.phoc_list_lay = QVBoxLayout()
        self.phoc_list_lay.setContentsMargins(0, 0, 0, 0)
        self.phoc_list_lay.setSpacing(8)
        wl.addLayout(self.phoc_list_lay)

        self.page_windows = make_touch_scroll(win_box)
        self.stack.addWidget(self.page_windows)

        # Barra inferior estilo iOS / Pixel
        self.nav_bar = QFrame()
        self.nav_bar.setObjectName("NavBar")
        self.nav_bar.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        nl = QHBoxLayout(self.nav_bar)
        nl.setContentsMargins(8, 6, 8, 8)
        nl.setSpacing(4)
        self.nav_grp = QButtonGroup(self)
        self.nav_grp.setExclusive(True)
        for idx, (key, label) in enumerate((("apps", tr("Apps")), ("games", tr("Juegos")), ("system", tr("Sistema")), ("windows", tr("Ventanas")), ("maint", tr("Limpiar")))):
            ico = ("◈", "★", "⚙", "◫", "✦")[idx]
            b = QPushButton(f"{ico}\n{label}")
            b.setObjectName("NavBtn")
            b.setCheckable(True)
            b.setProperty("tab_key", key)
            b.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
            if idx == 0:
                b.setChecked(True)
            self.nav_grp.addButton(b, idx)
            nl.addWidget(b, 1)
        self.nav_grp.idClicked.connect(self._on_nav)
        main_lay.addWidget(self.nav_bar)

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

    def _on_nav(self, idx):
        self._close_detail_if_open()
        keys = ("apps", "games", "system", "windows", "maint")
        self.active_tab = keys[idx]
        if self.active_tab == "maint":
            self.stack.setCurrentWidget(self.page_maint)
            self.update_live_badges()
        elif self.active_tab == "windows":
            self.stack.setCurrentWidget(self.page_windows)
            self._refresh_windows_tab()
        else:
            self.stack.setCurrentWidget(self.page_main)
            self.refresh_list()

    def _refresh_windows_tab(self):
        cfg = phoc.load_cfg()
        global_on = bool(cfg.get("global", False))
        self.btn_phoc_global.setChecked(global_on)
        self._style_phoc_btn(self.btn_phoc_global, global_on, interactive=True)
        self._rebuild_phoc_apps(cfg)
        if phoc.is_compactor_active(cfg) and not phoc.is_daemon_running():
            self._run_phoc_ctl("sync")

    def _run_phoc_ctl(self, action: str):
        if self._phoc_worker is not None and self._phoc_worker.isRunning():
            self._phoc_pending = action
            return
        self._phoc_pending = None
        worker = _PhocToggleWorker(action, self)
        worker.finished_state.connect(self._on_phoc_global_done)
        self._phoc_worker = worker
        worker.start()

    def _toggle_phoc_global(self, checked):
        target = bool(checked)
        cfg = phoc.set_global_fit(phoc.load_cfg(), target)
        self.btn_phoc_global.setEnabled(False)
        self._style_phoc_btn(self.btn_phoc_global, target, interactive=False)
        self._sync_phoc_cards_ui(cfg)
        self._run_phoc_ctl("on" if target else "off")

    def _on_phoc_global_done(self, global_on):
        if self._phoc_pending:
            nxt = self._phoc_pending
            self._phoc_pending = None
            self._run_phoc_ctl(nxt)
            return
        cfg = phoc.load_cfg()
        actual_global = bool(cfg.get("global", False))
        self.btn_phoc_global.setChecked(actual_global)
        self._style_phoc_btn(self.btn_phoc_global, actual_global, interactive=True)
        self._sync_phoc_cards_ui(cfg)

    @staticmethod
    def _style_phoc_btn(btn, on, interactive=True):
        btn.setText(tr("Activado") if on else tr("Desactivado"))
        btn.setObjectName("OkBtn" if on else "ActionBtn")
        btn.setEnabled(interactive)
        btn.style().unpolish(btn)
        btn.style().polish(btn)
        btn.update()

    def _sync_phoc_cards_ui(self, cfg):
        for aid, btn in list(self._phoc_app_btns):
            on = phoc.is_app_fit_enabled(cfg, aid)
            self._style_phoc_btn(btn, on, interactive=True)

    def _filter_phoc_apps(self):
        q = self.phoc_search.text().strip().lower()
        for info, card, _btn in self._phoc_cards:
            show = not q or q in info["name"].lower() or q in info["id"].lower()
            card.setVisible(show)

    def _rebuild_phoc_apps(self, cfg=None):
        if not isinstance(cfg, dict):
            cfg = phoc.load_cfg()
        if self._phoc_built and self._phoc_cards:
            self._sync_phoc_cards_ui(cfg)
            self._filter_phoc_apps()
            return
        self._phoc_app_btns.clear()
        self._phoc_cards.clear()
        while self.phoc_list_lay.count():
            it = self.phoc_list_lay.takeAt(0)
            if it.widget():
                it.widget().deleteLater()
        for info in sorted(self.apps, key=lambda a: a["name"].lower()):
            on = phoc.is_app_fit_enabled(cfg, info["id"])
            btn = QPushButton()
            self._style_phoc_btn(btn, on, interactive=True)
            btn.clicked.connect(lambda _, aid=info["id"], b=btn: self._toggle_phoc_app(aid, b))
            self._phoc_app_btns.append((info["id"], btn))
            card = AppItemCard(info, self.open_detail, action_btn=btn)
            self._phoc_cards.append((info, card, btn))
            self.phoc_list_lay.addWidget(card)
        self._phoc_built = True
        self._filter_phoc_apps()

    def _toggle_phoc_app(self, app_id, btn=None):
        cfg = phoc.load_cfg()
        new_on = not phoc.is_app_fit_enabled(cfg, app_id)
        cfg = phoc.set_app_fit_enabled(cfg, app_id, new_on)
        self._run_phoc_ctl("sync")
        if btn is not None:
            self._style_phoc_btn(btn, new_on, interactive=True)
        else:
            self._rebuild_phoc_apps(cfg)
        if QApplication.platformName() != "offscreen":
            info = next((a for a in self.apps if a["id"] == app_id), None)
            if info and not info.get("launcher"):
                _, pids = calc_app_ram(info, get_live_processes())
                if pids and ask_yes_no(self, tr("Reiniciar aplicación"), tr("{name} ya está abierta. ¿Reiniciarla ahora para aplicar el ajuste de ventana?", name=info["name"])):
                    for pid in pids:
                        try:
                            os.kill(int(pid), signal.SIGTERM)
                        except OSError:
                            pass
                    desk = info.get("desktop", "")
                    relaunch = ["kioclient", "exec", desk] if (shutil.which("kioclient") and desk) else ["gtk-launch", app_id]
                    QTimer.singleShot(450, lambda cmd=relaunch: subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True))

    def reload_all(self):
        self.apps = scan_apps()
        self._phoc_built = False
        if self.active_tab == "windows":
            self._refresh_windows_tab()
        else:
            self.refresh_list()

    def cycle_sort(self):
        order = [("name", tr("Orden: A-Z")), ("ram", tr("Orden: Mayor RAM")), ("active", tr("Orden: Activas"))]
        idx = next((i for i, (k, _) in enumerate(order) if k == self.sort_mode), 0)
        self.sort_mode, label = order[(idx + 1) % len(order)]
        self.btn_sort.setText(label)
        self.refresh_list()

    def refresh_list(self):
        while self.cards_layout.count():
            it = self.cards_layout.takeAt(0)
            if it.widget():
                it.widget().deleteLater()
        self.card_widgets.clear()

        q = self.search.text().strip().lower()
        procs = get_live_processes()
        items = list(self.apps)
        if self.sort_mode in ("ram", "active"):
            ram_map = {a["id"]: calc_app_ram(a, procs)[0] for a in items}
            if self.sort_mode == "ram":
                items.sort(key=lambda a: (-ram_map.get(a["id"], 0), a["name"].lower()))
            else:
                items.sort(key=lambda a: (0 if ram_map.get(a["id"], 0) > 0 else 1, a["name"].lower()))

        shown = 0
        for info in items:
            if not q:
                if self.active_tab == "apps" and (info.get("is_game") or is_system_app(info)):
                    continue
                if self.active_tab == "games" and not info.get("is_game"):
                    continue
                if self.active_tab == "system" and not is_system_app(info):
                    continue
            if q and q not in info["name"].lower() and q not in info["id"].lower():
                continue
            card = AppItemCard(info, self.open_detail)
            self.cards_layout.addWidget(card)
            self.card_widgets.append(card)
            shown += 1

        self.lbl_count.setText(tr("{shown} aplicaciones", shown=shown))
        self.update_live_badges(procs)

    def update_live_badges(self, procs=None):
        try:
            with open("/proc/meminfo", "r", encoding="utf-8") as f:
                lines = {l.split(":")[0]: int(l.split()[1]) for l in f if ":" in l}
            avail_gb = lines.get("MemAvailable", 0) / (1024 * 1024)
            tot_gb = max(0.1, lines.get("MemTotal", 1) / (1024 * 1024))
            used_gb = max(0.0, tot_gb - avail_gb)
            pct = int(used_gb * 100 / tot_gb)
            self.lbl_sys_ram.setText(tr("RAM libre: {avail_gb:.1f} / {tot_gb:.1f} GB", avail_gb=avail_gb, tot_gb=tot_gb))
            self.lb_mnt_ram.setText(tr("Usada {used_gb:.1f} / {tot_gb:.1f} GB ({pct}%)", used_gb=used_gb, tot_gb=tot_gb, pct=pct))
            self.pb_mnt_ram.setValue(pct)
        except Exception:
            pass

        if self.detail_view is not None:
            return
        if procs is None:
            if self.active_tab == "windows":
                return
            for sc in (self.list_scroll, self.page_maint, self.page_windows):
                if QScroller.scroller(sc.viewport()).state() != QScroller.State.Inactive:
                    return
            procs = get_live_processes()
        active_cnt = 0
        for card in self.card_widgets:
            ram_mb, _ = calc_app_ram(card.info, procs)
            card.set_ram(ram_mb)
            if ram_mb > 0.5:
                active_cnt += 1
        self.lb_mnt_act.setText(tr("Procesos detectados: {procs} · Apps activas en vista: {active}", procs=len(procs), active=active_cnt))

    def _collect_cache_dirs(self):
        dirs = set()
        home = os.path.realpath(os.path.expanduser("~"))
        for info in self.apps:
            cpaths, _ = find_app_paths(info)
            for p in cpaths:
                rp = os.path.realpath(p)
                if rp.startswith(home + os.sep) and rp != home and os.path.exists(rp):
                    dirs.add(rp)
        return sorted(dirs)

    def calc_all_caches(self):
        dirs = self._collect_cache_dirs()
        mb = dir_size_mb(dirs)
        self.lb_cache_est.setText(tr("Detectadas {n} carpetas de caché ({mb:.1f} MB).", n=len(dirs), mb=mb))

    def clean_all_caches(self):
        dirs = self._collect_cache_dirs()
        mb = dir_size_mb(dirs)
        if not dirs:
            show_info(self, tr("Sin caché"), tr("No hay carpetas de caché para limpiar."))
            return
        if not ask_yes_no(
            self, tr("Limpiar cachés"),
            tr("Se vaciarán {n} carpetas de caché ({mb:.1f} MB). ¿Continuar?", n=len(dirs), mb=mb),
        ):
            return
        AppDetailView._wipe_paths(dirs)
        self.lb_cache_est.setText(tr("Limpieza completada: {mb:.1f} MB liberados.", mb=mb))
        show_info(self, tr("Limpieza completada"), tr("Espacio liberado: {mb:.1f} MB", mb=mb))

    def open_backup_dir(self):
        os.makedirs(BACKUP_DIR, exist_ok=True)
        subprocess.Popen(["xdg-open", BACKUP_DIR], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)

    def _close_detail_if_open(self):
        if self.detail_view is not None:
            self.detail_view.timer.stop()
            self.stack.removeWidget(self.detail_view)
            self.detail_view.deleteLater()
            self.detail_view = None
            self.nav_bar.show()

    def open_detail(self, info):
        self._close_detail_if_open()
        self.detail_view = AppDetailView(info, self.close_detail, self)
        self.nav_bar.hide()
        self.stack.addWidget(self.detail_view)
        self.stack.setCurrentWidget(self.detail_view)

    def close_detail(self, changed):
        self._close_detail_if_open()
        if self.active_tab == "maint":
            self.stack.setCurrentWidget(self.page_maint)
        elif self.active_tab == "windows":
            self.stack.setCurrentWidget(self.page_windows)
            self._refresh_windows_tab()
        else:
            self.stack.setCurrentWidget(self.page_main)
        if changed:
            self.reload_all()
        else:
            self.update_live_badges()

    def _on_app_state_changed(self, state):
        active = state == Qt.ApplicationState.ApplicationActive
        if not active:
            self.timer.stop()
            if self.detail_view:
                self.detail_view.timer.stop()
        else:
            self.timer.start(2000)
            if self.detail_view:
                self.detail_view.timer.start(2000)
            self.update_live_badges()

    def changeEvent(self, event):
        if event.type() == QEvent.Type.WindowStateChange:
            minimized = bool(self.windowState() & Qt.WindowState.WindowMinimized)
            if minimized:
                self.timer.stop()
                if self.detail_view:
                    self.detail_view.timer.stop()
            else:
                self.timer.start(2000)
                if self.detail_view:
                    self.detail_view.timer.start(2000)
        super().changeEvent(event)

    def closeEvent(self, event):
        self.timer.stop()
        if self.detail_view:
            self.detail_view.timer.stop()
        if self._phoc_worker is not None and self._phoc_worker.isRunning():
            self._phoc_worker.wait(1500)
        event.accept()

    def _handle_back(self):
        if self.detail_view is not None:
            self.detail_view.go_back()

    def keyPressEvent(self, event):
        if self.detail_view is not None and (
            event.key() in (Qt.Key.Key_Escape, Qt.Key.Key_Back)
            or (event.key() == Qt.Key.Key_Left and bool(event.modifiers() & Qt.KeyboardModifier.AltModifier))
        ):
            self._handle_back()
            return
        super().keyPressEvent(event)


if __name__ == "__main__":
    if try_raise_existing("v60-app-manager"):
        sys.exit(0)
    app = QApplication(sys.argv)
    install_qt_translator(app)
    app.setQuitOnLastWindowClosed(True)
    w = AppManagerWindow()
    bind_single_instance(app, "v60-app-manager", w)
    w.showMaximized()
    sys.exit(app.exec())
