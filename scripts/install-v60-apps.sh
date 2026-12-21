#!/usr/bin/env bash
set -euo pipefail

# Instalador modular opcional de mejoras, apps, gaming y teclado para LG V60 (Mobian / Plasma Mobile 6)
# Módulos: telemetry (monitor), nav, app-manager, mouse, float-hub, autorotate-dock, gaming, es-keyboard
# Packs:   apps, essentials, touch, all

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
US="$REPO_DIR/userspace"

DRY_RUN=0
ACTION="interactive"
TARGET_USER="${SUDO_USER:-mobian}"
TARGETS=()

usage() {
    cat <<'EOF'
Uso: sudo ./scripts/install-v60-apps.sh [OPCIONES] [módulo|pack ...]

Opciones:
  --list, -l            Muestra los módulos, packs y estado instalado actual
  --pack <nombre>       Instala un pack (apps | essentials | touch | all)
  --install             Instala los módulos/packs indicados (opción por defecto)
  --remove              Desinstala los módulos/packs indicados
  --user <usuario>      Usuario destino (por defecto $SUDO_USER o mobian)
  --dry-run, -n         Simula las acciones sin modificar archivos del sistema
  --help, -h            Muestra esta ayuda

Módulos individuales:
  telemetry             Monitor V60 en tiempo real (/usr/local/bin/v60-telemetry.py)
  camera                Cámara Pro V60 (/usr/local/bin/v60-camera.py: 3 cámaras, VCM, ISO/exp, Flash, Venus H.264)
  nav                   Navegación V60 + barra 4 botones Android + rotación lateral + háptica
  app-manager           Gestor de Apps V60 (RAM, caché, permisos, Compactador de Ventanas)
  mouse                 Modo Ratón V60 (daemon uinput, app de ajustes y QuickSetting)
  float-hub             V60 Hub Flotante (overlay LayerShell, mando virtual y QuickSetting)
  autorotate-dock       Auto-rotación SLPI, escala pantalla, DisplayPort/HDMI dock y reglas udev DP
  gaming                Utilidades opcionales Gaming (wrapper Steam, Turnip, Box64, ZRAM 1.5x, swapfile 8GB)
  es-keyboard           Teclado virtual español personalizado (es_ES) para Plasma Keyboard

Packs disponibles:
  apps                  telemetry + camera + nav + app-manager + mouse + float-hub
  essentials            telemetry + nav + app-manager
  touch                 mouse + float-hub
  all                   apps + autorotate-dock
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --list|-l) ACTION="list"; shift ;;
        --pack|-p)
            ACTION="install"
            shift
            [ $# -gt 0 ] || { echo "Falta el nombre del pack tras --pack" >&2; exit 2; }
            TARGETS+=("$1"); shift ;;
        --install) ACTION="install"; shift ;;
        --remove|--uninstall) ACTION="remove"; shift ;;
        --user|-u)
            shift
            [ $# -gt 0 ] || { echo "Falta el usuario tras --user" >&2; exit 2; }
            TARGET_USER="$1"; shift ;;
        --dry-run|-n) DRY_RUN=1; shift ;;
        --help|-h) usage; exit 0 ;;
        -*) echo "Opción desconocida: $1" >&2; usage; exit 2 ;;
        *)
            [ "$ACTION" = "interactive" ] && ACTION="install"
            TARGETS+=("$1"); shift ;;
    esac
done

TARGET_GROUP="$(id -gn "$TARGET_USER" 2>/dev/null || echo "$TARGET_USER")"
TARGET_HOME="$(getent passwd "$TARGET_USER" 2>/dev/null | cut -d: -f6 || echo "/home/$TARGET_USER")"
[ -n "$TARGET_HOME" ] || TARGET_HOME="/home/$TARGET_USER"
PY_DIST="$(python3 -c 'import sys; print(f"/usr/local/lib/python{sys.version_info.major}.{sys.version_info.minor}/dist-packages")')"
PLASMA_SHELL_QML="/usr/lib/aarch64-linux-gnu/qt6/qml/org/kde/plasma/private/mobileshell"
PLASMA_PANEL_QML="/usr/share/plasma/shells/org.kde.plasma.mobileshell/contents/views/Panel.qml"

IS_LIVE=0
if [ -d /run/systemd/system ] && ! systemd-detect-virt -r >/dev/null 2>&1; then
    IS_LIVE=1
fi

log() { echo "[v60-apps] $*"; }
run() {
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] $*"
    else
        "$@"
    fi
}
require_root() {
    if [ "$DRY_RUN" -eq 0 ] && [ "$(id -u)" -ne 0 ]; then
        echo "Ejecuta con sudo: sudo $0 $*" >&2
        exit 1
    fi
}
as_user() {
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run as $TARGET_USER] $*"
        return 0
    fi
    [ "$IS_LIVE" -eq 1 ] || return 0
    local uid
    uid="$(id -u "$TARGET_USER")"
    [ -S "/run/user/$uid/bus" ] || return 0
    su -s /bin/sh "$TARGET_USER" -c "export XDG_RUNTIME_DIR=/run/user/$uid DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$uid/bus; $*"
}

install_sudoer() {
    local src="$1" name="$2"
    [ -f "$src" ] || return 0
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] install sudoers /etc/sudoers.d/$name (usuario: $TARGET_USER)"
        return 0
    fi
    install -d -m 0755 /etc/sudoers.d
    local tmp
    tmp="$(mktemp)"
    sed "s|^mobian |$TARGET_USER |" "$src" > "$tmp"
    chmod 0440 "$tmp"
    if command -v visudo >/dev/null 2>&1; then
        if visudo -cf "$tmp" >/dev/null 2>&1; then
            install -m 0440 "$tmp" "/etc/sudoers.d/$name"
        else
            log "Aviso: sudoers '$name' no superó visudo -cf y se omitió."
        fi
    else
        install -m 0440 "$tmp" "/etc/sudoers.d/$name"
    fi
    rm -f "$tmp"
}

