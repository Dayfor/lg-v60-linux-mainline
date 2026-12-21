#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
US="$REPO_DIR/userspace"

TARGET_USER=""
CORE_ONLY=0
WITH_APPS=0
APPS_PACK="apps"
WITH_GAMING=0
WITH_ES_KEYBOARD=0
NO_AUTOLOGIN=0
EXPLICIT_MODE=0

usage() {
    cat <<'EOF'
Instalador de soporte base hardware LG V60 ThinQ (timelm) para Mobian / Plasma Mobile 6.
Por defecto instala únicamente la base limpia de hardware/drivers del dispositivo,
sin aplicaciones opcionales, configuraciones personales ni extras de gaming.

Uso: sudo ./scripts/install-userspace.sh [OPCIONES] [usuario]

Opciones:
  --user <usuario>          Usuario destino (por defecto $SUDO_USER o mobian)
  --core-only               Instala solo la base hardware limpia (sin preguntas interactivas)
  --with-apps               Instala también el pack completo de apps V60 (--pack apps)
  --pack <nombre>           Instala un pack opcional de apps (apps | essentials | touch | all)
  --with-gaming             Instala el módulo opcional Gaming (Steam wrapper, Turnip, Box64, ZRAM/swap)
  --with-es-keyboard        Instala el teclado virtual español personalizado (es_ES)
  --no-autologin            Configura SDDM para Plasma Mobile sin autologin
  --help, -h                Muestra esta ayuda
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --user|-u)
            shift
            [ $# -gt 0 ] || { echo "Falta el nombre de usuario tras --user" >&2; exit 2; }
            TARGET_USER="$1"; shift ;;
        --core-only)
            CORE_ONLY=1; EXPLICIT_MODE=1; shift ;;
        --with-apps)
            WITH_APPS=1; EXPLICIT_MODE=1; shift ;;
        --pack|-p)
            shift
            [ $# -gt 0 ] || { echo "Falta el nombre del pack tras --pack" >&2; exit 2; }
            WITH_APPS=1; APPS_PACK="$1"; EXPLICIT_MODE=1; shift ;;
        --with-gaming)
            WITH_GAMING=1; EXPLICIT_MODE=1; shift ;;
        --with-es-keyboard)
            WITH_ES_KEYBOARD=1; EXPLICIT_MODE=1; shift ;;
        --no-autologin)
            NO_AUTOLOGIN=1; shift ;;
        --help|-h)
            usage; exit 0 ;;
        -*)
            echo "Opción desconocida: $1" >&2; usage; exit 2 ;;
        *)
            if [ -z "$TARGET_USER" ]; then
                TARGET_USER="$1"; shift
            else
                echo "Argumento inesperado: $1" >&2; usage; exit 2
            fi ;;
    esac
done

if [ -z "$TARGET_USER" ]; then
    TARGET_USER="${SUDO_USER:-mobian}"
fi

if [ "$(id -u)" -ne 0 ]; then
    echo "Ejecuta este script con sudo en el LG V60: sudo $0 [opciones] [usuario]" >&2
    exit 1
fi

if ! id "$TARGET_USER" >/dev/null 2>&1; then
    echo "Error: el usuario '$TARGET_USER' no existe en el sistema." >&2
    exit 1
fi

TARGET_GROUP="$(id -gn "$TARGET_USER")"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
[ -n "$TARGET_HOME" ] || TARGET_HOME="/home/$TARGET_USER"

IS_LIVE=0
if [ -d /run/systemd/system ] && ! systemd-detect-virt -r >/dev/null 2>&1; then
    IS_LIVE=1
fi

is_chroot_like() {
    [ "$IS_LIVE" -eq 0 ]
}

install_sudoer_clean() {
    local src="$1" name="$2"
    [ -f "$src" ] || return 0
    install -d -m 0755 /etc/sudoers.d
    local tmp
    tmp="$(mktemp)"
    sed "s|^mobian |$TARGET_USER |" "$src" > "$tmp"
    chmod 0440 "$tmp"
    if command -v visudo >/dev/null 2>&1; then
        if visudo -cf "$tmp" >/dev/null 2>&1; then
            install -m 0440 "$tmp" "/etc/sudoers.d/$name"
        else
            echo "Aviso: sudoers '$name' no superó visudo -cf y se omitió." >&2
        fi
    else
        install -m 0440 "$tmp" "/etc/sudoers.d/$name"
    fi
    rm -f "$tmp"
}

