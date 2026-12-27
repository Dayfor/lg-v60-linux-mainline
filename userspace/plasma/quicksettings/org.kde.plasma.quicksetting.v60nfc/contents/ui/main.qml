import QtQuick

import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.private.mobileshell.quicksettingsplugin as QS
import org.kde.plasma.private.mobileshell.state as MobileShellState

QS.QuickSetting {
    id: root

    property bool activeState: false
    readonly property bool isSpanish: Qt.locale().name.toLowerCase().startsWith("es")
    readonly property string toggleCmd: "sudo -n /usr/local/bin/v60-nfc-ctl toggle"
    readonly property string statusCmd: "sudo -n /usr/local/bin/v60-nfc-ctl is-active"

    text: "NFC"
    icon: "network-wireless-hotspot-symbolic"
    status: activeState ? (isSpanish ? "Activo" : "On") : (isSpanish ? "Apagado" : "Off")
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