register_qs() {
    local qsid="$1" anchor="${2:-}"
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] QuickSetting + $qsid"
        return 0
    fi
    command -v kreadconfig6 >/dev/null 2>&1 || return 0
    command -v kwriteconfig6 >/dev/null 2>&1 || return 0
    local uid
    uid="$(id -u "$TARGET_USER" 2>/dev/null || echo "")"
    local env_prefix=""
    if [ -n "$uid" ] && [ -S "/run/user/$uid/bus" ]; then
        env_prefix="XDG_RUNTIME_DIR=/run/user/$uid DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$uid/bus "
    fi
    su -s /bin/sh "$TARGET_USER" -c "${env_prefix}python3 - '$qsid' '$anchor'" <<'PY' || true
import subprocess, sys
qsid, anchor = sys.argv[1], sys.argv[2]
try:
    raw = subprocess.check_output(
        ["kreadconfig6", "--file", "plasmamobilerc", "--group", "QuickSettings", "--key", "enabledQuickSettings"],
        text=True,
        stderr=subprocess.DEVNULL,
    ).strip()
except Exception:
    raw = ""
items = [x for x in raw.split(",") if x]
if qsid not in items:
    if anchor and anchor in items:
        items.insert(items.index(anchor) + 1, qsid)
    else:
        items.append(qsid)
    subprocess.run(
        ["kwriteconfig6", "--notify", "--file", "plasmamobilerc", "--group", "QuickSettings", "--key", "enabledQuickSettings", ",".join(items)],
        check=False,
    )
PY
}

unregister_qs() {
    local qsid="$1"
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] QuickSetting - $qsid"
        return 0
    fi
    command -v kreadconfig6 >/dev/null 2>&1 || return 0
    command -v kwriteconfig6 >/dev/null 2>&1 || return 0
    local uid
    uid="$(id -u "$TARGET_USER" 2>/dev/null || echo "")"
    local env_prefix=""
    if [ -n "$uid" ] && [ -S "/run/user/$uid/bus" ]; then
        env_prefix="XDG_RUNTIME_DIR=/run/user/$uid DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$uid/bus "
    fi
    su -s /bin/sh "$TARGET_USER" -c "${env_prefix}python3 - '$qsid'" <<'PY' || true
import subprocess, sys
qsid = sys.argv[1]
try:
    raw = subprocess.check_output(
        ["kreadconfig6", "--file", "plasmamobilerc", "--group", "QuickSettings", "--key", "enabledQuickSettings"],
        text=True,
        stderr=subprocess.DEVNULL,
    ).strip()
except Exception:
    raw = ""
items = [x for x in raw.split(",") if x and x != qsid]
if raw or items:
    subprocess.run(
        ["kwriteconfig6", "--notify", "--file", "plasmamobilerc", "--group", "QuickSettings", "--key", "enabledQuickSettings", ",".join(items)],
        check=False,
    )
PY
}

