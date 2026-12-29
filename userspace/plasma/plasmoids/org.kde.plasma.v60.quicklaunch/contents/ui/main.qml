import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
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

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 6

                RowLayout {
                    spacing: 6
                    Kirigami.Icon {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        source: "system-search-symbolic"
                        isMask: true
                        color: "#152232"
                    }
                    Text {
                        text: "Quick Launch"
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: "#152232"
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: 17
                    color: Qt.rgba(0.08, 0.14, 0.22, 0.10)

                    QQC2.TextField {
                        anchors.fill: parent
                        leftPadding: 12
                        rightPadding: 12
                        verticalAlignment: Text.AlignVCenter
                        background: Item {}
                        color: "#152232"
                        font.pixelSize: 11
                        placeholderText: "Run or search..."
                        placeholderTextColor: Qt.rgba(0.08, 0.14, 0.22, 0.55)
                        onAccepted: {
                            var q = text.trim()
                            if (q.length > 0) {
                                exec.connectSource("krunner " + JSON.stringify(q))
                                text = ""
                            } else {
                                exec.connectSource("qdbus6 org.kde.krunner /App org.kde.krunner.App.display")
                            }
                        }
                    }
                }
            }
        }
    }
}
