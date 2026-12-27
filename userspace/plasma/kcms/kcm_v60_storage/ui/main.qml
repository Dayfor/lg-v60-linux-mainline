import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Storage & Partitions"

    property string rootUsed: "--"
    property string rootTotal: "--"
    property int rootPct: 0
    property string zramInfo: "--"
    property string sdInfo: "No montada"
    property string trimStatus: ""

    readonly property string readCmd: "sh -c '" +
        "read RU RT RP <<< $(df -BG / | awk \"NR==2{gsub(/G/,\\\"\\\",\\$3); gsub(/G/,\\\"\\\",\\$2); gsub(/%/,\\\"\\\",\\$5); print \\$3, \\$2, \\$5}\"); " +
        "ZR=$(awk \"{printf \\\"%.0f MB\\\", \\$1/1048576}\" /sys/block/zram0/mm_stat 2>/dev/null || echo --); " +
        "SD=$(df -h /media/*/* /run/media/*/* 2>/dev/null | awk \"NR==2{print \\$3\\\" / \\\"\\$2\\\" (\\\"\\$5\\\")\\\"}\"); " +
        "[ -z \"$SD\" ] && SD=\"No montada\"; " +
        "echo \"$RU|$RT|$RP|$ZR|$SD\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            var out = (data["stdout"] || "").trim()
            if (source === root.readCmd) {
                var p = out.split("|")
                if (p.length >= 5) {
                    root.rootUsed = p[0] + " GB"
                    root.rootTotal = p[1] + " GB"
                    root.rootPct = parseInt(p[2]) || 0
                    root.zramInfo = p[3]
                    root.sdInfo = p[4]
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

        V60Glass.GlassPill {
            iconName: "💾"
            text: "UFS 2.1 Internal · Slot _b · " + root.rootUsed + " / " + root.rootTotal
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 112
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 6
                Text { text: "ROOTFS / (" + root.rootPct + "%)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                Rectangle {
                    Layout.fillWidth: true
                    height: 10; radius: 5
                    color: Qt.rgba(0.08, 0.14, 0.22, 0.14)
                    Rectangle {
                        width: Math.max(8, parent.width * Math.min(1, root.rootPct / 100.0))
                        height: parent.height; radius: 5
                        color: root.rootPct > 85 ? V60Glass.GlassTheme.accentCoral : V60Glass.GlassTheme.accentCyan
                    }
                }
                Text { text: "ZRAM: " + root.zramInfo + "   ·   microSD: " + root.sdInfo; font.pixelSize: 12; color: V60Glass.GlassTheme.textPrimary }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            V60Glass.GlassPill {
                text: "Actualizar"
                clickable: true
                onClicked: exec.connectSource(root.readCmd)
            }
            V60Glass.GlassPill {
                text: "Ejecutar fstrim /"
                clickable: true
                active: true
                accentColor: V60Glass.GlassTheme.accentGreen
                onClicked: {
                    root.trimStatus = "Ejecutando fstrim..."
                    exec.connectSource("pkexec fstrim -v / 2>&1 || true")
                }
            }
        }

        Text {
            visible: root.trimStatus.length > 0
            text: root.trimStatus
            font.pixelSize: 11
            color: V60Glass.GlassTheme.textSecondary
        }
    }
}