echo "=== Base limpia LG V60 ThinQ (usuario: $TARGET_USER, home: $TARGET_HOME) ==="

echo "=== 1. Limpiando residuos heredados o perjudiciales ==="
rm -f \
    /etc/NetworkManager/conf.d/90-v60-wifi-powersave.conf \
    /etc/udev/rules.d/60-ufs-writethrough.rules \
    /etc/udev/rules.d/60-v60-hotplug-peripherals.rules \
    /etc/sysctl.d/99-zram-steam.conf \
    /etc/systemd/system/v60-thermal-charge.service \
    /usr/local/bin/v60-thermal-charge.sh \
    /etc/sudoers.d/v60-telemetry

echo "=== 2. Instalando utilidades base de hardware en /usr/local ==="
install -d -m 0755 /usr/local/bin /usr/local/sbin
for f in v60-audio-ctl v60-display-ctl.py v60-dp-mode v60-hdmi-dock v60-jack-switch v60-modem-setup v60-perf v60-scale v60-sim-hotplug v60-thermal-manager.sh; do
    install -m 0755 "$US/bin/$f" "/usr/local/bin/$f"
done
for f in v60-automount v60-bt-printer-setup v60-fix-plasma-wifi v60-modem-rfs-sync v60-ucm2-sync v60-power-tune v60-sdx55-efssave v60-sdx55-rfsd v60-sensor-kick v60-typec-dp-kick v60-waydroid-sync; do
    install -m 0755 "$US/sbin/$f" "/usr/local/sbin/$f"
done
/usr/local/sbin/v60-fix-plasma-wifi || true

echo "=== 3. Instalando unidades systemd hardware y drop-ins ==="
install -d -m 0755 /etc/systemd/system
<<<<<<< HEAD
rm -f /etc/systemd/system/v60-cpu-efficiency.service /etc/systemd/system/v60-firmware-setup.service /etc/systemd/system/v60-usb-net.service
for svc in hexagonrpcd.service v60-automount@.service v60-display-wake.service v60-modem-rfs-sync.service v60-power-tune.service v60-sdx55-rfsd.service v60-sensor-kick.service v60-sim-hotplug.service v60-thermal-manager.service; do
    install -m 0644 "$US/systemd/system/$svc" "/etc/systemd/system/$svc"
done
for d in accounts-daemon.service.d bootmac-bluetooth.service.d hexagonrpcd.service.d iio-sensor-proxy.service.d ModemManager.service.d qcom-modem-setup.service.d sddm.service.d tqftpserv.service.d; do
=======
for svc in hexagonrpcd.service v60-automount@.service v60-display-wake.service v60-modem-rfs-sync.service v60-power-tune.service v60-sdx55-rfsd.service v60-sensor-kick.service v60-sim-hotplug.service v60-thermal-manager.service; do
    install -m 0644 "$US/systemd/system/$svc" "/etc/systemd/system/$svc"
done
for d in accounts-daemon.service.d hexagonrpcd.service.d iio-sensor-proxy.service.d ModemManager.service.d qcom-modem-setup.service.d sddm.service.d tqftpserv.service.d; do
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
    install -d -m 0755 "/etc/systemd/system/$d"
    for conf in "$US/systemd/system/$d/"*.conf; do
        [ -f "$conf" ] && install -m 0644 "$conf" "/etc/systemd/system/$d/$(basename "$conf")"
    done
done
<<<<<<< HEAD
# Ajustar ruta real de hexagonrpcd (/usr/local/bin si fue compilado localmente, /usr/bin si viene de APT)
HEX_BIN="/usr/bin/hexagonrpcd"
[ -x /usr/local/bin/hexagonrpcd ] && HEX_BIN="/usr/local/bin/hexagonrpcd"
sed -i "s|/usr/local/bin/hexagonrpcd|$HEX_BIN|g" /etc/systemd/system/hexagonrpcd.service.d/override.conf /etc/systemd/system/hexagonrpcd.service 2>/dev/null || true

# Evitar que PowerDevil sondee buses I2C internos con libddcutil (~3.3s de bloqueo al iniciar sesión)
install -d -m 0755 /etc/environment.d
printf 'POWERDEVIL_NO_DDCUTIL=1\n' > /etc/environment.d/90-v60-powerdevil.conf
chmod 0644 /etc/environment.d/90-v60-powerdevil.conf
=======
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6

