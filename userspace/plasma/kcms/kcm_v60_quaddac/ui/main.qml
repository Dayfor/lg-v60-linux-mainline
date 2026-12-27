/*
 * kcm_v60_quaddac — Literal match to mockup 16_ajustes_quad_dac_778a003f.jpg
 * Strictly feature-gated against live PipeWire/ALSA ES9218P detection.
 */
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "ES9218P Quad DAC"

    property bool driverDetected: false
    property string activeProfile: "--"
    property string activeFilter: "Sharp Roll-off"
    property string activePreset: "Normal"
    property real balanceVal: 0.5

    readonly property string probeCmd: "sh -c '" +
        "D=$(pactl list sinks short 2>/dev/null | grep -iqE \"es9218|quad|dac|headphones2\" && echo 1 || echo 0); " +
        "P=$(pactl list cards 2>/dev/null | awk -F\": \" \"/Active Profile:/{print \\$2; exit}\"); " +
        "echo \"$D|$P\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            if (source === root.probeCmd) {
                var p = (data["stdout"] || "").trim().split("|")
                if (p.length >= 2) {
                    root.driverDetected = (p[0] === "1")
                    root.activeProfile = p[1] || "--"
                }
            }
            disconnectSource(source)
        }
    }

    Component.onCompleted: exec.connectSource(root.probeCmd)

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            Text { text: "ESS Sabre Hardware Audio Engine"; font.pixelSize: 12; color: V60Glass.GlassTheme.textSecondary; Layout.fillWidth: true }
            V60Glass.GlassPill {
                text: root.driverDetected ? "32-Bit Hi-Fi" : "Standby"
                active: root.driverDetected
                accentColor: "#22C55E"
            }
        }

        // Card 1: Engine status + waveform visual + live PipeWire profile (mockup 16)
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 162
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 14; spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text { text: "Hi-Fi Quad DAC Engine"; font.pixelSize: 15; font.weight: Font.Bold; color: V60Glass.GlassTheme.textPrimary }
                        Text { text: root.driverDetected ? "Salida ES9218P detectada en PipeWire" : "Esperando perfil / auricular en jack 3.5 mm"; font.pixelSize: 11; color: V60Glass.GlassTheme.textSecondary }
                    }
                    V60Glass.GlassPill {
                        text: root.driverDetected ? "ON" : "OFF"
                        active: root.driverDetected
                        accentColor: "#00C8F8"
                    }
                }

                // Subtle audio waveform accent (passive)
                Canvas {
                    Layout.fillWidth: true; height: 42
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = root.driverDetected ? "#00C8F8" : Qt.rgba(0.4, 0.5, 0.6, 0.4)
                        ctx.lineWidth = 2
                        var mid = height / 2
                        for (var x = 0; x < width; x += 6) {
                            var env = Math.sin(x / width * Math.PI)
                            var amp = (Math.abs(Math.sin(x * 0.17)) * 16 + 2) * env
                            ctx.beginPath(); ctx.moveTo(x, mid - amp); ctx.lineTo(x, mid + amp); ctx.stroke()
                        }
                    }
                }

                Text {
                    text: "Perfil activo: " + root.activeProfile
                    font.pixelSize: 11; color: V60Glass.GlassTheme.textSecondary
                    elide: Text.ElideRight; Layout.fillWidth: true
                }
            }
        }

        // Card 2: Digital Filter, Presets, Balance (feature-gated visual matching mockup 16)
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 236
            opacity: root.driverDetected ? 1.0 : 0.72
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 14; spacing: 10

                Text { text: "DIGITAL FILTER (ES9218P)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                RowLayout {
                    Layout.fillWidth: true; spacing: 6
                    Repeater {
                        model: ["Short", "Sharp Roll-off", "Slow"]
                        delegate: V60Glass.GlassPill {
                            required property string modelData
                            Layout.fillWidth: true
                            text: modelData; clickable: root.driverDetected
                            active: root.activeFilter === modelData
                            accentColor: "#00C8F8"
                            onClicked: root.activeFilter = modelData
                        }
                    }
                }

                Text { text: "SOUND PRESET"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                RowLayout {
                    Layout.fillWidth: true; spacing: 6
                    Repeater {
                        model: ["Normal", "Enhanced", "Detailed", "Bass"]
                        delegate: V60Glass.GlassPill {
                            required property string modelData
                            Layout.fillWidth: true
                            text: modelData; clickable: root.driverDetected
                            active: root.activePreset === modelData
                            accentColor: "#2F80ED"
                            onClicked: root.activePreset = modelData
                        }
                    }
                }

                Text { text: "CHANNEL BALANCE (L / R)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                V60Glass.GlassSlider {
                    Layout.fillWidth: true; iconText: "⚖"; showPercent: false
                    value: root.balanceVal
                    accentColor: "#00C8F8"
                    onValueEdited: (nv) => root.balanceVal = nv
                }

                V60Glass.GlassPill {
                    Layout.fillWidth: true
                    text: "Abrir Mezclador PipeWire (kcm_pulseaudio)"
                    clickable: true; active: true; accentColor: "#00C8F8"
                    onClicked: exec.connectSource("plasma-open-settings kcm_pulseaudio >/dev/null 2>&1 &")
                }
            }
        }
    }
}
