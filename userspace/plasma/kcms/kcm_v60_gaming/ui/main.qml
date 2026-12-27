import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Gaming & Emulation"

    property string fsrPreset: "720p FSR"

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "🎮"
            text: "Mesa Turnip · Gamescope · Box64 / FEX"
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 92
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 6
                Text { text: "GAMESCOPE PRESET (BACKEND: v60-fsr / v60-steam)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: ["720p FSR", "900p", "1080p Native"]
                        delegate: V60Glass.GlassPill {
                            required property string modelData
                            Layout.fillWidth: true
                            text: modelData
                            clickable: true
                            active: root.fsrPreset === modelData
                            accentColor: V60Glass.GlassTheme.accentViolet
                            onClicked: root.fsrPreset = modelData
                        }
                    }
                }
            }
        }
    }
}