install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" "$TARGET_HOME/.config/systemd/user"
for svc in v60-hdmi-dock.service v60-jack-switch.service; do
    install -m 0644 -o "$TARGET_USER" -g "$TARGET_GROUP" "$US/systemd/user/$svc" "$TARGET_HOME/.config/systemd/user/$svc"
done
# Retirar daemon externo legacy de rotación (ahora se usa KWin/Plasma Mobile nativo)
rm -f /usr/local/bin/v60-autorotate /usr/local/bin/v60-autorotate-ctl \
      "$TARGET_HOME/.config/systemd/user/v60-autorotate.service" \
      "$TARGET_HOME/.config/v60-autorotate-disabled"

echo "=== 4. Instalando udev hardware, Polkit, modules-load, sysctl y NetworkManager ==="
install -d -m 0755 /etc/udev/rules.d /etc/polkit-1/rules.d /etc/modules-load.d /etc/sysctl.d /etc/NetworkManager/conf.d
for r in "$US/udev/"*.rules; do
    [ -f "$r" ] && install -m 0644 "$r" /etc/udev/rules.d/
done
sed "s|subject.user == \"mobian\"|subject.user == \"$TARGET_USER\"|g" \
    "$US/polkit/50-v60-sensor-proxy.rules" > /etc/polkit-1/rules.d/50-v60-sensor-proxy.rules
chmod 0644 /etc/polkit-1/rules.d/50-v60-sensor-proxy.rules
sed "s|subject.user == \"mobian\"|subject.user == \"$TARGET_USER\"|g" \
    "$US/polkit/50-v60-storage-hotplug.rules" > /etc/polkit-1/rules.d/50-v60-storage-hotplug.rules
chmod 0644 /etc/polkit-1/rules.d/50-v60-storage-hotplug.rules
/usr/local/sbin/v60-bt-printer-setup || true

install -m 0644 "$US/modules-load.d/"*.conf /etc/modules-load.d/
install -m 0644 "$US/sysctl.d/"*.conf /etc/sysctl.d/
install -m 0644 "$US/networkmanager/"*.conf /etc/NetworkManager/conf.d/
if [ -f "$US/geoclue/99-v60-plasma.conf" ]; then
    install -d -m 0755 /etc/geoclue/conf.d
    install -m 0644 "$US/geoclue/99-v60-plasma.conf" /etc/geoclue/conf.d/99-v60-plasma.conf
fi

echo "=== 5. Configurando sudoers mínimos de hardware ==="
install_sudoer_clean "$US/sudoers/v60-waydroid-sync" "v60-waydroid-sync"
install_sudoer_clean "$US/sudoers/v60-perf" "v60-perf"

install -Dm755 "$REPO_DIR/userspace/sbin/v60-power-profile" /usr/local/sbin/v60-power-profile
install -Dm644 "$REPO_DIR/userspace/udev/80-v60-power-profile.rules" /etc/udev/rules.d/80-v60-power-profile.rules
install -Dm755 "$REPO_DIR/userspace/sbin/v60-gyro-uinput" /usr/local/sbin/v60-gyro-uinput
install -Dm644 "$REPO_DIR/userspace/systemd/system/v60-gyro-uinput.service" /etc/systemd/system/v60-gyro-uinput.service

if [ -x "$REPO_DIR/scripts/link-drivers.sh" ]; then
    "$REPO_DIR/scripts/link-drivers.sh"
fi

echo "=== 6. Instalando perfil ALSA UCM2 (LG timelm) y tuning libcamera SoftISP ==="
install -d -m 0755 /usr/share/alsa/ucm2/LG/timelm /usr/share/alsa/ucm2/conf.d/sm8250 /usr/share/alsa/ucm2/Qualcomm/sm8250 /etc/apt/apt.conf.d
install -m 0644 "$US/alsa-ucm2/LG/timelm/"*.conf /usr/share/alsa/ucm2/LG/timelm/
/usr/local/sbin/v60-ucm2-sync
cat << 'APTEOF' > /etc/apt/apt.conf.d/99-v60-ucm2
DPkg::Post-Invoke { "if [ -x /usr/local/sbin/v60-ucm2-sync ]; then /usr/local/sbin/v60-ucm2-sync; fi"; };
APTEOF
chmod 0644 /etc/apt/apt.conf.d/99-v60-ucm2
if [ -d "$US/pipewire/pipewire.conf.d" ]; then
    install -d -m 0755 /etc/pipewire/pipewire.conf.d
    install -m 0644 "$US/pipewire/pipewire.conf.d/"*.conf /etc/pipewire/pipewire.conf.d/
