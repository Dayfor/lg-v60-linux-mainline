import QtQuick
import QtQuick.Layouts

import org.kde.plasma.clock
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: "NoBackground"

    property string kernelVer: "7.2"
    Clock { id: clockSource }

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            var v = (data["stdout"] || "").trim()
            if (v.length > 0) root.kernelVer = v
            disconnectSource(source)
        }
    }
    Component.onCompleted: exec.connectSource("uname -r | cut -d. -f1-2")

    fullRepresentation: Item {
        implicitWidth: 368
        implicitHeight: 92

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            RowLayout {
                spacing: 10
                Text {
                    text: Qt.formatTime(clockSource.dateTime, "HH:mm")
                    font.pixelSize: 44
                    font.weight: Font.ExtraBold
                    color: "#FFFFFF"
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.28)
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: helloLbl.implicitWidth + 24
                    implicitHeight: 34
                    radius: 17
                    color: Qt.rgba(0.94, 0.98, 1.0, 0.78)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.92)

                    Text {
                        id: helloLbl
                        anchors.centerIn: parent
                        text: "HELLO..!"
                        font.pixelSize: 13
                        font.weight: Font.ExtraBold
                        font.letterSpacing: 0.6
                        color: "#122030"
                    }
                }
                Item { Layout.fillWidth: true }
            }

            Text {
                text: clockSource.dateTime.toLocaleDateString(Qt.locale("en_US"), "ddd dd MMM yyyy").toUpperCase() + "  //  Linux " + root.kernelVer
                font.pixelSize: 11
                font.weight: Font.Bold
                font.letterSpacing: 0.5
                color: Qt.rgba(1, 1, 1, 0.92)
                style: Text.Raised
                styleColor: Qt.rgba(0, 0, 0, 0.25)
            }
        }
    }
}
