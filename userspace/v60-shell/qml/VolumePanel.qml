import QtQuick
import QtQuick.Layouts
import "."

Item {
    id: root
    property bool isWide: false
    signal closeRequested()
    signal toastRequested(string msg)

    // Visual-only secondary stream levels (PipeWire exposes default sink as Media)
    property int ringLevel: 60
    property int callLevel: 85
    property int alarmLevel: 90

    readonly property color glassBg: Theme.dark ? Qt.rgba(0.11, 0.14, 0.19, 0.90) : Qt.rgba(0.92, 0.96, 0.99, 0.90)
    readonly property color glassTile: Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.58)
    readonly property color glassBorder: Theme.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.85)
    readonly property color ink: Theme.dark ? "#F1F5F9" : "#0F172A"
    readonly property color inkSub: Theme.dark ? "#94A3B8" : "#475569"

    // Scrim to dismiss on outside tap
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.28)
        MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }
    }

    // Floating frosted glass volume panel (06_panel_volumen_flotante_768488f2.jpg)
    Rectangle {
        id: card
        anchors.right: parent.right
        anchors.rightMargin: root.isWide ? 24 : 12
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(parent.width - 24, 344)
        height: col.implicitHeight + 28
        radius: 28
        color: root.glassBg
        border.width: 1.5
        border.color: root.glassBorder

        MouseArea { anchors.fill: parent } // absorb clicks inside panel

        ColumnLayout {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 12

            // Header pill: ES9218P QUAD DAC · 32-BIT Hi-Fi + CC + close/output icons
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    height: 44
                    radius: 22
                    color: root.glassTile
                    border.width: 1
                    border.color: root.glassBorder

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 8

                        // Crisp headphones vector icon
                        Canvas {
                            width: 18; height: 18
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                ctx.strokeStyle = root.ink; ctx.lineWidth = 1.8; ctx.lineCap = "round"
                                ctx.beginPath(); ctx.arc(9, 10, 6.2, Math.PI, 0); ctx.stroke()
                                ctx.fillStyle = root.ink
                                ctx.fillRect(2, 9.5, 3, 5.5)
                                ctx.fillRect(13, 9.5, 3, 5.5)
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            RowLayout {
                                spacing: 5
                                Text {
                                    text: "ES9218P"
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    color: root.ink
                                }
                                Row {
                                    spacing: 3
                                    Rectangle { width: 5; height: 5; radius: 2.5; color: "#00D4FF" }
                                    Rectangle { width: 5; height: 5; radius: 2.5; color: "#FF3B6B" }
                                }
                            }
                            Text {
                                text: "QUAD DAC · 32-BIT Hi-Fi"
                                font.pixelSize: 9
                                color: root.inkSub
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                // Mute quick badge (replaces CC decor)
                Rectangle {
                    width: 38; height: 38; radius: 19
                    color: Shell.audioMuted ? "#FF3B6B" : root.glassTile
                    border.width: 1; border.color: root.glassBorder
                    Text {
                        anchors.centerIn: parent
                        text: Shell.audioMuted ? "M" : "CC"
                        font.pixelSize: 11; font.weight: Font.Bold
                        color: Shell.audioMuted ? "#FFFFFF" : root.ink
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: Shell.toggleMute()
                    }
                }

                // Close button
                Rectangle {
                    width: 38; height: 38; radius: 19
                    color: root.glassTile
                    border.width: 1; border.color: root.glassBorder
                    Canvas {
                        anchors.centerIn: parent; width: 14; height: 14
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = root.ink; ctx.lineWidth = 2; ctx.lineCap = "round"
                            ctx.beginPath(); ctx.moveTo(3, 3); ctx.lineTo(11, 11); ctx.stroke()
                            ctx.beginPath(); ctx.moveTo(11, 3); ctx.lineTo(3, 11); ctx.stroke()
                        }
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }
                }
            }

            // 4 vertical pill sliders: coral Media (REAL), cyan Ring, purple Call, orange Alarm
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 248
                spacing: 8

                Repeater {
                    model: [
                        { id: "media", label: "Media", barColor: "#FF3B6B", pct: Shell.audioMuted ? 0 : Shell.volume, isReal: true },
                        { id: "ring",  label: "Ring",  barColor: "#00D4FF", pct: root.ringLevel, isReal: false },
                        { id: "call",  label: "Call",  barColor: "#7C3AED", pct: root.callLevel, isReal: false },
                        { id: "alarm", label: "Alarm", barColor: "#FF8A5B", pct: root.alarmLevel, isReal: false }
                    ]

                    delegate: Rectangle {
                        id: sCard
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 26
                        color: root.glassTile
                        border.width: 1
                        border.color: root.glassBorder

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.topMargin: 10
                            anchors.bottomMargin: 10
                            spacing: 6

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: sCard.modelData.pct + "%"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: root.ink
                            }

                            // Vertical slider track
                            Item {
                                id: track
                                Layout.alignment: Qt.AlignHCenter
                                Layout.fillHeight: true
                                width: 38

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 19
                                    color: Theme.dark ? Qt.rgba(0, 0, 0, 0.30) : Qt.rgba(0.10, 0.16, 0.24, 0.10)
                                    border.width: 1
                                    border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.55)
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: sCard.modelData.pct > 0 ? Math.max(30, parent.height * (sCard.modelData.pct / 100.0)) : 0
                                    radius: 19
                                    color: sCard.modelData.barColor
                                    opacity: sCard.modelData.isReal ? 1.0 : 0.72
                                    Behavior on height { NumberAnimation { duration: 70 } }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    function applyY(py) {
                                        var p = Math.round((1.0 - Math.max(0, Math.min(1, py / height))) * 100)
                                        if (sCard.modelData.id === "media") Shell.setVolume(p)
                                        else if (sCard.modelData.id === "ring") root.ringLevel = p
                                        else if (sCard.modelData.id === "call") root.callLevel = p
                                        else if (sCard.modelData.id === "alarm") root.alarmLevel = p
                                    }
                                    onPressed: (m) => {
                                        applyY(m.y)
                                        if (!sCard.modelData.isReal) root.toastRequested(sCard.modelData.label + ": sin bus PipeWire separado")
                                    }
                                    onPositionChanged: (m) => applyY(m.y)
                                }
                            }

                            // Crisp Canvas icon per stream
                            Canvas {
                                Layout.alignment: Qt.AlignHCenter
                                width: 18; height: 18
                                property string sid: sCard.modelData.id
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    ctx.fillStyle = root.ink; ctx.strokeStyle = root.ink
                                    ctx.lineWidth = 1.8; ctx.lineCap = "round"; ctx.lineJoin = "round"
                                    if (sid === "media") {
                                        ctx.beginPath(); ctx.moveTo(7, 13); ctx.lineTo(7, 4); ctx.lineTo(14, 2.5); ctx.lineTo(14, 11.5); ctx.stroke()
                                        ctx.beginPath(); ctx.arc(5.5, 13.5, 2.2, 0, Math.PI * 2); ctx.fill()
                                        ctx.beginPath(); ctx.arc(12.5, 12, 2.2, 0, Math.PI * 2); ctx.fill()
                                    } else if (sid === "ring") {
                                        ctx.beginPath(); ctx.arc(9, 8.5, 4.5, Math.PI, 0); ctx.lineTo(14.5, 13); ctx.lineTo(3.5, 13); ctx.closePath(); ctx.fill()
                                        ctx.beginPath(); ctx.arc(9, 14.5, 1.5, 0, Math.PI * 2); ctx.fill()
                                    } else if (sid === "call") {
                                        ctx.beginPath(); ctx.moveTo(4, 3); ctx.lineTo(7, 3); ctx.lineTo(8, 6.5); ctx.lineTo(6, 8)
                                        ctx.quadraticCurveTo(7.5, 11, 10, 12); ctx.lineTo(11.5, 10); ctx.lineTo(15, 11); ctx.lineTo(15, 14)
                                        ctx.quadraticCurveTo(6, 15, 4, 3); ctx.fill()
                                    } else {
                                        ctx.beginPath(); ctx.arc(9, 10, 5.5, 0, Math.PI * 2); ctx.stroke()
                                        ctx.beginPath(); ctx.moveTo(9, 7); ctx.lineTo(9, 10); ctx.lineTo(11.5, 11); ctx.stroke()
                                        ctx.beginPath(); ctx.moveTo(3, 4.5); ctx.lineTo(5.5, 2.5); ctx.stroke()
                                        ctx.beginPath(); ctx.moveTo(15, 4.5); ctx.lineTo(12.5, 2.5); ctx.stroke()
                                    }
                                }
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: sCard.modelData.label
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: root.ink
                            }
                        }
                    }
                }
            }

            // Segmented selector: Sound / Vibrate / Mute
            Rectangle {
                Layout.fillWidth: true
                height: 36
                radius: 18
                color: root.glassTile
                border.width: 1
                border.color: root.glassBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 2

                    Repeater {
                        model: [
                            { id: "sound",   label: "Sound" },
                            { id: "vibrate", label: "Vibrate" },
                            { id: "mute",    label: "Mute" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: Shell.ringerMode === modelData.id
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 15
                            color: active ? (Theme.dark ? "#0F172A" : "#112233") : "transparent"
                            border.width: active ? 1 : 0
                            border.color: "#00D4FF"

                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                font.pixelSize: 12
                                font.weight: active ? Font.Bold : Font.Medium
                                color: active ? "#FFFFFF" : root.ink
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    Shell.setRingerMode(modelData.id)
                                    if (modelData.id === "vibrate") root.toastRequested("Vibración (motor háptico pendiente)")
                                }
                            }
                        }
                    }
                }
            }

            // Output device row
            Rectangle {
                Layout.fillWidth: true
                height: 38
                radius: 16
                color: root.glassTile
                border.width: 1
                border.color: root.glassBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8
                    Text {
                        Layout.fillWidth: true
                        text: "Output: " + Shell.audioSink
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: root.ink
                        elide: Text.ElideRight
                    }
                    Text { text: "▾"; font.pixelSize: 13; color: root.inkSub }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: Shell.openAudioMixer()
                }
            }

            // Audio Mixer & EQ button
            Rectangle {
                Layout.fillWidth: true
                height: 40
                radius: 16
                color: root.glassTile
                border.width: 1
                border.color: "#FF8A5B"

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 8
                    Text {
                        text: "Audio Mixer & EQ"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: root.ink
                    }
                    Canvas {
                        width: 14; height: 14
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = root.ink; ctx.lineWidth = 1.6; ctx.lineCap = "round"
                            ctx.beginPath(); ctx.moveTo(2, 4); ctx.lineTo(12, 4); ctx.stroke()
                            ctx.beginPath(); ctx.moveTo(2, 7); ctx.lineTo(12, 7); ctx.stroke()
                            ctx.beginPath(); ctx.moveTo(2, 10); ctx.lineTo(12, 10); ctx.stroke()
                            ctx.fillStyle = "#FF8A5B"
                            ctx.beginPath(); ctx.arc(5, 4, 1.8, 0, Math.PI * 2); ctx.fill()
                            ctx.beginPath(); ctx.arc(9, 7, 1.8, 0, Math.PI * 2); ctx.fill()
                            ctx.beginPath(); ctx.arc(6, 10, 1.8, 0, Math.PI * 2); ctx.fill()
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        Shell.openAudioMixer()
                        root.closeRequested()
                    }
                }
            }
        }
    }
}
