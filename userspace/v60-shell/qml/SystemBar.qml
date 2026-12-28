import QtQuick
import QtQuick.Layouts
import "."

Item {
    id: root
    height: Theme.barHeight
    signal pullRequested()

    property string timeStr: Qt.formatTime(new Date(), "HH:mm")

    Timer {
        interval: 15000
        running: true
        repeat: true
        onTriggered: root.timeStr = Qt.formatTime(new Date(), "HH:mm")
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        spacing: 8

        Text {
            text: root.timeStr
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: "#FFFFFF"
            style: Text.Raised
            styleColor: Qt.rgba(0, 0, 0, 0.35)
        }

        Item { Layout.fillWidth: true }

        // Vector Wi-Fi icon
        Canvas {
            visible: Shell.wifiEnabled
            width: 16; height: 14
            onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = "#FFFFFF"; ctx.fillStyle = "#FFFFFF"
                ctx.lineWidth = 1.6; ctx.lineCap = "round"
                ctx.beginPath(); ctx.arc(8, 12, 7.5, -Math.PI * 0.78, -Math.PI * 0.22); ctx.stroke()
                ctx.beginPath(); ctx.arc(8, 12, 4.5, -Math.PI * 0.78, -Math.PI * 0.22); ctx.stroke()
                ctx.beginPath(); ctx.arc(8, 12, 1.3, 0, Math.PI * 2); ctx.fill()
            }
        }

        // Vector Bluetooth icon
        Canvas {
            visible: Shell.btEnabled
            width: 11; height: 14
            onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = "#FFFFFF"; ctx.lineWidth = 1.5; ctx.lineJoin = "round"
                ctx.beginPath()
                ctx.moveTo(3, 4); ctx.lineTo(9, 10); ctx.lineTo(5.5, 13)
                ctx.lineTo(5.5, 1); ctx.lineTo(9, 4); ctx.lineTo(3, 10)
                ctx.stroke()
            }
        }

        // Vector Battery pill with live level fill
        Canvas {
            width: 24; height: 12
            property int pct: Shell.batteryPct
            property bool chg: Shell.charging
            onPctChanged: requestPaint()
            onChgChanged: requestPaint()
            onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = chg ? "#4ADE80" : "#FFFFFF"
                ctx.lineWidth = 1.4
                ctx.beginPath(); ctx.roundedRect(1, 1, 19, 10, 2.5, 2.5); ctx.stroke()
                ctx.fillStyle = chg ? "#4ADE80" : "#FFFFFF"
                ctx.fillRect(20.5, 4, 2, 4)
                var fillW = Math.max(2, Math.round(15 * Math.min(100, Math.max(0, pct)) / 100.0))
                ctx.fillStyle = chg ? "#4ADE80" : (pct <= 15 ? "#FF5C7A" : "#FFFFFF")
                ctx.beginPath(); ctx.roundedRect(3, 3, fillW, 6, 1.2, 1.2); ctx.fill()
            }
        }

        Text {
            text: Shell.batteryPct + "%"
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: Shell.charging ? "#4ADE80" : "#FFFFFF"
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.pullRequested()
    }
}
