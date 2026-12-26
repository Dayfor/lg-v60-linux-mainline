#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Clean Valve Official Steam ARM64 + Steam Deck Game Mode for LG V60 (SM8250)
# - Zero Armada wrappers/scripts/FEX bloat
# - Preserves all downloaded Steam games & saves (~/.local/share/Steam/steamapps & SD)
# - Provides:
#     1) Standalone DRM Game Mode session (no Plasma/KWin behind -> +1.8 GB RAM free)
#     2) Clean Nested Plasma launcher (locked 720p SDR + SGSR, no 2459x1081/HDR bloat)
#     3) Clean Turnip Stable (Mesa 26.2.6) + Valve ARM64 Steam + optional DXVK-Sarek Proton
# ==============================================================================

V60_ROOT="/opt/v60-steamdeck"
USER_NAME="${SUDO_USER:-mobian}"
USER_HOME="$(getent passwd "$USER_NAME" | cut -d: -f6)"
[ -n "$USER_HOME" ] || USER_HOME="/home/mobian"

echo "=== 1. Prepare self-contained ${V60_ROOT} (no Armada bloat) ==="
mkdir -p "${V60_ROOT}/bin" "${V60_ROOT}/vulkan" "${V60_ROOT}/compat"

# Copy clean gamescope 3.17.0 binary if not already in V60_ROOT
if [ ! -x "${V60_ROOT}/bin/gamescope" ] && [ -x /opt/armada-gaming/bin/gamescope ]; then
    cp -a /opt/armada-gaming/bin/gamescope "${V60_ROOT}/bin/gamescope"
fi
chown root:root "${V60_ROOT}/bin/gamescope"
chmod 0755 "${V60_ROOT}/bin/gamescope"
if command -v setcap >/dev/null 2>&1 || [ -x /usr/sbin/setcap ]; then
    SETCAP_BIN="$(command -v setcap 2>/dev/null || echo /usr/sbin/setcap)"
    "$SETCAP_BIN" 'cap_sys_nice=eip' "${V60_ROOT}/bin/gamescope" 2>/dev/null || true
fi

# Install minimal gamescopereaper
cat > "${V60_ROOT}/bin/gamescopereaper" <<'EOF'
#!/usr/bin/env python3
"""Minimal subreaper helper for gamescope 3.17.0."""
import ctypes
import os
import signal
import sys

args = sys.argv[1:]
while args and args[0] != "--":
    args.pop(0)
if args and args[0] == "--":
    args.pop(0)
if not args:
    sys.exit(0)

try:
    libc = ctypes.CDLL("libc.so.6")
    libc.prctl(36, 1, 0, 0, 0)              # PR_SET_CHILD_SUBREAPER
    libc.prctl(1, signal.SIGTERM, 0, 0, 0)  # PR_SET_PDEATHSIG
except Exception:
    pass

pid = os.fork()
if pid == 0:
    os.execvp(args[0], args)
    os._exit(127)

def _fwd(signum, _frame):
    try:
        os.kill(pid, signum)
    except ProcessLookupError:
        pass

for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
    signal.signal(sig, _fwd)

status = 0
while True:
    try:
        wpid, wst = os.waitpid(-1, 0)
        if wpid == pid:
            status = os.waitstatus_to_exitcode(wst) if hasattr(os, "waitstatus_to_exitcode") else (wst >> 8)
            break
    except ChildProcessError:
        break
sys.exit(status)
EOF
chown root:root "${V60_ROOT}/bin/gamescopereaper"
chmod 0755 "${V60_ROOT}/bin/gamescopereaper"

# Copy clean Turnip Stable (Mesa 26.2.6) - avoids Mesa 27.0.0-devel GPU hangs
if [ ! -f "${V60_ROOT}/vulkan/libvulkan_freedreno.so" ] && [ -f /opt/armada-gaming/share-armada/turnip/stable/aarch64/libvulkan_freedreno.so ]; then
    cp -a /opt/armada-gaming/share-armada/turnip/stable/aarch64/libvulkan_freedreno.so "${V60_ROOT}/vulkan/libvulkan_freedreno.so"
fi
if [ -f "${V60_ROOT}/vulkan/libvulkan_freedreno.so" ]; then
    chown root:root "${V60_ROOT}/vulkan/libvulkan_freedreno.so"
    chmod 0755 "${V60_ROOT}/vulkan/libvulkan_freedreno.so"
    cat > "${V60_ROOT}/vulkan/turnip_stable.json" <<EOF
{
    "file_format_version": "1.0.1",
    "ICD": {
        "api_version": "1.4.354",
        "library_arch": "64",
        "library_path": "${V60_ROOT}/vulkan/libvulkan_freedreno.so"
    }
}
EOF
    chown root:root "${V60_ROOT}/vulkan/turnip_stable.json"
    chmod 0644 "${V60_ROOT}/vulkan/turnip_stable.json"
fi

# Extract ONLY clean Proton-CachyOS ARM64 (needed on Adreno 650 for DXVK-Sarek since HW lacks storageBuffer8BitAccess)
# Strip Armada's wrapper so `proton` IS the direct clean `proton.real`!
PROTON_DST="${V60_ROOT}/compat/proton-cachyos-11.0-arm64"
if [ ! -d "$PROTON_DST" ] && [ -d /opt/armada-gaming/compat/proton-cachyos-11.0-arm64 ]; then
    cp -al /opt/armada-gaming/compat/proton-cachyos-11.0-arm64 "$PROTON_DST"
fi
if [ -d "$PROTON_DST" ]; then
    if [ -f "$PROTON_DST/proton.real" ]; then
        rm -f "$PROTON_DST/proton"
        cp -a "$PROTON_DST/proton.real" "$PROTON_DST/proton"
        rm -f "$PROTON_DST/proton.real"
    fi
    rm -f "$PROTON_DST/user_settings.py"
    # Ensure proton respects user DXVK_CONFIG thread caps (avoid 6+6+6=18 threads on SM8250)
    python3 - "$PROTON_DST/proton" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
src = p.read_text(encoding="utf-8")
old = '''        if "dxvksarek" in self.compat_config:
            threads = os.cpu_count() - (2 if os.cpu_count() > 4 else (1 if os.cpu_count() > 2 else 0))
            append_to_env_str(self.env, "DXVK_CONFIG", f"dxvk.numCompilerThreads={threads}", ";")
            append_to_env_str(self.env, "DXVK_CONFIG", f"dxvk.numAsyncThreads={threads}", ";")
            append_to_env_str(self.env, "DXVK_CONFIG", f"dxvk.numDyasyncThreads={threads}", ";")'''
