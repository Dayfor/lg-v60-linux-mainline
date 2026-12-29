import QtQuick
import QtQuick.Layouts
import "."

Item {
    id: root
    height: Theme.navHeight

    signal backPressed()
    signal homePressed()
    signal recentsPressed()
    signal lockPressed()

    // Subtle dark gradient scrim so icons remain legible on bright wallpapers
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.48) }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 32
        anchors.rightMargin: 32

        // Back vector chevron
        Item {
            Layout.fillWidth: true; Layout.fillHeight: true
            Canvas {
                anchors.centerIn: parent; width: 16; height: 16
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = Qt.rgba(1, 1, 1, 0.88)
                    ctx.lineWidth = 2.0; ctx.lineCap = "round"; ctx.lineJoin = "round"
                    ctx.beginPath(); ctx.moveTo(10, 3); ctx.lineTo(5, 8); ctx.lineTo(10, 13); ctx.stroke()
                }
            }
            MouseArea { anchors.fill: parent; onClicked: root.backPressed() }
        }

        // Home gesture pill
        Item {
            Layout.fillWidth: true; Layout.fillHeight: true
            Rectangle {
                anchors.centerIn: parent
                width: 96; height: 4.5; radius: 3
                color: Qt.rgba(1, 1, 1, 0.90)
            }
            MouseArea { anchors.fill: parent; onClicked: root.homePressed() }
        }

        // Recents vector square icon
        Item {
            Layout.fillWidth: true; Layout.fillHeight: true
            Canvas {
                anchors.centerIn: parent; width: 15; height: 15
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = Qt.rgba(1, 1, 1, 0.86)
                    ctx.lineWidth = 1.7
                    ctx.beginPath(); ctx.roundedRect(2.5, 2.5, 10, 10, 2.5, 2.5); ctx.stroke()
                }
            }
            MouseArea { anchors.fill: parent; onClicked: root.recentsPressed() }
        }

        // Lock vector icon
        Item {
            Layout.fillWidth: true; Layout.fillHeight: true
            Canvas {
                anchors.centerIn: parent; width: 16; height: 16
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = Qt.rgba(1, 1, 1, 0.86)
                    ctx.lineWidth = 1.6; ctx.lineCap = "round"
                    ctx.beginPath(); ctx.roundedRect(3, 7, 10, 7, 2, 2); ctx.stroke()
                    ctx.beginPath(); ctx.arc(8, 7, 3, Math.PI, 0); ctx.stroke()
                }
            }
            MouseArea { anchors.fill: parent; onClicked: root.lockPressed() }
        }
    }
}
