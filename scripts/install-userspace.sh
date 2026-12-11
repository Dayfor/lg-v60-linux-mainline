#!/usr/bin/env bash
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "Ejecuta este script con sudo en el LG V60: sudo $0 [usuario]"
    exit 1
fi

TARGET_USER="${1:-mobian}"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
US="$REPO_DIR/userspace"

echo "=== Instalando binarios y scripts en /usr/local ==="
install -d -m 0755 /usr/local/bin /usr/local/sbin
for f in v60-app-manager.py v60-autorotate v60-autorotate-ctl v60-hdmi-dock v60-jack-switch v60-modem-setup v60-mouse-ctl v60-nav-back v60-nav-config.py v60-perf v60-scale v60-thermal-manager.sh steam; do
    install -m 0755 "$US/bin/$f" "/usr/local/bin/$f"
done
install -m 0755 -o "$TARGET_USER" -g "$TARGET_USER" "$US/bin/mouse_touch.py" "$TARGET_HOME/mouse_touch.py"

for f in v60-power-tune v60-sensor-kick v60-waydroid-sync; do
    install -m 0755 "$US/sbin/$f" "/usr/local/sbin/$f"
done

echo "=== Instalando unidades systemd y drop-ins ==="
install -m 0644 "$US/systemd/system/"*.service /etc/systemd/system/
for d in accounts-daemon.service.d hexagonrpcd.service.d iio-sensor-proxy.service.d qcom-modem-setup.service.d sddm.service.d; do
    install -d -m 0755 "/etc/systemd/system/$d"
    install -m 0644 "$US/systemd/system/$d/override.conf" "/etc/systemd/system/$d/"
done

install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_USER" "$TARGET_HOME/.config/systemd/user"
install -m 0644 -o "$TARGET_USER" -g "$TARGET_USER" "$US/systemd/user/"*.service "$TARGET_HOME/.config/systemd/user/"

echo "=== Instalando udev, Polkit, modules-load, sysctl, NetworkManager y profile.d ==="
install -m 0644 "$US/udev/"*.rules /etc/udev/rules.d/
install -m 0644 "$US/polkit/"*.rules /etc/polkit-1/rules.d/
install -d -m 0755 /etc/modules-load.d /etc/sysctl.d /etc/NetworkManager/conf.d
install -m 0644 "$US/modules-load.d/"*.conf /etc/modules-load.d/
install -m 0644 "$US/sysctl.d/"*.conf /etc/sysctl.d/

echo "=== Configurando ZRAM (1.5x RAM zstd) y swapfile secundario UFS (8 GB) ==="
if [ -d "$US/systemd/zram-generator.conf.d" ]; then
    install -d -m 0755 /etc/systemd/zram-generator.conf.d
    install -m 0644 "$US/systemd/zram-generator.conf.d/"*.conf /etc/systemd/zram-generator.conf.d/
fi
if [ ! -f /swapfile-ufs ]; then
    dd if=/dev/zero of=/swapfile-ufs bs=1M count=8192 status=progress
    chmod 600 /swapfile-ufs
    mkswap /swapfile-ufs
fi
if ! grep -q "/swapfile-ufs" /etc/fstab; then
    echo '/swapfile-ufs none swap sw,pri=10 0 0' >> /etc/fstab
fi
swapon -p 10 /swapfile-ufs 2>/dev/null || true

echo "=== Configurando ZRAM (1.5x RAM zstd) y swapfile secundario UFS (8 GB) ==="
if [ -d "$US/systemd/zram-generator.conf.d" ]; then
    install -d -m 0755 /etc/systemd/zram-generator.conf.d
    install -m 0644 "$US/systemd/zram-generator.conf.d/"*.conf /etc/systemd/zram-generator.conf.d/
fi
if [ ! -f /swapfile-ufs ]; then
    dd if=/dev/zero of=/swapfile-ufs bs=1M count=8192 status=progress
    chmod 600 /swapfile-ufs
    mkswap /swapfile-ufs
fi
if ! grep -q "/swapfile-ufs" /etc/fstab; then
    echo '/swapfile-ufs none swap sw,pri=10 0 0' >> /etc/fstab
