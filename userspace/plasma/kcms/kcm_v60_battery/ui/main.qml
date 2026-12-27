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
    property int chargeLimit: 100

    readonly property string readCmd: "sh -c '" +
        "C=$(cat /sys/class/power_supply/qcom-battery/capacity 2>/dev/null || echo 0); " +
        "V=$(cat /sys/class/power_supply/qcom-battery/voltage_now 2>/dev/null || echo 0); " +
        "I=$(cat /sys/class/power_supply/qcom-battery/current_now 2>/dev/null || echo 0); " +
        "T=$(cat /sys/class/power_supply/qcom-battery/temp 2>/dev/null || echo 0); " +
        "S=$(cat /sys/class/power_supply/qcom-battery/status 2>/dev/null || echo Unknown); " +
        "U=$(cat /sys/class/power_supply/pm8150b-charger/usb_type 2>/dev/null || echo Unknown); " +
        "L=$(cat /sys/class/power_supply/pm8150b-charger/charge_control_end_threshold 2>/dev/null || echo 100); " +
        "echo \"$C|$V|$I|$T|$S|$U|$L\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            var p = (data["stdout"] || "").trim().split("|")
            if (p.length >= 7) {
                root.capacity = parseInt(p[0]) || 0
                root.voltageV = (parseFloat(p[1]) || 0) / 1000000.0
                root.currentMa = (parseFloat(p[2]) || 0) / 1000.0
                root.tempC = (parseFloat(p[3]) || 0) / 10.0
                root.statusText = p[4]
                root.usbType = p[5]
                root.chargeLimit = parseInt(p[6]) || 100
            }
            disconnectSource(source)
        }
    }

    Timer {
        interval: 2500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: exec.connectSource(root.readCmd)
    }

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "🔋"
            text: "PM8150B · FG Gen4 (BL-T46 5000 mAh · 0x1070=0x55)"
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 124
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 4
                Text { text: "LIVE TELEMETRY — " + root.statusText.toUpperCase(); font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                Text {
                    text: root.capacity + "%  ·  " + root.voltageV.toFixed(3) + " V  ·  " + root.currentMa.toFixed(0) + " mA"
                    font.pixelSize: 18; font.weight: Font.Bold
                    color: root.currentMa > 0 ? V60Glass.GlassTheme.accentGreen : V60Glass.GlassTheme.textPrimary
                }
                Text {
                    text: "Potencia: " + Math.abs(root.voltageV * root.currentMa / 1000.0).toFixed(2) + " W   ·   Temp: " + root.tempC.toFixed(1) + "°C"
                    font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary
                }
                Text { text: "USB: " + root.usbType; font.pixelSize: 11; color: V60Glass.GlassTheme.textSecondary }
            }
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 90
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 6
                Text { text: "LÍMITE DE CARGA: " + root.chargeLimit + "%"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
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
