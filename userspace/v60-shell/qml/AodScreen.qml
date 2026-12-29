import QtQuick
import QtQuick.Layouts
import "."

// Pure AMOLED black Always-On Display & Charging screen (10_aod_y_carga_ccc14975.jpg)
Rectangle {
    id: root
    color: "#000000"
    signal dismissRequested()

    property string hh: Qt.formatTime(new Date(), "HH")
    property string mm: Qt.formatTime(new Date(), "mm")
    property string dateStr: new Date().toLocaleDateString(Qt.locale(), "ddd d MMM").toUpperCase()

    Timer {
        interval: 10000
        running: root.visible
        repeat: true
        onTriggered: {
            var d = new Date()
            root.hh = Qt.formatTime(d, "HH")
            root.mm = Qt.formatTime(d, "mm")
            root.dateStr = d.toLocaleDateString(Qt.locale(), "ddd d MMM").toUpperCase()
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.dismissRequested()
    }

    // Minimal top status
    RowLayout {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 12
        anchors.leftMargin: 22
        anchors.rightMargin: 22
        Text {
            text: "Linux " + Shell.kernelVersion
            font.pixelSize: 12; color: "#94A3B8"
        }
        Item { Layout.fillWidth: true }
        Text {
            text: Shell.batteryPct + "%"
            font.pixelSize: 12; font.weight: Font.DemiBold; color: "#E2E8F0"
        }
    }

    // Center tall stacked cyan clock + date + compact status pill
    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.max(70, parent.height * 0.14)
        spacing: 2

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.hh
            font.pixelSize: 104
            font.weight: Font.Light
            color: "#CBEAFF"
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.mm
            font.pixelSize: 104
            font.weight: Font.Light
            color: "#CBEAFF"
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 6
            text: root.dateStr + " · CPU " + Shell.cpuTemp + "°C"
            font.pixelSize: 13
            font.letterSpacing: 0.6
            color: "#94A3B8"
        }

        // Compact pill: active media or Deep Sleep status
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 24
            implicitWidth: Math.min(root.width - 48, pillCol.implicitWidth + 32)
            height: 52; radius: 26
            color: Qt.rgba(0.08, 0.11, 0.16, 0.90)
            border.width: 1; border.color: Qt.rgba(0.45, 0.72, 0.95, 0.28)

            ColumnLayout {
                id: pillCol
                anchors.centerIn: parent
                spacing: 2
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Shell.mediaTitle !== "" ? Shell.mediaTitle : "Deep Sleep Ready"
                    font.pixelSize: 12; font.weight: Font.DemiBold; color: "#E2E8F0"
                    elide: Text.ElideRight
                    Layout.maximumWidth: root.width - 96
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Shell.mediaArtist !== "" ? Shell.mediaArtist : ("RAM " + Shell.ramPct + "% · " + Shell.cpuTemp + "°C")
                    font.pixelSize: 10; color: "#64748B"
                }
            }
        }
    }

    // Crisp vector fingerprint ring (tap to wake)
    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: chgCard.visible ? chgCard.top : parent.bottom
        anchors.bottomMargin: chgCard.visible ? 42 : 96
        width: 84; height: 84

        Canvas {
            anchors.fill: parent
            onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                // Outer cyan glow ring
                ctx.strokeStyle = Qt.rgba(0.18, 0.78, 1.0, 0.35); ctx.lineWidth = 2
                ctx.beginPath(); ctx.arc(42, 42, 36, 0, Math.PI * 2); ctx.stroke()
                ctx.strokeStyle = "#38BDF8"; ctx.lineWidth = 2.5
                ctx.beginPath(); ctx.arc(42, 42, 28, 0, Math.PI * 2); ctx.stroke()
                // Stylized fingerprint arcs
                ctx.lineWidth = 2; ctx.lineCap = "round"
                var radii = [20, 15, 10, 5]
                for (var i = 0; i < radii.length; i++) {
                    ctx.beginPath()
                    ctx.arc(42, 42, radii[i], Math.PI * (0.7 + i * 0.08), Math.PI * (2.1 - i * 0.05))
                    ctx.stroke()
                }
            }
        }
    }

    // Bottom charging card (ONLY visible when actually charging — zero duplicate text)
    Rectangle {
        id: chgCard
        visible: Shell.charging
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 42
        width: Math.min(parent.width - 40, 340)
        height: 78; radius: 39
        color: Qt.rgba(0.03, 0.10, 0.10, 0.94)
        border.width: 1.5; border.color: "#10B981"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 22
            spacing: 14

            // Circular progress ring + lightning bolt
            Item {
                width: 52; height: 52
                Canvas {
                    anchors.fill: parent
                    property int pct: Shell.batteryPct
                    onPctChanged: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = Qt.rgba(0.06, 0.72, 0.50, 0.25); ctx.lineWidth = 4
                        ctx.beginPath(); ctx.arc(26, 26, 22, 0, Math.PI * 2); ctx.stroke()
                        ctx.strokeStyle = "#2DD4BF"; ctx.lineWidth = 4; ctx.lineCap = "round"
                        ctx.beginPath(); ctx.arc(26, 26, 22, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * (pct / 100.0)); ctx.stroke()
                        ctx.fillStyle = "#2DD4BF"
                        ctx.beginPath(); ctx.moveTo(28, 15); ctx.lineTo(19, 28); ctx.lineTo(26, 28); ctx.lineTo(24, 37); ctx.lineTo(33, 24); ctx.lineTo(26, 24); ctx.closePath(); ctx.fill()
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: "Charging · " + Shell.batteryPct + "%"
                    font.pixelSize: 16; font.weight: Font.Bold; color: "#34D399"
                }
                Text {
                    text: Shell.batteryVoltage > 0 ? ("qcom-battery · " + Shell.batteryVoltage.toFixed(2) + " V") : "qcom-battery · active"
                    font.pixelSize: 11; color: "#94A3B8"
                }
            }
        }
    }
}