fi
if [ -d "$US/wireplumber/wireplumber.conf.d" ]; then
    install -d -m 0755 /etc/wireplumber/wireplumber.conf.d
    install -m 0644 "$US/wireplumber/wireplumber.conf.d/"*.conf /etc/wireplumber/wireplumber.conf.d/
fi
rm -rf "$TARGET_HOME/.local/state/wireplumber" 2>/dev/null || true
if ! is_chroot_like && id -u "$TARGET_USER" >/dev/null 2>&1; then
    alsaucm -c hw:0 reload 2>/dev/null || true
    sudo -u "$TARGET_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$TARGET_USER")" systemctl --user restart pipewire pipewire-pulse wireplumber 2>/dev/null || true
fi
if [ -d "$US/libcamera/ipa/simple" ]; then
    install -d -m 0755 /usr/share/libcamera/ipa/simple
    install -m 0644 "$US/libcamera/ipa/simple/"*.yaml /usr/share/libcamera/ipa/simple/
fi
if [ -d "$US/libcamera/ipa/softisp" ]; then
    install -d -m 0755 /usr/share/libcamera/ipa/softisp
    install -m 0644 "$US/libcamera/ipa/softisp/"*.yaml /usr/share/libcamera/ipa/softisp/
fi
if [ -f "$US/applications/system/v60-display-ctl.desktop" ]; then
    install -d -m 0755 /usr/local/share/applications
    install -m 0644 "$US/applications/system/v60-display-ctl.desktop" /usr/local/share/applications/v60-display-ctl.desktop
fi
if [ -f "$US/plasma/plasmaparc" ]; then
    install -d -m 0755 /etc/xdg
    install -m 0644 "$US/plasma/plasmaparc" /etc/xdg/plasmaparc
    install -d -m 0700 -o "$TARGET_USER" -g "$TARGET_GROUP" "$TARGET_HOME/.config"
    install -m 0644 -o "$TARGET_USER" -g "$TARGET_GROUP" "$US/plasma/plasmaparc" "$TARGET_HOME/.config/plasmaparc"
fi

echo "=== 7. Instalando Quick Settings de hardware (escala; rotación usa Plasma Mobile nativo) ==="
install -d -m 0755 /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale/contents/ui
install -m 0644 \
    "$US/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale/metadata.json" \
    /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale/metadata.json
install -m 0644 \
    "$US/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale/contents/ui/main.qml" \
    /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale/contents/ui/main.qml

echo "=== 8. Configurando SDDM para Plasma Mobile 6 ==="
if command -v sddm >/dev/null 2>&1 || [ -f "$US/sddm/10-plasma-mobile.conf" ]; then
    install -d -m 0755 /etc/sddm.conf.d
    if [ "$NO_AUTOLOGIN" -eq 1 ]; then
        cat > /etc/sddm.conf.d/10-plasma-mobile.conf <<'EOF'
[General]
DisplayServer=wayland
GreeterEnvironment=QT_WAYLAND_SHELL_INTEGRATION=layer-shell
EOF
    else
        cat > /etc/sddm.conf.d/10-plasma-mobile.conf <<EOF
[Autologin]
User=$TARGET_USER
Session=plasma-mobile
Relogin=false

[General]
DisplayServer=wayland
GreeterEnvironment=QT_WAYLAND_SHELL_INTEGRATION=layer-shell
EOF
    fi
    chmod 0644 /etc/sddm.conf.d/10-plasma-mobile.conf
    if command -v sddm >/dev/null 2>&1; then
        systemctl disable phosh greetd gdm3 2>/dev/null || true
        systemctl mask phosh greetd gdm3 2>/dev/null || true
        install -d -m 0755 /etc/X11
        echo "/usr/bin/sddm" > /etc/X11/default-display-manager
        ln -sf /usr/lib/systemd/system/sddm.service /etc/systemd/system/display-manager.service
        systemctl unmask sddm 2>/dev/null || true
        systemctl enable sddm 2>/dev/null || true
    fi
