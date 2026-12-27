import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Storage & Partitions"

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "💾"
            text: "UFS 2.1 Internal · Slot _b · microSD"
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 92
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 4
                Text { text: "ROOTFS / (BACKEND: df / lsblk / fstrim)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                Text { text: "Uso de disco interno, microSD y ZRAM en vivo"; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
            }
        }
    }
}
