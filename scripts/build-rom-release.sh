#!/usr/bin/env bash
set -euo pipefail
<<<<<<< HEAD

usage() {
    cat <<'EOF'
Uso:
  build-rom-release.sh --kernel <Image.gz> --dtb <sm8250-lge-timelm.dtb> --initramfs <initramfs.cpio.gz> [--recovery <recovery.img>] [--raw-rootfs <rootfs.ext4.img>] [--out-dir <dir>] [--shrink-rootfs]

Genera una carpeta lista para subir como Release a GitHub con:
  - boot.img        (Header v2 + AVB 96 MB)
  - recovery.img    (imagen recovery opcional si se pasa --recovery)
  - dtbo.img        (DTBO vacío + AVB 24 MB)
  - vbmeta.img      (AVB flags=3)
  - rootfs.img      (imagen sparse fastboot opcional si se pasa --raw-rootfs)
  - SHA256SUMS.txt
  - README-FLASH.txt
EOF
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KERNEL_IMG=""
DTB_IMG=""
INITRAMFS_IMG=""
RECOVERY_IMG=""
RAW_ROOTFS=""
OUT_DIR="./release-out"
SHRINK_ROOTFS=0

while [ "$#" -gt 0 ]; do
    case "$1" in
        --kernel) KERNEL_IMG="$2"; shift 2 ;;
        --dtb) DTB_IMG="$2"; shift 2 ;;
        --initramfs) INITRAMFS_IMG="$2"; shift 2 ;;
        --recovery) RECOVERY_IMG="$2"; shift 2 ;;
        --raw-rootfs) RAW_ROOTFS="$2"; shift 2 ;;
        --out-dir) OUT_DIR="$2"; shift 2 ;;
        --shrink-rootfs) SHRINK_ROOTFS=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Opción desconocida: $1"; usage; exit 1 ;;
    esac
done

if [ -z "$KERNEL_IMG" ] || [ -z "$DTB_IMG" ] || [ -z "$INITRAMFS_IMG" ]; then
    usage
    exit 1
fi

mkdir -p "$OUT_DIR"

"$SCRIPT_DIR/build-bootimg.sh" "$KERNEL_IMG" "$DTB_IMG" "$INITRAMFS_IMG" "$OUT_DIR/boot.img"
"$SCRIPT_DIR/make-vbmeta-dtbo.sh" "$OUT_DIR"

if [ -n "$RECOVERY_IMG" ]; then
    if [ ! -f "$RECOVERY_IMG" ]; then
        echo "ERROR: No se encuentra $RECOVERY_IMG"
        exit 1
    fi
    cp -f "$RECOVERY_IMG" "$OUT_DIR/recovery.img"
fi

if [ -n "$RAW_ROOTFS" ]; then
    if [ ! -f "$RAW_ROOTFS" ]; then
        echo "ERROR: No se encuentra $RAW_ROOTFS"
        exit 1
    fi
    if ! command -v img2simg >/dev/null 2>&1; then
        echo "ERROR: Falta 'img2simg' (paquete android-sdk-libsparse-utils / android-tools)."
        exit 1
    fi
    WORK_RAW="$(mktemp --tmpdir="$OUT_DIR" rootfs_work_XXXX.img)"
    trap 'rm -f "$WORK_RAW"' EXIT
    echo "=== Preparando rootfs ext4 (etiqueta mobian_root) ==="
    cp --sparse=auto "$RAW_ROOTFS" "$WORK_RAW"
    tune2fs -L mobian_root "$WORK_RAW" >/dev/null
    e2fsck -f -y "$WORK_RAW" >/dev/null || true
    if [ "$SHRINK_ROOTFS" -eq 1 ]; then
        resize2fs -M "$WORK_RAW"
    fi
    echo "=== Convirtiendo rootfs.img a formato Android sparse (img2simg) ==="
    img2simg "$WORK_RAW" "$OUT_DIR/rootfs.img"
    rm -f "$WORK_RAW"
fi

cat > "$OUT_DIR/README-FLASH.txt" <<'EOF'
LG V60 ThinQ 5G (LM-V600TM / timelm) — Paquete de instalación Fastboot

Requisitos: Bootloader desbloqueado y herramienta 'fastboot'.
Uso rápido con el script del repositorio:
  ./scripts/flash-rom.sh --release-dir . --slot b --flash-userdata

O manualmente con fastboot (ranura b):
  fastboot --disable-verity --disable-verification flash vbmeta_b vbmeta.img
  fastboot flash dtbo_b dtbo.img
  fastboot flash boot_b boot.img
  fastboot flash recovery_b recovery.img  # (si recovery.img está presente)
  fastboot flash userdata rootfs.img   # (solo si rootfs.img está presente; borra userdata)
  fastboot set_active b
  fastboot reboot

Si 'rootfs.img' fue compactado, al primer arranque ejecuta en el teléfono:
  sudo resize2fs /dev/sda28
EOF

echo "=== Generando SHA256SUMS.txt ==="
(
    cd "$OUT_DIR"
    FILES=(boot.img dtbo.img vbmeta.img README-FLASH.txt)
    [ -f recovery.img ] && FILES+=(recovery.img)
    [ -f rootfs.img ] && FILES+=(rootfs.img)
    sha256sum "${FILES[@]}" > SHA256SUMS.txt
)

=======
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
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
ls -lh "$OUT_DIR"
