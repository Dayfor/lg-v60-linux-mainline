#!/usr/bin/env python3
import sys, os, glob, shutil, subprocess
from PyQt6.QtWidgets import (
    QApplication, QWidget, QVBoxLayout, QHBoxLayout, QLabel,
    QPushButton, QLineEdit, QDialog, QScrollArea, QScroller, QMessageBox, QSizePolicy
)
from PyQt6.QtCore import Qt, QSize, QTimer
from PyQt6.QtGui import QIcon

APP_CSS = """
QWidget { background-color: #111317; color: #eff0f1; font-family: sans-serif; }
QLabel#HeaderTitle { font-size: 22px; font-weight: bold; color: #ffffff; }
QLabel#SectionLabel { font-size: 11px; font-weight: bold; color: #8c939d; margin-top: 6px; }
QLineEdit#SearchBox {
    background-color: #1c2026; border: 1px solid #2e3440; border-radius: 14px;
    padding: 11px 16px; font-size: 15px; color: #ffffff;
}
QScrollArea { border: none; background: transparent; }
"""

SYSTEM_IDS = {
    "sm.puri.phosh", "sm.puri.calls", "sm.puri.chatty", "sm.puri.squeekboard",
    "org.gnome.settings", "org.gnome.nautilus", "org.gnome.console", "org.gnome.terminal",
    "org.mobian.tweaks", "mobi.phosh.phosh", "org.freedesktop.fwupd"
}

def detect_launcher(exec_cmd, base_id):
    low = (exec_cmd + " " + base_id).lower()
    if "steam://rungameid/" in low or base_id.startswith("steam_app_"):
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
    return "", ""

def is_system_app(info):
    aid = info["id"].lower()
    if aid in SYSTEM_IDS or any(k in aid for k in ("phosh", "squeekboard", "calls", "chatty", "control-center", "settings", "v60-")):
        return True
    return False

def dir_size_mb(paths):
    total = 0
    for p in paths:
        if not p or not os.path.exists(p):
            continue
        if os.path.isfile(p):
            try: total += os.path.getsize(p)
            except Exception: pass
            continue
        for root, _, files in os.walk(p):
            for f in files:
                try: total += os.path.getsize(os.path.join(root, f))
                except Exception: pass
    return round(total / (1024 * 1024), 1)

def get_live_processes():
    procs = []
    for pid_dir in glob.glob("/proc/[0-9]*"):
        try:
            pid = os.path.basename(pid_dir)
            with open(os.path.join(pid_dir, "cmdline"), "rb") as f:
                cmd = f.read().replace(b"\x00", b" ").decode("utf-8", errors="ignore").strip().lower()
            if not cmd:
                with open(os.path.join(pid_dir, "comm"), "r", encoding="utf-8", errors="ignore") as f:
                    cmd = f.read().strip().lower()
            rss_kb = 0
            with open(os.path.join(pid_dir, "status"), "r", encoding="utf-8", errors="ignore") as f:
                for line in f:
                    if line.startswith("VmRSS:"):
                        rss_kb = int(line.split()[1])
                        break
            if rss_kb > 0 and cmd:
                procs.append((pid, cmd, rss_kb / 1024.0))
        except Exception:
            pass
    return procs

def get_app_tokens(info):
    tokens = {info["id"].lower(), info["id"].split(".")[-1].lower(), info["name"].lower().replace(" ", "")}
    if info["bin"]:
        tokens.add(info["bin"].lower())
    stop = {"org", "com", "net", "kde", "gnome", "app", "run", "sh", "bash", "python3", "env", "gtk", "qt"}
    return {t for t in tokens if len(t) >= 3 and t not in stop}

def calc_app_ram(info, procs):
    tokens = get_app_tokens(info)
    total_mb = 0.0
    pids = []
    for pid, cmd, mb in procs:
        if any(t in cmd for t in tokens):
            total_mb += mb
            pids.append(pid)
    return round(total_mb, 1), pids

