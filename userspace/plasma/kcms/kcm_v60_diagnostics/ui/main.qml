import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Hardware Diagnostics"

    property var rows: []

    readonly property string checkCmd: "sh -c '" +
        "chk() { if [ \"$2\" = \"1\" ]; then echo \"$1:OK\"; else echo \"$1:MISSING\"; fi; }; " +
        "chk \"Wi-Fi (ath11k)\" $([ -d /sys/class/net/wlp1s0 ] && echo 1 || echo 0); " +
        "chk \"Charger (PM8150B)\" $([ -d /sys/class/power_supply/pm8150b-charger ] && echo 1 || echo 0); " +
        "chk \"Fuel Gauge (qcom-fg)\" $([ -d /sys/class/power_supply/qcom-battery ] && echo 1 || echo 0); " +
        "chk \"DMA Heap (Camera)\" $([ -r /dev/dma_heap/reserved ] && echo 1 || echo 0); " +
        "chk \"ModemManager\" $(systemctl is-active --quiet ModemManager && echo 1 || echo 0); " +
        "chk \"Audio (PipeWire)\" $(systemctl --user is-active --quiet pipewire && echo 1 || echo 0); " +
        "chk \"GPU (Adreno 650)\" $([ -d /sys/class/devfreq/3d00000.gpu ] && echo 1 || echo 0)'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            var lines = (data["stdout"] || "").trim().split("\n")
            var out = []
            for (var i = 0; i < lines.length; i++) {
                var p = lines[i].split(":")
                if (p.length === 2) out.push({ name: p[0], ok: p[1] === "OK" })
            }
            root.rows = out
            disconnectSource(source)
        }
    }

    Component.onCompleted: exec.connectSource(root.checkCmd)

    ColumnLayout {
        width: root.width - 24
        spacing: 10

        V60Glass.GlassPill {
            iconName: "🩺"
            text: "Diagnóstico en vivo — tocar abajo para refrescar"
        }

        Repeater {
            model: root.rows
            delegate: V60Glass.GlassCard {
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: 50

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    Text { text: modelData.name; font.pixelSize: 13; font.weight: Font.DemiBold; color: V60Glass.GlassTheme.textPrimary; Layout.fillWidth: true }
                    V60Glass.GlassPill {
                        text: modelData.ok ? "OK" : "OFF"
                        active: true
                        accentColor: modelData.ok ? V60Glass.GlassTheme.accentGreen : V60Glass.GlassTheme.accentCoral
                    }
                }
            }
        }

        V60Glass.GlassPill {
            text: "Re-comprobar subsistemas"
            clickable: true
            active: true
            onClicked: exec.connectSource(root.checkCmd)
        }
    }
}
