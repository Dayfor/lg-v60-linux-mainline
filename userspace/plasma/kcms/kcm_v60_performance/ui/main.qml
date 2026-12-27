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
    property int skinTemp: 0
    property int ramPct: 0
    property string ramText: "-- / 8G"
    property string fSilver: "--"
    property string fGold: "--"
    property string fPrime: "--"
    property string fGpu: "--"
    property string govCpu: "--"
    property string govGpu: "--"
    property string zramText: "--"
    property string swapText: "--"

    readonly property string statsCmd: "sh -c '" +
        "P=$(cat /var/lib/v60-perf-profile 2>/dev/null || cat /run/v60-perf-profile 2>/dev/null || echo balanced); " +
        "T=0; SK=0; for z in /sys/class/thermal/thermal_zone*; do ty=$(cat $z/type 2>/dev/null); v=$(cat $z/temp 2>/dev/null || echo 0); " +
        "case $ty in cpu*|cluster*) [ $v -gt $T ] && T=$v;; skin-thermal) SK=$v;; esac; done; " +
        "read MT MA <<< $(awk \"/MemTotal/{t=\\$2} /MemAvailable/{a=\\$2} END{print t, a}\" /proc/meminfo); " +
        "MU=$((MT - MA)); RP=$((MU * 100 / MT)); MG=$(awk -v u=$MU -v t=$MT \"BEGIN{printf \\\"%.1fG / %.0fG\\\", u/1048576, t/1048576}\"); " +
        "F0=$(awk \"{printf \\\"%d MHz\\\", \\$1/1000}\" /sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq 2>/dev/null || echo --); " +
        "F4=$(awk \"{printf \\\"%d MHz\\\", \\$1/1000}\" /sys/devices/system/cpu/cpufreq/policy4/scaling_cur_freq 2>/dev/null || echo --); " +
        "F7=$(awk \"{printf \\\"%d MHz\\\", \\$1/1000}\" /sys/devices/system/cpu/cpufreq/policy7/scaling_cur_freq 2>/dev/null || echo --); " +
        "FG=$(awk \"{printf \\\"%d MHz\\\", \\$1/1000000}\" /sys/class/devfreq/3d00000.gpu/cur_freq 2>/dev/null || echo --); " +
        "GC=$(cat /sys/devices/system/cpu/cpufreq/policy7/scaling_governor 2>/dev/null || echo --); " +
        "GG=$(cat /sys/class/devfreq/3d00000.gpu/governor 2>/dev/null || echo --); " +
        "ZR=$(awk \"{printf \\\"%.0f MB\\\", \\$1/1048576}\" /sys/block/zram0/mm_stat 2>/dev/null || echo --); " +
        "SW=$(swapon --show=USED --noheadings 2>/dev/null | head -n1 | xargs); [ -z \"$SW\" ] && SW=0B; " +
        "echo \"$P|$((T/1000))|$((SK/1000))|$RP|$MG|$F0|$F4|$F7|$FG|$GC|$GG|$ZR|$SW\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            var p = (data["stdout"] || "").trim().split("|")
            if (p.length >= 13) {
                root.activeProfile = p[0]
                root.cpuTemp = parseInt(p[1]) || 0
                root.skinTemp = parseInt(p[2]) || 0
                root.ramPct = parseInt(p[3]) || 0
                root.ramText = p[4]
                root.fSilver = p[5]
                root.fGold = p[6]
                root.fPrime = p[7]
                root.fGpu = p[8]
                root.govCpu = p[9]
                root.govGpu = p[10]
                root.zramText = p[11]
                root.swapText = p[12]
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

    component StatRow: RowLayout {
        property string k: ""
        property string v: ""
        Layout.fillWidth: true
        Text { text: k; font.pixelSize: 12; color: V60Glass.GlassTheme.textSecondary; Layout.fillWidth: true }
        Text { text: v; font.pixelSize: 12; font.weight: Font.Bold; color: V60Glass.GlassTheme.textPrimary }
    }

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        // Live Thermal Header Card
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 96
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 8
                Text { text: "TELEMETRÍA TÉRMICA EN VIVO (SM8250)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16
                    ColumnLayout {
                        spacing: 0
                        Text { text: "CPU MAX"; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
                        Text { text: root.cpuTemp + "°C"; font.pixelSize: 24; font.weight: Font.Bold; color: root.cpuTemp >= 70 ? "#FF3B6B" : (root.cpuTemp >= 55 ? "#FF7A1A" : "#22C55E") }
                    }
                    ColumnLayout {
                        spacing: 0
                        Text { text: "SKIN"; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
                        Text { text: root.skinTemp + "°C"; font.pixelSize: 24; font.weight: Font.Bold; color: V60Glass.GlassTheme.textPrimary }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text { text: "RAM USADA"; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
                        Text { text: root.ramPct + "%"; font.pixelSize: 24; font.weight: Font.Bold; color: V60Glass.GlassTheme.accentCyan }
                        Text { text: root.ramText; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
                    }
                }
            }
        }

        // Power Profile Selector (v60-perf)
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 94
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 8
                Text { text: "PERFIL DE ENERGÍA (v60-perf)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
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
                            accentColor: modelData === "turbo" ? "#FF3B6B" : (modelData === "performance" ? "#FF7A1A" : "#00C8F8")
                            onClicked: root.setProfile(modelData)
                        }
                    }
                }
            }
        }

        // CPU Clusters & GPU Frequencies
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 170
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 6
                Text { text: "CLUSTERS CPU & ADRENO 650"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                StatRow { k: "Silver (4× A55 · policy0)"; v: root.fSilver }
                StatRow { k: "Gold (3× A77 · policy4)"; v: root.fGold }
                StatRow { k: "Prime (1× A77 · policy7)"; v: root.fPrime }
                StatRow { k: "Gobernador CPU"; v: root.govCpu }
                StatRow { k: "GPU Adreno 650 (3d00000.gpu)"; v: root.fGpu }
                StatRow { k: "Gobernador GPU"; v: root.govGpu }
            }
        }

        // Memory / ZRAM
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 92
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 6
                Text { text: "MEMORIA Y ZRAM"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                StatRow { k: "ZRAM comprimida"; v: root.zramText }
                StatRow { k: "Swap total usado"; v: root.swapText }
            }
        }
    }
}
