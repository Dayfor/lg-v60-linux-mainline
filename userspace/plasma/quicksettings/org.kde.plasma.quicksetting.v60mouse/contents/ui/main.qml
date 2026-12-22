import QtQuick

import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.private.mobileshell.quicksettingsplugin as QS
import org.kde.plasma.private.mobileshell.state as MobileShellState

QS.QuickSetting {
    id: root

    property bool activeState: false
    readonly property bool isSpanish: Qt.locale().name.toLowerCase().startsWith("es")
    readonly property string toggleCmd: "/usr/local/bin/v60-mouse-ctl toggle"
    readonly property string statusCmd: "/usr/local/bin/v60-mouse-ctl status"

    text: isSpanish ? "Modo Ratón" : "Mouse Mode"
    icon: "input-mouse"
    status: activeState ? (isSpanish ? "Activo" : "Active") : (isSpanish ? "Inactivo" : "Inactive")
    settingsCommand: "v60-mouse-config.py"
    enabled: activeState
    available: true

    function runCmd(cmd) {
        execSource.disconnectSource(cmd)
        execSource.connectSource(cmd)
    }

    function refreshState() {
        runCmd(statusCmd)
    }

    function toggle() {
        if (!activeState) {
            MobileShellState.ShellDBusClient.closeActionDrawer()
        }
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
                root.activeState = (stdout === "1")
            }
            execSource.disconnectSource(sourceName)
        }
    }
}
