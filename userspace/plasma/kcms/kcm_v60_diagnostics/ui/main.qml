import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Hardware Diagnostics"

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "🩺"
            text: "Subsystems: ath11k · fts · PM8150B · qcom-fg · Venus · CAMSS"
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 92
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 4
                Text { text: "LOGS & EXPORT (BACKEND: dmesg / journalctl)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                Text { text: "Salud de drivers en vivo y exportación de reporte .tar.gz."; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
            }
        }
    }
}
