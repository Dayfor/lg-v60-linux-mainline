#!/bin/sh

CHG_MAX="/sys/class/power_supply/pm8150b-charger/current_max"
CHG_ONLINE="/sys/class/power_supply/pm8150b-charger/online"
BATT_TEMP="/sys/class/power_supply/qcom-battery/temp"

[ -x /usr/sbin/iw ] && /usr/sbin/iw dev wlan0 set power_save on 2>/dev/null || true

set_cpu_max() {
    S_MAX="$1"
    G_MAX="$2"
    P_MAX="$3"
    for c in 0 1 2 3; do
        [ -w "/sys/devices/system/cpu/cpu${c}/cpufreq/scaling_max_freq" ] && echo "$S_MAX" > "/sys/devices/system/cpu/cpu${c}/cpufreq/scaling_max_freq" 2>/dev/null || true
    done
    for c in 4 5 6; do
        [ -w "/sys/devices/system/cpu/cpu${c}/cpufreq/scaling_max_freq" ] && echo "$G_MAX" > "/sys/devices/system/cpu/cpu${c}/cpufreq/scaling_max_freq" 2>/dev/null || true
    done
    [ -w "/sys/devices/system/cpu/cpu7/cpufreq/scaling_max_freq" ] && echo "$P_MAX" > "/sys/devices/system/cpu/cpu7/cpufreq/scaling_max_freq" 2>/dev/null || true
}

get_max_soc_temp() {
    MAX_T=0
    for z in /sys/class/thermal/thermal_zone*; do
        TYPE=$(cat "$z/type" 2>/dev/null)
        case "$TYPE" in
            cluster0-thermal|cluster1-thermal|pm8150l-thermal|pm8150-thermal)
                T=$(cat "$z/temp" 2>/dev/null || echo 0)
                [ "$T" -gt "$MAX_T" ] && MAX_T="$T"
                ;;
        esac
    done
    echo "$MAX_T"
}

while true; do
    if [ -f "$CHG_ONLINE" ] && [ "$(cat "$CHG_ONLINE" 2>/dev/null)" = "1" ] && [ -w "$CHG_MAX" ]; then
        BTEMP=$(cat "$BATT_TEMP" 2>/dev/null || echo 350)
        if [ "$BTEMP" -ge 395 ]; then
            TARGET_I=900000
        elif [ "$BTEMP" -ge 365 ]; then
            TARGET_I=1500000
        else
            TARGET_I=2200000
        fi
        CUR_I=$(cat "$CHG_MAX" 2>/dev/null || echo 0)
        [ "$CUR_I" != "$TARGET_I" ] && echo "$TARGET_I" > "$CHG_MAX" 2>/dev/null || true
    fi

    SOC_TEMP=$(get_max_soc_temp)
    if [ "$SOC_TEMP" -ge 44500 ]; then
        set_cpu_max 1324800 1171200 1171200
    elif [ "$SOC_TEMP" -ge 41000 ]; then
        set_cpu_max 1516800 1478400 1516800
    else
        set_cpu_max 1804800 1862400 2073600
    fi

    sleep 10
done
