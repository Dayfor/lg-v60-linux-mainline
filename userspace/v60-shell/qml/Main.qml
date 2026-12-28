import QtQuick
import QtQuick.Window
import "."

Window {
    id: win
    visible: true
    visibility: Shell.fullScreenMode ? Window.FullScreen : Window.AutomaticVisibility
    width: 412
    height: 915
    title: "V60 Shell"
    color: Theme.bg

    // Responsive flag: portrait, landscape & DP-Alt desktop monitor
    readonly property bool isWide: width > height || width >= 700
    property bool drawerOpen: false
    property bool shadeOpen: false
    property bool settingsOpen: false
    property bool widgetsOpen: false

    // 1:1 finger-tracking drag offsets
    property real dragDrawerProgress: 0.0
    property real dragShadeProgress: 0.0
    property bool draggingHome: false

    // Single wallpaper layer behind everything
    Image {
        anchors.fill: parent
        source: Shell.wallpaper
        fillMode: Image.PreserveAspectCrop
        visible: source !== ""
    }

    // Layer 1: Home screen (real SwipeView pages + dock + edit mode)
    HomeScreen {
        id: home
        anchors.fill: parent
        isWide: win.isWide
        visible: !Shell.locked
        scale: win.drawerOpen ? 0.94 : 1.0
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        onOpenDrawer: win.drawerOpen = true
        onOpenShade: win.shadeOpen = true
        onOpenSettings: win.settingsOpen = true
        onOpenWidgets: win.widgetsOpen = true
    }

    // Real 1:1 vertical drag handler (pull down -> QuickShade, pull up -> AppDrawer)
    DragHandler {
        id: verticalDrag
        target: null
        enabled: !Shell.locked && !win.drawerOpen && !win.shadeOpen && !win.settingsOpen && !win.widgetsOpen && !home.editMode
        xAxis.enabled: false
        yAxis.enabled: true
        onActiveChanged: {
            if (active) {
                win.draggingHome = true
            } else {
                win.draggingHome = false
                if (win.dragShadeProgress > 0.22) win.shadeOpen = true
                else if (win.dragDrawerProgress > 0.22) win.drawerOpen = true
                win.dragShadeProgress = 0.0
                win.dragDrawerProgress = 0.0
            }
        }
        onTranslationChanged: {
            var dy = translation.y
            if (dy > 0) {
                win.dragShadeProgress = Math.max(0, Math.min(1, dy / 260.0))
                win.dragDrawerProgress = 0
            } else {
                win.dragDrawerProgress = Math.max(0, Math.min(1, -dy / 260.0))
                win.dragShadeProgress = 0
            }
        }
    }

    // Layer 2: App drawer (1:1 finger tracking + smooth slide)
    AppDrawer {
        anchors.left: parent.left
        anchors.right: parent.right
        height: parent.height
        readonly property real prog: win.draggingHome ? win.dragDrawerProgress : (win.drawerOpen ? 1.0 : 0.0)
        y: (1.0 - prog) * parent.height
        opacity: Math.max(0, Math.min(1, prog * 1.4))
        visible: !Shell.locked && prog > 0.005
        isWide: win.isWide
        Behavior on y { enabled: !win.draggingHome; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on opacity { enabled: !win.draggingHome; NumberAnimation { duration: 180 } }
        onCloseRequested: win.drawerOpen = false
    }

    // Layer 2b: Built-in GSI Settings
    SettingsView {
        anchors.left: parent.left
        anchors.right: parent.right
        height: parent.height
        y: (win.settingsOpen && !Shell.locked) ? 0 : 48
        opacity: (win.settingsOpen && !Shell.locked) ? 1.0 : 0.0
        visible: opacity > 0.01
        isWide: win.isWide
        Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 180 } }
        onCloseRequested: win.settingsOpen = false
    }

    // Layer 2c: Clean V60 Widgets Sheet
    WidgetsSheet {
        anchors.fill: parent
        isWide: win.isWide
        visible: win.widgetsOpen && !Shell.locked
        onCloseRequested: win.widgetsOpen = false
    }

    // Layer 3: Quick settings shade (1:1 finger tracking + smooth slide)
    QuickShade {
        anchors.left: parent.left
        anchors.right: parent.right
        height: parent.height
        readonly property real prog: win.draggingHome ? win.dragShadeProgress : (win.shadeOpen ? 1.0 : 0.0)
        y: (1.0 - prog) * -parent.height * 0.45
        opacity: Math.max(0, Math.min(1, prog * 1.5))
        visible: !Shell.locked && prog > 0.005
        isWide: win.isWide
        Behavior on y { enabled: !win.draggingHome; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on opacity { enabled: !win.draggingHome; NumberAnimation { duration: 180 } }
        onCloseRequested: win.shadeOpen = false
        onOpenSettings: win.settingsOpen = true
    }

    // Layer 4: Lock screen
    LockScreen {
        anchors.fill: parent
        isWide: win.isWide
        visible: Shell.locked
        onUnlockRequested: Shell.locked = false
    }

    // Persistent top SystemBar (single source — zero duplicates!)
    SystemBar {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        onPullRequested: if (!Shell.locked) win.shadeOpen = !win.shadeOpen
    }

    // Persistent bottom NavBar
    NavBar {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        visible: !Shell.locked
        onBackPressed: {
            if (win.shadeOpen) win.shadeOpen = false
            else if (win.widgetsOpen) win.widgetsOpen = false
            else if (win.settingsOpen) win.settingsOpen = false
            else if (win.drawerOpen) win.drawerOpen = false
            else if (home.editMode) home.editMode = false
        }
        onHomePressed: {
            win.shadeOpen = false
            win.widgetsOpen = false
            win.settingsOpen = false
            win.drawerOpen = false
            home.editMode = false
        }
        onLockPressed: {
            win.shadeOpen = false
            win.widgetsOpen = false
            win.settingsOpen = false
            win.drawerOpen = false
            home.editMode = false
            Shell.locked = true
        }
    }
}