def find_app_paths(info):
    home = os.path.expanduser("~")
    aid = info["id"]
    if info.get("launcher") == "Steam":
        appid = info.get("appid", "")
        steam_root = os.path.join(home, ".local/share/Steam/steamapps")
        if not os.path.isdir(steam_root):
            steam_root = os.path.join(home, ".steam/debian-installation/steamapps")
        if appid and os.path.isdir(steam_root):
            return [os.path.join(steam_root, "shadercache", appid)], [os.path.join(steam_root, "compatdata", appid)]
        return [], []
    if info.get("launcher"):
        return [], []
    if info["kind"] == "Flatpak":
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
            if any(t in entry.lower() for t in tokens):
                target_set.add(os.path.join(base_dir, entry))
    return sorted(caches), sorted(datas)

def scan_apps():
    apps = {}
    dirs = [
        ("/usr/share/applications", "APT"),
        ("/var/lib/flatpak/exports/share/applications", "Flatpak"),
        (os.path.expanduser("~/.local/share/flatpak/exports/share/applications"), "Flatpak"),
        (os.path.expanduser("~/.local/share/applications"), "Local"),
    ]
    for d, kind in dirs:
        for path in glob.glob(os.path.join(d, "*.desktop")):
            base_id = os.path.splitext(os.path.basename(path))[0]
            if base_id in ("v60-nav-config", "v60-app-manager"):
                continue
            name, icon, exec_cmd, hidden = None, "application-x-executable", "", False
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
                        elif line.startswith("Exec=") and not exec_cmd:
                            exec_cmd = line.split("=", 1)[1].strip()
                if hidden or not name:
                    continue
                bin_name = ""
                for part in exec_cmd.split():
                    if not part.startswith(("%", "-")) and "=" not in part and part not in ("env", "flatpak", "run"):
                        bin_name = os.path.basename(part).strip('"')
                        break
                launcher, appid = detect_launcher(exec_cmd, base_id)
                eff_kind = f"Juego ({launcher})" if launcher else kind
                apps[base_id] = {"id": base_id, "name": name, "icon": icon, "kind": eff_kind, "desktop": path, "bin": bin_name, "launcher": launcher, "appid": appid}
            except Exception:
                pass
    return sorted(apps.values(), key=lambda x: x["name"].lower())

