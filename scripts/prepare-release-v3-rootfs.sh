#!/usr/bin/env bash
set -euo pipefail

# Prepara una imagen mobian-v60-timelm-rootfs.img limpia para Release v3:
#  1. Monta el rootfs arm64 con qemu-aarch64-static.
#  2. Instala el ecosistema completo KDE / Plasma Mobile 6 (SIN juegos),
#     openssh-server y dependencias/drivers genéricos (libcamera-ipa, GStreamer,
#     pulseaudio-utils, hunspell-es, iw, brightnessctl, v4l-utils, etc.).
#  3. Purga apps sobrantes de Phosh/GNOME y protege paquetes críticos con apt-mark manual.
#  4. Instala módulos del kernel #81 (kernel-modules-7.2.0-timelm.tar.zst) y la base
#     hardware (install-userspace.sh --core-only --user mobian).
#  5. Elimina TODOS los blobs propietarios, claves SSH, redes Wi-Fi, cachés y machine-id
#     para que cualquier usuario solo tenga que extraer sus blobs locales en modo solo lectura.
#  6. Ejecuta e2fsck, recomprime .img.zst y .img.zip, y actualiza SHA256SUMS.txt.

if [ "$(id -u)" -ne 0 ]; then
    echo "Ejecuta como root: sudo $0 [ruta-a-mobian-v60-timelm-rootfs.img]" >&2
    exit 1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REL_DIR="$REPO_DIR/release-out"
IMG="${1:-$REL_DIR/mobian-v60-timelm-rootfs.img}"
MOD_TAR="$REL_DIR/kernel-modules-7.2.0-timelm.tar.zst"
QEMU_BIN="$(command -v qemu-aarch64-static || true)"

for req in "$IMG" "$MOD_TAR"; do
    if [ ! -f "$req" ]; then
        echo "ERROR: Archivo requerido no encontrado: $req" >&2
        exit 1
    fi
done
if [ -z "$QEMU_BIN" ]; then
    echo "ERROR: Instala qemu-user-static (qemu-aarch64-static) en el host." >&2
    exit 1
fi

