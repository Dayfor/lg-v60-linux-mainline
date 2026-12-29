import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.private.mpris as Mpris

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: "NoBackground"

    Mpris.Mpris2Model { id: mprisModel }

    readonly property var player: mprisModel.currentPlayer
    readonly property bool hasPlayer: player !== null && player !== undefined && (player.track !== "" || player.identity !== "")
    readonly property bool isPlaying: hasPlayer && player.playbackStatus === Mpris.PlaybackStatus.Playing
    readonly property real mediaRatio: (hasPlayer && player.length > 0)
        ? Math.max(0, Math.min(1, player.position / player.length))
        : 0

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => disconnectSource(source)
    }

    Timer {
        interval: 1000
        running: root.isPlaying
        repeat: true
        onTriggered: if (root.player) root.player.updatePosition()
    }

    fullRepresentation: Item {
        implicitWidth: 368
        implicitHeight: 118

        Rectangle {
            anchors.fill: parent
            anchors.margins: 4
            radius: 22
            color: Qt.rgba(0.92, 0.96, 1.0, 0.84)
            border.width: 1
            border.color: Qt.rgba(1.0, 1.0, 1.0, 0.92)

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.topMargin: 10
                anchors.bottomMargin: 8
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        width: 52; height: 52; radius: 12
                        color: "#152232"
                        clip: true

                        Image {
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            visible: root.hasPlayer && root.player.artUrl !== ""
                            source: (root.hasPlayer && root.player.artUrl !== "") ? root.player.artUrl : ""
                        }
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 24; height: 24
                            visible: !(root.hasPlayer && root.player.artUrl !== "")
                            source: "audio-x-generic-symbolic"
                            isMask: true
                            color: "#38BDF8"
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        Text {
                            Layout.fillWidth: true
                            text: root.hasPlayer
                                ? ((root.player.identity || "Media") + (root.player.artist ? " · " + root.player.artist : ""))
                                : "Media · Idle"
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: "#152232"
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.hasPlayer ? (root.player.track || "Playing") : "Tap to open Elisa"
                            font.pixelSize: 11
                            color: "#334155"
                            elide: Text.ElideRight
                        }

                        RowLayout {
                            spacing: 14
                            Kirigami.Icon {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                source: "media-skip-backward-symbolic"
                                isMask: true
                                color: root.hasPlayer ? "#152232" : Qt.rgba(0.08, 0.14, 0.22, 0.45)
                                MouseArea {
                                    anchors.fill: parent; anchors.margins: -6
                                    onClicked: if (root.player) root.player.Previous()
                                }
                            }
                            Kirigami.Icon {
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                source: root.isPlaying ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                                isMask: true
                                color: "#152232"
                                MouseArea {
                                    anchors.fill: parent; anchors.margins: -6
                                    onClicked: {
                                        if (root.hasPlayer) root.player.PlayPause()
                                        else exec.connectSource("elisa &")
                                    }
                                }
                            }
                            Kirigami.Icon {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                source: "media-skip-forward-symbolic"
                                isMask: true
                                color: root.hasPlayer ? "#152232" : Qt.rgba(0.08, 0.14, 0.22, 0.45)
                                MouseArea {
                                    anchors.fill: parent; anchors.margins: -6
                                    onClicked: if (root.player) root.player.Next()
                                }
                            }
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 8
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Qt.rgba(0.08, 0.14, 0.22, 0.15) }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: root.mediaRatio > 0 ? Math.max(4, parent.width * root.mediaRatio) : 0; height: 4; radius: 2; color: "#FF3B6B" }
                    Rectangle {
                        visible: root.mediaRatio > 0
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - 10, parent.width * root.mediaRatio - 5))
                        width: 10; height: 10; radius: 5; color: "#FF3B6B"
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(0.08, 0.14, 0.22, 0.12) }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18

                    RowLayout {
                        anchors.fill: parent
                        spacing: 6
                        Text { text: "> mobian@v60:~$"; font.family: "monospace"; font.pixelSize: 12; font.weight: Font.Bold; color: "#152232" }
                        Rectangle { width: 7; height: 2; Layout.alignment: Qt.AlignBottom; Layout.bottomMargin: 3; color: "#0EA5E9" }
                        Item { Layout.fillWidth: true }
                    }
                    MouseArea { anchors.fill: parent; onClicked: exec.connectSource("qmlkonsole &") }
                }
            }
        }
    }
}
