import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "About LG V60"

    property string kernelVer: "--"
    property string osPretty: "Mobian"
    property string modelName: "LG V60 ThinQ 5G (timelm)"
    property string memTotal: "8 GB"
    property string uptimeStr: "--"

    readonly property string infoCmd: "sh -c '" +
        "K=$(uname -r); " +
        "O=$(grep ^PRETTY_NAME= /etc/os-release 2>/dev/null | cut -d= -f2- | tr -d \"\\\"\"); " +
        "M=$(tr -d \"\\0\" < /sys/firmware/devicetree/base/model 2>/dev/null || echo \"LG V60 ThinQ 5G\"); " +
        "MT=$(awk \"/MemTotal/{printf \\\"%.1f GB\\\", \\$2/1048576}\" /proc/meminfo); " +
        "UP=$(uptime -p 2>/dev/null || echo --); " +
        "echo \"$K|$O|$M|$MT|$UP\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            var p = (data["stdout"] || "").trim().split("|")
            if (p.length >= 5) {
                root.kernelVer = p[0]
                root.osPretty = p[1] || "Mobian"
                root.modelName = p[2]
                root.memTotal = p[3]
                root.uptimeStr = p[4]
            }
            disconnectSource(source)
        }
    }

    Component.onCompleted: exec.connectSource(root.infoCmd)

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "📱"
            text: root.modelName
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 168
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 6
                Text { text: "SYSTEM SUMMARY (LIVE)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                Text { text: "SoC: Qualcomm Snapdragon 865 (SM8250) · " + root.memTotal + " RAM"; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
                Text { text: "OS: " + root.osPretty; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
                Text { text: "Kernel: Linux " + root.kernelVer; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
                Text { text: "GPU: Adreno 650 (Mesa Turnip / Freedreno)"; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
                Text { text: "Uptime: " + root.uptimeStr; font.pixelSize: 13; color: V60Glass.GlassTheme.textPrimary }
            }
        }
    }
}
