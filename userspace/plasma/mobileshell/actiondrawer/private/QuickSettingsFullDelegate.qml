/*
 * V60Glass QuickSettings tile delegate for LG V60 ThinQ 5G (timelm)
 * Based on org.kde.plasma.private.mobileshell QuickSettingsFullDelegate.qml
 */

import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.v60.glass as V60Glass

import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.private.mobileshell as MobileShell
import org.kde.plasma.private.mobileshell.shellsettingsplugin as ShellSettings
import org.kde.plasma.components 3.0 as PlasmaComponents

QuickSettingsDelegate {
    id: root

    padding: Kirigami.Units.smallSpacing * 2.2
    iconItem: icon

    // Semantic V60 accent palette per QuickSetting tile (mockup 05)
    readonly property color v60Accent: {
        var key = (root.text + " " + root.icon).toLowerCase()
        if (key.indexOf("wi-fi") >= 0 || key.indexOf("wifi") >= 0 || key.indexOf("wlan") >= 0 || key.indexOf("wireless") >= 0)
            return V60Glass.GlassTheme.accentCyan
        if (key.indexOf("bluetooth") >= 0)
            return V60Glass.GlassTheme.accentViolet
        if (key.indexOf("audio") >= 0 || key.indexOf("dac") >= 0 || key.indexOf("flash") >= 0 || key.indexOf("torch") >= 0 || key.indexOf("record") >= 0)
            return V60Glass.GlassTheme.accentCoral
        if (key.indexOf("power") >= 0 || key.indexOf("perf") >= 0 || key.indexOf("battery") >= 0 || key.indexOf("caffeine") >= 0 || key.indexOf("awake") >= 0)
            return V60Glass.GlassTheme.accentOrange
        if (key.indexOf("lte") >= 0 || key.indexOf("mobile") >= 0 || key.indexOf("data") >= 0 || key.indexOf("nfc") >= 0 || key.indexOf("hub") >= 0)
            return V60Glass.GlassTheme.accentGreen
        return V60Glass.GlassTheme.accentBlue
    }

    zoomScale: (ShellSettings.Settings.animationsEnabled && mouseArea.pressed) ? 0.955 : 1

    background: Item {
        Rectangle {
            anchors.fill: parent
            radius: V60Glass.GlassTheme.tileRadius
            border.pixelAligned: false
            border.width: V60Glass.GlassTheme.borderWidth
            border.color: root.enabled
                ? Qt.lighter(root.v60Accent, 1.22)
                : V60Glass.GlassTheme.specularBorder
            color: {
                if (root.enabled) {
                    return mouseArea.pressed ? Qt.darker(root.v60Accent, 1.12) : root.v60Accent
                }
                return mouseArea.pressed
                    ? V60Glass.GlassTheme.glassFillStrong
                    : V60Glass.GlassTheme.glassFill
            }
            Behavior on color { ColorAnimation { duration: 150 } }
        }

        // Subtle top specular highlight (zero per-tile GPU blur overhead)
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: Math.min(parent.height * 0.45, 28)
            radius: V60Glass.GlassTheme.tileRadius
            visible: !root.enabled && !V60Glass.GlassTheme.highContrast
            gradient: Gradient {
                GradientStop { position: 0.0; color: V60Glass.GlassTheme.innerHighlight }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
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
            implicitWidth: Kirigami.Units.iconSizes.smallMedium
            implicitHeight: width
            source: root.icon
            isMask: true
            color: root.enabled ? V60Glass.GlassTheme.textOnAccent : V60Glass.GlassTheme.textPrimary
        }

        ColumnLayout {
            id: column
            spacing: 1
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.left: icon.right
            anchors.leftMargin: Kirigami.Units.smallSpacing * 1.5

            Text {
                Layout.fillWidth: true
                text: root.text
                elide: Text.ElideRight
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 0.80
                font.weight: Font.Bold
                color: root.enabled ? V60Glass.GlassTheme.textOnAccent : V60Glass.GlassTheme.textPrimary
            }

            Text {
                Layout.fillWidth: true
                text: root.status ? root.status : (root.enabled ? i18n("On") : i18n("Off"))
                elide: Text.ElideRight
                opacity: root.enabled ? 0.88 : 0.72
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 0.72
                color: root.enabled ? V60Glass.GlassTheme.textOnAccent : V60Glass.GlassTheme.textSecondary
            }
        }
    }
}
