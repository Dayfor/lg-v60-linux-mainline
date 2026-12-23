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
    sudo ldconfig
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

TARGET_USER="${SUDO_USER:-$USER}"
if [ "$TARGET_USER" = "root" ] && id -u mobian >/dev/null 2>&1; then
    TARGET_USER="mobian"
fi
TARGET_GROUP="$(id -gn "$TARGET_USER" 2>/dev/null || echo "$TARGET_USER")"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6 || true)"
[ -n "$TARGET_HOME" ] || TARGET_HOME="$HOME"

echo "Extrayendo $BUNDLE en $PREFIX..."
sudo rm -rf "$PREFIX" && sudo mkdir -p "$PREFIX" /usr/libexec /usr/share/guestos /usr/lib64
sudo tar --no-same-owner --zstd -xf "$BUNDLE" -C "$PREFIX"
sudo chown -R root:root "$PREFIX"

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

# Parchear armada_os.py para evitar errores con bootc/OSTree ausentes en Mobian
if [ -f "$PREFIX/armada-lib/armada_os.py" ]; then
    sudo sed -i 's|/usr/libexec/armada/armada-update|/bin/true|g; s|/usr/libexec/armada/armada-select-branch|/bin/true|g' \
        "$PREFIX/armada-lib/armada_os.py"
    sudo python3 - "$PREFIX/armada-lib/armada_os.py" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
src = p.read_text(encoding="utf-8")
if "shutil.which" not in src:
    src = "import shutil\n" + src
    src = src.replace(
        "def snapshot():\n",
        'def snapshot():\n    if not shutil.which("/usr/bin/bootc"):\n'
        '        return {\n'
        '            "booted": {"version": "Mobian / Debian (APT)", "image": "mobian-apt", "checksum": "apt", "serial": 0, "stateroot": "mobian", "incompatible": False},\n'
        '            "rollback": None, "staged": None, "rollback_queued": False,\n'
        '            "channel": "", "repository": "", "channels": [],\n'
        '        }\n',
        1,
    )
    p.write_text(src, encoding="utf-8")
PYEOF
fi

sudo tee /usr/local/bin/armada-boost >/dev/null <<'BOOST'
#!/usr/bin/env bash
set -euo pipefail
LOCK_FILE="/run/lock/armada-boost.lock"
COUNT_FILE="/run/lock/armada-boost.count"
mkdir -p /run/lock
exec 9>"$LOCK_FILE"
flock -x 9
cnt=0
[ -f "$COUNT_FILE" ] && cnt="$(cat "$COUNT_FILE" 2>/dev/null || echo 0)"
case "$cnt" in ''|*[!0-9]*) cnt=0 ;; esac
if [ "${1:-on}" = "off" ]; then
    [ "$cnt" -gt 0 ] && cnt=$((cnt - 1))
    echo "$cnt" > "$COUNT_FILE"
    if [ "$cnt" -eq 0 ]; then
        /usr/local/bin/v60-perf balanced 2>/dev/null || true
    fi
    exit 0
fi
cnt=$((cnt + 1))
echo "$cnt" > "$COUNT_FILE"
/usr/local/bin/v60-perf performance 2>/dev/null || true
BOOST
sudo chmod +x /usr/local/bin/armada-boost
SUDOERS_TMP="$(mktemp /tmp/armada-boost-sudoers.XXXXXX)"
trap 'rm -f "$SUDOERS_TMP"' EXIT
echo "$TARGET_USER ALL=(root) NOPASSWD: /usr/local/bin/armada-boost" > "$SUDOERS_TMP"
if command -v visudo >/dev/null 2>&1; then
    sudo visudo -cf "$SUDOERS_TMP" >/dev/null
fi
sudo install -m 0440 -o root -g root "$SUDOERS_TMP" /etc/sudoers.d/armada-boost
rm -f "$SUDOERS_TMP"

for t in "$PREFIX/compat/proton-cachyos-11.0-arm64/proton" "$PREFIX/compat/lepton-armada/lepton"; do
    if [ -f "$t" ] && [ ! -f "${t}.real" ]; then
        sudo mv "$t" "${t}.real"
        sudo tee "$t" >/dev/null <<WRAP
