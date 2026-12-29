import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: "NoBackground"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => disconnectSource(source)
    }

    fullRepresentation: Item {
        implicitWidth: 184
        implicitHeight: 96

        Rectangle {
            anchors.fill: parent
            anchors.margins: 4
            radius: 22
            color: Qt.rgba(0.92, 0.96, 1.0, 0.80)
            border.width: 1
            border.color: Qt.rgba(1.0, 1.0, 1.0, 0.90)

            RowLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 16
                    color: Qt.rgba(0.08, 0.14, 0.22, 0.10)

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 3
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: ">_"
                            font.pixelSize: 18
                            font.weight: Font.Bold
                            font.family: "monospace"
                            color: "#152232"
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "Terminal"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: "#2C3E50"
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: exec.connectSource("qmlkonsole &")
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 16
                    color: Qt.rgba(0.08, 0.14, 0.22, 0.10)

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 3
                        Canvas {
                            Layout.alignment: Qt.AlignHCenter
                            width: 24; height: 22
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                ctx.fillStyle = "#152232"
                                var bars = [6, 14, 20, 11, 17, 8]
                                for (var i = 0; i < bars.length; i++) {
                                    var h = bars[i]
                                    ctx.beginPath()
                                    ctx.roundedRect(i * 4 + 1, (height - h) / 2, 2.5, h, 1.25, 1.25)
                                    ctx.fill()
                                }
                            }
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "Telemetry"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: "#2C3E50"
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: exec.connectSource("plasma-open-settings kcm_v60_performance")
                    }
                }
            }
        }
    }
}
