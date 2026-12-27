#!/bin/sh
# Gestor termico unificado para LG V60 ThinQ (SM8250 timelm)
# - Balanced usa frecuencias stock reales (1804 / 2419 / 2841 MHz) sin recorte del 24%
# - Throttling progresivo con histeresis de 4C solo cuando la temperatura sube de verdad
# - Carga PM8150B con histeresis bidireccional (nunca atrapada en 500 mA)

CHG_MAX="/sys/class/power_supply/pm8150b-charger/current_max"
CHG_ONLINE="/sys/class/power_supply/pm8150b-charger/online"
CHG_USB_TYPE="/sys/class/power_supply/pm8150b-charger/usb_type"
TCPM_DIR="/sys/class/power_supply/tcpm-source-psy-c440000.spmi:pmic@2:typec@1500"
BATT_DIR="/sys/class/power_supply/qcom-battery"
BATT_TEMP="$BATT_DIR/temp"
BATT_CAP="$BATT_DIR/capacity"
BATT_VOLT="$BATT_DIR/voltage_now"
BATT_STAT="$BATT_DIR/status"
GPU_MAX="/sys/class/devfreq/3d00000.gpu/max_freq"

THROTTLE_LVL=0
CHG_TGT=2000000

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

# Tune skin-thermal passive trips (sensor idles at ~48C next to SoC; 50C crushed A77 to 825 MHz)
for z in /sys/class/thermal/thermal_zone*; do
    if [ "$(cat "$z/type" 2>/dev/null)" = "skin-thermal" ]; then
        [ -w "$z/trip_point_0_temp" ] && echo 55000 > "$z/trip_point_0_temp" 2>/dev/null || true
        [ -w "$z/trip_point_1_temp" ] && echo 60000 > "$z/trip_point_1_temp" 2>/dev/null || true
    fi
done

