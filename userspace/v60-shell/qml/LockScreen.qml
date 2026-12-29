import QtQuick
import QtQuick.Layouts
import "."

Item {
    id: root
    property bool isWide: false
    signal unlockRequested()
    signal aodRequested()

    property string hh: Qt.formatTime(new Date(), "HH")
    property string mm: Qt.formatTime(new Date(), "mm")
    property string dateStr: new Date().toLocaleDateString(Qt.locale(), "ddd, d 'de' MMMM")
    property real dragY: 0

    Timer {
        interval: 10000
        running: root.visible
        repeat: true
        onTriggered: {
            var d = new Date()
            root.hh = Qt.formatTime(d, "HH")
            root.mm = Qt.formatTime(d, "mm")
            root.dateStr = d.toLocaleDateString(Qt.locale(), "ddd, d 'de' MMMM")
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.34 * Math.max(0, 1 - Math.abs(root.dragY) / 300.0))
    }

    // 1:1 finger-tracking swipe-up to unlock
    DragHandler {
        target: null
        xAxis.enabled: false
        yAxis.enabled: true
        onTranslationChanged: root.dragY = Math.min(0, translation.y)
        onActiveChanged: {
            if (!active) {
                if (root.dragY < -90) root.unlockRequested()
                root.dragY = 0
            }
        }
    }

    ColumnLayout {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: (root.isWide ? -10 : -64) + root.dragY * 0.6
        opacity: Math.max(0.2, 1 - Math.abs(root.dragY) / 260.0)
        spacing: 0

        Text {
            visible: !root.isWide
            Layout.alignment: Qt.AlignHCenter
            text: root.hh
            font.pixelSize: 96; font.weight: Font.Bold; color: "#FFFFFF"
            style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.32)
        }
        Text {
            visible: !root.isWide
            Layout.alignment: Qt.AlignHCenter
            text: root.mm
            font.pixelSize: 96; font.weight: Font.Bold; color: "#FFFFFF"
            style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.32)
        }
        Text {
            visible: root.isWide
            Layout.alignment: Qt.AlignHCenter
            text: root.hh + ":" + root.mm
            font.pixelSize: 82; font.weight: Font.Bold; color: "#FFFFFF"
            style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.32)
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 8
            text: root.dateStr
            font.pixelSize: 16; font.weight: Font.Medium; color: Qt.rgba(1, 1, 1, 0.94)
        }

        Rectangle {
            visible: Shell.charging
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 16
            implicitWidth: chgLbl.implicitWidth + 28
            height: 32; radius: 16
            color: Qt.rgba(0.06, 0.16, 0.12, 0.86)
            border.width: 1; border.color: "#4ADE80"
            Text {
                id: chgLbl
                anchors.centerIn: parent
                text: "Cargando · " + Shell.batteryPct + "%"
                font.pixelSize: 12; font.weight: Font.Bold; color: "#4ADE80"
            }
            MouseArea { anchors.fill: parent; onClicked: root.aodRequested() }
        }

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 12
            implicitWidth: aodLbl.implicitWidth + 22
            height: 26; radius: 13
            color: Qt.rgba(0, 0, 0, 0.36)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.25)
            Text {
                id: aodLbl
                anchors.centerIn: parent
                text: "AOD"
                font.pixelSize: 10; font.weight: Font.DemiBold; color: Qt.rgba(1, 1, 1, 0.85)
            }
            MouseArea { anchors.fill: parent; onClicked: root.aodRequested() }
        }
    }

    // Bottom crisp vector quick actions
    RowLayout {
        anchors.left: parent.left; anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 28; anchors.rightMargin: 28; anchors.bottomMargin: 44

        Rectangle {
            width: 52; height: 52; radius: 26
            color: Shell.torchOn ? Theme.accent : Qt.rgba(0, 0, 0, 0.45)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.35)
            Canvas {
                anchors.centerIn: parent; width: 22; height: 22
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.fillStyle = "#FFFFFF"
                    ctx.beginPath(); ctx.moveTo(12, 2); ctx.lineTo(5, 12); ctx.lineTo(11, 12); ctx.lineTo(10, 20); ctx.lineTo(17, 10); ctx.lineTo(11, 10); ctx.closePath(); ctx.fill()
                }
            }
            MouseArea { anchors.fill: parent; onClicked: Shell.toggleTorch() }
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: "Desliza hacia arriba para desbloquear"
            font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.85)
            MouseArea { anchors.fill: parent; onClicked: root.unlockRequested() }
        }

        Rectangle {
            width: 52; height: 52; radius: 26
            color: Qt.rgba(0, 0, 0, 0.45)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.35)
            Canvas {
                anchors.centerIn: parent; width: 22; height: 22
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = "#FFFFFF"; ctx.lineWidth = 2
                    ctx.beginPath(); ctx.roundedRect(3, 6, 16, 12, 3, 3); ctx.stroke()
                    ctx.beginPath(); ctx.arc(11, 12, 3, 0, Math.PI * 2); ctx.stroke()
                }
            }
            MouseArea { anchors.fill: parent; onClicked: { Shell.launchApp("v60-camera.py"); root.unlockRequested() } }
        }
    }
}