install_apt_deps() {
    local mods=("$@")
    local pkgs=()
    local m
    for m in "${mods[@]}"; do
        case "$m" in
            telemetry|app-manager|mouse|nav|float-hub)
                pkgs+=(python3-pyqt6 python3-psutil) ;;
        esac
        case "$m" in
            camera)
                pkgs+=(v4l-utils gstreamer1.0-libcamera gir1.2-gtk-4.0 gir1.2-gst-plugins-base-1.0 python3-gi) ;;
            nav)
                pkgs+=(ydotool) ;;
            float-hub)
                pkgs+=(gir1.2-gtklayershell-0.1 libgtk-layer-shell0 gir1.2-gtk-3.0 python3-gi-cairo) ;;
            gaming)
                pkgs+=(squashfs-tools zstd curl vulkan-tools) ;;
        esac
    done
    [ ${#pkgs[@]} -gt 0 ] || return 0
    command -v apt-get >/dev/null 2>&1 || return 0
    local unique_pkgs=() missing=() p
    mapfile -t unique_pkgs < <(printf '%s\n' "${pkgs[@]}" | awk '!seen[$0]++')
    for p in "${unique_pkgs[@]}"; do
        dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "install ok installed" || missing+=("$p")
    done
    [ ${#missing[@]} -gt 0 ] || return 0
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] apt-get install -y ${missing[*]}"
        return 0
    fi
    log "Instalando dependencias de sistema faltantes: ${missing[*]}..."
    apt-get update -qq || true
    DEBIAN_FRONTEND=noninteractive apt-get install -y "${missing[@]}" || \
        log "Aviso: no se pudieron instalar algunos paquetes (${missing[*]}). Verifica conexión a internet."
}

ensure_i18n() {
    log "Instalando módulo multiidioma compartido (v60_i18n.py)..."
    run install -d -m 0755 "$PY_DIST"
    run install -m 0644 "$US/lib/python/v60_i18n.py" "$PY_DIST/v60_i18n.py"
}

refresh_desktop_cache() {
    if [ "$DRY_RUN" -eq 0 ]; then
        update-desktop-database /usr/share/applications 2>/dev/null || true
        update-desktop-database "$TARGET_HOME/.local/share/applications" 2>/dev/null || true
    fi
}

install_telemetry() {
    ensure_i18n
    log "Instalando Monitor V60..."
    run install -d -m 0755 /usr/local/bin /usr/share/applications
    run install -m 0755 "$US/bin/v60-telemetry.py" /usr/local/bin/v60-telemetry.py
    run install -m 0644 "$US/applications/system/v60-telemetry.desktop" /usr/share/applications/v60-telemetry.desktop
    refresh_desktop_cache
}

remove_telemetry() {
    log "Desinstalando Monitor V60..."
    run rm -f /usr/local/bin/v60-telemetry.py /usr/share/applications/v60-telemetry.desktop
    refresh_desktop_cache
}

install_camera() {
    ensure_i18n
    log "Instalando Cámara Pro V60..."
    run install -d -m 0755 /usr/local/bin /usr/share/applications
    run install -m 0755 "$US/bin/v60-camera.py" /usr/local/bin/v60-camera.py
    run install -m 0644 "$US/applications/system/v60-camera.desktop" /usr/share/applications/v60-camera.desktop
    refresh_desktop_cache
}

remove_camera() {
    log "Desinstalando Cámara Pro V60..."
    run rm -f /usr/local/bin/v60-camera.py /usr/share/applications/v60-camera.desktop
    refresh_desktop_cache
}

patch_constants_qml() {
    local qml="$PLASMA_SHELL_QML/Constants.qml"
    [ -f "$qml" ] || return 0
    cp -n "$qml" "${qml}.orig" 2>/dev/null || true
    python3 - "$qml" <<'PY' || true
import re, sys
p = sys.argv[1]
txt = open(p, "r", encoding="utf-8").read()
pat = r"(function\s+navigationPanelOnSide\s*\([^)]*\)\s*\{[^}]*?)return\s+false\s*;?"
new, n = re.subn(pat, r"\1return screenWidth > screenHeight && screenHeight <= 900;", txt, count=1, flags=re.S)
if n:
    open(p, "w", encoding="utf-8").write(new)
PY
}

install_nav() {
    ensure_i18n
    log "Instalando Navegación V60 + barra Android de 4 botones..."
    run install -d -m 0755 /usr/local/bin /usr/share/applications /etc/systemd/system
    run install -m 0755 "$US/bin/v60-nav-config.py" /usr/local/bin/v60-nav-config.py
    run install -m 0755 "$US/bin/v60-nav-back" /usr/local/bin/v60-nav-back
    run install -m 0644 "$US/applications/system/v60-nav-config.desktop" /usr/share/applications/v60-nav-config.desktop

    run install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" "$TARGET_HOME/.local/bin" "$TARGET_HOME/.config/systemd/user"
    run install -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" "$US/bin/v60-nav-backd.py" "$TARGET_HOME/.local/bin/v60-nav-backd.py"
    run install -m 0644 -o "$TARGET_USER" -g "$TARGET_GROUP" "$US/systemd/user/v60-nav-back.service" "$TARGET_HOME/.config/systemd/user/v60-nav-back.service"
    if [ "$DRY_RUN" -eq 0 ]; then
        sed -i "s|/home/mobian|$TARGET_HOME|g" "$TARGET_HOME/.config/systemd/user/v60-nav-back.service"
    fi

    if [ -f "$US/systemd/system/ydotoold.service" ]; then
        run install -m 0644 "$US/systemd/system/ydotoold.service" /etc/systemd/system/ydotoold.service
        as_user "systemctl --user mask --now ydotool.service" || true
        if [ "$IS_LIVE" -eq 1 ]; then
            run systemctl daemon-reload
            run systemctl enable --now ydotoold.service || true
        else
            run systemctl enable ydotoold.service || true
        fi
    fi

    if [ -d "$PLASMA_SHELL_QML" ] && [ -f "$US/plasma/mobileshell/NavigationPanel.qml" ]; then
        if [ "$DRY_RUN" -eq 0 ]; then
            cp -n "$PLASMA_SHELL_QML/NavigationPanel.qml" "$PLASMA_SHELL_QML/NavigationPanel.qml.orig" 2>/dev/null || true
            cp -n "$PLASMA_SHELL_QML/qmldir" "$PLASMA_SHELL_QML/qmldir.orig" 2>/dev/null || true
            install -m 0644 "$US/plasma/mobileshell/NavigationPanel.qml" "$PLASMA_SHELL_QML/NavigationPanel.qml"
            sed -i 's|^prefer :/org/kde/plasma/private/mobileshell/|#prefer :/org/kde/plasma/private/mobileshell/|' "$PLASMA_SHELL_QML/qmldir"
            patch_constants_qml
            if [ -f "$US/plasma/mobileshell/Panel.qml" ] && [ -f "$PLASMA_PANEL_QML" ]; then
                cp -n "$PLASMA_PANEL_QML" "${PLASMA_PANEL_QML}.orig" 2>/dev/null || true
                install -m 0644 "$US/plasma/mobileshell/Panel.qml" "$PLASMA_PANEL_QML"
            fi
            if [ -f "$US/plasma/mobileshell/AppLaunch.qml" ] && [ -f "$PLASMA_SHELL_QML/AppLaunch.qml" ]; then
                cp -n "$PLASMA_SHELL_QML/AppLaunch.qml" "$PLASMA_SHELL_QML/AppLaunch.qml.orig" 2>/dev/null || true
                install -m 0644 "$US/plasma/mobileshell/AppLaunch.qml" "$PLASMA_SHELL_QML/AppLaunch.qml"
            fi
        else
            echo "[dry-run] Instalar NavigationPanel.qml, Constants.qml, Panel.qml, AppLaunch.qml y ajustar qmldir"
        fi
    fi

    as_user "systemctl --user daemon-reload && systemctl --user enable --now v60-nav-back.service" || true
    refresh_desktop_cache
}

remove_nav() {
    log "Desinstalando Navegación V60..."
    as_user "systemctl --user disable --now v60-nav-back.service" || true
    run rm -f /usr/local/bin/v60-nav-config.py /usr/local/bin/v60-nav-back /usr/share/applications/v60-nav-config.desktop \
              "$TARGET_HOME/.local/bin/v60-nav-backd.py" "$TARGET_HOME/.config/systemd/user/v60-nav-back.service"
    if [ "$DRY_RUN" -eq 0 ]; then
        [ -f "$PLASMA_SHELL_QML/NavigationPanel.qml.orig" ] && mv -f "$PLASMA_SHELL_QML/NavigationPanel.qml.orig" "$PLASMA_SHELL_QML/NavigationPanel.qml"
        [ -f "$PLASMA_SHELL_QML/Constants.qml.orig" ] && mv -f "$PLASMA_SHELL_QML/Constants.qml.orig" "$PLASMA_SHELL_QML/Constants.qml"
        [ -f "$PLASMA_SHELL_QML/qmldir.orig" ] && mv -f "$PLASMA_SHELL_QML/qmldir.orig" "$PLASMA_SHELL_QML/qmldir"
        [ -f "${PLASMA_PANEL_QML}.orig" ] && mv -f "${PLASMA_PANEL_QML}.orig" "$PLASMA_PANEL_QML"
        [ -f "$PLASMA_SHELL_QML/AppLaunch.qml.orig" ] && mv -f "$PLASMA_SHELL_QML/AppLaunch.qml.orig" "$PLASMA_SHELL_QML/AppLaunch.qml"
    else
        echo "[dry-run] Restaurar NavigationPanel.qml, Constants.qml, qmldir, Panel.qml y AppLaunch.qml originales"
    fi
    as_user "systemctl --user daemon-reload" || true
    refresh_desktop_cache
}

install_app_manager() {
    ensure_i18n
    log "Instalando Gestor de Apps V60 y Compactador de Ventanas..."
    run install -d -m 0755 "$PY_DIST" /usr/local/bin /usr/share/applications
    run install -m 0644 "$US/lib/python/v60_phoc_common.py" "$PY_DIST/v60_phoc_common.py"
    run install -m 0755 "$US/bin/v60-app-manager.py" /usr/local/bin/v60-app-manager.py
    run install -m 0755 "$US/bin/v60-phoc-ctl" /usr/local/bin/v60-phoc-ctl
    run install -m 0755 "$US/bin/v60-phoc-exec" /usr/local/bin/v60-phoc-exec
    run install -m 0644 "$US/applications/system/v60-app-manager.desktop" /usr/share/applications/v60-app-manager.desktop

    run install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" \
        "$TARGET_HOME/.local/bin" "$TARGET_HOME/.config/systemd/user"
    run install -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" "$US/bin/v60-phoc-fitd.py" "$TARGET_HOME/.local/bin/v60-phoc-fitd.py"
    run install -m 0644 -o "$TARGET_USER" -g "$TARGET_GROUP" "$US/systemd/user/v60-phoc-fit.service" "$TARGET_HOME/.config/systemd/user/v60-phoc-fit.service"
    if [ "$DRY_RUN" -eq 0 ]; then
        sed -i "s|/home/mobian|$TARGET_HOME|g" "$TARGET_HOME/.config/systemd/user/v60-phoc-fit.service"
    fi
    as_user "systemctl --user daemon-reload && systemctl --user enable --now v60-phoc-fit.service" || true
    refresh_desktop_cache
}

remove_app_manager() {
    log "Desinstalando Gestor de Apps V60..."
    as_user "/usr/local/bin/v60-phoc-ctl off || true"
    as_user "systemctl --user disable --now v60-phoc-fit.service || true"
    run rm -f /usr/local/bin/v60-app-manager.py /usr/local/bin/v60-phoc-ctl /usr/local/bin/v60-phoc-exec \
              "$PY_DIST/v60_phoc_common.py" /usr/share/applications/v60-app-manager.desktop \
              "$TARGET_HOME/.local/bin/v60-phoc-fitd.py" "$TARGET_HOME/.config/systemd/user/v60-phoc-fit.service"
    as_user "systemctl --user daemon-reload" || true
    refresh_desktop_cache
}

install_mouse() {
    ensure_i18n
    log "Instalando Modo Ratón V60..."
<<<<<<< HEAD
    run install -d -m 0755 /usr/local/bin /usr/local/sbin /etc/systemd/system /etc/polkit-1/rules.d
    run rm -f "$TARGET_HOME/mouse_touch.py"
    run install -m 0755 -o root -g root "$US/bin/mouse_touch.py" /usr/local/sbin/mouse_touch.py
    run install -m 0755 "$US/bin/v60-mouse-ctl" /usr/local/bin/v60-mouse-ctl
    run install -m 0755 "$US/bin/v60-mouse-config.py" /usr/local/bin/v60-mouse-config.py
    if [ "$DRY_RUN" -eq 0 ]; then
        sed -e "/^\[Service\]/a Environment=V60_USER=$TARGET_USER" \
            "$US/systemd/system/v60-mouse.service" > /etc/systemd/system/v60-mouse.service
        chmod 0644 /etc/systemd/system/v60-mouse.service
        sed -e "s|\"mobian\"|\"$TARGET_USER\"|g" \
            "$US/polkit/50-mouse-touch.rules" > /etc/polkit-1/rules.d/50-mouse-touch.rules
        chmod 0644 /etc/polkit-1/rules.d/50-mouse-touch.rules
    else
        echo "[dry-run] Instalar v60-mouse.service y 50-mouse-touch.rules adaptados a $TARGET_USER"
=======
    run install -d -m 0755 /usr/local/bin /etc/systemd/system /etc/polkit-1/rules.d
    run install -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" "$US/bin/mouse_touch.py" "$TARGET_HOME/mouse_touch.py"
    run install -m 0755 "$US/bin/v60-mouse-ctl" /usr/local/bin/v60-mouse-ctl
    run install -m 0755 "$US/bin/v60-mouse-config.py" /usr/local/bin/v60-mouse-config.py
    if [ "$DRY_RUN" -eq 0 ]; then
        sed -e "s|/home/mobian|$TARGET_HOME|g" \
            -e "/^\[Service\]/a Environment=V60_USER=$TARGET_USER" \
            "$US/systemd/system/v60-mouse.service" > /etc/systemd/system/v60-mouse.service
        chmod 0644 /etc/systemd/system/v60-mouse.service
        sed -e "s|/home/mobian|$TARGET_HOME|g" \
            -e "s|\"mobian\"|\"$TARGET_USER\"|g" \
            "$US/polkit/50-mouse-touch.rules" > /etc/polkit-1/rules.d/50-mouse-touch.rules
        chmod 0644 /etc/polkit-1/rules.d/50-mouse-touch.rules
    else
        echo "[dry-run] Instalar v60-mouse.service y 50-mouse-touch.rules adaptados a $TARGET_USER ($TARGET_HOME)"
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
    fi

    run install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" "$TARGET_HOME/.local/share/applications"
    run install -m 0644 -o "$TARGET_USER" -g "$TARGET_GROUP" "$US/applications/user/v60-mouse.desktop" "$TARGET_HOME/.local/share/applications/v60-mouse.desktop"

    run install -d -m 0755 /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60mouse/contents/ui
    run install -m 0644 "$US/plasma/quicksettings/org.kde.plasma.quicksetting.v60mouse/metadata.json" \
        /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60mouse/metadata.json
    run install -m 0644 "$US/plasma/quicksettings/org.kde.plasma.quicksetting.v60mouse/contents/ui/main.qml" \
        /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60mouse/contents/ui/main.qml

    register_qs "org.kde.plasma.quicksetting.v60mouse" "org.kde.plasma.quicksetting.waydroid"
    if [ "$IS_LIVE" -eq 1 ]; then
        run systemctl daemon-reload
        run systemctl enable --now v60-mouse.service || true
    else
        run systemctl enable v60-mouse.service || true
    fi
    refresh_desktop_cache
}

remove_mouse() {
    log "Desinstalando Modo Ratón V60..."
    if [ "$IS_LIVE" -eq 1 ]; then
        run systemctl disable --now v60-mouse.service || true
    else
        run systemctl disable v60-mouse.service || true
    fi
    unregister_qs "org.kde.plasma.quicksetting.v60mouse"
<<<<<<< HEAD
    run rm -f "$TARGET_HOME/mouse_touch.py" /usr/local/sbin/mouse_touch.py /usr/local/bin/v60-mouse-ctl /usr/local/bin/v60-mouse-config.py \
=======
    run rm -f "$TARGET_HOME/mouse_touch.py" /usr/local/bin/v60-mouse-ctl /usr/local/bin/v60-mouse-config.py \
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
              /etc/systemd/system/v60-mouse.service /etc/polkit-1/rules.d/50-mouse-touch.rules \
              "$TARGET_HOME/.local/share/applications/v60-mouse.desktop"
    run rm -rf /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60mouse
    [ "$IS_LIVE" -eq 1 ] && run systemctl daemon-reload || true
    refresh_desktop_cache
}

install_float_hub() {
    ensure_i18n
    log "Instalando V60 Hub Flotante..."
    run install -d -m 0755 "$PY_DIST" /usr/local/bin
    run install -m 0644 "$US/lib/python/v60_hub_common.py" "$PY_DIST/v60_hub_common.py"
    run install -m 0755 "$US/bin/v60-float-hub.py" /usr/local/bin/v60-float-hub.py
    run install -m 0755 "$US/bin/v60-float-hub-ctl" /usr/local/bin/v60-float-hub-ctl

    run install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" \
        "$TARGET_HOME/.local/bin" "$TARGET_HOME/.config/systemd/user" "$TARGET_HOME/.local/share/applications"
    run rm -f "$TARGET_HOME/.local/bin/v60-float-hub.py"
    run install -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" "$US/bin/v60-float-hubd.py" "$TARGET_HOME/.local/bin/v60-float-hubd.py"
    run install -m 0644 -o "$TARGET_USER" -g "$TARGET_GROUP" "$US/systemd/user/v60-float-hub.service" "$TARGET_HOME/.config/systemd/user/v60-float-hub.service"
    if [ "$DRY_RUN" -eq 0 ]; then
        sed -i "s|/home/mobian|$TARGET_HOME|g" "$TARGET_HOME/.config/systemd/user/v60-float-hub.service"
    fi
    run install -m 0644 -o "$TARGET_USER" -g "$TARGET_GROUP" "$US/applications/user/v60-float-hub.desktop" "$TARGET_HOME/.local/share/applications/v60-float-hub.desktop"

    run install -d -m 0755 /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60hub/contents/ui
    run install -m 0644 "$US/plasma/quicksettings/org.kde.plasma.quicksetting.v60hub/metadata.json" \
        /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60hub/metadata.json
    run install -m 0644 "$US/plasma/quicksettings/org.kde.plasma.quicksetting.v60hub/contents/ui/main.qml" \
        /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60hub/contents/ui/main.qml
    install_sudoer "$US/sudoers/v60-perf" "v60-perf"

    register_qs "org.kde.plasma.quicksetting.v60hub" "org.kde.plasma.quicksetting.v60mouse"
    as_user "systemctl --user daemon-reload" || true
    refresh_desktop_cache
}

remove_float_hub() {
    log "Desinstalando V60 Hub Flotante..."
    as_user "/usr/local/bin/v60-float-hub-ctl off || true"
    as_user "systemctl --user disable --now v60-float-hub.service || true"
    unregister_qs "org.kde.plasma.quicksetting.v60hub"
    run rm -f /usr/local/bin/v60-float-hub.py /usr/local/bin/v60-float-hub-ctl \
              "$PY_DIST/v60_hub_common.py" "$TARGET_HOME/.local/bin/v60-float-hubd.py" \
              "$TARGET_HOME/.config/systemd/user/v60-float-hub.service" "$TARGET_HOME/.local/share/applications/v60-float-hub.desktop"
    run rm -rf /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60hub
    as_user "systemctl --user daemon-reload" || true
    refresh_desktop_cache
}

install_autorotate_dock() {
    log "Instalando utilidades de Escala y DisplayPort/HDMI Dock (rotación nativa KWin)..."
    run install -d -m 0755 /usr/local/bin /usr/local/sbin /etc/sudoers.d /etc/udev/rules.d
    for f in v60-hdmi-dock v60-dp-mode v60-scale v60-perf; do
        run install -m 0755 "$US/bin/$f" "/usr/local/bin/$f"
    done
    run install -m 0755 "$US/sbin/v60-waydroid-sync" /usr/local/sbin/v60-waydroid-sync
    install_sudoer "$US/sudoers/v60-sensor-dock" "v60-sensor-dock"
    install_sudoer "$US/sudoers/v60-waydroid-sync" "v60-waydroid-sync"

    for r in 60-v60-dp-power.rules 60-v60-usb-hub-power.rules; do
        [ -f "$US/udev/optional/$r" ] && run install -m 0644 "$US/udev/optional/$r" "/etc/udev/rules.d/$r"
    done

    run install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" "$TARGET_HOME/.config/systemd/user"
    run install -m 0644 -o "$TARGET_USER" -g "$TARGET_GROUP" "$US/systemd/user/v60-hdmi-dock.service" "$TARGET_HOME/.config/systemd/user/v60-hdmi-dock.service"

    run install -d -m 0755 /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale/contents/ui
    run install -m 0644 "$US/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale/metadata.json" \
        /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale/metadata.json
    run install -m 0644 "$US/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale/contents/ui/main.qml" \
        /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale/contents/ui/main.qml
    register_qs "org.kde.plasma.quicksetting.v60scale" "org.kde.plasma.quicksetting.mobiledata"
    as_user "systemctl --user disable --now v60-autorotate.service 2>/dev/null || true; systemctl --user daemon-reload && systemctl --user enable --now v60-hdmi-dock.service" || true
}

remove_autorotate_dock() {
<<<<<<< HEAD
    log "Desinstalando utilidades opcionales de Escala y DisplayPort/HDMI Dock (conservando binarios base)..."
    unregister_qs "org.kde.plasma.quicksetting.v60scale"
    run rm -f /etc/sudoers.d/v60-sensor-dock \
              /etc/udev/rules.d/60-v60-dp-power.rules /etc/udev/rules.d/60-v60-usb-hub-power.rules
=======
    log "Desinstalando utilidades de Escala y DisplayPort/HDMI Dock..."
    as_user "systemctl --user disable --now v60-hdmi-dock.service" || true
    unregister_qs "org.kde.plasma.quicksetting.v60scale"
    run rm -f /usr/local/bin/v60-hdmi-dock \
              /usr/local/bin/v60-dp-mode /usr/local/bin/v60-scale /usr/local/bin/v60-perf \
              /usr/local/sbin/v60-waydroid-sync /etc/sudoers.d/v60-sensor-dock /etc/sudoers.d/v60-waydroid-sync \
              /etc/udev/rules.d/60-v60-dp-power.rules /etc/udev/rules.d/60-v60-usb-hub-power.rules \
              "$TARGET_HOME/.config/systemd/user/v60-hdmi-dock.service"
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
    run rm -rf /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale
    as_user "systemctl --user daemon-reload" || true
}

install_gaming() {
    log "Instalando módulo opcional Gaming (Steam wrapper, Turnip, Box64, ZRAM 1.5x, swapfile)..."
    run install -d -m 0755 /usr/local/bin /usr/share/applications /etc/profile.d /etc/udev/rules.d /etc/modules-load.d /etc/systemd/zram-generator.conf.d
    run install -m 0755 "$US/bin/steam" /usr/local/bin/steam
    for f in steam.desktop steam-bigpicture.desktop; do
        [ -f "$US/applications/system/$f" ] && run install -m 0644 "$US/applications/system/$f" "/usr/share/applications/$f"
    done

    run install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" \
        "$TARGET_HOME/.local/share/applications" "$TARGET_HOME/.local/lib"
    if [ -f "$US/applications/user/fex-steam.desktop" ]; then
        run install -m 0644 -o "$TARGET_USER" -g "$TARGET_GROUP" "$US/applications/user/fex-steam.desktop" "$TARGET_HOME/.local/share/applications/fex-steam.desktop"
    fi

    if [ -d "$US/icons" ]; then
        run install -d -m 0755 /usr/share/icons/hicolor/scalable/apps
        run install -m 0644 "$US/icons/"*.svg /usr/share/icons/hicolor/scalable/apps/
        [ "$DRY_RUN" -eq 0 ] && gtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true
    fi

    run install -m 0644 -o "$TARGET_USER" -g "$TARGET_GROUP" "$US/gaming/steam_filedialog_fix.c" "$TARGET_HOME/.local/lib/steam_filedialog_fix.c"
    if [ "$DRY_RUN" -eq 0 ] && command -v gcc >/dev/null 2>&1; then
        gcc -shared -fPIC -O2 "$TARGET_HOME/.local/lib/steam_filedialog_fix.c" -ldl -lpthread -o "$TARGET_HOME/.local/lib/steam_filedialog_fix.so"
        chown "$TARGET_USER:$TARGET_GROUP" "$TARGET_HOME/.local/lib/steam_filedialog_fix.so"
    fi

    run install -m 0644 "$US/profile.d/turnip-gaming.sh" /etc/profile.d/turnip-gaming.sh
    local turnip_tar=""
    for cand in "$REPO_DIR/turnip-v60-819.tar.gz" "$TARGET_HOME/turnip-v60-819.tar.gz" "/tmp/turnip-v60-819.tar.gz" "/root/turnip-v60-819.tar.gz"; do
        if [ -f "$cand" ]; then
            turnip_tar="$cand"
            break
        fi
    done
    if [ -n "$turnip_tar" ] && [ -f "$US/turnip-v819/install.sh" ]; then
        if [ "$DRY_RUN" -eq 1 ]; then
            echo "[dry-run] bash $US/turnip-v819/install.sh $turnip_tar"
        else
            bash "$US/turnip-v819/install.sh" "$turnip_tar"
        fi
    elif [ -f /opt/turnip-v60-819/lib/libvulkan_freedreno.so ] && [ "$DRY_RUN" -eq 0 ]; then
        mkdir -p /etc/vulkan/icd.d
        cat << 'JSONEOF' > /etc/vulkan/icd.d/00-turnip-v60-819.json
{
    "ICD": {
        "api_version": "1.4.370",
        "library_arch": "64",
        "library_path": "/opt/turnip-v60-819/lib/libvulkan_freedreno.so"
    },
    "file_format_version": "1.0.1"
}
JSONEOF
    else
        log "Nota: para Vulkan Turnip v819 optimizado (Adreno 650), compila userspace/turnip-v819/build-pc.sh en PC e instala con userspace/turnip-v819/install.sh."
    fi

    local armada_tar=""
    for cand in "$REPO_DIR/armada-gaming.tar.zst" "$TARGET_HOME/armada-gaming.tar.zst" "$TARGET_HOME/armada-gaming-pack/armada-gaming.tar.zst" "/tmp/armada-gaming.tar.zst"; do
        if [ -f "$cand" ]; then
            armada_tar="$cand"
            break
        fi
    done
    if [ -n "$armada_tar" ] && [ -x "$REPO_DIR/scripts/install-armada-gaming.sh" ]; then
        if [ "$DRY_RUN" -eq 1 ]; then
            echo "[dry-run] bash $REPO_DIR/scripts/install-armada-gaming.sh $armada_tar"
        else
            su -s /bin/bash "$TARGET_USER" -c "bash '$REPO_DIR/scripts/install-armada-gaming.sh' '$armada_tar'" || true
        fi
    fi
    run install -m 0644 "$US/profile.d/xbox-sdl2.sh" /etc/profile.d/xbox-sdl2.sh
    run install -m 0644 "$US/gaming/udev/99-xbox-controller.rules" /etc/udev/rules.d/99-xbox-controller.rules
    run install -m 0644 "$US/gaming/modules-load.d/joydev.conf" /etc/modules-load.d/joydev.conf

    if command -v box64 >/dev/null 2>&1 || [ -x /usr/local/bin/box64 ]; then
        run install -d -m 0755 /etc/binfmt.d
        run install -m 0644 "$US/gaming/box64/binfmt.d/"*.conf /etc/binfmt.d/
        run install -m 0644 "$US/gaming/box64/box64.box64rc" /etc/box64.box64rc
    fi

    run install -m 0644 "$US/systemd/zram-generator.conf.d/99-steam.conf" /etc/systemd/zram-generator.conf.d/99-steam.conf
    if [ ! -f /swapfile-ufs ]; then
        local make_swap="s"
        if [ -t 0 ] && [ "$DRY_RUN" -eq 0 ]; then
            read -r -p "¿Crear /swapfile-ufs de 8 GB en almacenamiento UFS para juegos pesados? [S/n]: " make_swap
        fi
        case "${make_swap:-s}" in
            [nN]*) log "Creación de /swapfile-ufs omitida por el usuario." ;;
            *)
                if [ "$DRY_RUN" -eq 1 ]; then
                    echo "[dry-run] Crear /swapfile-ufs (8192 MB) + mkswap + añadir a /etc/fstab"
                else
                    dd if=/dev/zero of=/swapfile-ufs bs=1M count=8192 status=progress
                    chmod 600 /swapfile-ufs
                    mkswap /swapfile-ufs
                    grep -q "/swapfile-ufs" /etc/fstab || echo '/swapfile-ufs none swap sw,pri=10 0 0' >> /etc/fstab
                    swapon -p 10 /swapfile-ufs 2>/dev/null || true
                fi ;;
        esac
    fi

    if [ "$IS_LIVE" -eq 1 ] && [ "$DRY_RUN" -eq 0 ]; then
        udevadm control --reload-rules && udevadm trigger --subsystem-match=input || true
        swapoff /dev/zram0 2>/dev/null || true
        systemctl restart systemd-zram-setup@zram0.service 2>/dev/null || true
        systemctl start dev-zram0.swap 2>/dev/null || true
    fi
    refresh_desktop_cache
}

