#!/usr/bin/env bash
set -euo pipefail

# Extrae automáticamente los blobs propietarios y el registro SLPI desde la ranura
# Android stock (por defecto slot A: vendor_a / super + modem_a) en modo solo lectura,
# sin necesidad de descargar un KDZ externo ni tocar particiones únicas (modemst/persist).

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="$REPO_DIR/docs/FIRMWARE_MANIFEST.txt"
STOCK_SLOT="a"
FORCE=0

while [ $# -gt 0 ]; do
    case "$1" in
        --slot)
            shift; STOCK_SLOT="${1:-a}"; shift ;;
        --force)
            FORCE=1; shift ;;
        --help|-h)
            echo "Uso: sudo $0 [--slot a|b] [--force]"
            exit 0 ;;
        *)
            echo "Opción desconocida: $1" >&2; exit 2 ;;
    esac
done

if [ "$(id -u)" -ne 0 ]; then
    echo "Ejecuta este script como root en el LG V60: sudo $0" >&2
    exit 1
fi

FW_DST="/lib/firmware/qcom/sm8250/lge/timelm"
SKIP_MAIN_EXTRACT=0
if [ "$FORCE" -eq 0 ] && [ -s "$FW_DST/adsp.mdt" ] && [ -s "$FW_DST/a650_sqe.fw" ] && [ -d /usr/share/qcom/sensors ]; then
    echo "Blobs base ya presentes en $FW_DST (verificando sensores sns y EFS de módem...)."
    SKIP_MAIN_EXTRACT=1
fi

if [ "$SKIP_MAIN_EXTRACT" -eq 0 ]; then

TMP_BASE="$(mktemp -d /tmp/v60-stock-fw.XXXXXX)"
MNT_VENDOR="$TMP_BASE/vendor"
MNT_MODEM="$TMP_BASE/modem"
mkdir -p "$MNT_VENDOR" "$MNT_MODEM" "$FW_DST" /usr/share/qcom

DM_CREATED=()
cleanup() {
    umount "$MNT_VENDOR" 2>/dev/null || true
    umount "$MNT_MODEM" 2>/dev/null || true
    for dm in "${DM_CREATED[@]}"; do
        dmsetup remove "$dm" 2>/dev/null || true
    done
    rm -rf "$TMP_BASE"
}
trap cleanup EXIT

find_part() {
    local label="$1"
    for p in "/dev/disk/by-partlabel/$label" "/dev/mapper/$label"; do
        [ -b "$p" ] && { echo "$p"; return 0; }
    done
    return 1
}

VENDOR_DEV=""
if VENDOR_DEV="$(find_part "vendor_${STOCK_SLOT}")"; then
    echo "Partición directa encontrada: $VENDOR_DEV"
elif SUPER_DEV="$(find_part "super")"; then
    echo "Partición dinámica 'super' detectada ($SUPER_DEV); mapeando vendor_${STOCK_SLOT}..."
    if command -v parse-android-dynparts >/dev/null 2>&1 && command -v dmsetup >/dev/null 2>&1; then
        while IFS= read -r line; do
            name="$(echo "$line" | awk '{print $1}')"
            table="$(echo "$line" | cut -d' ' -f2-)"
            if [ "$name" = "vendor_${STOCK_SLOT}" ]; then
                dmsetup create --readonly "v60_stock_vendor_${STOCK_SLOT}" --table "$table"
                DM_CREATED+=("v60_stock_vendor_${STOCK_SLOT}")
                VENDOR_DEV="/dev/mapper/v60_stock_vendor_${STOCK_SLOT}"
                break
            fi
        done < <(parse-android-dynparts "$SUPER_DEV" 2>/dev/null || true)
    elif command -v lpunpack >/dev/null 2>&1; then
        lpunpack --part="vendor_${STOCK_SLOT}" "$SUPER_DEV" "$TMP_BASE"
        VENDOR_DEV="$TMP_BASE/vendor_${STOCK_SLOT}.img"
    fi
fi

if [ -z "$VENDOR_DEV" ] || [ ! -e "$VENDOR_DEV" ]; then
    echo "Aviso: no se localizó vendor_${STOCK_SLOT} ni partición super legible en este entorno." >&2
    exit 1
fi

mount -o ro,noload "$VENDOR_DEV" "$MNT_VENDOR" 2>/dev/null || mount -o ro "$VENDOR_DEV" "$MNT_VENDOR"

MODEM_DEV=""
if MODEM_DEV="$(find_part "modem_${STOCK_SLOT}")"; then
    mount -o ro "$MODEM_DEV" "$MNT_MODEM" 2>/dev/null || true
fi

