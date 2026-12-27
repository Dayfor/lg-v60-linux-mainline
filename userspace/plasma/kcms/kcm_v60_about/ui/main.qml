/*
 * kcm_v60_about — Literal match to mockup 19_ajustes_acerca_dispositivo_20af8c89.jpg
 * Hero card with 3 spec pills + live mainline specs + real Export dmesg report button.
 */
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "About Device & Kernel"

    property string kernelVer: "--"
    property string osPretty: "Mobian"
    property string memTotal: "8 GB"
    property string diskTotal: "128 GB"
    property string uptimeStr: "--"
    property string reportStatus: ""

    readonly property string infoCmd: "sh -c '" +
        "K=$(uname -r); " +
        "O=$(grep ^PRETTY_NAME= /etc/os-release 2>/dev/null | cut -d= -f2- | tr -d \"\\\"\"); " +
        "MT=$(awk \"/MemTotal/{printf \\\"%.0f GB\\\", \\$2/1048576}\" /proc/meminfo); " +
        "DT=$(df -BG / | awk \"NR==2{print \\$2}\"); " +
        "UP=$(uptime -p 2>/dev/null || echo --); " +
        "echo \"$K|$O|$MT|$DT|$UP\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            var out = (data["stdout"] || "").trim()
            if (source === root.infoCmd) {
                var p = out.split("|")
                if (p.length >= 5) {
                    root.kernelVer = p[0]
                    root.osPretty = p[1] || "Mobian"
                    root.memTotal = p[2]
                    root.diskTotal = p[3]
                    root.uptimeStr = p[4]
                }
            } else if (source.indexOf("dmesg") >= 0) {
                root.reportStatus = "Reporte guardado en ~/v60-report.txt"
            }
            disconnectSource(source)
        }
    }

    Component.onCompleted: exec.connectSource(root.infoCmd)

    component SpecRow: RowLayout {
        property string k: ""
        property string v: ""
        Layout.fillWidth: true
        Text { text: k; font.pixelSize: 12; color: V60Glass.GlassTheme.textSecondary; Layout.fillWidth: true }
        Text { text: v; font.pixelSize: 12; font.weight: Font.Bold; color: V60Glass.GlassTheme.textPrimary }
    }

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            Text { text: "System specs & upstream status"; font.pixelSize: 12; color: V60Glass.GlassTheme.textSecondary; Layout.fillWidth: true }
            V60Glass.GlassPill { text: "Mainline Linux"; active: true; accentColor: "#22C55E" }
        }

        // Hero device card (EXACT mockup 19)
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 146
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 16; spacing: 10
                ColumnLayout {
                    spacing: 2
                    RowLayout {
                        spacing: 8
                        Text { text: "LG V60 ThinQ 5G"; font.pixelSize: 20; font.weight: Font.ExtraBold; color: V60Glass.GlassTheme.textPrimary }
                        V60Glass.GlassPill { text: "timelm"; active: true; accentColor: "#00C8F8" }
                    }
                    Text { text: "Qualcomm Snapdragon 865 (SM8250) · Adreno 650"; font.pixelSize: 11; color: V60Glass.GlassTheme.textSecondary }
                }

                RowLayout {
                    Layout.fillWidth: true; spacing: 6
                    V60Glass.GlassPill { Layout.fillWidth: true; text: root.memTotal + " LPDDR5" }
                    V60Glass.GlassPill { Layout.fillWidth: true; text: root.diskTotal + " UFS" }
                    V60Glass.GlassPill { Layout.fillWidth: true; text: "Slot _b" }
                }
            }
        }

        // Specifications card (EXACT mockup 19)
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 170
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 16; spacing: 8
                Text { text: "SOFTWARE & MAINLINE SPECIFICATIONS"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                SpecRow { k: "Linux Kernel"; v: root.kernelVer }
                SpecRow { k: "OS Environment"; v: root.osPretty }
                SpecRow { k: "Compositor"; v: "KWin 6.7 · Mesa Turnip" }
                SpecRow { k: "Device Tree"; v: "sm8250-lge-timelm.dtb" }
                SpecRow { k: "Uptime"; v: root.uptimeStr }
            }
        }

        // Action pills (EXACT mockup 19)
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            V60Glass.GlassPill {
                Layout.fillWidth: true; text: "Export dmesg Report"; clickable: true
                onClicked: {
                    root.reportStatus = "Exportando..."
                    exec.connectSource("sh -c 'uname -a > ~/v60-report.txt; dmesg >> ~/v60-report.txt 2>&1 || true'")
                }
            }
            V60Glass.GlassPill {
                Layout.fillWidth: true; text: "Refresh Specs"; clickable: true; active: true; accentColor: "#00C8F8"
                onClicked: exec.connectSource(root.infoCmd)
            }
        }

        Text { visible: root.reportStatus.length > 0; text: root.reportStatus; font.pixelSize: 11; color: V60Glass.GlassTheme.textSecondary }
    }
}