remove_gaming() {
    log "Desinstalando módulo opcional Gaming..."
    run rm -f /usr/local/bin/steam /usr/share/applications/steam.desktop /usr/share/applications/steam-bigpicture.desktop \
              "$TARGET_HOME/.local/share/applications/fex-steam.desktop" \
              /usr/share/icons/hicolor/scalable/apps/steam.svg /usr/share/icons/hicolor/scalable/apps/steam-bigpicture.svg \
              "$TARGET_HOME/.local/lib/steam_filedialog_fix.c" "$TARGET_HOME/.local/lib/steam_filedialog_fix.so" \
              /etc/profile.d/turnip-gaming.sh /etc/profile.d/xbox-sdl2.sh \
<<<<<<< HEAD
              /usr/local/bin/turnip-819 /etc/drirc.d/00-turnip-v60.conf /etc/vulkan/icd.d/00-turnip-v60-819.json \
=======
              /usr/local/bin/turnip-819 /etc/drirc.d/00-turnip-v60.conf \
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
              /etc/udev/rules.d/99-xbox-controller.rules /etc/modules-load.d/joydev.conf \
              /etc/binfmt.d/box32.conf /etc/binfmt.d/box64.conf /etc/box64.box64rc \
              /etc/systemd/zram-generator.conf.d/99-steam.conf
    run rm -rf /opt/turnip-v60-819
    if [ -f /swapfile-ufs ]; then
        log "Nota: /swapfile-ufs se conserva por seguridad; para borrarlo manualmente ejecuta: sudo swapoff /swapfile-ufs && sudo rm -f /swapfile-ufs"
    fi
    refresh_desktop_cache
}

