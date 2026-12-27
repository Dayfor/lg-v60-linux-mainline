import QtQuick

Rectangle {
    id: root

    property bool showHandle: true
    default property alias contentData: container.data

    signal dismissRequested()

    radius: GlassTheme.sheetRadius
    color: GlassTheme.glassFillStrong
    border.width: GlassTheme.borderWidth
    border.color: GlassTheme.specularBorder
    clip: true

    Rectangle {
        id: handle
        visible: root.showHandle
        anchors.top: parent.top
        anchors.topMargin: 10
        anchors.horizontalCenter: parent.horizontalCenter
        width: 44
        height: 5
        radius: 3
        color: GlassTheme.darkMode ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(0.10, 0.16, 0.24, 0.25)

        MouseArea {
            anchors.fill: parent
            anchors.margins: -12
            onClicked: root.dismissRequested()
        }
    }

    Item {
        id: container
        anchors.top: root.showHandle ? handle.bottom : parent.top
        anchors.topMargin: root.showHandle ? 10 : 14
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.bottomMargin: 16
    }
}