#!/usr/bin/env bash
if [ -z "\${PRESSURE_VESSEL_RUNTIME:-}" ] && command -v sudo >/dev/null 2>&1; then
    sudo -n /usr/local/bin/armada-boost on 2>/dev/null || true
    trap 'sudo -n /usr/local/bin/armada-boost off 2>/dev/null || true' EXIT
fi
exec /opt/armada-gaming/armada-libexec/armada-game-launch ${t}.real "\$@"
WRAP
        sudo chmod +x "$t"
    fi
done
# No registrar $PREFIX/lib64 en /etc/ld.so.conf.d (armada-steam ya exporta LD_LIBRARY_PATH)
sudo rm -f /etc/ld.so.conf.d/armada-gaming.conf
sudo ldconfig

sudo mkdir -p "$TARGET_HOME/.local/share/Steam" "$TARGET_HOME/.steam" "$TARGET_HOME/.fex-emu/RootFS"
sudo chown -R "$TARGET_USER:$TARGET_GROUP" "$TARGET_HOME/.local/share/Steam" "$TARGET_HOME/.steam" "$TARGET_HOME/.fex-emu"
# Instalar Steam ARM64 desde paquete hermano steam-factory.tar.zst o embebido si falta
if [ ! -x "$TARGET_HOME/.local/share/Steam/steamrtarm64/steam" ]; then
    STEAM_TAR=""
    for cand in "$BUNDLE_DIR/steam-factory.tar.zst" "$(dirname "$0")/steam-factory.tar.zst" "$TARGET_HOME/armada-gaming-pack/steam-factory.tar.zst" "$TARGET_HOME/steam-factory.tar.zst"; do
        if [ -f "$cand" ]; then
            STEAM_TAR="$cand"
            break
        fi
    done
    if [ -n "$STEAM_TAR" ]; then
        echo "Extrayendo Steam ARM64 desde $STEAM_TAR..."
        sudo tar --no-same-owner --zstd -xf "$STEAM_TAR" -C "$TARGET_HOME/.local/share/Steam"
    elif [ -d "$PREFIX/steam-factory" ]; then
        sudo cp -an "$PREFIX/steam-factory/." "$TARGET_HOME/.local/share/Steam/"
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
sudo chown -R root:root "$PREFIX"

sudo cp -f "$PREFIX/fex/Config.json" "$TARGET_HOME/.fex-emu/Config.json"
sudo sed -i 's/"Multiblock": *"0"/"Multiblock": "1"/' "$TARGET_HOME/.fex-emu/Config.json"
sudo cp -f "$PREFIX/fex/ThunksDB.json" "$TARGET_HOME/.fex-emu/ThunksDB.json"
sudo python3 "$PREFIX/armada-lib/armada_fex_thunks.py" "$TARGET_HOME/.fex-emu/ThunksDB.json"

# Extraer RootFS FEX adicional solo si el usuario suministra un archivo local verificado (sin scraping HTML)
if [ ! -d "$PREFIX/fex/fex-mesa/usr" ] && [ ! -d "$TARGET_HOME/.fex-emu/RootFS/Ubuntu_24_04" ]; then
    if [ -n "${FEX_ROOTFS_SQSH:-}" ] && [ -f "${FEX_ROOTFS_SQSH}" ] && command -v unsquashfs >/dev/null 2>&1; then
        if [ -n "${FEX_ROOTFS_SHA256:-}" ]; then
            echo "${FEX_ROOTFS_SHA256}  ${FEX_ROOTFS_SQSH}" | sha256sum -c -
        fi
        sudo unsquashfs -d "$TARGET_HOME/.fex-emu/RootFS/Ubuntu_24_04" "$FEX_ROOTFS_SQSH"
        sudo sed -i 's|"RootFS":.*|"RootFS": "Ubuntu_24_04",|' "$TARGET_HOME/.fex-emu/Config.json"
    else
        echo "AVISO: No se encontró RootFS FEX local. Proporciona ArchLinux.sqsh en el bundle o exporta FEX_ROOTFS_SQSH=<ruta> [FEX_ROOTFS_SHA256=<sha256>]." >&2
    fi
fi

