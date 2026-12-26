#!/usr/bin/env bash
set -euo pipefail

# Script idempotente de saneamiento y endurecimiento en vivo para LG V60 ThinQ (Mobian / Plasma Mobile 6)
# Corrige los hallazgos [LIVE-*] y [SEC-05/07/08/09] de la auditoría sin perder datos de usuario.
# Uso: sudo ./scripts/v60-repair-live.sh [--user mobian]

if [ "$(id -u)" -ne 0 ]; then
    echo "Ejecuta como root: sudo $0" >&2
    exit 1
fi

TARGET_USER="${SUDO_USER:-mobian}"
while [ $# -gt 0 ]; do
    case "$1" in
        --user) TARGET_USER="$2"; shift 2 ;;
        *) echo "Uso: sudo $0 [--user <usuario>]" >&2; exit 2 ;;
    esac
done
if [ "$TARGET_USER" = "root" ] && id -u mobian >/dev/null 2>&1; then
    TARGET_USER="mobian"
fi
TARGET_GROUP="$(id -gn "$TARGET_USER" 2>/dev/null || echo "$TARGET_USER")"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6 || true)"
[ -n "$TARGET_HOME" ] || TARGET_HOME="/home/$TARGET_USER"

echo "=== [1/7] Reparando permisos críticos del sistema (/usr, /opt/armada-gaming, $TARGET_HOME) ==="
chown root:root /usr /usr/lib /usr/lib/modules 2>/dev/null || true
if [ -d /usr/lib/modules ]; then
    chown -R root:root /usr/lib/modules
fi
if [ -d /opt/armada-gaming ]; then
    chown -R root:root /opt/armada-gaming
fi
rm -f /etc/ld.so.conf.d/armada-gaming.conf
ldconfig
for d in "$TARGET_HOME/.config/systemd" "$TARGET_HOME/.local/share/applications" "$TARGET_HOME/.local/share/plasma"; do
    [ -e "$d" ] && chown -R "$TARGET_USER:$TARGET_GROUP" "$d" || true
done

echo "=== [2/7] Limpiando symlinks rotos, scripts huérfanos y copias duplicadas ==="
rm -f /etc/systemd/system/multi-user.target.wants/v60-firmware-setup.service \
      /etc/systemd/system/multi-user.target.wants/v60-usb-net.service \
      /usr/local/sbin/v60-extract-fw.sh \
      /usr/local/sbin/v60-usb-net.sh \
      /usr/local/bin/v60_i18n.py \
      /etc/systemd/system/phosh.service.d/override.conf
# Restaurar el QuickSetting nativo de rotación de plasma-mobile solo si tiene el override legacy v60-autorotate-ctl o falta
QS_ROT_DIR="/usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.screenrotation"
if [ ! -f "$QS_ROT_DIR/contents/ui/main.qml" ] || \
   grep -q "v60-autorotate-ctl" "$QS_ROT_DIR/contents/ui/main.qml" 2>/dev/null; then
    if [ -f "$QS_ROT_DIR/contents/ui/main.qml.orig" ]; then
        mv -f "$QS_ROT_DIR/contents/ui/main.qml.orig" "$QS_ROT_DIR/contents/ui/main.qml"
        chown root:root "$QS_ROT_DIR/contents/ui/main.qml"
    else
        TMP_PM="$(mktemp -d /tmp/v60-pm-deb.XXXXXX)"
        if (cd "$TMP_PM" && apt-get download plasma-mobile >/dev/null 2>&1); then
            DEB_F="$(ls "$TMP_PM"/plasma-mobile_*.deb 2>/dev/null | head -n 1 || true)"
            if [ -n "$DEB_F" ]; then
                dpkg-deb -x "$DEB_F" "$TMP_PM/root"
                if [ -d "$TMP_PM/root$QS_ROT_DIR" ]; then
                    mkdir -p "$QS_ROT_DIR"
                    cp -af "$TMP_PM/root$QS_ROT_DIR/." "$QS_ROT_DIR/"
                    chown -R root:root "$QS_ROT_DIR"
                fi
            fi
        fi
        rm -rf "$TMP_PM"
    fi
fi