fi

echo "=== 9. Configurando registro de sensores SLPI (/usr/share/qcom) ==="
if [ -d /usr/share/qcom/sensors ]; then
    install -d -m 0755 /usr/share/qcom/sensors/registry/registry /usr/share/qcom/registry/registry
    if [ -f /usr/share/qcom/sensors/sns_reg_config ] && [ ! -f /usr/share/qcom/sensors/sns_reg.conf ]; then
        cp -a /usr/share/qcom/sensors/sns_reg_config /usr/share/qcom/sensors/sns_reg.conf
    fi
    ln -sfn registry/config /usr/share/qcom/sensors/config
    mkdir -p /usr/share/qcom/socinfo
    for f in soc_id revision family machine; do
        [ -e "/sys/devices/soc0/$f" ] && ln -sfn "/sys/devices/soc0/$f" "/usr/share/qcom/socinfo/$f"
    done
    printf 'MTP\n' > /usr/share/qcom/socinfo/hw_platform
    printf 'Unknown\n' > /usr/share/qcom/socinfo/platform_subtype
    printf '0\n' > /usr/share/qcom/socinfo/platform_subtype_id
    printf '65536\n' > /usr/share/qcom/socinfo/platform_version
    printf '0\n' > /usr/share/qcom/socinfo/hw_rev
    if id -u fastrpc >/dev/null 2>&1; then
        chown -R fastrpc:fastrpc /usr/share/qcom
    fi
fi

mkdir -p /mnt/vendor
ln -sfn /usr/share/qcom /mnt/vendor/sns

# Evitar auto-activación D-Bus de gnome-software en segundo plano en Plasma Mobile
install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" "$TARGET_HOME/.local/share/dbus-1/services"
cat > "$TARGET_HOME/.local/share/dbus-1/services/org.gnome.Software.service" <<'DBUSEOF'
[D-BUS Service]
Name=org.gnome.Software
Exec=/bin/true
DBUSEOF
chown "$TARGET_USER:$TARGET_GROUP" "$TARGET_HOME/.local/share/dbus-1/services/org.gnome.Software.service"

