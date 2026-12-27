import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Security & Permissions"

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "🛡"
            text: "sudo/polkit · SSH · Flatpak · nftables"
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 92
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 4
                Text { text: "PRIVACY & ACCESS"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                Text { text: "Control de SSH, huella ET713 (feature-gated) y kill switches cámara/mic."; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
            }
        }
    }
}