install_es_keyboard() {
    log "Instalando teclado virtual español personalizado (es_ES)..."
<<<<<<< HEAD
    if [ "$DRY_RUN" -eq 0 ] && command -v apt-get >/dev/null 2>&1; then
        dpkg-query -W -f='${Status}' hunspell-es 2>/dev/null | grep -q "install ok installed" || \
            DEBIAN_FRONTEND=noninteractive apt-get install -y -qq hunspell-es >/dev/null 2>&1 || true
    fi
=======
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
    run install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" \
        "$TARGET_HOME/.config/environment.d" \
        "$TARGET_HOME/.local/share/plasma/keyboard/layouts/es_ES" \
        "$TARGET_HOME/.local/share/applications"

    if [ "$DRY_RUN" -eq 0 ]; then
        sed "s|/home/mobian|$TARGET_HOME|g" "$US/plasma/keyboard/environment.d/90-plasma-keyboard.conf" \
            > "$TARGET_HOME/.config/environment.d/90-plasma-keyboard.conf"
        chown "$TARGET_USER:$TARGET_GROUP" "$TARGET_HOME/.config/environment.d/90-plasma-keyboard.conf"
        chmod 0644 "$TARGET_HOME/.config/environment.d/90-plasma-keyboard.conf"

        sed "s|/home/mobian|$TARGET_HOME|g" "$US/plasma/keyboard/org.kde.plasma.keyboard.desktop" \
            > "$TARGET_HOME/.local/share/applications/org.kde.plasma.keyboard.desktop"
        chown "$TARGET_USER:$TARGET_GROUP" "$TARGET_HOME/.local/share/applications/org.kde.plasma.keyboard.desktop"
        chmod 0644 "$TARGET_HOME/.local/share/applications/org.kde.plasma.keyboard.desktop"

        cp -a "$US/plasma/keyboard/layouts/"* "$TARGET_HOME/.local/share/plasma/keyboard/layouts/"
        chown -R "$TARGET_USER:$TARGET_GROUP" "$TARGET_HOME/.local/share/plasma/keyboard"

        KB_ES="/usr/share/plasma/keyboard/org.kde.plasma.keyboard/layouts/es_ES"
        if [ -d "$KB_ES" ]; then
            ln -sf /usr/share/qt6/qml/QtQuick/VirtualKeyboard/Layouts/fallback/dialpad.fallback "$KB_ES/dialpad.fallback" 2>/dev/null || true
            ln -sf /usr/share/qt6/qml/QtQuick/VirtualKeyboard/Layouts/fallback/digits.fallback "$KB_ES/digits.fallback" 2>/dev/null || true
            ln -sf /usr/share/qt6/qml/QtQuick/VirtualKeyboard/Layouts/fallback/handwriting.qml "$KB_ES/handwriting.qml" 2>/dev/null || true
            ln -sf /usr/share/qt6/qml/QtQuick/VirtualKeyboard/Layouts/fallback/numbers.fallback "$KB_ES/numbers.fallback" 2>/dev/null || true
        fi
    else
        echo "[dry-run] Instalar layout es_ES de Plasma Keyboard en $TARGET_HOME"
    fi
    refresh_desktop_cache
}

