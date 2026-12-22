#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$HOME/turnip-v60-pc"
INSTALL_DIR="/opt/turnip-v60-819"
MESA_URL="https://gitlab.freedesktop.org/mesa/mesa.git"
MESA_REF="${MESA_REF:-463e59ebbb}"

mkdir -p "$WORK_DIR"
cp "$SCRIPT_DIR/patch_v819.py" "$WORK_DIR/patch_v819.py"

echo "[1/5] Configurando Multiarch ARM64 e instalando dependencias..."
sudo dpkg --add-architecture arm64
sudo apt-get update
sudo apt-get install -y --no-install-recommends \
  build-essential ca-certificates git meson ninja-build pkgconf python3-mako \
  python3-yaml glslang-tools bison flex crossbuild-essential-arm64 \
  libdrm-dev:arm64 libx11-dev:arm64 libxext-dev:arm64 libxfixes-dev:arm64 \
  libx11-xcb-dev:arm64 libxcb-glx0-dev:arm64 libxcb-shm0-dev:arm64 \
  libxcb-dri2-0-dev:arm64 libxcb-dri3-dev:arm64 libxcb-present-dev:arm64 \
  libxcb-keysyms1-dev:arm64 libxshmfence-dev:arm64 libxxf86vm-dev:arm64 \
  libxrandr-dev:arm64 libxcursor-dev:arm64 libwayland-dev:arm64 \
  wayland-protocols libwayland-egl-backend-dev:arm64 libelf-dev:arm64 \
  zlib1g-dev:arm64 libzstd-dev:arm64 libudev-dev:arm64

sudo ln -sf /usr/bin/pkgconf /usr/bin/aarch64-linux-gnu-pkg-config

echo "[2/5] Creando perfil cross-compile ARM64 (Kryo 585 / Cortex-A77)..."
cat << 'CROSS' > "$WORK_DIR/cross-arm64.txt"
[binaries]
c = 'aarch64-linux-gnu-gcc'
cpp = 'aarch64-linux-gnu-g++'
ar = 'aarch64-linux-gnu-ar'
strip = 'aarch64-linux-gnu-strip'
pkg-config = 'aarch64-linux-gnu-pkg-config'

[host_machine]
system = 'linux'
cpu_family = 'aarch64'
cpu = 'cortex-a77'
endian = 'little'
CROSS

echo "[3/5] Descargando Mesa (ref: $MESA_REF) y aplicando parches perfil v819..."
rm -rf "$WORK_DIR/mesa-src" "$WORK_DIR/build" "$WORK_DIR/staging"
git clone --filter=blob:none --no-checkout "$MESA_URL" "$WORK_DIR/mesa-src"
cd "$WORK_DIR/mesa-src"
git checkout "$MESA_REF"
python3 "$WORK_DIR/patch_v819.py"

echo "[4/5] Configurando Meson para Adreno 650 (Linux Mainline msm)..."
PKG_CONFIG_LIBDIR="/usr/lib/aarch64-linux-gnu/pkgconfig:/usr/share/pkgconfig" \
meson setup "$WORK_DIR/build" \
  --cross-file "$WORK_DIR/cross-arm64.txt" \
  -Dplatforms=x11,wayland \
  -Dgallium-drivers=zink \
  -Dvulkan-drivers=freedreno \
  -Dfreedreno-kmds=msm \
  -Dbuildtype=release \
  -Db_lto=false \
  -Db_ndebug=true \
  -Dshader-cache=enabled \
  -Dshader-cache-default=true \
  -Dc_args="-mcpu=cortex-a77 -mtune=cortex-a77 -O3 -fno-semantic-interposition -fomit-frame-pointer -fno-trapping-math" \
  -Dcpp_args="-mcpu=cortex-a77 -mtune=cortex-a77 -O3 -fno-semantic-interposition -fomit-frame-pointer -fno-trapping-math" \
  --prefix="$INSTALL_DIR" \
  --libdir=lib

echo "[5/5] Compilando y empaquetando (usando DESTDIR sin tocar /opt del host)..."
ninja -C "$WORK_DIR/build" -j"$(nproc)"
DESTDIR="$WORK_DIR/staging" ninja -C "$WORK_DIR/build" install
tar --owner=0 --group=0 -czf "$WORK_DIR/turnip-v60-819.tar.gz" -C "$WORK_DIR/staging/opt" turnip-v60-819
echo "Listo: $WORK_DIR/turnip-v60-819.tar.gz"