while true; do
    BTEMP=$(cat "$BATT_TEMP" 2>/dev/null || echo 350)
    BCAP=$(cat "$BATT_CAP" 2>/dev/null || echo 50)
    BVOLT=$(cat "$BATT_VOLT" 2>/dev/null || echo 3900000)
    BSTAT=$(cat "$BATT_STAT" 2>/dev/null || echo Discharging)

    # Carga PM8150B y Qi con histeresis termica (SDP=500mA, Unknown=1A, pausa >=46C o limite SOC)
    QI_ONLINE_PATH="/sys/class/power_supply/wireless/online"
    QI_EN_PATH="/sys/class/power_supply/wireless/charging_enabled"
    CHG_EN_PATH="/sys/class/power_supply/pm8150b-charger/charging_enabled"
    CHG_END_PATH="/sys/class/power_supply/pm8150b-charger/charge_control_end_threshold"
    USB_ON=$(cat "$CHG_ONLINE" 2>/dev/null || echo 0)
    QI_ON=$(cat "$QI_ONLINE_PATH" 2>/dev/null || echo 0)
    END_LIM=$(cat "$CHG_END_PATH" 2>/dev/null || echo 100)

    # Exclusion mutua USB+Qi ([PWR-14]): si hay cable USB conectado, pausar carga inalambrica Qi
    if [ "$USB_ON" = "1" ] && [ "$QI_ON" = "1" ] && [ -w "$QI_EN_PATH" ]; then
        echo 0 > "$QI_EN_PATH" 2>/dev/null || true
    fi

    if [ "$BTEMP" -ge 460 ] || { [ "$END_LIM" -lt 100 ] 2>/dev/null && [ "$BCAP" -ge "$END_LIM" ] 2>/dev/null; }; then
        [ "$USB_ON" = "1" ] && [ -w "$CHG_EN_PATH" ] && echo 0 > "$CHG_EN_PATH" 2>/dev/null || true
        [ "$QI_ON" = "1" ] && [ -w "$QI_EN_PATH" ] && echo 0 > "$QI_EN_PATH" 2>/dev/null || true
    elif [ "$BTEMP" -le 430 ] && { [ "$END_LIM" -ge 100 ] 2>/dev/null || [ "$BCAP" -le $((END_LIM - 5)) ] 2>/dev/null; }; then
        [ "$USB_ON" = "1" ] && [ -w "$CHG_EN_PATH" ] && [ "$(cat "$CHG_EN_PATH" 2>/dev/null)" = "0" ] && echo 1 > "$CHG_EN_PATH" 2>/dev/null || true
        [ "$USB_ON" != "1" ] && [ "$QI_ON" = "1" ] && [ -w "$QI_EN_PATH" ] && [ "$(cat "$QI_EN_PATH" 2>/dev/null)" = "0" ] && echo 1 > "$QI_EN_PATH" 2>/dev/null || true
    fi

    if [ -f "$CHG_ONLINE" ] && [ "$USB_ON" = "1" ] && [ -w "$CHG_MAX" ]; then
        CUR_I=$(cat "$CHG_MAX" 2>/dev/null || echo 0)
        UTYPE=$(cat "$CHG_USB_TYPE" 2>/dev/null || echo "")
        CAP_I=2000000
        case "$UTYPE" in
            *"[PD]"*)
                TCPM_I=$(cat "$TCPM_DIR/current_max" 2>/dev/null || echo 2500000)
                if [ "$TCPM_I" -ge 500000 ] 2>/dev/null; then
                    CAP_I="$TCPM_I"
                else
                    CAP_I=2500000
                fi
                [ "$CAP_I" -gt 2500000 ] && CAP_I=2500000
                ;;
            *"[DCP]"*|*"[CDP]"*)
                CAP_I=2000000
                ;;
            *"[Unknown]"*)
                # Wall chargers detected as FLOAT/Unknown should not be starved at 500 mA
                CAP_I=1500000
                ;;
            *"[SDP]"*)
                CAP_I=500000
                ;;
        esac
        if [ "$BTEMP" -ge 450 ]; then
            CHG_TGT=500000
        elif [ "$BTEMP" -ge 420 ]; then
            if [ "${CHG_TGT:-$CAP_I}" -le 1000000 ]; then
                [ "$BTEMP" -le 435 ] && CHG_TGT=1500000
            else
                CHG_TGT=1500000
            fi
        elif [ "$BTEMP" -le 400 ]; then
            CHG_TGT="$CAP_I"
        elif [ "${CHG_TGT:-$CAP_I}" -lt 1500000 ]; then
            CHG_TGT=1500000
        fi
        [ "$CHG_TGT" -gt "$CAP_I" ] && CHG_TGT="$CAP_I"
        # Only override kernel ICL when thermal throttling is active or ICL collapsed below 500 mA
        if [ "$CHG_TGT" -gt 0 ] && [ "$CUR_I" -ne "$CHG_TGT" ] && { [ "$BTEMP" -ge 420 ] || [ "$CUR_I" -lt 500000 ]; }; then
            echo "$CHG_TGT" > "$CHG_MAX" 2>/dev/null || true
        fi
    else
        CHG_TGT=2000000
    fi

    # Perfil seleccionado (powersave / balanced / performance / turbo)
    PROF="balanced"
    if [ -r /var/lib/v60-perf-profile ]; then
        PROF=$(cat /var/lib/v60-perf-profile 2>/dev/null)
    elif [ -r /run/v60-perf-profile ]; then
        PROF=$(cat /run/v60-perf-profile 2>/dev/null)
    fi
    case "$PROF" in
        powersave)
            S_TGT=1344000; G_TGT=1670400; P_TGT=1862400; GPU_TGT=400000000 ;;
        balanced)
            S_TGT=1804800; G_TGT=2419200; P_TGT=2841600; GPU_TGT=587000000 ;;
        performance)
            S_TGT=1804800; G_TGT=2419200; P_TGT=2841600; GPU_TGT=587000000 ;;
        turbo)
            S_TGT=1804800; G_TGT=2419200; P_TGT=2841600; GPU_TGT=800000000 ;;
        *)
            S_TGT=1804800; G_TGT=2419200; P_TGT=2841600; GPU_TGT=587000000 ;;
    esac

    # Proteccion anti-UVLO por voltaje/corriente real (no confia ciegamente en status=Charging)
    BCURR=$(cat "$BATT_DIR/current_now" 2>/dev/null || echo 0)
    if [ "$BVOLT" -lt 3550000 ] || { [ "$BCAP" -lt 25 ] && [ "$BCURR" -lt 0 ]; }; then
        [ "$GPU_TGT" -gt 587000000 ] && GPU_TGT=587000000
    fi

    # Throttling termico progresivo con histeresis de 4C
    SOC_TEMP=$(get_max_soc_temp)
    SKIN_TEMP=$(get_skin_temp)
    if [ "$SOC_TEMP" -ge 82000 ] || [ "$BTEMP" -ge 470 ] || [ "$SKIN_TEMP" -ge 64000 ]; then
        THROTTLE_LVL=3
    elif [ "$SOC_TEMP" -ge 72000 ] || [ "$BTEMP" -ge 450 ] || [ "$SKIN_TEMP" -ge 61000 ]; then
        if [ "$THROTTLE_LVL" -lt 2 ]; then
            THROTTLE_LVL=2
        elif [ "$THROTTLE_LVL" -eq 3 ] && [ "$SOC_TEMP" -le 78000 ] && [ "$BTEMP" -le 455 ] && [ "$SKIN_TEMP" -le 60000 ]; then
            THROTTLE_LVL=2
        fi
    elif [ "$SOC_TEMP" -ge 62000 ] || [ "$BTEMP" -ge 430 ] || [ "$SKIN_TEMP" -ge 58000 ]; then
        if [ "$THROTTLE_LVL" -lt 1 ]; then
            THROTTLE_LVL=1
        elif [ "$THROTTLE_LVL" -eq 2 ] && [ "$SOC_TEMP" -le 68000 ] && [ "$BTEMP" -le 435 ] && [ "$SKIN_TEMP" -le 57000 ]; then
            THROTTLE_LVL=1
        elif [ "$THROTTLE_LVL" -eq 3 ] && [ "$SOC_TEMP" -le 78000 ] && [ "$BTEMP" -le 455 ] && [ "$SKIN_TEMP" -le 60000 ]; then
            THROTTLE_LVL=2
        fi
    else
        case "$THROTTLE_LVL" in
            3) [ "$SOC_TEMP" -le 78000 ] && [ "$BTEMP" -le 455 ] && [ "$SKIN_TEMP" -le 60000 ] && THROTTLE_LVL=2 ;;
            2) [ "$SOC_TEMP" -le 68000 ] && [ "$BTEMP" -le 435 ] && [ "$SKIN_TEMP" -le 57000 ] && THROTTLE_LVL=1 ;;
            1) [ "$SOC_TEMP" -le 58000 ] && [ "$BTEMP" -le 410 ] && [ "$SKIN_TEMP" -le 54000 ] && THROTTLE_LVL=0 ;;
        esac
    fi

    case "$THROTTLE_LVL" in
        1)
            [ "$S_TGT" -gt 1708800 ] && S_TGT=1708800
            [ "$G_TGT" -gt 2227200 ] && G_TGT=2227200
            [ "$P_TGT" -gt 2553600 ] && P_TGT=2553600
            ;;
        2)
            [ "$S_TGT" -gt 1516800 ] && S_TGT=1516800
            [ "$G_TGT" -gt 1862400 ] && G_TGT=1862400
            [ "$P_TGT" -gt 2073600 ] && P_TGT=2073600
            [ "$GPU_TGT" -gt 587000000 ] && GPU_TGT=587000000
            ;;
        3)
            [ "$S_TGT" -gt 1171200 ] && S_TGT=1171200
            [ "$G_TGT" -gt 1363200 ] && G_TGT=1363200
            [ "$P_TGT" -gt 1478400 ] && P_TGT=1478400
            [ "$GPU_TGT" -gt 400000000 ] && GPU_TGT=400000000
            ;;
    esac

    CUR_KEY="${S_TGT}:${G_TGT}:${P_TGT}:${GPU_TGT}"
    if [ "$CUR_KEY" != "${LAST_APPLIED_KEY:-}" ] || [ "$THROTTLE_LVL" -gt 0 ]; then
        for pair in "policy0:$S_TGT" "policy4:$G_TGT" "policy7:$P_TGT"; do
            pol="${pair%%:*}"; tgt="${pair##*:}"
            minf=$(cat "/sys/devices/system/cpu/cpufreq/$pol/scaling_min_freq" 2>/dev/null || echo 0)
            [ "$minf" -gt "$tgt" ] && echo "$tgt" > "/sys/devices/system/cpu/cpufreq/$pol/scaling_min_freq" 2>/dev/null || true
        done
        set_cpu_max "$S_TGT" "$G_TGT" "$P_TGT"
        if [ -w "$GPU_MAX" ]; then
            gmin=$(cat /sys/class/devfreq/3d00000.gpu/min_freq 2>/dev/null || echo 0)
            [ "$gmin" -gt "$GPU_TGT" ] && echo "$GPU_TGT" > /sys/class/devfreq/3d00000.gpu/min_freq 2>/dev/null || true
            echo "$GPU_TGT" > "$GPU_MAX" 2>/dev/null || true
        fi
        LAST_APPLIED_KEY="$CUR_KEY"
    fi

    sleep 15
done