# Activar Wi-Fi power_save en conexiones guardadas existentes
for nmc in /etc/NetworkManager/system-connections/*.nmconnection; do
    [ -f "$nmc" ] && sed -i 's/^powersave=2$/powersave=3/' "$nmc"
done

# Habilitar rotación automática nativa de KWin/Plasma Mobile (eliminar bloqueo legacy AutoRotate=false)
if command -v kwriteconfig6 >/dev/null 2>&1; then
    install -d -m 0700 -o "$TARGET_USER" -g "$TARGET_GROUP" "$TARGET_HOME/.config"
    su -s /bin/sh "$TARGET_USER" -c 'kwriteconfig6 --file kwinrc --group Wayland --key AutoRotate --delete' 2>/dev/null || true
fi

echo "=== 10. Habilitando servicios base y desactivando unidades heredadas rotas ==="
if ! is_chroot_like; then
    systemctl daemon-reload
    udevadm control --reload-rules && udevadm trigger || true
    sysctl --system >/dev/null 2>&1 || true
<<<<<<< HEAD
    systemctl unmask bootmac-bluetooth.service 2>/dev/null || true
    systemctl enable bootmac-bluetooth.service 2>/dev/null || true
=======
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
    systemctl enable --now v60-power-tune.service v60-sensor-kick.service v60-thermal-manager.service v60-sim-hotplug.service v60-modem-rfs-sync.service v60-sdx55-rfsd.service hexagonrpcd.service || true
    systemctl enable v60-display-wake.service || true
    TARGET_UID="$(id -u "$TARGET_USER")"
    if [ -S "/run/user/$TARGET_UID/bus" ]; then
        su -s /bin/sh "$TARGET_USER" -c "export XDG_RUNTIME_DIR=/run/user/$TARGET_UID DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$TARGET_UID/bus; systemctl --user disable --now v60-autorotate.service 2>/dev/null || true; systemctl --user daemon-reload && systemctl --user enable --now v60-hdmi-dock.service v60-jack-switch.service" 2>/dev/null || true
    fi
else
<<<<<<< HEAD
    systemctl enable bootmac-bluetooth.service v60-power-tune.service v60-sensor-kick.service v60-thermal-manager.service v60-sim-hotplug.service v60-modem-rfs-sync.service v60-sdx55-rfsd.service hexagonrpcd.service v60-display-wake.service 2>/dev/null || true
fi

for bad_unit in eg25-manager.service rmtfs.service rmtfs-dir.service droid-juicer.service tqftpserv.service v60-cpu-efficiency.service multipathd.service multipathd.socket systemd-networkd.service systemd-networkd.socket systemd-networkd-wait-online.service fwupd.service fwupd-refresh.timer tqftpserv-populate-readwrite.service; do
=======
    systemctl enable v60-power-tune.service v60-sensor-kick.service v60-thermal-manager.service v60-sim-hotplug.service v60-modem-rfs-sync.service v60-sdx55-rfsd.service hexagonrpcd.service v60-display-wake.service 2>/dev/null || true
fi

for bad_unit in eg25-manager.service rmtfs.service rmtfs-dir.service droid-juicer.service tqftpserv.service bootmac-bluetooth.service v60-cpu-efficiency.service multipathd.service multipathd.socket systemd-networkd.service systemd-networkd.socket systemd-networkd-wait-online.service fwupd.service fwupd-refresh.timer tqftpserv-populate-readwrite.service; do
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
    if ! is_chroot_like; then
        systemctl disable --now "$bad_unit" 2>/dev/null || true
        systemctl mask "$bad_unit" 2>/dev/null || true
    else
        systemctl disable "$bad_unit" 2>/dev/null || true
    fi
done

# Opciones extra: flags explícitos o menú interactivo en TTY
if [ "$CORE_ONLY" -eq 0 ] && [ "$EXPLICIT_MODE" -eq 0 ] && [ -t 0 ] && [ -x "$REPO_DIR/scripts/install-v60-apps.sh" ]; then
    echo ""
    echo "=================================================================="
    echo "Base limpia de Mobian + LG V60 instalada correctamente."
    echo "Los módulos siguientes son completamente OPCIONALES:"
    echo "=================================================================="
    read -r -p "¿Quieres abrir el instalador modular de apps V60 (Monitor, Nav 4 botones, Gestor Apps, Modo Ratón, Hub Flotante)? [s/N]: " ans_apps
    case "$ans_apps" in
        [sSyY]*) "$REPO_DIR/scripts/install-v60-apps.sh" --user "$TARGET_USER" || true ;;
    esac
    read -r -p "¿Instalar el módulo opcional Gaming (Steam wrapper, Turnip, Box64, ZRAM/swapfile 8GB)? [s/N]: " ans_game
    case "$ans_game" in
        [sSyY]*) "$REPO_DIR/scripts/install-v60-apps.sh" --user "$TARGET_USER" gaming || true ;;
    esac
    read -r -p "¿Instalar el teclado virtual español personalizado (es_ES)? [s/N]: " ans_kb
    case "$ans_kb" in
        [sSyY]*) "$REPO_DIR/scripts/install-v60-apps.sh" --user "$TARGET_USER" es-keyboard || true ;;
    esac
else
    if [ "$WITH_APPS" -eq 1 ] && [ -x "$REPO_DIR/scripts/install-v60-apps.sh" ]; then
        "$REPO_DIR/scripts/install-v60-apps.sh" --user "$TARGET_USER" --pack "$APPS_PACK"
    fi
    if [ "$WITH_GAMING" -eq 1 ] && [ -x "$REPO_DIR/scripts/install-v60-apps.sh" ]; then
        "$REPO_DIR/scripts/install-v60-apps.sh" --user "$TARGET_USER" gaming
    fi
    if [ "$WITH_ES_KEYBOARD" -eq 1 ] && [ -x "$REPO_DIR/scripts/install-v60-apps.sh" ]; then
        "$REPO_DIR/scripts/install-v60-apps.sh" --user "$TARGET_USER" es-keyboard
    fi
fi

echo ""
echo "Instalación base completada para '$TARGET_USER'."
echo "En la sesión gráfica del usuario, asegúrate de tener activos:"
<<<<<<< HEAD
echo "  systemctl --user enable --now v60-hdmi-dock.service v60-jack-switch.service"
=======
echo "  systemctl --user enable --now v60-autorotate.service v60-hdmi-dock.service v60-jack-switch.service"
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
echo "Para añadir o quitar módulos opcionales más adelante:"
echo "  ./scripts/install-v60-apps.sh --list"

