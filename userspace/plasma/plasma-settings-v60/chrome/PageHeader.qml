/*
 * LG V60 ThinQ — Borderless transparent PageHeader matching V60PageBase.qml pixel-for-pixel.
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

Item {
    id: root

    property Component titleDelegate
    property list<T.Action> actions
    property bool showBackButton: false
    property var pageStack

    implicitHeight: 60
    Layout.fillWidth: true

    onTitleDelegateChanged: {
        if (!titleDelegate) return
        let item = titleDelegate.createObject(root)
        titleDelegateContainer.contentItem = item
        item.parent = titleDelegateContainer
        if (item.hasOwnProperty("color")) item.color = "#0F2942"
        if (item.hasOwnProperty("font")) {
            item.font.pixelSize = 18
            item.font.weight = Font.Bold
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 10

        Rectangle {
            id: backBtn
            visible: root.showBackButton
            width: 40; height: 40; radius: 20
            color: backArea.pressed ? Qt.rgba(0.86, 0.93, 1.0, 0.94) : Qt.rgba(0.95, 0.98, 1.0, 0.84)
            border.width: 1
            border.color: Qt.rgba(1.0, 1.0, 1.0, 0.95)
            Layout.alignment: Qt.AlignVCenter

            Kirigami.Icon {
                anchors.centerIn: parent
                width: 20; height: 20
                source: LayoutMirroring.enabled ? "go-previous-symbolic-rtl" : "go-previous-symbolic"
                isMask: true
                color: "#0F2942"
            }

            MouseArea {
                id: backArea
                anchors.fill: parent
                onClicked: if (root.pageStack) root.pageStack.pop()
            }
        }

        // Frosted glass pill behind EVERY Plasma KCM title (matches V60PageBase.qml!)
        Rectangle {
            id: titlePill
            visible: titleDelegateContainer.contentItem !== null
            implicitHeight: 40
            implicitWidth: Math.min(titleDelegateContainer.implicitWidth + 24, root.width * 0.42)
            radius: 20
            color: Qt.rgba(0.95, 0.98, 1.0, 0.84)
            border.width: 1
            border.color: Qt.rgba(1.0, 1.0, 1.0, 0.95)
            Layout.alignment: Qt.AlignVCenter
            Layout.maximumWidth: root.width * 0.42
            clip: true

            Control {
                id: titleDelegateContainer
                anchors.centerIn: parent
                padding: 0
                Kirigami.Theme.inherit: false
                Kirigami.Theme.textColor: "#0F2942"
            }
        }

        Item { Layout.fillWidth: true }

        // Frosted glass pill behind KCM header actions (+ Pair Device..., menu, etc.)
        Rectangle {
            id: actionPill
            visible: root.actions && root.actions.length > 0
            readonly property real maxAvailWidth: Math.max(48, root.width - 28 - (backBtn.visible ? 50 : 0) - (titlePill.visible ? (titlePill.width + 10) : 0) - 8)
            implicitHeight: 40
            Layout.preferredWidth: Math.min(Math.max(actionBar.implicitWidth + 12, 44), maxAvailWidth)
            Layout.maximumWidth: maxAvailWidth
            radius: 20
            color: Qt.rgba(0.95, 0.98, 1.0, 0.84)
            border.width: 1
            border.color: Qt.rgba(1.0, 1.0, 1.0, 0.95)
            Layout.alignment: Qt.AlignVCenter
            clip: true

            Kirigami.ActionToolBar {
                id: actionBar
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                alignment: Qt.AlignRight
                overflowIconName: "overflow-menu"
                actions: root.actions
                Kirigami.Theme.inherit: false
                Kirigami.Theme.textColor: "#0F2942"
                Kirigami.Theme.highlightColor: "#2563EB"
            }
        }
    }
}