class AppDetailDialog(QDialog):
    def __init__(self, app_info, parent=None):
        super().__init__(parent)
        self.info = app_info
        self.changed = False
        self.setWindowTitle(app_info["name"])
        self.setStyleSheet(APP_CSS)

        outer = QVBoxLayout(self)
        outer.setContentsMargins(0, 0, 0, 0)
        scroll = QScrollArea()
        scroll.setWidgetResizable(True)
        scroll.setHorizontalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
        scroll.setVerticalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
        QScroller.grabGesture(scroll.viewport(), QScroller.ScrollerGestureType.LeftMouseButtonGesture)

        body = QWidget()
        layout = QVBoxLayout(body)
        layout.setSpacing(10)
        layout.setContentsMargins(16, 16, 16, 20)

        top = QHBoxLayout()
        ico_lbl = QLabel()
        ico = QIcon.fromTheme(app_info["icon"])
        if ico.isNull():
            ico = QIcon.fromTheme("application-x-executable")
        ico_lbl.setPixmap(ico.pixmap(QSize(44, 44)))
        top.addWidget(ico_lbl, 0)

        title_box = QVBoxLayout()
        title_box.setSpacing(2)
        t = QLabel(app_info["name"])
        t.setWordWrap(True)
        t.setStyleSheet("font-size: 18px; font-weight: bold; color: #fff;")
        sub = QLabel(f"{app_info['kind']}  •  {app_info['id']}")
        sub.setStyleSheet("font-size: 12px; color: #8c939d;")
        title_box.addWidget(t)
        title_box.addWidget(sub)
        top.addLayout(title_box, 1)
        layout.addLayout(top)

        lr = QLabel("PROCESOS Y MEMORIA EN TIEMPO REAL")
        lr.setObjectName("SectionLabel")
        layout.addWidget(lr)

        self.ram_lbl = QLabel()
        self.ram_lbl.setWordWrap(True)
        layout.addWidget(self.ram_lbl)

        row_proc = QHBoxLayout()
        btn_open = QPushButton("Abrir app")
        btn_open.setMinimumHeight(44)
        btn_open.setStyleSheet("background-color: #163828; border: 1px solid #16a085; border-radius: 12px; font-size: 14px; font-weight: bold;")
        btn_open.clicked.connect(self.launch_app)

        btn_close = QPushButton("Cerrar")
        btn_close.setMinimumHeight(44)
        btn_close.setStyleSheet("background-color: #2c3e50; border: 1px solid #34495e; border-radius: 12px; font-size: 13px; font-weight: bold;")
        btn_close.clicked.connect(self.graceful_stop)

        btn_stop = QPushButton("Forzar cierre")
        btn_stop.setMinimumHeight(44)
        btn_stop.setStyleSheet("background-color: #4a2323; border: 1px solid #922b21; border-radius: 12px; font-size: 13px; font-weight: bold;")
        btn_stop.clicked.connect(self.force_stop)
        row_proc.addWidget(btn_open)
        row_proc.addWidget(btn_close)
        row_proc.addWidget(btn_stop)
        layout.addLayout(row_proc)

        ls = QLabel("ALMACENAMIENTO Y RUTAS REALES")
        ls.setObjectName("SectionLabel")
        layout.addWidget(ls)

        self.cache_paths, self.data_paths = find_app_paths(app_info)
        self.storage_lbl = QLabel()
        self.storage_lbl.setWordWrap(True)
        self.storage_lbl.setStyleSheet("background-color: #1c2026; border: 1px solid #2e3440; border-radius: 12px; padding: 12px; font-size: 13px;")
        layout.addWidget(self.storage_lbl)
        self.update_storage_label()

        row_st = QHBoxLayout()
        btn_cache = QPushButton("Borrar caché")
        btn_cache.setMinimumHeight(44)
        btn_cache.setStyleSheet("background-color: #1f3a52; border: 1px solid #2980b9; border-radius: 12px; font-size: 14px; font-weight: bold;")
        btn_cache.clicked.connect(self.clear_cache)

        btn_data = QPushButton("Restablecer datos")
        btn_data.setMinimumHeight(44)
        btn_data.setStyleSheet("background-color: #4a2c18; border: 1px solid #d35400; border-radius: 12px; font-size: 14px; font-weight: bold;")
        btn_data.clicked.connect(self.clear_data)
        row_st.addWidget(btn_cache)
        row_st.addWidget(btn_data)
        layout.addLayout(row_st)

        lp = QLabel("PERMISOS Y SEGUNDO PLANO")
        lp.setObjectName("SectionLabel")
        layout.addWidget(lp)

        if app_info["kind"] == "Flatpak":
            self.perm_btns = {}
            row_p = QHBoxLayout()
            for perm, label in [("network", "Red"), ("host", "Archivos"), ("pulseaudio", "Audio"), ("device=all", "Dispositivos")]:
                b = QPushButton(label)
                b.setMinimumHeight(42)
                b.clicked.connect(lambda _, p=perm: self.toggle_flatpak_perm(p))
                self.perm_btns[perm] = b
                row_p.addWidget(b)
            layout.addLayout(row_p)
            self.refresh_flatpak_perms()
        else:
            pkg = self.get_apt_pkg()
            txt = f"Paquete: {pkg}\nAcceso nativo a red, audio y archivos." if pkg else "Aplicación local / acceso nativo al sistema."
            perm_info = QLabel(txt)
            perm_info.setWordWrap(True)
            perm_info.setStyleSheet("background-color: #1c2026; border: 1px solid #2e3440; border-radius: 12px; padding: 11px; font-size: 13px; color: #b0b7c3;")
            layout.addWidget(perm_info)

        la = QLabel("MANTENIMIENTO DEL SISTEMA")
        la.setObjectName("SectionLabel")
        layout.addWidget(la)

        row_sys = QHBoxLayout()
        btn_rep = QPushButton("Reparar / Reinstalar")
        btn_rep.setMinimumHeight(44)
        btn_rep.setStyleSheet("background-color: #232832; border: 1px solid #3a404c; border-radius: 12px; font-size: 13px; font-weight: bold;")
        btn_rep.clicked.connect(self.repair_app)

        if app_info.get("launcher"):
            btn_uninst = QPushButton(f"Gestionar en {app_info['launcher']}")
            btn_uninst.setMinimumHeight(44)
            btn_uninst.setStyleSheet("background-color: #1f3a52; border: 1px solid #2980b9; border-radius: 12px; font-size: 13px; font-weight: bold; color: #fff;")
            btn_uninst.clicked.connect(lambda: subprocess.Popen(["gtk-launch", app_info["launcher"].lower()], stderr=subprocess.DEVNULL))
        elif is_system_app(app_info):
            btn_uninst = QPushButton("App protegida (Sistema)")
            btn_uninst.setMinimumHeight(44)
            btn_uninst.setEnabled(False)
            btn_uninst.setStyleSheet("background-color: #1c2026; border: 1px solid #2e3440; border-radius: 12px; font-size: 13px; font-weight: bold; color: #7f8c8d;")
        else:
            btn_uninst = QPushButton("Desinstalar")
            btn_uninst.setMinimumHeight(44)
            btn_uninst.setStyleSheet("background-color: #5c1e1e; border: 1px solid #c0392b; border-radius: 12px; font-size: 13px; font-weight: bold; color: #fff;")
            btn_uninst.clicked.connect(self.uninstall_app)
        row_sys.addWidget(btn_rep)
        row_sys.addWidget(btn_uninst)
        layout.addLayout(row_sys)

        layout.addStretch(1)
        scroll.setWidget(body)
        outer.addWidget(scroll)

        self.refresh_live_ram()
        self.timer = QTimer(self)
        self.timer.timeout.connect(self.refresh_live_ram)
        self.timer.start(2000)

    def keyPressEvent(self, event):
        if event.key() in (Qt.Key.Key_Escape, Qt.Key.Key_Back) or (event.key() == Qt.Key.Key_Left and event.modifiers() & Qt.KeyboardModifier.AltModifier):
            self.accept()
        else:
            super().keyPressEvent(event)

    def get_apt_pkg(self):
        if self.info["kind"] != "APT":
            return ""
        return subprocess.run(["dpkg", "-S", self.info["desktop"]], capture_output=True, text=True).stdout.split(":")[0].strip()

    def refresh_live_ram(self):
        ram_mb, pids = calc_app_ram(self.info, get_live_processes())
        if ram_mb > 0.5:
            self.ram_lbl.setText(f"RAM en uso:  {ram_mb:.1f} MB  ({len(pids)} proceso(s) activo(s))")
            self.ram_lbl.setStyleSheet("background-color: #162b26; border: 1px solid #16a085; border-radius: 12px; padding: 12px; font-size: 14px; font-weight: bold; color: #2ecc71;")
        else:
            self.ram_lbl.setText("RAM en uso:  0.0 MB  (Inactiva)")
            self.ram_lbl.setStyleSheet("background-color: #1c2026; border: 1px solid #2e3440; border-radius: 12px; padding: 12px; font-size: 14px;")

    def update_storage_label(self):
        c_mb = dir_size_mb(self.cache_paths)
        d_mb = dir_size_mb(self.data_paths)
        home = os.path.expanduser("~")
        found = [p.replace(home, "~") for p in (self.cache_paths + self.data_paths) if os.path.exists(p)]
        routes_txt = "\n• ".join(found[:4]) if found else "Sin carpetas de usuario creadas aún"
        if found:
            routes_txt = "• " + routes_txt
        self.storage_lbl.setText(f"Caché: {c_mb:.1f} MB   |   Datos: {d_mb:.1f} MB\n\nRutas detectadas:\n{routes_txt}")

    def launch_app(self):
        subprocess.Popen(["gtk-launch", self.info["id"]], stderr=subprocess.DEVNULL)

    def graceful_stop(self):
        _, pids = calc_app_ram(self.info, get_live_processes())
        for pid in pids:
            subprocess.run(["kill", "-15", pid], stderr=subprocess.DEVNULL)
        QTimer.singleShot(800, self.refresh_live_ram)
        self.changed = True

    def force_stop(self):
        _, pids = calc_app_ram(self.info, get_live_processes())
        if self.info["kind"] == "Flatpak":
            subprocess.run(["flatpak", "kill", self.info["id"]], stderr=subprocess.DEVNULL)
        for pid in pids:
            subprocess.run(["kill", "-9", pid], stderr=subprocess.DEVNULL)
        self.refresh_live_ram()
        self.changed = True

    def _wipe_paths(self, paths):
        removed = 0
        for p in paths:
            if not p or not os.path.exists(p):
                continue
            subprocess.run(["rm", "-rf", p], stderr=subprocess.DEVNULL)
            if not os.path.exists(p):
                removed += 1
        return removed

    def clear_cache(self):
        self.force_stop()
        QApplication.processEvents()
        subprocess.run(["sleep", "0.3"])
        n = self._wipe_paths(self.cache_paths)
        self.update_storage_label()
        self.changed = True
        QMessageBox.information(self, "Caché borrada", f"App detenida y {n} carpeta(s) de caché eliminadas.")

    def clear_data(self):
        if QMessageBox.question(self, "Restablecer datos", f"Se detendrá {self.info['name']} y se borrarán sus datos, caché y ajustes. ¿Continuar?") != QMessageBox.StandardButton.Yes:
            return
        self.force_stop()
        QApplication.processEvents()
        subprocess.run(["sleep", "0.3"])
        n = self._wipe_paths(self.cache_paths + self.data_paths)
        if self.info["kind"] == "Flatpak":
            subprocess.run(["flatpak", "permission-reset", self.info["id"]], stderr=subprocess.DEVNULL)
        else:
            subprocess.run(["dconf", "reset", "-f", "/" + self.info["id"].replace(".", "/") + "/"], stderr=subprocess.DEVNULL)
        self.update_storage_label()
        self.changed = True
        QMessageBox.information(self, "App restablecida", f"App detenida, {n} ruta(s) limpiadas y configuración restablecida.")

    def refresh_flatpak_perms(self):
        cur = subprocess.run(["flatpak", "info", "--show-permissions", self.info["id"]], capture_output=True, text=True).stdout
        for perm, btn in self.perm_btns.items():
            enabled = (perm in cur)
            btn.setStyleSheet(f"background-color: {'#16a085' if enabled else '#232832'}; border: 1px solid {'#1abc9c' if enabled else '#3a404c'}; border-radius: 10px; font-size: 13px; font-weight: bold; color: #fff;")

    def toggle_flatpak_perm(self, perm):
        aid = self.info["id"]
        cur = subprocess.run(["flatpak", "info", "--show-permissions", aid], capture_output=True, text=True).stdout
        flag = ("--nofilesystem=host" if "host" in cur else "--filesystem=host") if perm == "host" else (("--nodevice=all" if "device=all" in cur else "--device=all") if perm.startswith("device") else (f"--unshare={perm}" if perm in cur else f"--share={perm}"))
        subprocess.run(["flatpak", "override", "--user", flag, aid], stderr=subprocess.DEVNULL)
        self.refresh_flatpak_perms()

    def repair_app(self):
        if self.info["kind"] == "Flatpak":
            subprocess.Popen(["x-terminal-emulator", "-e", "bash", "-c", f"flatpak repair --user; flatpak update -y {self.info['id']}; read -p 'Listo. Pulsa Enter...'"])
        elif self.info["kind"] == "APT":
            pkg = self.get_apt_pkg()
            if pkg:
                subprocess.Popen(["x-terminal-emulator", "-e", "bash", "-c", f"sudo apt install --reinstall -y {pkg}; read -p 'Listo. Pulsa Enter...'"])
        else:
            QMessageBox.information(self, "App Local", "Es un lanzador local; usa 'Restablecer datos' si su configuración falló.")

    def uninstall_app(self):
        if QMessageBox.question(self, "Desinstalar", f"¿Desinstalar por completo {self.info['name']}?") != QMessageBox.StandardButton.Yes:
            return
        self.force_stop()
        if self.info["kind"] == "Flatpak":
            subprocess.run(["flatpak", "uninstall", "-y", self.info["id"]])
        elif self.info["kind"] == "APT":
            pkg = self.get_apt_pkg()
            if pkg:
                subprocess.run(["pkexec", "apt", "purge", "-y", pkg])
        elif os.path.exists(self.info["desktop"]):
            os.remove(self.info["desktop"])
        self.changed = True
        self.accept()