echo "=== [3/7] Creando grupo pipewire y asignando grupos al usuario $TARGET_USER ==="
getent group pipewire >/dev/null 2>&1 || groupadd -r pipewire
for grp in pipewire input video plugdev lpadmin netdev dialout; do
    if getent group "$grp" >/dev/null 2>&1; then
        usermod -aG "$grp" "$TARGET_USER" 2>/dev/null || true
    fi
done

echo "=== [4/7] Endureciendo Bluetooth (CVE-2023-45866), PAM, journald, sysctl y coredumps ==="
if [ -x /usr/local/sbin/v60-bt-printer-setup ]; then
    /usr/local/sbin/v60-bt-printer-setup || true
fi
if [ -f /etc/pam.d/kde-fingerprint ] && ! [ -f /usr/lib/aarch64-linux-gnu/security/pam_fprintd.so ]; then
    sed -i 's|pam_fprintd\.so.*|pam_deny.so|' /etc/pam.d/kde-fingerprint
fi
install -d -m 0755 /etc/systemd/journald.conf.d /etc/systemd/coredump.conf.d /etc/sysctl.d /etc/security/limits.d /etc/systemd/resolved.conf.d /etc/ssh/sshd_config.d
cat > /etc/systemd/journald.conf.d/99-v60-size-limit.conf <<'EOF'
[Journal]
SystemMaxUse=200M
RuntimeMaxUse=64M
EOF
cat > /etc/systemd/coredump.conf.d/99-v60-coredump.conf <<'EOF'
[Coredump]
Storage=none
ProcessSizeMax=0
EOF
cat > /etc/ssh/sshd_config.d/99-v60-hardening.conf <<'EOF'
X11Forwarding no
EOF
cat > /etc/sysctl.d/99-v60-hardening.conf <<'EOF'
kernel.kptr_restrict = 1
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
kernel.sysrq = 176
EOF
cat > /etc/security/limits.d/99-v60-nocoredump.conf <<'EOF'
* soft core 0
* hard core 0
EOF
cat > /etc/systemd/resolved.conf.d/99-v60-no-llmnr.conf <<'EOF'
[Resolve]
LLMNR=no
EOF
if [ -f /etc/default/regdomain ] && grep -qE '^REGDOMAIN=$' /etc/default/regdomain; then
    sed -i 's/^REGDOMAIN=$/REGDOMAIN=00/' /etc/default/regdomain
fi
if [ -f /etc/apt/sources.list ] && [ -f /etc/ssl/certs/ca-certificates.crt ]; then
    sed -i 's|http://deb.debian.org|https://deb.debian.org|g' /etc/apt/sources.list
fi
if [ -f /etc/fstab ] && ! awk '$2=="/"{print $4}' /etc/fstab | grep -q noatime; then
    cp -n /etc/fstab /etc/fstab.v60.bak 2>/dev/null || true
    sed -i 's|defaults,x-systemd.growfs|defaults,noatime,x-systemd.growfs|' /etc/fstab
fi
sysctl --system >/dev/null 2>&1 || true
if ! systemctl is-active --quiet ssh.socket 2>/dev/null; then
    systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || true
fi

echo "=== [5/7] Desactivando servicios innecesarios o conflictivos (saned, power-profiles-daemon, baloo) ==="
for unit in saned.socket saned.service power-profiles-daemon.service; do
    systemctl disable --now "$unit" 2>/dev/null || true
    systemctl mask "$unit" 2>/dev/null || true
done
systemctl restart systemd-journald systemd-resolved 2>/dev/null || true

if command -v kwriteconfig6 >/dev/null 2>&1; then
    su -s /bin/sh "$TARGET_USER" -c 'kwriteconfig6 --file baloofilerc --group "Basic Settings" --key Indexing-Enabled false' 2>/dev/null || true
fi

echo "=== [6/7] Protegiendo panel OLED en powerdevilrc (apagado automático si estaba en 0) ==="
PDRC="$TARGET_HOME/.config/powerdevilrc"
if [ -f "$PDRC" ] && grep -q "TurnOffDisplayWhenIdle=false" "$PDRC"; then
    cp -n "$PDRC" "${PDRC}.v60.bak" 2>/dev/null || true
    python3 - "$PDRC" <<'PY'