echo "Extrayendo blobs desde slot ${STOCK_SLOT} (solo lectura, sin datos personales)..."
COPIED=0
while IFS= read -r target; do
    [[ "$target" =~ ^#.*$ || -z "$target" ]] && continue
    rel=""
    if [[ "$target" == /lib/firmware/qcom/sm8250/lge/timelm/* ]]; then
        rel="${target#/lib/firmware/qcom/sm8250/lge/timelm/}"
        for src in \
            "$MNT_VENDOR/firmware/$rel" \
            "$MNT_VENDOR/firmware_mnt/image/$rel" \
            "$MNT_MODEM/image/$rel" \
            "$MNT_VENDOR/etc/firmware/$rel"; do
            if [ -f "$src" ]; then
                install -D -m 0644 "$src" "$target"
                COPIED=$((COPIED + 1))
                break
            fi
        done
    elif [[ "$target" == /usr/share/qcom/* ]]; then
        rel="${target#/usr/share/qcom/}"
        for src in \
            "$MNT_VENDOR/etc/$rel" \
            "$MNT_VENDOR/etc/sensors/$rel"; do
            if [ -f "$src" ]; then
                install -D -m 0644 "$src" "$target"
                COPIED=$((COPIED + 1))
                break
            fi
        done
    fi
done < "$MANIFEST"

# Copiar también configuraciones estáticas completas de sensores SLPI si existen en vendor
if [ -d "$MNT_VENDOR/etc/sensors" ]; then
    mkdir -p /usr/share/qcom/sensors
    cp -rn "$MNT_VENDOR/etc/sensors/"* /usr/share/qcom/sensors/ 2>/dev/null || true
fi

echo "Extracción base completada: $COPIED archivos copiados desde slot ${STOCK_SLOT}."
fi # SKIP_MAIN_EXTRACT

# Extraer siempre (idempotente, solo lectura) los 166 registros de fábrica de sensores desde la partición 'sns'
if [ -b /dev/disk/by-partlabel/sns ]; then
    MNT_SNS="$(mktemp -d /tmp/v60-sns-ro.XXXXXX)"
    if mount -o ro,noatime /dev/disk/by-partlabel/sns "$MNT_SNS" 2>/dev/null; then
        mkdir -p /usr/share/qcom/sensors/registry/registry /usr/share/qcom/registry/registry
        if [ -d "$MNT_SNS/sensors/registry/registry" ]; then
            cp -a "$MNT_SNS/sensors/registry/registry/." /usr/share/qcom/sensors/registry/registry/
            cp -a "$MNT_SNS/sensors/registry/registry/." /usr/share/qcom/registry/registry/
            echo "Registros de fábrica de sensores (sns) sincronizados: $(ls /usr/share/qcom/sensors/registry/registry/ | wc -l) archivos."
        fi
        if [ -f "$MNT_SNS/sensors/registry/sns_reg_version" ]; then
            install -m 0644 "$MNT_SNS/sensors/registry/sns_reg_version" /usr/share/qcom/sensors/registry/sns_reg_version
            install -m 0644 "$MNT_SNS/sensors/registry/sns_reg_version" /usr/share/qcom/registry/sns_reg_version
        fi
        if [ -f "$MNT_SNS/sensors/sensors_list.txt" ]; then
            install -m 0644 "$MNT_SNS/sensors/sensors_list.txt" /usr/share/qcom/sensors/sensors_list.txt
        fi
        if [ -d "$MNT_SNS/sensors/registry/config" ]; then
            mkdir -p /usr/share/qcom/sensors/registry/config
            cp -an "$MNT_SNS/sensors/registry/config/." /usr/share/qcom/sensors/registry/config/ 2>/dev/null || true
        fi
        umount "$MNT_SNS" 2>/dev/null || true
    fi
    rmdir "$MNT_SNS" 2>/dev/null || true
fi
mkdir -p /mnt/vendor
ln -sfn /usr/share/qcom /mnt/vendor/sns
if id -u fastrpc >/dev/null 2>&1; then
    chown -R fastrpc:fastrpc /usr/share/qcom
fi

# Extraer siempre (idempotente, solo lectura) blobs Sahara + EFS reales de 2 MB para el módem 5G SDX55M
mkdir -p /lib/firmware/qcom/sdx55m
for part in "modem_${STOCK_SLOT}" modem_b modem_a; do
    if [ -b "/dev/disk/by-partlabel/$part" ]; then
        MNT_SDX="$(mktemp -d /tmp/v60-sdx55-ro.XXXXXX)"
        if mount -o ro,noatime "/dev/disk/by-partlabel/$part" "$MNT_SDX" 2>/dev/null; then
            if [ -d "$MNT_SDX/image/sdx55m" ]; then
                cp -an "$MNT_SDX/image/sdx55m/." /lib/firmware/qcom/sdx55m/ 2>/dev/null || true
            fi
            umount "$MNT_SDX" 2>/dev/null || true
            rmdir "$MNT_SDX" 2>/dev/null || true
            break
        fi
        rmdir "$MNT_SDX" 2>/dev/null || true
    fi
done
for n in 1 2 3; do
    src="/dev/disk/by-partlabel/mdm1m9kefs${n}"
    dst="/lib/firmware/qcom/sdx55m/efs${n}.bin"
    sz=0
    [ -f "$dst" ] && sz="$(stat -c%s "$dst" 2>/dev/null || echo 0)"
    if [ -b "$src" ] && { [ "$FORCE" -eq 1 ] || [ "$sz" -lt 100000 ]; }; then
        dd if="$src" of="$dst" bs=1M status=none
        chmod 0600 "$dst"
        echo "EFS real extraído (solo lectura): $dst ($(stat -c%s "$dst") bytes)"
    elif [ -f "$dst" ]; then
        chmod 0600 "$dst"
    fi
done
