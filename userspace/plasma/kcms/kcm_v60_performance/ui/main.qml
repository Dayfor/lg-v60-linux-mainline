/*
 * kcm_v60_performance — Literal match to mockup 18_ajustes_rendimiento_termica_fa585796.jpg
 * 3 live Canvas gauge rings (CPU °C/GHz, GPU °C/MHz, Power W) + sparkline + real v60-perf controls.
 */
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Performance & Thermal"

    property string activeProfile: "balanced"
    property int cpuTemp: 0
    property int gpuTemp: 0
    property real cpuGhz: 0.0
    property int gpuMhz: 0
    property real powerW: 0.0
    property string govCpu: "--"
    property string govGpu: "--"
    property bool zramOn: true
    property var history: [0.3, 0.35, 0.32, 0.4, 0.38, 0.42, 0.36, 0.39, 0.44, 0.41, 0.37, 0.35]

    readonly property string statsCmd: "sh -c '" +
        "P=$(cat /var/lib/v60-perf-profile 2>/dev/null || cat /run/v60-perf-profile 2>/dev/null || echo balanced); " +
        "TC=0; TG=0; for z in /sys/class/thermal/thermal_zone*; do ty=$(cat $z/type 2>/dev/null); v=$(cat $z/temp 2>/dev/null || echo 0); " +
        "case $ty in cpu*|cluster*) [ $v -gt $TC ] && TC=$v;; gpuss*) [ $v -gt $TG ] && TG=$v;; esac; done; " +
        "F7=$(cat /sys/devices/system/cpu/cpufreq/policy7/scaling_cur_freq 2>/dev/null || echo 0); " +
        "FG=$(cat /sys/class/devfreq/3d00000.gpu/cur_freq 2>/dev/null || echo 0); " +
        "BV=$(cat /sys/class/power_supply/qcom-battery/voltage_now 2>/dev/null || echo 0); " +
        "BI=$(cat /sys/class/power_supply/qcom-battery/current_now 2>/dev/null || echo 0); " +
        "GC=$(cat /sys/devices/system/cpu/cpufreq/policy7/scaling_governor 2>/dev/null || echo --); " +
        "GG=$(cat /sys/class/devfreq/3d00000.gpu/governor 2>/dev/null || echo --); " +
        "ZR=$(swapon --show=NAME --noheadings 2>/dev/null | grep -q zram && echo 1 || echo 0); " +
        "echo \"$P|$((TC/1000))|$((TG/1000))|$F7|$FG|$BV|$BI|$GC|$GG|$ZR\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            var p = (data["stdout"] || "").trim().split("|")
            if (p.length >= 10) {
                root.activeProfile = p[0]
                root.cpuTemp = parseInt(p[1]) || 0
                root.gpuTemp = parseInt(p[2]) || root.cpuTemp
                root.cpuGhz = (parseFloat(p[3]) || 0) / 1000000.0
                root.gpuMhz = Math.round((parseFloat(p[4]) || 0) / 1000000.0)
                var bv = (parseFloat(p[5]) || 0) / 1000000.0
                var bi = Math.abs(parseFloat(p[6]) || 0) / 1000000.0
                root.powerW = bv * bi
                root.govCpu = p[7]
                root.govGpu = p[8]
                root.zramOn = (p[9] === "1")
                var h = root.history.slice(1)
                h.push(Math.min(1.0, Math.max(0.08, root.cpuGhz / 2.84)))
                root.history = h
                spark.requestPaint()
            }
            disconnectSource(source)
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: exec.connectSource(root.statsCmd)
    }

    function setProfile(prof) {
        root.activeProfile = prof
        exec.connectSource("/usr/local/bin/v60-perf " + prof + " >/dev/null 2>&1 || true")
    }

    component GaugeRing: Canvas {
        id: g
        property real pct: 0.5
        property color ringColor: "#2F80ED"
        property string topText: ""
        property string bigText: ""
        width: 96; height: 96
        onPctChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.lineWidth = 7
            ctx.lineCap = "round"
            ctx.strokeStyle = Qt.rgba(0.10, 0.16, 0.24, 0.14)
            ctx.beginPath(); ctx.arc(48, 48, 40, -Math.PI * 0.75, Math.PI * 0.75); ctx.stroke()
            ctx.strokeStyle = g.ringColor
            ctx.beginPath(); ctx.arc(48, 48, 40, -Math.PI * 0.75, -Math.PI * 0.75 + Math.PI * 1.5 * Math.max(0.04, Math.min(1, g.pct))); ctx.stroke()
        }
        ColumnLayout {
            anchors.centerIn: parent
            spacing: 0
            Text { Layout.alignment: Qt.AlignHCenter; text: g.topText; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
            Text { Layout.alignment: Qt.AlignHCenter; text: g.bigText; font.pixelSize: 14; font.weight: Font.Bold; color: V60Glass.GlassTheme.textPrimary }
        }
    }

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            Text { text: "Hardware tuning & kernel governors"; font.pixelSize: 12; color: V60Glass.GlassTheme.textSecondary; Layout.fillWidth: true }
            V60Glass.GlassPill { text: "SM8250 · Adreno 650"; active: true; accentColor: "#00C8F8" }
        }

        // Card 1: 3 circular gauges + live sparkline (EXACT mockup 18)
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 190
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 8

                Text { text: "LIVE HARDWARE TELEMETRY"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    GaugeRing {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillWidth: true
                        ringColor: "#38BDF8"
                        pct: root.cpuGhz / 2.84
                        topText: "CPU · " + root.cpuTemp + "°C"
                        bigText: root.cpuGhz.toFixed(1) + " GHz"
                    }
                    GaugeRing {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillWidth: true
                        ringColor: "#14B8A6"
                        pct: root.gpuMhz / 670.0
                        topText: "GPU · " + root.gpuTemp + "°C"
                        bigText: root.gpuMhz + " MHz"
                    }
                    GaugeRing {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillWidth: true
                        ringColor: "#FF9F1C"
                        pct: root.powerW / 12.0
                        topText: "Batt Power"
                        bigText: root.powerW.toFixed(1) + "W"
                    }
                }

                Canvas {
                    id: spark
                    Layout.fillWidth: true
                    height: 28
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        var h = root.history
                        if (h.length < 2) return
                        ctx.strokeStyle = "#38BDF8"
                        ctx.lineWidth = 2
                        ctx.beginPath()
                        for (var i = 0; i < h.length; i++) {
                            var x = i * (width / (h.length - 1))
                            var y = height - 4 - h[i] * (height - 8)
                            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
                        }
                        ctx.stroke()
                    }
                }
            }
        }

        // Card 2: System Power Profile + Governors + ZRAM (EXACT mockup 18)
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 244
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                Text { text: "SYSTEM POWER PROFILE"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: [
                            { label: "Saver", arg: "powersave" },
                            { label: "Balanced", arg: "balanced" },
                            { label: "Turbo", arg: "turbo" }
                        ]
                        delegate: V60Glass.GlassPill {
                            required property var modelData
                            Layout.fillWidth: true
                            text: modelData.label
                            clickable: true
                            active: root.activeProfile === modelData.arg
                            accentColor: "#00C8F8"
                            onClicked: root.setProfile(modelData.arg)
                        }
                    }
                }

                Text { text: "CPU FREQUENCY GOVERNOR"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                V60Glass.GlassPill { Layout.fillWidth: true; text: root.govCpu + " · Active (EAS)" }

                Text { text: "ADRENO 650 GPU GOVERNOR"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                V60Glass.GlassPill { Layout.fillWidth: true; text: root.govGpu }

                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text { text: "MEMORY & SWAP (ZRAM)"; font.pixelSize: 11; font.weight: Font.Bold; color: V60Glass.GlassTheme.textPrimary }
                        Text { text: root.zramOn ? "RAM comprimida activa" : "Desactivada"; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
                    }
                    V60Glass.GlassPill {
                        text: root.zramOn ? "ON" : "OFF"
                        active: root.zramOn
                        accentColor: "#00C8F8"
                    }
                }
            }
        }
    }
}
