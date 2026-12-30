/*
 * LG V60 ThinQ — Conexiones (One UI order + real live switches + FULL real Plasma KCMs).
 * ZERO features lost: Wi-Fi, Bluetooth, Redes móviles & Hotspot open the complete Plasma KCMs
 * styled globally by our frosted-glass FormCard override.
 */
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.settings

V60PageBase {
    id: root
    pageTitle: "Conexiones"
    badgeText: ""

    property bool wifiOn: true
    property string wifiSsid: ""
    property bool imsRunning: false
    property bool btOn: false
    property string btSub: "Desactivado"
    property bool airplaneOn: false
    property string cellSub: "Claro RD · LTE"
    property string usageSub: "-- MB"
    property string simSub: "SIM 1 · Activa"
    property string hotspotSub: "Zona Wi-Fi · USB-C"

    Plasma5Support.DataSource {
        id: sh
        engine: "executable"
        connectedSources: []
        onNewData: (src, data) => {
            const out = (data.stdout || "").trim()
            if (src.indexOf("V60_NET_POLL") >= 0 && out.length > 0) {
                const p = out.split("|")
                if (p.length >= 10) {
                    root.wifiOn = (p[0] === "enabled")
                    root.wifiSsid = p[1] || ""
                    root.airplaneOn = (p[0] === "disabled" && p[2] === "disabled")
                    root.btOn = (p[3] === "yes")
                    root.btSub = p[4].length > 0 ? p[4] : (root.btOn ? "Encendido" : "Desactivado")
                    root.imsRunning = (p[5] === "1")
                    root.cellSub = p[6].length > 0 ? p[6] : "Claro RD"
                    root.usageSub = p[7]
                    root.simSub = p[8]
                    root.hotspotSub = p[9].length > 0 ? ("Activo: " + p[9]) : "Zona Wi-Fi · USB-C"
                }
            }
            disconnectSource(src)
        }
        function run(cmd) { disconnectSource(cmd); connectSource(cmd) }
        function poll() {
            const cmd = "# V60_NET_POLL\n"
                + "WR=$(sudo -n nmcli -t radio wifi 2>/dev/null || echo disabled); "
                + "SS=$(/usr/sbin/iw dev wlp1s0 link 2>/dev/null | awk -F': ' '/SSID:/{print $2; exit}'); "
                + "WW=$(sudo -n nmcli -t radio wwan 2>/dev/null || echo disabled); "
                + "BT=$(bluetoothctl show 2>/dev/null | awk '/Powered:/{print $2; exit}'); "
                + "BTD=$(bluetoothctl devices Connected 2>/dev/null | head -n1 | cut -d' ' -f3-); "
                + "IMS=$(pgrep -f vss_ims >/dev/null 2>&1 && echo 1 || echo 0); "
                + "OP=$(mmcli -m 0 2>/dev/null | awk -F': ' '/operator name:/{print $2; exit}'); "
                + "if [ -z \"$OP\" ] && mmcli -i 0 2>/dev/null | grep -q '37002'; then OP='Claro RD'; fi; "
                + "US=$(awk '{rx=$1} END{printf \"%.1f MB Wi-Fi\", rx/1048576}' /sys/class/net/wlp1s0/statistics/rx_bytes 2>/dev/null || echo '0 MB'); "
                + "SIM=$(mmcli -i 0 2>/dev/null | grep -q 'active: yes' && echo 'SIM 1 · Activa' || echo 'Sin SIM'); "
                + "HS=$(nmcli -t -f name,type con show --active 2>/dev/null | grep -i hotspot | cut -d: -f1 | head -n1); "
                + "echo \"$WR|$SS|$WW|$BT|$BTD|$IMS|$OP|$US|$SIM|$HS\""
            run(cmd)
        }
    }

    function openRealKcm(id) {
        if (SettingsApp.loadModuleById(id)) {
            applicationWindow().loadActiveKCMPage()
        } else {
            sh.run("QT_QPA_PLATFORM=wayland nohup kcmshell6 " + id + " >/dev/null 2>&1 &")
        }
    }

    Timer { interval: 3500; running: root.visible; repeat: true; triggeredOnStart: true; onTriggered: sh.poll() }
    Timer { id: rePoll; interval: 900; repeat: false; onTriggered: sh.poll() }

    // === CARD 1: LIVE SWITCHES ===
    V60GlassCard {
        contentSpacing: 0

        // 1. Wi-Fi -> real kcm_mobile_wifi
        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 58; spacing: 10
            Item {
                Layout.fillWidth: true; Layout.preferredHeight: 42
                ColumnLayout {
                    anchors.fill: parent; spacing: 1
                    Controls.Label { Layout.fillWidth: true; text: "Wi-Fi"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                    Controls.Label { Layout.fillWidth: true; text: root.wifiOn ? (root.wifiSsid.length > 0 ? root.wifiSsid : "Activado") : "Desactivado"; font.pixelSize: 12; color: root.wifiOn && root.wifiSsid.length > 0 ? "#2563EB" : "#475569"; elide: Text.ElideRight }
                }
                MouseArea { anchors.fill: parent; onClicked: root.openRealKcm("kcm_mobile_wifi") }
            }
            V60Switch {
                Layout.preferredWidth: 50; Layout.preferredHeight: 28; Layout.alignment: Qt.AlignVCenter
                checked: root.wifiOn
                onToggled: (val) => { root.wifiOn = val; if (val) root.airplaneOn = false; sh.run("sudo -n nmcli radio wifi " + (val ? "on" : "off")); rePoll.restart() }
            }
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }

        // 2. Llamada VoWiFi
        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 56; spacing: 10
            ColumnLayout {
                Layout.fillWidth: true; spacing: 1
                Controls.Label { Layout.fillWidth: true; text: "Llamada VoWiFi"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                Controls.Label { Layout.fillWidth: true; text: root.imsRunning ? "IMS activo (vss_ims)" : "Detenido"; font.pixelSize: 12; color: root.imsRunning ? "#15803D" : "#475569"; elide: Text.ElideRight }
            }
            V60Switch { Layout.preferredWidth: 50; Layout.preferredHeight: 28; Layout.alignment: Qt.AlignVCenter; checked: root.imsRunning; busy: true }
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }

        // 3. Bluetooth -> real kcm_bluetooth
        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 58; spacing: 10
            Item {
                Layout.fillWidth: true; Layout.preferredHeight: 42
                ColumnLayout {
                    anchors.fill: parent; spacing: 1
                    Controls.Label { Layout.fillWidth: true; text: "Bluetooth"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                    Controls.Label { Layout.fillWidth: true; text: root.btSub; font.pixelSize: 12; color: "#475569"; elide: Text.ElideRight }
                }
                MouseArea { anchors.fill: parent; onClicked: root.openRealKcm("kcm_bluetooth") }
            }
            V60Switch {
                Layout.preferredWidth: 50; Layout.preferredHeight: 28; Layout.alignment: Qt.AlignVCenter
                checked: root.btOn
                onToggled: (val) => { root.btOn = val; sh.run("bluetoothctl power " + (val ? "on" : "off")); rePoll.restart() }
            }
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }

        // 4. Modo Avión
        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 54; spacing: 10
            Controls.Label { Layout.fillWidth: true; text: "Modo Avión"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A" }
            V60Switch {
                Layout.preferredWidth: 50; Layout.preferredHeight: 28; Layout.alignment: Qt.AlignVCenter
                checked: root.airplaneOn
                onToggled: (val) => { root.airplaneOn = val; if (val) root.wifiOn = false; sh.run("sudo -n nmcli radio all " + (val ? "off" : "on")); rePoll.restart() }
            }
        }
    }

    // === CARD 2: FULL REAL PLASMA KCMs + V60 READOUTS ===
    V60GlassCard {
        contentSpacing: 0

        // 5. Redes móviles -> real kcm_cellular_network (full APN, SIM lock, roaming, networks!)
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: 56
            RowLayout {
                anchors.fill: parent; spacing: 8
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Controls.Label { Layout.fillWidth: true; text: "Redes móviles"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                    Controls.Label { Layout.fillWidth: true; text: root.cellSub; font.pixelSize: 12; color: "#475569"; elide: Text.ElideRight }
                }
                Kirigami.Icon { Layout.preferredWidth: 16; Layout.preferredHeight: 16; Layout.alignment: Qt.AlignVCenter; source: "go-next-symbolic"; isMask: true; color: "#475569" }
            }
            MouseArea { anchors.fill: parent; onClicked: root.openRealKcm("kcm_cellular_network") }
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }

        // 6. Uso de datos -> live RX/TX page
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: 56
            RowLayout {
                anchors.fill: parent; spacing: 8
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Controls.Label { Layout.fillWidth: true; text: "Uso de datos"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                    Controls.Label { Layout.fillWidth: true; text: root.usageSub; font.pixelSize: 12; color: "#475569"; elide: Text.ElideRight }
                }
                Kirigami.Icon { Layout.preferredWidth: 16; Layout.preferredHeight: 16; Layout.alignment: Qt.AlignVCenter; source: "go-next-symbolic"; isMask: true; color: "#475569" }
            }
            MouseArea { anchors.fill: parent; onClicked: applicationWindow().pageStack.push("file:///usr/share/plasma-settings/v60/V60DataUsagePage.qml") }
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }

        // 7. Administrador de tarjetas SIM
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: 56
            RowLayout {
                anchors.fill: parent; spacing: 8
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Controls.Label { Layout.fillWidth: true; text: "Administrador de tarjetas SIM"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                    Controls.Label { Layout.fillWidth: true; text: root.simSub; font.pixelSize: 12; color: "#475569"; elide: Text.ElideRight }
                }
                Kirigami.Icon { Layout.preferredWidth: 16; Layout.preferredHeight: 16; Layout.alignment: Qt.AlignVCenter; source: "go-next-symbolic"; isMask: true; color: "#475569" }
            }
            MouseArea { anchors.fill: parent; onClicked: applicationWindow().pageStack.push("file:///usr/share/plasma-settings/v60/V60SimPage.qml") }
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }

        // 8. Conexión compartida y Módem -> real kcm_mobile_hotspot
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: 56
            RowLayout {
                anchors.fill: parent; spacing: 8
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Controls.Label { Layout.fillWidth: true; text: "Conexión compartida y Módem"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                    Controls.Label { Layout.fillWidth: true; text: root.hotspotSub; font.pixelSize: 12; color: "#475569"; elide: Text.ElideRight }
                }
                Kirigami.Icon { Layout.preferredWidth: 16; Layout.preferredHeight: 16; Layout.alignment: Qt.AlignVCenter; source: "go-next-symbolic"; isMask: true; color: "#475569" }
            }
            MouseArea { anchors.fill: parent; onClicked: root.openRealKcm("kcm_mobile_hotspot") }
        }
    }

    // === CARD 3: DISPOSITIVOS CONECTADOS + MÁS AJUSTES DE CONEXIÓN ===
    V60GlassCard {
        contentSpacing: 0
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: 56
            RowLayout {
                anchors.fill: parent; spacing: 8
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Controls.Label { Layout.fillWidth: true; text: "Dispositivos conectados"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                    Controls.Label { Layout.fillWidth: true; text: "USB, Hotspot, Red y Bluetooth"; font.pixelSize: 12; color: "#475569"; elide: Text.ElideRight }
                }
                Kirigami.Icon { Layout.preferredWidth: 16; Layout.preferredHeight: 16; Layout.alignment: Qt.AlignVCenter; source: "go-next-symbolic"; isMask: true; color: "#475569" }
            }
            MouseArea { anchors.fill: parent; onClicked: applicationWindow().pageStack.push("file:///usr/share/plasma-settings/v60/V60ConnectedDevicesPage.qml") }
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: 54
            RowLayout {
                anchors.fill: parent; spacing: 8
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Controls.Label { Layout.fillWidth: true; text: "SSH"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                    Controls.Label { Layout.fillWidth: true; text: "Servidor OpenSSH y sesiones activas"; font.pixelSize: 12; color: "#475569"; elide: Text.ElideRight }
                }
                Kirigami.Icon { Layout.preferredWidth: 16; Layout.preferredHeight: 16; Layout.alignment: Qt.AlignVCenter; source: "go-next-symbolic"; isMask: true; color: "#475569" }
            }
            MouseArea { anchors.fill: parent; onClicked: applicationWindow().pageStack.push("file:///usr/share/plasma-settings/v60/V60SshPage.qml") }
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: 54
            RowLayout {
                anchors.fill: parent; spacing: 8
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Controls.Label { Layout.fillWidth: true; text: "Ajustes de USB"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                    Controls.Label { Layout.fillWidth: true; text: "Rol Type-C, ECM, RNDIS, NCM y carga"; font.pixelSize: 12; color: "#475569"; elide: Text.ElideRight }
                }
                Kirigami.Icon { Layout.preferredWidth: 16; Layout.preferredHeight: 16; Layout.alignment: Qt.AlignVCenter; source: "go-next-symbolic"; isMask: true; color: "#475569" }
            }
            MouseArea { anchors.fill: parent; onClicked: applicationWindow().pageStack.push("file:///usr/share/plasma-settings/v60/V60UsbSettingsPage.qml") }
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: 54
            RowLayout {
                anchors.fill: parent; spacing: 8
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Controls.Label { Layout.fillWidth: true; text: "Más ajustes de conexión"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                    Controls.Label { Layout.fillWidth: true; text: "VPN, DNS privado, Ethernet y Proxy"; font.pixelSize: 12; color: "#475569"; elide: Text.ElideRight }
                }
                Kirigami.Icon { Layout.preferredWidth: 16; Layout.preferredHeight: 16; Layout.alignment: Qt.AlignVCenter; source: "go-next-symbolic"; isMask: true; color: "#475569" }
            }
            MouseArea { anchors.fill: parent; onClicked: applicationWindow().pageStack.push("file:///usr/share/plasma-settings/v60/V60MoreConnectionsPage.qml") }
        }
    }
}
