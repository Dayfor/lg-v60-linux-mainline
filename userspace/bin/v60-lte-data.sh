#!/bin/bash
# LG V60 ThinQ 5G (SM8250 / SDX55M) — Direct QMI LTE IPv6 Data Helper
# Workaround while ModemManager 1.24.2 lacks mhi_net QMI data support.
#
# Usage:
#   sudo v60-lte-data.sh start <apn> [qrtr_node]
#   sudo v60-lte-data.sh stop
#   sudo v60-lte-data.sh status
set -u

STATE_FILE="/run/v60-lte-data.state"
PARENT_IF="mhi_hwip0"
RMNET_IF="rmnet0"
MUX_ID="1"
EP_IFACE="4"

require_root() {
    if [ "$(id -u)" -ne 0 ]; then
        echo "E: Must run as root." >&2
        exit 1
    fi
}

cleanup_rules() {
    ip6tables -D OUTPUT -o "$RMNET_IF" -j ACCEPT 2>/dev/null || true
    ip6tables -D INPUT -i "$RMNET_IF" -j ACCEPT 2>/dev/null || true
}

cmd_stop() {
    require_root
    local DEV="" CID="" PKT=""
    if [ -f "$STATE_FILE" ]; then
        # shellcheck disable=SC1090
        source "$STATE_FILE"
    fi

    cleanup_rules

    if [ -n "$DEV" ] && [ -n "$CID" ]; then
        if [ -n "$PKT" ]; then
            qmicli -p -d "$DEV" --client-cid="$CID" --client-no-release-cid \
                --wds-stop-network="$PKT" >/dev/null 2>&1 || true
        fi
        qmicli -p -d "$DEV" --client-cid="$CID" --wds-noop >/dev/null 2>&1 || true
    fi

    ip link delete "$RMNET_IF" 2>/dev/null || true
    ip link set "$PARENT_IF" down 2>/dev/null || true
    rm -f "$STATE_FILE"
    echo "I: LTE data stopped."
}

