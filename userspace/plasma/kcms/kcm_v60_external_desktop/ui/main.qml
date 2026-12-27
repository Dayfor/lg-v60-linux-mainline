import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "External Desktop (DP-Alt)"

    property string mode: "Extend"

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "🖥"
            text: "USB-C DP-Alt · kscreen-doctor · v60-hdmi-dock"
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 92
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 6
                Text { text: "DISPLAY MODE (BACKEND: v60-dp-mode)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: ["Extend", "Mirror", "External Only"]
                        delegate: V60Glass.GlassPill {
                            required property string modelData
                            Layout.fillWidth: true
                            text: modelData
                            clickable: true
                            active: root.mode === modelData
                            accentColor: V60Glass.GlassTheme.accentCyan
                            onClicked: root.mode = modelData
                        }
                    }
                }
            }
        }
    }
}
