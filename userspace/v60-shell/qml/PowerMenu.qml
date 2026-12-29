import QtQuick
import QtQuick.Layouts
import "."

Item {
    id: root
    property bool isWide: false
    signal closeRequested()
    signal toastRequested(string msg)

    // 2-tap safety confirmation for destructive actions
    property string pendingAction: ""
    Timer {
        id: confirmReset
        interval: 3500
        onTriggered: root.pendingAction = ""
    }

    function requestAction(id, label) {
        if (root.pendingAction === id) {
            root.pendingAction = ""
            if (id === "poweroff") Shell.powerOff()
            else if (id === "restart") Shell.rebootDevice()
            else if (id === "recovery") Shell.rebootRecovery()
            else if (id === "bootloader") Shell.rebootBootloader()
            return
        }
        root.pendingAction = id
        confirmReset.restart()
        root.toastRequested("Toca otra vez para " + label)
    }

    readonly property color glassBg: Theme.dark ? Qt.rgba(0.10, 0.13, 0.18, 0.90) : Qt.rgba(0.88, 0.94, 0.98, 0.86)
    readonly property color glassTile: Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.62)
    readonly property color glassBorder: Theme.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.88)
    readonly property color ink: Theme.dark ? "#F1F5F9" : "#102030"
    readonly property color inkSub: Theme.dark ? "#94A3B8" : "#475569"

    // Scrim
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)
        MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - 36, 360)
        spacing: 22

        // Centered frosted glass Power Options card (07_menu_apagado_power_a626d080.jpg)
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: cardCol.implicitHeight + 36
            radius: 30
            color: root.glassBg
            border.width: 1.5
            border.color: root.glassBorder

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: cardCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 18
                spacing: 16

                // Hardware pill
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: hwPill.implicitWidth + 24
                    height: 28
                    radius: 14
                    color: root.glassTile
                    border.width: 1
                    border.color: root.glassBorder

                    Text {
                        id: hwPill
                        anchors.centerIn: parent
                        text: "LG V60 · SM8250 · Linux " + Shell.kernelVersion
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: root.inkSub
                    }
                }

                // Title
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Power Options"
                    font.pixelSize: 24
                    font.weight: Font.Bold
                    color: root.ink
                }

                // 2x2 action tiles
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    rowSpacing: 12
                    columnSpacing: 12

                    Repeater {
                        model: [
                            { id: "poweroff",  title: "Power Off",     sub: "Shut down device",     bg: "#FF3B6B" },
                            { id: "restart",   title: "Restart",       sub: "Warm reboot",          bg: "#00D4FF" },
                            { id: "shell",     title: "Restart Shell", sub: "v60-shell",            bg: "#7C3AED" },
                            { id: "emergency", title: "Emergency",     sub: "SOS · Emergency call", bg: "#FF8A5B" }
                        ]

                        delegate: Rectangle {
                            id: pTile
                            required property var modelData
                            readonly property bool armed: root.pendingAction === modelData.id
                            Layout.fillWidth: true
                            Layout.preferredHeight: 132
                            radius: 22
                            color: armed ? Qt.rgba(1, 0.23, 0.42, 0.22) : root.glassTile
                            border.width: armed ? 2 : 1
                            border.color: armed ? "#FF3B6B" : root.glassBorder
                            scale: pMa.pressed ? 0.96 : 1.0
                            Behavior on scale { NumberAnimation { duration: 80 } }

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 8

                                Rectangle {
                                    Layout.alignment: Qt.AlignHCenter
                                    width: 56; height: 56; radius: 28
                                    color: pTile.modelData.bg

                                    Canvas {
                                        anchors.centerIn: parent
                                        width: 24; height: 24
                                        property string aid: pTile.modelData.id
                                        onPaint: {
                                            var ctx = getContext("2d")
                                            ctx.clearRect(0, 0, width, height)
                                            ctx.strokeStyle = "#FFFFFF"; ctx.lineWidth = 2.4; ctx.lineCap = "round"; ctx.lineJoin = "round"
                                            if (aid === "poweroff") {
                                                ctx.beginPath(); ctx.arc(12, 13, 7, -Math.PI * 0.25, Math.PI * 1.25); ctx.stroke()
                                                ctx.beginPath(); ctx.moveTo(12, 4); ctx.lineTo(12, 11); ctx.stroke()
                                            } else if (aid === "restart") {
                                                ctx.beginPath(); ctx.arc(12, 12, 7, -Math.PI * 0.1, Math.PI * 1.55); ctx.stroke()
                                                ctx.beginPath(); ctx.moveTo(12, 3); ctx.lineTo(15.5, 5.5); ctx.lineTo(12, 8); ctx.stroke()
                                            } else if (aid === "shell") {
                                                ctx.beginPath(); ctx.arc(12, 12, 6.8, Math.PI * 0.2, Math.PI * 0.9); ctx.stroke()
                                                ctx.beginPath(); ctx.arc(12, 12, 6.8, Math.PI * 1.2, Math.PI * 1.9); ctx.stroke()
                                                ctx.beginPath(); ctx.moveTo(17.5, 7); ctx.lineTo(18.5, 10.5); ctx.lineTo(15, 10); ctx.stroke()
                                                ctx.beginPath(); ctx.moveTo(6.5, 17); ctx.lineTo(5.5, 13.5); ctx.lineTo(9, 14); ctx.stroke()
                                            } else {
                                                ctx.beginPath(); ctx.moveTo(12, 4); ctx.lineTo(20, 19); ctx.lineTo(4, 19); ctx.closePath(); ctx.stroke()
                                                ctx.beginPath(); ctx.moveTo(12, 9.5); ctx.lineTo(12, 14); ctx.stroke()
                                                ctx.fillStyle = "#FFFFFF"
                                                ctx.beginPath(); ctx.arc(12, 16.5, 1.1, 0, Math.PI * 2); ctx.fill()
                                            }
                                        }
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: pTile.armed ? "Confirmar" : pTile.modelData.title
                                    font.pixelSize: 14
                                    font.weight: Font.Bold
                                    color: root.ink
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: pTile.modelData.sub
                                    font.pixelSize: 10
                                    color: root.inkSub
                                }
                            }

                            MouseArea {
                                id: pMa
                                anchors.fill: parent
                                onClicked: {
                                    var id = pTile.modelData.id
                                    if (id === "poweroff") root.requestAction("poweroff", "apagar")
                                    else if (id === "restart") root.requestAction("restart", "reiniciar")
                                    else if (id === "shell") Shell.restartShell()
                                    else if (id === "emergency") root.toastRequested("Módem SOS no disponible en Linux mainline")
                                }
                            }
                        }
                    }
                }

                // ADVANCED BOOT OPTIONS section
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "ADVANCED BOOT OPTIONS"
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        font.letterSpacing: 0.6
                        color: root.inkSub
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Repeater {
                            model: [
                                { id: "recovery",   label: "Recovery" },
                                { id: "bootloader", label: "Bootloader" },
                                { id: "safemode",   label: "Safe Mode" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool armed: root.pendingAction === modelData.id
                                Layout.fillWidth: true
                                height: 52
                                radius: 14
                                color: armed ? Qt.rgba(1, 0.23, 0.42, 0.20) : root.glassTile
                                border.width: armed ? 1.5 : 1
                                border.color: armed ? "#FF3B6B" : root.glassBorder

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 2
                                    Canvas {
                                        Layout.alignment: Qt.AlignHCenter
                                        width: 16; height: 16
                                        property string bid: modelData.id
                                        onPaint: {
                                            var ctx = getContext("2d")
                                            ctx.clearRect(0, 0, width, height)
                                            ctx.strokeStyle = root.ink; ctx.lineWidth = 1.6; ctx.lineCap = "round"
                                            if (bid === "recovery") {
                                                ctx.beginPath(); ctx.moveTo(4, 12); ctx.lineTo(12, 4); ctx.stroke()
                                                ctx.beginPath(); ctx.arc(12, 4, 2.2, 0, Math.PI * 2); ctx.stroke()
                                            } else if (bid === "bootloader") {
                                                ctx.strokeRect(2, 3, 12, 10)
                                                ctx.beginPath(); ctx.moveTo(5, 6); ctx.lineTo(7.5, 8); ctx.lineTo(5, 10); ctx.stroke()
                                                ctx.beginPath(); ctx.moveTo(8.5, 10); ctx.lineTo(11, 10); ctx.stroke()
                                            } else {
                                                ctx.beginPath(); ctx.moveTo(8, 2); ctx.lineTo(13, 4.5); ctx.lineTo(13, 9); ctx.quadraticCurveTo(13, 13, 8, 14.5); ctx.quadraticCurveTo(3, 13, 3, 9); ctx.lineTo(3, 4.5); ctx.closePath(); ctx.stroke()
                                            }
                                        }
                                    }
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: armed ? "Confirmar" : modelData.label
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                        color: root.ink
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        if (modelData.id === "recovery") root.requestAction("recovery", "entrar en Recovery")
                                        else if (modelData.id === "bootloader") root.requestAction("bootloader", "entrar en Bootloader")
                                        else root.toastRequested("Safe Mode no soportado por systemd")
                                    }
                                }
                            }
                        }
                    }
                }

                // Lock Screen Now pill
                Rectangle {
                    Layout.fillWidth: true
                    height: 46
                    radius: 16
                    color: root.glassTile
                    border.width: 1
                    border.color: root.glassBorder

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 8
                        Canvas {
                            width: 16; height: 16
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                ctx.strokeStyle = root.ink; ctx.lineWidth = 1.7; ctx.lineCap = "round"
                                ctx.strokeRect(3.5, 7.5, 9, 6.5)
                                ctx.beginPath(); ctx.arc(8, 7.5, 3, Math.PI, 0); ctx.stroke()
                            }
                        }
                        Text {
                            text: "Lock Screen Now"
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: root.ink
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.closeRequested()
                            Shell.locked = true
                        }
                    }
                }
            }
        }

        // Floating circular Cancel button below
        ColumnLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 6

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 56; height: 56; radius: 28
                color: root.glassBg
                border.width: 1.5
                border.color: root.glassBorder

                Canvas {
                    anchors.centerIn: parent; width: 18; height: 18
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = root.ink; ctx.lineWidth = 2.2; ctx.lineCap = "round"
                        ctx.beginPath(); ctx.moveTo(4, 4); ctx.lineTo(14, 14); ctx.stroke()
                        ctx.beginPath(); ctx.moveTo(14, 4); ctx.lineTo(4, 14); ctx.stroke()
                    }
                }
                MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "Cancel"
                font.pixelSize: 12
                font.weight: Font.Medium
                color: "#FFFFFF"
            }
        }
    }
}
