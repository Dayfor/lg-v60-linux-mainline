import QtQuick
import QtQuick.Layouts
import "."

Item {
    id: root
    property bool isWide: false
    signal closeRequested()
    signal openSettings()

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.58)
        MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }
    }

    Rectangle {
        id: panel
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.isWide ? Math.min(parent.width - 40, 520) : parent.width
        height: contentCol.implicitHeight + 36
        bottomLeftRadius: 28
        bottomRightRadius: 28
        color: Theme.surface
        border.width: 1
        border.color: Theme.outline

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left; anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: Theme.barHeight + 10
            anchors.leftMargin: 18; anchors.rightMargin: 18
            spacing: 14

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Text { text: "Configuración rápida"; font.pixelSize: 16; font.weight: Font.Bold; color: Theme.textPrimary }
                    Text { text: "CPU " + Shell.cpuTemp + "°C · RAM " + Shell.ramPct + "% · " + Shell.diskText; font.pixelSize: 11; color: Theme.textSecondary }
                }

                // Power vector icon
                Rectangle {
                    width: 38; height: 38; radius: 19; color: Theme.surfaceHigh
                    Canvas {
                        anchors.centerIn: parent; width: 18; height: 18
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = Theme.textPrimary; ctx.lineWidth = 2; ctx.lineCap = "round"
                            ctx.beginPath(); ctx.arc(9, 10, 6, -Math.PI * 0.25, Math.PI * 1.25); ctx.stroke()
                            ctx.beginPath(); ctx.moveTo(9, 2); ctx.lineTo(9, 8); ctx.stroke()
                        }
                    }
                    MouseArea { anchors.fill: parent; onClicked: Shell.powerDialog() }
                }

                // Settings vector icon
                Rectangle {
                    width: 38; height: 38; radius: 19; color: Theme.surfaceHigh
                    Canvas {
                        anchors.centerIn: parent; width: 18; height: 18
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = Theme.textPrimary; ctx.lineWidth = 2
                            ctx.beginPath(); ctx.arc(9, 9, 3, 0, Math.PI * 2); ctx.stroke()
                            ctx.beginPath(); ctx.arc(9, 9, 6.5, 0, Math.PI * 2); ctx.stroke()
                        }
                    }
                    MouseArea { anchors.fill: parent; onClicked: { root.openSettings(); root.closeRequested() } }
                }
            }

            // 2-col Material You pill toggles with crisp vector icons
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                rowSpacing: 10
                columnSpacing: 10

                Repeater {
                    model: [
                        { title: "Wi-Fi", active: Shell.wifiEnabled, sub: Shell.wifiEnabled ? "Activado" : "Apagado", id: "wifi" },
                        { title: "Bluetooth", active: Shell.btEnabled, sub: Shell.btEnabled ? "Activado" : "Apagado", id: "bt" },
                        { title: "Linterna", active: Shell.torchOn, sub: Shell.torchOn ? "Encendida" : "Apagada", id: "torch" },
                        { title: "Tema oscuro", active: Shell.darkMode, sub: Shell.darkMode ? "Activado" : "Claro", id: "dark" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 62
                        radius: 22
                        color: modelData.active ? Theme.accent : Theme.surfaceHigh
                        scale: tMa.pressed ? 0.96 : 1.0
                        Behavior on scale { NumberAnimation { duration: 80 } }

                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 10

                            Canvas {
                                width: 20; height: 20
                                property string tid: modelData.id
                                property color ink: modelData.active ? "#FFFFFF" : Theme.textPrimary
                                onInkChanged: requestPaint()
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    ctx.strokeStyle = ink; ctx.fillStyle = ink; ctx.lineWidth = 2; ctx.lineCap = "round"; ctx.lineJoin = "round"
                                    if (tid === "wifi") {
                                        ctx.beginPath(); ctx.arc(10, 15, 9, -Math.PI * 0.78, -Math.PI * 0.22); ctx.stroke()
                                        ctx.beginPath(); ctx.arc(10, 15, 5.5, -Math.PI * 0.78, -Math.PI * 0.22); ctx.stroke()
                                        ctx.beginPath(); ctx.arc(10, 15, 1.5, 0, Math.PI * 2); ctx.fill()
                                    } else if (tid === "bt") {
                                        ctx.beginPath(); ctx.moveTo(6, 6); ctx.lineTo(14, 14); ctx.lineTo(10, 18); ctx.lineTo(10, 2); ctx.lineTo(14, 6); ctx.lineTo(6, 14); ctx.stroke()
                                    } else if (tid === "torch") {
                                        ctx.beginPath(); ctx.moveTo(11, 2); ctx.lineTo(5, 11); ctx.lineTo(10, 11); ctx.lineTo(9, 18); ctx.lineTo(15, 9); ctx.lineTo(10, 9); ctx.closePath(); ctx.fill()
                                    } else {
                                        ctx.beginPath(); ctx.arc(10, 10, 6, 0.3, Math.PI * 1.7); ctx.stroke()
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 1
                                Text { text: modelData.title; font.pixelSize: 14; font.weight: Font.Bold; color: modelData.active ? "#FFFFFF" : Theme.textPrimary }
                                Text { text: modelData.sub; font.pixelSize: 11; color: modelData.active ? Qt.rgba(1,1,1,0.85) : Theme.textSecondary }
                            }
                        }

                        MouseArea {
                            id: tMa
                            anchors.fill: parent
                            onClicked: {
                                if (modelData.id === "wifi") Shell.toggleWifi()
                                else if (modelData.id === "bt") Shell.toggleBt()
                                else if (modelData.id === "torch") Shell.toggleTorch()
                                else if (modelData.id === "dark") Shell.setDarkMode(!Shell.darkMode)
                            }
                        }
                    }
                }
            }

            // Brightness slider with vector sun icon
            RowLayout {
                Layout.fillWidth: true; spacing: 12
                Canvas {
                    width: 18; height: 18
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = Theme.textPrimary; ctx.fillStyle = Theme.textPrimary; ctx.lineWidth = 1.8
                        ctx.beginPath(); ctx.arc(9, 9, 4, 0, Math.PI * 2); ctx.fill()
                        for (var i = 0; i < 8; i++) {
                            var a = i * Math.PI / 4
                            ctx.beginPath(); ctx.moveTo(9 + Math.cos(a) * 6, 9 + Math.sin(a) * 6); ctx.lineTo(9 + Math.cos(a) * 8.5, 9 + Math.sin(a) * 8.5); ctx.stroke()
                        }
                    }
                }
                Item {
                    Layout.fillWidth: true; height: 28
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 12; radius: 6; color: Theme.surfaceHigh }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Math.max(12, parent.width * (Shell.brightness / 100.0)); height: 12; radius: 6; color: Theme.accent }
                    MouseArea {
                        anchors.fill: parent
                        onPressed: (m) => Shell.setBrightness(Math.round(m.x / width * 100))
                        onPositionChanged: (m) => Shell.setBrightness(Math.round(m.x / width * 100))
                    }
                }
                Text { Layout.preferredWidth: 38; horizontalAlignment: Text.AlignRight; text: Shell.brightness + "%"; font.pixelSize: 12; color: Theme.textSecondary }
            }

            // Volume slider with vector speaker icon
            RowLayout {
                Layout.fillWidth: true; spacing: 12
                Canvas {
                    width: 18; height: 18
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.fillStyle = Theme.textPrimary; ctx.strokeStyle = Theme.textPrimary; ctx.lineWidth = 1.8; ctx.lineCap = "round"
                        ctx.beginPath(); ctx.moveTo(3, 6.5); ctx.lineTo(6.5, 6.5); ctx.lineTo(10.5, 3); ctx.lineTo(10.5, 15); ctx.lineTo(6.5, 11.5); ctx.lineTo(3, 11.5); ctx.closePath(); ctx.fill()
                        ctx.beginPath(); ctx.arc(10.5, 9, 4.5, -Math.PI * 0.35, Math.PI * 0.35); ctx.stroke()
                    }
                }
                Item {
                    Layout.fillWidth: true; height: 28
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 12; radius: 6; color: Theme.surfaceHigh }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Shell.volume > 0 ? Math.max(12, parent.width * (Shell.volume / 100.0)) : 0; height: 12; radius: 6; color: Theme.accent }
                    MouseArea {
                        anchors.fill: parent
                        onPressed: (m) => Shell.setVolume(Math.round(m.x / width * 100))
                        onPositionChanged: (m) => Shell.setVolume(Math.round(m.x / width * 100))
                    }
                }
                Text { Layout.preferredWidth: 38; horizontalAlignment: Text.AlignRight; text: Shell.volume + "%"; font.pixelSize: 12; color: Theme.textSecondary }
            }

            // MPRIS2 media player card (shown cleanly when active or idle)
            Rectangle {
                Layout.fillWidth: true
                height: 60
                radius: 20
                color: Theme.surfaceHigh

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16; anchors.rightMargin: 14
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: Shell.mediaTitle !== "" ? Shell.mediaTitle : "Multimedia"
                            font.pixelSize: 13; font.weight: Font.Bold; color: Theme.textPrimary
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: Shell.mediaArtist !== "" ? Shell.mediaArtist : "Sin reproducción activa"
                            font.pixelSize: 11; color: Theme.textSecondary
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        width: 30; height: 30; radius: 15; color: Qt.rgba(1,1,1,0.08)
                        Text { anchors.centerIn: parent; text: "⏮"; font.pixelSize: 12; color: Theme.textPrimary }
                        MouseArea { anchors.fill: parent; onClicked: Shell.mediaAction("prev") }
                    }
                    Rectangle {
                        width: 34; height: 34; radius: 17; color: Theme.accent
                        Text { anchors.centerIn: parent; text: Shell.mediaPlaying ? "⏸" : "▶"; font.pixelSize: 12; color: "#FFFFFF" }
                        MouseArea { anchors.fill: parent; onClicked: Shell.mediaAction("toggle") }
                    }
                    Rectangle {
                        width: 30; height: 30; radius: 15; color: Qt.rgba(1,1,1,0.08)
                        Text { anchors.centerIn: parent; text: "⏭"; font.pixelSize: 12; color: Theme.textPrimary }
                        MouseArea { anchors.fill: parent; onClicked: Shell.mediaAction("next") }
                    }
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 2
                width: 44; height: 4; radius: 2
                color: Theme.outline
                MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: root.closeRequested() }
            }
        }
    }
}