new = '''        if "dxvksarek" in self.compat_config:
            threads = os.cpu_count() - (2 if os.cpu_count() > 4 else (1 if os.cpu_count() > 2 else 0))
            cur_dxvk_cfg = self.env.get("DXVK_CONFIG", "")
            if "dxvk.numCompilerThreads" not in cur_dxvk_cfg:
                append_to_env_str(self.env, "DXVK_CONFIG", f"dxvk.numCompilerThreads={threads}", ";")
            if "dxvk.numAsyncThreads" not in cur_dxvk_cfg:
                append_to_env_str(self.env, "DXVK_CONFIG", f"dxvk.numAsyncThreads={threads}", ";")
            if "dxvk.numDyasyncThreads" not in cur_dxvk_cfg:
                append_to_env_str(self.env, "DXVK_CONFIG", f"dxvk.numDyasyncThreads={threads}", ";")'''
if old in src:
    p.write_text(src.replace(old, new, 1), encoding="utf-8")
PY
    cat > "$PROTON_DST/user_settings.py" <<'EOF'
# Clean production settings for LG V60 (SM8250) - zero debug logging overhead.
user_settings = {
    "DXVK_LOG_LEVEL": "error",
    "DXVK_NVAPI_LOG_LEVEL": "none",
    "VKD3D_DEBUG": "none",
    "VKD3D_SHADER_DEBUG": "none",
    "GST_DEBUG_NO_COLOR": "1",
}
EOF
    chown -R root:root "$PROTON_DST"
    chmod -R go-w "$PROTON_DST"
    chmod 0755 "$PROTON_DST/proton"
fi

echo "=== 2. Install clean /etc/v60-steamdeck.conf (user-tunable defaults) ==="
cat > /etc/v60-steamdeck.conf <<'EOF'
# LG V60 Steam Deck Mode configuration
# Resolution rendered inside gamescope (1280x720 balanced, or 960x540 for heavy AAA)
V60_STEAM_W=1280
V60_STEAM_H=720
V60_STEAM_R=60
# Upscaler filter: sgsr (Snapdragon Game Super Resolution), fsr, linear, nearest
V60_STEAM_FILTER=sgsr
# DRM standalone panel connector & landscape orientation (left or right)
V60_DRM_CONNECTOR=DSI-1
V60_DRM_ORIENTATION=left
# Set to 0 to launch Steam inside Plasma without gamescope
V60_USE_GAMESCOPE=1
EOF
chmod 0644 /etc/v60-steamdeck.conf

echo "=== 3. Install /usr/local/bin/v60-steam-boost (clean refcounted perf boost) ==="
cat > /usr/local/bin/v60-steam-boost <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

RUN_DIR="${XDG_RUNTIME_DIR:-/run/lock}"
mkdir -p "$RUN_DIR"
LOCK_FILE="${RUN_DIR}/v60-steam-boost.lock"
COUNT_FILE="${RUN_DIR}/v60-steam-boost.count"

exec 9>"$LOCK_FILE"
flock -x 9

cnt=0
[ -f "$COUNT_FILE" ] && cnt="$(cat "$COUNT_FILE" 2>/dev/null || echo 0)"
case "$cnt" in ''|*[!0-9]*) cnt=0 ;; esac

if [ "${1:-on}" = "off" ]; then
    [ "$cnt" -gt 0 ] && cnt=$((cnt - 1))
    echo "$cnt" > "$COUNT_FILE"
    if [ "$cnt" -eq 0 ]; then
        sudo -n /usr/local/bin/v60-perf balanced 2>/dev/null || /usr/local/bin/v60-perf balanced 2>/dev/null || true
    fi
    exit 0
fi

cnt=$((cnt + 1))
echo "$cnt" > "$COUNT_FILE"
sudo -n /usr/local/bin/v60-perf performance 2>/dev/null || /usr/local/bin/v60-perf performance 2>/dev/null || true
EOF
chown root:root /usr/local/bin/v60-steam-boost
chmod 0755 /usr/local/bin/v60-steam-boost

echo "=== 4. Install /usr/local/bin/v60-steam-client (pure Valve ARM64 launcher) ==="
cat > /usr/local/bin/v60-steam-client <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

STEAM_ROOT="${STEAM_ROOT:-${HOME}/.local/share/Steam}"
STEAM_ARM_DIR="${STEAM_ROOT}/steamrtarm64"
STEAM_ARM="${STEAM_ARM_DIR}/steam"
STEAM_SHIM_DIR="${STEAM_ROOT}/lib/aarch64-linux-gnu"
STEAM_RT_BIN="${STEAM_ROOT}/steam-runtime-steamrt-arm64/bin"

if [ ! -x "$STEAM_ARM" ]; then
    echo "ERROR: Valve native ARM64 Steam missing: $STEAM_ARM" >&2
    exit 127
fi

if [ -n "${GAMESCOPE_WAYLAND_DISPLAY:-}" ] && [ -n "${XDG_RUNTIME_DIR:-}" ]; then
    ln -sfn "${GAMESCOPE_WAYLAND_DISPLAY}" "${XDG_RUNTIME_DIR}/gamescope-primary"
fi

# Pure Valve library path — ZERO Armada paths!
steam_ld="${STEAM_ARM_DIR}"
[ -d "$STEAM_SHIM_DIR" ] && steam_ld="${steam_ld}:${STEAM_SHIM_DIR}"
export LD_LIBRARY_PATH="${steam_ld}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
[ -d "$STEAM_RT_BIN" ] && export PATH="${STEAM_RT_BIN}:${PATH}"

export FUSERMOUNT_PROG=/usr/bin/fusermount3
export SYSTEM_PATH="${PATH}"
export SYSTEM_LD_LIBRARY_PATH="${LD_LIBRARY_PATH}"
export STEAMLINK_V4L2_RESET_AFTER_LAST_BUF=1

# Prevent -steamos3/-steamdeck from leaving a stale beta manifest that triggers 644 MB redownloads
rm -f "${STEAM_ROOT}/package/beta" 2>/dev/null || true

cd "$STEAM_ARM_DIR"
exec "$STEAM_ARM" "$@"
EOF
chown root:root /usr/local/bin/v60-steam-client
chmod 0755 /usr/local/bin/v60-steam-client

echo "=== 4b. Install /usr/local/bin/v60-steam-loop (handles Steam exit 42 restarts/updates cleanly) ==="
cat > /usr/local/bin/v60-steam-loop <<'EOF'
#!/usr/bin/env bash
set -uo pipefail

# Supervisor loop run inside gamescope:
# - Exit code 42 = Steam official EXIT_RESTART (updates, settings/language/beta changes, "Restart Steam")
#   -> automatically relaunches Steam inside the same live gamescope session!
# - Exit code 0  = user explicitly chose Exit Steam / Switch to Desktop -> exit gamescope cleanly
# - Repeated fast crashes (>3 crashes in <15s) -> abort loop so user returns safely to Plasma Mobile

STOP_REQ=0
CHILD_PID=""

_term() {
    STOP_REQ=1
    [ -n "$CHILD_PID" ] && kill -TERM "$CHILD_PID" 2>/dev/null || true
}
trap _term TERM INT HUP

