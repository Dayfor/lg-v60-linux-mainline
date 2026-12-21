/*
 *  SPDX-FileCopyrightText: 2012 Marco Martin <mart@kde.org>
 *
 *  SPDX-License-Identifier: GPL-2.0-or-later
 */

import QtQuick 2.15
import QtQuick.Window 2.15
import QtQuick.Layouts 1.1
import QtQml 2.15

import org.kde.plasma.core as PlasmaCore
import org.kde.ksvg 1.0 as KSvg
import org.kde.taskmanager 0.1 as TaskManager
import org.kde.kwindowsystem 1.0
import org.kde.kirigami as Kirigami
import org.kde.plasma.shell.panel 0.1 as Panel
import org.kde.plasma.private.mobileshell.state as MobileShellState
import org.kde.plasma.private.mobileshell.shellsettingsplugin as ShellSettings

import org.kde.plasma.plasmoid 2.0

Item {
    id: root

    // NOTE: Plasma Mobile specific:
    Connections {
        target: root

        function onContainmentChanged() {
            // HACK: add PanelView into the containment so that it can be used
            if (containment.panel !== undefined) {
                containment.panel = panel;
            }
        }
    }

    // NOTE: Below is taken straight out of Plasma Desktop so that we can
    //       support desktop panels properly, try to keep it in sync:
    //       plasma-desktop/desktoppackage/contents/views/Panel.qml

    property Item containment

    property bool floatingPrefix: floatingPanelSvg.usedPrefix === "floating"
    readonly property bool verticalPanel: containment?.plasmoid?.formFactor === PlasmaCore.Types.Vertical

    readonly property real spacingAtMinSize: Math.round(Math.max(1, (verticalPanel ? root.width : root.height) - Kirigami.Units.iconSizes.smallMedium)/2)
    KSvg.FrameSvgItem {
        id: thickPanelSvg
        visible: false
        prefix: 'thick'
        imagePath: "widgets/panel-background"
    }
    KSvg.FrameSvgItem {
        id: floatingPanelSvg
        visible: false
        prefix: ['floating', '']
        imagePath: "widgets/panel-background"
    }

    readonly property bool leftEdge: containment?.plasmoid?.location === PlasmaCore.Types.LeftEdge
    readonly property bool rightEdge: containment?.plasmoid?.location === PlasmaCore.Types.RightEdge
    readonly property bool bottomEdge: containment?.plasmoid?.location === PlasmaCore.Types.BottomEdge

    readonly property bool isNavPanel: root.bottomEdge || root.rightEdge || root.leftEdge
    readonly property bool navAutoHideActive: ShellSettings.Settings.autoHidePanelsEnabled
    readonly property bool navShouldReserveSpace: isNavPanel && (!navAutoHideActive || MobileShellState.ShellDBusClient.panelState !== "hidden")
    property bool _syncingNavVis: false
    property bool androidFixedBar: false
    property bool _syncingNavEdge: false

    function applyAndroidNavConfig(p) {
        if (!p || typeof p.android_fixed_bar === "undefined") {
            return;
        }
        const want = Boolean(p.android_fixed_bar);
        if (root.androidFixedBar !== want) {
            root.androidFixedBar = want;
        }
        navEdgeTimer.restart();
    }

    function fetchAndroidNavConfig() {
        if (!root.isNavPanel) {
            return;
        }
        var xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18923/panel-layout", true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    root.applyAndroidNavConfig(JSON.parse(xhr.responseText));
                } catch (e) {}
            }
        };
        xhr.send();
    }

    function watchAndroidNavConfig() {
        if (!root.isNavPanel) {
            return;
        }
        var xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18923/panel-watch", true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (typeof navWatchRestartTimer === "undefined" || !navWatchRestartTimer) {
                    return;
                }
                if (xhr.status === 200) {
                    try {
                        var obj = JSON.parse(xhr.responseText);
                        if (obj && obj.panel && typeof root !== "undefined" && root) {
                            root.applyAndroidNavConfig(obj.panel);
                        }
                    } catch (e) {}
                    navWatchRestartTimer.interval = 80;
                } else {
                    navWatchRestartTimer.interval = 3000;
                }
                navWatchRestartTimer.restart();
            }
        };
        xhr.send();
    }

    function syncAndroidNavEdge() {
        if (!panel || !containment || !root.isNavPanel || root._syncingNavEdge) {
            return;
        }
        var geom = panel.screenGeometry;
        if (!geom || geom.width <= 0 || geom.height <= 0) {
            return;
        }
        var targetLoc = PlasmaCore.Types.BottomEdge;
        if (root.androidFixedBar && geom.width > geom.height) {
            // En horizontal, mantener la barra en el borde físico inferior del móvil (igual que Android)
            if (Screen.orientation === Qt.InvertedLandscapeOrientation) {
                targetLoc = PlasmaCore.Types.LeftEdge;
            } else {
                targetLoc = PlasmaCore.Types.RightEdge;
            }
        }
        if (panel.location !== targetLoc) {
            root._syncingNavEdge = true;
            panel.location = targetLoc;
            root._syncingNavEdge = false;
            navRemapTimer.restart();
        }
    }

    Timer {
        id: navEdgeTimer
        interval: 60
        repeat: false
        onTriggered: root.syncAndroidNavEdge()
    }

    Timer {
        id: navWatchRestartTimer
        interval: 150
        repeat: false
        onTriggered: root.watchAndroidNavConfig()
    }

    Connections {
        target: Screen
        function onOrientationChanged() {
            if (root.isNavPanel) {
                navEdgeTimer.restart();
            }
        }
    }

    onIsNavPanelChanged: {
        if (root.isNavPanel) {
            fetchAndroidNavConfig();
            watchAndroidNavConfig();
            navEdgeTimer.restart();
        }
    }

    Component.onCompleted: {
        if (root.isNavPanel) {
            fetchAndroidNavConfig();
            watchAndroidNavConfig();
            navEdgeTimer.restart();
        }
    }

    function syncNavVisibilityMode() {
        if (!panel || !isNavPanel || _syncingNavVis || !navAutoHideActive) {
            return;
        }
        const targetMode = navShouldReserveSpace ? Panel.Global.NormalPanel : 3;
        if (panel.visibilityMode !== targetMode) {
            _syncingNavVis = true;
            panel.visibilityMode = targetMode;
            _syncingNavVis = false;
        }
    }

    onNavAutoHideActiveChanged: {
        if (isNavPanel) {
            if (!navAutoHideActive) {
                navHideTimer.stop();
                if (panel && panel.visibilityMode !== Panel.Global.NormalPanel) {
                    _syncingNavVis = true;
                    panel.visibilityMode = Panel.Global.NormalPanel;
                    _syncingNavVis = false;
                }
            } else {
                navVisTimer.restart();
            }
        }
    }

    onNavShouldReserveSpaceChanged: {
        if (!navAutoHideActive) {
            return;
        }
        if (navShouldReserveSpace) {
            navHideTimer.stop();
            navVisTimer.restart();
        } else {
            navHideTimer.restart();
        }
    }

    // Al mover PanelView (rotación, cambio de escala o desbloqueo) en KWin Wayland, QtWayland puede conservar
    // una región de entrada desfasada; re-mapear el panel tras 220 ms en dos pasos restaura los toques.
    Timer {
        id: navReappearTimer
        interval: 24
        repeat: false
        onTriggered: {
            if (panel && typeof panel.visible !== "undefined") {
                panel.visible = true;
            }
        }
    }

    Timer {
        id: navRemapTimer
        interval: 220
        repeat: false
        onTriggered: {
            if (panel && root.isNavPanel && typeof panel.visible !== "undefined") {
                navReappearTimer.stop();
                panel.visible = false;
                navReappearTimer.start();
            }
        }
    }

    Timer {
        id: navVisTimer
        interval: 180
        repeat: false
        onTriggered: root.syncNavVisibilityMode()
    }

    Timer {
        id: navHideTimer
        interval: 160
        repeat: false
        onTriggered: root.syncNavVisibilityMode()
    }

    Connections {
        target: MobileShellState.LockscreenDBusClient
        function onLockscreenUnlocked() {
            if (root.isNavPanel) {
                navRemapTimer.restart();
            }
        }
    }

    Connections {
        target: panel
        function onVisibilityModeChanged() {
            if (!root.isNavPanel || root._syncingNavVis || !root.navAutoHideActive) {
                return;
            }
            if (root.navShouldReserveSpace && panel.visibilityMode !== Panel.Global.NormalPanel) {
                navVisTimer.restart();
            } else if (!root.navShouldReserveSpace && panel.visibilityMode !== 3 && !navHideTimer.running) {
                navHideTimer.restart();
            }
        }
        function onLocationChanged() {
            if (root.isNavPanel) {
                navRemapTimer.restart();
                if (root.navAutoHideActive) {
                    navVisTimer.restart();
                }
            }
        }
        function onScreenGeometryChanged() {
            if (root.isNavPanel) {
                navEdgeTimer.restart();
                navRemapTimer.restart();
            }
        }
        function onWidthChanged() {
            if (root.isNavPanel) {
                navRemapTimer.restart();
            }
        }
        function onHeightChanged() {
            if (root.isNavPanel) {
                navRemapTimer.restart();
            }
        }
    }

    readonly property int bottomFloatingPadding: Math.round(fixedBottomFloatingPadding * floatingness)
    readonly property int leftFloatingPadding: Math.round(fixedLeftFloatingPadding * floatingness)
    readonly property int rightFloatingPadding: Math.round(fixedRightFloatingPadding * floatingness)
    readonly property int topFloatingPadding: Math.round(fixedTopFloatingPadding * floatingness)


    // NOTE: Many of the properties in this file are accessed directly in C++ PanelView!
    // If you change these, make sure to also correct the related code in panelview.cpp.
    readonly property int fixedBottomFloatingPadding: floating && (floatingPrefix ? floatingPanelSvg.fixedMargins.bottom : 8)
    readonly property int fixedLeftFloatingPadding: floating && (floatingPrefix ? floatingPanelSvg.fixedMargins.left   : 8)
    readonly property int fixedRightFloatingPadding: floating && (floatingPrefix ? floatingPanelSvg.fixedMargins.right  : 8)
    readonly property int fixedTopFloatingPadding: floating && (floatingPrefix ? floatingPanelSvg.fixedMargins.top    : 8)

    readonly property int topPadding: Math.round(Math.min(thickPanelSvg.fixedMargins.top + Kirigami.Units.smallSpacing, spacingAtMinSize));
    readonly property int bottomPadding: Math.round(Math.min(thickPanelSvg.fixedMargins.bottom + Kirigami.Units.smallSpacing, spacingAtMinSize));
    readonly property int leftPadding: Math.round(Math.min(thickPanelSvg.fixedMargins.left + Kirigami.Units.smallSpacing, spacingAtMinSize));
    readonly property int rightPadding: Math.round(Math.min(thickPanelSvg.fixedMargins.right + Kirigami.Units.smallSpacing, spacingAtMinSize));

    readonly property int minPanelHeight: translucentItem.minimumDrawingHeight
    readonly property int minPanelWidth: translucentItem.minimumDrawingWidth

    // This value is read from panelview.cpp which needs it to decide which border should be enabled
    property real topShadowMargin: -floatingTranslucentItem.y
    property real leftShadowMargin: -floatingTranslucentItem.x
    property real rightShadowMargin: -(width - floatingTranslucentItem.width - floatingTranslucentItem.x)
    property real bottomShadowMargin: -(height - floatingTranslucentItem.height - floatingTranslucentItem.y)

    property var panelMask: floatingness === 0 ? (panelOpacity === 1 ? opaqueItem.mask : translucentItem.mask) : (panelOpacity === 1 ? floatingOpaqueItem.mask : floatingTranslucentItem.mask)

    // The point is read from panelview.cpp and is used as an offset for the mask
    readonly property point floatingTranslucentItemOffset: Qt.point(floatingTranslucentItem.x, floatingTranslucentItem.y)

    TaskManager.VirtualDesktopInfo {
        id: virtualDesktopInfo
    }

    TaskManager.ActivityInfo {
        id: activityInfo
    }

    // We need to have a little gap between the raw visibleWindowsModel count
    // and actually determining if a window is touching.
    // This is because certain dialog windows start off with a position of (screenwidth/2, screenheight/2)
    // and they register as "touching" in the split-second before KWin can place them correctly.
    // This avoids the panel flashing if it is auto-hide etc and such a window is shown.
    // Examples of such windows: properties of a file on desktop, or portal "open with" dialog
    property bool touchingWindow: false
    property bool touchingWindowDirect: visibleWindowsModel.count > 0
    property bool showingDesktop: KWindowSystem.showingDesktop
    Timer {
        id: touchingWindowDebounceTimer
        interval: 10  // ms, I find that this value is enough while not causing unresponsiveness while dragging windows close
        onTriggered: root.touchingWindow = !KWindowSystem.showingDesktop && root.touchingWindowDirect
    }
    onTouchingWindowDirectChanged: touchingWindowDebounceTimer.start()
    onShowingDesktopChanged: touchingWindowDebounceTimer.start()

    TaskManager.TasksModel {
        id: visibleWindowsModel
        filterByVirtualDesktop: true
        filterByActivity: true
        filterByScreen: false
        filterByRegion: TaskManager.RegionFilterMode.Intersect
        filterHidden: true
        filterMinimized: true

        screenGeometry: panel.screenGeometry
        virtualDesktop: virtualDesktopInfo.currentDesktop
        activity: activityInfo.currentActivity

        groupMode: TaskManager.TasksModel.GroupDisabled

        Binding on regionGeometry {
            delayed: true
            value: panel.width, panel.height, panel.x, panel.y, panel.dogdeGeometryByDistance(panel.visibilityMode === Panel.Global.DodgeWindows ? -1 : 1) // +1 is for overlap detection, -1 is for snapping to panel
        }
    }

    Connections {
        target: root.containment?.plasmoid ?? null
        function onActivated() {
            if (root.containment.plasmoid.status === PlasmaCore.Types.AcceptingInputStatus) {
                root.containment.plasmoid.status = PlasmaCore.Types.PassiveStatus;
            } else {
                root.containment.plasmoid.status = PlasmaCore.Types.AcceptingInputStatus;
            }
        }
    }

    // Floatingness is a value in [0, 1] that's multiplied to the floating margin; 0: not floating, 1: floating, between 0 and 1: animation between the two states
    readonly property int floatingnessAnimationDuration: Kirigami.Units.longDuration
    property double floatingnessTarget: 0.0 // The animation is handled in panelview.cpp for efficiency
    property double floatingness: 0.0

    // PanelOpacity is a value in [0, 1] that's used as the opacity of the opaque elements over the transparent ones; values between 0 and 1 are used for animations
    property double panelOpacity
    Behavior on panelOpacity {
        NumberAnimation {
            duration: Kirigami.Units.longDuration
            easing.type: Easing.OutCubic
        }
    }

    KSvg.FrameSvgItem {
        id: translucentItem
        visible: floatingness === 0 && panelOpacity !== 1
        enabledBorders: panel.enabledBorders
        anchors.fill: floatingTranslucentItem
        imagePath: containment?.plasmoid?.backgroundHints === PlasmaCore.Types.NoBackground ? "" : "widgets/panel-background"
    }
    KSvg.FrameSvgItem {
        id: floatingTranslucentItem
        visible: floatingness !== 0 && panelOpacity !== 1
        x: root.rightEdge ? fixedLeftFloatingPadding + fixedRightFloatingPadding * (1 - floatingness) : leftFloatingPadding
        y: root.bottomEdge ? fixedTopFloatingPadding + fixedBottomFloatingPadding * (1 - floatingness) : topFloatingPadding
        width: verticalPanel ? panel.thickness : parent.width - leftFloatingPadding - rightFloatingPadding
        height: verticalPanel ? parent.height - topFloatingPadding - bottomFloatingPadding : panel.thickness

        imagePath: containment?.plasmoid?.backgroundHints === PlasmaCore.Types.NoBackground ? "" : "widgets/panel-background"
    }
    KSvg.FrameSvgItem {
        id: floatingOpaqueItem
        visible: floatingness !== 0 && panelOpacity !== 0
        opacity: panelOpacity
        anchors.fill: floatingTranslucentItem
        imagePath: containment?.plasmoid?.backgroundHints === PlasmaCore.Types.NoBackground ? "" : "solid/widgets/panel-background"
    }
    KSvg.FrameSvgItem {
        id: opaqueItem
        visible: panelOpacity !== 0 && floatingness === 0
        opacity: panelOpacity
        enabledBorders: panel.enabledBorders
        anchors.fill: floatingTranslucentItem
        imagePath: containment?.plasmoid?.backgroundHints === PlasmaCore.Types.NoBackground ? "" : "solid/widgets/panel-background"
    }

    Keys.onEscapePressed: {
        root.parent.focus = false
    }

    property bool isOpaque: panel.opacityMode === Panel.Global.Opaque
    property bool isTransparent: panel.opacityMode === Panel.Global.Translucent
    property bool isAdaptive: panel.opacityMode === Panel.Global.Adaptive
    property bool floating: panel.floating
    property bool hasCompositing: KWindowSystem.isPlatformX11 ? KX11Extras.compositingActive : true
    readonly property bool screenCovered: touchingWindow && panel.visibilityMode == Panel.Global.NormalPanel
    property var stateTriggers: [floating, screenCovered, isOpaque, isAdaptive, isTransparent, hasCompositing, containment]
    onStateTriggersChanged: {
        let opaqueApplets = false
        let floatingApplets = false
        if ((!floating || screenCovered) && (isOpaque || (screenCovered && isAdaptive))) {
            panelOpacity = 1
            opaqueApplets = true
            floatingnessTarget = 0
        } else if ((!floating || screenCovered) && (isTransparent || (!screenCovered && isAdaptive))) {
            panelOpacity = 0
            floatingnessTarget = 0
        } else if ((floating && !screenCovered) && (isTransparent || isAdaptive)) {
            panelOpacity = 0
            floatingnessTarget = 1
            floatingApplets = true
        } else if (floating && !screenCovered && isOpaque) {
            panelOpacity = 1
            opaqueApplets = true
            floatingnessTarget = 1
            floatingApplets = true
        }
        if (!KWindowSystem.isPlatformWayland && !KX11Extras.compositingActive) {
            opaqueApplets = false
            panelOpacity = 0
        }
        // Not using panelOpacity to check as it has a NumberAnimation, and it will thus
        // be still read as the initial value here, before the animation starts.
        if (containment) {
            if (opaqueApplets) {
                containment.plasmoid.containmentDisplayHints |= PlasmaCore.Types.ContainmentPrefersOpaqueBackground
            } else {
                containment.plasmoid.containmentDisplayHints &= ~PlasmaCore.Types.ContainmentPrefersOpaqueBackground
            }
            if (floatingApplets) {
                containment.plasmoid.containmentDisplayHints |= PlasmaCore.Types.ContainmentPrefersFloatingApplets
            } else {
                containment.plasmoid.containmentDisplayHints &= ~PlasmaCore.Types.ContainmentPrefersFloatingApplets
            }
        }
    }

    function adjustPrefix() {
        if (!containment) {
            return "";
        }
        var pre;
        switch (containment.plasmoid.location) {
        case PlasmaCore.Types.LeftEdge:
            pre = "west";
            break;
        case PlasmaCore.Types.TopEdge:
            pre = "north";
            break;
        case PlasmaCore.Types.RightEdge:
            pre = "east";
            break;
        case PlasmaCore.Types.BottomEdge:
            pre = "south";
            break;
        default:
            pre = "";
            break;
        }
        translucentItem.prefix = opaqueItem.prefix = floatingTranslucentItem.prefix = floatingOpaqueItem.prefix = [pre, ""];
    }

    onContainmentChanged: {
        if (!containment) {
            return;
        }
        containment.parent = containmentParent;
        containment.visible = true;
        containment.anchors.fill = containmentParent;
        containment.plasmoid.locationChanged.connect(adjustPrefix);
        adjustPrefix();
    }

    Binding {
        target: panel
        property: "length"
        when: containment
        value: {
            if (!containment) {
                return;
            }
            if (verticalPanel) {
                return containment.Layout.preferredHeight
            } else {
                return containment.Layout.preferredWidth
            }
        }
        restoreMode: Binding.RestoreBinding
    }

    Binding {
        target: panel
        property: "backgroundHints"
        when: containment
        value: {
            if (!containment) {
                return;
            }

            return containment.plasmoid.backgroundHints;
        }
        restoreMode: Binding.RestoreBinding
    }

    KSvg.FrameSvgItem {

        Accessible.name: i18n("Panel Focus Indicator")

        x: root.verticalPanel || !panel.activeFocusItem
            ? translucentItem.x
            : Math.max(panel.activeFocusItem.Kirigami.ScenePosition.x, panel.activeFocusItem.Kirigami.ScenePosition.x)
        y: root.verticalPanel && panel.activeFocusItem
            ? Math.max(panel.activeFocusItem.Kirigami.ScenePosition.y, panel.activeFocusItem.Kirigami.ScenePosition.y)
            : translucentItem.y

        width: panel.activeFocusItem
            ? (root.verticalPanel ? translucentItem.width : Math.min(panel.activeFocusItem.width, panel.activeFocusItem.width))
            : 0
        height: panel.activeFocusItem
            ? (root.verticalPanel ?  Math.min(panel.activeFocusItem.height, panel.activeFocusItem.height) : translucentItem.height)
            : 0

        visible: panel.active && panel.activeFocusItem

        imagePath: "widgets/tabbar"
        prefix: {
            if (!root.containment) {
                return "";
            }
            var prefix = ""
            switch (root.containment.plasmoid.location) {
                case PlasmaCore.Types.LeftEdge:
                    prefix = "west-active-tab";
                    break;
                case PlasmaCore.Types.TopEdge:
                    prefix = "north-active-tab";
                    break;
                case PlasmaCore.Types.RightEdge:
                    prefix = "east-active-tab";
                    break;
                default:
                    prefix = "south-active-tab";
            }
            if (!hasElementPrefix(prefix)) {
                prefix = "active-tab";
            }
            return prefix;
        }
    }
    Item {
        id: containmentParent
        anchors.centerIn: isOpaque ? floatingOpaqueItem : floatingTranslucentItem
        width: root.verticalPanel ? panel.thickness : root.width - fixedLeftFloatingPadding - fixedRightFloatingPadding
        height: root.verticalPanel ? root.height - fixedBottomFloatingPadding - fixedTopFloatingPadding : panel.thickness
    }
}
