/*
 * kcm_v60_storage — Literal match to mockup 23_ajustes_almacenamiento_particiones_c07fdfe7.jpg
 * Segmented usage bar + TRIM button + Rootfs / microSD / ZRAM live cards.
 */
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Storage & Partitions"

    property real usedGb: 0
    property real totalGb: 1
    property real freeGb: 0
    property int usedPct: 0
    property string rootDev: "/dev/sda28"
    property string zramInfo: "--"
    property string swapInfo: "0B"
    property string sdInfo: "No montada"
    property string trimStatus: ""

    readonly property string readCmd: "sh -c '" +
        "read DEV DT DU DA DP <<< $(df -BG / | awk \"NR==2{gsub(/G/,\\\"\\\",\\$2); gsub(/G/,\\\"\\\",\\$3); gsub(/G/,\\\"\\\",\\$4); gsub(/%/,\\\"\\\",\\$5); print \\$1, \\$2, \\$3, \\$4, \\$5}\"); " +
        "ZR=$(awk \"{printf \\\"%.0f MB\\\", \\$1/1048576}\" /sys/block/zram0/mm_stat 2>/dev/null || echo --); " +
        "SW=$(swapon --show=USED --noheadings 2>/dev/null | head -n1 | xargs); [ -z \"$SW\" ] && SW=0B; " +
        "SD=$(df -h /media/*/* /run/media/*/* 2>/dev/null | awk \"NR==2{print \\$1\\\" · \\\"\\$3\\\"/\\\"\\$2}\"); " +
        "[ -z \"$SD\" ] && SD=\"No montada\"; " +
        "echo \"$DEV|$DT|$DU|$DA|$DP|$ZR|$SW|$SD\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            var out = (data["stdout"] || "").trim()
            if (source === root.readCmd) {
                var p = out.split("|")
                if (p.length >= 8) {
                    root.rootDev = p[0]
                    root.totalGb = parseFloat(p[1]) || 1
                    root.usedGb = parseFloat(p[2]) || 0
                    root.freeGb = parseFloat(p[3]) || 0
                    root.usedPct = parseInt(p[4]) || 0
                    root.zramInfo = p[5]
                    root.swapInfo = p[6]
                    root.sdInfo = p[7]
                }
            } else if (source.indexOf("fstrim") >= 0) {
                root.trimStatus = out || "TRIM completado"
            }
            disconnectSource(source)
        }
    }

    Component.onCompleted: exec.connectSource(root.readCmd)

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            Text { text: "Flash memory, mount points & swap"; font.pixelSize: 12; color: V60Glass.GlassTheme.textSecondary; Layout.fillWidth: true }
            V60Glass.GlassPill { text: "UFS · ext4"; active: true; accentColor: "#22C55E" }
        }

        // Card 1: Big usage + segmented bar + TRIM / Refresh buttons (EXACT mockup 23)
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 168
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 8

                Text { text: "STORAGE USAGE"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                Text {
                    text: root.usedGb.toFixed(0) + " GB used of " + root.totalGb.toFixed(0) + " GB"
                    font.pixelSize: 20; font.weight: Font.Bold; color: V60Glass.GlassTheme.textPrimary
                }
                Text { text: root.usedPct + "% utilized · " + root.freeGb.toFixed(0) + " GB free"; font.pixelSize: 11; color: V60Glass.GlassTheme.textSecondary }

                // Segmented color bar
                Rectangle {
                    Layout.fillWidth: true; height: 22; radius: 7
                    color: Qt.rgba(0.08, 0.14, 0.22, 0.12); clip: true
                    RowLayout {
                        anchors.fill: parent; spacing: 2
                        Rectangle { Layout.fillHeight: true; Layout.preferredWidth: Math.max(20, parent.width * (root.usedPct * 0.55 / 100.0)); color: "#2F80ED" }
                        Rectangle { Layout.fillHeight: true; Layout.preferredWidth: Math.max(12, parent.width * (root.usedPct * 0.35 / 100.0)); color: "#22C55E" }
                        Rectangle { Layout.fillHeight: true; Layout.preferredWidth: Math.max(8, parent.width * (root.usedPct * 0.10 / 100.0)); color: "#8A4FFF" }
                        Item { Layout.fillWidth: true }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    V60Glass.GlassPill {
                        Layout.fillWidth: true; text: "TRIM / fstrim Now"; clickable: true; active: true; accentColor: "#00C8F8"
                        onClicked: { root.trimStatus = "Ejecutando fstrim..."; exec.connectSource("pkexec fstrim -v / 2>&1 || true") }
                    }
                    V60Glass.GlassPill {
                        Layout.fillWidth: true; text: "Refrescar"; clickable: true
                        onClicked: exec.connectSource(root.readCmd)
                    }
                }
            }
        }

        // Card 2: Mount points & ZRAM (EXACT mockup 23)
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 162
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 14; spacing: 10
                ColumnLayout {
                    spacing: 1
                    Text { text: "INTERNAL ROOTFS"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                    Text { text: root.rootDev + " · Mounted RW · " + root.freeGb.toFixed(0) + " GB free"; font.pixelSize: 13; font.weight: Font.DemiBold; color: V60Glass.GlassTheme.textPrimary }
                }
                ColumnLayout {
                    spacing: 1
                    Text { text: "MICROSDXC EXTERNAL STORAGE"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                    Text { text: root.sdInfo; font.pixelSize: 13; font.weight: Font.DemiBold; color: V60Glass.GlassTheme.textPrimary }
                }
                ColumnLayout {
                    spacing: 1
                    Text { text: "ZRAM + SWAP"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                    Text { text: "ZRAM: " + root.zramInfo + " · Swap usado: " + root.swapInfo; font.pixelSize: 13; font.weight: Font.DemiBold; color: V60Glass.GlassTheme.textPrimary }
                }
            }
        }

        Text { visible: root.trimStatus.length > 0; text: root.trimStatus; font.pixelSize: 11; color: V60Glass.GlassTheme.textSecondary }
    }
}
