/*
 * V60Glass Power Menu for LG V60 ThinQ 5G (SM8250 / timelm)
 * Based on org.kde.breeze.mobile Logout.qml (Plasma Mobile 6.7.4)
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls

import org.kde.kirigami as Kirigami
import org.kde.coreaddons as KCoreAddons
import org.kde.v60.glass as V60Glass

import org.kde.plasma.private.sessions 2.0
import org.kde.plasma.private.mobileshell as MobileShell
import org.kde.plasma.private.mobileshell.shellsettingsplugin as ShellSettings

Item {
    id: root

    Kirigami.Theme.colorSet: Kirigami.Theme.Complementary
    Kirigami.Theme.inherit: false
    signal logoutRequested()
    signal haltRequested()
    signal suspendRequested(int spdMethod)
    signal rebootRequested()
    signal rebootRequested2(int opt)
    signal cancelRequested()
    signal lockScreenRequested()

    Controls.Action {
        onTriggered: closeAnim.execute(root.cancelRequested)
        shortcut: "Escape"
    }

    Rectangle {
        id: blackOverlay
        anchors.fill: parent
        color: "black"
        opacity: 0
        z: opacity > 0 ? 10 : 0
    }

    Rectangle {
        id: background
        anchors.fill: parent
        color: V60Glass.GlassTheme.darkMode ? Qt.rgba(0.02, 0.04, 0.08, 0.55) : Qt.rgba(0.08, 0.14, 0.22, 0.36)
        opacity: 0
    }

    MouseArea {
        anchors.fill: parent
        onClicked: closeAnim.execute(root.cancelRequested)
    }

    Component.onCompleted: openAnim.restart()
    onVisibleChanged: {
        if (visible) openAnim.restart()
    }

    ParallelAnimation {
        id: openAnim
        running: true
        OpacityAnimator {
            target: contentRoot
            from: 0; to: 1
            duration: 180
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: mainCard
            property: "scale"
            from: 0.94; to: 1.0
            duration: 200
            easing.type: Easing.OutCubic
        }
        OpacityAnimator {
            target: background
            from: 0; to: 1
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    SequentialAnimation {
        id: closeAnim
        running: false
        property bool closeToBlack: false
        property var callback
        function execute(call) {
            callback = call
            closeAnim.restart()
        }
        ParallelAnimation {
            OpacityAnimator {
                target: contentRoot
                from: 1; to: 0
                duration: 140
                easing.type: Easing.InCubic
            }
            OpacityAnimator {
                target: background
                from: 1; to: 0
                duration: 140
                easing.type: Easing.InCubic
            }
            OpacityAnimator {
                target: blackOverlay
                from: 0; to: closeAnim.closeToBlack ? 1 : 0
                duration: 160
                easing.type: Easing.InCubic
            }
        }
        ScriptAction {
            script: {
                if (closeAnim.callback) closeAnim.callback()
                contentRoot.opacity = 1
                background.opacity = 1
            }
        }
    }

    // Inline power tile component (2x2 grid)
    component PowerTile: V60Glass.GlassCard {
        id: tile
        property string title: ""
        property string subtitle: ""
        property string iconName: ""
        property color badgeColor: V60Glass.GlassTheme.accentCyan
        signal triggered()

        strong: true
        cardRadius: 22
        implicitHeight: 132
        Layout.fillWidth: true
        scale: tileMouse.pressed ? 0.955 : 1.0
        Behavior on scale { NumberAnimation { duration: 90 } }

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 8
            width: parent.width - 16

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 56; height: 56; radius: 28
                color: tile.badgeColor

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 28; height: 28
                    source: tile.iconName
                    color: "#FFFFFF"
                    isMask: true
                }
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: tile.title
                font.pixelSize: 15
                font.weight: Font.Bold
                color: V60Glass.GlassTheme.textPrimary
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: tile.subtitle
                font.pixelSize: 11
                color: V60Glass.GlassTheme.textSecondary
                elide: Text.ElideRight
            }
        }

        MouseArea {
            id: tileMouse
            anchors.fill: parent
            onClicked: tile.triggered()
        }
    }

    Item {
        id: contentRoot
        anchors.fill: parent
        opacity: 0

        V60Glass.GlassCard {
            id: mainCard
            anchors.centerIn: parent
            width: Math.min(parent.width - 36, 368)
            height: cardCol.implicitHeight + 44
            cardRadius: 30
            fillColor: V60Glass.GlassTheme.darkMode ? Qt.rgba(0.08, 0.10, 0.15, 0.88) : Qt.rgba(0.94, 0.97, 1.0, 0.82)

            // Consume clicks so tapping card doesn't dismiss
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: cardCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 20
                spacing: 14

                V60Glass.GlassPill {
                    Layout.alignment: Qt.AlignHCenter
                    iconName: "⚙"
                    text: "LG V60 · SM8250 · Linux 7.2"
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Power Options")
                    font.pixelSize: 22
                    font.weight: Font.Bold
                    color: V60Glass.GlassTheme.textPrimary
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    rowSpacing: 12
                    columnSpacing: 12

                    PowerTile {
                        title: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Power Off")
                        subtitle: "Apagar dispositivo"
                        iconName: "system-shutdown-symbolic"
                        badgeColor: V60Glass.GlassTheme.accentCoral
                        onTriggered: {
                            closeAnim.closeToBlack = true
                            closeAnim.execute(root.haltRequested)
                        }
                    }

                    PowerTile {
                        title: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Restart")
                        subtitle: "Reinicio normal"
                        iconName: "system-reboot-symbolic"
                        badgeColor: V60Glass.GlassTheme.accentCyan
                        onTriggered: {
                            closeAnim.closeToBlack = true
                            closeAnim.execute(root.rebootRequested)
                        }
                    }

                    PowerTile {
                        title: "Restart Shell"
                        subtitle: "plasmashell 6.7"
                        iconName: "view-refresh-symbolic"
                        badgeColor: V60Glass.GlassTheme.accentViolet
                        onTriggered: {
                            closeAnim.execute(function() {
                                MobileShell.ShellUtil.executeCommand("systemctl --user restart plasma-plasmashell")
                            })
                        }
                    }

                    PowerTile {
                        title: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Suspend")
                        subtitle: "Ahorro de energía"
                        iconName: "system-suspend-symbolic"
                        badgeColor: V60Glass.GlassTheme.accentOrange
                        onTriggered: {
                            closeAnim.closeToBlack = false
                            closeAnim.execute(function() { root.suspendRequested(1) })
                        }
                    }
                }

                // Advanced Boot Options row (literal mockup 07 — real commands!)
                Text {
                    Layout.fillWidth: true
                    text: "ADVANCED BOOT OPTIONS"
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 0.8
                    color: V60Glass.GlassTheme.textSecondary
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Repeater {
                        model: [
                            { label: "Recovery", icon: "tools-wizard-symbolic", cmd: "pkexec reboot recovery" },
                            { label: "Bootloader", icon: "utilities-terminal-symbolic", cmd: "pkexec reboot bootloader" },
                            { label: "Log Out", icon: "system-log-out-symbolic", cmd: "" }
                        ]
                        delegate: V60Glass.GlassCard {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 58
                            strong: true
                            cardRadius: 16
                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 5
                                Kirigami.Icon { width: 15; height: 15; source: modelData.icon; isMask: true; color: V60Glass.GlassTheme.textPrimary }
                                Text { text: modelData.label; font.pixelSize: 11; font.weight: Font.DemiBold; color: V60Glass.GlassTheme.textPrimary }
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    if (modelData.cmd.length > 0) {
                                        closeAnim.closeToBlack = true
                                        closeAnim.execute(function() { MobileShell.ShellUtil.executeCommand(modelData.cmd) })
                                    } else {
                                        closeAnim.closeToBlack = true
                                        closeAnim.execute(root.logoutRequested)
                                    }
                                }
                            }
                        }
                    }
                }

                // Lock Screen Now pill
                V60Glass.GlassCard {
                    Layout.fillWidth: true
                    implicitHeight: 50
                    strong: true
                    cardRadius: 18
                    scale: lockMouse.pressed ? 0.97 : 1.0
                    Behavior on scale { NumberAnimation { duration: 90 } }

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 8

                        Kirigami.Icon {
                            width: 18; height: 18
                            source: "system-lock-screen-symbolic"
                            color: V60Glass.GlassTheme.textPrimary
                            isMask: true
                        }
                        Text {
                            text: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Lock Screen Now")
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: V60Glass.GlassTheme.textPrimary
                        }
                    }

                    MouseArea {
                        id: lockMouse
                        anchors.fill: parent
                        onClicked: closeAnim.execute(root.lockScreenRequested)
                    }
                }
            }
        }

        // Circular Cancel button below card (mockup 07)
        ColumnLayout {
            anchors.top: mainCard.bottom
            anchors.topMargin: 22
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 56; height: 56; radius: 28
                color: V60Glass.GlassTheme.glassFillStrong
                border.width: 1.5
                border.color: V60Glass.GlassTheme.specularBorder
                scale: cancelMouse.pressed ? 0.92 : 1.0
                Behavior on scale { NumberAnimation { duration: 90 } }

                Text {
                    anchors.centerIn: parent
                    text: "✕"
                    font.pixelSize: 20
                    color: V60Glass.GlassTheme.textPrimary
                }

                MouseArea {
                    id: cancelMouse
                    anchors.fill: parent
                    onClicked: closeAnim.execute(root.cancelRequested)
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Cancel")
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: "#FFFFFF"
            }
        }
    }
}
