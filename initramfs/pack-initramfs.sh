#!/bin/bash
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INITRAMFS_DIR="${1:-$DIR}"
OUTPUT="${2:-$DIR/initramfs.cpio.gz}"

if [ ! -f "$INITRAMFS_DIR/init" ]; then
    echo "ERROR: no se encontró $INITRAMFS_DIR/init" >&2
    exit 1
fi

echo "Packing initramfs from $INITRAMFS_DIR -> $OUTPUT..."
chmod +x "$INITRAMFS_DIR/init"
[ -f "$INITRAMFS_DIR/bin/busybox" ] && chmod +x "$INITRAMFS_DIR/bin/busybox"

cd "$INITRAMFS_DIR"
find . -mindepth 1 ! -name 'initramfs.cpio.gz' ! -name 'pack-initramfs.sh' ! -name 'build-initramfs.sh' | cpio -o -H newc --owner=0:0 2>/dev/null | gzip -9 > "$OUTPUT"
echo "Done! Output: $OUTPUT ($(du -h "$OUTPUT" | cut -f1))"
