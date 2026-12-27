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

        V60Glass.GlassPill {
            iconName: "🎧"
            text: root.driverDetected ? "ES9218P detectado en PipeWire" : "Esperando perfil ES9218P"
            active: root.driverDetected
            accentColor: V60Glass.GlassTheme.accentCoral
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 92
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 6
                Text { text: "PERFIL DE AUDIO ACTIVO"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                Text { text: root.activeProfile; font.pixelSize: 13; font.weight: Font.DemiBold; color: V60Glass.GlassTheme.textPrimary; elide: Text.ElideRight; Layout.fillWidth: true }
            }
        }

        V60Glass.GlassPill {
            text: "Abrir Mezclador de Audio"
            clickable: true
            active: true
            onClicked: exec.connectSource("plasma-open-settings kcm_pulseaudio >/dev/null 2>&1 &")
        }
    }
}
