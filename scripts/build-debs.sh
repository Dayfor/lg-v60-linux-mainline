#!/usr/bin/env bash
set -euo pipefail

# Build Debian (.deb) packages for LG V60 ThinQ 5G (timelm) Mobian userspace.
# Intended to be run on Debian/Mobian (or any host with dpkg-deb).

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${1:-$REPO_ROOT/debs-out}"
PKG_VER="${PKG_VER:-4.0.0}"
ARCH="${ARCH:-arm64}"

if ! command -v dpkg-deb >/dev/null 2>&1; then
    echo "ERROR: dpkg-deb not found. Run this script on Mobian/Debian or install dpkg." >&2
    exit 1
fi

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$OUT_DIR"

copy_if() {
    local src="$1" dst="$2" mode="${3:-}"
    if [ -e "$src" ]; then
        mkdir -p "$(dirname "$dst")"
        cp -a "$src" "$dst"
        [ -n "$mode" ] && chmod "$mode" "$dst"
    fi
}

# -----------------------------------------------------------------------------
# 1. lg-v60-userspace
# -----------------------------------------------------------------------------
P1="$STAGE/lg-v60-userspace"
mkdir -p "$P1/DEBIAN"

for f in v60-thermal-manager.sh v60-perf v60-scale v60-dp-mode v60-hdmi-dock v60-audio-ctl v60-jack-switch v60-lte-data.sh v60-nfc-ctl; do
    copy_if "$REPO_ROOT/userspace/bin/$f" "$P1/usr/local/bin/$f" 755
done
copy_if "$REPO_ROOT/scripts/v60-verify-live.sh" "$P1/usr/local/bin/v60-verify-live.sh" 755
copy_if "$REPO_ROOT/scripts/v60-verify-boot.sh" "$P1/usr/local/bin/v60-verify-boot.sh" 755

for f in v60-power-tune v60-power-profile; do
    copy_if "$REPO_ROOT/userspace/sbin/$f" "$P1/usr/local/sbin/$f" 755
done

for d in systemd/system systemd/user udev sysctl.d modules-load.d networkmanager pipewire wireplumber sudoers; do
    [ -d "$REPO_ROOT/userspace/$d" ] || continue
    case "$d" in
        systemd/system)   DST="$P1/etc/systemd/system" ;;
        systemd/user)     DST="$P1/etc/systemd/user" ;;
        udev)             DST="$P1/etc/udev/rules.d" ;;
        sysctl.d)         DST="$P1/etc/sysctl.d" ;;
        modules-load.d)   DST="$P1/etc/modules-load.d" ;;
        networkmanager)   DST="$P1/etc/NetworkManager/conf.d" ;;
        pipewire)         DST="$P1/etc/pipewire" ;;
        wireplumber)      DST="$P1/etc/wireplumber" ;;
        sudoers)          DST="$P1/etc/sudoers.d" ;;
    esac
    mkdir -p "$DST"
    cp -a "$REPO_ROOT/userspace/$d/." "$DST/"
done

if [ -d "$REPO_ROOT/userspace/alsa-ucm2" ]; then
    mkdir -p "$P1/usr/share/alsa/ucm2"
    cp -a "$REPO_ROOT/userspace/alsa-ucm2/." "$P1/usr/share/alsa/ucm2/"
fi

cat > "$P1/DEBIAN/control" <<EOF
Package: lg-v60-userspace
Version: $PKG_VER
Section: misc
Priority: optional
Architecture: $ARCH
Maintainer: LG V60 Mainline Maintainers
Description: Core userspace configs, thermal manager, udev, audio UCM2 and services for LG V60 (timelm)
EOF

cat > "$P1/DEBIAN/preinst" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = "install" ] || [ "$1" = "upgrade" ]; then
    UCM="/usr/share/alsa/ucm2/conf.d/sm8250/LG V60 ThinQ.conf"
    if [ -e "$UCM" ] && ! dpkg-divert --list "$UCM" | grep -q "lg-v60-userspace"; then
        dpkg-divert --package lg-v60-userspace --add --rename --divert "${UCM}.distrib" "$UCM" || true
    fi
fi
EOF
chmod 755 "$P1/DEBIAN/preinst"

cat > "$P1/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = "remove" ] || [ "$1" = "purge" ]; then
    UCM="/usr/share/alsa/ucm2/conf.d/sm8250/LG V60 ThinQ.conf"
    if dpkg-divert --list "$UCM" | grep -q "lg-v60-userspace"; then
        dpkg-divert --package lg-v60-userspace --remove --rename "$UCM" || true
    fi
fi
EOF
chmod 755 "$P1/DEBIAN/postrm"

cat > "$P1/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ -d /run/systemd/system ]; then
    systemctl daemon-reload >/dev/null 2>&1 || true
fi
EOF
chmod 755 "$P1/DEBIAN/postinst"