remove_es_keyboard() {
    log "Desinstalando teclado virtual español personalizado (es_ES)..."
    run rm -f "$TARGET_HOME/.config/environment.d/90-plasma-keyboard.conf" \
              "$TARGET_HOME/.local/share/applications/org.kde.plasma.keyboard.desktop"
    run rm -rf "$TARGET_HOME/.local/share/plasma/keyboard/layouts/es_ES"
    refresh_desktop_cache
}

expand_targets() {
    local out=() t
    for t in "$@"; do
        case "$t" in
            apps)       out+=(telemetry camera nav app-manager mouse float-hub) ;;
            essentials) out+=(telemetry nav app-manager) ;;
            touch)      out+=(mouse float-hub) ;;
            all)        out+=(telemetry camera nav app-manager mouse float-hub autorotate-dock) ;;
            monitor)    out+=(telemetry) ;;
            telemetry|camera|nav|app-manager|mouse|float-hub|autorotate-dock|gaming|es-keyboard) out+=("$t") ;;
            *) echo "Módulo o pack desconocido: $t" >&2; usage; exit 2 ;;
        esac
    done
    printf '%s\n' "${out[@]}" | awk '!seen[$0]++'
}

status_mark() {
    [ -e "$1" ] && echo "INSTALADO" || echo "no instalado"
}

