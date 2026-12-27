/*
 * V60Glass Brightness Slider for LG V60 ThinQ 5G (timelm)
 * Based on org.kde.plasma.private.mobileshell BrightnessItem.qml
 */

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.v60.glass as V60Glass
import org.kde.plasma.private.mobileshell.screenbrightnessplugin as ScreenBrightness

Item {
    id: root
    implicitHeight: 54
    visible: screenBrightness.brightnessAvailable

    property double brightnessPressedValue: 1
    Behavior on brightnessPressedValue {
        NumberAnimation {
            duration: Kirigami.Units.longDuration * 2
            easing.type: Easing.InOutQuad
        }
    }

    ScreenBrightness.ScreenBrightnessUtil {
        id: screenBrightness
    }

    Rectangle {
        id: pillBg
        anchors.fill: parent
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        anchors.topMargin: 2
        anchors.bottomMargin: 2
        radius: height / 2
        color: Qt.rgba(1.0, 1.0, 1.0, 0.14)
        border.width: 1
        border.color: Qt.rgba(1.0, 1.0, 1.0, 0.28)

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12

            Kirigami.Icon {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                source: "high-brightness"
                isMask: true
                color: "#FFFFFF"
            }

            Item {
                id: track
                Layout.fillWidth: true
                Layout.preferredHeight: 20
                Layout.alignment: Qt.AlignVCenter

                readonly property real ratio: screenBrightness.maxBrightness > 1
                    ? Math.max(0, Math.min(1, (screenBrightness.brightness - 1) / (screenBrightness.maxBrightness - 1)))
                    : 0.5

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Qt.rgba(1.0, 1.0, 1.0, 0.18)
                }

                Rectangle {
                    width: Math.max(height, track.width * track.ratio)
                    height: parent.height
                    radius: height / 2
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#00D4FF" }
                        GradientStop { position: 1.0; color: "#38BDF8" }
                    }
                }

                Rectangle {
                    width: 24
                    height: 24
                    radius: 12
                    y: (track.height - height) / 2
                    x: Math.max(0, Math.min(track.width - width, track.width * track.ratio - width / 2))
                    color: "#00C8F8"
                    border.width: 2.5
                    border.color: "#FFFFFF"
                }

                MouseArea {
                    id: dragArea
                    anchors.fill: parent
                    anchors.topMargin: -14
                    anchors.bottomMargin: -14

                    function apply(mx) {
                        var r = Math.max(0, Math.min(1, mx / width))
                        var v = Math.round(1 + r * (screenBrightness.maxBrightness - 1))
                        screenBrightness.brightness = v
                    }

                    onPressed: (mouse) => {
                        apply(mouse.x)
                        brightnessPressedTimer.restart()
                    }
                    onPositionChanged: (mouse) => apply(mouse.x)
                    onReleased: {
                        brightnessPressedTimer.stop()
                        brightnessPressedValue = 1
                    }
                    onCanceled: {
                        brightnessPressedTimer.stop()
                        brightnessPressedValue = 1
                    }
                }
            }

            Text {
                Layout.preferredWidth: 42
                horizontalAlignment: Text.AlignRight
                Layout.alignment: Qt.AlignVCenter
                text: Math.round(track.ratio * 100) + "%"
                font.pixelSize: 13
                font.weight: Font.Bold
                color: "#FFFFFF"
            }
        }
    }

    Timer {
        id: brightnessPressedTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (dragArea.pressed) {
                brightnessPressedValue = 0.25
            }
        }
    }
}