sudo mkdir -p "$TARGET_HOME/.local/share/Steam/compatibilitytools.d"
[ -d "$PREFIX/compat/proton-cachyos-11.0-arm64" ] && sudo ln -sfn "$PREFIX/compat/proton-cachyos-11.0-arm64" "$TARGET_HOME/.local/share/Steam/compatibilitytools.d/proton-cachyos-11.0-arm64"
[ -d "$PREFIX/compat/lepton-armada" ] && sudo ln -sfn "$PREFIX/compat/lepton-armada" "$TARGET_HOME/.local/share/Steam/compatibilitytools.d/lepton-armada"

sudo ln -sfn "$TARGET_HOME/.local/share/Steam" "$TARGET_HOME/.steam/steam"
sudo ln -sfn "$TARGET_HOME/.local/share/Steam" "$TARGET_HOME/.steam/root"
sudo ln -sfn "$TARGET_HOME/.local/share/Steam/steamrtarm64" "$TARGET_HOME/.steam/bin32"
sudo ln -sfn "$TARGET_HOME/.local/share/Steam/steamrtarm64" "$TARGET_HOME/.steam/bin64"
sudo ln -sfn "$TARGET_HOME/.local/share/Steam/linuxarm64" "$TARGET_HOME/.steam/sdkarm64"
sudo ln -sfn "$TARGET_HOME/.local/share/Steam/linuxarm64" "$TARGET_HOME/.steam/sdkarm32"
sudo chown -R "$TARGET_USER:$TARGET_GROUP" "$TARGET_HOME/.local/share/Steam" "$TARGET_HOME/.steam" "$TARGET_HOME/.fex-emu"

sudo tee /usr/local/bin/armada-steam >/dev/null <<'WRAP'
#!/usr/bin/env bash
export PATH="/opt/armada-gaming/bin:$PATH"
export LD_LIBRARY_PATH="/opt/armada-gaming/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export FEX_APP_DATA_LOCATION="/opt/armada-gaming/fex"
export FEX_THUNKHOSTLIBS="/opt/armada-gaming/lib64/fex-emu/HostThunks"
export PYTHONPATH="/opt/armada-gaming/armada-lib${PYTHONPATH:+:$PYTHONPATH}"
export TU_DEBUG=noconform
export MESA_SHADER_CACHE_MAX_SIZE=2G
export PRESSURE_VESSEL_FILESYSTEMS_RO="/opt/armada-gaming:/opt/turnip-v60-819${PRESSURE_VESSEL_FILESYSTEMS_RO:+:$PRESSURE_VESSEL_FILESYSTEMS_RO}"
for icd in \
    /etc/vulkan/icd.d/00-turnip-v60-819.json \
    /opt/turnip-v60-819/share/vulkan/icd.d/freedreno_icd.cortex-a77.json \
    /opt/turnip-v60-819/share/vulkan/icd.d/freedreno_icd.aarch64.json; do
    if [ -f "$icd" ]; then
        so_path="$(grep -oE '"library_path"[[:space:]]*:[[:space:]]*"[^"]+"' "$icd" | head -n 1 | cut -d'"' -f4)"
        if [ -n "$so_path" ] && [ -f "$so_path" ]; then
            export VK_ICD_FILENAMES="$icd"
            export VK_DRIVER_FILES="$icd"
            break
        fi
    fi
done
export PROTON_ENABLE_WAYLAND=0
export DXVK_CONFIG="dxvk.numCompilerThreads=2"
exec /opt/armada-gaming/armada-libexec/launch-steam --desktop "$@"
WRAP
sudo chmod +x /usr/local/bin/armada-steam

ICON_SRC=$(find "$TARGET_HOME/.local/share/Steam/" -iname "steam_tray_mono.png" -o -iname "steam.png" -o -iname "steam_icon_256.png" 2>/dev/null | head -n 1 || true)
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

# Aplicar DXVK-Sarek, DX11 por defecto y Proton CachyOS ARM64 para Adreno 650
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -x "$SCRIPT_DIR/setup-adreno-dxvk-sarek.sh" ]; then
    "$SCRIPT_DIR/setup-adreno-dxvk-sarek.sh"
fi
