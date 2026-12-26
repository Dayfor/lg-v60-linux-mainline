#!/bin/bash
# LG V60 ThinQ 5G (SM8250 / timelm) — Post-Flash Hardware & Services Verification Suite
# Safe, read-only health check for Mobian Plasma Mobile on Linux mainline.
#
# Usage:
#   ./scripts/v60-verify-boot.sh          (run directly on the V60)
#   ssh mobian@192.168.1.28 'bash -s' < scripts/v60-verify-boot.sh
set -u

PASS=0
WARN=0
FAIL=0

ok()   { printf "  [PASS] %s\n" "$1"; PASS=$((PASS + 1)); }
warn() { printf "  [WARN] %s\n" "$1"; WARN=$((WARN + 1)); }
fail() { printf "  [FAIL] %s\n" "$1"; FAIL=$((FAIL + 1)); }

echo "=== LG V60 Post-Flash Verification ($(date -Iseconds)) ==="
echo "Kernel: $(uname -r) $(uname -v)"
TAINT=$(cat /proc/sys/kernel/tainted 2>/dev/null || echo "?")
echo "Tainted: $TAINT"
echo

echo "[1/7] Core & Power"
if [ -d /sys/class/power_supply/pm8150b-charger ]; then
    ON=$(cat /sys/class/power_supply/pm8150b-charger/online 2>/dev/null || echo "?")
    CUR=$(cat /sys/class/power_supply/pm8150b-charger/current_now 2>/dev/null || echo "?")
    ok "pm8150b-charger present (online=$ON, current_now=$CUR uA)"
else
    fail "pm8150b-charger missing"
fi
if [ -d /sys/class/power_supply/qcom-battery ]; then
    CAP=$(cat /sys/class/power_supply/qcom-battery/capacity 2>/dev/null || echo "?")
    BCUR=$(cat /sys/class/power_supply/qcom-battery/current_now 2>/dev/null || echo "?")
    ok "qcom-battery present (capacity=${CAP}%, current_now=$BCUR uA)"
else
    fail "qcom-battery missing"
fi
if [ -d /sys/class/power_supply/wireless ]; then
    ok "wireless charger psy present"
else
    warn "wireless charger psy missing"
fi

echo
echo "[2/7] Display, LHBM & DRM"
if ls /dev/dri/card* >/dev/null 2>&1; then
    ok "DRM device present ($(ls /dev/dri/card* | tr '\n' ' '))"
else
    fail "No /dev/dri/card* device"
fi
LHBM=$(find /sys/devices -name lhbm 2>/dev/null | head -n 1)
if [ -n "$LHBM" ]; then
    ok "OLED LHBM sysfs present ($LHBM = $(cat "$LHBM" 2>/dev/null || echo '?'))"
else
    warn "OLED LHBM sysfs missing"
fi

echo
echo "[3/7] Fingerprint & QTEE"
if [ -c /dev/esfp0 ]; then
    ok "/dev/esfp0 present (v60_et713)"
else
    warn "/dev/esfp0 missing"
fi
if grep -q "et713-irq" /proc/interrupts 2>/dev/null; then
    ok "et713-irq registered in /proc/interrupts"
else
    warn "et713-irq not found in /proc/interrupts"
fi
if [ -c /dev/tee0 ]; then
    ok "/dev/tee0 present (qcomtee)"
else
    warn "/dev/tee0 missing"
fi

echo
echo "[4/7] Cameras & Venus HW Codecs"
V_DEC=$(grep -l "qcom-venus-decoder" /sys/class/video4linux/*/name 2>/dev/null | head -n 1)
V_ENC=$(grep -l "qcom-venus-encoder" /sys/class/video4linux/*/name 2>/dev/null | head -n 1)
[ -n "$V_DEC" ] && ok "Venus decoder present ($(basename "$(dirname "$V_DEC")"))" || warn "Venus decoder missing"
[ -n "$V_ENC" ] && ok "Venus encoder present ($(basename "$(dirname "$V_ENC")"))" || warn "Venus encoder missing"
VCM_COUNT=$(grep -l "dw9807" /sys/class/video4linux/*/name 2>/dev/null | wc -l)
[ "$VCM_COUNT" -gt 0 ] && ok "dw9807 VCM subdevs found: $VCM_COUNT" || warn "No dw9807 VCM subdevs found"

echo
echo "[5/7] Audio & NFC"
if [ -d /proc/asound/card0 ]; then
    ok "ALSA sound card present ($(cat /proc/asound/cards 2>/dev/null | head -n 1 | xargs))"
else
    fail "No ALSA sound card"
fi
if [ -d /sys/class/nfc/nfc0 ]; then
    ok "NFC device nfc0 present"
else
    warn "NFC device nfc0 missing"
fi

echo
echo "[6/7] SDX55M 5G Modem & Connectivity"
if ip link show wlp1s0 >/dev/null 2>&1; then
    ok "Wi-Fi interface wlp1s0 present"
else
    warn "Wi-Fi interface wlp1s0 missing"
fi
if ip link show mhi_hwip0 >/dev/null 2>&1; then
    ok "Modem netdev mhi_hwip0 present"
else
    warn "Modem netdev mhi_hwip0 missing"
fi
if command -v mmcli >/dev/null 2>&1; then
    M_STATE=$(mmcli -m any 2>/dev/null | sed -n 's/.*state: //p' | head -n 1 | xargs)
    if [ -n "$M_STATE" ]; then
        ok "ModemManager modem state: $M_STATE"
    else
        warn "ModemManager has no active modem"
    fi
else
    warn "mmcli not installed"
fi

echo
echo "[7/7] Systemd Services & Suspend"
for svc in ModemManager v60-sdx55-init.service v60-thermal-manager.service; do
    if systemctl list-unit-files "$svc" >/dev/null 2>&1 && systemctl list-unit-files "$svc" | grep -q "^$svc"; then
        ST=$(systemctl is-active "$svc" 2>/dev/null || echo "unknown")
        if [ "$ST" = "active" ]; then
            ok "$svc is active"
        else
            warn "$svc is $ST"
        fi
    fi
done
if [ -r /sys/power/suspend_stats/success ]; then
    ok "s2idle stats: success=$(cat /sys/power/suspend_stats/success) fail=$(cat /sys/power/suspend_stats/fail)"
fi

echo
echo "=== Summary: PASS=$PASS WARN=$WARN FAIL=$FAIL ==="
exit "$FAIL"
