#!/usr/bin/env bash
set -euo pipefail
<<<<<<< HEAD

usage() {
    cat <<'EOF'
Uso:
  flash-rom.sh [--release-dir <dir>] [--slot <a|b>] [--flash-userdata] [--no-recovery] [--yes] [--no-reboot] [--dry-run]

Flashea el LG V60 ThinQ (timelm) por fastboot como una ROM estándar:
  1. Verifica SHA256SUMS.txt si existe en --release-dir
  2. Flashea vbmeta_<slot>, dtbo_<slot> y boot_<slot>
  3. Flashea recovery_<slot> automáticamente si existe recovery.img (omitir con --no-recovery)
  4. Opcionalmente flashea rootfs.img en 'userdata' (/dev/sda28) con --flash-userdata
  5. Activa la ranura seleccionada y reinicia
EOF
}

RELEASE_DIR="."
SLOT="b"
FLASH_USERDATA=0
FLASH_RECOVERY=1
ASSUME_YES=0
DO_REBOOT=1
DRY_RUN=0

while [ "$#" -gt 0 ]; do
    case "$1" in
        --release-dir) RELEASE_DIR="$2"; shift 2 ;;
        --slot) SLOT="$2"; shift 2 ;;
        --flash-userdata) FLASH_USERDATA=1; shift ;;
        --no-recovery) FLASH_RECOVERY=0; shift ;;
        --yes) ASSUME_YES=1; shift ;;
        --no-reboot) DO_REBOOT=0; shift ;;
        --dry-run) DRY_RUN=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Opción desconocida: $1"; usage; exit 1 ;;
    esac
done

case "$SLOT" in
    a|b) ;;
    *) echo "ERROR: --slot debe ser 'a' o 'b' (recibido: $SLOT)"; exit 1 ;;
esac

for req in boot.img dtbo.img vbmeta.img; do
    if [ ! -f "$RELEASE_DIR/$req" ]; then
        echo "ERROR: Falta $RELEASE_DIR/$req"
        exit 1
    fi
done

if [ "$FLASH_USERDATA" -eq 1 ] && [ ! -f "$RELEASE_DIR/rootfs.img" ]; then
    echo "ERROR: Se pidió --flash-userdata pero no existe $RELEASE_DIR/rootfs.img"
    exit 1
fi

run_fb() {
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[DRY-RUN] fastboot $*"
    else
        fastboot "$@"
    fi
}

if [ -f "$RELEASE_DIR/SHA256SUMS.txt" ]; then
    echo "=== Verificando sumas SHA256 ==="
    (cd "$RELEASE_DIR" && sha256sum -c SHA256SUMS.txt)
fi

if [ "$DRY_RUN" -eq 0 ]; then
    if ! fastboot devices | grep -q .; then
        echo "ERROR: No se detectó ningún dispositivo en modo fastboot."
        echo "Conecta el LG V60 en modo bootloader/fastbootd e inténtalo de nuevo."
        exit 1
    fi
fi

if [ "$FLASH_USERDATA" -eq 1 ] && [ "$ASSUME_YES" -eq 0 ] && [ "$DRY_RUN" -eq 0 ]; then
    echo "ADVERTENCIA: --flash-userdata sobrescribirá la partición 'userdata' (/dev/sda28) del LG V60."
    read -r -p "Escribe 'SI' para continuar: " confirm
    if [ "$confirm" != "SI" ]; then
        echo "Cancelado."
        exit 1
    fi
fi

echo "=== Flasheando ranura $SLOT en LG V60 ==="
run_fb --disable-verity --disable-verification flash "vbmeta_${SLOT}" "$RELEASE_DIR/vbmeta.img"
run_fb flash "dtbo_${SLOT}" "$RELEASE_DIR/dtbo.img"
run_fb flash "boot_${SLOT}" "$RELEASE_DIR/boot.img"

if [ "$FLASH_RECOVERY" -eq 1 ] && [ -f "$RELEASE_DIR/recovery.img" ]; then
    run_fb flash "recovery_${SLOT}" "$RELEASE_DIR/recovery.img"
fi

if [ "$FLASH_USERDATA" -eq 1 ]; then
    echo "=== Flasheando rootfs.img en userdata ==="
    run_fb flash userdata "$RELEASE_DIR/rootfs.img"
fi

run_fb set_active "$SLOT"

if [ "$DO_REBOOT" -eq 1 ]; then
    run_fb reboot
fi

echo "Flasheo completado."
=======
usage() { echo "Uso: flash-rom.sh [--release-dir <dir>] [--slot <a|b>] [--flash-userdata] [--no-recovery] [--yes] [--no-reboot] [--dry-run]"; }
RELEASE_DIR="." SLOT="b" FLASH_USERDATA=0 FLASH_RECOVERY=1 ASSUME_YES=0 DO_REBOOT=1 DRY_RUN=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        --release-dir) RELEASE_DIR="$2"; shift 2 ;; --slot) SLOT="$2"; shift 2 ;; --flash-userdata) FLASH_USERDATA=1; shift ;;
        --no-recovery) FLASH_RECOVERY=0; shift ;; --yes) ASSUME_YES=1; shift ;; --no-reboot) DO_REBOOT=0; shift ;; --dry-run) DRY_RUN=1; shift ;;
        *) usage; exit 1 ;;
    esac
done
case "$SLOT" in a|b) ;; *) echo "ERROR: --slot debe ser 'a' o 'b'"; exit 1 ;; esac
for req in boot.img dtbo.img vbmeta.img; do [ -f "$RELEASE_DIR/$req" ] || { echo "ERROR: Falta $RELEASE_DIR/$req"; exit 1; }; done
[ -f "$RELEASE_DIR/SHA256SUMS.txt" ] && (cd "$RELEASE_DIR" && sha256sum --ignore-missing -c SHA256SUMS.txt)
if [ "$FLASH_USERDATA" -eq 1 ] && [ ! -f "$RELEASE_DIR/rootfs.img" ]; then
    compgen -G "$RELEASE_DIR/rootfs.img.part*" >/dev/null || { echo "ERROR: Falta rootfs.img"; exit 1; }
    cat "$RELEASE_DIR"/rootfs.img.part* > "$RELEASE_DIR/rootfs.img"
fi
run_fb() { [ "$DRY_RUN" -eq 1 ] && echo "[DRY-RUN] fastboot $*" || fastboot "$@"; }
[ "$DRY_RUN" -eq 0 ] && { fastboot devices | grep -q . || { echo "ERROR: Sin dispositivo fastboot."; exit 1; }; }
if [ "$FLASH_USERDATA" -eq 1 ] && [ "$ASSUME_YES" -eq 0 ] && [ "$DRY_RUN" -eq 0 ]; then
    read -r -p "Sobrescribir 'userdata' (/dev/sda28)? Escribe 'SI': " confirm; [ "$confirm" = "SI" ] || exit 1
fi
run_fb --disable-verity --disable-verification flash "vbmeta_${SLOT}" "$RELEASE_DIR/vbmeta.img"
run_fb flash "dtbo_${SLOT}" "$RELEASE_DIR/dtbo.img"
run_fb flash "boot_${SLOT}" "$RELEASE_DIR/boot.img"
[ "$FLASH_RECOVERY" -eq 1 ] && [ -f "$RELEASE_DIR/recovery.img" ] && run_fb flash "recovery_${SLOT}" "$RELEASE_DIR/recovery.img"
[ "$FLASH_USERDATA" -eq 1 ] && run_fb flash userdata "$RELEASE_DIR/rootfs.img"
run_fb set_active "$SLOT"
[ "$DO_REBOOT" -eq 1 ] && run_fb reboot
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
