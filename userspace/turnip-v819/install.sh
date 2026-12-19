#!/usr/bin/env bash
set -euo pipefail

ARCHIVE="${1:-$HOME/turnip-v60-819.tar.gz}"

if [ ! -f "$ARCHIVE" ]; then
    echo "Error: No se encontro el paquete $ARCHIVE"
    echo "Uso: ./install.sh /ruta/a/turnip-v60-819.tar.gz"
    exit 1
fi

echo "[1/4] Instalando binarios Turnip en /opt/turnip-v60-819..."
sudo tar -xzf "$ARCHIVE" -C /opt/
sudo ln -sf /opt/turnip-v60-819/share/vulkan/icd.d/freedreno_icd.cortex-a77.json \
            /opt/turnip-v60-819/share/vulkan/icd.d/freedreno_icd.aarch64.json

echo "[2/4] Instalando monitor de frecuencia Adreno 650 (/usr/local/bin/gpu-mhz)..."
sudo tee /usr/local/bin/gpu-mhz > /dev/null << 'GPU'
#!/usr/bin/env bash
freq=$(cat /sys/class/devfreq/3d00000.gpu/cur_freq 2>/dev/null || echo 150000000)
mhz=$((freq / 1000000))
pct=$(( (mhz - 150) * 100 / 650 ))
[ $pct -lt 0 ] && pct=0
[ $pct -gt 100 ] && pct=100
echo "${mhz} MHz (${pct}%)"
GPU
sudo chmod +x /usr/local/bin/gpu-mhz

echo "[3/4] Configurando ~/.drirc y MangoHud..."
cat << 'DRIRC' > "$HOME/.drirc"
<driconf>
  <device driver="turnip">
    <application name="Default">
      <option name="vk_dont_care_as_load" value="true" />
      <option name="vk_x11_override_min_image_count" value="3" />
      <option name="vk_wsi_force_bgra8_unorm_first" value="true" />
      <option name="tu_allow_oob_indirect_ubo_loads" value="true" />
    </application>
  </device>
</driconf>
DRIRC

mkdir -p "$HOME/.config/MangoHud"
cat << 'MANGO' > "$HOME/.config/MangoHud/MangoHud.conf"
fps
frametime
cpu_stats
cpu_temp
ram
vulkan_driver
font_size=28
custom_text=Adreno 650
exec=/usr/local/bin/gpu-mhz
MANGO

echo "[4/4] Creando wrapper global /usr/local/bin/turnip-819..."
sudo tee /usr/local/bin/turnip-819 > /dev/null << 'WRAPPER'
#!/usr/bin/env bash

export VK_ICD_FILENAMES="/opt/turnip-v60-819/share/vulkan/icd.d/freedreno_icd.cortex-a77.json"
export VK_DRIVER_FILES="$VK_ICD_FILENAMES"

# Cache persistente de shaders en almacenamiento UFS
export MESA_SHADER_CACHE_DISABLE=false
export MESA_SHADER_CACHE_MAX_SIZE=6G
export MESA_DISK_CACHE_SINGLE_FILE=1
export MESA_DISK_CACHE_DATABASE=1

# Perfil agresivo A650 (v819) + Triple Buffering Wayland/XWayland
export TU_DEBUG=noconform,forcebin
export MESA_VK_WSI_PRESENT_MODE=mailbox
export MESA_VK_ABORT_ON_DEVICE_LOSS=0
export mesa_glthread=true

# Optimizacion DirectX -> Vulkan (DXVK / VKD3D)
export DXVK_STATE_CACHE=1
export DXVK_ASYNC=1
export VKD3D_CONFIG=no_upload_hvv

if [ -f "$HOME/.config/MangoHud/MangoHud.conf" ]; then
    export MANGOHUD_CONFIGFILE="$HOME/.config/MangoHud/MangoHud.conf"
fi

exec "$@"
WRAPPER
sudo chmod +x /usr/local/bin/turnip-819

echo "Instalacion completada. Usa: turnip-819 <comando>"