show_list() {
    cat <<EOF
Usuario destino: $TARGET_USER ($TARGET_HOME)

Módulos opcionales individuales:
  telemetry       [$(status_mark /usr/local/bin/v60-telemetry.py)] Monitor en tiempo real V60
  camera          [$(status_mark /usr/local/bin/v60-camera.py)] Cámara Pro V60 (3 lentes, VCM, ISO/exp, Flash, MP4 Venus)
  nav             [$(status_mark /usr/local/bin/v60-nav-config.py)] Navegación Atrás + barra 4 botones Android
  app-manager     [$(status_mark /usr/local/bin/v60-app-manager.py)] Gestor de Apps, RAM, cachés y Compactador de Ventanas
  mouse           [$(status_mark /usr/local/bin/v60-mouse-config.py)] Modo Ratón táctil + QuickSetting
  float-hub       [$(status_mark /usr/local/bin/v60-float-hub.py)] Hub Flotante Wayland + mando virtual + QuickSetting
  autorotate-dock [$(status_mark /usr/local/bin/v60-hdmi-dock)] Escala y DP/HDMI Dock (rotación nativa KWin)
  gaming          [$(status_mark /usr/local/bin/steam)] Wrapper Steam, Turnip, Box64, ZRAM 1.5x y swapfile
  es-keyboard     [$(status_mark "$TARGET_HOME/.local/share/plasma/keyboard/layouts/es_ES/main.qml")] Teclado virtual español (es_ES)

Packs disponibles:
  apps            telemetry + camera + nav + app-manager + mouse + float-hub
  essentials      telemetry + nav + app-manager
  touch           mouse + float-hub
  all             apps + autorotate-dock
EOF
}

