#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 3 ]; then
    echo "Uso: $0 <Image.gz> <sm8250-lge-timelm.dtb> <initramfs.cpio.gz> [salida-boot.img]"
    exit 1
fi

KERNEL_IMG="$1"
DTB_IMG="$2"
INITRAMFS_IMG="$3"
OUTPUT_IMG="${4:-boot-v60-mainline.img}"

MKBOOTIMG="${MKBOOTIMG:-mkbootimg}"
AVBTOOL="${AVBTOOL:-avbtool}"
<<<<<<< HEAD
CMDLINE="${CMDLINE:-console=tty0 fbcon=nodefer arm-smmu.disable_bypass=0 loglevel=4 pcie_aspm.policy=default transparent_hugepage=madvise cpuidle.governor=teo msm.disable_acd=1}"
=======
CMDLINE="${CMDLINE:-console=tty0 fbcon=nodefer arm-smmu.disable_bypass=0 loglevel=4 pcie_aspm.policy=default mitigations=off transparent_hugepage=madvise cpuidle.governor=teo msm.disable_acd=1}"
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6

for f in "$KERNEL_IMG" "$DTB_IMG" "$INITRAMFS_IMG"; do
    if [ ! -f "$f" ]; then
        echo "ERROR: Archivo no encontrado: $f"
        exit 1
    fi
done

echo "=== Empaquetando $OUTPUT_IMG (Header v2) ==="
rm -f "$OUTPUT_IMG"
"$MKBOOTIMG" \
    --header_version 2 \
    --kernel "$KERNEL_IMG" \
    --ramdisk "$INITRAMFS_IMG" \
    --dtb "$DTB_IMG" \
    --pagesize 0x00001000 \
    --base 0x00000000 \
    --kernel_offset 0x00200000 \
    --ramdisk_offset 0x01000000 \
    --second_offset 0x00000000 \
    --tags_offset 0x00000100 \
    --dtb_offset 0x0000000001f00000 \
    --cmdline "$CMDLINE" \
    --output "$OUTPUT_IMG"

echo "=== Añadiendo AVB Hash Footer (96 MB / 100663296 bytes) ==="
"$AVBTOOL" add_hash_footer \
    --partition_size 100663296 \
    --partition_name boot \
    --algorithm NONE \
    --image "$OUTPUT_IMG"

ls -lh "$OUTPUT_IMG"
