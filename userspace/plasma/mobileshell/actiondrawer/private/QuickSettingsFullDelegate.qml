/*
 * V60Glass QuickSettings tile delegate (pill style, mockup 05)
 * LG V60 ThinQ 5G (timelm)
 */

import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.v60.glass as V60Glass

import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.private.mobileshell as MobileShell
import org.kde.plasma.private.mobileshell.shellsettingsplugin as ShellSettings

QuickSettingsDelegate {
    id: root

    padding: 0
    leftPadding: 16
    rightPadding: 14
    iconItem: icon

    // Semantic V60 accent palette per QuickSetting tile (mockup 05)
    readonly property color v60Accent: {
        var key = (root.text + " " + root.icon).toLowerCase()
        if (key.indexOf("wi-fi") >= 0 || key.indexOf("wifi") >= 0 || key.indexOf("wlan") >= 0 || key.indexOf("wireless") >= 0)
            return V60Glass.GlassTheme.accentCyan
        if (key.indexOf("bluetooth") >= 0)
            return V60Glass.GlassTheme.accentViolet
        if (key.indexOf("audio") >= 0 || key.indexOf("sonido") >= 0 || key.indexOf("dac") >= 0 || key.indexOf("flash") >= 0 || key.indexOf("linterna") >= 0 || key.indexOf("record") >= 0)
            return V60Glass.GlassTheme.accentCoral
        if (key.indexOf("power") >= 0 || key.indexOf("perf") >= 0 || key.indexOf("bater") >= 0 || key.indexOf("battery") >= 0 || key.indexOf("molestar") >= 0 || key.indexOf("noctur") >= 0)
            return V60Glass.GlassTheme.accentOrange
        if (key.indexOf("lte") >= 0 || key.indexOf("datos") >= 0 || key.indexOf("mobile") >= 0 || key.indexOf("nfc") >= 0 || key.indexOf("hub") >= 0)
            return V60Glass.GlassTheme.accentGreen
        return V60Glass.GlassTheme.accentBlue
    }

    zoomScale: (ShellSettings.Settings.animationsEnabled && mouseArea.pressed) ? 0.96 : 1

    background: Rectangle {
        anchors.fill: parent
        radius: height / 2
        border.pixelAligned: false
        border.width: 1
        border.color: root.enabled
            ? Qt.lighter(root.v60Accent, 1.25)
            : Qt.rgba(1.0, 1.0, 1.0, 0.24)
        color: {
            if (root.enabled) {
                return mouseArea.pressed ? Qt.darker(root.v60Accent, 1.12) : root.v60Accent
            }
            return mouseArea.pressed
                ? Qt.rgba(1.0, 1.0, 1.0, 0.24)
                : Qt.rgba(1.0, 1.0, 1.0, 0.14)
        }
        Behavior on color { ColorAnimation { duration: 150 } }
    }

    MobileShell.HapticsEffect {
        id: haptics
    }

    contentItem: MouseArea {
        id: mouseArea

        onPressed: haptics.buttonVibrate()
        onClicked: root.delegateClick()
        onPressAndHold: {
            haptics.buttonVibrate()
            root.delegatePressAndHold()
        }

        cursorShape: Qt.PointingHandCursor

        Kirigami.Icon {
            id: icon
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            implicitWidth: 22
            implicitHeight: 22
            source: root.icon
            isMask: true
            color: "#FFFFFF"
        }

        ColumnLayout {
            id: column
            spacing: 1
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.left: icon.right
            anchors.leftMargin: 12

            Text {
                Layout.fillWidth: true
                text: root.text
                elide: Text.ElideRight
                font.pixelSize: 13
                font.weight: Font.Bold
                color: "#FFFFFF"
            }

            Text {
                Layout.fillWidth: true
                text: root.status ? root.status : (root.enabled ? i18n("On") : i18n("Off"))
                elide: Text.ElideRight
                font.pixelSize: 11
                color: root.enabled ? Qt.rgba(1, 1, 1, 0.90) : Qt.rgba(1, 1, 1, 0.68)
            }
        }
    }
}
