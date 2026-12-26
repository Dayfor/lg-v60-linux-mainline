#!/usr/bin/env bash
# Suite automatica de verificacion post-flasheo para LG V60 ThinQ 5G (timelm)
# Uso: ./scripts/v60-verify-live.sh [user@ip]
# Si no se pasa host, se ejecuta localmente en el V60.

set -uo pipefail

TARGET="${1:-}"
PASS=0
WARN=0
FAIL=0

ok()   { echo "  [OK]   $1"; PASS=$((PASS + 1)); }
warn() { echo "  [WARN] $1"; WARN=$((WARN + 1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL + 1)); }

run_sh() {
    if [ -n "$TARGET" ]; then
        ssh -o StrictHostKeyChecking=no -o ConnectTimeout=6 "$TARGET" "$1"
    else
        bash -c "$1"
    fi
}

echo "=== LG V60 Mainline Post-Flash Verification ==="
[ -n "$TARGET" ] && echo "Target: $TARGET" || echo "Target: local"

UNAME="$(run_sh 'uname -r')"
echo "Kernel: $UNAME"

TAINT="$(run_sh 'cat /proc/sys/kernel/tainted 2>/dev/null || echo err')"
if [ "$TAINT" = "0" ]; then ok "kernel tainted=0"; else fail "kernel tainted=$TAINT"; fi

SDDM="$(run_sh 'systemctl is-active sddm 2>/dev/null || true')"
if [ "$SDDM" = "active" ]; then ok "sddm=active"; else fail "sddm=$SDDM"; fi

PLASMA="$(run_sh 'pgrep -x plasmashell >/dev/null && echo active || echo inactive')"
if [ "$PLASMA" = "active" ]; then ok "plasmashell=active"; else fail "plasmashell=$PLASMA"; fi

FAILED_UNITS="$(run_sh 'systemctl --failed --no-legend 2>/dev/null | wc -l')"
if [ "$FAILED_UNITS" = "0" ]; then ok "systemd failed units=0"; else warn "systemd failed units=$FAILED_UNITS"; fi

# Hardware hardening / memory
if run_sh 'test -e /dev/ntsync'; then ok "/dev/ntsync present"; else warn "/dev/ntsync missing"; fi
ZRAM_COMP="$(run_sh 'cat /sys/block/zram0/comp_algorithm 2>/dev/null || echo none')"
if echo "$ZRAM_COMP" | grep -q '\[lz4\]'; then ok "zram0=[lz4]"; else warn "zram0=$ZRAM_COMP"; fi

# Battery / charger / thermals
B_CAP="$(run_sh 'cat /sys/class/power_supply/qcom-battery/capacity 2>/dev/null || echo err')"
B_V="$(run_sh 'cat /sys/class/power_supply/qcom-battery/voltage_now 2>/dev/null || echo err')"
B_T="$(run_sh 'cat /sys/class/power_supply/qcom-battery/temp 2>/dev/null || echo err')"
if [ "$B_CAP" != "err" ] && [ "$B_CAP" -ge 0 ] && [ "$B_CAP" -le 100 ] 2>/dev/null; then
    ok "battery: cap=${B_CAP}% v=${B_V}uV temp=${B_T}dC"
else
    fail "battery unreadable (cap=$B_CAP)"
fi

PM_CDEVS="$(run_sh 'for z in /sys/class/thermal/thermal_zone*; do [ "$(cat $z/type 2>/dev/null)" = "pm8150b-thermal" ] && ls $z/cdev* 2>/dev/null | wc -l; done' | tail -n 1)"
if [ "${PM_CDEVS:-0}" -gt 0 ] 2>/dev/null; then ok "pm8150b-thermal cdevs=$PM_CDEVS"; else warn "pm8150b-thermal cdevs=${PM_CDEVS:-0}"; fi

# Wireless charger & NFC
if run_sh 'test -d /sys/class/power_supply/wireless'; then ok "wireless charger (idtp9222) present"; else warn "wireless charger missing"; fi
if run_sh 'test -e /sys/class/nfc/nfc0'; then ok "NFC /sys/class/nfc/nfc0 bound"; else warn "NFC nfc0 missing"; fi

# Audio & Display & Firewall
if run_sh 'systemctl is-active --quiet v60-thermal-manager.service'; then ok "v60-thermal-manager=active"; else warn "v60-thermal-manager inactive"; fi
if run_sh 'ls /dev/video* >/dev/null 2>&1'; then ok "V4L2 video nodes present"; else warn "no /dev/video* nodes"; fi

# Check modem / QRTR
if run_sh 'command -v qrtr-lookup >/dev/null 2>&1 && qrtr-lookup 2>/dev/null | grep -q "User Identity"'; then
    ok "SDX55M QRTR UIM online"
else
    warn "SDX55M QRTR UIM not currently listed"
fi

# Check USB reconnect storm
USB_IRQS="$(run_sh 'awk "/cc-state-change|attach-detach|usbin-plugin|wdog-bark/ {print \$NF\":\"\$2}" /proc/interrupts | tr "\n" " "')"
ok "charger IRQs: $USB_IRQS"

echo "=== Summary: PASS=$PASS WARN=$WARN FAIL=$FAIL ==="
[ "$FAIL" -eq 0 ]
