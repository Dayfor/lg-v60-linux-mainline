import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Dual Screen & Display"

    property bool caseDetected: false
    property string displaysInfo: "--"

    readonly property string probeCmd: "sh -c '" +
        "C=$(ls /sys/class/drm/card*-* 2>/dev/null | grep -qE \"DP-1|DSI-2\" && echo 1 || echo 0); " +
        "D=$(for p in /sys/class/drm/card*-*/status; do [ \"$(cat $p 2>/dev/null)\" = \"connected\" ] && basename $(dirname $p); done | tr \"\\n\" \" \"); " +
        "echo \"$C|$D\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            if (source === root.probeCmd) {
                var p = (data["stdout"] || "").trim().split("|")
                if (p.length >= 2) {
                    root.caseDetected = (p[0] === "1")
                    root.displaysInfo = p[1].trim() || "DSI-1"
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
            iconName: "📱"
            text: "Conectores activos: " + root.displaysInfo
            active: true
            accentColor: V60Glass.GlassTheme.accentCyan
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 92
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 6
                Text { text: "CONTROLES REALES"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                Text { text: "Abrir V60 Display Control (escala, rotación, pantalla secundaria)"; font.pixelSize: 12; color: V60Glass.GlassTheme.textPrimary }
            }
        }

        V60Glass.GlassPill {
            text: "Abrir v60-display-ctl"
            clickable: true
            active: true
            onClicked: exec.connectSource("/usr/local/bin/v60-display-ctl.py >/dev/null 2>&1 &")
        }
    }
}
