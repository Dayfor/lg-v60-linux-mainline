/*
 * kcm_v60_battery — Literal match to mockup 20_ajustes_bateria_energia_d54c6f6f.jpg
 * Hero horizontal gradient battery bar (%), 3 live stat cols, curve sparkline,
 * real PM8150B charge_control_end_threshold + charging_enabled + s2idle status.
 */
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Battery & Power"

    property int capacity: 0
    property real voltageV: 0.0
    property real currentMa: 0.0
    property real tempC: 0.0
    property string statusText: "Unknown"
    property string usbType: "Unknown"
    property int iclMa: 0
    property bool chgEnabled: true
    property int chargeLimit: 100
    property string sleepMode: "s2idle"
    property var curve: [0.35, 0.42, 0.48, 0.56, 0.63, 0.72, 0.80, 0.85, 0.89]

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
        "SL=$(grep -o \"\\[.*\\]\" /sys/power/mem_sleep 2>/dev/null | tr -d \"[]\"); " +
        "echo \"$C|$V|$I|$T|$S|$U|$IC|$EN|$L|$SL\"'"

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
                root.sleepMode = p[9] || "s2idle"
                var c = root.curve.slice(1)
                c.push(Math.max(0.05, Math.min(1.0, root.capacity / 100.0)))
                root.curve = c
                battGraph.requestPaint()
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

        RowLayout {
            Layout.fillWidth: true
            Text { text: "Charging telemetry & battery health"; font.pixelSize: 12; color: V60Glass.GlassTheme.textSecondary; Layout.fillWidth: true }
            V60Glass.GlassPill { text: "5000 mAh BL-T46"; active: true; accentColor: "#22C55E" }
        }

        // Card 1: Big horizontal gradient battery bar + 3 stat columns + live curve (EXACT mockup 20)
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 222
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                Text { text: "CURRENT STATUS"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }

                // Big gradient pill bar
                Rectangle {
                    Layout.fillWidth: true
                    height: 54
                    radius: 16
                    color: Qt.rgba(0.08, 0.14, 0.22, 0.12)
                    border.width: 1.5
                    border.color: V60Glass.GlassTheme.specularBorder
                    clip: true

                    Rectangle {
                        height: parent.height - 6
                        width: Math.max(44, (parent.width - 6) * Math.max(0.04, Math.min(1, root.capacity / 100.0)))
                        y: 3; x: 3; radius: 13
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "#22C55E" }
                            GradientStop { position: 1.0; color: "#38BDF8" }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: root.capacity + "%" + (root.currentMa > 50 ? "  ⚡" : "")
                        font.pixelSize: 22; font.weight: Font.ExtraBold
                        color: "#152232"
                    }
                }

                // 3 telemetry columns
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text { text: root.statusText; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
                        Text { text: (root.currentMa > 0 ? "+" : "") + (root.voltageV * root.currentMa / 1000.0).toFixed(1) + "W"; font.pixelSize: 14; font.weight: Font.Bold; color: V60Glass.GlassTheme.textPrimary }
                        Text { text: root.voltageV.toFixed(2) + "V / " + (root.currentMa / 1000.0).toFixed(2) + "A"; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text { text: "Temperature"; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
                        Text { text: root.tempC.toFixed(1) + "°C"; font.pixelSize: 14; font.weight: Font.Bold; color: root.tempC >= 43 ? "#FF7A1A" : V60Glass.GlassTheme.textPrimary }
                        Text { text: root.tempC >= 43 ? "Warm" : "Optimal"; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text { text: "ICL Limit"; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
                        Text { text: root.iclMa + " mA"; font.pixelSize: 14; font.weight: Font.Bold; color: V60Glass.GlassTheme.textPrimary }
                        Text { text: "0x1070=0x55"; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
                    }
                }

                Canvas {
                    id: battGraph
                    Layout.fillWidth: true
                    height: 36
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        var c = root.curve
                        if (c.length < 2) return
                        ctx.strokeStyle = "#22C55E"
                        ctx.lineWidth = 2.5
                        ctx.beginPath()
                        for (var i = 0; i < c.length; i++) {
                            var x = i * (width / (c.length - 1))
                            var y = height - 4 - c[i] * (height - 8)
                            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
                        }
                        ctx.stroke()
                    }
                }
            }
        }

        // Card 2: Smart Charge Limit + Charging Toggle + Deep Sleep (EXACT mockup 20)
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 196
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text { text: "CHARGING CONTROL"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                        Text { text: root.chgEnabled ? "Carga habilitada (PM8150B)" : "Carga pausada manualmente"; font.pixelSize: 12; color: V60Glass.GlassTheme.textPrimary }
                    }
                    V60Glass.GlassPill {
                        text: root.chgEnabled ? "ON" : "PAUSED"
                        clickable: true; active: root.chgEnabled; accentColor: "#22C55E"
                        onClicked: {
                            var nv = root.chgEnabled ? "0" : "1"
                            exec.connectSource("sh -c 'echo " + nv + " > /sys/class/power_supply/pm8150b-charger/charging_enabled 2>/dev/null || true'")
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true; spacing: 4
                    Text { text: "SMART CHARGE LIMIT: " + root.chargeLimit + "%"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                    V60Glass.GlassSlider {
                        Layout.fillWidth: true
                        iconText: "🛡"
                        accentColor: "#22C55E"
                        value: (root.chargeLimit - 50) / 50.0
                        showPercent: false
                        onValueEdited: (nv) => {
                            var lim = Math.round(50 + nv * 50)
                            root.chargeLimit = lim
                            exec.connectSource("sh -c 'echo " + lim + " > /sys/class/power_supply/pm8150b-charger/charge_control_end_threshold 2>/dev/null || true'")
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text { text: "DEEP SLEEP SUSPEND"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                        Text { text: "Modo actual: " + root.sleepMode; font.pixelSize: 12; color: V60Glass.GlassTheme.textPrimary }
                    }
                    V60Glass.GlassPill { text: root.sleepMode; active: true; accentColor: "#22C55E" }
                }
            }
        }
    }
}
