#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ]; then
    echo "Uso: $0 <ruta-busybox-arm64-estatico> [salida-initramfs.cpio.gz] [ruta-firmware-qcom] [ruta-firmware-vendor]"
    exit 1
fi

BUSYBOX_BIN="$(realpath "$1")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_IMG="${2:-initramfs.cpio.gz}"
FW_QCOM_DIR="${3:-/home/dolod/mi-codigo/v60-mainline/firmware-v60/upstream_qcom}"
FW_VENDOR_DIR="${4:-/home/dolod/mi-codigo/v60-mainline/firmware-v60/vendor_firmware}"

if [ ! -f "$BUSYBOX_BIN" ]; then
    echo "ERROR: No se encuentra busybox en $BUSYBOX_BIN"
    exit 1
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

mkdir -p "$WORK_DIR"/{bin,sbin,dev,proc,sys,run,tmp,etc,usr,newroot,lib/firmware/qcom/sm8250/lge/timelm}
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
        fi
    done
fi

if [ -n "$FW_VENDOR_DIR" ] && [ -d "$FW_VENDOR_DIR" ]; then
    for fw in a650_zap.mdt a650_zap.b00 a650_zap.b01 a650_zap.b02; do
        if [ -f "$FW_VENDOR_DIR/$fw" ]; then
            install -m 0644 "$FW_VENDOR_DIR/$fw" "$WORK_DIR/lib/firmware/qcom/sm8250/lge/timelm/$fw"
            echo "Firmware incluido en initramfs: qcom/sm8250/lge/timelm/$fw"
        fi
    done
fi

(
    cd "$WORK_DIR"
    find . -mindepth 1 | cpio -o -H newc --owner=0:0 2>/dev/null | gzip -9
) > "$OUTPUT_IMG"

ls -lh "$OUTPUT_IMG"
