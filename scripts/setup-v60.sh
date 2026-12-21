#!/usr/bin/env bash
set -euo pipefail

# Instalador único de configuración, drivers y verificación para LG V60 ThinQ (LM-V600TM / timelm)
# Uso tras flashear por fastboot y clonar el repositorio en Mobian:
#   sudo ./scripts/setup-v60.sh

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET_USER="${SUDO_USER:-mobian}"
if [ "$TARGET_USER" = "root" ] && id -u mobian >/dev/null 2>&1; then
    TARGET_USER="mobian"
fi
TARGET_HOME="$(eval echo "~$TARGET_USER")"
KVER="$(uname -r)"

if [ "$(id -u)" -ne 0 ]; then
    echo "Ejecuta este script como root: sudo $0" >&2
    exit 1
fi

echo "=================================================================="
echo "  LG V60 ThinQ (timelm) — Configuración automática (Mobian limpio)"
echo "  Usuario: $TARGET_USER | Kernel: $KVER"
echo "=================================================================="

echo ""
echo "=== [1/4] Comprobando dependencias base e instalando módulos del kernel ==="
if command -v apt-get >/dev/null 2>&1; then
    BASE_MISSING=()
    command -v zstd >/dev/null 2>&1 || BASE_MISSING+=(zstd)
    command -v iw >/dev/null 2>&1 || BASE_MISSING+=(iw)
    command -v curl >/dev/null 2>&1 || BASE_MISSING+=(curl)
<<<<<<< HEAD
    command -v v4l2-ctl >/dev/null 2>&1 || BASE_MISSING+=(v4l-utils)
    command -v pactl >/dev/null 2>&1 || BASE_MISSING+=(pulseaudio-utils)
    python3 -c "import PyQt6" >/dev/null 2>&1 || BASE_MISSING+=(python3-pyqt6)
    # Asegurar que libcamera-ipa coincide con libcamera0.8+ para SoftISP (camaras V60)
    if ! [ -f /usr/lib/aarch64-linux-gnu/libcamera/ipa/ipa_softisp.so ] && ! [ -f /usr/lib/aarch64-linux-gnu/libcamera/ipa/ipa_soft_simple.so ]; then
        BASE_MISSING+=(libcamera-ipa)
    elif dpkg-query -W -f='${Version}\n' libcamera0.8 >/dev/null 2>&1 && [ ! -f /usr/lib/aarch64-linux-gnu/libcamera/ipa/ipa_softisp.so ]; then
        BASE_MISSING+=(libcamera-ipa)
    fi
=======
    python3 -c "import PyQt6" >/dev/null 2>&1 || BASE_MISSING+=(python3-pyqt6)
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
    if [ ${#BASE_MISSING[@]} -gt 0 ]; then
        echo "  -> Instalando paquetes faltantes: ${BASE_MISSING[*]}..."
        apt-get update -qq || true
        DEBIAN_FRONTEND=noninteractive apt-get install -y "${BASE_MISSING[@]}" || \
            echo "  -> AVISO: no se pudieron instalar ${BASE_MISSING[*]} (¿sin conexión?)"
    fi
fi
if [ ! -d "/lib/modules/$KVER/kernel" ]; then
    MOD_TAR=""
    for cand in \
        "$REPO_DIR/kernel-modules-"*"-timelm.tar.zst" \
        "$REPO_DIR/release-out/kernel-modules-"*"-timelm.tar.zst" \
        "$TARGET_HOME/kernel-modules-"*"-timelm.tar.zst" \
        "$TARGET_HOME/Downloads/kernel-modules-"*"-timelm.tar.zst" \
        "$TARGET_HOME/Descargas/kernel-modules-"*"-timelm.tar.zst"; do
        if [ -f "$cand" ]; then
            MOD_TAR="$cand"
            break
        fi
    done
    if [ -n "$MOD_TAR" ]; then
        echo "  -> Extrayendo $MOD_TAR en / ..."
        tar --zstd -xf "$MOD_TAR" -C /
        for d in /lib/modules/*; do
            [ -d "$d" ] && depmod -a "$(basename "$d")" 2>/dev/null || true
        done
    else
        echo "  -> AVISO: No se encontró kernel-modules-*-timelm.tar.zst (si ya están instalados, continúa)."
    fi
else
    depmod -a "$KVER" 2>/dev/null || true
    echo "  -> Módulos OK para $KVER"
fi

echo ""
echo "=== [2/4] Extrayendo firmware stock, sensores (sns) y EFS reales (solo lectura) ==="
if [ -x "$REPO_DIR/scripts/extract-stock-firmware.sh" ]; then
    "$REPO_DIR/scripts/extract-stock-firmware.sh" --slot a || true
fi

echo ""
echo "=== [3/4] Instalando base limpia y enlazando todos los drivers ==="
"$REPO_DIR/scripts/install-userspace.sh" --core-only --user "$TARGET_USER"

echo ""
echo "=== [4/4] Verificación rápida del sistema ==="
echo "  Kernel      : $(uname -r)"
echo "  CPU max     : $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq 2>/dev/null) / $(cat /sys/devices/system/cpu/cpu4/cpufreq/scaling_max_freq 2>/dev/null) / $(cat /sys/devices/system/cpu/cpu7/cpufreq/scaling_max_freq 2>/dev/null)"
echo "  Wi-Fi PS    : $(iw dev 2>/dev/null | awk '/Interface/{i=$2} END{print i}' | xargs -r -I{} iw dev {} get power_save 2>/dev/null || echo N/A)"
echo "  Failed units: $(systemctl --failed --no-legend 2>/dev/null | wc -l)"
echo "  Acelerómetro: $(busctl get-property net.hadess.SensorProxy /net/hadess/SensorProxy net.hadess.SensorProxy HasAccelerometer 2>/dev/null || echo pendiente)"
echo "  Módem       : $(timeout 5 mmcli -L 2>/dev/null | tr '\n' ' ' || echo pendiente)"
if id -u "$TARGET_USER" >/dev/null 2>&1; then
    UID_T="$(id -u "$TARGET_USER")"
    if [ -S "/run/user/$UID_T/bus" ]; then
        SINK="$(sudo -u "$TARGET_USER" XDG_RUNTIME_DIR="/run/user/$UID_T" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$UID_T/bus" pactl info 2>/dev/null | awk -F': ' '/Default Sink/{print $2}')"
        echo "  Audio sink  : ${SINK:-N/A}"
    fi
fi
if command -v vulkaninfo >/dev/null 2>&1; then
    echo "  Vulkan GPU  : $(vulkaninfo --summary 2>/dev/null | awk -F'= ' '/deviceName/{print $2; exit}' || echo N/A)"
fi

if [ -t 0 ]; then
    echo ""
    echo "Instalación base completada. Módulos opcionales:"
    read -r -p "¿Instalar apps opcionales V60 (Monitor, Nav 4 botones, Gestor Apps, Ratón, Hub, Cámara)? [s/N]: " ans_apps
    case "$ans_apps" in
        [sSyY]*) "$REPO_DIR/scripts/install-v60-apps.sh" --user "$TARGET_USER" || true ;;
    esac
    read -r -p "¿Instalar módulo Gaming (Turnip v819 / Armada OS Steam si el bundle está presente)? [s/N]: " ans_game
    case "$ans_game" in
        [sSyY]*) "$REPO_DIR/scripts/install-v60-apps.sh" --user "$TARGET_USER" gaming || true ;;
    esac
fi

echo ""
echo "Listo. Reinicia el dispositivo (sudo reboot) para aplicar todos los servicios en arranque limpio."