rapid_crashes=0
while [ "$STOP_REQ" -eq 0 ]; do
    start_ts="$(date +%s)"
    /usr/local/bin/v60-steam-client "$@" &
    CHILD_PID=$!
    wait "$CHILD_PID"
    rc=$?
    CHILD_PID=""
    elapsed=$(( $(date +%s) - start_ts ))

    [ "$STOP_REQ" -eq 1 ] && exit 0

    if [ "$rc" -eq 42 ]; then
        # Steam requested a restart (update / settings change / "Restart Steam")
        rapid_crashes=0
        sleep 1
        continue
    elif [ "$rc" -eq 0 ]; then
        # Clean user exit ("Exit Steam" / "Switch to Desktop")
        exit 0
    else
        # Unexpected crash: retry up to 2 times if it ran >10s, otherwise bail safely to desktop
        if [ "$elapsed" -lt 15 ]; then
            rapid_crashes=$((rapid_crashes + 1))
        else
            rapid_crashes=0
        fi
        if [ "$rapid_crashes" -ge 3 ]; then
            exit "$rc"
        fi
        sleep 1
    fi
done
exit 0
EOF
chown root:root /usr/local/bin/v60-steam-loop
chmod 0755 /usr/local/bin/v60-steam-loop

echo "=== 5. Install /usr/local/bin/v60-steam (clean nested/desktop launcher) ==="
cat > /usr/local/bin/v60-steam <<'EOF'
#!/usr/bin/env bash
set -uo pipefail

[ -r /etc/v60-steamdeck.conf ] && source /etc/v60-steamdeck.conf

export PATH="/opt/v60-steamdeck/bin:$PATH"
export MESA_SHADER_CACHE_MAX_SIZE=2G
export MESA_SHADER_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/mesa_shader_cache"
mkdir -p "$MESA_SHADER_CACHE_DIR"

# Ensure ZERO Armada env vars leak into pure Valve Steam
unset FEX_APP_DATA_LOCATION FEX_THUNKHOSTLIBS PYTHONPATH TU_DEBUG PROTON_DXVK_SAREK

# If Valve Steam ARM64 is already running, forward URLs/args to it directly
if existing_pid="$(pgrep -u "$UID" -f 'steamrtarm64/steam' | head -n 1)" && [ -n "$existing_pid" ]; then
    existing_disp="$(tr '\0' '\n' < "/proc/$existing_pid/environ" 2>/dev/null | sed -n 's/^DISPLAY=//p' | head -n 1 || true)"
    [ -n "$existing_disp" ] && export DISPLAY="$existing_disp"
    exec /usr/local/bin/v60-steam-client -no-cef-sandbox "$@"
fi

export PRESSURE_VESSEL_FILESYSTEMS_RO="/opt/v60-steamdeck:/dev/input:/run/udev${PRESSURE_VESSEL_FILESYSTEMS_RO:+:$PRESSURE_VESSEL_FILESYSTEMS_RO}"

