#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ]; then
    echo "Uso: $0 <ruta-busybox-arm64-estatico> [salida-initramfs.cpio.gz] [ruta-firmware-qcom]"
    exit 1
fi

BUSYBOX_BIN="$(realpath "$1")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_IMG="${2:-initramfs.cpio.gz}"
FW_QCOM_DIR="${3:-/home/dolod/mi-codigo/v60-mainline/firmware-v60/upstream_qcom}"

if [ ! -f "$BUSYBOX_BIN" ]; then
    echo "ERROR: No se encuentra busybox en $BUSYBOX_BIN"
    exit 1
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

mkdir -p "$WORK_DIR"/{bin,sbin,dev,proc,sys,run,tmp,etc,usr,newroot,lib/firmware/qcom}
install -m 0755 "$SCRIPT_DIR/init" "$WORK_DIR/init"
install -m 0755 "$BUSYBOX_BIN" "$WORK_DIR/bin/busybox"

for applet in sh ash mount umount switch_root blkid sleep mkdir cp rm ln sed grep seq head tr sync echo cat; do
    ln -s busybox "$WORK_DIR/bin/$applet"
done

if [ -n "$FW_QCOM_DIR" ] && [ -d "$FW_QCOM_DIR" ]; then
    for fw in a650_sqe.fw a650_gmu.bin; do
        if [ -f "$FW_QCOM_DIR/$fw" ]; then
            install -m 0644 "$FW_QCOM_DIR/$fw" "$WORK_DIR/lib/firmware/qcom/$fw"
            echo "Firmware incluido en initramfs: qcom/$fw"
        else
            echo "AVISO: No se encontró $fw en $FW_QCOM_DIR"
        fi
    done
else
    echo "AVISO: Sin ruta de firmware qcom; initramfs se generará sin a650_sqe.fw/a650_gmu.bin"
fi

(
    cd "$WORK_DIR"
    find . -mindepth 1 | cpio -o -H newc --owner=0:0 2>/dev/null | gzip -9
) > "$OUTPUT_IMG"

ls -lh "$OUTPUT_IMG"
