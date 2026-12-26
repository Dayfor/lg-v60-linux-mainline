#!/usr/bin/env bash
set -euo pipefail

# Integra el Asistente Inicial V60 (auto-configurador gráfico) y una copia limpia
# del repositorio (sin .git ni release-out) en una imagen rootfs Mobian limpia.
# Uso: sudo ./scripts/integrate-first-boot-rootfs.sh [ruta-a-mobian-v60-timelm-rootfs.img]

if [ "$(id -u)" -ne 0 ]; then
    echo "Ejecuta como root: sudo $0 [ruta-a-rootfs.img]" >&2
    exit 1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMG="${1:-$REPO_DIR/release-out/mobian-v60-timelm-rootfs.img}"

if [ ! -f "$IMG" ]; then
    echo "ERROR: No se encuentra la imagen: $IMG" >&2
    exit 1
fi

MNT="$(mktemp -d /tmp/v60-firstboot-mnt.XXXXXX)"
cleanup() {
    set +e
    mountpoint -q "$MNT" && umount "$MNT" 2>/dev/null || true
    rmdir "$MNT" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

echo "=== [1/3] Montando $IMG ==="
mount -o loop "$IMG" "$MNT"

echo "=== [2/3] Instalando asistente inicial V60 y copia limpia del repo en /opt/v60-repo ==="
install -d -m 0755 "$MNT/usr/local/bin" "$MNT/usr/local/share/applications" \
    "$MNT/home/mobian/.config/autostart" "$MNT/opt/v60-repo"

install -m 0755 "$REPO_DIR/userspace/bin/v60-first-boot-wizard.py" \
    "$MNT/usr/local/bin/v60-first-boot-wizard.py"
install -m 0644 "$REPO_DIR/userspace/applications/system/v60-first-boot.desktop" \
    "$MNT/usr/local/share/applications/v60-first-boot.desktop"
install -m 0644 "$REPO_DIR/userspace/applications/system/v60-first-boot.desktop" \
    "$MNT/home/mobian/.config/autostart/v60-first-boot.desktop"
rm -f "$MNT/home/mobian/.config/v60-first-boot.done"
chown -R 1000:1000 "$MNT/home/mobian/.config/autostart"

rsync -a --delete --exclude '.git' --exclude 'release-out' --exclude '__pycache__' \
    "$REPO_DIR/" "$MNT/opt/v60-repo/"

echo "=== [3/3] Listo — sincronizando y desmontando ==="
sync
echo "Asistente inicial integrado correctamente en $IMG."
