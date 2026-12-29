import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "."

Rectangle {
    id: root
    property bool isWide: false
    signal closeRequested()
    signal appPickedForHome(var appData, real gx, real gy)
    signal appDragMoved(real gx, real gy)
    signal appDragReleased(var appData, real gx, real gy)

    // Frosted glass backdrop (03_app_drawer_4a9af959.jpg)
    color: Theme.dark ? Qt.rgba(0.06, 0.08, 0.12, 0.88) : Qt.rgba(0.86, 0.93, 0.98, 0.84)

    property string query: ""
    property string category: "All"
    property var draggingApp: null

    function matchesCategory(name) {
        if (root.category === "All") return true
        var n = name.toLowerCase()
        if (root.category === "Gaming") {
            return n.indexOf("steam") >= 0 || n.indexOf("sekiro") >= 0 || n.indexOf("lutris") >= 0 || n.indexOf("game") >= 0 || n.indexOf("retro") >= 0 || n.indexOf("fsr") >= 0
        }
        if (root.category === "Dev") {
            return n.indexOf("term") >= 0 || n.indexOf("konsole") >= 0 || n.indexOf("code") >= 0 || n.indexOf("git") >= 0 || n.indexOf("vim") >= 0 || n.indexOf("python") >= 0 || n.indexOf("ssh") >= 0
        }
        if (root.category === "System") {
            return n.indexOf("setting") >= 0 || n.indexOf("ajust") >= 0 || n.indexOf("dolphin") >= 0 || n.indexOf("file") >= 0 || n.indexOf("monitor") >= 0 || n.indexOf("system") >= 0 || n.indexOf("v60") >= 0 || n.indexOf("calc") >= 0
        }
        if (root.category === "Media") {
            return n.indexOf("cam") >= 0 || n.indexOf("music") >= 0 || n.indexOf("video") >= 0 || n.indexOf("mpv") >= 0 || n.indexOf("vlc") >= 0 || n.indexOf("photo") >= 0 || n.indexOf("gallery") >= 0 || n.indexOf("audio") >= 0
        }
        return true
    }

    property var filteredApps: {
        var q = query.trim().toLowerCase()
        var out = []
        for (var i = 0; i < Shell.apps.length; i++) {
            var a = Shell.apps[i]
            if (matchesCategory(a.name) && (q.length === 0 || a.name.toLowerCase().indexOf(q) !== -1)) {
                out.push(a)
            }
        }
        return out
    }

    function jumpToLetter(ch) {
        for (var i = 0; i < filteredApps.length; i++) {
            if (filteredApps[i].letter >= ch) {
                grid.positionViewAtIndex(i, GridView.Beginning)
                return
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: Theme.barHeight + 12
        anchors.bottomMargin: Theme.navHeight + 8
        anchors.leftMargin: 16
        anchors.rightMargin: 8
        spacing: 12

        // Search pill + coral Terminal quick-run button
        RowLayout {
            Layout.fillWidth: true
            Layout.rightMargin: 8
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                height: 48; radius: 24
                color: Theme.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.78)
                border.width: 1
                border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.90)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 6
                    spacing: 8

                    Canvas {
                        width: 18; height: 18
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = Theme.textSecondary; ctx.lineWidth = 2; ctx.lineCap = "round"
                            ctx.beginPath(); ctx.arc(7.5, 7.5, 5, 0, Math.PI * 2); ctx.stroke()
                            ctx.beginPath(); ctx.moveTo(11.5, 11.5); ctx.lineTo(15.5, 15.5); ctx.stroke()
                        }
                    }

                    QQC2.TextField {
                        id: searchInput
                        Layout.fillWidth: true
                        background: Item {}
                        color: Theme.textPrimary
                        font.pixelSize: 14
                        placeholderText: "Search apps or run command..."
                        placeholderTextColor: Theme.textSecondary
                        onTextChanged: root.query = text
                        onAccepted: {
                            if (root.query.trim() !== "") {
                                Shell.launchApp(root.query.trim())
                                root.closeRequested()
                            }
                        }
                    }

                    // Coral >_ button
                    Rectangle {
                        width: 36; height: 36; radius: 12
                        color: "#FF3B6B"
                        Text { anchors.centerIn: parent; text: ">_"; font.pixelSize: 13; font.weight: Font.Bold; color: "#FFFFFF" }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                var q = root.query.trim()
                                Shell.launchApp(q !== "" ? q : "qmlkonsole")
                                root.closeRequested()
                            }
                        }
                    }
                }
            }
        }

        // Category filter pills
        Flickable {
            Layout.fillWidth: true
            Layout.rightMargin: 8
            Layout.preferredHeight: 34
            contentWidth: catRow.implicitWidth
            clip: true

            Row {
                id: catRow
                spacing: 8
                Repeater {
                    model: ["All", "Gaming", "Dev", "System", "Media"]
                    delegate: Rectangle {
                        required property string modelData
                        readonly property bool act: root.category === modelData
                        width: catLbl.implicitWidth + 28
                        height: 32; radius: 16
                        color: act ? (Theme.dark ? "#0F172A" : "#111827") : (Theme.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.72))
                        border.width: act ? 1.5 : 1
                        border.color: act ? "#00D4FF" : (Theme.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.90))
                        Text {
                            id: catLbl
                            anchors.centerIn: parent
                            text: modelData
                            font.pixelSize: 12
                            font.weight: act ? Font.Bold : Font.Medium
                            color: act ? "#FFFFFF" : Theme.textPrimary
                        }
                        MouseArea { anchors.fill: parent; onClicked: root.category = modelData }
                    }
                }
            }
        }

        // Grid + right-edge A-Z quick index rail
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 2

            GridView {
                id: grid
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                interactive: root.draggingApp === null
                boundsBehavior: Flickable.StopAtBounds

                readonly property int cols: Math.max(4, Math.floor(width / 92))
                cellWidth: Math.floor(width / cols)
                cellHeight: 96

                model: root.filteredApps

                delegate: Item {
                    id: appCell
                    required property var modelData
                    width: grid.cellWidth
                    height: grid.cellHeight

                    ColumnLayout {
                        anchors.centerIn: parent
                        width: parent.width - 8
                        spacing: 6

                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            width: 50; height: 50
                            scale: appMa.pressed ? 0.86 : 1.0
                            Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                            Image {
                                id: appIconImg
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
                                anchors.fill: parent
                                radius: 16
                                color: Theme.surfaceHigh
                                border.width: 1; border.color: Theme.outline
                                visible: appIconImg.status !== Image.Ready
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.letter
                                    font.pixelSize: 18; font.weight: Font.Bold
                                    color: Theme.accent
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData.name
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Theme.textPrimary
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: appMa
                        anchors.fill: parent
                        preventStealing: root.draggingApp !== null

                        onClicked: {
                            if (root.draggingApp !== null) return
                            Shell.launchApp(modelData.exec)
                            root.closeRequested()
                        }

                        onPressAndHold: (m) => {
                            var gp = appCell.mapToItem(root, m.x, m.y)
                            root.draggingApp = modelData
                            root.appPickedForHome(modelData, gp.x, gp.y)
                        }

                        onPositionChanged: (m) => {
                            if (root.draggingApp !== null) {
                                var gp = appCell.mapToItem(root, m.x, m.y)
                                root.appDragMoved(gp.x, gp.y)
                            }
                        }

                        onReleased: (m) => {
                            if (root.draggingApp !== null) {
                                var gp = appCell.mapToItem(root, m.x, m.y)
                                var dropped = root.draggingApp
                                root.draggingApp = null
                                root.appDragReleased(dropped, gp.x, gp.y)
                            }
                        }

                        onCanceled: {
                            if (root.draggingApp !== null) {
                                root.draggingApp = null
                                root.appDragReleased(null, 0, 0)
                            }
                        }
                    }

                    // Small star badge when pinned to HomeScreen
                    Rectangle {
                        visible: Shell.isFavorite(modelData.name)
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 5
                        anchors.rightMargin: 10
                        width: 16; height: 16; radius: 8
                        color: Theme.accent
                        Text { anchors.centerIn: parent; text: "★"; font.pixelSize: 9; color: "#FFFFFF" }
                    }
                }
            }

            // A-Z quick index rail
            Column {
                Layout.alignment: Qt.AlignVCenter
                width: 18
                spacing: 0
                Repeater {
                    model: ["A","C","D","F","G","K","M","P","S","T","V","Z"]
                    delegate: Text {
                        required property string modelData
                        width: 18
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        color: Theme.textSecondary
                        MouseArea { anchors.fill: parent; onClicked: root.jumpToLetter(modelData) }
                    }
                }
            }
        }

        // Bottom chevron pill to close drawer
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            width: 48; height: 26; radius: 13
            color: Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.72)
            border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.2) : Qt.rgba(1, 1, 1, 0.9)
            Canvas {
                anchors.centerIn: parent; width: 14; height: 10
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = Theme.textPrimary; ctx.lineWidth = 2; ctx.lineCap = "round"; ctx.lineJoin = "round"
                    ctx.beginPath(); ctx.moveTo(2, 2); ctx.lineTo(7, 7); ctx.lineTo(12, 2); ctx.stroke()
                }
            }
            MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }
        }
    }
}