interactive_menu() {
    show_list
    echo ""
    echo "Elige una opción:"
    echo "  1) Instalar pack completo de apps (apps)"
    echo "  2) Instalar pack esencial (essentials)"
    echo "  3) Instalar pack táctil (touch)"
    echo "  4) Instalar todo apps + rotación y DP dock (all)"
    echo "  5) Instalar módulo opcional Gaming (gaming)"
    echo "  6) Instalar teclado virtual español es_ES (es-keyboard)"
    echo "  7) Elegir módulos individuales"
    echo "  8) Salir"
    read -r -p "Opción [1-8]: " opt
    case "$opt" in
        1) TARGETS=(apps); ACTION="install" ;;
        2) TARGETS=(essentials); ACTION="install" ;;
        3) TARGETS=(touch); ACTION="install" ;;
        4) TARGETS=(all); ACTION="install" ;;
        5) TARGETS=(gaming); ACTION="install" ;;
        6) TARGETS=(es-keyboard); ACTION="install" ;;
        7)
            read -r -p "Escribe módulos separados por espacio (ej: mouse float-hub gaming): " -a TARGETS
            ACTION="install" ;;
        *) exit 0 ;;
    esac
}

if [ "$ACTION" = "list" ]; then
    show_list
    exit 0
fi

if [ "$ACTION" = "interactive" ]; then
    interactive_menu
fi

if [ ${#TARGETS[@]} -eq 0 ]; then
    usage
    exit 2
fi

require_root "$@"
RESOLVED=($(expand_targets "${TARGETS[@]}"))

if [ "$ACTION" = "install" ]; then
    install_apt_deps "${RESOLVED[@]}"
fi

for mod in "${RESOLVED[@]}"; do
    if [ "$ACTION" = "install" ]; then
        case "$mod" in
            telemetry)       install_telemetry ;;
            camera)          install_camera ;;
            nav)             install_nav ;;
            app-manager)     install_app_manager ;;
            mouse)           install_mouse ;;
            float-hub)       install_float_hub ;;
            autorotate-dock) install_autorotate_dock ;;
            gaming)          install_gaming ;;
            es-keyboard)     install_es_keyboard ;;
        esac
    else
        case "$mod" in
            telemetry)       remove_telemetry ;;
            camera)          remove_camera ;;
            nav)             remove_nav ;;
            app-manager)     remove_app_manager ;;
            mouse)           remove_mouse ;;
            float-hub)       remove_float_hub ;;
            autorotate-dock) remove_autorotate_dock ;;
            gaming)          remove_gaming ;;
            es-keyboard)     remove_es_keyboard ;;
        esac
    fi
done

if printf '%s\n' "${RESOLVED[@]}" | grep -qE '^(nav|mouse|float-hub|autorotate-dock)$'; then
    log "Nota: Si añadiste o quitaste botones de barra/QuickSettings, reinicia Plasma con:"
    log "  systemctl --user restart plasma-plasmashell.service"
fi
log "Completado ($ACTION): ${RESOLVED[*]}"
