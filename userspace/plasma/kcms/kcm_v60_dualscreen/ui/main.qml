/*
 * kcm_v60_dualscreen — Literal match to mockup 17_hub_dual_screen_b7ca7be2.jpg
 * Displays dual-screen topology diagram + real DRM connector detection + v60-display-ctl launcher.
 */
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Dual Screen & Display Hub"

    property bool secondDetected: false
    property string displaysInfo: "DSI-1"
    property int mainBright: 65

    readonly property string probeCmd: "sh -c '" +
        "D=$(for p in /sys/class/drm/card*-*/status; do [ \"$(cat $p 2>/dev/null)\" = \"connected\" ] && basename $(dirname $p); done | tr \"\\n\" \" \"); " +
        "C=$(echo \"$D\" | grep -qE \"DP-1|DSI-2\" && echo 1 || echo 0); " +
        "B=$(cat /sys/class/backlight/*/brightness 2>/dev/null | head -n1 || echo 0); " +
        "M=$(cat /sys/class/backlight/*/max_brightness 2>/dev/null | head -n1 || echo 1); " +
        "echo \"$C|$D|$((B*100/(M>0?M:1)))\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            if (source === root.probeCmd) {
                var p = (data["stdout"] || "").trim().split("|")
                if (p.length >= 3) {
                    root.secondDetected = (p[0] === "1")
                    root.displaysInfo = p[1].trim() || "DSI-1"
                    root.mainBright = parseInt(p[2]) || 65
                }
            }
            disconnectSource(source)
        }
    }

    Component.onCompleted: exec.connectSource(root.probeCmd)

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            Text { text: "LG V60 Dual Screen & External"; font.pixelSize: 12; color: V60Glass.GlassTheme.textSecondary; Layout.fillWidth: true }
            V60Glass.GlassPill {
                text: root.secondDetected ? "2nd Display Active" : "Main Only"
                active: root.secondDetected
                accentColor: "#22C55E"
            }
        }

        // Dual-screen visual topology card (EXACT mockup 17)
        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 170
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 14; spacing: 10
                RowLayout {
                    Layout.fillWidth: true; spacing: 14
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { Layout.alignment: Qt.AlignHCenter; text: "Main Display"; font.pixelSize: 12; font.weight: Font.Bold; color: V60Glass.GlassTheme.textPrimary }
                        Text { Layout.alignment: Qt.AlignHCenter; text: "1080×2460 · 60Hz"; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter; width: 46; height: 82; radius: 8
                            color: Qt.rgba(0.0, 0.78, 0.97, 0.25); border.width: 2; border.color: "#00C8F8"
                            Text { anchors.centerIn: parent; text: "1"; font.pixelSize: 16; font.weight: Font.Bold; color: "#00C8F8" }
                        }
                    }

                    Rectangle {
                        width: 38; height: 38; radius: 19
                        color: root.secondDetected ? "#00C8F8" : Qt.rgba(0.4, 0.5, 0.6, 0.2)
                        Text { anchors.centerIn: parent; text: "⇄"; font.pixelSize: 18; font.weight: Font.Bold; color: "#FFFFFF" }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { Layout.alignment: Qt.AlignHCenter; text: "Secondary"; font.pixelSize: 12; font.weight: Font.Bold; color: V60Glass.GlassTheme.textPrimary }
                        Text { Layout.alignment: Qt.AlignHCenter; text: root.secondDetected ? "Connected" : "Standby"; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter; width: 46; height: 82; radius: 8
                            color: root.secondDetected ? Qt.rgba(0.13, 0.77, 0.37, 0.25) : Qt.rgba(0.4, 0.5, 0.6, 0.12)
                            border.width: 2; border.color: root.secondDetected ? "#22C55E" : Qt.rgba(0.4, 0.5, 0.6, 0.4)
                            Text { anchors.centerIn: parent; text: "2"; font.pixelSize: 16; font.weight: Font.Bold; color: root.secondDetected ? "#22C55E" : V60Glass.GlassTheme.textSecondary }
                        }
                    }
                }
                Text { Layout.alignment: Qt.AlignHCenter; text: "Conectores activos: " + root.displaysInfo; font.pixelSize: 10; color: V60Glass.GlassTheme.textSecondary }
            }
        }

        // 2x2 quick control grid (EXACT mockup 17)
        GridLayout {
            Layout.fillWidth: true; columns: 2; rowSpacing: 8; columnSpacing: 8
            V60Glass.GlassTile { Layout.fillWidth: true; title: "Extend / Wide"; subtitle: "v60-dp-mode"; iconText: "◫"; onClicked: exec.connectSource("/usr/local/bin/v60-dp-mode extend >/dev/null 2>&1 || true") }
            V60Glass.GlassTile { Layout.fillWidth: true; title: "Mirror"; subtitle: "Espejar pantalla"; iconText: "⇄"; onClicked: exec.connectSource("/usr/local/bin/v60-dp-mode mirror >/dev/null 2>&1 || true") }
            V60Glass.GlassTile { Layout.fillWidth: true; title: "Virtual Touchpad"; subtitle: "v60-mouse-ctl"; iconText: "🖱"; onClicked: exec.connectSource("/usr/local/bin/v60-mouse-ctl toggle >/dev/null 2>&1 || true") }
            V60Glass.GlassTile { Layout.fillWidth: true; title: "Display Tool"; subtitle: "v60-display-ctl"; iconText: "⚙"; onClicked: exec.connectSource("/usr/local/bin/v60-display-ctl.py >/dev/null 2>&1 &") }
        }

        V60Glass.GlassPill {
            Layout.fillWidth: true; text: "Refrescar estado de pantallas"; clickable: true; active: true; accentColor: "#00C8F8"
            onClicked: exec.connectSource(root.probeCmd)
        }
    }
}