fi
swapon -p 10 /swapfile-ufs 2>/dev/null || true
install -m 0644 "$US/networkmanager/"*.conf /etc/NetworkManager/conf.d/
install -m 0644 "$US/profile.d/"*.sh /etc/profile.d/

echo "=== Instalando perfil ALSA UCM2 (LG timelm) ==="
install -d -m 0755 /usr/share/alsa/ucm2/LG/timelm /usr/share/alsa/ucm2/conf.d/sm8250
install -m 0644 "$US/alsa-ucm2/LG/timelm/timelm.conf" /usr/share/alsa/ucm2/LG/timelm/
install -m 0644 "$US/alsa-ucm2/LG/timelm/HiFi.conf" /usr/share/alsa/ucm2/LG/timelm/
ln -sfn "../../LG/timelm/timelm.conf" "/usr/share/alsa/ucm2/conf.d/sm8250/LG V60 ThinQ.conf"

echo "=== Instalando Quick Settings, teclado Plasma, PowerDevil y accesos .desktop ==="
install -d -m 0755 /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.screenrotation/contents/ui
install -m 0644 "$US/plasma/quicksettings/org.kde.plasma.quicksetting.screenrotation/contents/ui/main.qml" \
    /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.screenrotation/contents/ui/main.qml
cp -r "$US/plasma/quicksettings/org.kde.plasma.quicksetting.v60mouse" /usr/share/plasma/quicksettings/
cp -r "$US/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale" /usr/share/plasma/quicksettings/

install -d -m 0755 /etc/sddm.conf.d
install -m 0644 "$US/sddm/10-plasma-mobile.conf" /etc/sddm.conf.d/10-plasma-mobile.conf

install -d -m 0700 -o "$TARGET_USER" -g "$TARGET_USER" "$TARGET_HOME/.config"
install -m 0600 -o "$TARGET_USER" -g "$TARGET_USER" "$US/plasma/config/powerdevilrc" "$TARGET_HOME/.config/powerdevilrc"
if command -v kwriteconfig6 >/dev/null 2>&1; then
    su - "$TARGET_USER" -c 'kwriteconfig6 --file powerdevilrc --group Battery --group Display --key DimDisplayWhenIdle false' 2>/dev/null || true
    su - "$TARGET_USER" -c 'kwriteconfig6 --file powerdevilrc --group Battery --group Display --key TurnOffDisplayWhenIdle false' 2>/dev/null || true
    su - "$TARGET_USER" -c 'kwriteconfig6 --file powerdevilrc --group Battery --group SuspendAndShutdown --key AutoSuspendAction 0' 2>/dev/null || true
fi

install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_USER" \
    "$TARGET_HOME/.config/environment.d" \
    "$TARGET_HOME/.local/share/plasma/keyboard/layouts" \
    "$TARGET_HOME/.local/share/applications"
install -m 0644 -o "$TARGET_USER" -g "$TARGET_USER" \
    "$US/plasma/keyboard/environment.d/90-plasma-keyboard.conf" \
    "$TARGET_HOME/.config/environment.d/"
install -m 0644 -o "$TARGET_USER" -g "$TARGET_USER" \
    "$US/plasma/keyboard/org.kde.plasma.keyboard.desktop" \
    "$TARGET_HOME/.local/share/applications/"
cp -a "$US/plasma/keyboard/layouts/"* "$TARGET_HOME/.local/share/plasma/keyboard/layouts/"
chown -R "$TARGET_USER:$TARGET_USER" "$TARGET_HOME/.local/share/plasma/keyboard"

install -d -m 0755 /usr/share/applications
install -m 0644 "$US/applications/system/"*.desktop /usr/share/applications/
install -m 0644 -o "$TARGET_USER" -g "$TARGET_USER" "$US/applications/user/"*.desktop "$TARGET_HOME/.local/share/applications/"

echo "=== Configurando Steam shim, iconos y Box64 ==="
if [ -d "$US/icons" ]; then
    install -d -m 0755 /usr/share/icons/hicolor/scalable/apps
    install -m 0644 "$US/icons/"*.svg /usr/share/icons/hicolor/scalable/apps/
    gtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true
    update-desktop-database /usr/share/applications 2>/dev/null || true
