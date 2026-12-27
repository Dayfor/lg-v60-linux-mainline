#!/bin/bash
set -u

BASE=/opt/v60-ims-bridge/runtime-bundle
MOD=/opt/v60-ims-bridge/modules/v60_mdm_shim.ko
LOG=/run/v60-vss-ims.log

echo "=== v60-vss-ims start $(date) ===" > "$LOG"

# Wait for QRTR node 3 (SDX55M) up to 40s
for i in $(seq 1 40); do
  if qrtr-lookup 2>/dev/null | awk '$4 == 3' | grep -q .; then
    echo "QRTR node 3 online at t=${i}s" >> "$LOG"
    break
  fi
  sleep 1
done

# Ensure ESOC shim and binderfs are ready
if [ -f "$MOD" ] && ! lsmod | grep -q "^v60_mdm_shim"; then
  insmod "$MOD" >> "$LOG" 2>&1 || true
fi
mkdir -p /dev/binderfs /data/vendor/radio
mountpoint -q /dev/binderfs || mount -t binder binder /dev/binderfs
ln -sf /dev/binderfs/binder /dev/binder
ln -sf /dev/binderfs/hwbinder /dev/hwbinder
ln -sf /dev/binderfs/vndbinder /dev/vndbinder

# Ensure hwservicemanager is running
HWSM_PID=""
if ! pgrep -x hwservicemanager >/dev/null 2>&1; then
  LD_LIBRARY_PATH="$BASE/lib64" LD_PRELOAD="$BASE/lib64/v60_android_shim.so" \
    "$BASE/bin/linker64" "$BASE/bin/hwservicemanager" >/run/v60-hwsm-ims.log 2>&1 &
  HWSM_PID=$!
  sleep 1
fi

cleanup() {
  [ -n "$HWSM_PID" ] && kill "$HWSM_PID" 2>/dev/null || true
}
trap cleanup EXIT TERM INT

exec env LD_LIBRARY_PATH="$BASE/lib64" LD_PRELOAD="$BASE/lib64/v60_android_shim.so" \
  "$BASE/bin/linker64" "$BASE/bin/vendor.lge.hardware.vss_ims@1.0-service" >> "$LOG" 2>&1
