import QtQuick
import QtQuick.Layouts
import "."

Rectangle {
    id: root
    property bool isWide: false
    signal closeRequested()

    color: Theme.bg

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: Theme.barHeight + 10
        anchors.bottomMargin: Theme.navHeight + 8
        anchors.leftMargin: root.isWide ? 32 : 16
        anchors.rightMargin: root.isWide ? 32 : 16
        spacing: 14

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Rectangle {
                width: 40; height: 40; radius: 20
                color: Theme.surfaceHigh
                Text { anchors.centerIn: parent; text: "←"; font.pixelSize: 20; color: Theme.textPrimary }
                MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }
            }
            Text {
                Layout.fillWidth: true
                text: "Ajustes (V60 Shell)"
                font.pixelSize: 20; font.weight: Font.Bold; color: Theme.textPrimary
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: contentCol.implicitHeight + 24
            clip: true

            ColumnLayout {
                id: contentCol
                width: Math.min(parent.width, root.isWide ? 760 : 9999)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14

                // Theme & Accent
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: themeCol.implicitHeight + 28
                    radius: Theme.radiusMd
                    color: Theme.surface
                    border.width: 1; border.color: Theme.outline

                    ColumnLayout {
                        id: themeCol
                        anchors.fill: parent; anchors.margins: 14; spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            Text { Layout.fillWidth: true; text: "Tema oscuro"; font.pixelSize: 15; font.weight: Font.Medium; color: Theme.textPrimary }
                            Rectangle {
                                width: 52; height: 30; radius: 15
                                color: Shell.darkMode ? Theme.accent : Theme.surfaceHigh
                                Rectangle {
                                    width: 24; height: 24; radius: 12; color: "#FFFFFF"
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Shell.darkMode ? 25 : 3
                                    Behavior on x { NumberAnimation { duration: 140 } }
                                }
                                MouseArea { anchors.fill: parent; onClicked: Shell.setDarkMode(!Shell.darkMode) }
                            }
                        }

                        Text { text: "Color de acento"; font.pixelSize: 13; color: Theme.textSecondary }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 10
                            Repeater {
                                model: ["#4C8DFF", "#22C55E", "#F43F5E", "#A855F7", "#F59E0B", "#06B6D4"]
                                delegate: Rectangle {
                                    required property string modelData
                                    width: 36; height: 36; radius: 18
                                    color: modelData
                                    border.width: Shell.accentColor.toLowerCase() === modelData.toLowerCase() ? 3 : 0
                                    border.color: Theme.textPrimary
                                    MouseArea { anchors.fill: parent; onClicked: Shell.setAccent(modelData) }
                                }
                            }
                            Item { Layout.fillWidth: true }
                        }
                    }
                }

                // Dynamic Wallpaper Picker
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 190
                    radius: Theme.radiusMd
                    color: Theme.surface
                    border.width: 1; border.color: Theme.outline

                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 14; spacing: 10
                        Text { text: "Fondo de pantalla (" + Shell.wallpapers.length + ")"; font.pixelSize: 15; font.weight: Font.Medium; color: Theme.textPrimary }

                        ListView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            orientation: ListView.Horizontal
                            spacing: 10
                            clip: true
                            model: Shell.wallpapers

                            delegate: Rectangle {
                                required property string modelData
                                width: 84; height: 128; radius: 14
                                color: Theme.surfaceHigh; clip: true
                                border.width: Shell.wallpaper === modelData ? 2.5 : 0
                                border.color: Theme.accent
                                Image {
                                    anchors.fill: parent
                                    source: modelData
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                }
                                MouseArea { anchors.fill: parent; onClicked: Shell.setWallpaper(modelData) }
                            }
                        }
                    }
                }

                // Hardware info
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: hwCol.implicitHeight + 28
                    radius: Theme.radiusMd
                    color: Theme.surface
                    border.width: 1; border.color: Theme.outline

                    ColumnLayout {
                        id: hwCol
                        anchors.fill: parent; anchors.margins: 14; spacing: 6
                        Text { text: "Dispositivo"; font.pixelSize: 15; font.weight: Font.Medium; color: Theme.textPrimary }
                        Text { text: "LG V60 ThinQ 5G (SM8250 · timelm)"; font.pixelSize: 12; color: Theme.textSecondary }
                        Text { text: "Kernel Linux: " + Shell.kernelVersion; font.pixelSize: 12; color: Theme.textSecondary }
                        Text { text: "CPU: " + Shell.cpuTemp + "°C  ·  RAM: " + Shell.ramPct + "%  ·  Batería: " + Shell.batteryPct + "%"; font.pixelSize: 12; color: Theme.accent }
                    }
                }

                // Fullscreen mode toggle
                Rectangle {
                    Layout.fillWidth: true; height: 58; radius: Theme.radiusMd
                    color: Theme.surface
                    border.width: 1; border.color: Theme.outline
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 14
                        Text { Layout.fillWidth: true; text: "Pantalla completa (sin barra Plasma)"; font.pixelSize: 14; color: Theme.textPrimary }
                        Rectangle {
                            width: 52; height: 30; radius: 15
                            color: Shell.fullScreenMode ? Theme.accent : Theme.surfaceHigh
                            Rectangle {
                                width: 24; height: 24; radius: 12; color: "#FFFFFF"
                                anchors.verticalCenter: parent.verticalCenter
                                x: Shell.fullScreenMode ? 25 : 3
                                Behavior on x { NumberAnimation { duration: 140 } }
                            }
                            MouseArea { anchors.fill: parent; onClicked: Shell.toggleFullScreen() }
                        }
                    }
                }

                // Quick action: Lock screen
                Rectangle {
                    Layout.fillWidth: true; height: 52; radius: Theme.radiusMd
                    color: Theme.surface
                    border.width: 1; border.color: Theme.outline
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                        Text { Layout.fillWidth: true; text: "Bloquear pantalla ahora"; font.pixelSize: 14; color: Theme.accent; font.weight: Font.DemiBold }
                        Text { text: "›"; font.pixelSize: 20; color: Theme.accent }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.closeRequested()
                            Shell.locked = true
                        }
                    }
                }

                // Fallback link to Plasma Settings
                Rectangle {
                    Layout.fillWidth: true; height: 52; radius: Theme.radiusMd
                    color: Theme.surfaceHigh
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                        Text { Layout.fillWidth: true; text: "Ajustes avanzados del sistema (Linux)"; font.pixelSize: 14; color: Theme.textPrimary }
                        Text { text: "›"; font.pixelSize: 20; color: Theme.textSecondary }
                    }
                    MouseArea { anchors.fill: parent; onClicked: Shell.openSettings() }
                }
            }
        }
    }
}