MNT="$(mktemp -d /tmp/v60-rootfs-v3.XXXXXX)"
cleanup() {
    set +e
    rm -f "$MNT/usr/bin/qemu-aarch64-static" "$MNT/tmp/v60-chroot-setup.sh"
    rm -rf "$MNT/tmp/lg-v60-repo"
    for mp in dev/pts dev proc sys run; do
        mountpoint -q "$MNT/$mp" && umount -l "$MNT/$mp" 2>/dev/null || true
    done
    mountpoint -q "$MNT" && umount "$MNT" 2>/dev/null || true
    rmdir "$MNT" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

echo "=== [1/7] Montando $IMG en $MNT ==="
e2fsck -f -p "$IMG" || true
mount -o loop "$IMG" "$MNT"
install -m 0755 "$QEMU_BIN" "$MNT/usr/bin/qemu-aarch64-static"
for mp in dev dev/pts proc sys run; do
    mkdir -p "$MNT/$mp"
    mount --bind "/$mp" "$MNT/$mp"
done
cp -L /etc/resolv.conf "$MNT/etc/resolv.conf" 2>/dev/null || true

echo "=== [2/7] Copiando repositorio temporal y módulos #81 dentro del rootfs ==="
rm -rf "$MNT/lib/modules/7.2.0" "$MNT/usr/lib/modules/7.2.0"
tar --no-same-owner --zstd -xf "$MOD_TAR" -C "$MNT/"
chown -R 0:0 "$MNT/lib/modules/7.2.0" 2>/dev/null || chown -R 0:0 "$MNT/usr/lib/modules/7.2.0"

mkdir -p "$MNT/tmp/lg-v60-repo"
rsync -a --exclude '.git' --exclude 'release-out' --exclude '__pycache__' "$REPO_DIR/" "$MNT/tmp/lg-v60-repo/"

cat << 'CHROOTEOF' > "$MNT/tmp/v60-chroot-setup.sh"
#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
export LC_ALL=C.UTF-8

echo "=== [3/7] Instalando ecosistema KDE / Plasma Mobile 6 (sin juegos), SSH y drivers genéricos ==="
apt-get update -qq
apt-get install -y --no-install-recommends \
    openssh-server \
    plasma-dialer spacebar plasma-phonebook qmlkonsole dolphin koko kclock kalk kweather \
    krecorder angelfish okular-mobile kwrite elisa plasma-discover \
    plasma-discover-backend-flatpak xdg-desktop-portal-kde kdeconnect \
    pulseaudio-utils hunspell-es iw brightnessctl v4l-utils zstd curl dconf-cli \
    libcamera-ipa gstreamer1.0-libcamera gstreamer1.0-gtk4 gstreamer1.0-tools \
    gstreamer1.0-plugins-good gstreamer1.0-plugins-bad gstreamer1.0-plugins-ugly gstreamer1.0-libav \
    gir1.2-gtk-4.0 gir1.2-gstreamer-1.0 python3-gi python3-gi-cairo python3-pyqt6

apt-mark manual \
    openssh-server gstreamer1.0-gtk4 gstreamer1.0-libcamera gir1.2-gtk-4.0 \
    gir1.2-gstreamer-1.0 libcamera-ipa python3-gi-cairo python3-pyqt6 dconf-cli \
    v4l-utils pulseaudio-utils hunspell-es iw brightnessctl

systemctl enable ssh.service 2>/dev/null || systemctl enable sshd.service 2>/dev/null || true

echo "=== [4/7] Purgando apps sobrantes de Phosh / GNOME (conservando Plasma y base Mobian) ==="
PHOSH_PKGS=(
    gnome-calendar gnome-console gnome-contacts gnome-control-center gnome-snapshot
    gnome-software gnome-software-plugin-deb gnome-software-plugin-flatpak
    gnome-software-plugin-fwupd gnome-sound-recorder loupe yelp powersupply-gtk
    onboard onboard-data malcontent-gui mobian-tweaks-phosh xdg-desktop-portal-phosh
    gnome-user-docs gnome-remote-desktop gnome-user-share
)
TO_PURGE=()
for p in "${PHOSH_PKGS[@]}"; do
    dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "install ok installed" && TO_PURGE+=("$p")
done
if [ ${#TO_PURGE[@]} -gt 0 ]; then
    apt-get purge -y "${TO_PURGE[@]}"
fi

echo "=== [5/7] Instalando base hardware LG V60 (--core-only, sin blobs propietarios) ==="
bash /tmp/lg-v60-repo/scripts/install-userspace.sh --core-only --user mobian
depmod -a 7.2.0 2>/dev/null || true

echo "=== [6/7] Limpiando blobs propietarios, datos personales, claves SSH y cachés ==="
# Eliminar blobs propietarios (el usuario final los extraerá localmente desde su propio dispositivo)
rm -rf /lib/firmware/qcom/sm8250/lge/timelm/* \
       /lib/firmware/qcom/sdx55m/* \
       /lib/firmware/modem_pr \
       /usr/share/qcom/sensors/registry/registry/* \
       /usr/share/qcom/registry/registry/* \
       /var/lib/tqftpserv/* \
       /etc/vulkan/icd.d/00-turnip-v60-819.json

# Eliminar datos personales, historiales, redes Wi-Fi guardadas y claves SSH de máquina
rm -f /etc/NetworkManager/system-connections/* \
      /etc/ssh/ssh_host_* \
      /root/.bash_history /home/mobian/.bash_history \
      /home/mobian/.ssh/authorized_keys \
      /var/lib/v60-clock.epoch
: > /etc/machine-id
rm -f /var/lib/dbus/machine-id

apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*
CHROOTEOF

chmod 0755 "$MNT/tmp/v60-chroot-setup.sh"
chroot "$MNT" /usr/bin/qemu-aarch64-static /bin/bash /tmp/v60-chroot-setup.sh

echo "=== [7/7] Desmontando, verificando ext4 y recomprimiendo Release v3 ==="
rm -f "$MNT/usr/bin/qemu-aarch64-static" "$MNT/tmp/v60-chroot-setup.sh"
rm -rf "$MNT/tmp/lg-v60-repo"
for mp in dev/pts dev proc sys run; do
    mountpoint -q "$MNT/$mp" && umount -l "$MNT/$mp" || true
done
umount "$MNT"
rmdir "$MNT"
trap - EXIT INT TERM

e2fsck -f -y "$IMG" || true
cd "$REL_DIR"
echo "Comprimiendo mobian-v60-timelm-rootfs.img.zst ..."
zstd -f -T0 -19 "$IMG" -o "$REL_DIR/mobian-v60-timelm-rootfs.img.zst"
echo "Comprimiendo mobian-v60-timelm-rootfs.img.zip ..."
rm -f "$REL_DIR/mobian-v60-timelm-rootfs.img.zip"
zip -1 "$REL_DIR/mobian-v60-timelm-rootfs.img.zip" "$(basename "$IMG")"

echo "Actualizando SHA256SUMS.txt ..."
sha256sum boot.img dtbo.img hexagonrpcd-arm64.tar.gz Image.gz initramfs.cpio.gz \
          kernel-modules-7.2.0-timelm.tar.zst mobian-v60-timelm-rootfs.img.zst \
          recovery.img sm8250-lge-timelm.dtb vbmeta.img > SHA256SUMS.txt
sha256sum -c SHA256SUMS.txt
ls -lh "$REL_DIR/mobian-v60-timelm-rootfs.img"*
echo "RELEASE_V3_ROOTFS_READY"
