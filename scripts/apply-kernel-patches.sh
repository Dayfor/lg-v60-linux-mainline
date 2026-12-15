#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ]; then
    echo "Uso: $0 <ruta-a-linux-qualcomm-sm8250>"
    exit 1
fi

KERNEL_DIR="$(realpath "$1")"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [ ! -f "$KERNEL_DIR/Makefile" ]; then
    echo "ERROR: $KERNEL_DIR no parece un árbol válido del kernel Linux."
    exit 1
fi

echo "=== 1. Aplicando parche de cambios existentes sobre mainline ==="
git -C "$KERNEL_DIR" apply "$REPO_DIR/kernel/patches/0001-lge-timelm-sm8250-mainline.patch"

echo "=== 2. Copiando Device Tree, drivers nuevos y defconfig ==="
cp "$REPO_DIR/kernel/dts/sm8250-lge-timelm.dts" "$KERNEL_DIR/arch/arm64/boot/dts/qcom/sm8250-lge-timelm.dts"
cp "$REPO_DIR/kernel/config/timelm_defconfig" "$KERNEL_DIR/arch/arm64/configs/timelm_defconfig"

cp "$REPO_DIR/kernel/drivers/gpu/drm/panel/panel-lg-sw43103.c" "$KERNEL_DIR/drivers/gpu/drm/panel/"
cp "$REPO_DIR/kernel/drivers/input/misc/dw7800-haptics.c" "$KERNEL_DIR/drivers/input/misc/"
cp "$REPO_DIR/kernel/drivers/input/misc/qcom-spmi-haptics.c" "$KERNEL_DIR/drivers/input/misc/"
cp "$REPO_DIR/kernel/drivers/input/touchscreen/lg-sw42902.c" "$KERNEL_DIR/drivers/input/touchscreen/"
cp "$REPO_DIR/kernel/drivers/media/i2c/s5k3j1.c" "$KERNEL_DIR/drivers/media/i2c/"
cp "$REPO_DIR/kernel/drivers/media/i2c/s5kgw1.c" "$KERNEL_DIR/drivers/media/i2c/"
cp "$REPO_DIR/kernel/drivers/media/i2c/s5kgw1_ois_fw.h" "$KERNEL_DIR/drivers/media/i2c/"
mkdir -p "$KERNEL_DIR/drivers/media/radio/rtc6226"
cp "$REPO_DIR/kernel/drivers/media/radio/rtc6226/"* "$KERNEL_DIR/drivers/media/radio/rtc6226/"
cp "$REPO_DIR/kernel/drivers/power/supply/idtp9222_charger.c" "$KERNEL_DIR/drivers/power/supply/"
cp "$REPO_DIR/kernel/drivers/sound/soc/codecs/es9218p.c" "$KERNEL_DIR/sound/soc/codecs/"
cp "$REPO_DIR/kernel/drivers/sound/soc/codecs/es9218p.h" "$KERNEL_DIR/sound/soc/codecs/"

cp "$REPO_DIR/kernel/drivers/devfreq/governor_tz_lite.c" "$KERNEL_DIR/drivers/devfreq/"
cp "$REPO_DIR/kernel/drivers/devfreq/governor_msm_adreno_tz.c" "$KERNEL_DIR/drivers/devfreq/"
if ! grep -q "DEVFREQ_GOV_MSM_ADRENO_TZ" "$KERNEL_DIR/drivers/devfreq/Kconfig"; then
    sed -i '/endif # PM_DEVFREQ/i config DEVFREQ_GOV_MSM_ADRENO_TZ\n\ttristate "MSM Adreno TZ GPU governor"\n\tdefault y\n' "$KERNEL_DIR/drivers/devfreq/Kconfig"
fi
if ! grep -q "governor_msm_adreno_tz.o" "$KERNEL_DIR/drivers/devfreq/Makefile"; then
    echo 'obj-$(CONFIG_DEVFREQ_GOV_MSM_ADRENO_TZ) += governor_msm_adreno_tz.o' >> "$KERNEL_DIR/drivers/devfreq/Makefile"
fi
if ! grep -q "DEVFREQ_GOV_TZ_LITE" "$KERNEL_DIR/drivers/devfreq/Kconfig"; then
    sed -i '/endif # PM_DEVFREQ/i config DEVFREQ_GOV_TZ_LITE\n\ttristate "Lightweight Adreno TZ-Lite GPU governor"\n\tdefault y\n' "$KERNEL_DIR/drivers/devfreq/Kconfig"
fi
if ! grep -q "governor_tz_lite.o" "$KERNEL_DIR/drivers/devfreq/Makefile"; then
    echo 'obj-$(CONFIG_DEVFREQ_GOV_TZ_LITE) += governor_tz_lite.o' >> "$KERNEL_DIR/drivers/devfreq/Makefile"
fi
if [ -f "$KERNEL_DIR/drivers/gpu/drm/msm/msm_gpu_devfreq.c" ]; then
    sed -i 's/"simple_ondemand"/"tz-lite"/g' "$KERNEL_DIR/drivers/gpu/drm/msm/msm_gpu_devfreq.c"
fi

echo "Listo. Ahora puedes compilar con:"
echo "  make -C \"$KERNEL_DIR\" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- timelm_defconfig"
echo "  make -C \"$KERNEL_DIR\" -j\$(nproc) ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- Image.gz dtbs"
