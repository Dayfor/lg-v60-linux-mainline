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
for f in v60-autorotate v60-autorotate-ctl v60-hdmi-dock v60-jack-switch v60-modem-setup v60-mouse-ctl v60-nav-back v60-perf v60-scale steam; do
    install -m 0755 "$US/bin/$f" "/usr/local/bin/$f"
done
install -m 0755 -o "$TARGET_USER" -g "$TARGET_USER" "$US/bin/mouse_touch.py" "$TARGET_HOME/mouse_touch.py"

for f in v60-power-tune v60-sensor-kick v60-waydroid-sync; do
    install -m 0755 "$US/sbin/$f" "/usr/local/sbin/$f"
done

echo "=== Instalando unidades systemd del sistema y usuario ==="
install -m 0644 "$US/systemd/system/"*.service /etc/systemd/system/
install -d -m 0755 /etc/systemd/system/iio-sensor-proxy.service.d
install -m 0644 "$US/systemd/system/iio-sensor-proxy.service.d/override.conf" /etc/systemd/system/iio-sensor-proxy.service.d/

install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_USER" "$TARGET_HOME/.config/systemd/user"
install -m 0644 -o "$TARGET_USER" -g "$TARGET_USER" "$US/systemd/user/"*.service "$TARGET_HOME/.config/systemd/user/"

echo "=== Instalando reglas udev, Polkit, NetworkManager y perfiles ==="
install -m 0644 "$US/udev/"*.rules /etc/udev/rules.d/
install -m 0644 "$US/polkit/"*.rules /etc/polkit-1/rules.d/
install -d -m 0755 /etc/NetworkManager/conf.d
install -m 0644 "$US/networkmanager/"*.conf /etc/NetworkManager/conf.d/
install -m 0644 "$US/profile.d/"*.sh /etc/profile.d/

echo "=== Instalando perfil ALSA UCM2 (LG timelm) ==="
install -d -m 0755 /usr/share/alsa/ucm2/LG/timelm
install -m 0644 "$US/alsa-ucm2/LG/timelm/timelm.conf" /usr/share/alsa/ucm2/LG/timelm/
install -m 0644 "$US/alsa-ucm2/LG/timelm/HiFi.conf" /usr/share/alsa/ucm2/LG/timelm/

echo "=== Instalando Quick Settings de Plasma Mobile y configuración ==="
install -d -m 0755 /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.screenrotation/contents/ui
install -m 0644 "$US/plasma/quicksettings/org.kde.plasma.quicksetting.screenrotation/contents/ui/main.qml" \
    /usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.screenrotation/contents/ui/main.qml
cp -r "$US/plasma/quicksettings/org.kde.plasma.quicksetting.v60mouse" /usr/share/plasma/quicksettings/
cp -r "$US/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale" /usr/share/plasma/quicksettings/

install -d -m 0700 -o "$TARGET_USER" -g "$TARGET_USER" "$TARGET_HOME/.config"
install -m 0600 -o "$TARGET_USER" -g "$TARGET_USER" "$US/plasma/config/powerdevilrc" "$TARGET_HOME/.config/powerdevilrc"

echo "=== Compilando shim de diálogo de Steam ==="
install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_USER" "$TARGET_HOME/.local/lib"
install -m 0644 -o "$TARGET_USER" -g "$TARGET_USER" "$US/gaming/steam_filedialog_fix.c" "$TARGET_HOME/.local/lib/"
if command -v gcc >/dev/null 2>&1; then
    gcc -shared -fPIC -O2 "$TARGET_HOME/.local/lib/steam_filedialog_fix.c" -ldl -lpthread -o "$TARGET_HOME/.local/lib/steam_filedialog_fix.so"
    chown "$TARGET_USER:$TARGET_USER" "$TARGET_HOME/.local/lib/steam_filedialog_fix.so"
fi

echo "=== Recargando daemons ==="
systemctl daemon-reload
udevadm control --reload-rules && udevadm trigger || true
systemctl enable --now v60-power-tune.service v60-sensor-kick.service v60-mouse.service || true

echo "Instalación completada. Nota: el parche de botón Atrás para Plasma Mobile está en:"
echo "  $US/plasma/mobileshell/NavigationPanel.qml.patch"
