#!/usr/bin/env python3
"""Asistente y Configurador Gráfico V60 (PyQt6) — sin terminal.

Se abre automáticamente en el primer inicio de una instalación limpia de Mobian V60.
Crea ~/.config/v60-first-boot.done al completar o se puede reabrir siempre con `--force`.
Permite configurar sistema, hardware, batería, seguridad e instalar/desinstalar apps
una por una o todas a la vez.
"""

import os
import platform
import shutil
import subprocess
import sys

from PyQt6.QtCore import Qt, QThread, pyqtSignal
from PyQt6.QtWidgets import (
    QApplication,
    QCheckBox,
    QComboBox,
    QFrame,
    QHBoxLayout,
    QLabel,
    QMainWindow,
    QProgressBar,
    QPushButton,
    QScrollArea,
    QScroller,
    QStackedWidget,
    QTextEdit,
    QVBoxLayout,
    QWidget,
)

DONE_MARKER = os.path.expanduser("~/.config/v60-first-boot.done")
REPO_CANDIDATES = (
    "/opt/v60-repo",
    "/usr/local/share/v60-repo",
    os.path.expanduser("~/lg-v60-linux-mainline"),
)

QSS = """
QMainWindow, QWidget#root { background-color: #0E1117; color: #E6EDF3; font-family: 'Noto Sans', sans-serif; }
QFrame#card { background-color: #161B22; border-radius: 16px; border: 1px solid #262E3D; }
QLabel#h1 { font-size: 22px; font-weight: 700; color: #F0F6FC; }
QLabel#h2 { font-size: 15px; font-weight: 700; color: #F0F6FC; }
QLabel#sub { font-size: 13px; color: #8B949E; }
QLabel#step { font-size: 12px; font-weight: 700; color: #58A6FF; }
QLabel#badge { background-color: #133926; color: #56D364; border-radius: 10px; padding: 4px 10px; font-size: 11px; font-weight: 700; }
QCheckBox { font-size: 14px; font-weight: 600; color: #E6EDF3; spacing: 10px; padding: 5px 2px; }
QCheckBox::indicator { width: 22px; height: 22px; border-radius: 6px; border: 1.5px solid #4B5567; background: #1F2633; }
QCheckBox::indicator:checked { background: #58A6FF; border-color: #58A6FF; }
QComboBox { background: #1F2633; color: #F0F6FC; border: 1px solid #303A4D; border-radius: 10px; padding: 8px 12px; font-size: 14px; font-weight: 600; min-height: 24px; }
QComboBox::drop-down { border: none; width: 24px; }
QComboBox QAbstractItemView { background: #161B22; color: #F0F6FC; selection-background-color: #58A6FF; selection-color: #0B1220; border: 1px solid #303A4D; }
QPushButton#primary { background-color: #58A6FF; color: #0B1220; border-radius: 12px; padding: 12px 16px; font-size: 14px; font-weight: 700; border: none; }
QPushButton#primary:disabled { background-color: #263142; color: #6E7681; }
QPushButton#secondary { background-color: #1F2633; color: #C9D1D9; border-radius: 12px; padding: 12px 14px; font-size: 13px; font-weight: 600; border: 1px solid #303A4D; }
QPushButton#chip { background-color: #1F2633; color: #C9D1D9; border-radius: 9px; padding: 7px 10px; font-size: 12px; font-weight: 600; border: 1px solid #303A4D; }
QProgressBar { background-color: #1F2633; border: 1px solid #303A4D; border-radius: 8px; height: 14px; text-align: center; color: #E6EDF3; font-size: 11px; }
QProgressBar::chunk { background-color: #58A6FF; border-radius: 7px; }
QTextEdit#logbox { background-color: #090C10; color: #8B949E; border: 1px solid #262E3D; border-radius: 10px; font-family: monospace; font-size: 11px; }
"""


