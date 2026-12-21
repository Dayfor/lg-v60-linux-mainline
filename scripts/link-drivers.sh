#!/usr/bin/env bash
set -euo pipefail

# Enlazado automático de drivers, módulos del kernel, firmware, UCM2,
# libcamera SoftISP y registro SLPI para LG V60 ThinQ 5G (LM-V600TM / timelm).

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
US="$REPO_DIR/userspace"

if [ "$(id -u)" -ne 0 ]; then
    echo "Ejecuta este script como root: sudo $0" >&2
    exit 1
fi

IS_LIVE=0
if [ -d /run/systemd/system ] && ! systemd-detect-virt -r >/dev/null 2>&1; then
    IS_LIVE=1
fi

echo "=== [1/6] Enlazando dependencias de módulos del kernel (depmod) ==="
if [ -d /lib/modules ]; then
    for kdir in /lib/modules/*; do
        [ -d "$kdir" ] || continue
        kver="$(basename "$kdir")"
        depmod -a "$kver" 2>/dev/null || true
        echo "  -> depmod OK: $kver"
    done
fi
if [ -d "$US/modules-load.d" ]; then
    install -d -m 0755 /etc/modules-load.d
    install -m 0644 "$US/modules-load.d/"*.conf /etc/modules-load.d/
fi
if [ "$IS_LIVE" -eq 1 ]; then
    for mod in qrtr qrtr-mhi mhi ath11k_pci qcom_q6v5_pas dw7800-haptics radio-rtc6226-i2c snd-soc-es9218p snd-soc-tfa987x; do
        modprobe "$mod" 2>/dev/null || true
    done
fi

echo "=== [2/6] Enlazando firmware propietario (SM8250 timelm + QCA6390 ath11k) ==="
if [ "$IS_LIVE" -eq 1 ] && [ ! -s /lib/firmware/qcom/sm8250/lge/timelm/adsp.mdt ] && [ -x "$REPO_DIR/scripts/extract-stock-firmware.sh" ]; then
    echo "  -> Blobs propietarios ausentes; extrayendo automáticamente desde Android stock (slot a)..."
    "$REPO_DIR/scripts/extract-stock-firmware.sh" --slot a || true
fi
FW_TIMELM="/lib/firmware/qcom/sm8250/lge/timelm"
FW_ATH11K="/lib/firmware/ath11k/QCA6390/hw2.0"
install -d -m 0755 "$FW_TIMELM" "$FW_ATH11K"

if [ -d "$FW_TIMELM" ]; then
    for f in amss20.bin m3.bin wlan_mac.bin bdwlan.elf bdwlan.e*; do
        [ -e "$FW_TIMELM/$f" ] || continue
        if [ ! -e "$FW_ATH11K/$f" ]; then
<<<<<<< HEAD
            ln -sfn "../../../qcom/sm8250/lge/timelm/$f" "$FW_ATH11K/$f"
=======
            ln -sf "../../../qcom/sm8250/lge/timelm/$f" "$FW_ATH11K/$f"
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
        fi
    done
fi
[ -e "$FW_ATH11K/amss20.bin" ] && [ ! -e "$FW_ATH11K/amss.bin" ] && ln -sf "amss20.bin" "$FW_ATH11K/amss.bin"
[ -e "$FW_ATH11K/bdwlan.elf" ] && [ ! -e "$FW_ATH11K/board.bin" ] && ln -sf "bdwlan.elf" "$FW_ATH11K/board.bin"
[ -e "$FW_ATH11K/bdwlan.elf" ] && [ ! -e "$FW_ATH11K/board-2.bin" ] && ln -sf "bdwlan.elf" "$FW_ATH11K/board-2.bin"

# Restaurar EFS reales de 2 MB para SDX55M si faltan o son stubs (< 100 KB)
mkdir -p /lib/firmware/qcom/sdx55m
for n in 1 2 3; do
    src="/dev/disk/by-partlabel/mdm1m9kefs${n}"
    dst="/lib/firmware/qcom/sdx55m/efs${n}.bin"
    sz=0
    [ -f "$dst" ] && sz="$(stat -c%s "$dst" 2>/dev/null || echo 0)"
    if [ "$IS_LIVE" -eq 1 ] && [ -b "$src" ] && [ "$sz" -lt 100000 ]; then
        dd if="$src" of="$dst" bs=1M status=none
        chmod 0600 "$dst"
        echo "  -> EFS real restaurado: $dst ($(stat -c%s "$dst") bytes)"
<<<<<<< HEAD
    elif [ -f "$dst" ]; then
        chmod 0600 "$dst"
    fi
done

# Registrar Turnip v819 globalmente si está instalado en /opt/turnip-v60-819 (o limpiar ICD colgante)
=======
    fi
done

# Registrar Turnip v819 globalmente si está instalado en /opt/turnip-v60-819
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
if [ -f /opt/turnip-v60-819/lib/libvulkan_freedreno.so ]; then
    mkdir -p /etc/vulkan/icd.d
    cat << 'JSONEOF' > /etc/vulkan/icd.d/00-turnip-v60-819.json
{
    "ICD": {
        "api_version": "1.4.370",
        "library_arch": "64",
        "library_path": "/opt/turnip-v60-819/lib/libvulkan_freedreno.so"
    },
    "file_format_version": "1.0.1"
}
JSONEOF
    echo "  -> Vulkan ICD Turnip v819 enlazado globalmente"
<<<<<<< HEAD
elif [ -f /etc/vulkan/icd.d/00-turnip-v60-819.json ]; then
    rm -f /etc/vulkan/icd.d/00-turnip-v60-819.json
    echo "  -> Vulkan ICD Turnip v819 colgante eliminado"
=======
else
    rm -f /etc/vulkan/icd.d/00-turnip-v60-819.json
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
fi

echo "=== [3/6] Enlazando perfiles de audio ALSA UCM2 (LG/timelm) ==="
if [ -d "$US/alsa-ucm2/LG/timelm" ]; then
    install -d -m 0755 /usr/share/alsa/ucm2/LG/timelm /usr/share/alsa/ucm2/conf.d/sm8250 /usr/share/alsa/ucm2/Qualcomm/sm8250
    install -m 0644 "$US/alsa-ucm2/LG/timelm/"*.conf /usr/share/alsa/ucm2/LG/timelm/
fi
if [ -x "$US/sbin/v60-ucm2-sync" ]; then
    install -d -m 0755 /usr/local/sbin
    install -m 0755 "$US/sbin/v60-ucm2-sync" /usr/local/sbin/v60-ucm2-sync
fi
if [ -x /usr/local/sbin/v60-ucm2-sync ]; then
    /usr/local/sbin/v60-ucm2-sync
fi

echo "=== [4/6] Enlazando matrices de color y tuning libcamera SoftISP ==="
install -d -m 0755 /usr/share/libcamera/ipa/simple /usr/share/libcamera/ipa/softisp
if [ -d "$US/libcamera/ipa/simple" ]; then
    install -m 0644 "$US/libcamera/ipa/simple/"*.yaml /usr/share/libcamera/ipa/simple/
fi
if [ -d "$US/libcamera/ipa/softisp" ]; then
    install -m 0644 "$US/libcamera/ipa/softisp/"*.yaml /usr/share/libcamera/ipa/softisp/
fi
for y in /usr/share/libcamera/ipa/simple/*.yaml; do
    [ -f "$y" ] || continue
    base="$(basename "$y")"
    [ -e "/usr/share/libcamera/ipa/softisp/$base" ] || ln -sf "../simple/$base" "/usr/share/libcamera/ipa/softisp/$base"
done
for y in /usr/share/libcamera/ipa/softisp/*.yaml; do
    [ -f "$y" ] || continue
    base="$(basename "$y")"
    [ -e "/usr/share/libcamera/ipa/simple/$base" ] || ln -sf "../softisp/$base" "/usr/share/libcamera/ipa/simple/$base"
done

echo "=== [5/6] Enlazando registro de sensores SLPI (/usr/share/qcom y /mnt/vendor/sns) ==="
if [ "$IS_LIVE" -eq 1 ] && [ -b /dev/disk/by-partlabel/sns ]; then
    MNT_SNS="$(mktemp -d /tmp/v60-sns-ro.XXXXXX)"
    if mount -o ro,noatime /dev/disk/by-partlabel/sns "$MNT_SNS" 2>/dev/null; then
        mkdir -p /usr/share/qcom/sensors/registry/registry /usr/share/qcom/registry/registry
        if [ -d "$MNT_SNS/sensors/registry/registry" ]; then
            cp -an "$MNT_SNS/sensors/registry/registry/." /usr/share/qcom/sensors/registry/registry/ 2>/dev/null || true
            cp -an "$MNT_SNS/sensors/registry/registry/." /usr/share/qcom/registry/registry/ 2>/dev/null || true
        fi
        umount "$MNT_SNS" 2>/dev/null || true
    fi
    rmdir "$MNT_SNS" 2>/dev/null || true
fi
mkdir -p /mnt/vendor
ln -sfn /usr/share/qcom /mnt/vendor/sns
if [ -d /usr/share/qcom/sensors ]; then
    install -d -m 0755 /usr/share/qcom/sensors/registry/registry /usr/share/qcom/registry/registry
    if [ -f /usr/share/qcom/sensors/sns_reg_config ] && [ ! -e /usr/share/qcom/sensors/sns_reg.conf ]; then
        ln -sf "sns_reg_config" /usr/share/qcom/sensors/sns_reg.conf
    fi
    ln -sfn registry/config /usr/share/qcom/sensors/config
    mkdir -p /usr/share/qcom/socinfo
    for f in soc_id revision family machine; do
        [ -e "/sys/devices/soc0/$f" ] && ln -sfn "/sys/devices/soc0/$f" "/usr/share/qcom/socinfo/$f"
    done
    printf 'MTP\n' > /usr/share/qcom/socinfo/hw_platform
    printf 'Unknown\n' > /usr/share/qcom/socinfo/platform_subtype
    printf '0\n' > /usr/share/qcom/socinfo/platform_subtype_id
    printf '65536\n' > /usr/share/qcom/socinfo/platform_version
    printf '0\n' > /usr/share/qcom/socinfo/hw_rev
    if id -u fastrpc >/dev/null 2>&1; then
        chown -R fastrpc:fastrpc /usr/share/qcom
    fi
fi

echo "=== [6/6] Recargando reglas udev y verificando estado ==="
if [ "$IS_LIVE" -eq 1 ]; then
    udevadm control --reload-rules 2>/dev/null || true
    udevadm trigger 2>/dev/null || true
fi
echo "Enlazado automático de drivers completado."