# Prefer clean Turnip Stable (Mesa 26.2.6) -> system Mesa 26.1.6
for icd in \
    "${V60_TURNIP_ICD:-}" \
    /opt/v60-steamdeck/vulkan/turnip_stable.json \
    /usr/share/vulkan/icd.d/freedreno_icd.json; do
    [ -n "$icd" ] && [ -f "$icd" ] || continue
    so_path="$(grep -oE '"library_path"[[:space:]]*:[[:space:]]*"[^"]+"' "$icd" | head -n 1 | cut -d'"' -f4)"
    if [ -n "$so_path" ] && [ -f "$so_path" ]; then
        export VK_ICD_FILENAMES="$icd"
        export VK_DRIVER_FILES="$icd"
        break
    fi
done

# Clean SM8250 SDR gaming defaults (no HDR bloat, no 18-thread DXVK flood)
export ENABLE_HDR_WSI=0
export PROTON_ENABLE_WAYLAND=0
export PROTON_NO_D3D12=1
export SDL_JOYSTICK_HIDAPI=1
# Disable raw HIDRAW in Wine so winedevice.exe does not spin at 43% CPU fighting Steam Input virtual pad
export PROTON_ENABLE_HIDRAW=0
export PROTON_ENABLE_NTSYNC=1
# Safe FEX JIT speedups (keeps TSOEnabled=1 for stability while enabling multiblock + reduced x87)
export FEX_TSOENABLED=1
export FEX_MULTIBLOCK=1
export FEX_X87REDUCEDPRECISION=1
export FEX_HALFBARRIERTSOENABLED=1
export DXVK_STATE_CACHE=1
export MESA_GLTHREAD=true
export DXVK_HUD="${DXVK_HUD:-none}"
export DXVK_CONFIG="${DXVK_CONFIG:-dxvk.numCompilerThreads=3;dxvk.numAsyncThreads=2;dxvk.numDyasyncThreads=2}"
# Pin Wine/Proton game threads to 4 big+prime Cortex-A77 cores + 2 A55s (avoid overloading slow A55s)
export PROTON_CPU_TOPOLOGY="${PROTON_CPU_TOPOLOGY:-6:4,5,6,7,2,3}"

cleanup() {
    /usr/local/bin/v60-steam-boost off 2>/dev/null || true
}
trap cleanup EXIT INT TERM
/usr/local/bin/v60-steam-boost on 2>/dev/null || true

USE_GS="${V60_USE_GAMESCOPE:-1}"
GS_W="${V60_STEAM_W:-1280}"
GS_H="${V60_STEAM_H:-720}"
GS_R="${V60_STEAM_R:-60}"
GS_FILTER="${V60_STEAM_FILTER:-sgsr}"

if [ "$USE_GS" = "1" ] && [ -x /opt/v60-steamdeck/bin/gamescope ] && [ -x /opt/v60-steamdeck/bin/gamescopereaper ] && [ -n "${WAYLAND_DISPLAY:-}" ]; then
    # Use --backend sdl (NOT --backend wayland): on KWin Plasma Mobile, --backend wayland
    # lets KWin resize XWayland to 2459x916/1081x2294 (clipping 1280x720 games into a corner)
    # and spams wp_color_management HDR 7x/sec. --backend sdl locks crisp 1280x720 SDR!
    systemd-run --user --scope --unit="v60-steam-$$" \
        -p KillMode=control-group -p TimeoutStopSec=5s \
        /opt/v60-steamdeck/bin/gamescope \
            --backend sdl \
            -e \
            --xwayland-count 2 \
            --force-windows-fullscreen \
            -w "$GS_W" -h "$GS_H" \
            -W "$GS_W" -H "$GS_H" \
            -r "$GS_R" \
            -S fit -F "$GS_FILTER" \
            --touch-gestures \
            --default-touch-mode 4 \
            -C 100 \
            -- \
            /usr/local/bin/v60-steam-loop -gamepadui -steamos3 -steamdeck -skipinitialbootstrap -noverifyfiles -nobootstrapperupdate -no-cef-sandbox "$@"
else
    export STEAM_FORCE_DESKTOPUI_SCALING=1
    export GDK_SCALE=1
    systemd-run --user --scope --unit="v60-steam-$$" \
        -p KillMode=control-group -p TimeoutStopSec=5s \
        /usr/local/bin/v60-steam-client -skipinitialbootstrap -noverifyfiles -nobootstrapperupdate -no-cef-sandbox "$@"
fi
EOF
chown root:root /usr/local/bin/v60-steam
chmod 0755 /usr/local/bin/v60-steam
ln -sfn /usr/local/bin/v60-steam /usr/local/bin/steam

echo "=== 6. Install Standalone Steam Deck DRM Session (ZERO Plasma/KWin behind!) ==="
cat > /usr/local/sbin/v60-session-transition <<'EOF'
#!/usr/bin/env bash
set -uo pipefail

# Runs detached in its own systemd transient unit (never killed when SDDM stops).
# Cleanly tears down old graphical user units + sockets + DRM holder before starting SDDM.
TARGET="${1:-desktop}"
CONF="/etc/sddm.conf.d/99-v60-gamemode.conf"
USER_NAME="mobian"
USER_UID="$(id -u "$USER_NAME" 2>/dev/null || echo 1000)"
RUN_DIR="/run/user/${USER_UID}"

if [ "$TARGET" = "gamemode" ]; then
    cat > "$CONF" <<'SDDM'
[Autologin]
User=mobian
Session=v60-steamdeck
Relogin=true
SDDM
    chmod 0644 "$CONF"
    # Stop Plasma touch-mouse daemon so it does NOT hijack KEY_ASSISTANT, EVIOCGRAB touchscreen,
    # or crash-loop kscreen-doctor without a Wayland display during Steam Deck Mode!
    systemctl stop v60-mouse.service 2>/dev/null || true
else
    rm -f "$CONF"
fi

# Give caller 0.4s to exit cleanly before tearing down old graphical session
sleep 0.4

# 1. Stop SDDM cleanly
systemctl stop sddm.service 2>/dev/null || true

# 2. Stop user@1000.service completely (eliminates Plasma/KWin/plasmashell crash-loops,
#    stale WAYLAND_DISPLAY/DISPLAY env vars, and dirty graphical-session.target state)
systemctl stop "user@${USER_UID}.service" 2>/dev/null || true

# 3. Ensure NO stray compositor holds /dev/dri/card1 DRM master
pkill -TERM -u "$USER_UID" -x "gamescope|kwin_wayland|kwin_wayland_wrapper" 2>/dev/null || true
for _ in 1 2 3 4 5 6; do
    pgrep -u "$USER_UID" -x "gamescope|kwin_wayland|kwin_wayland_wrapper" >/dev/null 2>&1 || break
    sleep 0.3
done
pkill -KILL -u "$USER_UID" -x "gamescope|kwin_wayland|kwin_wayland_wrapper" 2>/dev/null || true

# Wait up to 2s for /dev/dri/card1 to have zero open file descriptors
python3 - <<'PY' 2>/dev/null || true
import os, time
for _ in range(10):
    busy = False
    for pid in os.listdir("/proc"):
        if not pid.isdigit():
            continue
        fd_dir = f"/proc/{pid}/fd"
        try:
            for fd in os.listdir(fd_dir):
                try:
                    if os.readlink(f"{fd_dir}/{fd}") == "/dev/dri/card1":
                        busy = True
                        break
                except OSError:
                    pass
        except OSError:
            pass
        if busy:
            break
    if not busy:
        break
    time.sleep(0.2)
PY

# 4. Reset seatd & stale sockets so DRM master and Wayland sockets are 100% pristine
rm -f "${RUN_DIR}"/wayland-* "${RUN_DIR}"/gamescope-* /tmp/.X11-unix/X* 2>/dev/null || true
systemctl restart seatd.service 2>/dev/null || true

# 5. Start a fresh user@1000.service (cold-boot clean!) and start SDDM
systemctl start "user@${USER_UID}.service" 2>/dev/null || true
sleep 0.5
systemctl start sddm.service

# Restore Plasma touch-mouse daemon when returning to Plasma Mobile desktop
if [ "$TARGET" = "desktop" ]; then
    if systemctl is-enabled --quiet v60-mouse.service 2>/dev/null; then
        systemctl start v60-mouse.service 2>/dev/null || true
    fi
fi
EOF
chown root:root /usr/local/sbin/v60-session-transition
chmod 0755 /usr/local/sbin/v60-session-transition

cat > /usr/local/sbin/v60-session-switch <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

CONF="/etc/sddm.conf.d/99-v60-gamemode.conf"
case "${1:-}" in
    gamemode|desktop)
        exec systemd-run --no-block --collect \
            --unit="v60-session-transition-$(date +%s)-$$" \
            /usr/local/sbin/v60-session-transition "$1"
        ;;
    clear)
        # Failsafe: always clear one-shot autologin so next exit/reboot returns to Plasma Mobile
        rm -f "$CONF"
        ;;
    *)
        echo "Usage: $0 {gamemode|desktop|clear}" >&2
        exit 1
        ;;
esac
EOF
chown root:root /usr/local/sbin/v60-session-switch
chmod 0755 /usr/local/sbin/v60-session-switch

# Native SteamOS 3 "Switch to Desktop" hook called by Steam's own Power menu (-steamos3)
cat > /usr/bin/steamos-session-select <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

case "${1:-plasma}" in
    gamescope*)
        exec sudo -n /usr/local/sbin/v60-session-switch gamemode
        ;;
    plasma*|desktop|"")
        exec sudo -n /usr/local/sbin/v60-session-switch desktop
        ;;
    *)
        exec sudo -n /usr/local/sbin/v60-session-switch desktop
        ;;
esac
EOF
chown root:root /usr/bin/steamos-session-select
chmod 0755 /usr/bin/steamos-session-select

cat > /etc/sudoers.d/v60-session-switch <<'EOF'
%sudo ALL=(root) NOPASSWD: /usr/local/sbin/v60-session-switch
mobian ALL=(root) NOPASSWD: /usr/local/sbin/v60-session-switch
EOF
chmod 0440 /etc/sudoers.d/v60-session-switch

cat > /usr/local/bin/v60-kill-game <<'EOF'
#!/usr/bin/env bash
# Android-style Force-Stop for frozen Proton/Wine/FEX games without closing Steam or gamescope.
set -uo pipefail

UID_CUR="$(id -u)"

# Try graceful wineserver -k on active Proton prefixes first
for ws in $(pgrep -u "$UID_CUR" -f "wineserver" 2>/dev/null || true); do
    kill -TERM "$ws" 2>/dev/null || true
done

