// SPDX-FileCopyrightText: 2022 Devin Lin <devin@kde.org>
// SPDX-License-Identifier: LGPL-2.0-or-later

import QtQuick

import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.private.mobileshell.quicksettingsplugin as QS
import org.kde.plasma.private.mobileshell.state as MobileShellState

QS.QuickSetting {
    id: root

    property bool activeState: true
    readonly property string toggleCmd: "/usr/local/bin/v60-autorotate-ctl toggle"
    readonly property string statusCmd: "/usr/local/bin/v60-autorotate-ctl status"

    text: i18n("Auto-rotate")
    icon: activeState ? "rotation-allowed" : "rotation-locked-portrait"
    status: activeState ? "Activo" : "Bloqueado"
    settingsCommand: "plasma-open-settings kcm_kscreen"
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
