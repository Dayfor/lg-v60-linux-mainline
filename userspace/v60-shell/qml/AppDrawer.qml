import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "."

Rectangle {
    id: root
    property bool isWide: false
    signal closeRequested()

    color: Qt.rgba(0.05, 0.06, 0.08, 0.98)

    property string query: ""

    property var filteredApps: {
        var q = query.trim().toLowerCase()
        var out = []
        for (var i = 0; i < Shell.apps.length; i++) {
            var a = Shell.apps[i]
            if (q.length === 0 || a.name.toLowerCase().indexOf(q) !== -1) {
                out.push(a)
            }
        }
        return out
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: Theme.barHeight + 10
        anchors.bottomMargin: Theme.navHeight + 8
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 14

        // Header + search bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                width: 42; height: 42; radius: 21
                color: Theme.surfaceHigh
                Text { anchors.centerIn: parent; text: "←"; font.pixelSize: 20; color: Theme.textPrimary }
                MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.maximumWidth: root.isWide ? 480 : 9999
                height: 44
                radius: 22
                color: Theme.surfaceHigh

                QQC2.TextField {
                    anchors.fill: parent
                    leftPadding: 18; rightPadding: 18
                    verticalAlignment: Text.AlignVCenter
                    background: Item {}
                    color: Theme.textPrimary
                    font.pixelSize: 15
                    placeholderText: "Buscar aplicaciones…"
                    placeholderTextColor: Theme.textSecondary
                    onTextChanged: root.query = text
                }
            }
        }

        // Responsive A-Z GridView (auto columns for phone portrait, landscape & DP-Alt!)
        GridView {
            id: grid
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            interactive: true
            boundsBehavior: Flickable.StopAtBounds

            readonly property int cols: Math.max(4, Math.floor(width / 96))
            cellWidth: Math.floor(width / cols)
            cellHeight: 96

            model: root.filteredApps

            delegate: Item {
                required property var modelData
                width: grid.cellWidth
                height: grid.cellHeight

                ColumnLayout {
                    anchors.centerIn: parent
                    width: parent.width - 8
                    spacing: 6

                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        width: 48; height: 48
                        scale: appMa.pressed ? 0.88 : 1.0
                        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                        Image {
                            id: appIconImg
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectFit
                            source: {
                                var ic = modelData.icon || ""
                                if (ic === "") return ""
                                if (ic.indexOf("/") === 0) return "file://" + ic
                                return "image://icon/" + ic
                            }
                            visible: status === Image.Ready
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 16
                            color: Theme.surfaceHigh
                            border.width: 1; border.color: Theme.outline
                            visible: appIconImg.status !== Image.Ready
                            Text {
                                anchors.centerIn: parent
                                text: modelData.letter
                                font.pixelSize: 18; font.weight: Font.Bold
                                color: Theme.accent
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData.name
                        font.pixelSize: 11
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    id: appMa
                    anchors.fill: parent
                    onClicked: {
                        Shell.launchApp(modelData.exec)
                        root.closeRequested()
                    }
                    onPressAndHold: {
                        Shell.toggleFavorite(modelData.name)
                    }
                }

                // Small star badge when pinned to HomeScreen
                Rectangle {
                    visible: Shell.isFavorite(modelData.name)
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 6
                    anchors.rightMargin: 12
                    width: 16; height: 16; radius: 8
                    color: Theme.accent
                    Text { anchors.centerIn: parent; text: "★"; font.pixelSize: 9; color: "#FFFFFF" }
                }
            }
        }
    }
}
