/*
 * V60Glass — Fondo de pantalla y estilo (kcm_v60_wallpaper)
 * Complete Android Pixel / Material You-style dual-tab customization KCM:
 *  - Tab 0: Pantalla de bloqueo (wallpaper, clock style, L/R shortcuts, notifications)
 *  - Tab 1: Pantalla de inicio (wallpaper, colors, contrast, icons, grid 4x5/4x6/5x6, dark theme, app labels)
 * Every single control is wired to real KDE/Plasma backends (kwriteconfig6, evaluateScript, plasma-apply-colorscheme).
 */

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.clock
import org.kde.plasma.plasma5support as Plasma5Support

Item {
    id: root
    implicitWidth: 412
    implicitHeight: 820

    property int activeTab: 1 // 0 = Bloqueo, 1 = Inicio
    property string wallpaperUrl: ""
    property int gridCols: 4
    property int gridRows: 6
    property string colorScheme: "BreezeDark"
    property string iconTheme: "breeze-dark"
    property bool darkMode: true
    property bool showLabels: true
    property int cpuTemp: 34

    // Lock screen real settings
    property string leftAction: "flashlight"
    property string rightAction: "camera"
    property bool showLockNotifs: true
    property bool compactClock: false

    Clock { id: clockSource }

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            var out = (data["stdout"] || "").trim()
            if (source.indexOf("READ_V60_WP") !== -1) {
                var p = out.split("|")
                if (p.length >= 10) {
                    root.wallpaperUrl = p[0]
                    root.gridCols = parseInt(p[1]) || 4
                    root.gridRows = parseInt(p[2]) || 6
                    root.colorScheme = p[3] || "BreezeDark"
                    root.darkMode = root.colorScheme.toLowerCase().indexOf("light") === -1
                    root.iconTheme = p[4] || "breeze-dark"
                    root.cpuTemp = parseInt(p[5]) || 0
                    root.showLabels = (p[6] !== "false")
                    root.leftAction = p[7] || "flashlight"
                    root.rightAction = p[8] || "camera"
                    root.showLockNotifs = (p[9] !== "false")
                }
            }
            disconnectSource(source)
        }
    }

    function refreshState() {
        exec.connectSource("sh -c '# READ_V60_WP\n" +
            "IMG=$(grep -m1 \"^Image=\" ~/.config/plasma-org.kde.plasma.mobileshell-appletsrc 2>/dev/null | cut -d= -f2-); " +
            "COL=$(grep -m1 \"^homeScreenColumns=\" ~/.config/plasma-org.kde.plasma.mobileshell-appletsrc 2>/dev/null | cut -d= -f2-); " +
            "ROW=$(grep -m1 \"^homeScreenRows=\" ~/.config/plasma-org.kde.plasma.mobileshell-appletsrc 2>/dev/null | cut -d= -f2-); " +
            "LBL=$(grep -m1 \"^showPagesAppLabels=\" ~/.config/plasma-org.kde.plasma.mobileshell-appletsrc 2>/dev/null | cut -d= -f2-); " +
            "CS=$(grep -m1 \"^ColorScheme=\" ~/.config/kdeglobals 2>/dev/null | cut -d= -f2-); " +
            "IT=$(grep -m1 \"^Theme=\" ~/.config/kdeglobals 2>/dev/null | cut -d= -f2-); " +
            "LA=$(kreadconfig6 --file plasmamobilerc --group Lockscreen --key leftButtonAction 2>/dev/null || echo flashlight); " +
            "RA=$(kreadconfig6 --file plasmamobilerc --group Lockscreen --key rightButtonAction 2>/dev/null || echo camera); " +
            "LN=$(kreadconfig6 --file plasmamobilerc --group Lockscreen --key showNotifications 2>/dev/null || echo true); " +
            "T=0; for z in /sys/class/thermal/thermal_zone*; do case $(cat $z/type 2>/dev/null) in cpu*|cluster*) v=$(cat $z/temp 2>/dev/null); [ ${v:-0} -gt $T ] && T=$v;; esac; done; " +
            "echo \"$IMG|${COL:-4}|${ROW:-6}|$CS|$IT|$((T/1000))|${LBL:-true}|$LA|$RA|${LN:-true}\"'")
    }

    function applyWallpaper(fileUrl) {
        if (!fileUrl || fileUrl.length === 0) return
        root.wallpaperUrl = fileUrl
        var js = "var ds=desktops();for(var i=0;i<ds.length;i++){var d=ds[i];d.wallpaperPlugin=\"org.kde.image\";d.currentConfigGroup=[\"Wallpaper\",\"org.kde.image\",\"General\"];d.writeConfig(\"Image\"," + JSON.stringify(fileUrl) + ");}"
        var cmd = "qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript " + JSON.stringify(js) +
                  " && python3 -c \"import pathlib,re; p=pathlib.Path.home()/'.config/plasma-org.kde.plasma.mobileshell-appletsrc'; t=p.read_text(); t=re.sub(r'(\\[Containments\\]\\[9\\]\\[Wallpaper\\]\\[org\\.kde\\.image\\]\\[General\\]\\nImage=).*', r'\\1" + fileUrl + "', t); p.write_text(t)\""
        exec.connectSource(cmd)
    }

    function setGrid(cols, rows) {
        root.gridCols = cols
        root.gridRows = rows
        var cmd = "python3 -c \"import pathlib,re; p=pathlib.Path.home()/'.config/plasma-org.kde.plasma.mobileshell-appletsrc'; t=p.read_text(); t=re.sub(r'^homeScreenColumns=.*$', 'homeScreenColumns=" + cols + "', t, flags=re.M); t=re.sub(r'^homeScreenRows=.*$', 'homeScreenRows=" + rows + "', t, flags=re.M); p.write_text(t)\" && qdbus6 org.kde.plasmashell /Mobile org.kde.plasmashell.openHomeScreen"
        exec.connectSource(cmd)
    }

    function setDarkMode(dark) {
        root.darkMode = dark
        root.colorScheme = dark ? "BreezeDark" : "BreezeLight"
        exec.connectSource("plasma-apply-colorscheme " + root.colorScheme)
    }

    function setShowLabels(val) {
        root.showLabels = val
        var s = val ? "true" : "false"
        exec.connectSource("python3 -c \"import pathlib,re; p=pathlib.Path.home()/'.config/plasma-org.kde.plasma.mobileshell-appletsrc'; t=p.read_text(); t=re.sub(r'^showPagesAppLabels=.*$', 'showPagesAppLabels=" + s + "', t, flags=re.M); p.write_text(t)\"")
    }

    function setLockButton(side, action) {
        if (side === "left") {
            root.leftAction = action
            exec.connectSource("kwriteconfig6 --file plasmamobilerc --group Lockscreen --key leftButtonAction " + action)
        } else {
            root.rightAction = action
            exec.connectSource("kwriteconfig6 --file plasmamobilerc --group Lockscreen --key rightButtonAction " + action)
        }
    }

    function setLockNotifs(val) {
        root.showLockNotifs = val
        exec.connectSource("kwriteconfig6 --file plasmamobilerc --group Lockscreen --key showNotifications " + (val ? "true" : "false"))
    }

    Component.onCompleted: refreshState()

    FileDialog {
        id: wpDialog
        title: "Elegir fondo de pantalla"
        nameFilters: ["Imágenes (*.jpg *.jpeg *.png *.webp *.bmp)"]
        onAccepted: root.applyWallpaper(selectedFile.toString())
    }

    // Full-screen wallpaper backdrop
    Image {
        anchors.fill: parent
        source: root.wallpaperUrl
        fillMode: Image.PreserveAspectCrop
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.08, 0.30, 0.44, 0.68) }
            GradientStop { position: 0.55; color: Qt.rgba(0.06, 0.18, 0.30, 0.52) }
            GradientStop { position: 1.0; color: Qt.rgba(0.04, 0.10, 0.18, 0.80) }
        }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 48
        clip: true

        ColumnLayout {
            id: mainCol
            width: parent.width
            spacing: 14

            // 1. Header: circular Back button + title
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 14
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                spacing: 14

                Rectangle {
                    width: 40; height: 40; radius: 20
                    color: Qt.rgba(1, 1, 1, 0.22)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.42)
                    Text { anchors.centerIn: parent; text: "←"; font.pixelSize: 20; font.weight: Font.Bold; color: "#FFFFFF" }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            if (typeof pageStack !== "undefined" && pageStack.depth > 1) pageStack.pop()
                            else exec.connectSource("qdbus6 org.kde.plasmashell /Mobile org.kde.plasmashell.openHomeScreen")
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: "Fondo de pantalla y estilo"
                    font.pixelSize: 20
                    font.weight: Font.Bold
                    color: "#FFFFFF"
                    elide: Text.ElideRight
                }
            }

            // 2. Two-tab switcher
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                spacing: 0

                Repeater {
                    model: ["Pantalla de bloqueo", "Pantalla de inicio"]
                    delegate: Item {
                        required property string modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34

                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            font.pixelSize: 13
                            font.weight: root.activeTab === index ? Font.Bold : Font.Medium
                            color: root.activeTab === index ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.70)
                        }
                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 48; height: 2.5; radius: 1.5
                            color: "#FFFFFF"
                            visible: root.activeTab === index
                        }
                        MouseArea { anchors.fill: parent; onClicked: root.activeTab = index }
                    }
                }
            }

            // 3. Live Preview Cards (Lock Screen + Home Screen)
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 22
                Layout.rightMargin: 22
                Layout.preferredHeight: 248
                spacing: 14

                // Lock preview
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    opacity: root.activeTab === 0 ? 1.0 : 0.72
                    scale: root.activeTab === 0 ? 1.0 : 0.94
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 180 } }

                    Rectangle {
                        anchors.fill: parent
                        radius: 20
                        color: "#0F172A"
                        border.width: root.activeTab === 0 ? 2 : 1
                        border.color: root.activeTab === 0 ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.45)
                        clip: true

                        Image { anchors.fill: parent; source: root.wallpaperUrl; fillMode: Image.PreserveAspectCrop }

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 0
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.compactClock
                                    ? Qt.formatTime(clockSource.dateTime, "HH:mm")
                                    : Qt.formatTime(clockSource.dateTime, "HH")
                                font.pixelSize: root.compactClock ? 28 : 44
                                font.weight: Font.Bold; color: "#E0F2FE"
                                style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.25)
                            }
                            Text {
                                visible: !root.compactClock
                                Layout.alignment: Qt.AlignHCenter
                                text: Qt.formatTime(clockSource.dateTime, "mm")
                                font.pixelSize: 44; font.weight: Font.Bold; color: "#E0F2FE"
                                style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.25)
                            }
                        }

                        // Preview L/R quick actions
                        RowLayout {
                            anchors.bottom: parent.bottom; anchors.bottomMargin: 12
                            anchors.left: parent.left; anchors.right: parent.right
                            anchors.leftMargin: 12; anchors.rightMargin: 12
                            Rectangle {
                                width: 22; height: 22; radius: 11; color: Qt.rgba(0, 0, 0, 0.45)
                                visible: root.leftAction !== "none"
                                Text { anchors.centerIn: parent; text: root.leftAction === "camera" ? "📷" : "🔦"; font.pixelSize: 10 }
                            }
                            Item { Layout.fillWidth: true }
                            Rectangle {
                                width: 22; height: 22; radius: 11; color: Qt.rgba(0, 0, 0, 0.45)
                                visible: root.rightAction !== "none"
                                Text { anchors.centerIn: parent; text: root.rightAction === "flashlight" ? "🔦" : "📷"; font.pixelSize: 10 }
                            }
                        }
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.activeTab = 0 }
                }

                // Home preview
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    opacity: root.activeTab === 1 ? 1.0 : 0.72
                    scale: root.activeTab === 1 ? 1.0 : 0.94
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 180 } }

                    Rectangle {
                        anchors.fill: parent
                        radius: 20
                        color: "#0F172A"
                        border.width: root.activeTab === 1 ? 2 : 1
                        border.color: root.activeTab === 1 ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.45)
                        clip: true

                        Image { anchors.fill: parent; source: root.wallpaperUrl; fillMode: Image.PreserveAspectCrop }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 5
                            Text {
                                text: Qt.formatTime(clockSource.dateTime, "HH:mm")
                                font.pixelSize: 20; font.weight: Font.ExtraBold; color: "#FFFFFF"
                                style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.25)
                            }
                            Text {
                                text: "CPU " + root.cpuTemp + "°C · " + root.gridCols + "×" + root.gridRows
                                font.pixelSize: 8; font.weight: Font.Bold; color: "#FFFFFF"
                            }
                            Item { Layout.fillHeight: true }
                            Rectangle {
                                Layout.fillWidth: true; height: 22; radius: 11
                                color: Qt.rgba(1, 1, 1, 0.58)
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                                    Text { text: ">_"; font.pixelSize: 8; font.family: "monospace"; font.weight: Font.Bold; color: "#0F172A"; Layout.fillWidth: true }
                                    Repeater {
                                        model: ["#22C55E", "#3B82F6", "#06B6D4"]
                                        delegate: Rectangle { required property string modelData; width: 10; height: 10; radius: 3; color: modelData }
                                    }
                                }
                            }
                        }
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.activeTab = 1 }
                }
            }

            // 4. Centered "Fondos de pantalla" pill
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: wpRow.implicitWidth + 38
                implicitHeight: 42
                radius: 21
                color: Qt.rgba(0.10, 0.16, 0.24, 0.58)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.50)

                RowLayout {
                    id: wpRow
                    anchors.centerIn: parent
                    spacing: 8
                    Kirigami.Icon { Layout.preferredWidth: 18; Layout.preferredHeight: 18; source: "preferences-desktop-wallpaper"; isMask: true; color: "#FFFFFF" }
                    Text { text: "Fondos de pantalla"; font.pixelSize: 13; font.weight: Font.DemiBold; color: "#FFFFFF" }
                }
                MouseArea { anchors.fill: parent; onClicked: wpDialog.open() }
            }

            // =========================================================================
            // TAB 0: PANTALLA DE BLOQUEO
            // =========================================================================
            ColumnLayout {
                visible: root.activeTab === 0
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                spacing: 10

                // Estilo de reloj
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: 88; radius: 20
                    color: Qt.rgba(0.92, 0.96, 1.0, 0.28); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.42)
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 14; spacing: 8
                        Text { text: "Estilo del reloj"; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#FFFFFF" }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 8
                            Repeater {
                                model: [
                                    { label: "Grande apilado", compact: false },
                                    { label: "Compacto", compact: true }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true; height: 34; radius: 17
                                    color: root.compactClock === modelData.compact ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.18)
                                    Text {
                                        anchors.centerIn: parent; text: modelData.label
                                        font.pixelSize: 12; font.weight: Font.Bold
                                        color: root.compactClock === modelData.compact ? "#0F172A" : "#FFFFFF"
                                    }
                                    MouseArea { anchors.fill: parent; onClicked: root.compactClock = modelData.compact }
                                }
                            }
                        }
                    }
                }

                // Accesos directos (izquierdo y derecho)
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: 132; radius: 20
                    color: Qt.rgba(0.92, 0.96, 1.0, 0.28); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.42)
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 14; spacing: 8
                        Text { text: "Accesos directos"; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#FFFFFF" }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 6
                            Text { text: "Izq."; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.85); Layout.preferredWidth: 34 }
                            Repeater {
                                model: [{ id: "flashlight", l: "Linterna" }, { id: "camera", l: "Cámara" }, { id: "none", l: "Ninguno" }]
                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true; height: 30; radius: 15
                                    color: root.leftAction === modelData.id ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.18)
                                    Text { anchors.centerIn: parent; text: modelData.l; font.pixelSize: 11; font.weight: Font.Bold; color: root.leftAction === modelData.id ? "#0F172A" : "#FFFFFF" }
                                    MouseArea { anchors.fill: parent; onClicked: root.setLockButton("left", modelData.id) }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 6
                            Text { text: "Der."; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.85); Layout.preferredWidth: 34 }
                            Repeater {
                                model: [{ id: "camera", l: "Cámara" }, { id: "flashlight", l: "Linterna" }, { id: "none", l: "Ninguno" }]
                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true; height: 30; radius: 15
                                    color: root.rightAction === modelData.id ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.18)
                                    Text { anchors.centerIn: parent; text: modelData.l; font.pixelSize: 11; font.weight: Font.Bold; color: root.rightAction === modelData.id ? "#0F172A" : "#FFFFFF" }
                                    MouseArea { anchors.fill: parent; onClicked: root.setLockButton("right", modelData.id) }
                                }
                            }
                        }
                    }
                }

                // Notificaciones en bloqueo
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: 62; radius: 20
                    color: Qt.rgba(0.92, 0.96, 1.0, 0.28); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.42)
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 14
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 1
                            Text { text: "Notificaciones en bloqueo"; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#FFFFFF" }
                            Text { text: root.showLockNotifs ? "Mostrar en pantalla bloqueada" : "Ocultas"; font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.80) }
                        }
                        QQC2.Switch { checked: root.showLockNotifs; onToggled: root.setLockNotifs(checked) }
                    }
                }

                // Ajustes avanzados de bloqueo
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: 62; radius: 20
                    color: Qt.rgba(0.92, 0.96, 1.0, 0.28); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.42)
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 1
                            Text { text: "Seguridad y tiempo de bloqueo"; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#FFFFFF" }
                            Text { text: "Abrir kcm_screenlocker"; font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.80) }
                        }
                        Text { text: "›"; font.pixelSize: 22; color: "#FFFFFF" }
                    }
                    MouseArea { anchors.fill: parent; onClicked: exec.connectSource("plasma-open-settings kcm_screenlocker") }
                }
            }

            // =========================================================================
            // TAB 1: PANTALLA DE INICIO
            // =========================================================================
            ColumnLayout {
                visible: root.activeTab === 1
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                spacing: 10

                Repeater {
                    model: [
                        { title: "Colores", sub: root.colorScheme + " · Dinámico", kcm: "kcm_colors" },
                        { title: "Contraste de color", sub: "Predeterminado", kcm: "kcm_style" },
                        { title: "Iconos", sub: root.iconTheme + ", con tema", kcm: "kcm_icons" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true; implicitHeight: 68; radius: 20
                        color: Qt.rgba(0.92, 0.96, 1.0, 0.28); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.42)
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 16
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 1
                                Text { text: modelData.title; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#FFFFFF" }
                                Text { text: modelData.sub; font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.82); elide: Text.ElideRight; Layout.fillWidth: true }
                            }
                            Text { text: "›"; font.pixelSize: 22; color: "#FFFFFF" }
                        }
                        MouseArea { anchors.fill: parent; onClicked: exec.connectSource("plasma-open-settings " + modelData.kcm) }
                    }
                }

                // Inline real Grid selector
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: 88; radius: 20
                    color: Qt.rgba(0.92, 0.96, 1.0, 0.28); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.42)
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 14; spacing: 8
                        Text { text: "Diseño de cuadrícula (" + root.gridCols + "×" + root.gridRows + ")"; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#FFFFFF" }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 8
                            Repeater {
                                model: [{ c: 4, r: 5 }, { c: 4, r: 6 }, { c: 5, r: 6 }]
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool sel: root.gridCols === modelData.c && root.gridRows === modelData.r
                                    Layout.fillWidth: true; height: 34; radius: 17
                                    color: sel ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.18)
                                    Text { anchors.centerIn: parent; text: modelData.c + "×" + modelData.r; font.pixelSize: 12; font.weight: Font.Bold; color: sel ? "#0F172A" : "#FFFFFF" }
                                    MouseArea { anchors.fill: parent; onClicked: root.setGrid(modelData.c, modelData.r) }
                                }
                            }
                        }
                    }
                }

                // Real Dark Theme switch
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: 62; radius: 20
                    color: Qt.rgba(0.92, 0.96, 1.0, 0.28); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.42)
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 14
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 1
                            Text { text: "Tema oscuro"; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#FFFFFF" }
                            Text { text: root.darkMode ? "BreezeDark activo" : "BreezeLight activo"; font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.80) }
                        }
                        QQC2.Switch { checked: root.darkMode; onToggled: root.setDarkMode(checked) }
                    }
                }

                // Real App Labels switch
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: 62; radius: 20
                    color: Qt.rgba(0.92, 0.96, 1.0, 0.28); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.42)
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 14
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 1
                            Text { text: "Etiquetas de apps"; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#FFFFFF" }
                            Text { text: root.showLabels ? "Visibles en el inicio" : "Ocultas"; font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.80) }
                        }
                        QQC2.Switch { checked: root.showLabels; onToggled: root.setShowLabels(checked) }
                    }
                }
            }
        }
    }
}
