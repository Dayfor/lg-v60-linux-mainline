/*
 * V60 System Optimization Plasmoid (org.kde.plasma.v60.telemetry)
 * Independent widget — live CPU °C ring, RAM, Battery, Storage.
 */

import QtQuick
import QtQuick.Layouts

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
        "MEM=$(awk \"/MemTotal/{t=\\$2} /MemAvailable/{a=\\$2} END{u=t-a; printf \\\"%d|%.1fG / %.0fG\\\", u*100/t, u/1048576, t/1048576}\" /proc/meminfo); " +
        "BP=$(cat /sys/class/power_supply/qcom-battery/capacity 2>/dev/null || echo 0); " +
        "BS=$(cat /sys/class/power_supply/qcom-battery/status 2>/dev/null || echo Unknown); " +
        "DSK=$(df -BG / | awk \"NR==2{gsub(/G/,\\\"\\\",\\$3); gsub(/G/,\\\"\\\",\\$2); gsub(/%/,\\\"\\\",\\$5); printf \\\"%s|%s GB / %s GB\\\", \\$5, \\$3, \\$2}\"); " +
        "echo \"$T|$MEM|$BP|$BS|$DSK\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            if (source === root.cmd) {
                var p = (data["stdout"] || "").trim().split("|")
                if (p.length >= 7) {
                    root.cpuTemp = parseInt(p[0]) || 0
                    root.ramPct = parseInt(p[1]) || 0
                    root.ramText = p[2]
                    root.batPct = parseInt(p[3]) || 0
                    root.batCharging = (p[4] === "Charging")
                    root.diskPct = parseInt(p[5]) || 0
                    root.diskText = p[6]
                }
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
            radius: 22
            color: Qt.rgba(0.92, 0.96, 1.0, 0.80)
            border.width: 1
            border.color: Qt.rgba(1.0, 1.0, 1.0, 0.90)

            MouseArea {
                anchors.fill: parent
                onClicked: exec.connectSource("plasma-open-settings kcm_v60_performance")
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 10
                anchors.bottomMargin: 10
                spacing: 6

                Text {
                    text: "SYSTEM OPTIMIZATION"
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 0.9
                    color: "#1E2F42"
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 11

                    RowLayout {
                        spacing: 7
                        Canvas {
                            width: 36; height: 36
                            property real pct: Math.min(1, Math.max(0.06, root.cpuTemp / 90.0))
                            onPctChanged: requestPaint()
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                ctx.lineWidth = 4.5
                                ctx.lineCap = "round"
                                ctx.strokeStyle = Qt.rgba(0.08, 0.14, 0.22, 0.16)
                                ctx.beginPath(); ctx.arc(18, 18, 14, 0, Math.PI * 2); ctx.stroke()
                                ctx.strokeStyle = root.cpuTemp >= 70 ? "#FF3B6B" : (root.cpuTemp >= 55 ? "#FF7A1A" : "#334155")
                                ctx.beginPath(); ctx.arc(18, 18, 14, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * pct); ctx.stroke()
                            }
                        }
                        ColumnLayout {
                            spacing: 0
                            Text { text: "CPU"; font.pixelSize: 10; font.weight: Font.DemiBold; color: "#4A5D72" }
                            Text { text: root.cpuTemp + "°C"; font.pixelSize: 13; font.weight: Font.Bold; color: "#122030" }
                        }
                    }

                    Rectangle { width: 1; Layout.fillHeight: true; Layout.topMargin: 4; Layout.bottomMargin: 4; color: Qt.rgba(0.08, 0.14, 0.22, 0.12) }

                    ColumnLayout {
                        spacing: 0
                        Text { text: "RAM"; font.pixelSize: 10; font.weight: Font.DemiBold; color: "#4A5D72" }
                        Text { text: root.ramPct + "%"; font.pixelSize: 13; font.weight: Font.Bold; color: "#122030" }
                        Text { text: "[" + root.ramText + "]"; font.pixelSize: 9; color: "#4A5D72" }
                    }

                    Rectangle { width: 1; Layout.fillHeight: true; Layout.topMargin: 4; Layout.bottomMargin: 4; color: Qt.rgba(0.08, 0.14, 0.22, 0.12) }

                    ColumnLayout {
                        spacing: 2
                        Text { text: root.batCharging ? "BAT ⚡" : "BAT"; font.pixelSize: 10; font.weight: Font.DemiBold; color: "#4A5D72" }
                        Text { text: root.batPct + "%"; font.pixelSize: 13; font.weight: Font.Bold; color: root.batCharging ? "#16A34A" : "#122030" }
                        Rectangle {
                            width: 40; height: 5; radius: 2
                            color: Qt.rgba(0.08, 0.14, 0.22, 0.16)
                            Rectangle {
                                width: Math.max(4, parent.width * Math.min(1, root.batPct / 100.0))
                                height: parent.height; radius: 2
                                color: root.batPct <= 15 ? "#FF3B6B" : (root.batCharging ? "#22C55E" : "#334155")
                            }
                        }
                    }

                    Rectangle { width: 1; Layout.fillHeight: true; Layout.topMargin: 4; Layout.bottomMargin: 4; color: Qt.rgba(0.08, 0.14, 0.22, 0.12) }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: root.diskText; font.pixelSize: 10; font.weight: Font.DemiBold; color: "#1E2F42"; elide: Text.ElideRight; Layout.fillWidth: true }
                        Rectangle {
                            Layout.fillWidth: true; height: 5; radius: 2
                            color: Qt.rgba(0.08, 0.14, 0.22, 0.16)
                            Rectangle {
                                width: Math.max(6, parent.width * Math.min(1, root.diskPct / 100.0))
                                height: parent.height; radius: 2
                                color: "#334155"
                            }
                        }
                    }
                }
            }
        }
    }
}
