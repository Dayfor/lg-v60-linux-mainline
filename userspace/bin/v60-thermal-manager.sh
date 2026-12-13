#!/bin/sh

CHG_MAX="/sys/class/power_supply/pm8150b-charger/current_max"
CHG_ONLINE="/sys/class/power_supply/pm8150b-charger/online"
BATT_TEMP="/sys/class/power_supply/qcom-battery/temp"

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
            cluster0-thermal|cluster1-thermal|cpu*-thermal|pm8150l-thermal|pm8150-thermal)
                T=$(cat "$z/temp" 2>/dev/null || echo 0)
                [ "$T" -gt "$MAX_T" ] && MAX_T="$T"
                ;;
        esac
    done
    echo "$MAX_T"
}

get_skin_temp() {
    for z in /sys/class/thermal/thermal_zone*; do
        [ "$(cat "$z/type" 2>/dev/null)" = "skin-thermal" ] && cat "$z/temp" 2>/dev/null && return
    done
    echo 0
}

while true; do
    BTEMP=$(cat "$BATT_TEMP" 2>/dev/null || echo 350)

    # Limitar corriente hacia abajo por temperatura alta de bateria sin forzar hacia arriba
    if [ -f "$CHG_ONLINE" ] && [ "$(cat "$CHG_ONLINE" 2>/dev/null)" = "1" ] && [ -w "$CHG_MAX" ]; then
        CUR_I=$(cat "$CHG_MAX" 2>/dev/null || echo 0)
        if [ "$BTEMP" -ge 450 ] && [ "$CUR_I" -gt 500000 ]; then
            echo 500000 > "$CHG_MAX" 2>/dev/null || true
        elif [ "$BTEMP" -ge 410 ] && [ "$CUR_I" -gt 900000 ]; then
            echo 900000 > "$CHG_MAX" 2>/dev/null || true
        elif [ "$BTEMP" -ge 380 ] && [ "$CUR_I" -gt 1500000 ]; then
            echo 1500000 > "$CHG_MAX" 2>/dev/null || true
        fi
    fi

    # Respetar el perfil de energía seleccionado por el usuario (Ahorro / Equilibrado / Máximo)
    PROF="balanced"
    if [ -r /var/lib/v60-perf-profile ]; then
        PROF=$(cat /var/lib/v60-perf-profile 2>/dev/null)
    elif [ -r /run/v60-perf-profile ]; then
        PROF=$(cat /run/v60-perf-profile 2>/dev/null)
    fi
    case "$PROF" in
        powersave)
            S_TGT=1248000; G_TGT=1478400; P_TGT=1516800 ;;
        balanced)
            S_TGT=1516800; G_TGT=1862400; P_TGT=2073600 ;;
        *)
            S_TGT=1804800; G_TGT=2419200; P_TGT=2841600 ;;
    esac

    # Reducir frecuencia CPU por temperatura alta de SoC, piel (skin-thermal) o bateria
    SOC_TEMP=$(get_max_soc_temp)
    SKIN_TEMP=$(get_skin_temp)
    if [ "$SOC_TEMP" -ge 88000 ] || [ "$BTEMP" -ge 450 ] || [ "$SKIN_TEMP" -ge 52000 ]; then
        [ "$S_TGT" -gt 1248000 ] && S_TGT=1248000
        [ "$G_TGT" -gt 1555200 ] && G_TGT=1555200
        [ "$P_TGT" -gt 1612800 ] && P_TGT=1612800
    elif [ "$SOC_TEMP" -ge 82000 ] || [ "$BTEMP" -ge 420 ] || [ "$SKIN_TEMP" -ge 46000 ]; then
        [ "$S_TGT" -gt 1516800 ] && S_TGT=1516800
        [ "$G_TGT" -gt 1862400 ] && G_TGT=1862400
        [ "$P_TGT" -gt 2073600 ] && P_TGT=2073600
    fi
    set_cpu_max "$S_TGT" "$G_TGT" "$P_TGT"

    sleep 10
done