# Kill game/Proton/Wine/FEX/pressure-vessel processes (NEVER touch steamrtarm64, gamescope, plasma)
for pat in \
    '\.exe($| )' \
    'wine-preloader' \
    'wine64-preloader' \
    'pressure-vessel-wrap' \
    'pv-bwrap' \
    'srt-bwrap' \
    '/proton waitforexitandrun' \
    'FEXInterpreter' \
    'xalia\.exe'; do
    pkill -TERM -u "$UID_CUR" -f "$pat" 2>/dev/null || true
done

sleep 0.6

for pat in \
    '\.exe($| )' \
    'wine-preloader' \
    'wine64-preloader' \
    'wineserver' \
    'pressure-vessel-wrap' \
    'pv-bwrap' \
    'srt-bwrap' \
    '/proton waitforexitandrun' \
    'FEXInterpreter'; do
    pkill -KILL -u "$UID_CUR" -f "$pat" 2>/dev/null || true
done

exit 0
EOF
chown root:root /usr/local/bin/v60-kill-game
chmod 0755 /usr/local/bin/v60-kill-game

cat > /usr/local/bin/v60-gamemode-keys <<'EOF'
#!/usr/bin/env python3
"""Safe hardware key daemon for LG V60 standalone Steam Deck DRM Mode.

NEVER uses KEY_POWER in any shortcut (on Qualcomm SM8250 PM8150, Vol- + Power
is hardwired to PMIC KPD&RESIN hardware reboot, and long Power triggers logind poweroff).

Controls (100% safe, haptic feedback + persistent log):
- LG Assistant (short press):           Toggle Hub FSR overlay ON TOP of gamescope
- LG Assistant + Vol-:                  FORCE-CLOSE frozen game (Android-style, stays in Steam)
- LG Assistant + Vol+:                  Clean return to Plasma Mobile
- LG Assistant (hold >= 2.2s):          Clean return to Plasma Mobile
- Vol+ + Vol- (together):               Clean return to Plasma Mobile (backup)
- Vol+ / Vol- (alone):                  PipeWire volume via wpctl
"""
import glob
import os
import re
import select
import struct
import subprocess
import threading
import time

EV_KEY = 1
KEY_VOLUMEDOWN = 114
KEY_VOLUMEUP = 115
KEY_ASSISTANT = 583  # LG V60 dedicated left-side key on gpio-keys
EVENT_FMT = "llHHi"
EVENT_SIZE = struct.calcsize(EVENT_FMT)

UID = os.getuid()
RUN_DIR = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{UID}"
os.environ["XDG_RUNTIME_DIR"] = RUN_DIR
os.environ.setdefault("DBUS_SESSION_BUS_ADDRESS", f"unix:path={RUN_DIR}/bus")

LOG_PATH = os.path.expanduser("~/.local/state/v60-gamemode-keys.log")
os.makedirs(os.path.dirname(LOG_PATH), exist_ok=True)
log_fh = open(LOG_PATH, "w", buffering=1, encoding="utf-8")


def log(msg):
    ts = time.strftime("%H:%M:%S")
    try:
        log_fh.write(f"[{ts}] {msg}\n")
    except Exception:
        pass


def vibrate_async(pattern_ms):
    def worker():
        for i, ms in enumerate(pattern_ms):
            try:
                subprocess.run(
                    [
                        "busctl", "call", "com.lomiri.hfd", "/com/lomiri/hfd",
                        "com.lomiri.hfd.Vibrator", "vibrate", "i", str(int(ms)),
                    ],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=0.5,
                )
            except Exception:
                pass
            if i + 1 < len(pattern_ms):
                time.sleep(0.08)
    threading.Thread(target=worker, daemon=True).start()


# ONLY open gpio-keys (Vol+ 115, Assistant 583) and pm8941_resin (Vol- 114).
# Deliberately DO NOT open pm8941_pwrkey (Power 116) to avoid PMIC reset / logind conflicts.
fds = {}
for p in sorted(glob.glob("/sys/class/input/event*/device/name")):
    try:
        name = open(p, encoding="utf-8", errors="ignore").read().strip().lower()
    except OSError:
        continue
    if any(k in name for k in ("gpio-keys", "resin")):
        ev = p.split("/")[4]
        dev = f"/dev/input/{ev}"
        try:
            fd = os.open(dev, os.O_RDONLY | os.O_NONBLOCK)
            fds[fd] = f"{dev} ({name})"
        except OSError as e:
            log(f"WARN: cannot open {dev} ({name}): {e}")

log(f"Started pid={os.getpid()} uid={UID} fds={list(fds.values())}")
if not fds:
    log("ERROR: no input devices opened, exiting")
    raise SystemExit(1)

pressed = set()
asst_down_t = None
asst_combo_used = False
last_action_t = 0.0
fsr_proc = None


