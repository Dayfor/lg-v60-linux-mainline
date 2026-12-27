import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "ES9218P Quad DAC"

    property bool driverDetected: false
    property string activeFilter: "Short"

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "🎧"
            text: driverDetected ? "ES9218P · Active" : "ES9218P · Feature-gated (v60-audio-ctl)"
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 92
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 6
                Text { text: "DIGITAL FILTER"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: ["Short", "Sharp", "Slow"]
                        delegate: V60Glass.GlassPill {
                            required property string modelData
                            Layout.fillWidth: true
                            text: modelData
                            clickable: true
                            active: root.activeFilter === modelData
                            accentColor: V60Glass.GlassTheme.accentCoral
                            onClicked: root.activeFilter = modelData
                        }
                    }
                }
            }
        }
    }
}
