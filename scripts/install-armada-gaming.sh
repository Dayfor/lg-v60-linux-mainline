#!/usr/bin/env bash
set -euo pipefail

PREFIX="/opt/armada-gaming"
if [ "${1:-}" = "--remove" ]; then
    sudo rm -rf "$PREFIX" /usr/local/bin/armada-steam /usr/local/bin/armada-boost /usr/libexec/armada \
                /etc/sudoers.d/armada-boost \
                /usr/share/applications/armada-steam.desktop \
                /usr/share/icons/hicolor/256x256/apps/armada-steam.png \
                /usr/lib/fex-emu /usr/share/fex-emu /usr/lib64/fex-emu \
                /usr/share/guestos/fex-mesa /usr/lib/armada /usr/share/armada
    sudo ldconfig
    sudo update-desktop-database /usr/share/applications
    echo "Módulo Armada Gaming desinstalado."
    exit 0
fi

BUNDLE="${1:-$(dirname "$0")/armada-gaming.tar.zst}"
sudo rm -rf "$PREFIX" && sudo mkdir -p "$PREFIX" /usr/libexec /usr/share/guestos /usr/lib64
sudo tar --zstd -xf "$BUNDLE" -C "$PREFIX"

sed -i "s|/usr/lib/armada|/opt/armada-gaming/armada-lib|g; s|/usr/share/armada|/opt/armada-gaming/share-armada|g; s|/usr/share/fex-emu|/opt/armada-gaming/fex|g" \
    "$PREFIX/armada-libexec/armada-game-launch" "$PREFIX"/armada-lib/*.py
sed -i 's|^            apply_turnip(settings)|            pass # use system Turnip|' "$PREFIX/armada-libexec/armada-game-launch"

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
echo "$USER ALL=(root) NOPASSWD: /usr/local/bin/armada-boost" | sudo tee /etc/sudoers.d/armada-boost >/dev/null
sudo chmod 440 /etc/sudoers.d/armada-boost

for t in "$PREFIX/compat/proton-cachyos-11.0-arm64/proton" "$PREFIX/compat/lepton-armada/lepton"; do
    if [ -f "$t" ] && [ ! -f "${t}.real" ]; then
        mv "$t" "${t}.real"
        cat <<WRAP > "$t"
#!/usr/bin/env bash
sudo /usr/local/bin/armada-boost on 2>/dev/null || true
trap 'sudo /usr/local/bin/armada-boost off 2>/dev/null || true' EXIT
exec /opt/armada-gaming/armada-libexec/armada-game-launch ${t}.real "$@"
WRAP
        chmod +x "$t"
    fi
done
sudo ldconfig
mkdir -p "$HOME/.local/share/Steam" "$HOME/.steam" "$HOME/.fex-emu/RootFS"
cp -an "$PREFIX/steam-factory/." "$HOME/.local/share/Steam/"
cp -f "$PREFIX/fex/Config.json" "$HOME/.fex-emu/Config.json"
sed -i 's/"Multiblock": *"0"/"Multiblock": "1"/' "$HOME/.fex-emu/Config.json"
cp -f "$PREFIX/fex/ThunksDB.json" "$HOME/.fex-emu/ThunksDB.json"
python3 "$PREFIX/armada-lib/armada_fex_thunks.py" "$HOME/.fex-emu/ThunksDB.json"

if [ ! -d "$HOME/.fex-emu/RootFS/Ubuntu_24_04" ]; then
    SQSH_URL=$(curl -sL "https://fex-emu.gg" | grep -oE 'https://[^"]+Ubuntu_24_04[^"]+\.sqsh' | head -n 1)
    if [ -n "$SQSH_URL" ] && command -v unsquashfs >/dev/null; then
        curl -fL "$SQSH_URL" -o /tmp/Ubuntu_24_04.sqsh
        unsquashfs -d "$HOME/.fex-emu/RootFS/Ubuntu_24_04" /tmp/Ubuntu_24_04.sqsh && rm -f /tmp/Ubuntu_24_04.sqsh
        sed -i 's|"RootFS":.*|"RootFS": "Ubuntu_24_04",|' "$HOME/.fex-emu/Config.json"
    fi
fi

mkdir -p "$HOME/.local/share/Steam/compatibilitytools.d"
ln -sfn "$PREFIX/compat/proton-cachyos-11.0-arm64" "$HOME/.local/share/Steam/compatibilitytools.d/proton-cachyos-11.0-arm64"
ln -sfn "$PREFIX/compat/lepton-armada" "$HOME/.local/share/Steam/compatibilitytools.d/lepton-armada"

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
if [ -f /opt/turnip-v60-819/share/vulkan/icd.d/freedreno_icd.cortex-a77.json ]; then
    export VK_ICD_FILENAMES=/opt/turnip-v60-819/share/vulkan/icd.d/freedreno_icd.cortex-a77.json
    export VK_DRIVER_FILES="$VK_ICD_FILENAMES"
fi
export PROTON_ENABLE_WAYLAND=0
export DXVK_CONFIG="dxvk.numCompilerThreads=2;dxvk.numAsyncThreads=2;dxvk.numDyasyncThreads=2"
exec /opt/armada-gaming/armada-libexec/launch-steam --desktop "$@"
WRAP
sudo chmod +x /usr/local/bin/armada-steam

ICON_SRC=$(find "$HOME/.local/share/Steam/" -iname "steam_tray_mono.png" -o -iname "steam.png" -o -iname "steam_icon_256.png" 2>/dev/null | head -n 1)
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

sudo update-desktop-database /usr/share/applications
kbuildsycoca6 --noincremental 2>/dev/null || true
echo "Instalación completada. Ejecuta: armada-steam"
