import QtQuick
import QtQuick.Layouts
import "."

Item {
    id: root
    property bool isWide: false
    signal closeRequested()
    signal openSettings()
    signal openPowerMenu()
    signal openVolumePanel()

    readonly property color glassBg: Theme.dark ? Qt.rgba(0.08, 0.11, 0.16, 0.90) : Qt.rgba(0.89, 0.94, 0.98, 0.88)
    readonly property color glassTile: Theme.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.68)
    readonly property color glassBorder: Theme.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.90)
    readonly property color ink: Theme.dark ? "#F1F5F9" : "#0F172A"
    readonly property color inkSub: Theme.dark ? "#94A3B8" : "#475569"

    property string clockStr: Qt.formatTime(new Date(), "HH:mm")
    property string dateStr: new Date().toLocaleDateString(Qt.locale(), "ddd, d MMM")
    Timer {
        interval: 10000
        running: root.visible
        repeat: true
        onTriggered: {
            var d = new Date()
            root.clockStr = Qt.formatTime(d, "HH:mm")
            root.dateStr = d.toLocaleDateString(Qt.locale(), "ddd, d MMM")
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.42)
        MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }
    }

    Rectangle {
        id: panel
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.isWide ? Math.min(parent.width - 40, 520) : parent.width
        height: Math.min(parent.height - 24, contentCol.implicitHeight + 34)
        bottomLeftRadius: 30
        bottomRightRadius: 30
        color: root.glassBg
        border.width: 1
        border.color: root.glassBorder

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left; anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: Theme.barHeight + 12
            anchors.leftMargin: 18; anchors.rightMargin: 18
            spacing: 12

            // Header: Big clock + date + kernel telemetry + Power/Settings icons (05_quick_settings)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Text { text: root.clockStr; font.pixelSize: 28; font.weight: Font.Bold; color: root.ink }
                    Text { text: root.dateStr + " · CPU " + Shell.cpuTemp + "°C · RAM " + Shell.ramPct + "%"; font.pixelSize: 11; color: root.inkSub }
                }

                // Power button -> PowerMenu
                Rectangle {
                    width: 40; height: 40; radius: 20
                    color: root.glassTile; border.width: 1; border.color: root.glassBorder
                    Canvas {
                        anchors.centerIn: parent; width: 18; height: 18
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = root.ink; ctx.lineWidth = 2; ctx.lineCap = "round"
                            ctx.beginPath(); ctx.arc(9, 10, 6, -Math.PI * 0.25, Math.PI * 1.25); ctx.stroke()
                            ctx.beginPath(); ctx.moveTo(9, 2); ctx.lineTo(9, 8); ctx.stroke()
                        }
                    }
                    MouseArea { anchors.fill: parent; onClicked: { root.openPowerMenu(); root.closeRequested() } }
                }

                // Settings button
                Rectangle {
                    width: 40; height: 40; radius: 20
                    color: root.glassTile; border.width: 1; border.color: root.glassBorder
                    Canvas {
                        anchors.centerIn: parent; width: 18; height: 18
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = root.ink; ctx.lineWidth = 2
                            ctx.beginPath(); ctx.arc(9, 9, 3, 0, Math.PI * 2); ctx.stroke()
                            ctx.beginPath(); ctx.arc(9, 9, 6.5, 0, Math.PI * 2); ctx.stroke()
                        }
                    }
                    MouseArea { anchors.fill: parent; onClicked: { root.openSettings(); root.closeRequested() } }
                }
            }

            // Vibrant 2x3 quick tiles (Wi-Fi cyan, BT purple, Quad DAC coral, Torch orange, Dark Mode, Volume)
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                rowSpacing: 10
                columnSpacing: 10

                Repeater {
                    model: [
                        { id: "wifi",  title: "Wi-Fi",      sub: Shell.wifiEnabled ? (Shell.wifiSsid !== "" ? Shell.wifiSsid : "On") : "Off", active: Shell.wifiEnabled, bg: "#00D4FF", inkOn: "#0F172A" },
                        { id: "bt",    title: "Bluetooth",  sub: Shell.btEnabled ? "On" : "Off", active: Shell.btEnabled, bg: "#7C3AED", inkOn: "#FFFFFF" },
                        { id: "dac",   title: "Quad DAC",   sub: Shell.audioMuted ? "Muted" : ("Vol " + Shell.volume + "%"), active: !Shell.audioMuted, bg: "#FF3B6B", inkOn: "#FFFFFF" },
                        { id: "torch", title: "Linterna",   sub: Shell.torchOn ? "Encendida" : "Apagada", active: Shell.torchOn, bg: "#FF8A5B", inkOn: "#FFFFFF" },
                        { id: "dark",  title: "Tema oscuro",sub: Shell.darkMode ? "Activado" : "Claro", active: Shell.darkMode, bg: "#3B82F6", inkOn: "#FFFFFF" },
                        { id: "shot",  title: "Captura",    sub: "Guardar pantalla", active: false, bg: "#10B981", inkOn: "#FFFFFF" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 60
                        radius: 22
                        color: modelData.active ? modelData.bg : root.glassTile
                        border.width: modelData.active ? 0 : 1
                        border.color: root.glassBorder
                        scale: tMa.pressed ? 0.96 : 1.0
                        Behavior on scale { NumberAnimation { duration: 80 } }

                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 10
                            Canvas {
                                width: 20; height: 20
                                property string tid: modelData.id
                                property color c: modelData.active ? modelData.inkOn : root.ink
                                onCChanged: requestPaint()
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    ctx.strokeStyle = c; ctx.fillStyle = c; ctx.lineWidth = 2; ctx.lineCap = "round"; ctx.lineJoin = "round"
                                    if (tid === "wifi") {
                                        ctx.beginPath(); ctx.arc(10, 15, 9, -Math.PI * 0.78, -Math.PI * 0.22); ctx.stroke()
                                        ctx.beginPath(); ctx.arc(10, 15, 5.5, -Math.PI * 0.78, -Math.PI * 0.22); ctx.stroke()
                                        ctx.beginPath(); ctx.arc(10, 15, 1.5, 0, Math.PI * 2); ctx.fill()
                                    } else if (tid === "bt") {
                                        ctx.beginPath(); ctx.moveTo(6, 6); ctx.lineTo(14, 14); ctx.lineTo(10, 18); ctx.lineTo(10, 2); ctx.lineTo(14, 6); ctx.lineTo(6, 14); ctx.stroke()
                                    } else if (tid === "dac") {
                                        ctx.beginPath(); ctx.arc(10, 11, 6, Math.PI, 0); ctx.stroke()
                                        ctx.fillRect(3, 10.5, 2.5, 5); ctx.fillRect(14.5, 10.5, 2.5, 5)
                                    } else if (tid === "torch") {
                                        ctx.beginPath(); ctx.moveTo(11, 2); ctx.lineTo(5, 11); ctx.lineTo(10, 11); ctx.lineTo(9, 18); ctx.lineTo(15, 9); ctx.lineTo(10, 9); ctx.closePath(); ctx.fill()
                                    } else if (tid === "dark") {
                                        ctx.beginPath(); ctx.arc(10, 10, 6, 0.3, Math.PI * 1.7); ctx.stroke()
                                    } else {
                                        ctx.strokeRect(3, 5, 14, 10)
                                        ctx.beginPath(); ctx.arc(10, 10, 2.5, 0, Math.PI * 2); ctx.stroke()
                                    }
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 0
                                Text { text: modelData.title; font.pixelSize: 13; font.weight: Font.Bold; color: modelData.active ? modelData.inkOn : root.ink; elide: Text.ElideRight }
                                Text { text: modelData.sub; font.pixelSize: 10; color: modelData.active ? Qt.rgba(modelData.inkOn.r, modelData.inkOn.g, modelData.inkOn.b, 0.80) : root.inkSub; elide: Text.ElideRight }
                            }
                        }

                        MouseArea {
                            id: tMa
                            anchors.fill: parent
                            onClicked: {
                                if (modelData.id === "wifi") Shell.toggleWifi()
                                else if (modelData.id === "bt") Shell.toggleBt()
                                else if (modelData.id === "dac") { root.openVolumePanel(); root.closeRequested() }
                                else if (modelData.id === "torch") Shell.toggleTorch()
                                else if (modelData.id === "dark") Shell.setDarkMode(!Shell.darkMode)
                                else if (modelData.id === "shot") { root.closeRequested(); Shell.takeScreenshot() }
                            }
                        }
                    }
                }
            }

            // Cyan brightness pill slider
            Rectangle {
                Layout.fillWidth: true; height: 42; radius: 21
                color: root.glassTile; border.width: 1; border.color: root.glassBorder
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 10
                    Canvas {
                        width: 18; height: 18
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = root.ink; ctx.fillStyle = root.ink; ctx.lineWidth = 1.8
                            ctx.beginPath(); ctx.arc(9, 9, 3.8, 0, Math.PI * 2); ctx.fill()
                            for (var i = 0; i < 8; i++) {
                                var a = i * Math.PI / 4
                                ctx.beginPath(); ctx.moveTo(9 + Math.cos(a) * 5.8, 9 + Math.sin(a) * 5.8); ctx.lineTo(9 + Math.cos(a) * 8.2, 9 + Math.sin(a) * 8.2); ctx.stroke()
                            }
                        }
                    }
                    Item {
                        Layout.fillWidth: true; height: 26
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 12; radius: 6; color: Theme.dark ? Qt.rgba(0,0,0,0.32) : Qt.rgba(0,0,0,0.10) }
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Math.max(12, parent.width * (Shell.brightness / 100.0)); height: 12; radius: 6; color: "#00D4FF" }
                        MouseArea {
                            anchors.fill: parent
                            onPressed: (m) => Shell.setBrightness(Math.round(m.x / width * 100))
                            onPositionChanged: (m) => Shell.setBrightness(Math.round(m.x / width * 100))
                        }
                    }
                    Text { Layout.preferredWidth: 34; horizontalAlignment: Text.AlignRight; text: Shell.brightness + "%"; font.pixelSize: 11; font.weight: Font.DemiBold; color: root.ink }
                }
            }

            // Coral volume pill slider (tap speaker icon -> VolumePanel)
            Rectangle {
                Layout.fillWidth: true; height: 42; radius: 21
                color: root.glassTile; border.width: 1; border.color: root.glassBorder
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 10
                    Item {
                        width: 22; height: 22
                        Canvas {
                            anchors.centerIn: parent; width: 18; height: 18
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                ctx.fillStyle = root.ink; ctx.strokeStyle = root.ink; ctx.lineWidth = 1.8; ctx.lineCap = "round"
                                ctx.beginPath(); ctx.moveTo(3, 6.5); ctx.lineTo(6.5, 6.5); ctx.lineTo(10.5, 3); ctx.lineTo(10.5, 15); ctx.lineTo(6.5, 11.5); ctx.lineTo(3, 11.5); ctx.closePath(); ctx.fill()
                                ctx.beginPath(); ctx.arc(10.5, 9, 4.5, -Math.PI * 0.35, Math.PI * 0.35); ctx.stroke()
                            }
                        }
                        MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: { root.openVolumePanel(); root.closeRequested() } }
                    }
                    Item {
                        Layout.fillWidth: true; height: 26
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 12; radius: 6; color: Theme.dark ? Qt.rgba(0,0,0,0.32) : Qt.rgba(0,0,0,0.10) }
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Shell.audioMuted ? 0 : Math.max(12, parent.width * (Shell.volume / 100.0)); height: 12; radius: 6; color: "#FF3B6B" }
                        MouseArea {
                            anchors.fill: parent
                            onPressed: (m) => Shell.setVolume(Math.round(m.x / width * 100))
                            onPositionChanged: (m) => Shell.setVolume(Math.round(m.x / width * 100))
                        }
                    }
                    Text { Layout.preferredWidth: 34; horizontalAlignment: Text.AlignRight; text: Shell.audioMuted ? "M" : (Shell.volume + "%"); font.pixelSize: 11; font.weight: Font.DemiBold; color: root.ink }
                }
            }

            // MPRIS2 media player card
            Rectangle {
                Layout.fillWidth: true
                height: 62; radius: 22
                color: root.glassTile; border.width: 1; border.color: root.glassBorder

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 14; spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text { Layout.fillWidth: true; text: Shell.mediaTitle !== "" ? Shell.mediaTitle : "Multimedia"; font.pixelSize: 13; font.weight: Font.Bold; color: root.ink; elide: Text.ElideRight }
                        Text { Layout.fillWidth: true; text: Shell.mediaArtist !== "" ? Shell.mediaArtist : "Sin reproducción activa"; font.pixelSize: 11; color: root.inkSub; elide: Text.ElideRight }
                    }
                    Rectangle {
                        width: 30; height: 30; radius: 15; color: Theme.dark ? Qt.rgba(1,1,1,0.10) : Qt.rgba(0,0,0,0.06)
                        Text { anchors.centerIn: parent; text: "⏮"; font.pixelSize: 12; color: root.ink }
                        MouseArea { anchors.fill: parent; onClicked: Shell.mediaAction("prev") }
                    }
                    Rectangle {
                        width: 34; height: 34; radius: 17; color: "#FF3B6B"
                        Text { anchors.centerIn: parent; text: Shell.mediaPlaying ? "⏸" : "▶"; font.pixelSize: 12; color: "#FFFFFF" }
                        MouseArea { anchors.fill: parent; onClicked: Shell.mediaAction("toggle") }
                    }
                    Rectangle {
                        width: 30; height: 30; radius: 15; color: Theme.dark ? Qt.rgba(1,1,1,0.10) : Qt.rgba(0,0,0,0.06)
                        Text { anchors.centerIn: parent; text: "⏭"; font.pixelSize: 12; color: root.ink }
                        MouseArea { anchors.fill: parent; onClicked: Shell.mediaAction("next") }
                    }
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 2
                width: 44; height: 4; radius: 2
                color: root.inkSub
                MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: root.closeRequested() }
            }
        }
    }
}
