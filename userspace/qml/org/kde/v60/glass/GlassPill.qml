import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    property string text: ""
    property string iconName: ""
    property color accentColor: GlassTheme.accentCyan
    property bool active: false
    property bool clickable: false

    signal clicked()

    implicitHeight: 32
    implicitWidth: contentRow.implicitWidth + 24
    radius: GlassTheme.pillRadius
    color: active ? accentColor : GlassTheme.glassFillStrong
    border.width: GlassTheme.borderWidth
    border.color: active ? Qt.lighter(accentColor, 1.25) : GlassTheme.specularBorder

    scale: mouseArea.pressed && clickable ? 0.96 : 1.0
    Behavior on scale { NumberAnimation { duration: 100 } }
    Behavior on color { ColorAnimation { duration: 140 } }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        Text {
            visible: root.iconName.length > 0 && root.iconName.length <= 2
            text: root.iconName
            font.pixelSize: 13
            color: root.active ? GlassTheme.textOnAccent : GlassTheme.textPrimary
        }

        Text {
            text: root.text
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: root.active ? GlassTheme.textOnAccent : GlassTheme.textPrimary
            elide: Text.ElideRight
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        enabled: root.clickable
        onClicked: root.clicked()
    }
}
