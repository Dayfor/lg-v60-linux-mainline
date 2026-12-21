#!/usr/bin/env bash
set -euo pipefail

PREFIX="/opt/armada-gaming"
if [ "${1:-}" = "--remove" ]; then
    sudo rm -rf "$PREFIX" /usr/local/bin/armada-steam /usr/local/bin/armada-boost /usr/libexec/armada \
                /etc/sudoers.d/armada-boost \
                /etc/ld.so.conf.d/armada-gaming.conf \
                /usr/share/applications/armada-steam.desktop \
                /usr/share/icons/hicolor/256x256/apps/armada-steam.png \
                /usr/lib/fex-emu /usr/share/fex-emu /usr/lib64/fex-emu \
                /usr/share/guestos/fex-mesa /usr/lib/armada /usr/share/armada
<<<<<<< HEAD
    sudo ldconfig
=======
    echo "$PREFIX/lib64" | sudo tee /etc/ld.so.conf.d/armada-gaming.conf >/dev/null
sudo ldconfig
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
    sudo update-desktop-database /usr/share/applications 2>/dev/null || true
    echo "Módulo Armada Gaming desinstalado."
    exit 0
fi

BUNDLE="${1:-$(dirname "$0")/armada-gaming.tar.zst}"
BUNDLE_DIR="$(cd "$(dirname "$BUNDLE")" && pwd)"
if [ ! -f "$BUNDLE" ]; then
    echo "ERROR: no se encontró el paquete Armada Gaming: $BUNDLE" >&2
    exit 1
fi

# Instalar dependencias de sistema necesarias si faltan
MISSING_PKGS=()
command -v zstd >/dev/null 2>&1 || MISSING_PKGS+=(zstd)
command -v unsquashfs >/dev/null 2>&1 || MISSING_PKGS+=(squashfs-tools)
command -v curl >/dev/null 2>&1 || MISSING_PKGS+=(curl)
command -v vulkaninfo >/dev/null 2>&1 || MISSING_PKGS+=(vulkan-tools)
for dpkg_need in libluajit-5.1-2 libgtk2.0-0t64; do
    dpkg-query -W -f='${Status}' "$dpkg_need" 2>/dev/null | grep -q "install ok installed" || MISSING_PKGS+=("$dpkg_need")
