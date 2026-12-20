#!/usr/bin/env bash
set -euo pipefail
usage() { echo "Uso: build-rom-release.sh --kernel <Image.gz> --dtb <dtb> --initramfs <cpio.gz> [--recovery <img>] [--raw-rootfs <img>] [--out-dir <dir>] [--shrink-rootfs] [--split-rootfs]"; }
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KERNEL_IMG="" DTB_IMG="" INITRAMFS_IMG="" RECOVERY_IMG="" RAW_ROOTFS=""
OUT_DIR="./release-out"; SHRINK_ROOTFS=0; SPLIT_ROOTFS=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        --kernel) KERNEL_IMG="$2"; shift 2 ;; --dtb) DTB_IMG="$2"; shift 2 ;; --initramfs) INITRAMFS_IMG="$2"; shift 2 ;;
        --recovery) RECOVERY_IMG="$2"; shift 2 ;; --raw-rootfs) RAW_ROOTFS="$2"; shift 2 ;; --out-dir) OUT_DIR="$2"; shift 2 ;;
        --shrink-rootfs) SHRINK_ROOTFS=1; shift ;; --split-rootfs) SPLIT_ROOTFS=1; shift ;;
        *) usage; exit 1 ;;
    esac
done
[ -n "$KERNEL_IMG" ] && [ -n "$DTB_IMG" ] && [ -n "$INITRAMFS_IMG" ] || { usage; exit 1; }
mkdir -p "$OUT_DIR"
"$SCRIPT_DIR/build-bootimg.sh" "$KERNEL_IMG" "$DTB_IMG" "$INITRAMFS_IMG" "$OUT_DIR/boot.img"
"$SCRIPT_DIR/make-vbmeta-dtbo.sh" "$OUT_DIR"
[ -n "$RECOVERY_IMG" ] && { [ -f "$RECOVERY_IMG" ] || exit 1; cp -f "$RECOVERY_IMG" "$OUT_DIR/recovery.img"; }
if [ -n "$RAW_ROOTFS" ]; then
    [ -f "$RAW_ROOTFS" ] && command -v img2simg >/dev/null 2>&1 || exit 1
    WORK_RAW="$(mktemp --tmpdir="$OUT_DIR" rootfs_work_XXXX.img)"; trap 'rm -f "$WORK_RAW"' EXIT
    cp --sparse=auto "$RAW_ROOTFS" "$WORK_RAW"; tune2fs -L mobian_root "$WORK_RAW" >/dev/null; e2fsck -f -y "$WORK_RAW" >/dev/null || true
    [ "$SHRINK_ROOTFS" -eq 1 ] && resize2fs -M "$WORK_RAW"
    rm -f "$OUT_DIR/rootfs.img" "$OUT_DIR"/rootfs.img.part*; img2simg "$WORK_RAW" "$OUT_DIR/rootfs.img"; rm -f "$WORK_RAW"
    if [ "$SPLIT_ROOTFS" -eq 1 ] || [ "$(stat -c%s "$OUT_DIR/rootfs.img")" -gt 2044723200 ]; then
        split -b 1900M "$OUT_DIR/rootfs.img" "$OUT_DIR/rootfs.img.part"; rm -f "$OUT_DIR/rootfs.img"
    fi
fi
cat > "$OUT_DIR/README-FLASH.txt" <<'README'
LG V60 ThinQ 5G (LM-V600TM / timelm) — Fastboot Release
Uso rápido: ./scripts/flash-rom.sh --release-dir . --slot b --flash-userdata
Manual: fastboot --disable-verity --disable-verification flash vbmeta_b vbmeta.img && fastboot flash dtbo_b dtbo.img && fastboot flash boot_b boot.img && fastboot flash userdata rootfs.img && fastboot set_active b && fastboot reboot
Primer arranque: sudo resize2fs /dev/sda28
README
( cd "$OUT_DIR"; FILES=(boot.img dtbo.img vbmeta.img README-FLASH.txt); [ -f recovery.img ] && FILES+=(recovery.img); [ -f rootfs.img ] && FILES+=(rootfs.img); for p in rootfs.img.part*; do [ -f "$p" ] && FILES+=("$p"); done; sha256sum "${FILES[@]}" > SHA256SUMS.txt )
ls -lh "$OUT_DIR"
