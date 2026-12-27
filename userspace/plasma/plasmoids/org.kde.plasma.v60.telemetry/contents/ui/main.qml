/*
 * V60 System Optimization Plasmoid — matches mockup 01_home_screen_7ddb69e4.jpg
 * Reads REAL live CPU °C, RAM used/total, Battery %, and Storage used/total.
 */

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: "NoBackground"

    property int cpuTemp: 0
    property int ramPct: 0
    property string ramText: "-- / 8G"
    property int batPct: 0
    property bool batCharging: false
    property int diskPct: 0
    property string diskText: "-- / --"

    readonly property string cmd: "sh -c '" +
        "T=0; for z in /sys/class/thermal/thermal_zone*; do " +
        "ty=$(cat $z/type 2>/dev/null); case $ty in cpu*|cluster*) " +
        "v=$(cat $z/temp 2>/dev/null); [ ${v:-0} -gt $T ] && T=$v;; esac; done; " +
        "T=$((T/1000)); " +
        "read MT MA <<< $(awk \"/MemTotal/{t=\\$2} /MemAvailable/{a=\\$2} END{print t, a}\" /proc/meminfo); " +
        "MU=$((MT - MA)); RP=$((MU * 100 / MT)); " +
        "MG=$(awk -v u=$MU -v t=$MT \"BEGIN{printf \\\"%.1fG / %.0fG\\\", u/1048576, t/1048576}\"); " +
        "BP=$(cat /sys/class/power_supply/qcom-battery/capacity 2>/dev/null || echo 0); " +
        "BS=$(cat /sys/class/power_supply/qcom-battery/status 2>/dev/null || echo Unknown); " +
        "read DU DT DP <<< $(df -BG / | awk \"NR==2{gsub(/G/,\\\"\\\",\\$3); gsub(/G/,\\\"\\\",\\$2); gsub(/%/,\\\"\\\",\\$5); print \\$3, \\$2, \\$5}\"); " +
        "echo \"$T|$RP|$MG|$BP|$BS|$DP|$DU GB / $DT GB\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            var out = (data["stdout"] || "").trim()
            var p = out.split("|")
            if (p.length >= 7) {
                root.cpuTemp = parseInt(p[0]) || 0
                root.ramPct = parseInt(p[1]) || 0
                root.ramText = p[2]
                root.batPct = parseInt(p[3]) || 0
                root.batCharging = (p[4] === "Charging")
                root.diskPct = parseInt(p[5]) || 0
                root.diskText = p[6]
            }
            disconnectSource(source)
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: exec.connectSource(root.cmd)
    }

    fullRepresentation: Item {
        implicitWidth: 368
        implicitHeight: 108

        Rectangle {
            anchors.fill: parent
            anchors.margins: 4
            radius: 24
            color: Qt.rgba(0.94, 0.97, 1.0, 0.78)
            border.width: 1
            border.color: Qt.rgba(1.0, 1.0, 1.0, 0.85)

            MouseArea {
                anchors.fill: parent
                onClicked: exec.connectSource(root.cmd)
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 12
                anchors.bottomMargin: 12
                spacing: 8

                Text {
                    text: "SYSTEM OPTIMIZATION"
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 1.0
                    color: "#2C3E50"
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14

                    // CPU Temp ring (mockup 01)
                    RowLayout {
                        spacing: 8
                        Canvas {
                            id: cpuRing
                            width: 38; height: 38
                            property real pct: Math.min(1, Math.max(0.05, root.cpuTemp / 90.0))
                            onPctChanged: requestPaint()
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                ctx.lineWidth = 4.5
                                ctx.lineCap = "round"
                                ctx.strokeStyle = Qt.rgba(0.08, 0.14, 0.22, 0.14)
                                ctx.beginPath()
                                ctx.arc(19, 19, 15, 0, Math.PI * 2)
                                ctx.stroke()
                                ctx.strokeStyle = root.cpuTemp >= 70 ? "#FF3B6B" : (root.cpuTemp >= 55 ? "#FF7A1A" : "#3B82F6")
                                ctx.beginPath()
                                ctx.arc(19, 19, 15, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * pct)
                                ctx.stroke()
                            }
                        }
                        ColumnLayout {
                            spacing: 0
                            Text { text: "CPU"; font.pixelSize: 10; font.weight: Font.DemiBold; color: "#4A5D72" }
                            Text { text: root.cpuTemp + "°C"; font.pixelSize: 14; font.weight: Font.Bold; color: "#152232" }
                        }
                    }

                    // RAM
                    ColumnLayout {
                        spacing: 0
                        Text { text: "RAM"; font.pixelSize: 10; font.weight: Font.DemiBold; color: "#4A5D72" }
                        Text { text: root.ramPct + "%"; font.pixelSize: 14; font.weight: Font.Bold; color: "#152232" }
                        Text { text: root.ramText; font.pixelSize: 9; color: "#4A5D72" }
                    }

                    // Battery
                    ColumnLayout {
                        spacing: 2
                        Text { text: root.batCharging ? "BAT ⚡" : "BAT"; font.pixelSize: 10; font.weight: Font.DemiBold; color: "#4A5D72" }
                        Text { text: root.batPct + "%"; font.pixelSize: 14; font.weight: Font.Bold; color: root.batCharging ? "#16A34A" : "#152232" }
                        Rectangle {
                            width: 44; height: 5; radius: 3
                            color: Qt.rgba(0.08, 0.14, 0.22, 0.15)
                            Rectangle {
                                width: Math.max(4, parent.width * Math.min(1, root.batPct / 100.0))
                                height: parent.height; radius: 3
                                color: root.batPct <= 15 ? "#FF3B6B" : (root.batCharging ? "#22C55E" : "#3B82F6")
                            }
                        }
                    }

                    // Storage
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        Text { text: root.diskText; font.pixelSize: 10; font.weight: Font.DemiBold; color: "#2C3E50"; elide: Text.ElideRight; Layout.fillWidth: true }
                        Rectangle {
                            Layout.fillWidth: true; height: 6; radius: 3
                            color: Qt.rgba(0.08, 0.14, 0.22, 0.15)
                            Rectangle {
                                width: Math.max(6, parent.width * Math.min(1, root.diskPct / 100.0))
                                height: parent.height; radius: 3
                                color: "#334155"
                            }
                        }
                    }
                }
            }
        }
    }
}
