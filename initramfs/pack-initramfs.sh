#!/bin/bash
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INITRAMFS_DIR="$DIR/initramfs"
OUTPUT="$DIR/initramfs.cpio.gz"

echo "Packing initramfs from $INITRAMFS_DIR -> $OUTPUT..."
chmod +x "$INITRAMFS_DIR/init" "$INITRAMFS_DIR/bin/busybox"

cd "$INITRAMFS_DIR"
find . -mindepth 1 | cpio -o -H newc --owner=0:0 2>/dev/null | gzip -9 > "$OUTPUT"
echo "Done! Output: $OUTPUT ($(du -h "$OUTPUT" | cut -f1))"
