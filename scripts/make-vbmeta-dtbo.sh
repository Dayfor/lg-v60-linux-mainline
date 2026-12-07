#!/usr/bin/env bash
set -euo pipefail

OUT_DIR="${1:-./out}"
AVBTOOL="${AVBTOOL:-avbtool}"

mkdir -p "$OUT_DIR"

echo "=== Generando vbmeta.img (verificación desactivada, flags=3) ==="
rm -f "$OUT_DIR/vbmeta.img"
"$AVBTOOL" make_vbmeta_image \
    --flags 3 \
    --padding_size 65536 \
    --output "$OUT_DIR/vbmeta.img"

echo "=== Generando dtbo.img vacío con firma AVB (24 MB / 25165824 bytes) ==="
rm -f "$OUT_DIR/dtbo.img"
python3 - "$OUT_DIR/dtbo.img" <<'PY'
import struct, sys

# Empty Android DTBO image header (magic=0xd7b7ab1e, total_size=0x20, header_size=0x20, page_size=0x1000)
hdr = struct.pack(">IIIIIIII", 0xD7B7AB1E, 0x20, 0x20, 0, 0, 0, 0x1000, 0)
with open(sys.argv[1], "wb") as f:
    f.write(hdr)
    f.write(b"\x00" * (4096 - len(hdr)))
PY

"$AVBTOOL" add_hash_footer \
    --partition_size 25165824 \
    --partition_name dtbo \
    --algorithm NONE \
    --prop com.android.build.dtbo.fingerprint:lge/timelm/timelm:11/RKQ1.210420.001/230611834f557:user/release-keys \
    --image "$OUT_DIR/dtbo.img"

ls -lh "$OUT_DIR/vbmeta.img" "$OUT_DIR/dtbo.img"
