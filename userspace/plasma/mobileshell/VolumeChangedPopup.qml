/*
 * V60Glass floating volume pill popup (mockup 06)
 * Fixes null PreferredDevice.sink TypeErrors on Plasma Mobile 6.7.4
 */

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import QtQuick.Window

import org.kde.kirigami as Kirigami
import org.kde.v60.glass as V60Glass
import org.kde.plasma.components 3.0 as PlasmaComponents
import org.kde.plasma.private.mobileshell as MobileShell
import org.kde.plasma.private.mobileshell.state as MobileShellState
import org.kde.plasma.private.volume
import org.kde.layershell 1.0 as LayerShell

Window {
    id: window

    width: osd.width + 12
    height: cards.implicitHeight + 12 + cards.openOffset

    onWidthChanged: if (visible) window.updateTouchRegion()
    visible: false

    LayerShell.Window.scope: "overlay"
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone

    Kirigami.Theme.colorSet: Kirigami.Theme.View
    Kirigami.Theme.inherit: false
    color: "transparent"

    function showOverlay() {
        if (cards.state == "closed") {
            hideTimer.stop()
            window.open()
        } else if (!volDrag.pressed) {
            hideTimer.restart()
        }
    }

    function open() {
        ShellUtil.setInputTransparent(window, true)
        window.visible = true
        cards.state = "open"
    }

    function close() {
        cards.state = "closed"
        ShellUtil.setInputTransparent(window, true)
    }

    function updateTouchRegion() {
        ShellUtil.setInputRegion(window, Qt.rect(0, cards.openOffset, window.width, cards.implicitHeight + 12))
    }

    Timer {
        id: hideTimer
        interval: 2200
        running: false
        onTriggered: window.close()
    }

    Component.onCompleted: {
        window.close()
        visible = false
    }

    ColumnLayout {
        id: cards
        visible: window.visible
        width: parent.width
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        readonly property real closedOffset: -(cards.implicitHeight + 18)
        readonly property real openOffset: Kirigami.Units.gridUnit + 14
        property real offset: closedOffset

        state: "closed"
        states: [
            State { name: "open"; PropertyChanges { target: cards; offset: openOffset } },
            State { name: "closed"; PropertyChanges { target: cards; offset: closedOffset } }
        ]

        transitions: Transition {
            SequentialAnimation {
                PropertyAnimation {
                    properties: "offset"
                    easing.type: cards.state == "open" ? Easing.OutQuint : Easing.InQuint
                    duration: 240
                }
                ScriptAction {
                    script: {
                        if (cards.state == "open") {
                            hideTimer.restart()
                            ShellUtil.setInputTransparent(window, false)
                            window.updateTouchRegion()
                        } else {
                            hideTimer.stop()
                            window.visible = false
                        }
                    }
                }
            }
        }

        Rectangle {
            id: osd
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: Math.min(340, Screen.width - 36)
            implicitHeight: 54
            radius: height / 2
            color: Qt.rgba(0.10, 0.13, 0.18, 0.78)
            border.width: 1
            border.color: Qt.rgba(1.0, 1.0, 1.0, 0.28)

            transform: [ Translate { y: cards.offset } ]

            readonly property var sink: PreferredDevice.sink
            readonly property real ratio: (sink && PulseAudio.NormalVolume > 0)
                ? Math.max(0, Math.min(1, sink.volume / PulseAudio.NormalVolume))
                : 0
            readonly property bool isMuted: !sink || sink.muted

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10

                // Mute toggle button
                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 18
                    color: osd.isMuted ? Qt.rgba(1, 1, 1, 0.14) : V60Glass.GlassTheme.accentCoral

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 20; height: 20
                        source: osd.isMuted ? "audio-volume-muted-symbolic" : "audio-volume-high-symbolic"
                        isMask: true
                        color: "#FFFFFF"
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            hideTimer.restart()
                            if (osd.sink) osd.sink.muted = !osd.sink.muted
                        }
                    }
                }

                // Thick coral glass slider track
                Item {
                    id: track
                    Layout.fillWidth: true
                    Layout.preferredHeight: 16
                    Layout.alignment: Qt.AlignVCenter

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, 0.18)
                    }

                    Rectangle {
                        width: osd.isMuted ? 0 : Math.max(height, track.width * osd.ratio)
                        height: parent.height
                        radius: height / 2
                        color: V60Glass.GlassTheme.accentCoral
                    }

                    Rectangle {
                        visible: !osd.isMuted
                        width: 20; height: 20; radius: 10
                        y: (track.height - height) / 2
                        x: Math.max(0, Math.min(track.width - width, track.width * osd.ratio - width / 2))
                        color: V60Glass.GlassTheme.accentCoral
                        border.width: 2
                        border.color: "#FFFFFF"
                    }

                    MouseArea {
                        id: volDrag
                        anchors.fill: parent
                        anchors.topMargin: -14
                        anchors.bottomMargin: -14

                        function apply(mx) {
                            if (!osd.sink) return
                            var r = Math.max(0, Math.min(1, mx / width))
                            var val = Math.round(r * PulseAudio.NormalVolume)
                            osd.sink.volume = val
                            osd.sink.muted = (val === 0)
                        }

                        onPressed: (mouse) => { hideTimer.stop(); apply(mouse.x) }
                        onPositionChanged: (mouse) => apply(mouse.x)
                        onReleased: hideTimer.restart()
                        onCanceled: hideTimer.restart()
                    }
                }

                // Percentage readout
                Text {
                    Layout.preferredWidth: 38
                    horizontalAlignment: Text.AlignRight
                    text: osd.isMuted ? "0%" : Math.round(osd.ratio * 100) + "%"
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: "#FFFFFF"
                }

                // Expand full mixer button
                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: 17
                    color: Qt.rgba(1, 1, 1, 0.14)

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 18; height: 18
                        source: "configure-symbolic"
                        isMask: true
                        color: "#FFFFFF"
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            window.close()
                            MobileShellState.ShellDBusClient.showVolumeOSD()
                        }
                    }
                }
            }
        }
    }
}
