import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Dual Screen & Display"

    property bool caseDetected: false

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "📱"
            text: caseDetected ? "V60 Dual Screen Case Connected" : "Case not detected · Secondary display ready"
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 90
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 4
                Text { text: "CONTROLS (BACKEND: v60-display-ctl.py / v60-mouse-ctl)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                Text { text: "Wide View, Swap Screens, brillo secundario y touchpad virtual."; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
            }
        }
    }
}
