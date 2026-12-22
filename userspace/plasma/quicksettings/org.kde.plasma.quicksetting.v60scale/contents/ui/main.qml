import QtQuick

import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.private.mobileshell.quicksettingsplugin as QS
import org.kde.plasma.private.mobileshell.state as MobileShellState

QS.QuickSetting {
    id: root

    property bool compactMode: false
    readonly property bool isSpanish: Qt.locale().name.toLowerCase().startsWith("es")
    readonly property string toggleCmd: "/usr/local/bin/v60-scale toggle"
    readonly property string statusCmd: "/usr/local/bin/v60-scale status"

    text: isSpanish ? "Ajustar Pantalla" : "Display Scale"
    icon: "zoom-fit-best"
    status: compactMode ? (isSpanish ? "Compacto (1.5x)" : "Compact (1.5x)") : (isSpanish ? "Móvil (2.65x)" : "Mobile (2.65x)")
    settingsCommand: "v60-display-ctl.py"
    enabled: compactMode
    available: true

    function runCmd(cmd) {
        execSource.disconnectSource(cmd)
        execSource.connectSource(cmd)
    }

    function refreshState() {
        runCmd(statusCmd)
    }

    function toggle() {
        runCmd(toggleCmd)
    }

    Component.onCompleted: refreshState()

    Connections {
        target: MobileShellState.ShellDBusClient

        function onIsActionDrawerOpenChanged(visible) {
            if (visible) {
                root.refreshState()
            }
        }
    }

    Plasma5Support.DataSource {
        id: execSource
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            var exitCode = data["exit code"]
            var stdout = (data["stdout"] || "").trim()
            if (exitCode === 0 && stdout.length > 0) {
                root.compactMode = (stdout === "1")
            }
            execSource.disconnectSource(sourceName)
        }
    }
}