import sys
p = sys.argv[1]
txt = open(p, "r", encoding="utf-8").read()
txt = txt.replace("DimDisplayWhenIdle=false", "DimDisplayWhenIdle=true")
txt = txt.replace("DimDisplayIdleTimeoutSec=0", "DimDisplayIdleTimeoutSec=60")
txt = txt.replace("TurnOffDisplayWhenIdle=false", "TurnOffDisplayWhenIdle=true")
txt = txt.replace("TurnOffDisplayIdleTimeoutSec=0", "TurnOffDisplayIdleTimeoutSec=120")
open(p, "w", encoding="utf-8").write(txt)
PY
    chown "$TARGET_USER:$TARGET_GROUP" "$PDRC"
fi

echo "=== [7/8] Corrigiendo perfiles Wi-Fi guardados a powersave=2 ==="
for nmc in /etc/NetworkManager/system-connections/*.nmconnection; do
    [ -f "$nmc" ] && sed -i 's/^powersave=3$/powersave=2/' "$nmc"
done

echo "=== [8/8] Saneando Armada Gaming, Steam symlinks, apt-daily, keyboard y hals.conf ==="
# [LIVE-28] Corregir rutas rotas de Armada OS en Mobian
if [ -f /opt/armada-gaming/armada-lib/armada_perf.py ]; then
    sed -i 's|/usr/libexec/armada/device-env|/opt/armada-gaming/armada-libexec/device-env|g' /opt/armada-gaming/armada-lib/armada_perf.py
fi
if [ -f /opt/armada-gaming/armada-lib/armada_os.py ]; then
    sed -i 's|/usr/libexec/armada/armada-update|/bin/true|g; s|/usr/libexec/armada/armada-select-branch|/bin/true|g' /opt/armada-gaming/armada-lib/armada_os.py
    python3 - /opt/armada-gaming/armada-lib/armada_os.py <<'PYEOF'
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
if [ -f /usr/local/bin/armada-boost ] || [ -d /opt/armada-gaming ]; then
    cat > /usr/local/bin/armada-boost <<'BOOST'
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
    chmod 0755 /usr/local/bin/armada-boost
fi
# Sincronizar udev power-profile filtrado y profile.d limpios si se ejecuta desde el repositorio
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [ -f "$REPO_ROOT/userspace/udev/80-v60-power-profile.rules" ]; then
    install -m 0644 "$REPO_ROOT/userspace/udev/80-v60-power-profile.rules" /etc/udev/rules.d/80-v60-power-profile.rules
    udevadm control --reload-rules 2>/dev/null || true
fi
for pf in turnip-gaming.sh xbox-sdl2.sh; do
    if [ -f "$REPO_ROOT/userspace/profile.d/$pf" ]; then
        install -m 0644 "$REPO_ROOT/userspace/profile.d/$pf" "/etc/profile.d/$pf"
    fi
done
# [LIVE-15] & [LIVE-23] Limpiar enlaces corruptos con contrabarras de Windows y permisos en Steam
if [ -d "$TARGET_HOME/.local/share/Steam" ]; then
    find "$TARGET_HOME/.local/share/Steam" -maxdepth 1 -name '*\\*' -delete 2>/dev/null || true
fi
if [ -d "$TARGET_HOME/.steam" ]; then
    rm -f "$TARGET_HOME/.steam/steam.pid" "$TARGET_HOME/.steam/steam.pipe"
    chmod 0644 "$TARGET_HOME/.steam/registry.vdf" "$TARGET_HOME/.steam/exportedsettings.json" 2>/dev/null || true
fi
# [LIVE-25] Desactivar actualizaciones desatendidas en Debian rolling forky/sid
for unit in apt-daily.timer apt-daily-upgrade.timer; do
    systemctl disable --now "$unit" 2>/dev/null || true
done
# [LIVE-26] Teclado consola en español
if [ -f /etc/default/keyboard ]; then
    sed -i 's/^XKBLAYOUT="us"/XKBLAYOUT="es"/' /etc/default/keyboard
fi
# [LIVE-22] Retirar sensors.sar.so no soportado y asegurar salto de línea final en hals.conf
if [ -f /usr/share/qcom/hals.conf ]; then
    sed -i '/sensors\.sar\.so/d' /usr/share/qcom/hals.conf
    sed -i -e '$a\' /usr/share/qcom/hals.conf
fi
# [LIVE-05] Habilitar guardado periódico del reloj RTC cada 15 min
systemctl enable --now v60-rtc-save.timer 2>/dev/null || true

echo "Saneamiento en vivo completado. Reinicia o recarga servicios para aplicar todos los cambios."