dpkg-deb --build --root-owner-group "$P1" "$OUT_DIR/lg-v60-userspace_${PKG_VER}_${ARCH}.deb"

# -----------------------------------------------------------------------------
# 2. lg-v60-plasma-tweaks
# -----------------------------------------------------------------------------
P2="$STAGE/lg-v60-plasma-tweaks"
mkdir -p "$P2/DEBIAN"

copy_if "$REPO_ROOT/userspace/bin/v60-first-boot-wizard.py" "$P2/usr/local/bin/v60-first-boot-wizard.py" 755
copy_if "$REPO_ROOT/userspace/applications/system/v60-first-boot.desktop" "$P2/usr/share/applications/v60-first-boot.desktop" 644
if [ -d "$REPO_ROOT/userspace/plasma/quicksettings" ]; then
    mkdir -p "$P2/usr/share/plasma/quicksettings"
    for qs in "$REPO_ROOT"/userspace/plasma/quicksettings/org.kde.plasma.quicksetting.*; do
        [ -d "$qs" ] && cp -a "$qs" "$P2/usr/share/plasma/quicksettings/"
    done
fi

cat > "$P2/DEBIAN/control" <<EOF
Package: lg-v60-plasma-tweaks
Version: $PKG_VER
Section: misc
Priority: optional
Architecture: all
Depends: lg-v60-userspace
Maintainer: LG V60 Mainline Maintainers
Description: Plasma Mobile 6 quick settings and first-boot GUI wizard for LG V60 (timelm)
EOF

dpkg-deb --build --root-owner-group "$P2" "$OUT_DIR/lg-v60-plasma-tweaks_${PKG_VER}_all.deb"

# -----------------------------------------------------------------------------
# 3. lg-v60-apps
# -----------------------------------------------------------------------------
P3="$STAGE/lg-v60-apps"
mkdir -p "$P3/DEBIAN"

if [ -d "$REPO_ROOT/userspace/lib/python" ]; then
    mkdir -p "$P3/usr/local/lib/python"
    cp -a "$REPO_ROOT/userspace/lib/python/." "$P3/usr/local/lib/python/"
fi
for f in v60-telemetry.py v60-camera.py v60-nav-config.py v60-nav-backd.py \
         v60-app-manager.py v60-mouse-config.py mouse_touch.py v60-float-hub.py \
         v60-float-hubd.py v60-display-ctl.py v60-mouse-close-pill; do
    copy_if "$REPO_ROOT/userspace/bin/$f" "$P3/usr/local/bin/$f" 755
done

cat > "$P3/DEBIAN/control" <<EOF
Package: lg-v60-apps
Version: $PKG_VER
Section: misc
Priority: optional
Architecture: all
Depends: lg-v60-userspace
Maintainer: LG V60 Mainline Maintainers
Description: Optional V60 desktop/mobile companion apps (telemetry, camera, nav, float hub, DisplayPort)
EOF

dpkg-deb --build --root-owner-group "$P3" "$OUT_DIR/lg-v60-apps_${PKG_VER}_all.deb"

# -----------------------------------------------------------------------------
# 4. lg-v60-kernel (optional — built when KERNEL_RELEASE_DIR is provided)
# -----------------------------------------------------------------------------
KERNEL_RELEASE_DIR="${KERNEL_RELEASE_DIR:-}"
if [ -n "$KERNEL_RELEASE_DIR" ] && [ -f "$KERNEL_RELEASE_DIR/kernel-modules-7.2.0-timelm.tar.zst" ]; then
    P4="$STAGE/lg-v60-kernel"
    mkdir -p "$P4/DEBIAN" "$P4/boot/v60"
    tar --zstd -xf "$KERNEL_RELEASE_DIR/kernel-modules-7.2.0-timelm.tar.zst" -C "$P4"
    for kf in boot.img Image.gz sm8250-lge-timelm.dtb dtbo.img vbmeta.img; do
        [ -f "$KERNEL_RELEASE_DIR/$kf" ] && cp -f "$KERNEL_RELEASE_DIR/$kf" "$P4/boot/v60/"
    done
    cat > "$P4/DEBIAN/control" <<EOF
Package: lg-v60-kernel
Version: $PKG_VER
Section: kernel
Priority: optional
Architecture: $ARCH
Maintainer: LG V60 Mainline Maintainers
Description: Linux 7.2 mainline kernel images and signed modules for LG V60 ThinQ 5G (timelm)
EOF
    cat > "$P4/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
depmod -a 7.2.0 >/dev/null 2>&1 || true
EOF
    chmod 755 "$P4/DEBIAN/postinst"
    dpkg-deb --build --root-owner-group "$P4" "$OUT_DIR/lg-v60-kernel_${PKG_VER}_${ARCH}.deb"
fi

ls -lh "$OUT_DIR"/*.deb
