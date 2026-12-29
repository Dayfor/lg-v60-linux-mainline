import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import "."

Item {
    id: root
    property bool isWide: false
    property bool editMode: false

    signal openDrawer()
    signal openShade()
    signal openSettings()
    signal openWidgets()
    signal toastRequested(string msg)

    // Clock display (only compact top header when on page 0)
    property string timeStr: Qt.formatTime(new Date(), "HH:mm")
    property string dateStr: new Date().toLocaleDateString(Qt.locale(), "ddd, d MMM")
    Timer {
        interval: 15000; running: true; repeat: true
        onTriggered: {
            var d = new Date()
            root.timeStr = Qt.formatTime(d, "HH:mm")
            root.dateStr = d.toLocaleDateString(Qt.locale(), "ddd, d MMM")
        }
    }

    // Free-grid geometry (5 cols x 6 rows per page, One UI style)
    readonly property int gridCols: 5
    readonly property int gridRows: 6
    readonly property real gridLeft: root.isWide ? Math.max(24, (width - 680) / 2) : 12
    readonly property real gridWidth: width - gridLeft * 2
    readonly property real gridTop: Theme.barHeight + 22
    readonly property real dockHeight: 74
    readonly property real dockBottom: Theme.navHeight + 14
    readonly property real gridBottom: dockBottom + dockHeight + 68 // leaves search bar + dots
    readonly property real gridHeight: Math.max(240, height - gridTop - gridBottom)
    readonly property real cellW: gridWidth / gridCols
    readonly property real cellH: gridHeight / gridRows

    // Global drag state (universal: Home <-> Dock <-> Folder <-> Empty Cell!)
    property bool isDragging: false
    property var dragApp: null       // { name, icon, letter, exec }
    property string dragHomeId: ""   // non-empty if dragged from grid
    property string dragFolderId: "" // non-empty if dragged out of a folder
    property int dragDockSlot: -1    // >=0 if dragged out of dock
    property real dragX: 0
    property real dragY: 0
    property int hoverRow: -1
    property int hoverCol: -1
    property int hoverDockSlot: -1
    property bool dragMovedEnough: false
    property real dragStartX: 0
    property real dragStartY: 0

    // Context menu (appears on press-and-hold, closes immediately when dragging starts!)
    property bool menuOpen: false
    property var menuTarget: null // { name, homeId, folderId, dockSlot, x, y }

    // Folder popup modal (One UI style)
    property string activeFolderId: ""
    property bool folderAddMode: false
    property bool folderColorMode: false
    property bool folderTemporarilyHidden: false
    readonly property var activeFolderObj: {
        if (root.activeFolderId === "") return null
        for (var i = 0; i < Shell.homeItems.length; i++) {
            var it = Shell.homeItems[i]
            if (it.id === root.activeFolderId && it.type === "folder") return it
        }
        return null
    }

    function iconSource(ic) {
        if (!ic || ic === "") return ""
        return ic.indexOf("/") === 0 ? ("file://" + ic) : ("image://icon/" + ic)
    }

    function itemsForPage(pg) {
        var out = []
        for (var i = 0; i < Shell.homeItems.length; i++) {
            if (Shell.homeItems[i].page === pg) out.push(Shell.homeItems[i])
        }
        return out
    }

    function updateHoverTarget(gx, gy) {
        // Check Dock region first
        var dockTopY = root.height - root.dockBottom - root.dockHeight - 10
        if (gy >= dockTopY && gy <= root.height - root.dockBottom + 10 &&
            gx >= root.gridLeft && gx <= root.gridLeft + root.gridWidth) {
            var slot = Math.floor((gx - root.gridLeft) / (root.gridWidth / 5.0))
            root.hoverDockSlot = Math.max(0, Math.min(4, slot))
            root.hoverRow = -1
            root.hoverCol = -1
            return
        }
        root.hoverDockSlot = -1
        if (gx >= root.gridLeft && gx <= root.gridLeft + root.gridWidth &&
            gy >= root.gridTop && gy <= root.gridTop + root.gridHeight) {
            var c = Math.floor((gx - root.gridLeft) / root.cellW)
            var r = Math.floor((gy - root.gridTop) / root.cellH)
            root.hoverCol = Math.max(0, Math.min(root.gridCols - 1, c))
            root.hoverRow = Math.max(0, Math.min(root.gridRows - 1, r))
        } else {
            root.hoverRow = -1
            root.hoverCol = -1
        }
    }

    function startDrag(appObj, homeId, folderId, dockSlot, gx, gy) {
        root.dragApp = appObj
        root.dragHomeId = homeId
        root.dragFolderId = folderId
        root.dragDockSlot = dockSlot
        root.dragX = gx
        root.dragY = gy
        root.dragStartX = gx
        root.dragStartY = gy
        root.dragMovedEnough = false
        root.isDragging = false
        // Open context menu immediately on press-and-hold (just like One UI 00:08)
        root.menuTarget = {
            name: appObj.name,
            homeId: homeId,
            folderId: folderId,
            dockSlot: dockSlot,
            x: Math.max(16, Math.min(root.width - 216, gx - 100)),
            y: Math.max(Theme.barHeight + 12, Math.min(root.height - 160, gy - 110))
        }
        root.menuOpen = true
    }

    function moveDrag(gx, gy) {
        if (!root.dragApp) return
        root.dragX = gx
        root.dragY = gy
        var dist = Math.hypot(gx - root.dragStartX, gy - root.dragStartY)
        if (!root.dragMovedEnough && dist > 10) {
            root.dragMovedEnough = true
            root.isDragging = true
            root.menuOpen = false
            // If dragging out of a folder and outside the card, close folder!
        }
        if (root.isDragging) {
            if (root.dragFolderId !== "" && root.activeFolderId !== "") {
                // Keep folder delegate ALIVE so MouseArea does NOT lose grab (fixes stuck ghost icon!)
                // Only fade the folder card visually while dragging outside it.
                var cy = root.height / 2
                root.folderTemporarilyHidden = (Math.abs(gy - cy) > 150 || Math.abs(gx - root.width / 2) > 150)
            }
            updateHoverTarget(gx, gy)
        }
    }

    function finishDrag() {
        if (!root.dragApp) return
        var appObj = root.dragApp
        var wasDragging = root.isDragging
        var homeId = root.dragHomeId
        var folderId = root.dragFolderId
        var dockSlot = root.dragDockSlot
        var hDock = root.hoverDockSlot
        var hRow = root.hoverRow
        var hCol = root.hoverCol
        var pg = pager.currentIndex

        root.dragApp = null
        root.dragHomeId = ""
        root.dragFolderId = ""
        root.dragDockSlot = -1
        root.isDragging = false
        root.dragMovedEnough = false
        root.hoverRow = -1
        root.hoverCol = -1
        root.hoverDockSlot = -1
        var wasFolderHidden = root.folderTemporarilyHidden
        root.folderTemporarilyHidden = false

        if (!wasDragging) return

        // Close folder now that the drop has completed outside it
        if (folderId !== "" && wasFolderHidden) {
            root.activeFolderId = ""
        }

        // Drop on Dock
        if (hDock >= 0) {
            Shell.dropAppOnDock(appObj.name, hDock, homeId, folderId)
            return
        }
        // Drop on Grid cell (empty cell, swap with app, or merge into folder!)
        if (hRow >= 0 && hCol >= 0) {
            var res
            if (homeId !== "") {
                res = Shell.moveHomeItem(homeId, pg, hRow, hCol)
            } else {
                res = Shell.dropAppOnGrid(appObj.name, pg, hRow, hCol, folderId, dockSlot)
            }
            if (res && res.openedFolderId && res.openedFolderId !== "") {
                root.activeFolderId = res.openedFolderId
            }
        }
    }

    // Called by Main.qml when user drops an app straight from AppDrawer onto HomeScreen
    function dropExternalApp(appData, gx, gy) {
        if (!appData) return
        updateHoverTarget(gx, gy)
        if (root.hoverDockSlot >= 0) {
            Shell.dropAppOnDock(appData.name, root.hoverDockSlot, "", "")
        } else {
            var r = root.hoverRow >= 0 ? root.hoverRow : 2
            var c = root.hoverCol >= 0 ? root.hoverCol : 2
            var res = Shell.dropAppOnGrid(appData.name, pager.currentIndex, r, c, "", -1)
            if (res && res.openedFolderId && res.openedFolderId !== "") {
                root.activeFolderId = res.openedFolderId
            }
        }
        root.hoverRow = -1
        root.hoverCol = -1
        root.hoverDockSlot = -1
        root.toastRequested(appData.name + " añadida al inicio")
    }

    // Scalable Home Screen container (zooms out smoothly in Edit Mode like One UI!)
    Item {
        id: pagesContainer
        anchors.fill: parent
        scale: root.editMode ? 0.78 : 1.0
        y: root.editMode ? -34 : 0
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        function cancelDrag() {
        root.dragApp = null
        root.dragHomeId = ""
        root.dragFolderId = ""
        root.dragDockSlot = -1
        root.isDragging = false
        root.dragMovedEnough = false
        root.hoverRow = -1
        root.hoverCol = -1
        root.hoverDockSlot = -1
        root.folderTemporarilyHidden = false
    }

    // Background tap/long-press -> Edit Mode
        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (root.editMode) root.editMode = false
                root.menuOpen = false
            }
            onPressAndHold: {
                if (!root.isDragging) root.editMode = true
            }
        }

        // Swipeable free-grid pages
        QQC2.SwipeView {
            id: pager
            x: root.gridLeft
            y: root.gridTop
            width: root.gridWidth
            height: root.gridHeight
            interactive: !root.isDragging && root.activeFolderId === "" && !root.menuOpen
            clip: !root.editMode

            Repeater {
                model: Shell.homePages
                delegate: Item {
                    id: pageItem
                    required property int index
                    readonly property int pgIdx: index

                    // Subtle page card border in Edit Mode
                    Rectangle {
                        anchors.fill: parent
                        radius: 26
                        color: root.editMode ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                        border.width: root.editMode ? 1.5 : 0
                        border.color: Qt.rgba(1, 1, 1, 0.35)
                    }

                    // Faint grid dots in Edit Mode
                    Repeater {
                        model: root.editMode ? (root.gridCols * root.gridRows) : 0
                        delegate: Rectangle {
                            required property int index
                            readonly property int rr: Math.floor(index / root.gridCols)
                            readonly property int cc: index % root.gridCols
                            x: cc * root.cellW + root.cellW / 2 - 2
                            y: rr * root.cellH + root.cellH / 2 - 2
                            width: 4; height: 4; radius: 2
                            color: Qt.rgba(1, 1, 1, 0.28)
                        }
                    }

                    // Live drop-target rounded-square outline centered cleanly like One UI
                    Rectangle {
                        visible: root.isDragging && pageItem.pgIdx === pager.currentIndex && root.hoverRow >= 0 && root.hoverCol >= 0
                        x: root.hoverCol * root.cellW + (root.cellW - 64) / 2
                        y: root.hoverRow * root.cellH + (root.cellH - 64) / 2 - 6
                        width: 64
                        height: 64
                        radius: 20
                        color: Qt.rgba(1, 1, 1, 0.14)
                        border.width: 2
                        border.color: Qt.rgba(1, 1, 1, 0.88)
                        Behavior on x { NumberAnimation { duration: 70 } }
                        Behavior on y { NumberAnimation { duration: 70 } }
                    }

                    // Free-positioned items (apps & folders at exact row, col!)
                    Repeater {
                        model: root.itemsForPage(pageItem.pgIdx)
                        delegate: Item {
                            id: gridCell
                            required property var modelData
                            x: modelData.col * root.cellW
                            y: modelData.row * root.cellH
                            width: root.cellW
                            height: root.cellH
                            opacity: (root.isDragging && root.dragHomeId === modelData.id) ? 0.25 : 1.0

                            // --- FOLDER CELL ---
                            Column {
                                visible: modelData.type === "folder"
                                anchors.centerIn: parent
                                width: parent.width - 4
                                spacing: 4

                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 54; height: 54; radius: 18
                                    color: Qt.rgba(0.14, 0.17, 0.22, 0.72)
                                    border.width: (root.isDragging && root.hoverRow === modelData.row && root.hoverCol === modelData.col && pageItem.pgIdx === pager.currentIndex) ? 2.5 : 1
                                    border.color: (root.isDragging && root.hoverRow === modelData.row && root.hoverCol === modelData.col && pageItem.pgIdx === pager.currentIndex) ? "#00D4FF" : Qt.rgba(1, 1, 1, 0.28)
                                    scale: fMa.pressed ? 0.90 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 80 } }

                                    Grid {
                                        anchors.centerIn: parent
                                        columns: 3; rows: 3; spacing: 2
                                        Repeater {
                                            model: Math.min(9, (modelData.appsResolved || []).length)
                                            delegate: Image {
                                                required property int index
                                                width: 13; height: 13
                                                fillMode: Image.PreserveAspectFit
                                                source: root.iconSource(modelData.appsResolved[index].icon)
                                            }
                                        }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData.name !== "" ? modelData.name : "Carpeta"
                                    font.pixelSize: 11; font.weight: Font.Medium; color: "#FFFFFF"
                                    style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.55)
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: fMa
                                visible: modelData.type === "folder"
                                anchors.fill: parent
                                preventStealing: root.dragApp !== null && root.dragHomeId === modelData.id
                                onClicked: {
                                    if (root.editMode) return
                                    root.folderAddMode = false
                                    root.folderColorMode = false
                                    root.activeFolderId = modelData.id
                                }
                                onPressAndHold: (m) => {
                                    var gp = gridCell.mapToItem(root, m.x, m.y)
                                    root.startDrag({ name: modelData.name, icon: "", letter: "C", exec: "" }, modelData.id, "", -1, gp.x, gp.y)
                                }
                                onPositionChanged: (m) => {
                                    if (root.dragApp && root.dragHomeId === modelData.id) {
                                        var gp = gridCell.mapToItem(root, m.x, m.y)
                                        root.moveDrag(gp.x, gp.y)
                                    }
                                }
                                onReleased: { if (root.dragApp && root.dragHomeId === modelData.id) root.finishDrag() }
                                onCanceled: { if (root.dragApp && root.dragHomeId === modelData.id) root.finishDrag() }
                            }

                            // --- APP CELL (boxless native icon!) ---
                            Column {
                                visible: modelData.type === "app"
                                anchors.centerIn: parent
                                width: parent.width - 4
                                spacing: 4

                                Item {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 52; height: 52
                                    scale: aMa.pressed ? 0.88 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 80 } }

                                    Image {
                                        id: appImg
                                        anchors.fill: parent
                                        fillMode: Image.PreserveAspectFit
                                        source: root.iconSource(modelData.icon)
                                        visible: status === Image.Ready
                                    }
                                    Rectangle {
                                        anchors.fill: parent; radius: 16
                                        color: Theme.surfaceHigh; border.width: 1; border.color: Theme.outline
                                        visible: appImg.status !== Image.Ready
                                        Text { anchors.centerIn: parent; text: modelData.letter || "?"; font.pixelSize: 20; font.weight: Font.Bold; color: Theme.accent }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData.name
                                    font.pixelSize: 11; font.weight: Font.Medium; color: "#FFFFFF"
                                    style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.58)
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: aMa
                                visible: modelData.type === "app"
                                anchors.fill: parent
                                preventStealing: root.dragApp !== null && root.dragHomeId === modelData.id
                                onClicked: {
                                    if (root.editMode) return
                                    Shell.launchApp(modelData.exec)
                                }
                                onPressAndHold: (m) => {
                                    var gp = gridCell.mapToItem(root, m.x, m.y)
                                    root.startDrag(modelData, modelData.id, "", -1, gp.x, gp.y)
                                }
                                onPositionChanged: (m) => {
                                    if (root.dragApp && root.dragHomeId === modelData.id) {
                                        var gp = gridCell.mapToItem(root, m.x, m.y)
                                        root.moveDrag(gp.x, gp.y)
                                    }
                                }
                                onReleased: { if (root.dragApp && root.dragHomeId === modelData.id) root.finishDrag() }
                                onCanceled: { if (root.dragApp && root.dragHomeId === modelData.id) root.finishDrag() }
                            }
                        }
                    }
                }
            }
        }
    }

    // === PAGE DOTS + '+' ADD PAGE (hidden in Edit Mode) ===
    Row {
        visible: !root.editMode
        anchors.bottom: searchPill.top
        anchors.bottomMargin: 10
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 8
        Repeater {
            model: Shell.homePages
            delegate: Rectangle {
                required property int index
                width: pager.currentIndex === index ? 16 : 6
                height: 6; radius: 3
                color: pager.currentIndex === index ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.45)
                Behavior on width { NumberAnimation { duration: 150 } }
                MouseArea { anchors.fill: parent; onClicked: pager.currentIndex = index }
            }
        }
    }

    // === DARK FROSTED SEARCH PILL (00:00) ===
    Rectangle {
        id: searchPill
        visible: !root.editMode
        anchors.bottom: dockBar.top
        anchors.bottomMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(root.gridWidth - 8, 460)
        height: 44; radius: 22
        color: Qt.rgba(0.10, 0.12, 0.16, 0.72)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.22)

        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; spacing: 10
            Canvas {
                width: 16; height: 16
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = Qt.rgba(1,1,1,0.88); ctx.lineWidth = 2; ctx.lineCap = "round"
                    ctx.beginPath(); ctx.arc(7, 7, 4.5, 0, Math.PI * 2); ctx.stroke()
                    ctx.beginPath(); ctx.moveTo(10.5, 10.5); ctx.lineTo(14, 14); ctx.stroke()
                }
            }
            Text {
                Layout.fillWidth: true
                text: "Buscar aplicaciones…"
                font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.85)
            }
            Text {
                text: root.timeStr
                font.pixelSize: 12; font.weight: Font.Bold; color: Qt.rgba(1, 1, 1, 0.85)
            }
        }
        MouseArea { anchors.fill: parent; onClicked: root.openDrawer() }
    }

    // === PERSISTENT 5-SLOT DOCK (drag apps in AND out like One UI 00:17–00:28!) ===
    Rectangle {
        id: dockBar
        visible: !root.editMode
        x: root.gridLeft
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.dockBottom
        width: root.gridWidth
        height: root.dockHeight
        radius: 26
        color: Qt.rgba(0.08, 0.10, 0.14, 0.56)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.20)

        Row {
            anchors.fill: parent
            Repeater {
                model: Shell.dockItems
                delegate: Item {
                    id: dSlot
                    required property var modelData
                    width: dockBar.width / 5.0
                    height: dockBar.height

                    // Drop-target highlight on dock slot
                    Rectangle {
                        visible: root.isDragging && root.hoverDockSlot === modelData.slot
                        anchors.centerIn: parent
                        width: 58; height: 58; radius: 18
                        color: Qt.rgba(0, 0.83, 1, 0.22)
                        border.width: 2; border.color: "#00D4FF"
                    }

                    Item {
                        visible: modelData.name !== ""
                        anchors.centerIn: parent
                        width: 50; height: 50
                        opacity: (root.isDragging && root.dragDockSlot === modelData.slot) ? 0.25 : 1.0
                        scale: dMa.pressed ? 0.88 : 1.0
                        Behavior on scale { NumberAnimation { duration: 80 } }

                        Image {
                            id: dImg
                            anchors.fill: parent; fillMode: Image.PreserveAspectFit
                            source: root.iconSource(modelData.icon)
                            visible: status === Image.Ready
                        }
                        Rectangle {
                            anchors.fill: parent; radius: 16; color: Theme.surfaceHigh
                            visible: dImg.status !== Image.Ready
                            Text { anchors.centerIn: parent; text: modelData.letter || "?"; font.pixelSize: 18; font.weight: Font.Bold; color: Theme.accent }
                        }
                    }

                    MouseArea {
                        id: dMa
                        anchors.fill: parent
                        enabled: modelData.name !== ""
                        preventStealing: root.dragApp !== null && root.dragDockSlot === modelData.slot
                        onClicked: Shell.launchApp(modelData.exec)
                        onPressAndHold: (m) => {
                            var gp = dSlot.mapToItem(root, m.x, m.y)
                            root.startDrag(modelData, "", "", modelData.slot, gp.x, gp.y)
                        }
                        onPositionChanged: (m) => {
                            if (root.dragApp && root.dragDockSlot === modelData.slot) {
                                var gp = dSlot.mapToItem(root, m.x, m.y)
                                root.moveDrag(gp.x, gp.y)
                            }
                        }
                        onReleased: { if (root.dragApp && root.dragDockSlot === modelData.slot) root.finishDrag() }
                        onCanceled: { if (root.dragApp && root.dragDockSlot === modelData.slot) root.finishDrag() }
                    }
                }
            }
        }
    }

    // === ONE UI EDIT MODE BOTTOM BAR (00:32–00:37) ===
    RowLayout {
        visible: root.editMode
        anchors.left: parent.left; anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 16; anchors.rightMargin: 16
        anchors.bottomMargin: Theme.navHeight + 18
        spacing: 8

        Repeater {
            model: [
                { id: "wall",    label: "Fondos y estilo" },
                { id: "widgets", label: "Widgets" },
                { id: "addpg",   label: "+ Página" },
                { id: "done",    label: "Listo" }
            ]
            delegate: Rectangle {
                required property var modelData
                Layout.fillWidth: true; height: 50; radius: 18
                color: modelData.id === "done" ? "#00D4FF" : Qt.rgba(0.10, 0.12, 0.16, 0.88)
                border.width: modelData.id === "done" ? 0 : 1
                border.color: Qt.rgba(1, 1, 1, 0.24)
                Text {
                    anchors.centerIn: parent
                    text: modelData.label
                    font.pixelSize: 11; font.weight: Font.Bold
                    color: modelData.id === "done" ? "#0F172A" : "#FFFFFF"
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (modelData.id === "wall") { root.editMode = false; root.openSettings() }
                        else if (modelData.id === "widgets") { root.editMode = false; root.openWidgets() }
                        else if (modelData.id === "addpg") { Shell.addHomePage(); root.toastRequested("Página añadida") }
                        else root.editMode = false
                    }
                }
            }
        }
    }

    // === APP CONTEXT POPUP (One UI 00:08 — vanishes immediately on drag!) ===
    Rectangle {
        visible: root.menuOpen && root.menuTarget !== null
        x: root.menuTarget ? root.menuTarget.x : 0
        y: root.menuTarget ? root.menuTarget.y : 0
        width: 196; implicitHeight: mCol.implicitHeight + 16
        radius: 18
        color: Qt.rgba(0.12, 0.14, 0.18, 0.96)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.22)
        z: 500

        ColumnLayout {
            id: mCol; anchors.fill: parent; anchors.margins: 8; spacing: 4
            Text {
                Layout.leftMargin: 8; Layout.fillWidth: true
                text: root.menuTarget ? root.menuTarget.name : ""
                font.pixelSize: 13; font.weight: Font.Bold; color: "#FFFFFF"
                elide: Text.ElideRight
            }
            Rectangle {
                Layout.fillWidth: true; height: 34; radius: 10; color: Qt.rgba(1,1,1,0.08)
                Text { anchors.centerIn: parent; text: "Quitar del inicio"; font.pixelSize: 12; color: "#FF6B8A"; font.weight: Font.DemiBold }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        var t = root.menuTarget
                        root.menuOpen = false
                        if (t.homeId !== "") Shell.removeHomeItem(t.homeId)
                        else if (t.folderId !== "") Shell.removeAppFromFolderById(t.folderId, t.name)
                        else if (t.dockSlot >= 0) Shell.dropAppOnDock("", t.dockSlot, "", "")
                    }
                }
            }
        }
    }

    // === ONE UI FOLDER MODAL (00:03–00:07 — editable name, +, color dot, drag OUT!) ===
    Rectangle {
        visible: root.activeFolderObj !== null
        opacity: root.folderTemporarilyHidden ? 0.0 : 1.0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.56)
        z: 400

        MouseArea {
            anchors.fill: parent
            onClicked: {
                root.activeFolderId = ""
                root.folderAddMode = false
                root.folderColorMode = false
            }
        }

        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(parent.width - 36, 356)
            spacing: 14

            // Big editable folder title + '+' + color dot
            RowLayout {
                Layout.fillWidth: true; spacing: 10
                TextInput {
                    Layout.fillWidth: true
                    text: root.activeFolderObj ? root.activeFolderObj.name : ""
                    font.pixelSize: 28; font.weight: Font.Bold; color: "#FFFFFF"
                    selectByMouse: true
                    onEditingFinished: {
                        if (root.activeFolderObj) Shell.renameFolder(root.activeFolderObj.id, text)
                    }
                    Text {
                        visible: parent.text === ""
                        text: "Nombre de carpeta"
                        font.pixelSize: 26; color: Qt.rgba(1, 1, 1, 0.45)
                    }
                }
                Rectangle {
                    width: 36; height: 36; radius: 18; color: Qt.rgba(1,1,1,0.18)
                    Text { anchors.centerIn: parent; text: "+"; font.pixelSize: 22; color: "#FFFFFF" }
                    MouseArea { anchors.fill: parent; onClicked: { root.folderColorMode = false; root.folderAddMode = !root.folderAddMode } }
                }
                Rectangle {
                    width: 28; height: 28; radius: 14
                    color: root.activeFolderObj ? (root.activeFolderObj.color || "#232936") : "#232936"
                    border.width: 2; border.color: "#FFFFFF"
                    MouseArea { anchors.fill: parent; onClicked: { root.folderAddMode = false; root.folderColorMode = !root.folderColorMode } }
                }
            }

            // Color picker strip
            RowLayout {
                visible: root.folderColorMode
                Layout.alignment: Qt.AlignHCenter; spacing: 10
                Repeater {
                    model: ["#232936", "#1E3A5F", "#4C1D95", "#065F46", "#7F1D1D", "#9A3412"]
                    delegate: Rectangle {
                        required property string modelData
                        width: 30; height: 30; radius: 15; color: modelData
                        border.width: 2; border.color: "#FFFFFF"
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (root.activeFolderObj) Shell.setFolderColor(root.activeFolderObj.id, modelData)
                                root.folderColorMode = false
                            }
                        }
                    }
                }
            }

            // Folder content card
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: root.folderAddMode ? 360 : Math.max(200, Math.min(380, Math.ceil(((root.activeFolderObj ? (root.activeFolderObj.appsResolved || []).length : 0) + 1) / 4) * 96 + 32))
                radius: 28
                color: root.activeFolderObj ? Qt.rgba(Qt.color(root.activeFolderObj.color || "#232936").r, Qt.color(root.activeFolderObj.color || "#232936").g, Qt.color(root.activeFolderObj.color || "#232936").b, 0.88) : Qt.rgba(0.14, 0.17, 0.22, 0.88)
                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.22)

                MouseArea { anchors.fill: parent } // absorb taps

                // Normal 4-col folder grid (long-press & drag OUTSIDE to move app to HomeScreen!)
                GridView {
                    visible: !root.folderAddMode
                    anchors.fill: parent; anchors.margins: 16
                    cellWidth: width / 4; cellHeight: 92; clip: true
                    model: root.activeFolderObj ? (root.activeFolderObj.appsResolved || []) : []

                    delegate: Item {
                        id: fAppCell
                        required property var modelData
                        width: GridView.view.cellWidth; height: GridView.view.cellHeight

                        Column {
                            anchors.centerIn: parent; width: parent.width - 6; spacing: 6
                            Image {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 48; height: 48; fillMode: Image.PreserveAspectFit
                                source: root.iconSource(modelData.icon)
                            }
                            Text {
                                width: parent.width; horizontalAlignment: Text.AlignHCenter
                                text: modelData.name; font.pixelSize: 11; color: "#FFFFFF"; elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            preventStealing: root.dragApp !== null && root.dragFolderId !== ""
                            onClicked: {
                                root.activeFolderId = ""
                                Shell.launchApp(modelData.exec)
                            }
                            onPressAndHold: (m) => {
                                var gp = fAppCell.mapToItem(root, m.x, m.y)
                                root.startDrag(modelData, "", root.activeFolderId, -1, gp.x, gp.y)
                            }
                            onPositionChanged: (m) => {
                                if (root.dragApp && root.dragFolderId !== "") {
                                    var gp = fAppCell.mapToItem(root, m.x, m.y)
                                    root.moveDrag(gp.x, gp.y)
                                }
                            }
                            onReleased: { if (root.dragApp && root.dragFolderId !== "") root.finishDrag() }
                            onCanceled: { if (root.dragApp && root.dragFolderId !== "") root.finishDrag() }
                        }
                    }
                }

                // Inline '+' app picker
                ListView {
                    visible: root.folderAddMode
                    anchors.fill: parent; anchors.margins: 14; clip: true; spacing: 4
                    model: Shell.apps
                    delegate: Rectangle {
                        required property var modelData
                        width: ListView.view.width; height: 48; radius: 12
                        color: Qt.rgba(1, 1, 1, 0.08)
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                            Image { width: 28; height: 28; fillMode: Image.PreserveAspectFit; source: root.iconSource(modelData.icon) }
                            Text { Layout.fillWidth: true; text: modelData.name; font.pixelSize: 13; color: "#FFFFFF"; elide: Text.ElideRight }
                            Text { text: "+"; font.pixelSize: 18; font.weight: Font.Bold; color: "#00D4FF" }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (root.activeFolderObj) Shell.addAppToFolderById(root.activeFolderObj.id, modelData.name)
                                root.folderAddMode = false
                            }
                        }
                    }
                }
            }
        }
    }

    // === FLOATING GHOST ICON UNDER FINGER DURING DRAG ===
    Image {
        visible: root.isDragging && root.dragApp !== null
        x: root.dragX - 30
        y: root.dragY - 30
        width: 60; height: 60
        fillMode: Image.PreserveAspectFit
        opacity: 0.94
        scale: 1.18
        z: 999
        source: root.dragApp ? root.iconSource(root.dragApp.icon) : ""
    }
}
