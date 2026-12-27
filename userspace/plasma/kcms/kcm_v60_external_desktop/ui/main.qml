import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "External Desktop (DP-Alt)"

    property bool dpConnected: false
    property string statusMsg: ""

    readonly property string probeCmd: "sh -c '" +
        "S=$(cat /sys/class/drm/card*-DP-1/status 2>/dev/null | head -n1); " +
        "[ \"$S\" = \"connected\" ] && echo 1 || echo 0'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            if (source === root.probeCmd) {
                root.dpConnected = ((data["stdout"] || "").trim() === "1")
            }
            disconnectSource(source)
        }
    }

    Component.onCompleted: exec.connectSource(root.probeCmd)

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "🖥"
            text: root.dpConnected ? "Monitor externo DP-1 CONECTADO" : "Sin monitor externo en USB-C"
            active: root.dpConnected
            accentColor: V60Glass.GlassTheme.accentGreen
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 96
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 8
                Text { text: "MODO PANTALLA (v60-dp-mode)"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: [
                            { label: "Extend", arg: "extend" },
                            { label: "Mirror", arg: "mirror" },
                            { label: "External", arg: "external" }
                        ]
                        delegate: V60Glass.GlassPill {
                            required property var modelData
                            Layout.fillWidth: true
                            text: modelData.label
                            clickable: true
                            accentColor: V60Glass.GlassTheme.accentCyan
                            onClicked: {
                                root.statusMsg = "Aplicando modo " + modelData.label + "..."
                                exec.connectSource("/usr/local/bin/v60-dp-mode " + modelData.arg + " >/dev/null 2>&1 || true")
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            V60Glass.GlassPill {
                text: "Touchpad virtual"
                clickable: true
                onClicked: exec.connectSource("/usr/local/bin/v60-mouse-ctl toggle >/dev/null 2>&1 || true")
            }
            V60Glass.GlassPill {
                text: "Refrescar DP-1"
                clickable: true
                onClicked: exec.connectSource(root.probeCmd)
            }
        }

        Text { visible: root.statusMsg.length > 0; text: root.statusMsg; font.pixelSize: 11; color: V60Glass.GlassTheme.textSecondary }
    }
}
