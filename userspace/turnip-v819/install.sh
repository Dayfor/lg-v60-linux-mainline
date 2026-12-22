#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 1 ]; then
  echo "Uso: $0 <ruta_a_turnip-v60-819.tar.gz>"
  exit 1
fi

ARCHIVE="$1"
PREFIX="/opt/turnip-v60-819"

echo "[1/5] Instalando binarios Turnip + Zink en $PREFIX..."
sudo rm -rf "$PREFIX"
sudo mkdir -p /opt
sudo tar --no-same-owner -xzf "$ARCHIVE" -C /opt
sudo chown -R root:root "$PREFIX"

echo "[2/5] Registrando Turnip v819 como ICD Vulkan global (/etc/vulkan/icd.d/)..."
sudo mkdir -p /etc/vulkan/icd.d /etc/profile.d
sudo tee /etc/vulkan/icd.d/00-turnip-v60-819.json >/dev/null << 'JSONEOF'
{
    "ICD": {
        "api_version": "1.4.370",
        "library_arch": "64",
        "library_path": "/opt/turnip-v60-819/lib/libvulkan_freedreno.so"
    },
    "file_format_version": "1.0.1"
}
JSONEOF
sudo tee /etc/profile.d/turnip-gaming.sh >/dev/null << 'PROFEOF'
# Cache de shaders Mesa para Turnip Adreno 650 (TU_DEBUG=noconform se aplica solo en armada-steam/turnip-819)
export MESA_SHADER_CACHE_MAX_SIZE=2G
PROFEOF

echo "[3/5] Instalando monitor de frecuencia Adreno 650 (/usr/local/bin/gpu-mhz)..."
sudo tee /usr/local/bin/gpu-mhz >/dev/null << 'GPUMHZ'
#!/usr/bin/env bash
CUR=$(cat /sys/class/kgsl/kgsl-3d0/gpuclk 2>/dev/null || cat /sys/class/devfreq/*gpu*/cur_freq 2>/dev/null || echo 0)
MAX=$(cat /sys/class/kgsl/kgsl-3d0/max_gpuclk 2>/dev/null || cat /sys/class/devfreq/*gpu*/max_freq 2>/dev/null || echo 0)
MHZ=$((CUR / 1000000))
if [ "${MAX:-0}" -gt 0 ]; then
    PCT=$((CUR * 100 / MAX))
    echo "${MHZ} MHz (${PCT}% del techo)"
else
    echo "${MHZ} MHz"
fi
GPUMHZ
sudo chmod +x /usr/local/bin/gpu-mhz

echo "[4/5] Configurando ~/.drirc y MangoHud..."
TARGET_USER="${SUDO_USER:-$USER}"
TARGET_HOME="$(getent passwd "$TARGET_USER" 2>/dev/null | cut -d: -f6 || echo "$HOME")"
[ -n "$TARGET_HOME" ] || TARGET_HOME="$HOME"
mkdir -p "$TARGET_HOME/.config/MangoHud"
[ -f "$TARGET_HOME/.drirc" ] && [ ! -f "$TARGET_HOME/.drirc.v60.bak" ] && cp -a "$TARGET_HOME/.drirc" "$TARGET_HOME/.drirc.v60.bak"
cat << 'DRIRC' > "$TARGET_HOME/.drirc"
<driconf>
  <device screen="0" driver="turnip">
    <application name="Default">
      <option name="vk_x11_override_min_image_count" value="2" />
      <option name="vk_wsi_force_bgra8_unorm_first" value="true" />
      <option name="mesa_glthread" value="true" />
    </application>
  </device>
</driconf>
DRIRC
chown -R "$TARGET_USER:$TARGET_USER" "$TARGET_HOME/.drirc" "$TARGET_HOME/.config/MangoHud" 2>/dev/null || true

echo "[5/5] Creando wrapper /usr/local/bin/turnip-819 (Vulkan puro por defecto, --zink opcional)..."
sudo tee /usr/local/bin/turnip-819 >/dev/null << 'WRAPPER'
#!/usr/bin/env bash
PREFIX="/opt/turnip-v60-819"
USE_ZINK=0
if [ "${1:-}" = "--zink" ]; then
    USE_ZINK=1
    shift
fi
for cand in \
    "$PREFIX/share/vulkan/icd.d/freedreno_icd.aarch64.json" \
    "$PREFIX/share/vulkan/icd.d/freedreno_icd.cortex-a77.json" \
    /etc/vulkan/icd.d/00-turnip-v60-819.json; do
    if [ -f "$cand" ]; then
        export VK_ICD_FILENAMES="$cand"
        export VK_DRIVER_FILES="$cand"
        break
    fi
done
export TU_DEBUG="${TU_DEBUG:-noconform}"
export MESA_SHADER_CACHE_MAX_SIZE="${MESA_SHADER_CACHE_MAX_SIZE:-2G}"
if [ "$USE_ZINK" -eq 1 ]; then
    export LD_LIBRARY_PATH="$PREFIX/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    export LIBGL_DRIVERS_PATH="$PREFIX/lib/dri"
    export GBM_BACKENDS_PATH="$PREFIX/lib/gbm"
    export MESA_LOADER_DRIVER_OVERRIDE=zink
    export GALLIUM_DRIVER=zink
    export mesa_glthread=true
fi
exec "$@"
WRAPPER
sudo chmod +x /usr/local/bin/turnip-819

echo "Instalacion completada. Turnip v819 activo globalmente para Vulkan."
echo "Uso opcional OpenGL->Zink: turnip-819 --zink <comando>"
