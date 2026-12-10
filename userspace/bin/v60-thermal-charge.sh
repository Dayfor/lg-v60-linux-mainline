#!/bin/sh
CHG_MAX="/sys/class/power_supply/pm8150b-charger/current_max"
CHG_ONLINE="/sys/class/power_supply/pm8150b-charger/online"
BATT_TEMP="/sys/class/power_supply/qcom-battery/temp"

while true; do
    if [ -f "$CHG_ONLINE" ] && [ "$(cat "$CHG_ONLINE" 2>/dev/null)" = "1" ] && [ -w "$CHG_MAX" ]; then
        TEMP=$(cat "$BATT_TEMP" 2>/dev/null || echo 350)
        if [ "$TEMP" -ge 395 ]; then
            TARGET=900000
        elif [ "$TEMP" -ge 365 ]; then
            TARGET=1500000
        else
            TARGET=2200000
        fi
        CUR=$(cat "$CHG_MAX" 2>/dev/null || echo 0)
        if [ "$CUR" != "$TARGET" ]; then
            echo "$TARGET" > "$CHG_MAX" 2>/dev/null || true
        fi
    fi
    sleep 10
done
