import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    property string title: ""
    property string subtitle: ""
    property string iconText: ""
    property bool active: false
    property color accentColor: GlassTheme.accentCyan

    signal clicked()
    signal pressAndHold()

    implicitHeight: 68
    implicitWidth: 180
    radius: GlassTheme.tileRadius
    color: active ? accentColor : GlassTheme.glassFill
    border.width: GlassTheme.borderWidth
    border.color: active ? Qt.lighter(accentColor, 1.22) : GlassTheme.specularBorder

    scale: area.pressed ? 0.965 : 1.0
    Behavior on scale { NumberAnimation { duration: 100 } }
    Behavior on color { ColorAnimation { duration: 150 } }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 14
        spacing: 12

        Text {
            text: root.iconText
            font.pixelSize: 22
            color: root.active ? GlassTheme.textOnAccent : GlassTheme.textPrimary
            Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1

            Text {
                text: root.title
                font.pixelSize: 14
                font.weight: Font.DemiBold
                color: root.active ? GlassTheme.textOnAccent : GlassTheme.textPrimary
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            Text {
                visible: root.subtitle.length > 0
                text: root.subtitle
                font.pixelSize: 11
                color: root.active ? Qt.rgba(1, 1, 1, 0.86) : GlassTheme.textSecondary
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        onClicked: root.clicked()
        onPressAndHold: root.pressAndHold()
    }
}
