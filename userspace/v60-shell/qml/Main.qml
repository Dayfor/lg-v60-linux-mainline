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
    property bool volumeOpen: false
    property bool powerOpen: false
    property bool recentsOpen: false
    property bool aodActive: false

    // 1:1 finger-tracking drag offsets
    property real dragDrawerProgress: 0.0
    property real dragShadeProgress: 0.0
    property bool draggingHome: false

    // Floating ghost icon for real AppDrawer -> HomeScreen drag & drop
    property var ghostApp: null
    property real ghostX: 0
    property real ghostY: 0

    // Toast notification feedback
    property string toastText: ""
    property bool toastVisible: false
    function showToast(msg) {
        win.toastText = msg
        win.toastVisible = true
        toastTimer.restart()
    }
    Timer {
        id: toastTimer
        interval: 1800
        onTriggered: win.toastVisible = false
    }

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
        onOpenDrawer: { home.cancelDrag(); win.drawerOpen = true }
        onOpenShade: { home.cancelDrag(); win.shadeOpen = true }
        onOpenSettings: { home.cancelDrag(); win.settingsOpen = true }
        onOpenWidgets: { home.cancelDrag(); win.widgetsOpen = true }
        onToastRequested: (msg) => win.showToast(msg)
    }

    // Real 1:1 vertical drag handler (pull down -> QuickShade, pull up -> AppDrawer)
    DragHandler {
        id: verticalDrag
        target: null
        enabled: !Shell.locked && !win.drawerOpen && !win.shadeOpen && !win.settingsOpen && !win.widgetsOpen && !win.volumeOpen && !win.powerOpen && !win.recentsOpen && !home.editMode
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

    // Layer 2: App drawer (1:1 finger tracking + real drag-to-HomeScreen!)
    AppDrawer {
        anchors.left: parent.left
        anchors.right: parent.right
        height: parent.height
        readonly property real prog: win.draggingHome ? win.dragDrawerProgress : (win.drawerOpen ? 1.0 : 0.0)
        y: (1.0 - prog) * parent.height
        opacity: win.ghostApp !== null ? 0.12 : Math.max(0, Math.min(1, prog * 1.4))
        visible: !Shell.locked && prog > 0.005
        isWide: win.isWide
        Behavior on y { enabled: !win.draggingHome; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on opacity { enabled: !win.draggingHome; NumberAnimation { duration: 150 } }
        onCloseRequested: win.drawerOpen = false
        onAppPickedForHome: (appData, gx, gy) => {
            win.ghostApp = appData
            win.ghostX = gx
            win.ghostY = gy
        }
        onAppDragMoved: (gx, gy) => {
            win.ghostX = gx
            win.ghostY = gy
        }
        onAppDragReleased: (appData, gx, gy) => {
            win.ghostApp = null
            if (appData !== null) {
                home.dropExternalApp(appData, gx, gy)
                win.drawerOpen = false
            }
        }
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
        onOpenVolumePanel: { win.settingsOpen = false; win.volumeOpen = true }
        onToastRequested: (msg) => win.showToast(msg)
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
        onOpenPowerMenu: win.powerOpen = true
        onOpenVolumePanel: win.volumeOpen = true
    }

    // Layer 3b: Floating frosted Volume Panel (06_panel_volumen_flotante)
    VolumePanel {
        anchors.fill: parent
        isWide: win.isWide
        opacity: (win.volumeOpen && !Shell.locked) ? 1.0 : 0.0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        onCloseRequested: win.volumeOpen = false
        onToastRequested: (msg) => win.showToast(msg)
    }

    // Layer 3c: Centered frosted Power Options menu (07_menu_apagado_power)
    PowerMenu {
        anchors.fill: parent
        isWide: win.isWide
        opacity: (win.powerOpen && !Shell.locked) ? 1.0 : 0.0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        onCloseRequested: win.powerOpen = false
        onToastRequested: (msg) => win.showToast(msg)
    }

    // Layer 3d: Multitasking Task Switcher (08_multitarea_task_switcher)
    TaskSwitcher {
        anchors.fill: parent
        isWide: win.isWide
        opacity: (win.recentsOpen && !Shell.locked) ? 1.0 : 0.0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        onCloseRequested: win.recentsOpen = false
        onToastRequested: (msg) => win.showToast(msg)
    }

    // Layer 4: Lock screen
    LockScreen {
        anchors.fill: parent
        isWide: win.isWide
        visible: Shell.locked && !win.aodActive
        onUnlockRequested: { win.aodActive = false; Shell.locked = false }
        onAodRequested: win.aodActive = true
    }

    // Layer 4b: Always-On Display & Charging (10_aod_y_carga)
    AodScreen {
        anchors.fill: parent
        visible: Shell.locked && win.aodActive
        onDismissRequested: win.aodActive = false
    }

    // Persistent top SystemBar (single source — zero duplicates!)
    SystemBar {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        visible: !(Shell.locked && win.aodActive)
        onPullRequested: if (!Shell.locked) win.shadeOpen = !win.shadeOpen
    }

    // Persistent bottom NavBar
    NavBar {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        visible: !Shell.locked
        onBackPressed: {
            if (win.powerOpen) win.powerOpen = false
            else if (win.volumeOpen) win.volumeOpen = false
            else if (win.recentsOpen) win.recentsOpen = false
            else if (win.shadeOpen) win.shadeOpen = false
            else if (win.widgetsOpen) win.widgetsOpen = false
            else if (win.settingsOpen) win.settingsOpen = false
            else if (win.drawerOpen) win.drawerOpen = false
            else if (home.editMode) home.editMode = false
        }
        onHomePressed: {
            win.powerOpen = false
            win.volumeOpen = false
            win.recentsOpen = false
            win.shadeOpen = false
            win.widgetsOpen = false
            win.settingsOpen = false
            win.drawerOpen = false
            home.editMode = false
        }
        onRecentsPressed: {
            win.powerOpen = false
            win.volumeOpen = false
            win.shadeOpen = false
            win.widgetsOpen = false
            win.settingsOpen = false
            win.drawerOpen = false
            home.editMode = false
            win.recentsOpen = !win.recentsOpen
        }
        onLockPressed: {
            win.powerOpen = false
            win.volumeOpen = false
            win.recentsOpen = false
            win.shadeOpen = false
            win.widgetsOpen = false
            win.settingsOpen = false
            win.drawerOpen = false
            home.editMode = false
            win.aodActive = false
            Shell.locked = true
        }
    }

    // Floating ghost icon during AppDrawer -> HomeScreen drag
    Image {
        visible: win.ghostApp !== null
        x: win.ghostX - 30
        y: win.ghostY - 30
        width: 60; height: 60
        fillMode: Image.PreserveAspectFit
        opacity: 0.92
        scale: 1.15
        z: 999
        source: {
            if (!win.ghostApp) return ""
            var ic = win.ghostApp.icon || ""
            if (ic === "") return ""
            return ic.indexOf("/") === 0 ? ("file://" + ic) : ("image://icon/" + ic)
        }
    }

    // Clean toast feedback pill
    Rectangle {
        visible: opacity > 0.01
        opacity: win.toastVisible ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.navHeight + 24
        anchors.horizontalCenter: parent.horizontalCenter
        implicitWidth: toastLbl.implicitWidth + 32
        height: 36; radius: 18
        color: Qt.rgba(0.10, 0.12, 0.16, 0.94)
        border.width: 1; border.color: Theme.accent
        z: 1000
        Text {
            id: toastLbl
            anchors.centerIn: parent
            text: win.toastText
            font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF"
        }
    }
}
