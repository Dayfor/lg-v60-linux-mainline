import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Battery & Charging"

    property int capacity: 0
    property real voltageV: 0.0
    property real currentMa: 0.0
    property int chargeLimit: 100

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "🔋"
            text: "PM8150B · FG Gen4 (BL-T46 5000 mAh · 4.45 V)"
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 96
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 4
                Text { text: "LIVE TELEMETRY"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                Text {
                    text: root.capacity + "%  ·  " + root.voltageV.toFixed(2) + " V  ·  " + root.currentMa.toFixed(0) + " mA"
                    font.pixelSize: 18; font.weight: Font.Bold
                    color: V60Glass.GlassTheme.textPrimary
                }
                Text { text: "Float voltage HW: 0x1070 = 0x55 (4.450 V)"; font.pixelSize: 11; color: V60Glass.GlassTheme.textSecondary }
            }
        }

        V60Glass.GlassSlider {
            Layout.fillWidth: true
            iconText: "🛡"
            accentColor: V60Glass.GlassTheme.accentGreen
            value: root.chargeLimit / 100.0
            onValueEdited: (nv) => root.chargeLimit = Math.round(50 + nv * 50)
        }
    }
}
