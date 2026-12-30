/*
 * LG V60 ThinQ — Clean One UI / iOS style frosted pill switch.
 */
import QtQuick

Item {
    id: sw
    property bool checked: false
    property bool busy: false
    signal toggled(bool value)

    implicitWidth: 50
    implicitHeight: 28
    opacity: busy ? 0.55 : 1.0

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: sw.checked ? "#2563EB" : Qt.rgba(0.06, 0.14, 0.24, 0.18)
        border.width: 1
        border.color: sw.checked ? "#1D4ED8" : Qt.rgba(1.0, 1.0, 1.0, 0.65)

        Behavior on color { ColorAnimation { duration: 140 } }

        Rectangle {
            width: 22
            height: 22
            radius: 11
            y: 3
            x: sw.checked ? (parent.width - width - 3) : 3
            color: "#FFFFFF"

            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: !sw.busy
        onClicked: sw.toggled(!sw.checked)
    }
}
