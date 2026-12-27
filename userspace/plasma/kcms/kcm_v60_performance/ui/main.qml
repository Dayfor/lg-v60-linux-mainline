import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Performance & Thermal"

    property string activeProfile: "balanced"
    property int cpuTemp: 0
    property int ramPct: 0

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "⚡"
            text: "Snapdragon 865 (SM8250) · Adreno 650"
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 92
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 4
                Text { text: "POWER PROFILE"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: ["powersave", "balanced", "performance", "turbo"]
                        delegate: V60Glass.GlassPill {
                            required property string modelData
                            Layout.fillWidth: true
                            text: modelData
                            clickable: true
                            active: root.activeProfile === modelData
                            accentColor: modelData === "turbo" ? V60Glass.GlassTheme.accentOrange : V60Glass.GlassTheme.accentCyan
                            onClicked: root.activeProfile = modelData
                        }
                    }
                }
            }
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 84
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 4
                Text { text: "THERMAL & MEMORY (BACKEND: v60-thermal-manager.sh)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                Text { text: "CPU: " + root.cpuTemp + "°C · RAM: " + root.ramPct + "% · ZRAM activo"; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
            }
        }
    }
}