def find_repo_dir() -> str:
    for cand in REPO_CANDIDATES:
        if os.path.isdir(os.path.join(cand, "scripts")):
            return cand
    return ""


def read_text(path: str, default: str = "") -> str:
    try:
        with open(path, "r", encoding="utf-8") as f:
            return f.read().strip()
    except OSError:
        return default


def detect_hw_summary() -> str:
    kernel = platform.release()
    bat_cap = read_text("/sys/class/power_supply/qcom-battery/capacity", "?")
    bat_v = read_text("/sys/class/power_supply/qcom-battery/voltage_now", "")
    v_str = f" · {int(bat_v)/1e6:.2f} V" if bat_v.isdigit() else ""
    fw_ok = os.path.isfile("/lib/firmware/qcom/sm8250/lge/timelm/adsp.mdt")
    nfc_ok = os.path.exists("/sys/class/nfc/nfc0")
    mem_gb = "?"
    try:
        with open("/proc/meminfo", "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("MemTotal:"):
                    mem_gb = f"{int(line.split()[1]) / (1024 * 1024):.1f} GB"
                    break
    except OSError:
        pass
    return (
        f"• Kernel: Linux {kernel}\n"
        f"• Memoria RAM: {mem_gb}\n"
        f"• Batería: {bat_cap}%{v_str}\n"
        f"• Firmware Android extraído: {'Sí' if fw_ok else 'Pendiente'}\n"
        f"• NFC (nfc0): {'Detectado' if nfc_ok else 'No detectado'}"
    )


class SetupWorker(QThread):
    progress = pyqtSignal(int, str)
    log_line = pyqtSignal(str)
    finished_ok = pyqtSignal(bool, str)

    def __init__(self, tasks):
        super().__init__()
        self.tasks = tasks

    def _run_cmd(self, cmd):
        self.log_line.emit("$ " + " ".join(cmd))
        try:
            proc = subprocess.Popen(
                cmd,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                bufsize=1,
            )
            assert proc.stdout is not None
            for line in proc.stdout:
                self.log_line.emit(line.rstrip())
            proc.wait()
            return proc.returncode == 0
        except Exception as exc:
            self.log_line.emit(f"ERROR: {exc}")
            return False

    def run(self):
        total = max(1, len(self.tasks))
        ok_all = True
        for idx, (label, cmd) in enumerate(self.tasks, 1):
            pct = int(((idx - 1) / total) * 100)
            self.progress.emit(pct, label)
            self.log_line.emit(f"\n=== [{idx}/{total}] {label} ===")
            if not self._run_cmd(cmd):
                self.log_line.emit(f"AVISO: '{label}' terminó con advertencias/errores.")
                ok_all = False
            self.progress.emit(int((idx / total) * 100), label)

        try:
            os.makedirs(os.path.dirname(DONE_MARKER), exist_ok=True)
            with open(DONE_MARKER, "w", encoding="utf-8") as f:
                f.write("done\n")
        except OSError:
            pass

        msg = (
            "Configuración completada correctamente."
            if ok_all
            else "Configuración finalizada con algunos avisos (revisa el registro)."
        )
        self.finished_ok.emit(ok_all, msg)


class FirstBootWizard(QMainWindow):
    def __init__(self):
        super().__init__()
        self.setWindowTitle("Configurador LG V60 ThinQ")
        self.resize(460, 760)
        self.setStyleSheet(QSS)
        self.repo_dir = find_repo_dir()
        self.worker = None

        root = QWidget(objectName="root")
        self.setCentralWidget(root)
        outer = QVBoxLayout(root)
        outer.setContentsMargins(16, 14, 16, 16)
        outer.setSpacing(10)

        self.stack = QStackedWidget()
        outer.addWidget(self.stack, 1)

        self._build_welcome_page()   # 0
        self._build_system_page()    # 1
        self._build_hardware_page()  # 2
        self._build_apps_page()      # 3
        self._build_progress_page()  # 4
        self._build_done_page()      # 5

    def _make_card(self):
        f = QFrame(objectName="card")
        l = QVBoxLayout(f)
        l.setContentsMargins(14, 12, 14, 12)
        l.setSpacing(8)
        return f, l

    def _make_scroll(self):
        sc = QScrollArea()
        sc.setWidgetResizable(True)
        sc.setFrameShape(QFrame.Shape.NoFrame)
        QScroller.grabGesture(sc.viewport(), QScroller.ScrollerGestureType.LeftMouseButtonGesture)
        inner = QWidget(objectName="root")
        sc.setWidget(inner)
        il = QVBoxLayout(inner)
        il.setContentsMargins(0, 0, 0, 0)
        il.setSpacing(10)
        return sc, il

    def _build_welcome_page(self):
        page = QWidget()
        lay = QVBoxLayout(page)
        lay.setSpacing(12)

        badge = QLabel("LG V60 ThinQ 5G · Linux Mainline", objectName="badge")
        lay.addWidget(badge, alignment=Qt.AlignmentFlag.AlignLeft)
        lay.addWidget(QLabel("Bienvenido a Mobian V60", objectName="h1"))

        card, cl = self._make_card()
        desc = QLabel(
            "Configura tu teléfono en modo ventana, sin usar la terminal:\n\n"
            "• Idioma, escala de pantalla, límite de carga y seguridad.\n"
            "• Extracción de firmware stock (solo lectura) y enlace de drivers.\n"
            "• Instalar todas las apps V60, una por una, o desinstalar las que ya no quieras.",
            objectName="sub",
        )
        desc.setWordWrap(True)
        cl.addWidget(desc)
        lay.addWidget(card)

        hw_card, hl = self._make_card()
        hl.addWidget(QLabel("Estado detectado", objectName="h2"))
        hw_lbl = QLabel(detect_hw_summary(), objectName="sub")
        hw_lbl.setWordWrap(True)
        hl.addWidget(hw_lbl)
        lay.addWidget(hw_card)

        src_card, sl = self._make_card()
        src_txt = f"Repositorio local:\n{self.repo_dir}" if self.repo_dir else "Aviso: No se encontró /opt/v60-repo."
        sl.addWidget(QLabel(src_txt, objectName="sub"))
        lay.addWidget(src_card)

        lay.addStretch(1)
        btns = QHBoxLayout()
        b_skip = QPushButton("Omitir", objectName="secondary")
        b_skip.clicked.connect(self._skip_wizard)
        b_next = QPushButton("Comenzar →", objectName="primary")
        b_next.clicked.connect(lambda: self.stack.setCurrentIndex(1))
        btns.addWidget(b_skip)
        btns.addWidget(b_next, 1)
        lay.addLayout(btns)
        self.stack.addWidget(page)

    def _build_system_page(self):
        page = QWidget()
        lay = QVBoxLayout(page)
        lay.setSpacing(10)
        lay.addWidget(QLabel("PASO 1 DE 3", objectName="step"))
        lay.addWidget(QLabel("Sistema, Pantalla y Energía", objectName="h1"))

        sc, il = self._make_scroll()

        c1, l1 = self._make_card()
        l1.addWidget(QLabel("Idioma del sistema", objectName="h2"))
        self.cmb_locale = QComboBox()
        self.cmb_locale.addItem("Español (España) — es_ES", "es_ES.UTF-8")
        self.cmb_locale.addItem("Español (México) — es_MX", "es_MX.UTF-8")
        self.cmb_locale.addItem("English (US) — en_US", "en_US.UTF-8")
        self.cmb_locale.addItem("Português (Brasil) — pt_BR", "pt_BR.UTF-8")
        self.cmb_locale.addItem("No cambiar idioma", "")
        l1.addWidget(self.cmb_locale)
        il.addWidget(c1)

        c2, l2 = self._make_card()
        l2.addWidget(QLabel("Escala de Plasma Mobile", objectName="h2"))
        self.cmb_scale = QComboBox()
        for label, val in [
            ("No cambiar escala actual", ""),
            ("1.5× (más contenido)", "1.5"),
            ("1.75× (compacta)", "1.75"),
            ("2.0× (recomendada)", "2.0"),
            ("2.25× (grande)", "2.25"),
            ("2.5× (muy grande)", "2.5"),
        ]:
            self.cmb_scale.addItem(label, val)
        l2.addWidget(self.cmb_scale)
        il.addWidget(c2)

        c3, l3 = self._make_card()
        l3.addWidget(QLabel("Batería y Seguridad", objectName="h2"))
        l3.addWidget(QLabel("Límite máximo de carga (protege la celda):", objectName="sub"))
        self.cmb_charge = QComboBox()
        for pct in ("100", "95", "90", "85", "80"):
            self.cmb_charge.addItem(f"{pct}%", pct)
        l3.addWidget(self.cmb_charge)
        self.chk_ufw = QCheckBox("Activar Firewall (ufw: SSH LAN/USB + KDE Connect)")
        self.chk_ufw.setChecked(True)
        self.chk_ssh = QCheckBox("Mantener acceso SSH habilitado")
        self.chk_ssh.setChecked(True)
        l3.addWidget(self.chk_ufw)
        l3.addWidget(self.chk_ssh)
        il.addWidget(c3)

        il.addStretch(1)
        lay.addWidget(sc, 1)

        btns = QHBoxLayout()
        b_back = QPushButton("← Atrás", objectName="secondary")
        b_back.clicked.connect(lambda: self.stack.setCurrentIndex(0))
        b_next = QPushButton("Siguiente →", objectName="primary")
        b_next.clicked.connect(lambda: self.stack.setCurrentIndex(2))
        btns.addWidget(b_back)
        btns.addWidget(b_next, 1)
        lay.addLayout(btns)
        self.stack.addWidget(page)

    def _build_hardware_page(self):
        page = QWidget()
        lay = QVBoxLayout(page)
        lay.setSpacing(10)
        lay.addWidget(QLabel("PASO 2 DE 3", objectName="step"))
        lay.addWidget(QLabel("Hardware y Drivers", objectName="h1"))

        sc, il = self._make_scroll()
        c1, l1 = self._make_card()
        l1.addWidget(QLabel("Enlace de Hardware", objectName="h2"))
        self.chk_extract_fw = QCheckBox("Extraer firmware desde Android stock (solo lectura)")
        self.chk_extract_fw.setChecked(True)
        self.chk_link = QCheckBox("Enlazar drivers, UCM2 audio, sensores SLPI y módem")
        self.chk_link.setChecked(True)
        self.chk_repair = QCheckBox("Aplicar saneamiento, noatime y endurecimiento")
        self.chk_repair.setChecked(True)
        self.chk_verify = QCheckBox("Ejecutar verificación automática al finalizar")
        self.chk_verify.setChecked(True)
        for cb in (self.chk_extract_fw, self.chk_link, self.chk_repair, self.chk_verify):
            l1.addWidget(cb)
        il.addWidget(c1)

        info, inl = self._make_card()
        t = QLabel(
            "No se modifican tus particiones originales de Android y no se incluye "
            "ninguna cuenta personal, contraseña Wi-Fi ni clave SSH.",
            objectName="sub",
        )
        t.setWordWrap(True)
        inl.addWidget(t)
        il.addWidget(info)

        il.addStretch(1)
        lay.addWidget(sc, 1)

        btns = QHBoxLayout()
        b_back = QPushButton("← Atrás", objectName="secondary")
        b_back.clicked.connect(lambda: self.stack.setCurrentIndex(1))
        b_next = QPushButton("Siguiente →", objectName="primary")
        b_next.clicked.connect(lambda: self.stack.setCurrentIndex(3))
        btns.addWidget(b_back)
        btns.addWidget(b_next, 1)
        lay.addLayout(btns)
        self.stack.addWidget(page)

    def _build_apps_page(self):
        page = QWidget()
        lay = QVBoxLayout(page)
        lay.setSpacing(10)
        lay.addWidget(QLabel("PASO 3 DE 3", objectName="step"))
        lay.addWidget(QLabel("Apps V60 y Gaming", objectName="h1"))

        sc, il = self._make_scroll()
        c2, l2 = self._make_card()
        l2.addWidget(QLabel("Selecciona todas, un pack o una por una", objectName="h2"))

        quick_row = QHBoxLayout()
        b_all = QPushButton("Todas", objectName="chip")
        b_ess = QPushButton("Esenciales", objectName="chip")
        b_none = QPushButton("Ninguna", objectName="chip")
        quick_row.addWidget(b_all)
        quick_row.addWidget(b_ess)
        quick_row.addWidget(b_none)
        l2.addLayout(quick_row)

        user_home = os.path.expanduser("~")
        self.app_defs = [
            ("telemetry", "Monitor en tiempo real V60", "/usr/local/bin/v60-telemetry.py", True),
            ("camera", "Cámara Pro V60 (3 lentes, Venus MP4)", "/usr/local/bin/v60-camera.py", True),
            ("nav", "Navegación Atrás + barra Android", "/usr/local/bin/v60-nav-config.py", True),
            ("app-manager", "Gestor de Apps, RAM y Ventanas", "/usr/local/bin/v60-app-manager.py", True),
            ("mouse", "Modo Ratón táctil + QuickSetting", "/usr/local/bin/v60-mouse-config.py", True),
            ("float-hub", "Hub Flotante Wayland + FSR", "/usr/local/bin/v60-float-hub.py", True),
            ("autorotate-dock", "DisplayPort / HDMI y Escala", "/usr/local/bin/v60-display-ctl.py", True),
            ("es-keyboard", "Teclado virtual español (es_ES)", os.path.join(user_home, ".local/share/plasma/keyboard/layouts/es_ES/main.qml"), True),
            ("gaming", "Gaming / Turnip v819 / mandos Xbox", "/etc/profile.d/turnip-gaming.sh", False),
        ]
        self.app_chks = {}
        self.app_installed = {}
        for mod, label, marker, default_on in self.app_defs:
            installed = os.path.exists(marker)
            self.app_installed[mod] = installed
            tag = " [instalada]" if installed else ""
            cb = QCheckBox(f"{label}{tag}")
            cb.setChecked(installed if installed else default_on)
            self.app_chks[mod] = cb
            l2.addWidget(cb)

        b_all.clicked.connect(lambda: [cb.setChecked(True) for cb in self.app_chks.values()])
        b_ess.clicked.connect(lambda: [cb.setChecked(m in ("telemetry", "nav", "app-manager", "es-keyboard")) for m, cb in self.app_chks.items()])
        b_none.clicked.connect(lambda: [cb.setChecked(False) for cb in self.app_chks.values()])

        self.chk_remove_unchecked = QCheckBox("Desinstalar / borrar apps instaladas que desmarque")
        self.chk_remove_unchecked.setChecked(False)
        l2.addWidget(self.chk_remove_unchecked)
        il.addWidget(c2)

        c3, l3 = self._make_card()
        l3.addWidget(QLabel("Modo Consola (opcional)", objectName="h2"))
        self.chk_gaming = QCheckBox("Instalar Modo Steam Deck DRM + FSR Hub")
        self.chk_gaming.setChecked(False)
        l3.addWidget(self.chk_gaming)
        il.addWidget(c3)

        il.addStretch(1)
        lay.addWidget(sc, 1)

        btns = QHBoxLayout()
        b_back = QPushButton("← Atrás", objectName="secondary")
        b_back.clicked.connect(lambda: self.stack.setCurrentIndex(2))
        b_go = QPushButton("Aplicar y Configurar", objectName="primary")
        b_go.clicked.connect(self._start_setup)
        btns.addWidget(b_back)
        btns.addWidget(b_go, 1)
        lay.addLayout(btns)
        self.stack.addWidget(page)

    def _build_progress_page(self):
        page = QWidget()
        lay = QVBoxLayout(page)
        lay.setSpacing(12)
        lay.addWidget(QLabel("Configurando tu LG V60...", objectName="h1"))
        self.lbl_step = QLabel("Preparando...", objectName="sub")
        lay.addWidget(self.lbl_step)
        self.pbar = QProgressBar()
        self.pbar.setRange(0, 100)
        lay.addWidget(self.pbar)
        self.logbox = QTextEdit(objectName="logbox")
        self.logbox.setReadOnly(True)
        lay.addWidget(self.logbox, 1)
        self.stack.addWidget(page)

    def _build_done_page(self):
        page = QWidget()
        lay = QVBoxLayout(page)
        lay.setSpacing(14)
        lay.addWidget(QLabel("¡Todo listo!", objectName="h1"))
        card, cl = self._make_card()
        self.lbl_done = QLabel("Tu LG V60 está configurado.", objectName="sub")
        self.lbl_done.setWordWrap(True)
        cl.addWidget(self.lbl_done)
        lay.addWidget(card)
        lay.addStretch(1)
        btns = QHBoxLayout()
        b_close = QPushButton("Empezar a usar Mobian", objectName="secondary")
        b_close.clicked.connect(self.close)
        b_reboot = QPushButton("Reiniciar ahora", objectName="primary")
        b_reboot.clicked.connect(self._reboot)
        btns.addWidget(b_close, 1)
        btns.addWidget(b_reboot, 1)
        lay.addLayout(btns)
        self.stack.addWidget(page)

    def _skip_wizard(self):
        try:
            os.makedirs(os.path.dirname(DONE_MARKER), exist_ok=True)
            with open(DONE_MARKER, "w", encoding="utf-8") as f:
                f.write("skipped\n")
        except OSError:
            pass
        self.close()

    def _wrap_root(self, cmd):
        if os.geteuid() == 0:
            return cmd
        if shutil.which("pkexec"):
            return ["pkexec"] + cmd
        return ["sudo", "-n"] + cmd

    def _start_setup(self):
        tasks = []
        user = os.environ.get("USER") or "mobian"
        repo = self.repo_dir

        loc = self.cmb_locale.currentData()
        if loc:
            tasks.append((
                f"Configurando idioma ({loc})",
                self._wrap_root(["bash", "-c", f"sed -i 's/^# *\\({loc}\\)/\\1/' /etc/locale.gen && locale-gen && update-locale LANG={loc}"]),
            ))

        scale = self.cmb_scale.currentData()
        if scale and shutil.which("v60-scale"):
            tasks.append((f"Ajustando escala a {scale}×", ["v60-scale", scale]))

        charge_lim = self.cmb_charge.currentData()
        if charge_lim and os.path.exists("/sys/class/power_supply/pm8150b-charger/charge_control_end_threshold"):
            tasks.append((
                f"Estableciendo límite de carga en {charge_lim}%",
                self._wrap_root(["bash", "-c", f"echo {charge_lim} > /sys/class/power_supply/pm8150b-charger/charge_control_end_threshold"]),
            ))

        if self.chk_ssh.isChecked():
            tasks.append(("Habilitando servicio SSH", self._wrap_root(["systemctl", "enable", "--now", "ssh"])))
        else:
            tasks.append(("Deshabilitando servicio SSH", self._wrap_root(["systemctl", "disable", "--now", "ssh"])))

        if self.chk_ufw.isChecked() and shutil.which("ufw"):
            tasks.append((
                "Activando firewall ufw",
                self._wrap_root(["bash", "-c", "sed -i 's/^IPV6=.*/IPV6=no/' /etc/default/ufw; ufw --force enable"]),
            ))

        if self.chk_extract_fw.isChecked() and repo and os.path.isfile(os.path.join(repo, "scripts/extract-stock-firmware.sh")):
            tasks.append(("Extrayendo firmware Android (solo lectura)", self._wrap_root(["bash", os.path.join(repo, "scripts/extract-stock-firmware.sh")])))

        if self.chk_link.isChecked() and repo and os.path.isfile(os.path.join(repo, "scripts/install-userspace.sh")):
            tasks.append(("Enlazando drivers y base hardware V60", self._wrap_root(["bash", os.path.join(repo, "scripts/install-userspace.sh"), "--core-only", "--user", user])))
        elif self.chk_link.isChecked() and shutil.which("v60-link-drivers"):
            tasks.append(("Enlazando drivers V60", self._wrap_root(["v60-link-drivers"])))

        apps_script = os.path.join(repo, "scripts/install-v60-apps.sh") if repo else ""
        if apps_script and os.path.isfile(apps_script):
            to_install = [m for m, cb in self.app_chks.items() if cb.isChecked()]
            to_remove = [
                m for m, cb in self.app_chks.items()
                if (not cb.isChecked()) and self.app_installed.get(m) and self.chk_remove_unchecked.isChecked()
            ]
            if to_install:
                tasks.append((
                    f"Instalando apps ({len(to_install)})",
                    self._wrap_root(["bash", apps_script, "--user", user] + to_install),
                ))
            if to_remove:
                tasks.append((
                    f"Desinstalando apps ({len(to_remove)})",
                    self._wrap_root(["bash", apps_script, "--user", user, "--remove"] + to_remove),
                ))

        if self.chk_gaming.isChecked() and repo:
            if os.path.isfile(os.path.join(repo, "scripts/install-v60-steamdeck.sh")):
                tasks.append(("Configurando Modo Steam Deck DRM", self._wrap_root(["bash", os.path.join(repo, "scripts/install-v60-steamdeck.sh")])))
            if os.path.isfile(os.path.join(repo, "scripts/install-v60-fsr-hub.sh")):
                tasks.append(("Instalando FSR Hub", self._wrap_root(["bash", os.path.join(repo, "scripts/install-v60-fsr-hub.sh")])))

        if self.chk_repair.isChecked() and repo and os.path.isfile(os.path.join(repo, "scripts/v60-repair-live.sh")):
            tasks.append(("Aplicando saneamiento y endurecimiento", self._wrap_root(["bash", os.path.join(repo, "scripts/v60-repair-live.sh"), "--user", user])))

        if self.chk_verify.isChecked() and repo and os.path.isfile(os.path.join(repo, "scripts/v60-verify-live.sh")):
            tasks.append(("Verificando estado del sistema", ["bash", os.path.join(repo, "scripts/v60-verify-live.sh")]))

        if not tasks:
            self._skip_wizard()
            return

        self.stack.setCurrentIndex(4)
        self.worker = SetupWorker(tasks)
        self.worker.progress.connect(self._on_progress)
        self.worker.log_line.connect(self.logbox.append)
        self.worker.finished_ok.connect(self._on_done)
        self.worker.start()

    def _on_progress(self, pct, label):
        self.pbar.setValue(pct)
        self.lbl_step.setText(label)

    def _on_done(self, _ok, msg):
        self.lbl_done.setText(
            msg + "\n\nPuedes volver a abrir esta ventana cuando quieras desde el menú: «Asistente Inicial V60» "
            "(para instalar o desinstalar apps, cambiar límite de carga o escala)."
        )
        self.stack.setCurrentIndex(5)

    def _reboot(self):
        subprocess.Popen(["systemctl", "reboot"])


def main():
    if "--force" not in sys.argv and os.path.exists(DONE_MARKER):
        return 0
    app = QApplication(sys.argv)
    win = FirstBootWizard()
    win.show()
    return app.exec()


if __name__ == "__main__":
    raise SystemExit(main())
