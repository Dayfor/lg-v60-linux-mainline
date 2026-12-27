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
    property int ramPct: 0
    property string ramText: "-- / 8G"
    property string cpuFreq: "--"
    property string gpuFreq: "--"
    property string zramText: "--"

    readonly property string statsCmd: "sh -c '" +
        "P=$(cat /var/lib/v60-perf-profile 2>/dev/null || cat /run/v60-perf-profile 2>/dev/null || echo balanced); " +
        "T=0; for z in /sys/class/thermal/thermal_zone*; do case $(cat $z/type 2>/dev/null) in cpu*|cluster*) v=$(cat $z/temp 2>/dev/null); [ ${v:-0} -gt $T ] && T=$v;; esac; done; " +
        "read MT MA <<< $(awk \"/MemTotal/{t=\\$2} /MemAvailable/{a=\\$2} END{print t, a}\" /proc/meminfo); " +
        "MU=$((MT - MA)); RP=$((MU * 100 / MT)); MG=$(awk -v u=$MU -v t=$MT \"BEGIN{printf \\\"%.1fG / %.0fG\\\", u/1048576, t/1048576}\"); " +
        "CF=$(awk \"{printf \\\"%d MHz\\\", \\$1/1000}\" /sys/devices/system/cpu/cpu7/cpufreq/scaling_cur_freq 2>/dev/null || echo --); " +
        "GF=$(awk \"{printf \\\"%d MHz\\\", \\$1/1000000}\" /sys/class/devfreq/3d00000.gpu/cur_freq 2>/dev/null || echo --); " +
        "ZR=$(awk \"{printf \\\"%.0f MB\\\", \\$1/1048576}\" /sys/block/zram0/mm_stat 2>/dev/null || echo --); " +
        "echo \"$P|$((T/1000))|$RP|$MG|$CF|$GF|$ZR\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            var p = (data["stdout"] || "").trim().split("|")
            if (p.length >= 7) {
                root.activeProfile = p[0]
                root.cpuTemp = parseInt(p[1]) || 0
                root.ramPct = parseInt(p[2]) || 0
                root.ramText = p[3]
                root.cpuFreq = p[4]
                root.gpuFreq = p[5]
                root.zramText = p[6]
            }
            disconnectSource(source)
        }
    }

    Timer {
        interval: 2500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: exec.connectSource(root.statsCmd)
    }

    function setProfile(prof) {
        root.activeProfile = prof
        exec.connectSource("/usr/local/bin/v60-perf " + prof + " >/dev/null 2>&1 || true")
    }

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "⚡"
            text: "SM8250 · CPU " + root.cpuFreq + " · GPU " + root.gpuFreq
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 98
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 8
                Text { text: "POWER PROFILE (v60-perf)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: ["powersave", "balanced", "performance", "turbo"]
                        delegate: V60Glass.GlassPill {
                            required property string modelData
                            Layout.fillWidth: true
                            text: modelData
                            clickable: true
                            active: root.activeProfile === modelData
                            accentColor: modelData === "turbo" ? V60Glass.GlassTheme.accentOrange : V60Glass.GlassTheme.accentCyan
                            onClicked: root.setProfile(modelData)
                        }
                    }
                }
            }
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 112
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 6
                Text { text: "LIVE THERMAL & MEMORY"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                Text { text: "CPU Max: " + root.cpuTemp + "°C   ·   Prime (A77): " + root.cpuFreq; font.pixelSize: 13; font.weight: Font.DemiBold; color: V60Glass.GlassTheme.textPrimary }
                Text { text: "GPU (Adreno 650): " + root.gpuFreq; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
                Text { text: "RAM: " + root.ramPct + "% (" + root.ramText + ")   ·   ZRAM: " + root.zramText; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
            }
        }
    }
}
