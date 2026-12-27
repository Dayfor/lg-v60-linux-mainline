import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.v60.glass as V60Glass

Kirigami.ScrollablePage {
    id: root
    title: "Gaming & Emulation"

    property string fsrPreset: "720p"
    property string perfMode: "balanced"
    property bool steamInstalled: false
    property string statusMsg: ""

    readonly property string probeCmd: "sh -c '" +
        "P=$(cat /var/lib/v60-perf-profile 2>/dev/null || echo balanced); " +
        "S=$([ -x /usr/local/bin/v60-steam ] && echo 1 || echo 0); " +
        "echo \"$P|$S\"'"

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            var out = (data["stdout"] || "").trim()
            if (source === root.probeCmd) {
                var p = out.split("|")
                if (p.length >= 2) {
                    root.perfMode = p[0]
                    root.steamInstalled = (p[1] === "1")
                }
            }
            disconnectSource(source)
        }
    }

    Component.onCompleted: exec.connectSource(root.probeCmd)

    ColumnLayout {
        width: root.width - 24
        spacing: 12

        V60Glass.GlassPill {
            iconName: "🎮"
            text: "Mesa Turnip · Gamescope · Perf: " + root.perfMode
        }

        V60Glass.GlassCard {
            Layout.fillWidth: true
            implicitHeight: 96
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 8
                Text { text: "PERFIL DE RENDIMIENTO EN JUEGO"; font.pixelSize: 10; font.weight: Font.Bold; color: V60Glass.GlassTheme.textSecondary }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: ["balanced", "performance", "turbo"]
                        delegate: V60Glass.GlassPill {
                            required property string modelData
                            Layout.fillWidth: true
                            text: modelData
                            clickable: true
                            active: root.perfMode === modelData
                            accentColor: modelData === "turbo" ? V60Glass.GlassTheme.accentOrange : V60Glass.GlassTheme.accentViolet
                            onClicked: {
                                root.perfMode = modelData
                                exec.connectSource("/usr/local/bin/v60-perf " + modelData + " >/dev/null 2>&1 || true")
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
                text: "Abrir Steam"
                clickable: true
                active: root.steamInstalled
                accentColor: V60Glass.GlassTheme.accentBlue
                onClicked: {
                    root.statusMsg = "Lanzando v60-steam..."
                    exec.connectSource("/usr/local/bin/v60-steam >/dev/null 2>&1 &")
                }
            }
            V60Glass.GlassPill {
                text: "Modo GameMode"
                clickable: true
                active: true
                accentColor: V60Glass.GlassTheme.accentCoral
                onClicked: {
                    root.statusMsg = "Cambiando a sesión gamemode..."
                    exec.connectSource("/usr/local/bin/v60-session-switch gamemode >/dev/null 2>&1 &")
                }
            }
        }

        Text { visible: root.statusMsg.length > 0; text: root.statusMsg; font.pixelSize: 11; color: V60Glass.GlassTheme.textSecondary }
    }
}
