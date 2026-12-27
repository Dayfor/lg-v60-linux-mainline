import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Battery & Charging"

    property int capacity: 0
    property real voltageV: 0.0
    property real currentMa: 0.0
    property real tempC: 0.0
    property string statusText: "Unknown"
    property string usbType: "Unknown"
    property int iclMa: 0
    property bool chgEnabled: true
    property int chargeLimit: 100
    property real usbVoltV: 0.0

    readonly property string readCmd: "sh -c '" +
        "C=$(cat /sys/class/power_supply/qcom-battery/capacity 2>/dev/null || echo 0); " +
        "V=$(cat /sys/class/power_supply/qcom-battery/voltage_now 2>/dev/null || echo 0); " +
        "I=$(cat /sys/class/power_supply/qcom-battery/current_now 2>/dev/null || echo 0); " +
        "T=$(cat /sys/class/power_supply/qcom-battery/temp 2>/dev/null || echo 0); " +
        "S=$(cat /sys/class/power_supply/qcom-battery/status 2>/dev/null || echo Unknown); " +
        "U=$(cat /sys/class/power_supply/pm8150b-charger/usb_type 2>/dev/null || echo Unknown); " +
        "IC=$(cat /sys/class/power_supply/pm8150b-charger/current_max 2>/dev/null || echo 0); " +
        "EN=$(cat /sys/class/power_supply/pm8150b-charger/charging_enabled 2>/dev/null || echo 1); " +
        "L=$(cat /sys/class/power_supply/pm8150b-charger/charge_control_end_threshold 2>/dev/null || echo 100); " +
        "UV=$(cat /sys/class/power_supply/pm8150b-charger/voltage_now 2>/dev/null || echo 0); " +
        "echo \"$C|$V|$I|$T|$S|$U|$IC|$EN|$L|$UV\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            var p = (data["stdout"] || "").trim().split("|")
            if (p.length >= 10) {
                root.capacity = parseInt(p[0]) || 0
                root.voltageV = (parseFloat(p[1]) || 0) / 1000000.0
                root.currentMa = (parseFloat(p[2]) || 0) / 1000.0
                root.tempC = (parseFloat(p[3]) || 0) / 10.0
                root.statusText = p[4]
                root.usbType = p[5]
                root.iclMa = Math.round((parseFloat(p[6]) || 0) / 1000.0)
                root.chgEnabled = (p[7] === "1")
                root.chargeLimit = parseInt(p[8]) || 100
                root.usbVoltV = (parseFloat(p[9]) || 0) / 1000000.0
            }
            disconnectSource(source)
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: exec.connectSource(root.readCmd)
    }

    component StatRow: RowLayout {
        property string k: ""
        property string v: ""
        Layout.fillWidth: true
        Text { text: k; font.pixelSize: 12; color: V60Glass.GlassTheme.textSecondary; Layout.fillWidth: true }
        Text { text: v; font.pixelSize: 12; font.weight: Font.Bold; color: V60Glass.GlassTheme.textPrimary }
    }

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        // Hero battery ring + wattage card (mockup 20)
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 112
            RowLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 16

                Canvas {
                    width: 72; height: 72
                    property real pct: Math.max(0.02, Math.min(1, root.capacity / 100.0))
                    onPctChanged: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.lineWidth = 7
                        ctx.lineCap = "round"
                        ctx.strokeStyle = Qt.rgba(0.08, 0.14, 0.22, 0.16)
                        ctx.beginPath(); ctx.arc(36, 36, 29, 0, Math.PI * 2); ctx.stroke()
                        ctx.strokeStyle = root.capacity <= 15 ? "#FF3B6B" : (root.currentMa > 0 ? "#22C55E" : "#00C8F8")
                        ctx.beginPath(); ctx.arc(36, 36, 29, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * pct); ctx.stroke()
                    }
                    Text {
                        anchors.centerIn: parent
                        text: root.capacity + "%"
                        font.pixelSize: 17; font.weight: Font.Bold
                        color: V60Glass.GlassTheme.textPrimary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text { text: root.statusText.toUpperCase(); font.pixelSize: 10; font.weight: Font.Bold; color: root.currentMa > 0 ? "#22C55E" : V60Glass.GlassTheme.textSecondary }
                    Text {
                        text: (root.currentMa > 0 ? "+" : "") + (root.voltageV * root.currentMa / 1000.0).toFixed(2) + " W"
                        font.pixelSize: 24; font.weight: Font.Bold
                        color: V60Glass.GlassTheme.textPrimary
                    }
                    Text { text: root.voltageV.toFixed(3) + " V · " + root.currentMa.toFixed(0) + " mA · " + root.tempC.toFixed(1) + "°C"; font.pixelSize: 11; color: V60Glass.GlassTheme.textSecondary }
                }
            }
        }

        // Hardware details (PM8150B / FG Gen4)
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 146
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 6
                Text { text: "CARGADOR PM8150B · BL-T46 (5000 mAh)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                StatRow { k: "Tipo USB detectado"; v: root.usbType }
                StatRow { k: "Voltaje USBIN"; v: root.usbVoltV.toFixed(2) + " V" }
                StatRow { k: "Límite ICL actual"; v: root.iclMa + " mA" }
                StatRow { k: "Float voltage HW (0x1070)"; v: "0x55 (4.450 V)" }
            }
        }

        // Charge enable toggle + Limit slider
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 120
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "LÍMITE DE CARGA: " + root.chargeLimit + "%"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary; Layout.fillWidth: true }
                    V60Glass.GlassPill {
                        text: root.chgEnabled ? "Carga ON" : "Pausada"
                        clickable: true
                        active: root.chgEnabled
                        accentColor: "#22C55E"
                        onClicked: {
                            var nv = root.chgEnabled ? "0" : "1"
                            exec.connectSource("sh -c 'echo " + nv + " > /sys/class/power_supply/pm8150b-charger/charging_enabled 2>/dev/null || true'")
                        }
                    }
                }
                V60Glass.GlassSlider {
                    Layout.fillWidth: true
                    iconText: "🛡"
                    accentColor: V60Glass.GlassTheme.accentGreen
                    value: (root.chargeLimit - 50) / 50.0
                    showPercent: false
                    onValueEdited: (nv) => {
                        var lim = Math.round(50 + nv * 50)
                        root.chargeLimit = lim
                        exec.connectSource("sh -c 'echo " + lim + " > /sys/class/power_supply/pm8150b-charger/charge_control_end_threshold 2>/dev/null || true'")
                    }
                }
            }
        }
    }
}
