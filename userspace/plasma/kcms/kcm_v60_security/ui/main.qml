import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Security & Permissions"

    property bool sshActive: false
    property bool nftActive: false
    property bool fpPresent: false

    readonly property string probeCmd: "sh -c '" +
        "S=$(systemctl is-active --quiet ssh && echo 1 || echo 0); " +
        "N=$(systemctl is-active --quiet nftables && echo 1 || echo 0); " +
        "F=$([ -e /dev/esfp0 ] && echo 1 || echo 0); " +
        "echo \"$S|$N|$F\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            if (source === root.probeCmd) {
                var p = (data["stdout"] || "").trim().split("|")
                if (p.length >= 3) {
                    root.sshActive = (p[0] === "1")
                    root.nftActive = (p[1] === "1")
                    root.fpPresent = (p[2] === "1")
                }
            }
            disconnectSource(source)
        }
    }

    Component.onCompleted: exec.connectSource(root.probeCmd)

    ColumnLayout {
        width: root.width - 24
        spacing: 10

        V60Glass.GlassCard {
            Layout.fillWidth: true; implicitHeight: 54
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                Text { text: "Servidor SSH"; font.pixelSize: 13; font.weight: Font.DemiBold; color: V60Glass.GlassTheme.textPrimary; Layout.fillWidth: true }
                V60Glass.GlassPill { text: root.sshActive ? "ON" : "OFF"; active: root.sshActive; accentColor: V60Glass.GlassTheme.accentGreen }
            }
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true; implicitHeight: 54
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                Text { text: "Firewall (nftables)"; font.pixelSize: 13; font.weight: Font.DemiBold; color: V60Glass.GlassTheme.textPrimary; Layout.fillWidth: true }
                V60Glass.GlassPill { text: root.nftActive ? "ON" : "OFF"; active: root.nftActive; accentColor: V60Glass.GlassTheme.accentGreen }
            }
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true; implicitHeight: 54
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                Text { text: "Huella óptica ET713"; font.pixelSize: 13; font.weight: Font.DemiBold; color: V60Glass.GlassTheme.textPrimary; Layout.fillWidth: true }
                V60Glass.GlassPill { text: root.fpPresent ? "HW OK" : "PENDIENTE"; active: root.fpPresent; accentColor: root.fpPresent ? V60Glass.GlassTheme.accentGreen : V60Glass.GlassTheme.accentOrange }
            }
        }

        V60Glass.GlassPill { text: "Refrescar estado"; clickable: true; onClicked: exec.connectSource(root.probeCmd) }
    }
}
