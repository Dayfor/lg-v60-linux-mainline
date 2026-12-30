/*
 * LG V60 ThinQ — Unified frosted-glass KCMPageContainer.
 * Applies the light frosted palette cleanly to all 41 real Plasma KCMs underneath.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

import org.kde.plasma.settings

Kirigami.Page {
    id: container
    property QtObject kcm
    property Item internalPage

    property bool kcmSupportsInstantApply: false
    property bool kcmNeedsSave: false
    property bool needsGlassCard: false

    signal applyClicked()

    title: internalPage ? internalPage.title : ""

    topPadding: 0
    leftPadding: 0
    rightPadding: 0
    bottomPadding: 0

    // Let the frosted backdrop in PageContainer shine through cleanly;
    // when a KCM (like kcm_bluetooth or its Configure subpage) has no FormCards,
    // render a crisp frosted glass card behind its content so text is readable.
    background: Item {
        Rectangle {
            visible: container.needsGlassCard
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 10
            anchors.bottomMargin: 14
            radius: 24
            color: Qt.rgba(0.94, 0.97, 1.0, 0.86)
            border.width: 1
            border.color: Qt.rgba(1.0, 1.0, 1.0, 0.95)
        }
    }

    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.View
    Kirigami.Theme.backgroundColor: Qt.rgba(0.96, 0.98, 1.0, 0.80)
    Kirigami.Theme.alternateBackgroundColor: Qt.rgba(1.0, 1.0, 1.0, 0.65)
    Kirigami.Theme.textColor: "#0F172A"
    Kirigami.Theme.disabledTextColor: "#64748B"
    Kirigami.Theme.highlightColor: "#2563EB"
    Kirigami.Theme.highlightedTextColor: "#FFFFFF"
    Kirigami.Theme.activeBackgroundColor: Qt.rgba(0.15, 0.39, 0.92, 0.14)
    Kirigami.Theme.activeTextColor: "#1D4ED8"
    Kirigami.Theme.linkColor: "#0284C7"
    Kirigami.Theme.positiveTextColor: "#16A34A"
    Kirigami.Theme.neutralTextColor: "#D97706"
    Kirigami.Theme.negativeTextColor: "#DC2626"

    flickable: internalPage ? internalPage.flickable : null

    function hasFormCardRecursive(item, depth) {
        if (!item || depth > 6) return false
        const name = item.toString()
        if (name.indexOf("FormCard") >= 0) return true
        const list = item.children
        if (list) {
            for (let i = 0; i < list.length; i++) {
                if (hasFormCardRecursive(list[i], depth + 1)) return true
            }
        }
        if (item.contentItem && item.contentItem !== item) {
            if (hasFormCardRecursive(item.contentItem, depth + 1)) return true
        }
        return false
    }

    function hideViewBackgrounds(item, depth) {
        if (!item || depth > 5) return
        const name = item.toString()
        // Hide container/view background properties
        const isContainer = (
            depth === 0 ||
            name.indexOf("ScrollView") >= 0 ||
            name.indexOf("ListView") >= 0 ||
            name.indexOf("GridView") >= 0 ||
            name.indexOf("Flickable") >= 0 ||
            name.indexOf("Page") >= 0 ||
            name.indexOf("Frame") >= 0
        )
        if (isContainer && item.hasOwnProperty("background") && item.background) {
            item.background.visible = false
            item.background.opacity = 0
        }
        // Kill any full-bleed opaque light Rectangle sitting behind a KCM view (e.g. kcm_bluetooth white slab)
        if (name.indexOf("QQuickRectangle") >= 0 && item.hasOwnProperty("color") && internalPage) {
            const c = item.color
            if (c && c.a > 0.85 && c.r > 0.88 && c.g > 0.88 && c.b > 0.88 &&
                item.width >= internalPage.width * 0.7 && item.height >= internalPage.height * 0.5) {
                item.color = "transparent"
                item.border.width = 0
            }
        }
        if (item.hasOwnProperty("view") && item.view) {
            hideViewBackgrounds(item.view, depth + 1)
        }
        if (item.hasOwnProperty("flickable") && item.flickable && item.flickable !== item) {
            hideViewBackgrounds(item.flickable, depth + 1)
        }
        if (item.hasOwnProperty("contentItem") && item.contentItem && item.contentItem !== item) {
            hideViewBackgrounds(item.contentItem, depth + 1)
        }
        const list = item.children
        if (list) {
            for (let i = 0; i < list.length; i++) {
                hideViewBackgrounds(list[i], depth + 1)
            }
        }
    }

    function applyGlassStyling() {
        if (!internalPage) return
        hideViewBackgrounds(internalPage, 0)
        const usesFormCard = hasFormCardRecursive(internalPage, 0)
        container.needsGlassCard = !usesFormCard
        if (container.needsGlassCard) {
            internalPage.anchors.leftMargin = 24
            internalPage.anchors.rightMargin = 24
            internalPage.anchors.topMargin = 18
            internalPage.anchors.bottomMargin = 22
        } else {
            internalPage.anchors.leftMargin = 0
            internalPage.anchors.rightMargin = 0
            internalPage.anchors.topMargin = 0
            internalPage.anchors.bottomMargin = 0
        }
    }

    onInternalPageChanged: {
        if (!internalPage) return
        internalPage.parent = contentItem
        internalPage.anchors.fill = contentItem
        internalPage.Kirigami.Theme.inherit = false
        internalPage.Kirigami.Theme.colorSet = Kirigami.Theme.View
        internalPage.Kirigami.Theme.backgroundColor = Qt.rgba(0.96, 0.98, 1.0, 0.80)
        internalPage.Kirigami.Theme.alternateBackgroundColor = Qt.rgba(1.0, 1.0, 1.0, 0.65)
        internalPage.Kirigami.Theme.textColor = "#0F172A"
        internalPage.Kirigami.Theme.disabledTextColor = "#64748B"
        internalPage.Kirigami.Theme.highlightColor = "#2563EB"
        internalPage.Kirigami.Theme.highlightedTextColor = "#FFFFFF"
        applyGlassStyling()
        glassCheckTimer.restart()
    }
    onActiveFocusChanged: {
        if (activeFocus && internalPage) {
            internalPage.forceActiveFocus();
        }
    }

    Component.onCompleted: {
        if (!internalPage) return
        for (let action of internalPage.actions) {
            actions.push(action);
        }
        applyGlassStyling()
        glassCheckTimer.restart()
    }

    data: [
        Timer {
            id: glassCheckTimer
            interval: 60
            repeat: false
            onTriggered: container.applyGlassStyling()
        },
        Connections {
            target: internalPage
            function onActionsChanged() {
                container.actions.clear();
                for (let action of internalPage.actions) {
                    container.actions.push(action);
                }
            }
        }
    ]

    Component {
        id: buttonToolbarComponent
        Controls.ToolBar {
            visible: !kcm.supportsInstantApply
            position: Controls.ToolBar.Footer
            background: Rectangle {
                color: Qt.rgba(0.94, 0.97, 1.0, 0.88)
                Rectangle {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    height: 1; color: Qt.rgba(1.0, 1.0, 1.0, 0.95)
                }
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                Controls.Button {
                    text: i18nc("kcm button", "Reset")
                    icon.name: "edit-undo"
                    visible: kcm && (kcm.buttons & KCM.ConfigModule.Apply)
                    enabled: kcm && kcm.needsSave
                    onClicked: kcm.load()
                }
                Controls.Button {
                    text: i18nc("kcm button", "Defaults")
                    icon.name: "kt-restore-defaults"
                    visible: kcm && kcm.defaultsIndicatorsVisible && (kcm.buttons & KCM.ConfigModule.Default)
                    enabled: kcm && kcm.needsSave
                    onClicked: kcm.defaults()
                }
                Item {
                    Layout.fillWidth: true
                }
                Controls.Button {
                    text: i18nc("kcm button", "Apply")
                    icon.name: "dialog-ok-apply"
                    highlighted: true
                    visible: kcm && !kcm.supportsInstantApply && (kcm.buttons & KCM.ConfigModule.Apply)
                    enabled: kcm && kcm.needsSave
                    onClicked: kcm.save()
                }
            }
        }
    }

    footer: Loader {
        sourceComponent: kcm && kcm.supportsInstantApply ? undefined : buttonToolbarComponent
    }
}
