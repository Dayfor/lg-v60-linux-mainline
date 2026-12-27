import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "About LG V60"

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "📱"
            text: "LG V60 ThinQ 5G · LM-V600TM (timelm)"
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 140
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 6
                Text { text: "SYSTEM SUMMARY"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                Text { text: "SoC: Qualcomm Snapdragon 865 (SM8250) · 8 GB RAM"; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
                Text { text: "OS: Mobian (Debian forky/sid aarch64)"; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
                Text { text: "Kernel: Linux 7.2 Mainline · Plasma Mobile 6.7.4"; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
                Text { text: "GPU: Adreno 650 (Mesa Turnip / Freedreno)"; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
            }
        }
    }
}
