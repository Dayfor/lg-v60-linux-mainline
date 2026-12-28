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

    property string timeStr: Qt.formatTime(new Date(), "HH:mm")
    property string dateStr: new Date().toLocaleDateString(Qt.locale(), "ddd, d 'de' MMMM")

    // Context menu & Folder popup state
    property var menuApp: null
    property bool menuOpen: false
    property var activeFolder: null
    property bool folderOpen: false

    Timer {
        interval: 15000
        running: true
        repeat: true
        onTriggered: {
            var d = new Date()
            root.timeStr = Qt.formatTime(d, "HH:mm")
            root.dateStr = d.toLocaleDateString(Qt.locale(), "ddd, d 'de' MMMM")
        }
    }

    // Helper: pick real icon for dock apps
    function dockIcon(names) {
        for (var i = 0; i < names.length; i++) {
            for (var j = 0; j < Shell.apps.length; j++) {
                var a = Shell.apps[j]
                if (a.name.toLowerCase().indexOf(names[i]) !== -1) return a
            }
        }
        return null
    }

    readonly property var dockEntries: [
        { fallbackIcon: "call-start", fallbackCmd: "plasma-dialer", keys: ["calls", "dialer", "teléfono", "phone"] },
        { fallbackIcon: "sms", fallbackCmd: "spacebar", keys: ["spacebar", "mensajes", "messages"] },
        { fallbackIcon: "utilities-terminal", fallbackCmd: "qmlkonsole", keys: ["terminal", "konsole"] },
        { fallbackIcon: "camera-photo", fallbackCmd: "v60-camera.py", keys: ["v60 pro camera", "cámara", "camera"] },
        { fallbackIcon: "web-browser", fallbackCmd: "firefox-esr", keys: ["brave", "chromium", "firefox", "angelfish"] }
    ]

    // Main scalable page container (shrinks cleanly in Edit Mode like One UI / Pixel!)
    Item {
        id: pagesContainer
        anchors.fill: parent
        scale: root.editMode ? 0.78 : 1.0
        y: root.editMode ? -36 : 0
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        // Long-press empty wallpaper -> Edit Mode
        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (root.editMode) root.editMode = false
                root.menuOpen = false
            }
            onPressAndHold: root.editMode = true
        }

        // Real horizontal swipeable Home Screen pages!
        QQC2.SwipeView {
            id: pager
            anchors.fill: parent
            anchors.topMargin: Theme.barHeight + 18
            anchors.bottomMargin: root.editMode ? 120 : (Theme.navHeight + 148)
            clip: true

            // === PAGE 0: Adaptive Portrait (1-col) & Landscape/DP-Alt (2-col) ===
            Item {
                // PORTRAIT layout
                ColumnLayout {
                    visible: !root.isWide
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 20
                    spacing: 14

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: root.timeStr
                            font.pixelSize: 60
                            font.weight: Font.Bold
                            color: "#FFFFFF"
                            style: Text.Raised
                            styleColor: Qt.rgba(0, 0, 0, 0.38)
                        }
                        Text {
                            text: root.dateStr + "  ·  " + Shell.cpuTemp + "°C"
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: Qt.rgba(1, 1, 1, 0.94)
                            style: Text.Raised
                            styleColor: Qt.rgba(0, 0, 0, 0.45)
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        visible: Shell.widgets.length > 0
                        Repeater {
                            model: Shell.widgets.slice(0, 2)
                            delegate: WidgetCard {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                widgetType: modelData.type
                                widgetIndex: index
                                editMode: root.editMode
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 14
                        visible: Shell.folders.length > 0
                        Repeater {
                            model: Shell.folders
                            delegate: ColumnLayout {
                                required property var modelData
                                spacing: 4
                                Rectangle {
                                    Layout.alignment: Qt.AlignHCenter
                                    width: 56; height: 56; radius: 18
                                    color: Qt.rgba(0.10, 0.12, 0.16, 0.72)
                                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                                    Grid {
                                        anchors.centerIn: parent; columns: 2; spacing: 4
                                        Repeater {
                                            model: modelData.apps.slice(0, 4)
                                            delegate: Image {
                                                required property var modelData
                                                width: 18; height: 18; fillMode: Image.PreserveAspectFit
                                                source: {
                                                    var ic = modelData.icon || ""
                                                    return ic === "" ? "" : (ic.indexOf("/") === 0 ? "file://" + ic : "image://icon/" + ic)
                                                }
                                            }
                                        }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: { root.activeFolder = modelData; root.folderOpen = true }
                                    }
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: modelData.name; font.pixelSize: 11; font.weight: Font.DemiBold
                                    color: "#FFFFFF"; style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.85)
                                }
                            }
                        }
                    }

                    GridView {
                        id: favGrid
                        Layout.fillWidth: true
                        Layout.preferredHeight: 196
                        interactive: false
                        cellWidth: Math.floor(width / 4)
                        cellHeight: 96
                        model: Shell.favoriteApps.slice(0, 8)
                        delegate: Item {
                            required property var modelData
                            width: favGrid.cellWidth; height: favGrid.cellHeight
                            ColumnLayout {
                                anchors.centerIn: parent; width: parent.width - 8; spacing: 5
                                Item {
                                    Layout.alignment: Qt.AlignHCenter; width: 52; height: 52
                                    scale: fMa.pressed ? 0.86 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 85; easing.type: Easing.OutCubic } }
                                    Image {
                                        id: fIcon; anchors.fill: parent; fillMode: Image.PreserveAspectFit
                                        source: {
                                            var ic = modelData.icon || ""
                                            return ic === "" ? "" : (ic.indexOf("/") === 0 ? "file://" + ic : "image://icon/" + ic)
                                        }
                                        visible: status === Image.Ready
                                    }
                                    Rectangle {
                                        anchors.fill: parent; radius: 16; color: Qt.rgba(0.10, 0.12, 0.16, 0.78)
                                        visible: fIcon.status !== Image.Ready
                                        Text { anchors.centerIn: parent; text: modelData.letter; font.pixelSize: 18; font.weight: Font.Bold; color: Theme.accent }
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter
                                    text: modelData.name; font.pixelSize: 11; font.weight: Font.DemiBold
                                    color: "#FFFFFF"; style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.85); elide: Text.ElideRight
                                }
                            }
                            MouseArea {
                                id: fMa; anchors.fill: parent
                                onClicked: { if (root.editMode) root.editMode = false; else Shell.launchApp(modelData.exec) }
                                onPressAndHold: { root.menuApp = modelData; root.menuOpen = true }
                            }
                        }
                    }
                }

                // LANDSCAPE / DP-ALT 2-column Tablet/Desktop layout
                RowLayout {
                    visible: root.isWide
                    anchors.fill: parent
                    anchors.leftMargin: 36
                    anchors.rightMargin: 36
                    spacing: 28

                    // Left column: Clock + Widgets
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 380
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 12

                        Text {
                            text: root.timeStr
                            font.pixelSize: 56; font.weight: Font.Bold; color: "#FFFFFF"
                            style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.38)
                        }
                        Text {
                            text: root.dateStr + "  ·  " + Shell.cpuTemp + "°C"
                            font.pixelSize: 13; font.weight: Font.Medium; color: Qt.rgba(1, 1, 1, 0.94)
                            style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.45)
                        }
                        Repeater {
                            model: Shell.widgets.slice(0, 2)
                            delegate: WidgetCard {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                widgetType: modelData.type
                                widgetIndex: index
                                editMode: root.editMode
                            }
                        }
                    }

                    // Right column: Folders + Favorite Apps
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 12

                        RowLayout {
                            spacing: 12
                            visible: Shell.folders.length > 0
                            Repeater {
                                model: Shell.folders
                                delegate: Rectangle {
                                    required property var modelData
                                    width: 112; height: 42; radius: 14
                                    color: Qt.rgba(0.10, 0.12, 0.16, 0.72)
                                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                                    Text { anchors.centerIn: parent; text: modelData.name + " (" + modelData.apps.length + ")"; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: { root.activeFolder = modelData; root.folderOpen = true }
                                    }
                                }
                            }
                        }

                        GridView {
                            id: wideFavGrid
                            Layout.fillWidth: true
                            Layout.preferredHeight: 196
                            interactive: false
                            cellWidth: Math.floor(width / 4)
                            cellHeight: 96
                            model: Shell.favoriteApps.slice(0, 8)
                            delegate: Item {
                                required property var modelData
                                width: wideFavGrid.cellWidth; height: wideFavGrid.cellHeight
                                ColumnLayout {
                                    anchors.centerIn: parent; width: parent.width - 8; spacing: 5
                                    Image {
                                        Layout.alignment: Qt.AlignHCenter; width: 48; height: 48; fillMode: Image.PreserveAspectFit
                                        source: {
                                            var ic = modelData.icon || ""
                                            return ic === "" ? "" : (ic.indexOf("/") === 0 ? "file://" + ic : "image://icon/" + ic)
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter
                                        text: modelData.name; font.pixelSize: 11; font.weight: Font.DemiBold
                                        color: "#FFFFFF"; style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.85); elide: Text.ElideRight
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: Shell.launchApp(modelData.exec)
                                    onPressAndHold: { root.menuApp = modelData; root.menuOpen = true }
                                }
                            }
                        }
                    }
                }
            }

            // === PAGE 1: Extra Apps Page ===
            Item {
                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: root.isWide ? 36 : 20
                    anchors.rightMargin: root.isWide ? 36 : 20
                    spacing: 12

                    Text {
                        text: "Más aplicaciones"
                        font.pixelSize: 18; font.weight: Font.Bold; color: "#FFFFFF"
                        style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.45)
                    }

                    GridView {
                        id: page2Grid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        interactive: false
                        readonly property int cols: root.isWide ? 6 : 4
                        cellWidth: Math.floor(width / cols)
                        cellHeight: 96
                        model: Shell.apps.slice(8, 28)

                        delegate: Item {
                            required property var modelData
                            width: page2Grid.cellWidth
                            height: page2Grid.cellHeight

                            ColumnLayout {
                                anchors.centerIn: parent
                                width: parent.width - 8
                                spacing: 5

                                Item {
                                    Layout.alignment: Qt.AlignHCenter
                                    width: 50; height: 50
                                    scale: p2Ma.pressed ? 0.86 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 85; easing.type: Easing.OutCubic } }

                                    Image {
                                        id: p2Icon
                                        anchors.fill: parent
                                        fillMode: Image.PreserveAspectFit
                                        source: {
                                            var ic = modelData.icon || ""
                                            if (ic === "") return ""
                                            if (ic.indexOf("/") === 0) return "file://" + ic
                                            return "image://icon/" + ic
                                        }
                                        visible: status === Image.Ready
                                    }
                                    Rectangle {
                                        anchors.fill: parent; radius: 15
                                        color: Qt.rgba(0.10, 0.12, 0.16, 0.78)
                                        visible: p2Icon.status !== Image.Ready
                                        Text { anchors.centerIn: parent; text: modelData.letter; font.pixelSize: 17; font.weight: Font.Bold; color: Theme.accent }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData.name
                                    font.pixelSize: 11; font.weight: Font.DemiBold
                                    color: "#FFFFFF"
                                    style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.85)
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: p2Ma
                                anchors.fill: parent
                                onClicked: Shell.launchApp(modelData.exec)
                                onPressAndHold: {
                                    root.menuApp = modelData
                                    root.menuOpen = true
                                }
                            }
                        }
                    }
                }
            }
        }

        // Page indicator dots
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.editMode ? 104 : (Theme.navHeight + 132)
            spacing: 7
            Repeater {
                model: pager.count
                delegate: Rectangle {
                    required property int index
                    width: pager.currentIndex === index ? 18 : 6
                    height: 6; radius: 3
                    color: pager.currentIndex === index ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.45)
                    Behavior on width { NumberAnimation { duration: 150 } }
                }
            }
        }
    }

    // === NORMAL MODE: Search Pill + Clean Dock with REAL icons (zero emojis!) ===
    ColumnLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.navHeight + 10
        anchors.leftMargin: root.isWide ? 36 : 18
        anchors.rightMargin: root.isWide ? 36 : 18
        spacing: 10
        visible: !root.editMode
        opacity: root.editMode ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 160 } }

        // Clean Pixel-style search pill (tap -> AppDrawer)
        Rectangle {
            Layout.fillWidth: true
            Layout.maximumWidth: root.isWide ? 480 : 9999
            Layout.alignment: Qt.AlignHCenter
            height: 44; radius: 22
            color: Qt.rgba(0.10, 0.12, 0.15, 0.72)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16; anchors.rightMargin: 16
                spacing: 10
                Canvas {
                    width: 16; height: 16
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = "#E5E7EB"; ctx.lineWidth = 2.0; ctx.lineCap = "round"
                        ctx.beginPath(); ctx.arc(6.5, 6.5, 4.5, 0, Math.PI * 2); ctx.stroke()
                        ctx.beginPath(); ctx.moveTo(10, 10); ctx.lineTo(14, 14); ctx.stroke()
                    }
                }
                Text { Layout.fillWidth: true; text: "Buscar aplicaciones…"; font.pixelSize: 14; color: Qt.rgba(1, 1, 1, 0.78) }
            }
            MouseArea { anchors.fill: parent; onClicked: root.openDrawer() }
        }

        // Clean frosted dock with REAL boxless system icons
        Rectangle {
            Layout.fillWidth: true
            Layout.maximumWidth: root.isWide ? 520 : 9999
            Layout.alignment: Qt.AlignHCenter
            height: 70; radius: 28
            color: Qt.rgba(0.08, 0.10, 0.13, 0.66)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12; anchors.rightMargin: 12
                spacing: 4

                Repeater {
                    model: root.dockEntries
                    delegate: Item {
                        required property var modelData
                        readonly property var appObj: root.dockIcon(modelData.keys)
                        Layout.fillWidth: true; Layout.fillHeight: true

                        Image {
                            anchors.centerIn: parent
                            width: 46; height: 46
                            fillMode: Image.PreserveAspectFit
                            scale: dMa.pressed ? 0.86 : 1.0
                            Behavior on scale { NumberAnimation { duration: 85; easing.type: Easing.OutCubic } }
                            source: {
                                var ic = appObj ? (appObj.icon || modelData.fallbackIcon) : modelData.fallbackIcon
                                if (ic.indexOf("/") === 0) return "file://" + ic
                                return "image://icon/" + ic
                            }
                        }

                        MouseArea {
                            id: dMa
                            anchors.fill: parent
                            onClicked: Shell.launchApp(appObj ? appObj.exec : modelData.fallbackCmd)
                        }
                    }
                }
            }
        }
    }

    // === EDIT MODE BOTTOM BAR (matches One UI / Pixel clean 3-button bar) ===
    RowLayout {
        anchors.left: parent.left; anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.navHeight + 14
        height: 72
        visible: root.editMode

        Repeater {
            model: [
                { label: "Fondos y estilo", act: "settings", kind: "wp" },
                { label: "Widgets", act: "widgets", kind: "wg" },
                { label: "Listo", act: "done", kind: "ok" }
            ]
            delegate: Item {
                required property var modelData
                Layout.fillWidth: true; Layout.fillHeight: true

                ColumnLayout {
                    anchors.centerIn: parent; spacing: 5
                    Canvas {
                        Layout.alignment: Qt.AlignHCenter
                        width: 26; height: 26
                        property string k: modelData.kind
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = "#FFFFFF"; ctx.lineWidth = 2.0; ctx.lineCap = "round"; ctx.lineJoin = "round"
                            if (k === "wp") {
                                ctx.beginPath(); ctx.roundedRect(3, 4, 20, 18, 4, 4); ctx.stroke()
                                ctx.beginPath(); ctx.arc(9, 10, 2, 0, Math.PI * 2); ctx.stroke()
                                ctx.beginPath(); ctx.moveTo(4, 19); ctx.lineTo(10, 13); ctx.lineTo(15, 18); ctx.lineTo(19, 14); ctx.lineTo(22, 19); ctx.stroke()
                            } else if (k === "wg") {
                                ctx.beginPath(); ctx.roundedRect(3, 3, 8, 8, 2, 2); ctx.stroke()
                                ctx.beginPath(); ctx.roundedRect(15, 3, 8, 8, 2, 2); ctx.stroke()
                                ctx.beginPath(); ctx.roundedRect(3, 15, 8, 8, 2, 2); ctx.stroke()
                                ctx.beginPath(); ctx.arc(19, 19, 4, 0, Math.PI * 2); ctx.stroke()
                            } else {
                                ctx.beginPath(); ctx.moveTo(5, 14); ctx.lineTo(11, 20); ctx.lineTo(21, 7); ctx.stroke()
                            }
                        }
                    }
                    Text { Layout.alignment: Qt.AlignHCenter; text: modelData.label; font.pixelSize: 12; font.weight: Font.Medium; color: "#FFFFFF" }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (modelData.act === "settings") { root.editMode = false; root.openSettings() }
                        else if (modelData.act === "widgets") { root.openWidgets() }
                        else root.editMode = false
                    }
                }
            }
        }
    }

    // === FOLDER POPUP MODAL ===
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.52)
        visible: root.folderOpen && root.activeFolder !== null
        MouseArea { anchors.fill: parent; onClicked: root.folderOpen = false }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 320)
            implicitHeight: folderCol.implicitHeight + 36
            radius: 28
            color: Qt.rgba(0.11, 0.13, 0.17, 0.94)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)

            // Absorb clicks inside modal
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: folderCol
                anchors.fill: parent; anchors.margins: 18; spacing: 14

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.activeFolder ? root.activeFolder.name : ""
                    font.pixelSize: 18; font.weight: Font.Bold; color: "#FFFFFF"
                }

                GridView {
                    id: fPopupGrid
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.activeFolder ? Math.ceil(root.activeFolder.apps.length / 3) * 86 : 86
                    interactive: false
                    cellWidth: Math.floor(width / 3)
                    cellHeight: 86
                    model: root.activeFolder ? root.activeFolder.apps : []

                    delegate: Item {
                        required property var modelData
                        width: fPopupGrid.cellWidth; height: fPopupGrid.cellHeight
                        ColumnLayout {
                            anchors.centerIn: parent; width: parent.width - 6; spacing: 5
                            Image {
                                Layout.alignment: Qt.AlignHCenter
                                width: 44; height: 44; fillMode: Image.PreserveAspectFit
                                source: {
                                    var ic = modelData.icon || ""
                                    if (ic === "") return ""
                                    if (ic.indexOf("/") === 0) return "file://" + ic
                                    return "image://icon/" + ic
                                }
                            }
                            Text {
                                Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter
                                text: modelData.name; font.pixelSize: 11; color: "#FFFFFF"; elide: Text.ElideRight
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                Shell.launchApp(modelData.exec)
                                root.folderOpen = false
                            }
                        }
                    }
                }
            }
        }
    }

    // === CONTEXT MENU (long-press any app icon) ===
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)
        visible: root.menuOpen && root.menuApp !== null
        MouseArea { anchors.fill: parent; onClicked: root.menuOpen = false }

        Rectangle {
            anchors.centerIn: parent
            width: 248
            implicitHeight: menuCol.implicitHeight + 24
            radius: 22
            color: Theme.surface
            border.width: 1; border.color: Theme.outline

            ColumnLayout {
                id: menuCol
                anchors.fill: parent; anchors.margins: 12; spacing: 4

                Text {
                    Layout.fillWidth: true; Layout.leftMargin: 8; Layout.bottomMargin: 4
                    text: root.menuApp ? root.menuApp.name : ""
                    font.pixelSize: 15; font.weight: Font.Bold; color: Theme.textPrimary
                    elide: Text.ElideRight
                }

                Rectangle {
                    Layout.fillWidth: true; height: 42; radius: 14; color: Theme.surfaceHigh
                    Text { anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 14; text: "Abrir aplicación"; font.pixelSize: 14; color: Theme.textPrimary }
                    MouseArea { anchors.fill: parent; onClicked: { Shell.launchApp(root.menuApp.exec); root.menuOpen = false } }
                }

                Rectangle {
                    Layout.fillWidth: true; height: 42; radius: 14; color: Theme.surfaceHigh
                    Text {
                        anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 14
                        text: (root.menuApp && Shell.isFavorite(root.menuApp.name)) ? "Quitar de favoritos" : "Fijar en inicio"
                        font.pixelSize: 14; color: Theme.accent
                    }
                    MouseArea { anchors.fill: parent; onClicked: { Shell.toggleFavorite(root.menuApp.name); root.menuOpen = false } }
                }

                Rectangle {
                    Layout.fillWidth: true; height: 42; radius: 14; color: Theme.surfaceHigh
                    Text { anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 14; text: "Editar pantalla de inicio"; font.pixelSize: 14; color: Theme.textPrimary }
                    MouseArea { anchors.fill: parent; onClicked: { root.menuOpen = false; root.editMode = true } }
                }
            }
        }
    }
}