fi
install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_USER" "$TARGET_HOME/.local/lib"
install -m 0644 -o "$TARGET_USER" -g "$TARGET_USER" "$US/gaming/steam_filedialog_fix.c" "$TARGET_HOME/.local/lib/"
if command -v gcc >/dev/null 2>&1; then
    gcc -shared -fPIC -O2 "$TARGET_HOME/.local/lib/steam_filedialog_fix.c" -ldl -lpthread -o "$TARGET_HOME/.local/lib/steam_filedialog_fix.so"
    chown "$TARGET_USER:$TARGET_USER" "$TARGET_HOME/.local/lib/steam_filedialog_fix.so"
fi

if command -v box64 >/dev/null 2>&1 || [ -x /usr/local/bin/box64 ]; then
    install -d -m 0755 /etc/binfmt.d
    install -m 0644 "$US/gaming/box64/binfmt.d/"*.conf /etc/binfmt.d/
    install -m 0644 "$US/gaming/box64/box64.box64rc" /etc/box64.box64rc
fi

echo "=== Instalando barra de navegación de 4 botones (Atrás + Cerrar) ==="
if [ -f "$US/plasma/mobileshell/NavigationPanel.qml" ] && [ -d /usr/lib/aarch64-linux-gnu/qt6/qml/org/kde/plasma/private/mobileshell ]; then
    cp -n /usr/lib/aarch64-linux-gnu/qt6/qml/org/kde/plasma/private/mobileshell/NavigationPanel.qml \
          /usr/lib/aarch64-linux-gnu/qt6/qml/org/kde/plasma/private/mobileshell/NavigationPanel.qml.orig 2>/dev/null || true
    cp -n /usr/lib/aarch64-linux-gnu/qt6/qml/org/kde/plasma/private/mobileshell/qmldir \
          /usr/lib/aarch64-linux-gnu/qt6/qml/org/kde/plasma/private/mobileshell/qmldir.orig 2>/dev/null || true
    install -m 0644 "$US/plasma/mobileshell/NavigationPanel.qml" /usr/lib/aarch64-linux-gnu/qt6/qml/org/kde/plasma/private/mobileshell/
    sed -i 's|^prefer :/org/kde/plasma/private/mobileshell/|#prefer :/org/kde/plasma/private/mobileshell/|' \
           /usr/lib/aarch64-linux-gnu/qt6/qml/org/kde/plasma/private/mobileshell/qmldir
fi
if [ -f "$US/bin/v60-nav-backd.py" ]; then
    install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_USER" "$TARGET_HOME/.local/bin"
    install -m 0755 -o "$TARGET_USER" -g "$TARGET_USER" "$US/bin/v60-nav-backd.py" "$TARGET_HOME/.local/bin/"
    sed -i "s|/home/mobian|$TARGET_HOME|g" "$US/systemd/user/v60-nav-back.service" 2>/dev/null || true
fi
if [ -f "$US/systemd/system/ydotoold.service" ]; then
    install -m 0644 "$US/systemd/system/ydotoold.service" /etc/systemd/system/
    systemctl enable --now ydotoold.service 2>/dev/null || true
fi

echo "=== Configurando registro de sensores SLPI (/usr/share/qcom) ==="
if [ -d /usr/share/qcom/sensors ]; then
    install -d -m 0755 /usr/share/qcom/sensors/registry/registry /usr/share/qcom/registry/registry
    if [ -f /usr/share/qcom/sensors/sns_reg_config ] && [ ! -f /usr/share/qcom/sensors/sns_reg.conf ]; then
        cp -a /usr/share/qcom/sensors/sns_reg_config /usr/share/qcom/sensors/sns_reg.conf
    fi
    if id -u fastrpc >/dev/null 2>&1; then
        chown -R fastrpc:fastrpc /usr/share/qcom
    fi
fi

