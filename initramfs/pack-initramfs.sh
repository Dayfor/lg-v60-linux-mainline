<<<<<<< HEAD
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
=======
#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$DIR/build-initramfs.sh" "$@"
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