class AppItemCard(QPushButton):
    def __init__(self, info, callback):
        super().__init__()
        self.info = info
        self.setMinimumHeight(68)
        self.setStyleSheet("QPushButton { background-color: #181b21; border: 1px solid #242830; border-radius: 14px; padding: 10px 12px; } QPushButton:pressed { background-color: #262c36; }")
        row = QHBoxLayout(self)
        row.setContentsMargins(10, 8, 12, 8)
        row.setSpacing(12)
        ico_lbl = QLabel()
        ico_lbl.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        ico_lbl.setStyleSheet("background: transparent; border: none;")
        ico = QIcon.fromTheme(info["icon"])
        if ico.isNull():
            ico = QIcon.fromTheme("application-x-executable")
        ico_lbl.setPixmap(ico.pixmap(QSize(32, 32)))
        row.addWidget(ico_lbl, 0)

        col = QVBoxLayout()
        col.setSpacing(3)
        lbl = QLabel(info["name"])
        lbl.setWordWrap(True)
        lbl.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        lbl.setStyleSheet("background: transparent; border: none; font-size: 15px; font-weight: bold; color: #ffffff;")
        sub = QLabel(("SISTEMA • " + info["kind"]) if is_system_app(info) else info["kind"])
        sub.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        sub.setStyleSheet("background: transparent; border: none; font-size: 11px; color: #8c939d;")
        col.addWidget(lbl)
        col.addWidget(sub)
        row.addLayout(col, 1)

        self.badge = QLabel("Inactiva")
        self.badge.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        row.addWidget(self.badge, 0)
        self.clicked.connect(lambda: callback(info))

    def set_ram(self, ram_mb):
        if ram_mb > 0.5:
            self.badge.setText(f"{int(ram_mb)} MB")
            self.badge.setStyleSheet("background-color: #16a085; border: none; color: #fff; font-size: 12px; font-weight: bold; border-radius: 9px; padding: 5px 10px;")
        else:
            self.badge.setText("Inactiva")
            self.badge.setStyleSheet("background-color: #2b303b; border: none; color: #cfd4dc; font-size: 12px; font-weight: bold; border-radius: 9px; padding: 5px 10px;")