def wpctl(*args):
    try:
        subprocess.Popen(["wpctl", *args], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except Exception as e:
        log(f"wpctl error: {e}")


def find_gamescope_target():
    """Return (target_display, target_appid) for v60-fsr-hub in gamescope.
    - If a game is currently focused on Xwayland #1, open on Xwayland #1 with the game's AppID
      so gamescope gives our Hub 100% real focus & touch input and returns straight to the game on close!
    - Otherwise (in Steam Big Picture), open on Xwayland #0 with AppID 769 so gamescope gives our Hub
      100% real focus & touch input and returns straight to Steam on close!
    """
    disp0 = None
    disp1 = None
    for n in (0, 1, 2, 3):
        if not os.path.exists(f"/tmp/.X11-unix/X{n}"):
            continue
        disp = f":{n}"
        try:
            r = subprocess.run(
                ["xprop", "-display", disp, "-root", "GAMESCOPE_XWAYLAND_SERVER_ID", "GAMESCOPE_PID"],
                capture_output=True,
                text=True,
                timeout=1.5,
            )
            if r.returncode != 0:
                continue
            m = re.search(r"GAMESCOPE_XWAYLAND_SERVER_ID\(CARDINAL\)\s*=\s*(\d+)", r.stdout)
            if m:
                if m.group(1) == "0":
                    disp0 = disp
                elif m.group(1) == "1":
                    disp1 = disp
            elif "GAMESCOPE_PID" in r.stdout and disp0 is None:
                disp0 = disp
        except Exception:
            continue

    if disp0 is None:
        disp0 = ":0" if os.path.exists("/tmp/.X11-unix/X0") else ":1"

    focused_appid = 769
    try:
        r = subprocess.run(
            ["xprop", "-display", disp0, "-root", "GAMESCOPE_FOCUSED_APP", "GAMESCOPE_FOCUSED_APP_GFX"],
            capture_output=True,
            text=True,
            timeout=1.5,
        )
        for atom in ("GAMESCOPE_FOCUSED_APP_GFX", "GAMESCOPE_FOCUSED_APP"):
            m = re.search(atom + r"\(CARDINAL\)\s*=\s*(\d+)", r.stdout)
            if m:
                val = int(m.group(1))
                if val > 0:
                    focused_appid = val
                    break
    except Exception:
        pass

    if focused_appid != 769 and disp1 is not None:
        return disp1, focused_appid
    return disp0, 769


def toggle_fsr_overlay():
    global fsr_proc
    if fsr_proc is not None and fsr_proc.poll() is None:
        log("Closing Hub FSR overlay (owned pid)")
        fsr_proc.terminate()
        fsr_proc = None
        vibrate_async([14])
        return
    if subprocess.run(["pgrep", "-u", str(UID), "-f", "v60-fsr-hub"], stdout=subprocess.DEVNULL).returncode == 0:
        log("Closing Hub FSR overlay (existing process)")
        subprocess.run(["pkill", "-TERM", "-u", str(UID), "-f", "v60-fsr-hub"], stdout=subprocess.DEVNULL)
        fsr_proc = None
        vibrate_async([14])
        return
    disp, appid = find_gamescope_target()
    env = os.environ.copy()
    env["GDK_BACKEND"] = "x11"
    env["DISPLAY"] = disp
    env["V60_HUB_APPID"] = str(appid)
    env.pop("WAYLAND_DISPLAY", None)
    # Auto-scale 2x on 2460x1080 DRM Xwayland #0 so the menu is big & easy to tap!
    try:
        r = subprocess.run(["xwininfo", "-display", disp, "-root"], capture_output=True, text=True, timeout=1.5)
        mh = re.search(r"Height:\s*(\d+)", r.stdout)
        h = int(mh.group(1)) if mh else 720
        env["GDK_SCALE"] = "2" if h >= 950 else "1"
    except Exception:
        env["GDK_SCALE"] = "1"
    log(f"Launching Hub FSR on DISPLAY={disp} appid={appid} GDK_SCALE={env['GDK_SCALE']}")
    vibrate_async([18])
    fsr_proc = subprocess.Popen(
        ["/usr/local/bin/v60-fsr-hub", "--gamescope-overlay"],
        env=env,
        stdout=log_fh,
        stderr=log_fh,
    )


def kill_frozen_game():
    global last_action_t
    now = time.monotonic()
    if now - last_action_t < 1.2:
        return
    last_action_t = now
    log("ACTION: kill_frozen_game (v60-kill-game)")
    vibrate_async([22, 22])
    subprocess.Popen(["/usr/local/bin/v60-kill-game"], stdout=log_fh, stderr=log_fh)


def exit_to_desktop(reason):
    global last_action_t
    now = time.monotonic()
    if now - last_action_t < 2.5:
        return
    last_action_t = now
    log(f"ACTION: exit_to_desktop ({reason})")
    vibrate_async([80])
    subprocess.Popen(
        ["sudo", "-n", "/usr/local/sbin/v60-session-switch", "desktop"],
        stdout=log_fh,
        stderr=log_fh,
    )


try:
    while True:
        rlist, _, _ = select.select(list(fds.keys()), [], [], 0.1)
        now = time.monotonic()

        # Long-hold Assistant >= 2.2s -> clean return to Plasma Mobile
        if KEY_ASSISTANT in pressed and asst_down_t is not None and not asst_combo_used:
            if (now - asst_down_t) >= 2.2:
                asst_combo_used = True
                exit_to_desktop("assistant-long-hold")

        for fd in rlist:
            try:
                data = os.read(fd, EVENT_SIZE * 16)
            except (BlockingIOError, OSError):
                continue
            for off in range(0, len(data) - (len(data) % EVENT_SIZE), EVENT_SIZE):
                _sec, _usec, ev_type, code, value = struct.unpack_from(EVENT_FMT, data, off)
                if ev_type != EV_KEY:
                    continue
                if value == 1:
                    pressed.add(code)
                    log(f"KEY DOWN code={code} pressed={sorted(pressed)}")
                    if code == KEY_ASSISTANT:
                        asst_down_t = time.monotonic()
                        asst_combo_used = False
                        if KEY_VOLUMEUP in pressed:
                            asst_combo_used = True
                            exit_to_desktop("volup+assistant")
                        elif KEY_VOLUMEDOWN in pressed:
                            asst_combo_used = True
                            kill_frozen_game()
                    elif code == KEY_VOLUMEUP:
                        if KEY_ASSISTANT in pressed:
                            asst_combo_used = True
                            exit_to_desktop("assistant+volup")
                        elif KEY_VOLUMEDOWN in pressed:
                            exit_to_desktop("volup+voldown")
                        else:
                            wpctl("set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "5%+")
                    elif code == KEY_VOLUMEDOWN:
                        if KEY_ASSISTANT in pressed:
                            asst_combo_used = True
                            kill_frozen_game()
                        elif KEY_VOLUMEUP in pressed:
                            exit_to_desktop("voldown+volup")
                        else:
                            wpctl("set-volume", "@DEFAULT_AUDIO_SINK@", "5%-")
                elif value == 2:
                    if KEY_ASSISTANT not in pressed:
                        if code == KEY_VOLUMEUP and KEY_VOLUMEDOWN not in pressed:
                            wpctl("set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "3%+")
                        elif code == KEY_VOLUMEDOWN and KEY_VOLUMEUP not in pressed:
                            wpctl("set-volume", "@DEFAULT_AUDIO_SINK@", "3%-")
                elif value == 0:
                    pressed.discard(code)
                    log(f"KEY UP   code={code} pressed={sorted(pressed)}")
                    if code == KEY_ASSISTANT:
                        if not asst_combo_used:
                            toggle_fsr_overlay()
                        asst_down_t = None
                        asst_combo_used = False
finally:
    if fsr_proc is not None and fsr_proc.poll() is None:
        fsr_proc.terminate()
    for fd in fds:
        try:
            os.close(fd)
        except OSError:
            pass
    log("Stopped cleanly")
    log_fh.close()
EOF
chown root:root /usr/local/bin/v60-gamemode-keys
chmod 0755 /usr/local/bin/v60-gamemode-keys

cat > /usr/local/bin/v60-gamemode-session <<'EOF'
#!/usr/bin/env bash
set -uo pipefail

# FAILSAFE FIRST: immediately clear one-shot SDDM override so exiting/crashing/rebooting
# ALWAYS returns cleanly to Plasma Mobile!
sudo -n /usr/local/sbin/v60-session-switch clear 2>/dev/null || true

# Log session output persistently (survives reboot!) for instant diagnostics if needed
mkdir -p "${HOME}/.local/state"
exec > "${HOME}/.local/state/v60-gamemode.log" 2>&1

# Let libseat auto-select seatd (forcing LIBSEAT_BACKEND=logind caused gamescope to exit in 0.7s)
unset LIBSEAT_BACKEND

[ -r /etc/v60-steamdeck.conf ] && source /etc/v60-steamdeck.conf

# Start user audio services (PipeWire + WirePlumber) since Plasma is NOT running
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=${XDG_RUNTIME_DIR}/bus}"
systemctl --user start pipewire.socket pipewire-pulse.socket pipewire.service wireplumber.service 2>/dev/null || true
sleep 0.3

export PATH="/opt/v60-steamdeck/bin:$PATH"
export MESA_SHADER_CACHE_MAX_SIZE=2G
export MESA_SHADER_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/mesa_shader_cache"
mkdir -p "$MESA_SHADER_CACHE_DIR"

unset FEX_APP_DATA_LOCATION FEX_THUNKHOSTLIBS PYTHONPATH TU_DEBUG PROTON_DXVK_SAREK DISPLAY WAYLAND_DISPLAY

export PRESSURE_VESSEL_FILESYSTEMS_RO="/opt/v60-steamdeck:/dev/input:/run/udev${PRESSURE_VESSEL_FILESYSTEMS_RO:+:$PRESSURE_VESSEL_FILESYSTEMS_RO}"
for icd in \
    "${V60_TURNIP_ICD:-}" \
    /opt/v60-steamdeck/vulkan/turnip_stable.json \
    /usr/share/vulkan/icd.d/freedreno_icd.json; do
    [ -n "$icd" ] && [ -f "$icd" ] || continue
    so_path="$(grep -oE '"library_path"[[:space:]]*:[[:space:]]*"[^"]+"' "$icd" | head -n 1 | cut -d'"' -f4)"
    if [ -n "$so_path" ] && [ -f "$so_path" ]; then
        export VK_ICD_FILENAMES="$icd"
        export VK_DRIVER_FILES="$icd"
        break
    fi
done

export ENABLE_HDR_WSI=0
export PROTON_ENABLE_WAYLAND=0
export PROTON_NO_D3D12=1
export SDL_JOYSTICK_HIDAPI=1
export PROTON_ENABLE_HIDRAW=0
export PROTON_ENABLE_NTSYNC=1
export FEX_TSOENABLED=1
export FEX_MULTIBLOCK=1
export FEX_X87REDUCEDPRECISION=1
export FEX_HALFBARRIERTSOENABLED=1
export DXVK_STATE_CACHE=1
export MESA_GLTHREAD=true
export DXVK_HUD="${DXVK_HUD:-none}"
export DXVK_CONFIG="${DXVK_CONFIG:-dxvk.numCompilerThreads=3;dxvk.numAsyncThreads=2;dxvk.numDyasyncThreads=2}"
export PROTON_CPU_TOPOLOGY="${PROTON_CPU_TOPOLOGY:-6:4,5,6,7,2,3}"

KEYS_PID=""
cleanup() {
    [ -n "$KEYS_PID" ] && kill -TERM "$KEYS_PID" 2>/dev/null || true
    /usr/local/bin/v60-steam-boost off 2>/dev/null || true
}
trap cleanup EXIT INT TERM
/usr/local/bin/v60-steam-boost on 2>/dev/null || true

# Ensure DSI backlight is turned ON (KWin shutdown may leave it dimmed/0)
BL_FILE="/sys/class/backlight/ae94000.dsi.0/brightness"
if [ -w "$BL_FILE" ]; then
    cur_bl="$(cat "$BL_FILE" 2>/dev/null || echo 0)"
    [ "${cur_bl:-0}" -lt 250 ] && echo 1050 > "$BL_FILE" 2>/dev/null || true
fi

GS_W="${V60_STEAM_W:-1280}"
GS_H="${V60_STEAM_H:-720}"
GS_R="${V60_STEAM_R:-60}"
GS_FILTER="${V60_STEAM_FILTER:-sgsr}"
DRM_CONN="${V60_DRM_CONNECTOR:-DSI-1}"
DRM_ORIENT="${V60_DRM_ORIENTATION:-left}"

# Auto-detect initial landscape orientation from accelerometer (claim briefly via monitor-sensor)
ACCEL_ORIENT="$(timeout 0.6 monitor-sensor --accel 2>/dev/null | grep -oE 'left-up|right-up' | tail -n 1 || true)"
case "$ACCEL_ORIENT" in
    right-up) DRM_ORIENT="right" ;;
    left-up)  DRM_ORIENT="left" ;;
esac
export V60_DRM_ORIENTATION="$DRM_ORIENT"

# Start safe hardware button daemon (ZERO Power combos! Assistant -> FSR Hub, Assistant+Vol- -> kill game, Assistant+Vol+ / hold Assistant / Vol++Vol- -> Plasma)
/usr/local/bin/v60-gamemode-keys &
KEYS_PID=$!

# CRITICAL for Qualcomm MSM DPU + DSI-1 DSC panel:
# GAMESCOPE_FORCE_LINEAR_OUTPUT=1 + --force-composition prevents black screen from
# UBWC/tiled direct scanout rejection!
# --default-touch-mode 4 (passthrough) uses native multi-touch with ZERO mouse cursor,
# matching Valve Steam Deck & Plasma Mobile touch behavior!
export GAMESCOPE_FORCE_LINEAR_OUTPUT=1

/opt/v60-steamdeck/bin/gamescope \
    --backend drm \
    -O "$DRM_CONN" \
    --force-orientation "$DRM_ORIENT" \
    --force-composition \
    --force-composition-rotation \
    --force-windows-fullscreen \
    -e \
    --xwayland-count 2 \
    -w "$GS_W" -h "$GS_H" \
    -r "$GS_R" \
    -S fit -F "$GS_FILTER" \
    --touch-gestures \
    --default-touch-mode 4 \
    -C 100 \
    --rt \
    -- \
    /usr/local/bin/v60-steam-loop -gamepadui -steamos3 -steamdeck -skipinitialbootstrap -noverifyfiles -nobootstrapperupdate -no-cef-sandbox

# When user exits Steam Deck Mode, seamlessly return to Plasma Mobile via detached transition
/usr/local/bin/v60-steam-boost off 2>/dev/null || true
sudo -n /usr/local/sbin/v60-session-switch desktop 2>/dev/null || true
exit 0
EOF
chown root:root /usr/local/bin/v60-gamemode-session
chmod 0755 /usr/local/bin/v60-gamemode-session

cat > /usr/share/wayland-sessions/v60-steamdeck.desktop <<'EOF'
[Desktop Entry]
Name=Steam Deck Mode (V60)
Comment=Standalone Valve ARM64 Steam Game Mode via gamescope DRM (maximum RAM & FPS)
Exec=/usr/local/bin/v60-gamemode-session
Type=Application
DesktopNames=gamescope
EOF
chmod 0644 /usr/share/wayland-sessions/v60-steamdeck.desktop

echo "=== 7. Install clean Desktop Launchers & remove old Armada desktop entry ==="
ICON_PATH="/usr/share/icons/hicolor/256x256/apps/armada-steam.png"
[ -f "$ICON_PATH" ] || ICON_PATH="steam"

cat > /usr/share/applications/v60-steam.desktop <<EOF
[Desktop Entry]
Name=Steam (V60)
Comment=Valve ARM64 Steam en gamescope 720p SDR
Exec=/usr/local/bin/v60-steam %U
Icon=${ICON_PATH}
Type=Application
Categories=Game;
Terminal=false
EOF
chmod 0644 /usr/share/applications/v60-steam.desktop

cat > /usr/share/applications/v60-gamemode.desktop <<EOF
[Desktop Entry]
Name=Modo Steam Deck
Comment=Cierra Plasma y entra en Steam Deck puro (maxima RAM y FPS)
Exec=sudo -n /usr/local/sbin/v60-session-switch gamemode
Icon=${ICON_PATH}
Type=Application
Categories=Game;System;
Terminal=false
EOF
chmod 0644 /usr/share/applications/v60-gamemode.desktop

rm -f /usr/share/applications/armada-steam.desktop

echo "=== 8. Clean Steam compatibilitytools.d & bogus Armada CompatToolMapping (preserve ALL games!) ==="
STEAM_DIR="${USER_HOME}/.local/share/Steam"
mkdir -p "${STEAM_DIR}/compatibilitytools.d"
rm -f "${STEAM_DIR}/compatibilitytools.d/lepton-armada"
rm -f "${STEAM_DIR}/compatibilitytools.d/proton-cachyos-11.0-arm64"
if [ -d "${V60_ROOT}/compat/proton-cachyos-11.0-arm64" ]; then
    ln -sfn "${V60_ROOT}/compat/proton-cachyos-11.0-arm64" "${STEAM_DIR}/compatibilitytools.d/proton-cachyos-11.0-arm64"
fi
chown -h "${USER_NAME}:${USER_NAME}" "${STEAM_DIR}/compatibilitytools.d/proton-cachyos-11.0-arm64" 2>/dev/null || true

# Clean bogus tool AppIDs that Armada forced into CompatToolMapping (fixes Steam assertion spam!)
python3 - "${STEAM_DIR}/config/config.vdf" <<'PY'
import pathlib, re, sys

p = pathlib.Path(sys.argv[1])
if not p.is_file():
    sys.exit(0)
text = p.read_text(encoding="utf-8", errors="replace")
# Remove bogus CompatToolMapping blocks for Valve Linux runtime/tool AppIDs
bogus_ids = ("1493710", "3029110", "3127680", "4183110", "4185400", "4427310", "4628740")
start = text.find('"CompatToolMapping"')
if start != -1:
    # Find matching closing brace of CompatToolMapping
    brace_open = text.find("{", start)
    depth = 0
    end = brace_open
    for i in range(brace_open, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                end = i + 1
                break
    block = text[start:end]
    orig_block = block
    for appid in bogus_ids:
        pattern = r'\n[ \t]*"' + appid + r'"[ \t]*\n[ \t]*\{[^}]*\}'
        block = re.sub(pattern, "", block)
    if block != orig_block:
        p.write_text(text[:start] + block + text[end:], encoding="utf-8")
        print("Cleaned bogus runtime AppIDs from CompatToolMapping in config.vdf")
    else:
        print("CompatToolMapping already clean")
PY
chown "${USER_NAME}:${USER_NAME}" "${STEAM_DIR}/config/config.vdf" 2>/dev/null || true

# Update Sekiro desktop shortcut to use /usr/local/bin/v60-steam
SEKIRO_DESKTOP="${USER_HOME}/.local/share/applications/Sekiro™ Shadows Die Twice.desktop"
if [ -f "$SEKIRO_DESKTOP" ]; then
    sed -i 's|Exec=/usr/local/bin/armada-steam|Exec=/usr/local/bin/v60-steam|g' "$SEKIRO_DESKTOP"
    chown "${USER_NAME}:${USER_NAME}" "$SEKIRO_DESKTOP"
fi

# Clean old Armada user-side junk & poisoned caches (NEVER touches steamapps or saves!)
rm -rf "${USER_HOME}/.fex-emu" \
       "${USER_HOME}/.cache/armada-fex" \
       "${USER_HOME}/.cache/armada-turnip" \
       "${USER_HOME}/.cache/mesa_shader_cache/"* \
       "${STEAM_DIR}/package/beta" 2>/dev/null || true

echo "=== 9. Enable persistent NTSYNC + gaming sysctl + block I/O tuning ==="
# CONFIG_NTSYNC=y is built into kernel #88+; only write modules-load if ntsync module exists
if modinfo ntsync >/dev/null 2>&1; then
    echo "ntsync" > /etc/modules-load.d/ntsync.conf
    chmod 0644 /etc/modules-load.d/ntsync.conf
else
    rm -f /etc/modules-load.d/ntsync.conf
fi
cat > /etc/udev/rules.d/99-ntsync.rules <<'EOF'
KERNEL=="ntsync", MODE="0666", TAG+="uaccess"
EOF
chmod 0644 /etc/udev/rules.d/99-ntsync.rules
modprobe ntsync 2>/dev/null || true

cat > /etc/sysctl.d/99-v60-gaming-perf.conf <<'EOF'
# Avoid premature kswapd/compaction frame-time spikes during gaming on 8 GB RAM
vm.watermark_boost_factor = 0
vm.watermark_scale_factor = 125
vm.compaction_proactiveness = 0
# Do not pin Cortex-A77 to 2.84 GHz for every RT audio/compositor thread (saves thermal budget for GPU)
kernel.sched_util_clamp_min_rt_default = 256
EOF
chmod 0644 /etc/sysctl.d/99-v60-gaming-perf.conf
sysctl --system >/dev/null 2>&1 || true

cat > /etc/udev/rules.d/60-v60-io-perf.rules <<'EOF'
# UFS 3.0 (sda): low-overhead scheduler; microSD (mmcblk0): 512 KB readahead for SteamLibrary streaming
ACTION=="add|change", KERNEL=="sda", ATTR{queue/scheduler}="kyber"
ACTION=="add|change", KERNEL=="mmcblk0", ATTR{queue/read_ahead_kb}="512"
EOF
chmod 0644 /etc/udev/rules.d/60-v60-io-perf.rules
[ -w /sys/block/sda/queue/scheduler ] && echo kyber > /sys/block/sda/queue/scheduler 2>/dev/null || true
[ -w /sys/block/mmcblk0/queue/read_ahead_kb ] && echo 512 > /sys/block/mmcblk0/queue/read_ahead_kb 2>/dev/null || true
udevadm control --reload-rules 2>/dev/null || true

# Use fast lz4 zram (4-5x lower CPU overhead than zstd during gaming swap bursts)
mkdir -p /etc/systemd/zram-generator.conf.d
cat > /etc/systemd/zram-generator.conf.d/99-steam.conf <<'EOF'
[zram0]
zram-size = ram
compression-algorithm = lz4
swap-priority = 100
EOF
chmod 0644 /etc/systemd/zram-generator.conf.d/99-steam.conf

echo "=== 10. Verify sudoers syntax ==="
visudo -cf /etc/sudoers.d/v60-session-switch

echo "=== DONE install-v60-steamdeck.sh ==="