cmd_start() {
    require_root
    local APN="${1:-}"
    local NODE="${2:-3}"
    local DEV="qrtr://${NODE}"

    if [ -z "$APN" ] && [ -r /etc/v60-lte-apn ]; then
        APN=$(head -n 1 /etc/v60-lte-apn | tr -d '[:space:]')
    fi

    if [ -z "$APN" ]; then
        echo "Usage: $0 start <apn> [qrtr_node]  (or set /etc/v60-lte-apn)" >&2
        exit 1
    fi

    if [ -f "$STATE_FILE" ]; then
        echo "I: Existing session found, stopping first..."
        cmd_stop
    fi

    # Configure QMAP raw-ip on PCIe endpoint 4 (mhi_hwip0)
    qmicli -p -d "$DEV" --wda-set-data-format="link-layer-protocol=raw-ip,ul-protocol=qmap,dl-protocol=qmap,dl-max-datagrams=32,dl-datagram-max-size=16384,ep-type=pcie,ep-iface-number=${EP_IFACE}" >/dev/null

    # Raise parent MTU so rmnet0 (4-byte QMAP header) supports full 1500 MTU
    ip link set "$PARENT_IF" mtu 16384 up
    ip link add link "$PARENT_IF" name "$RMNET_IF" type rmnet mux_id "$MUX_ID"
    ip link set "$RMNET_IF" mtu 1500 up

    local CID
    CID=$(qmicli -p -d "$DEV" --client-no-release-cid --wds-noop 2>&1 | sed -n "s/.*CID: '\([0-9]*\)'.*/\1/p")
    if [ -z "$CID" ]; then
        echo "E: Failed to allocate WDS CID on $DEV" >&2
        cmd_stop
        exit 1
    fi

    qmicli -p -d "$DEV" --client-cid="$CID" --client-no-release-cid \
        --wds-bind-mux-data-port="mux-id=${MUX_ID},ep-type=pcie,ep-iface-number=${EP_IFACE}" >/dev/null
    qmicli -p -d "$DEV" --client-cid="$CID" --client-no-release-cid --wds-set-ip-family=6 >/dev/null

    local START_OUT PKT
    START_OUT=$(qmicli -p -d "$DEV" --client-cid="$CID" --client-no-release-cid \
        --wds-start-network="apn=${APN},ip-type=6" 2>&1)
    PKT=$(echo "$START_OUT" | sed -n "s/.*Packet data handle: '\([0-9]*\)'.*/\1/p")
    if [ -z "$PKT" ]; then
        echo "E: Failed to start LTE network: $START_OUT" >&2
        cat > "$STATE_FILE" <<EOF
DEV="$DEV"
CID="$CID"
PKT=""
APN="$APN"
EOF
        cmd_stop
        exit 1
    fi

    local SETTINGS IP6 GW6_RAW GW6 DNS1 DNS2
    SETTINGS=$(qmicli -p -d "$DEV" --client-cid="$CID" --client-no-release-cid --wds-get-current-settings 2>&1)
    IP6=$(echo "$SETTINGS" | awk '/IPv6 address:/{print $3}' | tr -d "'")
    GW6_RAW=$(echo "$SETTINGS" | awk '/IPv6 gateway address:/{print $4}' | tr -d "'")
    GW6="${GW6_RAW%/*}"
    DNS1=$(echo "$SETTINGS" | awk '/IPv6 primary DNS:/{print $4}' | tr -d "'")
    DNS2=$(echo "$SETTINGS" | awk '/IPv6 secondary DNS:/{print $4}' | tr -d "'")

    if [ -z "$IP6" ] || [ -z "$GW6" ]; then
        echo "E: Missing IPv6 settings: $SETTINGS" >&2
        cat > "$STATE_FILE" <<EOF
DEV="$DEV"
CID="$CID"
PKT="$PKT"
APN="$APN"
EOF
        cmd_stop
        exit 1
    fi

    ip -6 addr flush dev "$RMNET_IF"
    ip -6 addr add "$IP6" dev "$RMNET_IF" nodad
    ip -6 route replace "$GW6/128" dev "$RMNET_IF"
    # Metric 700 keeps Wi-Fi default route preferred when both are up
    ip -6 route replace default via "$GW6" dev "$RMNET_IF" metric 700

    cleanup_rules
    ip6tables -I OUTPUT 1 -o "$RMNET_IF" -j ACCEPT
    ip6tables -I INPUT 1 -i "$RMNET_IF" -j ACCEPT

    cat > "$STATE_FILE" <<EOF
DEV="$DEV"
CID="$CID"
PKT="$PKT"
APN="$APN"
IP6="$IP6"
GW6="$GW6"
DNS1="$DNS1"
DNS2="$DNS2"
EOF

    echo "I: LTE IPv6 up on $RMNET_IF"
    echo "   IPv6: $IP6"
    echo "   GWv6: $GW6"
    echo "   DNS:  ${DNS1:-none} ${DNS2:-}"
}

cmd_status() {
    if [ ! -f "$STATE_FILE" ]; then
        echo "LTE data: stopped"
        return 0
    fi
    # shellcheck disable=SC1090
    source "$STATE_FILE"
    echo "LTE data: active (APN=${APN:-?}, IP6=${IP6:-?}, GW6=${GW6:-?})"
    ip -s link show "$RMNET_IF" 2>/dev/null || true
    if [ "$(id -u)" -eq 0 ] && [ -n "${DEV:-}" ] && [ -n "${CID:-}" ]; then
        qmicli -p -d "$DEV" --client-cid="$CID" --client-no-release-cid --wds-get-packet-statistics 2>/dev/null || true
    fi
}

cmd_is_active() {
    if [ -f "$STATE_FILE" ] && ip link show "$RMNET_IF" >/dev/null 2>&1; then
        echo "1"
    else
        echo "0"
    fi
}

cmd_toggle() {
    if [ "$(cmd_is_active)" = "1" ]; then
        cmd_stop >/dev/null 2>&1 || cmd_stop
        echo "0"
    else
        cmd_start "${1:-}" "${2:-3}" >/dev/null 2>&1 && echo "1" || echo "0"
    fi
}

case "${1:-status}" in
    start)     shift; cmd_start "$@" ;;
    stop)      cmd_stop ;;
    status)    cmd_status ;;
    is-active) cmd_is_active ;;
    toggle)    shift; cmd_toggle "$@" ;;
    *)         echo "Usage: $0 {start <apn> [qrtr_node]|stop|status|is-active|toggle [apn]}" >&2; exit 1 ;;
esac
