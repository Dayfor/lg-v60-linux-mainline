#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ]; then
    echo "Uso: $0 <ruta-busybox-arm64-estatico> [salida-initramfs.cpio.gz] [ruta-firmware-qcom] [ruta-firmware-vendor]"
    exit 1
fi

BUSYBOX_BIN="$(realpath "$1")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_IMG="${2:-initramfs.cpio.gz}"
<<<<<<< HEAD
FW_QCOM_DIR="${3:-${FW_QCOM_DIR:-/lib/firmware/qcom}}"
FW_VENDOR_DIR="${4:-${FW_VENDOR_DIR:-/lib/firmware/qcom/sm8250/lge/timelm}}"

if [ ! -f "$BUSYBOX_BIN" ]; then
    echo "ERROR: No se encuentra busybox en $BUSYBOX_BIN"
=======
FW_QCOM_DIR="${3:-/lib/firmware/qcom}"
FW_VENDOR_DIR="${4:-/lib/firmware/qcom/sm8250/lge/timelm}"

[ -f "$BUSYBOX_BIN" ] || { echo "ERROR: No se encuentra busybox en $BUSYBOX_BIN"; exit 1; }
if file "$BUSYBOX_BIN" 2>/dev/null | grep -q "dynamically linked"; then
    echo "ERROR: $BUSYBOX_BIN es dinámico; se requiere busybox-static ARM64."
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
    exit 1
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

mkdir -p "$WORK_DIR"/{bin,sbin,dev,proc,sys,run,tmp,etc,usr,newroot,lib/firmware/qcom/sm8250/lge/timelm}
install -m 0755 "$SCRIPT_DIR/init" "$WORK_DIR/init"
install -m 0755 "$BUSYBOX_BIN" "$WORK_DIR/bin/busybox"

<<<<<<< HEAD
for applet in sh ash mount umount switch_root blkid sleep mkdir cp mv rm ln sed grep seq head tail tr sync echo cat printf basename dd hexdump reboot poweroff ls ip; do
    ln -s busybox "$WORK_DIR/bin/$applet"
done

MISSING_FW=0
for fw in a650_sqe.fw a650_gmu.bin; do
    if [ -n "$FW_QCOM_DIR" ] && [ -f "$FW_QCOM_DIR/$fw" ]; then
        install -m 0644 "$FW_QCOM_DIR/$fw" "$WORK_DIR/lib/firmware/qcom/$fw"
        echo "Firmware incluido en initramfs: qcom/$fw"
    else
        echo "ERROR: falta firmware GPU requerido: $FW_QCOM_DIR/$fw" >&2
=======
for applet in sh ash mount umount switch_root blkid sleep mkdir cp rm ln sed grep seq head tail tr sync echo cat printf dd hexdump reboot poweroff ip ls telnetd tcpsvd; do
    ln -s busybox "$WORK_DIR/bin/$applet"
done

if [ -x /sbin/fsck.ext4 ] && file /sbin/fsck.ext4 2>/dev/null | grep -q "statically linked"; then
    install -m 0755 /sbin/fsck.ext4 "$WORK_DIR/sbin/fsck.ext4"
    ln -s fsck.ext4 "$WORK_DIR/sbin/e2fsck"
fi

MISSING_FW=0
for fw in a650_sqe.fw a650_gmu.bin; do
    if [ -f "$FW_QCOM_DIR/$fw" ]; then
        install -m 0644 "$FW_QCOM_DIR/$fw" "$WORK_DIR/lib/firmware/qcom/$fw"
    else
        echo "ADVERTENCIA: Falta firmware GPU $FW_QCOM_DIR/$fw"
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
        MISSING_FW=1
    fi
done

for fw in a650_zap.mdt a650_zap.b00 a650_zap.b01 a650_zap.b02; do
<<<<<<< HEAD
    if [ -n "$FW_VENDOR_DIR" ] && [ -f "$FW_VENDOR_DIR/$fw" ]; then
        install -m 0644 "$FW_VENDOR_DIR/$fw" "$WORK_DIR/lib/firmware/qcom/sm8250/lge/timelm/$fw"
        echo "Firmware incluido en initramfs: qcom/sm8250/lge/timelm/$fw"
    else
        echo "ERROR: falta firmware ZAP requerido: $FW_VENDOR_DIR/$fw" >&2
=======
    if [ -f "$FW_VENDOR_DIR/$fw" ]; then
        install -m 0644 "$FW_VENDOR_DIR/$fw" "$WORK_DIR/lib/firmware/qcom/sm8250/lge/timelm/$fw"
    else
        echo "ADVERTENCIA: Falta firmware GPU ZAP $FW_VENDOR_DIR/$fw"
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
        MISSING_FW=1
    fi
done

<<<<<<< HEAD
if [ "$MISSING_FW" -ne 0 ] && [ "${ALLOW_MISSING_FW:-0}" != "1" ]; then
    echo "Abortando: pasa las rutas de firmware como argumentos 3 y 4 (o ALLOW_MISSING_FW=1)." >&2
    exit 1
fi

(
    cd "$WORK_DIR"
    find . -mindepth 1 | cpio -o -H newc --owner=0:0 2>/dev/null | gzip -9
) > "$OUTPUT_IMG"

=======
if [ "$MISSING_FW" -ne 0 ] && [ "${ALLOW_MISSING_GPU_FW:-0}" != "1" ]; then
    echo "ERROR: Faltan blobs críticos de Adreno 650 (usa ALLOW_MISSING_GPU_FW=1 para omitir)."
    exit 1
fi

( cd "$WORK_DIR" && find . -mindepth 1 | cpio -o -H newc --owner=0:0 2>/dev/null | gzip -9 ) > "$OUTPUT_IMG"
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
ls -lh "$OUTPUT_IMG"