sudo -u "$TARGET_USER" kwriteconfig6 --file kwinrc --group Wayland --key AutoRotate false 2>/dev/null || true
echo "=== Recargando daemons ==="
systemctl daemon-reload
udevadm control --reload-rules && udevadm trigger --subsystem-match=misc && udevadm trigger || true
sysctl --system >/dev/null 2>&1 || true
swapoff /dev/zram0 2>/dev/null || true
systemctl restart systemd-zram-setup@zram0.service 2>/dev/null || true
systemctl start dev-zram0.swap 2>/dev/null || true
swapoff /dev/zram0 2>/dev/null || true
systemctl restart systemd-zram-setup@zram0.service 2>/dev/null || true
systemctl start dev-zram0.swap 2>/dev/null || true
systemctl disable --now v60-thermal-charge.service 2>/dev/null || true
rm -f /etc/systemd/system/v60-thermal-charge.service /usr/local/bin/v60-thermal-charge.sh
systemctl disable --now fwupd.service fwupd-refresh.timer 2>/dev/null || true
systemctl enable --now v60-power-tune.service v60-sensor-kick.service v60-mouse.service v60-cpu-efficiency.service v60-thermal-manager.service || true
systemctl enable v60-display-wake.service || true

echo "Instalación completada. Habilita los servicios de sesión de usuario como '$TARGET_USER':"
echo "  systemctl --user enable --now v60-autorotate.service v60-jack-switch.service"
echo ""
echo "Parches opcionales de Plasma Mobile QML (requieren revisar en updates de Qt/Plasma):"
echo "  $US/plasma/mobileshell/NavigationPanel.qml.patch"
echo "  $US/plasma/mobileshell/qmldir.patch"

# --- Asegurar SDDM + Plasma Mobile 6 sobre Phosh/Phrog/GDM ---
if [ -f /etc/sddm.conf.d/10-plasma-mobile.conf ] && command -v sddm >/dev/null 2>&1; then
    echo "=== Configurando SDDM como gestor de pantalla por defecto ==="
    systemctl disable phosh greetd gdm3 2>/dev/null || true
    systemctl mask phosh greetd gdm3 2>/dev/null || true
    echo "/usr/bin/sddm" > /etc/X11/default-display-manager
    ln -sf /usr/lib/systemd/system/sddm.service /etc/systemd/system/display-manager.service
    systemctl unmask sddm 2>/dev/null || true
    systemctl enable sddm 2>/dev/null || true
fi

# --- Recrear enlaces simbólicos del teclado Plasma Mobile ---
KB_ES="/usr/share/plasma/keyboard/org.kde.plasma.keyboard/layouts/es_ES"
if [ -d "$KB_ES" ]; then
    ln -sf /usr/share/qt6/qml/QtQuick/VirtualKeyboard/Layouts/fallback/dialpad.fallback "$KB_ES/dialpad.fallback" 2>/dev/null || true
    ln -sf /usr/share/qt6/qml/QtQuick/VirtualKeyboard/Layouts/fallback/digits.fallback "$KB_ES/digits.fallback" 2>/dev/null || true
    ln -sf /usr/share/qt6/qml/QtQuick/VirtualKeyboard/Layouts/fallback/handwriting.qml "$KB_ES/handwriting.qml" 2>/dev/null || true
    ln -sf /usr/share/qt6/qml/QtQuick/VirtualKeyboard/Layouts/fallback/numbers.fallback "$KB_ES/numbers.fallback" 2>/dev/null || true
fi

# Estabilidad Wi-Fi / Bluetooth (QCA6390)
rm -f /etc/NetworkManager/conf.d/90-v60-wifi-powersave.conf
install -Dm644 "$REPO_DIR/userspace/udev/60-v60-bt-stability.rules" "/etc/udev/rules.d/60-v60-bt-stability.rules"

# Reglas udev DisplayPort / Hubs y sudoers de sensores para Modo PC
install -d /etc/udev/rules.d /etc/sudoers.d
install -m 0644 "$REPO_ROOT/userspace/udev/"*.rules /etc/udev/rules.d/ 2>/dev/null || true
if [ -f "$REPO_ROOT/userspace/sudoers/v60-sensor-dock" ]; then
    install -m 0440 "$REPO_ROOT/userspace/sudoers/v60-sensor-dock" /etc/sudoers.d/v60-sensor-dock
fi