class AppManagerWindow(QWidget):
    def __init__(self):
        super().__init__()
        self.setWindowTitle("Gestor de Apps V60")
        self.setStyleSheet(APP_CSS)
        self.apps = scan_apps()
        self.card_widgets = []
        self.active_tab = "apps"
        layout = QVBoxLayout(self)
        layout.setSpacing(10)
        layout.setContentsMargins(14, 14, 14, 14)

        top = QHBoxLayout()
        h = QLabel("Gestor de Apps V60")
        h.setObjectName("HeaderTitle")
        btn_ref = QPushButton("↻")
        btn_ref.setFixedSize(42, 42)
        btn_ref.setStyleSheet("background-color: #1c2026; border: 1px solid #2e3440; border-radius: 12px; font-size: 18px;")
        btn_ref.clicked.connect(self.reload_all)
        top.addWidget(h, 1)
        top.addWidget(btn_ref, 0)
        layout.addLayout(top)

        self.search = QLineEdit()
        self.search.setObjectName("SearchBox")
        self.search.setPlaceholderText("Buscar app instalada...")
        self.search.setMinimumHeight(46)
        self.search.textChanged.connect(self.refresh_list)
        layout.addWidget(self.search)

        tabs_row = QHBoxLayout()
        tabs_row.setSpacing(6)
        self.tab_btns = {}
        for key, label in [("apps", "Apps"), ("games", "Sub-apps / Juegos"), ("system", "Sistema")]:
            b = QPushButton(label)
            b.setMinimumHeight(38)
            b.clicked.connect(lambda _, k=key: self.set_tab(k))
            self.tab_btns[key] = b
            tabs_row.addWidget(b)
        layout.addLayout(tabs_row)
        self.update_tab_styles()

        self.scroll = QScrollArea()
        self.scroll.setWidgetResizable(True)
        self.scroll.setHorizontalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
        self.scroll.setVerticalScrollBarPolicy(Qt.ScrollBarPolicy.ScrollBarAlwaysOff)
        QScroller.grabGesture(self.scroll.viewport(), QScroller.ScrollerGestureType.LeftMouseButtonGesture)

        self.container = QWidget()
        self.cards = QVBoxLayout(self.container)
        self.cards.setSpacing(8)
        self.cards.setContentsMargins(0, 2, 0, 12)
        self.cards.addStretch(1)
        self.scroll.setWidget(self.container)
        layout.addWidget(self.scroll, 1)

        self.refresh_list()
        self.timer = QTimer(self)
        self.timer.timeout.connect(self.update_live_badges)
        self.timer.start(2000)

    def set_tab(self, key):
        self.active_tab = key
        self.update_tab_styles()
        self.refresh_list()

    def update_tab_styles(self):
        for k, b in self.tab_btns.items():
            active = (k == self.active_tab)
            b.setStyleSheet(f"background-color: {'#16a085' if active else '#1c2026'}; border: 1px solid {'#1abc9c' if active else '#2e3440'}; border-radius: 10px; font-size: 12px; font-weight: bold; color: #fff;")

    def reload_all(self):
        self.apps = scan_apps()
        self.refresh_list()

    def refresh_list(self):
        while self.cards.count() > 1:
            it = self.cards.takeAt(0)
            if it.widget():
                it.widget().deleteLater()
        self.card_widgets.clear()
        q = self.search.text().strip().lower()
        for info in self.apps:
            if not q:
                if self.active_tab == "apps" and (info.get("launcher") or is_system_app(info)):
                    continue
                if self.active_tab == "games" and not info.get("launcher"):
                    continue
                if self.active_tab == "system" and not is_system_app(info):
                    continue
            if q and q not in info["name"].lower() and q not in info["id"].lower():
                continue
            card = AppItemCard(info, self.open_detail)
            self.cards.insertWidget(self.cards.count() - 1, card)
            self.card_widgets.append(card)
        self.update_live_badges()

    def update_live_badges(self):
        procs = get_live_processes()
        for card in self.card_widgets:
            ram_mb, _ = calc_app_ram(card.info, procs)
            card.set_ram(ram_mb)

    def open_detail(self, info):
        dlg = AppDetailDialog(info, self)
        dlg.exec()
        if dlg.changed:
            self.reload_all()

if __name__ == "__main__":
    app = QApplication(sys.argv)
    w = AppManagerWindow()
    w.show()
    sys.exit(app.exec())