done
if [ ${#MISSING_PKGS[@]} -gt 0 ] && command -v apt-get >/dev/null 2>&1; then
    echo "Instalando dependencias de sistema: ${MISSING_PKGS[*]}..."
    sudo apt-get update -qq || true
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${MISSING_PKGS[@]}" || true
fi

echo "Extrayendo $BUNDLE en $PREFIX..."
sudo rm -rf "$PREFIX" && sudo mkdir -p "$PREFIX" /usr/libexec /usr/share/guestos /usr/lib64
sudo tar --zstd -xf "$BUNDLE" -C "$PREFIX"

# Instalar librerías extra (ej. libSPIRV-Tools*.so) si acompañan al bundle
if [ -d "$BUNDLE_DIR/extra-libs" ]; then
    echo "Instalando librerías extra desde $BUNDLE_DIR/extra-libs..."
    sudo mkdir -p "$PREFIX/lib64"
    sudo cp -af "$BUNDLE_DIR/extra-libs/"*.so* "$PREFIX/lib64/" 2>/dev/null || true
fi

sudo sed -i "s|/usr/lib/armada|/opt/armada-gaming/armada-lib|g; s|/usr/share/armada|/opt/armada-gaming/share-armada|g; s|/usr/share/fex-emu|/opt/armada-gaming/fex|g" \
    "$PREFIX/armada-libexec/armada-game-launch" "$PREFIX"/armada-lib/*.py
sudo sed -i 's|^            apply_turnip(settings)|            pass # use system Turnip|' "$PREFIX/armada-libexec/armada-game-launch"

# En Mobian nativo fusermount3 vive en /usr/bin/fusermount3 (no /run/host/usr/bin/fusermount3)
if [ -x /usr/bin/fusermount3 ] && [ -f "$PREFIX/armada-libexec/launch-steam" ]; then
    sudo sed -i 's|FUSERMOUNT_PROG=/run/host/usr/bin/fusermount3|FUSERMOUNT_PROG=/usr/bin/fusermount3|g' \
        "$PREFIX/armada-libexec/launch-steam"
fi

# Asegurar Multiblock=1 en Config.json base (leído por armada-game-launch)
if [ -f "$PREFIX/fex/Config.json" ]; then
    sudo sed -i 's/"Multiblock": *"0"/"Multiblock": "1"/' "$PREFIX/fex/Config.json"
fi

sudo ln -sfn "$PREFIX/armada-libexec" /usr/libexec/armada
sudo ln -sfn "$PREFIX/armada-lib" /usr/lib/armada
sudo rm -rf /usr/share/armada && sudo ln -sfn "$PREFIX/share-armada" /usr/share/armada
sudo ln -sfn "$PREFIX/lib64/fex-emu" /usr/lib/fex-emu
sudo ln -sfn "$PREFIX/lib64/fex-emu" /usr/lib64/fex-emu
sudo ln -sfn "$PREFIX/fex" /usr/share/fex-emu
sudo ln -sfn "$PREFIX/fex/fex-mesa" /usr/share/guestos/fex-mesa

sudo tee /usr/local/bin/armada-boost >/dev/null <<'BOOST'
#!/usr/bin/env bash
if [ "${1:-on}" = "off" ]; then
    /usr/local/bin/v60-perf balanced 2>/dev/null || true
    exit 0
fi
/usr/local/bin/v60-perf performance 2>/dev/null || true
BOOST
sudo chmod +x /usr/local/bin/armada-boost
<<<<<<< HEAD
TARGET_USER="${SUDO_USER:-$USER}"
echo "$TARGET_USER ALL=(root) NOPASSWD: /usr/local/bin/armada-boost" | sudo tee /etc/sudoers.d/armada-boost >/dev/null
=======
echo "$USER ALL=(root) NOPASSWD: /usr/local/bin/armada-boost" | sudo tee /etc/sudoers.d/armada-boost >/dev/null
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
sudo chmod 440 /etc/sudoers.d/armada-boost

for t in "$PREFIX/compat/proton-cachyos-11.0-arm64/proton" "$PREFIX/compat/lepton-armada/lepton"; do
    if [ -f "$t" ] && [ ! -f "${t}.real" ]; then
        sudo mv "$t" "${t}.real"
        sudo tee "$t" >/dev/null <<WRAP
#!/usr/bin/env bash
sudo /usr/local/bin/armada-boost on 2>/dev/null || true
trap 'sudo /usr/local/bin/armada-boost off 2>/dev/null || true' EXIT
exec /opt/armada-gaming/armada-libexec/armada-game-launch ${t}.real "\$@"
WRAP
        sudo chmod +x "$t"
    fi
done
echo "$PREFIX/lib64" | sudo tee /etc/ld.so.conf.d/armada-gaming.conf >/dev/null
sudo ldconfig

mkdir -p "$HOME/.local/share/Steam" "$HOME/.steam" "$HOME/.fex-emu/RootFS"
# Instalar Steam ARM64 desde paquete hermano steam-factory.tar.zst o embebido si falta
if [ ! -x "$HOME/.local/share/Steam/steamrtarm64/steam" ]; then
    STEAM_TAR=""
    for cand in "$BUNDLE_DIR/steam-factory.tar.zst" "$(dirname "$0")/steam-factory.tar.zst" "$HOME/armada-gaming-pack/steam-factory.tar.zst" "$HOME/steam-factory.tar.zst"; do
        if [ -f "$cand" ]; then
            STEAM_TAR="$cand"
            break
        fi
    done
    if [ -n "$STEAM_TAR" ]; then
        echo "Extrayendo Steam ARM64 desde $STEAM_TAR..."
        tar --zstd -xf "$STEAM_TAR" -C "$HOME/.local/share/Steam"
    elif [ -d "$PREFIX/steam-factory" ]; then
        cp -an "$PREFIX/steam-factory/." "$HOME/.local/share/Steam/"
    else
        echo "AVISO: no se encontró steam-factory.tar.zst junto a $BUNDLE" >&2
    fi
fi

# Extraer RootFS incluido (ArchLinux.sqsh) directamente en $PREFIX/fex/fex-mesa (sin FUSE)
if [ -f "$PREFIX/fex/RootFS/ArchLinux.sqsh" ] && [ ! -d "$PREFIX/fex/fex-mesa/usr" ] && command -v unsquashfs >/dev/null 2>&1; then
    echo "Extrayendo RootFS FEX incluido (ArchLinux.sqsh) en $PREFIX/fex/fex-mesa..."
    sudo mkdir -p "$PREFIX/fex/fex-mesa"
    sudo unsquashfs -f -d "$PREFIX/fex/fex-mesa" "$PREFIX/fex/RootFS/ArchLinux.sqsh"
fi

cp -f "$PREFIX/fex/Config.json" "$HOME/.fex-emu/Config.json"
sed -i 's/"Multiblock": *"0"/"Multiblock": "1"/' "$HOME/.fex-emu/Config.json"
cp -f "$PREFIX/fex/ThunksDB.json" "$HOME/.fex-emu/ThunksDB.json"
python3 "$PREFIX/armada-lib/armada_fex_thunks.py" "$HOME/.fex-emu/ThunksDB.json"

# Solo descargar Ubuntu_24_04.sqsh si no existe RootFS extraído (ni ArchLinux ni Ubuntu)
if [ ! -d "$PREFIX/fex/fex-mesa/usr" ] && [ ! -d "$HOME/.fex-emu/RootFS/Ubuntu_24_04" ]; then
    SQSH_URL=$(curl -sL "https://fex-emu.gg" | grep -oE 'https://[^"]+Ubuntu_24_04[^"]+\.sqsh' | head -n 1 || true)
    if [ -n "$SQSH_URL" ] && command -v unsquashfs >/dev/null 2>&1; then
        curl -fL "$SQSH_URL" -o /tmp/Ubuntu_24_04.sqsh
        unsquashfs -d "$HOME/.fex-emu/RootFS/Ubuntu_24_04" /tmp/Ubuntu_24_04.sqsh && rm -f /tmp/Ubuntu_24_04.sqsh
        sed -i 's|"RootFS":.*|"RootFS": "Ubuntu_24_04",|' "$HOME/.fex-emu/Config.json"
    fi
fi

mkdir -p "$HOME/.local/share/Steam/compatibilitytools.d"
[ -d "$PREFIX/compat/proton-cachyos-11.0-arm64" ] && ln -sfn "$PREFIX/compat/proton-cachyos-11.0-arm64" "$HOME/.local/share/Steam/compatibilitytools.d/proton-cachyos-11.0-arm64"
[ -d "$PREFIX/compat/lepton-armada" ] && ln -sfn "$PREFIX/compat/lepton-armada" "$HOME/.local/share/Steam/compatibilitytools.d/lepton-armada"

ln -sfn "$HOME/.local/share/Steam" "$HOME/.steam/steam"
ln -sfn "$HOME/.local/share/Steam" "$HOME/.steam/root"
ln -sfn "$HOME/.local/share/Steam/steamrtarm64" "$HOME/.steam/bin32"
ln -sfn "$HOME/.local/share/Steam/steamrtarm64" "$HOME/.steam/bin64"
ln -sfn "$HOME/.local/share/Steam/linuxarm64" "$HOME/.steam/sdkarm64"
ln -sfn "$HOME/.local/share/Steam/linuxarm64" "$HOME/.steam/sdkarm32"

sudo tee /usr/local/bin/armada-steam >/dev/null <<'WRAP'
#!/usr/bin/env bash
export PATH="/opt/armada-gaming/bin:$PATH"
export LD_LIBRARY_PATH="/opt/armada-gaming/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export FEX_APP_DATA_LOCATION="/opt/armada-gaming/fex"
export FEX_THUNKHOSTLIBS="/opt/armada-gaming/lib64/fex-emu/HostThunks"
export PYTHONPATH="/opt/armada-gaming/armada-lib${PYTHONPATH:+:$PYTHONPATH}"
export TU_DEBUG=noconform
export MESA_SHADER_CACHE_MAX_SIZE=2G
for icd in \
    /etc/vulkan/icd.d/00-turnip-v60-819.json \
    /opt/turnip-v60-819/share/vulkan/icd.d/freedreno_icd.cortex-a77.json \
    /opt/turnip-v60-819/share/vulkan/icd.d/freedreno_icd.aarch64.json; do
    if [ -f "$icd" ]; then
<<<<<<< HEAD
        so_path="$(grep -oE '"library_path"[[:space:]]*:[[:space:]]*"[^"]+"' "$icd" | head -n 1 | cut -d'"' -f4)"
        if [ -n "$so_path" ] && [ -f "$so_path" ]; then
            export VK_ICD_FILENAMES="$icd"
            export VK_DRIVER_FILES="$icd"
            break
        fi
=======
        export VK_ICD_FILENAMES="$icd"
        export VK_DRIVER_FILES="$icd"
        break
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
    fi
done
export PROTON_ENABLE_WAYLAND=0
export DXVK_CONFIG="dxvk.numCompilerThreads=2;dxvk.numAsyncThreads=2;dxvk.numDyasyncThreads=2"
exec /opt/armada-gaming/armada-libexec/launch-steam --desktop "$@"
WRAP
sudo chmod +x /usr/local/bin/armada-steam

ICON_SRC=$(find "$HOME/.local/share/Steam/" -iname "steam_tray_mono.png" -o -iname "steam.png" -o -iname "steam_icon_256.png" 2>/dev/null | head -n 1 || true)
[ -n "$ICON_SRC" ] && sudo mkdir -p /usr/share/icons/hicolor/256x256/apps && sudo cp -f "$ICON_SRC" /usr/share/icons/hicolor/256x256/apps/armada-steam.png

sudo tee /usr/share/applications/armada-steam.desktop >/dev/null <<'DESK'
[Desktop Entry]
Name=Steam Armada
Exec=/usr/local/bin/armada-steam %U
Icon=/usr/share/icons/hicolor/256x256/apps/armada-steam.png
Type=Application
Categories=Game;
Terminal=false
DESK

sudo update-desktop-database /usr/share/applications 2>/dev/null || true
kbuildsycoca6 --noincremental 2>/dev/null || true
echo "Instalación completada. Ejecuta: armada-steam"
