import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    property real value: 0.5      // 0.0 .. 1.0
    property string iconText: ""
    property color accentColor: GlassTheme.accentCyan
    property bool showPercent: true

    signal valueEdited(real newValue)

    implicitHeight: 50
    implicitWidth: 340
    radius: GlassTheme.pillRadius
    color: GlassTheme.glassFill
    border.width: GlassTheme.borderWidth
    border.color: GlassTheme.specularBorder

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 12

        Text {
            visible: root.iconText.length > 0
            text: root.iconText
            font.pixelSize: 18
            color: GlassTheme.textPrimary
            Layout.alignment: Qt.AlignVCenter
        }

        Item {
            id: track
            Layout.fillWidth: true
            Layout.preferredHeight: 16
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: GlassTheme.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.08, 0.14, 0.22, 0.12)
            }

            Rectangle {
                width: Math.max(height, track.width * Math.max(0, Math.min(1, root.value)))
                height: parent.height
                radius: height / 2
                color: root.accentColor
            }

            Rectangle {
                width: 20
                height: 20
                radius: 10
                y: (track.height - height) / 2
                x: Math.max(0, Math.min(track.width - width, track.width * root.value - width / 2))
                color: Qt.darker(root.accentColor, 1.05)
                border.width: 2
                border.color: "#FFFFFF"
            }

            MouseArea {
                anchors.fill: parent
                anchors.topMargin: -12
                anchors.bottomMargin: -12
                onPositionChanged: (mouse) => {
                    var nv = Math.max(0, Math.min(1, mouse.x / width))
                    root.value = nv
                    root.valueEdited(nv)
                }
                onPressed: (mouse) => {
                    var nv = Math.max(0, Math.min(1, mouse.x / width))
                    root.value = nv
                    root.valueEdited(nv)
                }
            }
        }

        Text {
            visible: root.showPercent
            text: Math.round(root.value * 100) + "%"
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: GlassTheme.textPrimary
            Layout.preferredWidth: 40
            horizontalAlignment: Text.AlignRight
            Layout.alignment: Qt.AlignVCenter
        }
    }
}
