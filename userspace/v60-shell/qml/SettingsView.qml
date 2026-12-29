import QtQuick
import QtQuick.Layouts
import "."

Item {
    id: root
    property bool isWide: false
    property string currentPage: "" // "" = portada
    property string searchQuery: ""
    property bool dacEnabled: true
    property string dacFilter: "Sharp Roll-off"
    property string dacPreset: "Detailed"
    property real dacBalance: 0.0
    property string powerProfile: "Balanced"
    property int thermalCeiling: 45
    property bool limitCharge80: false
    property bool bypassCharge: false
    property int chargeCeiling: 42
    property bool airplaneMode: false
    property string colorProfile: "Vivid P3"
    property string displayScale: "150%"
    property string gamescopeMode: "720p FSR"
    property string diagTab: "thermal"
    property string dpMode: "Extended Desktop"
    property bool dndEnabled: false
    property bool dndGaming: true
    property string lockNotifMode: "Hide Sensitive"
    signal closeRequested()
    signal openVolumePanel()
    signal toastRequested(string msg)

    readonly property color glassBg: Theme.dark ? Qt.rgba(0.10, 0.13, 0.18, 0.88) : Qt.rgba(0.93, 0.96, 0.99, 0.86)
    readonly property color glassBorder: Theme.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.88)
    readonly property color ink: Theme.dark ? "#F1F5F9" : "#0F172A"
    readonly property color inkSub: Theme.dark ? "#94A3B8" : "#475569"

    // Scrim so wallpaper shows gently behind frosted cards (15_ajustes_portada_2ec0abe3.jpg)
    Rectangle {
        anchors.fill: parent
        color: Theme.dark ? Qt.rgba(0.04, 0.06, 0.10, 0.62) : Qt.rgba(0.86, 0.93, 0.98, 0.42)
    }

    // Helper: match search query
    function matches(title, sub) {
        var q = root.searchQuery.trim().toLowerCase()
        if (q === "") return true
        return title.toLowerCase().indexOf(q) >= 0 || sub.toLowerCase().indexOf(q) >= 0
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: Theme.barHeight + 10
        anchors.bottomMargin: Theme.navHeight + 8
        anchors.leftMargin: root.isWide ? 32 : 16
        anchors.rightMargin: root.isWide ? 32 : 16
        spacing: 12

        // Header (changes cleanly when inside a sub-page)
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                width: 38; height: 38; radius: 19
                color: root.glassBg
                border.width: 1; border.color: root.glassBorder
                Canvas {
                    anchors.centerIn: parent; width: 16; height: 16
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = root.ink; ctx.lineWidth = 2.2; ctx.lineCap = "round"; ctx.lineJoin = "round"
                        ctx.beginPath(); ctx.moveTo(10, 3); ctx.lineTo(5, 8); ctx.lineTo(10, 13); ctx.stroke()
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (root.currentPage !== "") root.currentPage = ""
                        else root.closeRequested()
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: root.currentPage === "" ? "Settings"
                        : root.currentPage === "network" ? "Network & Internet"
                        : root.currentPage === "bluetooth" ? "Bluetooth & Peripherals"
                        : root.currentPage === "display" ? "Display & DP-Alt"
                        : root.currentPage === "sound" ? "ES9218P Quad DAC & Sound"
                        : root.currentPage === "perf" ? "Performance & Thermal"
                        : root.currentPage === "style" ? "Home Screen & Style"
                        : root.currentPage === "battery" ? "Battery & Charging"
                        : root.currentPage === "storage" ? "Storage & Partitions"
                        : root.currentPage === "apps" ? "Apps & Services"
                        : root.currentPage === "gestures" ? "Gestures & Navigation"
                        : root.currentPage === "gaming" ? "Gaming & Emulation"
                        : root.currentPage === "diag" ? "Hardware Diagnostics"
                        : root.currentPage === "dpalt" ? "External Desktop (DP-Alt)"
                        : root.currentPage === "security" ? "Security & Permissions"
                        : root.currentPage === "notif" ? "Notifications & DND"
                        : root.currentPage === "updates" ? "System & Kernel Updates"
                        : "About Linux & Kernel"
                    font.pixelSize: root.currentPage === "" ? 28 : 20
                    font.weight: Font.Bold
                    color: root.ink
                    elide: Text.ElideRight
                }
            }
        }

        // Hardware pill (only on portada)
        Rectangle {
            visible: root.currentPage === ""
            implicitWidth: hwTag.implicitWidth + 24
            height: 28; radius: 14
            color: root.glassBg
            border.width: 1; border.color: root.glassBorder
            Text {
                id: hwTag
                anchors.centerIn: parent
                text: "LG V60 ThinQ · SM8250 · Kernel " + Shell.kernelVersion
                font.pixelSize: 11; font.weight: Font.Medium; color: root.ink
            }
        }

        // Search bar (only on portada)
        Rectangle {
            visible: root.currentPage === ""
            Layout.fillWidth: true
            height: 44; radius: 22
            color: root.glassBg
            border.width: 1; border.color: root.glassBorder

            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 8
                Canvas {
                    width: 16; height: 16
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = root.inkSub; ctx.lineWidth = 2; ctx.lineCap = "round"
                        ctx.beginPath(); ctx.arc(7, 7, 4.5, 0, Math.PI * 2); ctx.stroke()
                        ctx.beginPath(); ctx.moveTo(10.5, 10.5); ctx.lineTo(14, 14); ctx.stroke()
                    }
                }
                TextInput {
                    Layout.fillWidth: true
                    text: root.searchQuery
                    onTextChanged: root.searchQuery = text
                    color: root.ink
                    font.pixelSize: 13
                    selectByMouse: true
                    clip: true
                    Text {
                        anchors.fill: parent
                        text: "Search settings, sysfs, modules..."
                        color: root.inkSub
                        font.pixelSize: 13
                        visible: parent.text === ""
                    }
                }
                Text {
                    visible: root.searchQuery !== ""
                    text: "✕"; font.pixelSize: 13; color: root.inkSub
                    MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: root.searchQuery = "" }
                }
            }
        }

        // Scrollable content area
        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: root.currentPage === "" ? portadaCol.implicitHeight + 24 : subCol.implicitHeight + 24
            clip: true

            // ---------------- PORTADA ----------------
            ColumnLayout {
                id: portadaCol
                visible: root.currentPage === ""
                width: Math.min(parent.width, root.isWide ? 760 : 9999)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14

                // Reusable grouped card component
                Repeater {
                    model: [
                        {
                            section: "CONNECTIVITY",
                            items: [
                                { id: "network",   title: "Network & Internet", sub: Shell.wifiEnabled ? (Shell.wifiSsid !== "" ? "Wi-Fi: " + Shell.wifiSsid : "Wi-Fi: On · Ready") : "Wi-Fi: Off", bg: "#3B82F6", icon: "wifi" },
                                { id: "bluetooth", title: "Bluetooth & Peripherals", sub: Shell.btEnabled ? "Bluetooth On · Controllers & Audio" : "Bluetooth Off", bg: "#2563EB", icon: "bt" }
                            ]
                        },
                        {
                            section: "V60 HARDWARE & KERNEL",
                            items: [
                                { id: "display", title: "Display, Dual Screen & DP-Alt", sub: "Brightness " + Shell.brightness + "% · External monitor", bg: "#06B6D4", icon: "display" },
                                { id: "sound",   title: "ES9218P Quad DAC & Sound", sub: (Shell.audioMuted ? "Muted" : "Volume " + Shell.volume + "%") + " · " + Shell.audioSink, bg: "#F43F5E", icon: "sound" },
                                { id: "perf",    title: "Performance, GPU & Thermal Governor", sub: "CPU " + Shell.cpuTemp + "°C · RAM " + Shell.ramPct + "% · " + Shell.cpuGovernor, bg: "#F97316", icon: "perf" }
                            ]
                        },
                        {
                            section: "SYSTEM & INTERFACE",
                            items: [
                                { id: "style",   title: "Home Screen & Customization", sub: (Shell.darkMode ? "Dark" : "Light") + " · Material You accents · Wallpapers", bg: "#A855F7", icon: "style" },
                                { id: "battery", title: "Battery & 27W PD Charging", sub: Shell.batteryPct + "% · " + Shell.batteryStatus + (Shell.batteryVoltage > 0 ? " · " + Shell.batteryVoltage.toFixed(2) + "V" : ""), bg: "#22C55E", icon: "battery" },
                                { id: "storage", title: "Storage & Partitions", sub: Shell.diskText + " (" + Shell.diskPct + "% used) · " + Shell.fsType, bg: "#0EA5E9", icon: "storage" },
                                { id: "apps",    title: "Apps & Services", sub: Shell.apps.length + " installed · " + Shell.recentTasks.length + " active", bg: "#6366F1", icon: "apps" },
                                { id: "gestures",title: "Gestures & Navigation", sub: "Edge swipes · Bar · Fullscreen", bg: "#14B8A6", icon: "gestures" },
                                { id: "gaming",  title: "Gaming & Emulation", sub: "Steam · Turnip · FSR / Gamescope", bg: "#8B5CF6", icon: "gaming" },
                                { id: "dpalt",   title: "External Desktop (DP-Alt)", sub: "USB-C DisplayPort · Monitor mode", bg: "#0284C7", icon: "display" },
                                { id: "diag",    title: "Hardware Diagnostics", sub: "Subsystem checks · dmesg / Thermal", bg: "#10B981", icon: "diag" },
                                { id: "security",title: "Security & Permissions", sub: "Screen lock · SSH (" + (Shell.sshActive ? "active" : "stopped") + ")", bg: "#EF4444", icon: "security" },
                                { id: "notif",   title: "Notifications & DND", sub: root.dndEnabled ? "Do Not Disturb On" : "Focus modes & lock screen", bg: "#F59E0B", icon: "notif" },
                                { id: "updates", title: "System & Kernel Updates", sub: "Linux " + Shell.kernelVersion + " · APT packages", bg: "#06B6D4", icon: "updates" },
                                { id: "about",   title: "About Linux & Mainline Kernel", sub: "Linux " + Shell.kernelVersion + " · " + Shell.diskText, bg: "#EC4899", icon: "about" }
                            ]
                        }
                    ]

                    delegate: Rectangle {
                        id: groupCard
                        required property var modelData
                        readonly property var visibleItems: {
                            var out = []
                            for (var i = 0; i < modelData.items.length; i++) {
                                var it = modelData.items[i]
                                if (root.matches(it.title, it.sub)) out.push(it)
                            }
                            return out
                        }
                        visible: visibleItems.length > 0
                        Layout.fillWidth: true
                        implicitHeight: grpCol.implicitHeight + 24
                        radius: 24
                        color: root.glassBg
                        border.width: 1
                        border.color: root.glassBorder

                        ColumnLayout {
                            id: grpCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            spacing: 6

                            Text {
                                Layout.leftMargin: 6
                                Layout.bottomMargin: 2
                                text: groupCard.modelData.section
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                font.letterSpacing: 0.7
                                color: root.inkSub
                            }

                            Repeater {
                                model: groupCard.visibleItems
                                delegate: Rectangle {
                                    id: sRow
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    height: 62
                                    radius: 16
                                    color: rMa.pressed ? (Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(0,0,0,0.05)) : "transparent"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 8
                                        spacing: 12

                                        // Colored icon badge
                                        Rectangle {
                                            width: 40; height: 40; radius: 20
                                            color: sRow.modelData.bg

                                            Canvas {
                                                anchors.centerIn: parent; width: 20; height: 20
                                                property string iid: sRow.modelData.icon
                                                onPaint: {
                                                    var ctx = getContext("2d")
                                                    ctx.clearRect(0, 0, width, height)
                                                    ctx.strokeStyle = "#FFFFFF"; ctx.fillStyle = "#FFFFFF"
                                                    ctx.lineWidth = 1.9; ctx.lineCap = "round"; ctx.lineJoin = "round"
                                                    if (iid === "wifi") {
                                                        ctx.beginPath(); ctx.arc(10, 15, 8.5, -Math.PI * 0.78, -Math.PI * 0.22); ctx.stroke()
                                                        ctx.beginPath(); ctx.arc(10, 15, 5, -Math.PI * 0.78, -Math.PI * 0.22); ctx.stroke()
                                                        ctx.beginPath(); ctx.arc(10, 15, 1.5, 0, Math.PI * 2); ctx.fill()
                                                    } else if (iid === "bt") {
                                                        ctx.beginPath(); ctx.moveTo(6, 6); ctx.lineTo(14, 14); ctx.lineTo(10, 18); ctx.lineTo(10, 2); ctx.lineTo(14, 6); ctx.lineTo(6, 14); ctx.stroke()
                                                    } else if (iid === "display") {
                                                        ctx.strokeRect(2.5, 4, 10, 8)
                                                        ctx.strokeRect(7.5, 8, 10, 8)
                                                    } else if (iid === "sound") {
                                                        ctx.beginPath(); ctx.moveTo(3, 7.5); ctx.lineTo(6.5, 7.5); ctx.lineTo(10.5, 4); ctx.lineTo(10.5, 16); ctx.lineTo(6.5, 12.5); ctx.lineTo(3, 12.5); ctx.closePath(); ctx.fill()
                                                        ctx.beginPath(); ctx.arc(10.5, 10, 4.5, -Math.PI * 0.35, Math.PI * 0.35); ctx.stroke()
                                                    } else if (iid === "perf") {
                                                        ctx.beginPath(); ctx.moveTo(11, 2.5); ctx.lineTo(5, 11); ctx.lineTo(10, 11); ctx.lineTo(9, 17.5); ctx.lineTo(15, 9); ctx.lineTo(10, 9); ctx.closePath(); ctx.fill()
                                                    } else if (iid === "style") {
                                                        ctx.beginPath(); ctx.arc(10, 10, 6.5, 0, Math.PI * 2); ctx.stroke()
                                                        ctx.beginPath(); ctx.arc(7.5, 8.5, 1.2, 0, Math.PI * 2); ctx.fill()
                                                        ctx.beginPath(); ctx.arc(12.5, 8.5, 1.2, 0, Math.PI * 2); ctx.fill()
                                                        ctx.beginPath(); ctx.arc(10, 13, 1.2, 0, Math.PI * 2); ctx.fill()
                                                    } else if (iid === "battery") {
                                                        ctx.strokeRect(2.5, 6.5, 13, 7)
                                                        ctx.fillRect(16, 8.5, 1.8, 3)
                                                        ctx.fillRect(4.5, 8.5, 8.5, 3)
                                                    } else if (iid === "storage") {
                                                        ctx.strokeRect(3, 5, 14, 10)
                                                        ctx.beginPath(); ctx.moveTo(3, 11); ctx.lineTo(17, 11); ctx.stroke()
                                                        ctx.beginPath(); ctx.arc(14, 13, 1, 0, Math.PI * 2); ctx.fill()
                                                    } else if (iid === "apps") {
                                                        ctx.fillRect(3.5, 3.5, 5.5, 5.5); ctx.fillRect(11, 3.5, 5.5, 5.5)
                                                        ctx.fillRect(3.5, 11, 5.5, 5.5); ctx.fillRect(11, 11, 5.5, 5.5)
                                                    } else if (iid === "gestures") {
                                                        ctx.strokeRect(4, 2.5, 12, 15)
                                                        ctx.beginPath(); ctx.moveTo(7, 14.5); ctx.lineTo(13, 14.5); ctx.stroke()
                                                    } else if (iid === "gaming") {
                                                        ctx.strokeRect(3, 6, 14, 8)
                                                        ctx.beginPath(); ctx.moveTo(6.5, 8.5); ctx.lineTo(6.5, 11.5); ctx.stroke()
                                                        ctx.beginPath(); ctx.moveTo(5, 10); ctx.lineTo(8, 10); ctx.stroke()
                                                        ctx.beginPath(); ctx.arc(13.5, 9, 1, 0, Math.PI * 2); ctx.fill()
                                                        ctx.beginPath(); ctx.arc(12, 11, 1, 0, Math.PI * 2); ctx.fill()
                                                    } else if (iid === "diag") {
                                                        ctx.beginPath(); ctx.moveTo(2, 10); ctx.lineTo(6, 10); ctx.lineTo(8, 4.5); ctx.lineTo(12, 15.5); ctx.lineTo(14, 10); ctx.lineTo(18, 10); ctx.stroke()
                                                    } else if (iid === "security") {
                                                        ctx.beginPath(); ctx.moveTo(10, 3); ctx.lineTo(16, 6); ctx.lineTo(16, 10.5); ctx.quadraticCurveTo(16, 15, 10, 17); ctx.quadraticCurveTo(4, 15, 4, 10.5); ctx.lineTo(4, 6); ctx.closePath(); ctx.stroke()
                                                    } else if (iid === "notif") {
                                                        ctx.beginPath(); ctx.arc(10, 9, 4.5, Math.PI, 0); ctx.lineTo(15.5, 13.5); ctx.lineTo(4.5, 13.5); ctx.closePath(); ctx.stroke()
                                                        ctx.beginPath(); ctx.arc(10, 15.5, 1.4, 0, Math.PI * 2); ctx.fill()
                                                    } else if (iid === "updates") {
                                                        ctx.beginPath(); ctx.arc(10, 10, 6.2, -Math.PI * 0.1, Math.PI * 1.5); ctx.stroke()
                                                        ctx.beginPath(); ctx.moveTo(10, 2.5); ctx.lineTo(13, 4.8); ctx.lineTo(10, 7); ctx.stroke()
                                                    } else {
                                                        ctx.beginPath(); ctx.arc(10, 10, 7, 0, Math.PI * 2); ctx.stroke()
                                                        ctx.beginPath(); ctx.moveTo(10, 9); ctx.lineTo(10, 14); ctx.stroke()
                                                        ctx.beginPath(); ctx.arc(10, 6.5, 1, 0, Math.PI * 2); ctx.fill()
                                                    }
                                                }
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Text {
                                                Layout.fillWidth: true
                                                text: sRow.modelData.title
                                                font.pixelSize: 14
                                                font.weight: Font.DemiBold
                                                color: root.ink
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: sRow.modelData.sub
                                                font.pixelSize: 11
                                                color: root.inkSub
                                                elide: Text.ElideRight
                                            }
                                        }

                                        Text {
                                            text: "›"
                                            font.pixelSize: 22
                                            color: root.inkSub
                                        }
                                    }

                                    MouseArea {
                                        id: rMa
                                        anchors.fill: parent
                                        onClicked: root.currentPage = sRow.modelData.id
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---------------- INLINE SUB-PAGES ----------------
            ColumnLayout {
                id: subCol
                visible: root.currentPage !== ""
                width: Math.min(parent.width, root.isWide ? 760 : 9999)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14

                // --- NETWORK & INTERNET (21_ajustes_red_internet_5799ac96.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "network"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: netTop.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: netTop; anchors.fill: parent; anchors.margins: 16; spacing: 14
                            RowLayout {
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    Text { text: Shell.wifiEnabled ? (Shell.wifiSsid !== "" ? Shell.wifiSsid : "Wi-Fi Enabled") : "Wi-Fi Off"; font.pixelSize: 16; font.weight: Font.Bold; color: root.ink }
                                    Text { text: "ath11k · NetworkManager"; font.pixelSize: 11; color: root.inkSub }
                                }
                                Rectangle {
                                    width: 52; height: 30; radius: 15; color: Shell.wifiEnabled ? "#00A8E8" : Theme.surfaceHigh
                                    Rectangle { width: 24; height: 24; radius: 12; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter; x: Shell.wifiEnabled ? 25 : 3; Behavior on x { NumberAnimation { duration: 140 } } }
                                    MouseArea { anchors.fill: parent; onClicked: Shell.toggleWifi() }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                Rectangle {
                                    implicitWidth: ipLbl.implicitWidth + 20; height: 28; radius: 14
                                    color: Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.68)
                                    border.width: 1; border.color: root.glassBorder
                                    Text { id: ipLbl; anchors.centerIn: parent; text: "IP: " + (Shell.wifiIp !== "" ? Shell.wifiIp : "--"); font.pixelSize: 11; font.weight: Font.DemiBold; color: root.ink }
                                }
                                Rectangle {
                                    implicitWidth: stBadge.implicitWidth + 18; height: 28; radius: 14
                                    color: Shell.wifiEnabled ? Qt.rgba(0.13,0.77,0.37,0.18) : Qt.rgba(1,1,1,0.08)
                                    border.width: 1; border.color: Shell.wifiEnabled ? "#22C55E" : root.glassBorder
                                    Text { id: stBadge; anchors.centerIn: parent; text: Shell.wifiEnabled ? "Active" : "Off"; font.pixelSize: 11; font.weight: Font.Bold; color: root.ink }
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true; height: 42; radius: 14; color: Theme.surfaceHigh
                                Text { anchors.centerIn: parent; text: "Open System Wi-Fi Manager"; font.pixelSize: 12; font.weight: Font.DemiBold; color: root.ink }
                                MouseArea { anchors.fill: parent; onClicked: Shell.openWifiSettings() }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: netBot.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: netBot; anchors.fill: parent; anchors.margins: 16; spacing: 14
                            RowLayout {
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Airplane Mode"; font.pixelSize: 14; font.weight: Font.DemiBold; color: root.ink }
                                    Text { text: "Disable all radios via nmcli"; font.pixelSize: 11; color: root.inkSub }
                                }
                                Rectangle {
                                    width: 52; height: 30; radius: 15; color: root.airplaneMode ? "#F59E0B" : Theme.surfaceHigh
                                    Rectangle { width: 24; height: 24; radius: 12; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter; x: root.airplaneMode ? 25 : 3; Behavior on x { NumberAnimation { duration: 140 } } }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            root.airplaneMode = !root.airplaneMode
                                            Shell.toggleAirplane(root.airplaneMode)
                                        }
                                    }
                                }
                            }
                            Text { text: "Mobile Data (5G/LTE): módem pendiente en mainline"; font.pixelSize: 11; color: root.inkSub }
                        }
                    }
                }

                // --- BLUETOOTH & PERIPHERALS (22_ajustes_bluetooth_perifericos_4e201e43.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "bluetooth"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: btTop.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: btTop; anchors.fill: parent; anchors.margins: 16; spacing: 12
                            RowLayout {
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    Text { text: "Bluetooth"; font.pixelSize: 16; font.weight: Font.Bold; color: root.ink }
                                    Text { text: "BlueZ · Gamepads, Audio & Input"; font.pixelSize: 11; color: root.inkSub }
                                }
                                Rectangle {
                                    width: 52; height: 30; radius: 15; color: Shell.btEnabled ? "#00A8E8" : Theme.surfaceHigh
                                    Rectangle { width: 24; height: 24; radius: 12; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter; x: Shell.btEnabled ? 25 : 3; Behavior on x { NumberAnimation { duration: 140 } } }
                                    MouseArea { anchors.fill: parent; onClicked: Shell.toggleBt() }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: btList.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: btList; anchors.fill: parent; anchors.margins: 16; spacing: 10
                            Text { text: "PAIRED DEVICES (" + Shell.btDevices.length + ")"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            Text {
                                visible: Shell.btDevices.length === 0
                                text: "No paired Bluetooth devices found"
                                font.pixelSize: 12; color: root.inkSub
                            }
                            Repeater {
                                model: Shell.btDevices
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true; spacing: 10
                                    Rectangle {
                                        width: 34; height: 34; radius: 17; color: Theme.surfaceHigh
                                        Text { anchors.centerIn: parent; text: "BT"; font.pixelSize: 10; font.weight: Font.Bold; color: root.ink }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 0
                                        Text { text: modelData.name; font.pixelSize: 13; font.weight: Font.DemiBold; color: root.ink; elide: Text.ElideRight }
                                        Text { text: modelData.mac; font.pixelSize: 10; color: root.inkSub }
                                    }
                                }
                            }
                            Rectangle {
                                Layout.topMargin: 6
                                Layout.fillWidth: true; height: 42; radius: 14; color: "#00D4FF"
                                Text { anchors.centerIn: parent; text: "Pair New Bluetooth Device"; font.pixelSize: 12; font.weight: Font.Bold; color: "#0F172A" }
                                MouseArea { anchors.fill: parent; onClicked: Shell.openBtSettings() }
                            }
                        }
                    }
                }

                // --- DISPLAY & BRIGHTNESS (28_ajustes_pantalla_y_brillo_bfa320c9.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "display"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: dTop.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: dTop; anchors.fill: parent; anchors.margins: 16; spacing: 14
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: "BRIGHTNESS"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                                Item { Layout.fillWidth: true }
                                Text { text: Shell.brightness + "%"; font.pixelSize: 13; font.weight: Font.Bold; color: root.ink }
                            }
                            Item {
                                Layout.fillWidth: true; height: 28
                                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 10; radius: 5; color: Theme.surfaceHigh }
                                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Math.max(10, parent.width * (Shell.brightness / 100.0)); height: 10; radius: 5; color: "#00A8E8" }
                                MouseArea {
                                    anchors.fill: parent
                                    onPressed: (m) => Shell.setBrightness(Math.round(m.x / width * 100))
                                    onPositionChanged: (m) => Shell.setBrightness(Math.round(m.x / width * 100))
                                }
                            }
                            Text { text: "COLOR PROFILE"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            Rectangle {
                                Layout.fillWidth: true; height: 36; radius: 18
                                color: Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.65)
                                border.width: 1; border.color: root.glassBorder
                                RowLayout {
                                    anchors.fill: parent; anchors.margins: 3; spacing: 2
                                    Repeater {
                                        model: ["Natural sRGB", "Vivid P3", "Night Light"]
                                        delegate: Rectangle {
                                            required property string modelData
                                            readonly property bool act: root.colorProfile === modelData
                                            Layout.fillWidth: true; Layout.fillHeight: true; radius: 15
                                            color: act ? "#00D4FF" : "transparent"
                                            Text { anchors.centerIn: parent; text: modelData; font.pixelSize: 11; font.weight: act ? Font.Bold : Font.Medium; color: act ? "#0F172A" : root.ink }
                                            MouseArea { anchors.fill: parent; onClicked: { root.colorProfile = modelData; root.toastRequested("Perfil visual: " + modelData) } }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: dBot.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: dBot; anchors.fill: parent; anchors.margins: 16; spacing: 14
                            RowLayout {
                                Layout.fillWidth: true
                                Text { Layout.fillWidth: true; text: "Fullscreen Mode (hide Plasma bar)"; font.pixelSize: 14; font.weight: Font.DemiBold; color: root.ink }
                                Rectangle {
                                    width: 52; height: 30; radius: 15; color: Shell.fullScreenMode ? "#00A8E8" : Theme.surfaceHigh
                                    Rectangle { width: 24; height: 24; radius: 12; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter; x: Shell.fullScreenMode ? 25 : 3; Behavior on x { NumberAnimation { duration: 140 } } }
                                    MouseArea { anchors.fill: parent; onClicked: Shell.toggleFullScreen() }
                                }
                            }
                            Text { text: "WAYLAND SCALING (KWin)"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 6
                                Repeater {
                                    model: ["100%", "125%", "150%", "175%"]
                                    delegate: Rectangle {
                                        required property string modelData
                                        readonly property bool act: root.displayScale === modelData
                                        Layout.fillWidth: true; height: 34; radius: 17
                                        color: act ? "#00D4FF" : Theme.surfaceHigh
                                        Text { anchors.centerIn: parent; text: modelData; font.pixelSize: 12; font.weight: act ? Font.Bold : Font.Medium; color: act ? "#0F172A" : root.ink }
                                        MouseArea { anchors.fill: parent; onClicked: { root.displayScale = modelData; root.toastRequested("Escala KWin: " + modelData + " (ajustes pantalla)") } }
                                    }
                                }
                            }
                        }
                    }
                }

                // --- STORAGE & PARTITIONS (23_ajustes_almacenamiento_particiones_c07fdfe7.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "storage"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: stoTop.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: stoTop; anchors.fill: parent; anchors.margins: 16; spacing: 12
                            Text { text: "STORAGE USAGE"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            Text { text: Shell.diskText; font.pixelSize: 24; font.weight: Font.Bold; color: root.ink }
                            Text { text: Shell.diskPct + "% utilized · " + Shell.fsType; font.pixelSize: 12; color: root.inkSub }
                            Item {
                                Layout.fillWidth: true; height: 22
                                Rectangle { anchors.fill: parent; radius: 11; color: Theme.surfaceHigh }
                                Rectangle {
                                    anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                    width: Math.max(22, parent.width * (Shell.diskPct / 100.0)); radius: 11
                                    color: "#0EA5E9"
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true; height: 42; radius: 14; color: Theme.surfaceHigh
                                Text { anchors.centerIn: parent; text: "Open File Manager / Disk Analyzer"; font.pixelSize: 12; font.weight: Font.DemiBold; color: root.ink }
                                MouseArea { anchors.fill: parent; onClicked: Shell.openFileManager() }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: stoBot.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: stoBot; anchors.fill: parent; anchors.margins: 16; spacing: 10
                            Text { text: "INTERNAL ROOTFS"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            Text { text: Shell.rootDevice + " (" + Shell.fsType + ")"; font.pixelSize: 14; font.weight: Font.Bold; color: root.ink }
                            Text { text: "Mount point: / · RW"; font.pixelSize: 11; color: root.inkSub }
                            Text { Layout.topMargin: 6; text: "ZRAM & SWAP"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            Text { text: Shell.swapText; font.pixelSize: 14; font.weight: Font.Bold; color: Theme.accent }
                        }
                    }
                }

                // --- SOUND / ES9218P QUAD DAC (16_ajustes_quad_dac_778a003f.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "sound"
                    Layout.fillWidth: true
                    spacing: 12

                    // Top frosted card: Engine toggle + waveform + sink
                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: dacTop.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: dacTop; anchors.fill: parent; anchors.margins: 16; spacing: 12

                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    Text { text: "Hi-Fi Quad DAC Engine"; font.pixelSize: 15; font.weight: Font.Bold; color: root.ink }
                                    Text { text: "ESS Sabre ES9218P · 3.5mm audio path"; font.pixelSize: 11; color: root.inkSub }
                                }
                                Rectangle {
                                    width: 52; height: 30; radius: 15; color: root.dacEnabled ? "#00A8E8" : Theme.surfaceHigh
                                    Rectangle { width: 24; height: 24; radius: 12; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter; x: root.dacEnabled ? 25 : 3; Behavior on x { NumberAnimation { duration: 140 } } }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            root.dacEnabled = !root.dacEnabled
                                            root.toastRequested("Preset UI guardado (driver sysfs pendiente)")
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                implicitWidth: sinkBadge.implicitWidth + 20
                                height: 26; radius: 13
                                color: Theme.dark ? Qt.rgba(0, 0.83, 1, 0.16) : Qt.rgba(0, 0.72, 0.92, 0.14)
                                border.width: 1; border.color: "#00D4FF"
                                Text {
                                    id: sinkBadge; anchors.centerIn: parent
                                    text: "Output: " + Shell.audioSink
                                    font.pixelSize: 11; font.weight: Font.DemiBold; color: root.ink
                                }
                            }

                            // Crisp cyan/coral waveform graphic
                            Canvas {
                                Layout.fillWidth: true; height: 56
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    var mid = height / 2
                                    ctx.strokeStyle = Qt.rgba(0, 0.78, 0.96, 0.35); ctx.lineWidth = 1
                                    ctx.beginPath(); ctx.moveTo(0, mid); ctx.lineTo(width, mid); ctx.stroke()
                                    for (var x = 6; x < width - 6; x += 5) {
                                        var norm = x / width
                                        var env = Math.sin(norm * Math.PI) * (0.4 + 0.6 * Math.abs(Math.sin(norm * 10.5)))
                                        var h = env * 22
                                        ctx.strokeStyle = (x % 15 === 1) ? "#FF3B6B" : "#00B8E6"
                                        ctx.lineWidth = 2
                                        ctx.beginPath(); ctx.moveTo(x, mid - h); ctx.lineTo(x, mid + h); ctx.stroke()
                                    }
                                }
                            }

                            Text {
                                text: "PipeWire & ALSA · Master volume: " + (Shell.audioMuted ? "Muted" : Shell.volume + "%")
                                font.pixelSize: 11; color: root.inkSub
                            }
                            Item {
                                Layout.fillWidth: true; height: 26
                                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 10; radius: 5; color: Theme.surfaceHigh }
                                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Shell.audioMuted ? 0 : Math.max(10, parent.width * (Shell.volume / 100.0)); height: 10; radius: 5; color: "#FF3B6B" }
                                MouseArea {
                                    anchors.fill: parent
                                    onPressed: (m) => Shell.setVolume(Math.round(m.x / width * 100))
                                    onPositionChanged: (m) => Shell.setVolume(Math.round(m.x / width * 100))
                                }
                            }
                        }
                    }

                    // Bottom frosted card: Digital Filter, Sound Preset, Channel Balance, Actions
                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: dacCtrl.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: dacCtrl; anchors.fill: parent; anchors.margins: 16; spacing: 14

                            // DIGITAL FILTER
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 6
                                Text { text: "DIGITAL FILTER"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                                Rectangle {
                                    Layout.fillWidth: true; height: 36; radius: 18
                                    color: Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.65)
                                    border.width: 1; border.color: root.glassBorder
                                    RowLayout {
                                        anchors.fill: parent; anchors.margins: 3; spacing: 2
                                        Repeater {
                                            model: ["Short Delay", "Sharp Roll-off", "Slow Roll-off"]
                                            delegate: Rectangle {
                                                required property string modelData
                                                readonly property bool act: root.dacFilter === modelData
                                                Layout.fillWidth: true; Layout.fillHeight: true; radius: 15
                                                color: act ? "#00D4FF" : "transparent"
                                                Text {
                                                    anchors.centerIn: parent; text: modelData
                                                    font.pixelSize: 11; font.weight: act ? Font.Bold : Font.Medium
                                                    color: act ? "#0F172A" : root.ink
                                                }
                                                MouseArea { anchors.fill: parent; onClicked: root.dacFilter = modelData }
                                            }
                                        }
                                    }
                                }
                            }

                            // SOUND PRESET
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 6
                                Text { text: "SOUND PRESET"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                                Flow {
                                    Layout.fillWidth: true; spacing: 8
                                    Repeater {
                                        model: ["Normal", "Enhanced", "Detailed", "Live", "Bass"]
                                        delegate: Rectangle {
                                            required property string modelData
                                            readonly property bool act: root.dacPreset === modelData
                                            implicitWidth: pLbl.implicitWidth + 24; height: 32; radius: 16
                                            color: act ? (Theme.dark ? Qt.rgba(0,0.83,1,0.20) : "#FFFFFF") : (Theme.dark ? Qt.rgba(1,1,1,0.06) : Qt.rgba(1,1,1,0.55))
                                            border.width: act ? 1.5 : 1; border.color: act ? "#00A8E8" : root.glassBorder
                                            Text { id: pLbl; anchors.centerIn: parent; text: modelData; font.pixelSize: 12; font.weight: act ? Font.Bold : Font.Medium; color: root.ink }
                                            MouseArea { anchors.fill: parent; onClicked: root.dacPreset = modelData }
                                        }
                                    }
                                }
                            }

                            // CHANNEL BALANCE
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 6
                                Text { text: "CHANNEL BALANCE"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 10
                                    Text { text: "[L]"; font.pixelSize: 12; font.weight: Font.Bold; color: root.ink }
                                    Item {
                                        Layout.fillWidth: true; height: 24
                                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: Theme.surfaceHigh }
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: ((root.dacBalance + 1.0) / 2.0) * (parent.width - 14)
                                            width: 14; height: 14; radius: 7; color: "#00A8E8"
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            onPressed: (m) => root.dacBalance = Math.max(-1, Math.min(1, (m.x / width) * 2 - 1))
                                            onPositionChanged: (m) => root.dacBalance = Math.max(-1, Math.min(1, (m.x / width) * 2 - 1))
                                        }
                                    }
                                    Text { text: "[R]"; font.pixelSize: 12; font.weight: Font.Bold; color: root.ink }
                                    Rectangle {
                                        width: 28; height: 28; radius: 14; color: Theme.surfaceHigh
                                        Text { anchors.centerIn: parent; text: "−"; font.pixelSize: 16; color: root.ink }
                                        MouseArea { anchors.fill: parent; onClicked: root.dacBalance = Math.max(-1, root.dacBalance - 0.1) }
                                    }
                                    Rectangle {
                                        width: 28; height: 28; radius: 14; color: Theme.surfaceHigh
                                        Text { anchors.centerIn: parent; text: "+"; font.pixelSize: 16; color: root.ink }
                                        MouseArea { anchors.fill: parent; onClicked: root.dacBalance = Math.min(1, root.dacBalance + 0.1) }
                                    }
                                }
                                Text {
                                    text: Math.abs(root.dacBalance) < 0.05 ? "0.0 dB · Centered" : (root.dacBalance.toFixed(1) + (root.dacBalance < 0 ? " Left" : " Right"))
                                    font.pixelSize: 11; color: root.inkSub
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                Rectangle {
                                    Layout.fillWidth: true; height: 42; radius: 14; color: Theme.accent
                                    Text { anchors.centerIn: parent; text: "Open Volume Panel"; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
                                    MouseArea { anchors.fill: parent; onClicked: root.openVolumePanel() }
                                }
                                Rectangle {
                                    Layout.fillWidth: true; height: 42; radius: 14; color: Theme.surfaceHigh
                                    Text { anchors.centerIn: parent; text: "Audio Mixer & EQ"; font.pixelSize: 12; font.weight: Font.DemiBold; color: root.ink }
                                    MouseArea { anchors.fill: parent; onClicked: Shell.openAudioMixer() }
                                }
                            }
                        }
                    }
                }

                // --- PERFORMANCE & THERMAL (18_ajustes_rendimiento_termica_fa585796.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "perf"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: pfTop.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: pfTop; anchors.fill: parent; anchors.margins: 16; spacing: 14
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: "LIVE HARDWARE TELEMETRY"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                                Item { Layout.fillWidth: true }
                                Rectangle {
                                    implicitWidth: socBadge.implicitWidth + 18; height: 24; radius: 12
                                    color: Theme.dark ? Qt.rgba(0,0.83,1,0.16) : Qt.rgba(0,0.72,0.92,0.14)
                                    border.width: 1; border.color: "#00B8E6"
                                    Text { id: socBadge; anchors.centerIn: parent; text: "SM8250 · Adreno 650"; font.pixelSize: 10; font.weight: Font.Bold; color: root.ink }
                                }
                            }

                            // 3 circular telemetry gauges (CPU Temp/Freq, RAM %, Battery %)
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                Repeater {
                                    model: [
                                        { top: "CPU · " + Shell.cpuTemp + "°C", val: Shell.cpuFreqText, pct: Math.min(100, Shell.cpuTemp), col: "#38BDF8" },
                                        { top: "RAM", val: Shell.ramPct + "%", pct: Shell.ramPct, col: "#2DD4BF" },
                                        { top: "BAT", val: Shell.batteryPct + "%", pct: Shell.batteryPct, col: "#F59E0B" }
                                    ]
                                    delegate: Item {
                                        required property var modelData
                                        Layout.fillWidth: true; height: 104
                                        Canvas {
                                            anchors.centerIn: parent; width: 92; height: 92
                                            property int p: modelData.pct
                                            property color c: modelData.col
                                            onPChanged: requestPaint()
                                            onPaint: {
                                                var ctx = getContext("2d")
                                                ctx.clearRect(0, 0, width, height)
                                                ctx.strokeStyle = Theme.dark ? Qt.rgba(1,1,1,0.12) : Qt.rgba(0,0,0,0.08); ctx.lineWidth = 7
                                                ctx.beginPath(); ctx.arc(46, 46, 39, 0, Math.PI * 2); ctx.stroke()
                                                ctx.strokeStyle = c; ctx.lineWidth = 7; ctx.lineCap = "round"
                                                ctx.beginPath(); ctx.arc(46, 46, 39, -Math.PI/2, -Math.PI/2 + Math.PI*2*(p/100.0)); ctx.stroke()
                                            }
                                        }
                                        Column {
                                            anchors.centerIn: parent; spacing: 1
                                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.top; font.pixelSize: 9; color: root.inkSub }
                                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.val; font.pixelSize: 13; font.weight: Font.Bold; color: root.ink }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: pfBot.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: pfBot; anchors.fill: parent; anchors.margins: 16; spacing: 14
                            Text { text: "SYSTEM POWER PROFILE"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            Rectangle {
                                Layout.fillWidth: true; height: 38; radius: 19
                                color: Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.65)
                                border.width: 1; border.color: root.glassBorder
                                RowLayout {
                                    anchors.fill: parent; anchors.margins: 3; spacing: 2
                                    Repeater {
                                        model: ["Battery Saver", "Balanced", "Turbo Gaming"]
                                        delegate: Rectangle {
                                            required property string modelData
                                            readonly property bool act: root.powerProfile === modelData
                                            Layout.fillWidth: true; Layout.fillHeight: true; radius: 16
                                            color: act ? "#00D4FF" : "transparent"
                                            Text { anchors.centerIn: parent; text: modelData; font.pixelSize: 11; font.weight: act ? Font.Bold : Font.Medium; color: act ? "#0F172A" : root.ink }
                                            MouseArea {
                                                anchors.fill: parent
                                                onClicked: {
                                                    root.powerProfile = modelData
                                                    root.toastRequested("Perfil UI: " + modelData + " (requiere polkit para sysfs)")
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 4
                                Text { text: "CPU FREQUENCY GOVERNOR"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                                Rectangle {
                                    Layout.fillWidth: true; height: 42; radius: 14
                                    color: Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.65)
                                    border.width: 1; border.color: root.glassBorder
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                                        Text { Layout.fillWidth: true; text: Shell.cpuGovernor + " · Active"; font.pixelSize: 13; font.weight: Font.DemiBold; color: root.ink }
                                        Text { text: "RAM: " + Shell.ramText; font.pixelSize: 11; color: root.inkSub }
                                    }
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 6
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { Layout.fillWidth: true; text: "THERMAL THROTTLING CEILING"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                                    Text { text: root.thermalCeiling + "°C"; font.pixelSize: 12; font.weight: Font.Bold; color: root.ink }
                                }
                                Item {
                                    Layout.fillWidth: true; height: 24
                                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 8; radius: 4; color: Theme.surfaceHigh }
                                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Math.max(8, parent.width * ((root.thermalCeiling - 35) / 25.0)); height: 8; radius: 4; color: "#38BDF8" }
                                    MouseArea {
                                        anchors.fill: parent
                                        onPressed: (m) => root.thermalCeiling = Math.round(35 + Math.max(0, Math.min(1, m.x / width)) * 25)
                                        onPositionChanged: (m) => root.thermalCeiling = Math.round(35 + Math.max(0, Math.min(1, m.x / width)) * 25)
                                    }
                                }
                            }
                        }
                    }
                }

                // --- HOME SCREEN & STYLE ---
                Rectangle {
                    visible: root.currentPage === "style"
                    Layout.fillWidth: true; implicitHeight: stCol.implicitHeight + 28
                    radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                    ColumnLayout {
                        id: stCol; anchors.fill: parent; anchors.margins: 16; spacing: 14
                        RowLayout {
                            Layout.fillWidth: true
                            Text { Layout.fillWidth: true; text: "Dark Mode"; font.pixelSize: 15; font.weight: Font.DemiBold; color: root.ink }
                            Rectangle {
                                width: 52; height: 30; radius: 15; color: Shell.darkMode ? Theme.accent : Theme.surfaceHigh
                                Rectangle { width: 24; height: 24; radius: 12; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter; x: Shell.darkMode ? 25 : 3; Behavior on x { NumberAnimation { duration: 140 } } }
                                MouseArea { anchors.fill: parent; onClicked: Shell.setDarkMode(!Shell.darkMode) }
                            }
                        }
                        Text { text: "Accent Color"; font.pixelSize: 13; color: root.inkSub }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 10
                            Repeater {
                                model: ["#4C8DFF", "#22C55E", "#F43F5E", "#A855F7", "#F59E0B", "#06B6D4"]
                                delegate: Rectangle {
                                    required property string modelData
                                    width: 36; height: 36; radius: 18; color: modelData
                                    border.width: Shell.accentColor.toLowerCase() === modelData.toLowerCase() ? 3 : 0
                                    border.color: root.ink
                                    MouseArea { anchors.fill: parent; onClicked: Shell.setAccent(modelData) }
                                }
                            }
                            Item { Layout.fillWidth: true }
                        }
                        Text { text: "Wallpapers (" + Shell.wallpapers.length + ")"; font.pixelSize: 14; font.weight: Font.DemiBold; color: root.ink }
                        ListView {
                            Layout.fillWidth: true; height: 136
                            orientation: ListView.Horizontal; spacing: 10; clip: true
                            model: Shell.wallpapers
                            delegate: Rectangle {
                                required property string modelData
                                width: 84; height: 128; radius: 14; color: Theme.surfaceHigh; clip: true
                                border.width: Shell.wallpaper === modelData ? 2.5 : 0; border.color: Theme.accent
                                Image { anchors.fill: parent; source: modelData; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                                MouseArea { anchors.fill: parent; onClicked: Shell.setWallpaper(modelData) }
                            }
                        }
                    }
                }

                // --- BATTERY & POWER (20_ajustes_bateria_energia_d54c6f6f.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "battery"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: batTop.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: batTop; anchors.fill: parent; anchors.margins: 16; spacing: 14
                            Text { text: "CURRENT STATUS"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }

                            // Wide gradient battery bar
                            Item {
                                Layout.fillWidth: true; height: 64
                                Rectangle {
                                    anchors.fill: parent; radius: 18
                                    color: Theme.dark ? Qt.rgba(0,0,0,0.28) : Qt.rgba(1,1,1,0.55)
                                    border.width: 1.5; border.color: root.glassBorder
                                    clip: true
                                    Rectangle {
                                        anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                        width: Math.max(24, parent.width * (Shell.batteryPct / 100.0))
                                        radius: 16
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0.0; color: "#4ADE80" }
                                            GradientStop { position: 1.0; color: "#38BDF8" }
                                        }
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        text: Shell.batteryPct + "%"
                                        font.pixelSize: 24; font.weight: Font.Bold; color: "#0F172A"
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Status"; font.pixelSize: 10; color: root.inkSub }
                                    Text { text: Shell.batteryStatus; font.pixelSize: 14; font.weight: Font.Bold; color: root.ink }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Voltage"; font.pixelSize: 10; color: root.inkSub }
                                    Text { text: Shell.batteryVoltage > 0 ? (Shell.batteryVoltage.toFixed(2) + " V") : "--"; font.pixelSize: 14; font.weight: Font.Bold; color: root.ink }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Temp"; font.pixelSize: 10; color: root.inkSub }
                                    Text { text: Shell.batteryTempC > 0 ? (Shell.batteryTempC + "°C") : (Shell.cpuTemp + "°C"); font.pixelSize: 14; font.weight: Font.Bold; color: root.ink }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: batBot.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: batBot; anchors.fill: parent; anchors.margins: 16; spacing: 14
                            Text { text: "SMART CHARGE LIMIT"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            RowLayout {
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Limit Charge to 80%"; font.pixelSize: 14; font.weight: Font.DemiBold; color: root.ink }
                                    Text { text: "Preserves long-term battery lifespan"; font.pixelSize: 11; color: root.inkSub }
                                }
                                Rectangle {
                                    width: 52; height: 30; radius: 15; color: root.limitCharge80 ? "#00A8E8" : Theme.surfaceHigh
                                    Rectangle { width: 24; height: 24; radius: 12; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter; x: root.limitCharge80 ? 25 : 3; Behavior on x { NumberAnimation { duration: 140 } } }
                                    MouseArea { anchors.fill: parent; onClicked: { root.limitCharge80 = !root.limitCharge80; root.toastRequested("Límite 80%: driver qcom-battery pendiente") } }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Bypass Charging"; font.pixelSize: 14; font.weight: Font.DemiBold; color: root.ink }
                                    Text { text: "Power SoC directly from USB-C"; font.pixelSize: 11; color: root.inkSub }
                                }
                                Rectangle {
                                    width: 52; height: 30; radius: 15; color: root.bypassCharge ? "#00A8E8" : Theme.surfaceHigh
                                    Rectangle { width: 24; height: 24; radius: 12; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter; x: root.bypassCharge ? 25 : 3; Behavior on x { NumberAnimation { duration: 140 } } }
                                    MouseArea { anchors.fill: parent; onClicked: { root.bypassCharge = !root.bypassCharge; root.toastRequested("Bypass: pendiente en driver") } }
                                }
                            }
                            Text { text: "Supply: qcom-battery (LG V60 5000 mAh Li-Po)"; font.pixelSize: 11; color: root.inkSub }
                        }
                    }
                }

                // --- APPS & SERVICES (25_ajustes_apps_y_servicios_42ddca64.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "apps"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: apCard.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: apCard; anchors.fill: parent; anchors.margins: 16; spacing: 10
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: "ACTIVE TASKS & SERVICES"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                                Item { Layout.fillWidth: true }
                                Text { text: Shell.apps.length + " apps"; font.pixelSize: 11; font.weight: Font.DemiBold; color: Theme.accent }
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 0
                                    Text { text: "v60-shell (Qt6/QML)"; font.pixelSize: 13; font.weight: Font.Bold; color: root.ink }
                                    Text { text: "Active · Native Mobile Shell"; font.pixelSize: 11; color: root.inkSub }
                                }
                                Rectangle {
                                    implicitWidth: rsLbl.implicitWidth + 20; height: 30; radius: 15; color: Theme.surfaceHigh
                                    Text { id: rsLbl; anchors.centerIn: parent; text: "Restart"; font.pixelSize: 11; font.weight: Font.Bold; color: root.ink }
                                    MouseArea { anchors.fill: parent; onClicked: Shell.restartShell() }
                                }
                            }
                            Text { visible: Shell.recentTasks.length === 0; text: "No user apps launched in this session"; font.pixelSize: 12; color: root.inkSub }
                            Repeater {
                                model: Shell.recentTasks
                                delegate: RowLayout {
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: true; spacing: 10
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 0
                                        Text { text: modelData.name; font.pixelSize: 13; font.weight: Font.DemiBold; color: root.ink; elide: Text.ElideRight }
                                        Text { text: modelData.memMb > 0 ? (modelData.memMb + " MB RAM") : "Running"; font.pixelSize: 10; color: root.inkSub }
                                    }
                                    Rectangle {
                                        implicitWidth: stpLbl.implicitWidth + 20; height: 28; radius: 14
                                        color: Qt.rgba(1, 0.23, 0.42, 0.16); border.width: 1; border.color: "#FF3B6B"
                                        Text { id: stpLbl; anchors.centerIn: parent; text: "Stop"; font.pixelSize: 11; font.weight: Font.Bold; color: "#FF3B6B" }
                                        MouseArea { anchors.fill: parent; onClicked: Shell.closeTask(index) }
                                    }
                                }
                            }
                        }
                    }
                }

                // --- GESTURES & NAVIGATION (26_ajustes_gestos_y_navegacion_5b255f91.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "gestures"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: gCard.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: gCard; anchors.fill: parent; anchors.margins: 16; spacing: 12
                            Text { text: "ACTIVE SHELL GESTURES"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            Repeater {
                                model: [
                                    { k: "Pull Down (Home)", v: "Quick Settings Shade" },
                                    { k: "Pull Up (Home)", v: "App Drawer" },
                                    { k: "Long Press Wallpaper", v: "Edit Mode (Fondos / Widgets)" },
                                    { k: "Long Press App Icon", v: "Drag to Home / Context Menu" },
                                    { k: "Swipe Up (Lock Screen)", v: "Unlock" },
                                    { k: "Bottom Bar Square", v: "Multitasking Task Switcher" }
                                ]
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Text { Layout.fillWidth: true; text: modelData.k; font.pixelSize: 13; font.weight: Font.DemiBold; color: root.ink }
                                    Text { text: modelData.v; font.pixelSize: 11; color: Theme.accent }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true; Layout.topMargin: 6
                                Text { Layout.fillWidth: true; text: "Fullscreen Mode"; font.pixelSize: 14; font.weight: Font.DemiBold; color: root.ink }
                                Rectangle {
                                    width: 52; height: 30; radius: 15; color: Shell.fullScreenMode ? "#00A8E8" : Theme.surfaceHigh
                                    Rectangle { width: 24; height: 24; radius: 12; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter; x: Shell.fullScreenMode ? 25 : 3; Behavior on x { NumberAnimation { duration: 140 } } }
                                    MouseArea { anchors.fill: parent; onClicked: Shell.toggleFullScreen() }
                                }
                            }
                        }
                    }
                }

                // --- GAMING & EMULATION (34_ajustes_gaming_y_emulacion_66ce82ff.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "gaming"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: gmTop.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: gmTop; anchors.fill: parent; anchors.margins: 16; spacing: 12
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: "GRAPHICS & TRANSLATION STACK"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                                Item { Layout.fillWidth: true }
                                Rectangle {
                                    implicitWidth: vkLbl.implicitWidth + 16; height: 24; radius: 12
                                    color: Qt.rgba(0.13,0.77,0.37,0.18); border.width: 1; border.color: "#22C55E"
                                    Text { id: vkLbl; anchors.centerIn: parent; text: "Turnip · Vulkan"; font.pixelSize: 10; font.weight: Font.Bold; color: root.ink }
                                }
                            }
                            Flow {
                                Layout.fillWidth: true; spacing: 8
                                Repeater {
                                    model: ["Box64 / Dynarec", "Adreno 650", "DXVK / VKD3D"]
                                    delegate: Rectangle {
                                        required property string modelData
                                        implicitWidth: chipLbl.implicitWidth + 18; height: 28; radius: 14
                                        color: Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.68)
                                        border.width: 1; border.color: root.glassBorder
                                        Text { id: chipLbl; anchors.centerIn: parent; text: modelData; font.pixelSize: 11; font.weight: Font.DemiBold; color: root.ink }
                                    }
                                }
                            }
                            Text { text: "GAMESCOPE UPSCALING"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            Rectangle {
                                Layout.fillWidth: true; height: 36; radius: 18
                                color: Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.65)
                                border.width: 1; border.color: root.glassBorder
                                RowLayout {
                                    anchors.fill: parent; anchors.margins: 3; spacing: 2
                                    Repeater {
                                        model: ["720p FSR", "1080p Native"]
                                        delegate: Rectangle {
                                            required property string modelData
                                            readonly property bool act: root.gamescopeMode === modelData
                                            Layout.fillWidth: true; Layout.fillHeight: true; radius: 15
                                            color: act ? "#00D4FF" : "transparent"
                                            Text { anchors.centerIn: parent; text: modelData; font.pixelSize: 12; font.weight: act ? Font.Bold : Font.Medium; color: act ? "#0F172A" : root.ink }
                                            MouseArea { anchors.fill: parent; onClicked: { root.gamescopeMode = modelData; root.toastRequested("Preset UI: " + modelData) } }
                                        }
                                    }
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true; height: 42; radius: 14; color: "#00D4FF"
                                Text { anchors.centerIn: parent; text: "Launch Steam"; font.pixelSize: 13; font.weight: Font.Bold; color: "#0F172A" }
                                MouseArea { anchors.fill: parent; onClicked: { Shell.launchApp("steam"); root.closeRequested() } }
                            }
                        }
                    }
                }

                // --- EXTERNAL DESKTOP / DP-ALT (37_ajustes_escritorio_externo_dp_alt_91c4f528.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "dpalt"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: dpCard.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: dpCard; anchors.fill: parent; anchors.margins: 16; spacing: 14
                            Text { text: "CONNECTED DISPLAY MODE"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                Rectangle {
                                    Layout.fillWidth: true; height: 64; radius: 14
                                    color: Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.68)
                                    border.width: 1; border.color: root.glassBorder
                                    Column {
                                        anchors.centerIn: parent; spacing: 2
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Phone"; font.pixelSize: 12; font.weight: Font.Bold; color: root.ink }
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "DSI-1 · 1080×2460"; font.pixelSize: 9; color: root.inkSub }
                                    }
                                }
                                Text { text: "→"; font.pixelSize: 18; color: "#00B8E6"; font.weight: Font.Bold }
                                Rectangle {
                                    Layout.fillWidth: true; height: 64; radius: 14
                                    color: Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.68)
                                    border.width: 1; border.color: root.glassBorder
                                    Column {
                                        anchors.centerIn: parent; spacing: 2
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Monitor"; font.pixelSize: 12; font.weight: Font.Bold; color: root.ink }
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "USB-C DP-Alt"; font.pixelSize: 9; color: root.inkSub }
                                    }
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true; height: 36; radius: 18
                                color: Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.65)
                                border.width: 1; border.color: root.glassBorder
                                RowLayout {
                                    anchors.fill: parent; anchors.margins: 3; spacing: 2
                                    Repeater {
                                        model: ["Extended", "Mirror", "Monitor Only"]
                                        delegate: Rectangle {
                                            required property string modelData
                                            readonly property bool act: root.dpMode === modelData
                                            Layout.fillWidth: true; Layout.fillHeight: true; radius: 15
                                            color: act ? "#00D4FF" : "transparent"
                                            Text { anchors.centerIn: parent; text: modelData; font.pixelSize: 11; font.weight: act ? Font.Bold : Font.Medium; color: act ? "#0F172A" : root.ink }
                                            MouseArea { anchors.fill: parent; onClicked: { root.dpMode = modelData; root.toastRequested("Modo DP-Alt UI: " + modelData) } }
                                        }
                                    }
                                }
                            }
                            Text {
                                text: "La disposición adaptativa 2-columnas de HomeScreen ya se activa automáticamente al conectar un monitor horizontal."
                                font.pixelSize: 11; color: root.inkSub; wrapMode: Text.WordWrap; Layout.fillWidth: true
                            }
                        }
                    }
                }

                // --- HARDWARE DIAGNOSTICS (33_ajustes_diagnostico_hardware_a12c9207.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "diag"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: dgTop.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: dgTop; anchors.fill: parent; anchors.margins: 16; spacing: 10
                            Text { text: "SUBSYSTEM HEALTH MATRIX"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            GridLayout {
                                Layout.fillWidth: true; columns: 2; rowSpacing: 8; columnSpacing: 8
                                Repeater {
                                    model: [
                                        { label: "Wi-Fi: " + (Shell.wifiEnabled ? "ON" : "OFF"), ok: Shell.wifiEnabled },
                                        { label: "Bluetooth: " + (Shell.btEnabled ? "ON" : "OFF"), ok: Shell.btEnabled },
                                        { label: "Battery: " + Shell.batteryPct + "%", ok: Shell.batteryPct > 10 },
                                        { label: "Thermal: " + Shell.cpuTemp + "°C", ok: Shell.cpuTemp < 75 },
                                        { label: "RAM: " + Shell.ramPct + "%", ok: Shell.ramPct < 90 },
                                        { label: "Storage: " + Shell.diskPct + "%", ok: Shell.diskPct < 95 }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true; height: 34; radius: 17
                                        color: Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.72)
                                        border.width: 1; border.color: modelData.ok ? "#22C55E" : "#F59E0B"
                                        RowLayout {
                                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 6
                                            Rectangle { width: 8; height: 8; radius: 4; color: modelData.ok ? "#22C55E" : "#F59E0B" }
                                            Text { text: modelData.label; font.pixelSize: 11; font.weight: Font.DemiBold; color: root.ink; elide: Text.ElideRight; Layout.fillWidth: true }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: dgLog.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: dgLog; anchors.fill: parent; anchors.margins: 16; spacing: 10
                            Text { text: "LIVE KERNEL & THERMAL LOGS"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            Rectangle {
                                Layout.fillWidth: true; height: 36; radius: 18
                                color: Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.65)
                                border.width: 1; border.color: root.glassBorder
                                RowLayout {
                                    anchors.fill: parent; anchors.margins: 3; spacing: 2
                                    Repeater {
                                        model: [
                                            { id: "thermal", label: "Thermal" },
                                            { id: "dmesg",   label: "dmesg" },
                                            { id: "journal", label: "journalctl" }
                                        ]
                                        delegate: Rectangle {
                                            required property var modelData
                                            readonly property bool act: root.diagTab === modelData.id
                                            Layout.fillWidth: true; Layout.fillHeight: true; radius: 15
                                            color: act ? "#00D4FF" : "transparent"
                                            Text { anchors.centerIn: parent; text: modelData.label; font.pixelSize: 11; font.weight: act ? Font.Bold : Font.Medium; color: act ? "#0F172A" : root.ink }
                                            MouseArea {
                                                anchors.fill: parent
                                                onClicked: {
                                                    root.diagTab = modelData.id
                                                    Shell.runDiagnostics(modelData.id)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: logTxt.implicitHeight + 20
                                radius: 14
                                color: Theme.dark ? "#0D1117" : "#F8FAFC"
                                border.width: 1; border.color: root.glassBorder
                                Text {
                                    id: logTxt
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 10
                                    text: Shell.diagLog
                                    font.family: "monospace"
                                    font.pixelSize: 10
                                    color: Theme.dark ? "#CBD5E1" : "#1E293B"
                                    wrapMode: Text.WrapAnywhere
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                Rectangle {
                                    Layout.fillWidth: true; height: 40; radius: 20; color: "#00D4FF"
                                    Text { anchors.centerIn: parent; text: "Refresh Logs"; font.pixelSize: 12; font.weight: Font.Bold; color: "#0F172A" }
                                    MouseArea { anchors.fill: parent; onClicked: Shell.runDiagnostics(root.diagTab) }
                                }
                                Rectangle {
                                    Layout.fillWidth: true; height: 40; radius: 20; color: Theme.surfaceHigh
                                    Text { anchors.centerIn: parent; text: "Export Report"; font.pixelSize: 12; font.weight: Font.DemiBold; color: root.ink }
                                    MouseArea { anchors.fill: parent; onClicked: { Shell.exportSystemReport(); root.toastRequested("Reporte guardado en Documentos") } }
                                }
                            }
                        }
                    }
                }

                // --- SECURITY & PERMISSIONS (24_ajustes_seguridad_permisos_7a461ed6.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "security"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: secCard.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: secCard; anchors.fill: parent; anchors.margins: 16; spacing: 14
                            Text { text: "SCREEN LOCK & ACCESS"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            Rectangle {
                                Layout.fillWidth: true; height: 42; radius: 14; color: "#00D4FF"
                                Text { anchors.centerIn: parent; text: "Lock Screen Now"; font.pixelSize: 13; font.weight: Font.Bold; color: "#0F172A" }
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        root.closeRequested()
                                        Shell.locked = true
                                    }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "SSH Daemon (sshd)"; font.pixelSize: 14; font.weight: Font.DemiBold; color: root.ink }
                                    Text { text: "Remote access on port 22"; font.pixelSize: 11; color: root.inkSub }
                                }
                                Rectangle {
                                    implicitWidth: sshLbl.implicitWidth + 20; height: 28; radius: 14
                                    color: Shell.sshActive ? Qt.rgba(0.13,0.77,0.37,0.18) : Qt.rgba(1,0.23,0.42,0.16)
                                    border.width: 1; border.color: Shell.sshActive ? "#22C55E" : "#FF3B6B"
                                    Text { id: sshLbl; anchors.centerIn: parent; text: Shell.sshActive ? "Active" : "Stopped"; font.pixelSize: 11; font.weight: Font.Bold; color: root.ink }
                                }
                            }
                            Text { text: "polkit / sudo: managed by Mobian system policy"; font.pixelSize: 11; color: root.inkSub }
                        }
                    }
                }

                // --- NOTIFICATIONS & DND (27_ajustes_notificaciones_dnd_79072490.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "notif"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: ntfCard.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: ntfCard; anchors.fill: parent; anchors.margins: 16; spacing: 14
                            Text { text: "DO NOT DISTURB & FOCUS"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            RowLayout {
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Do Not Disturb"; font.pixelSize: 14; font.weight: Font.DemiBold; color: root.ink }
                                    Text { text: "Mute alerts and banners"; font.pixelSize: 11; color: root.inkSub }
                                }
                                Rectangle {
                                    width: 52; height: 30; radius: 15; color: root.dndEnabled ? "#00A8E8" : Theme.surfaceHigh
                                    Rectangle { width: 24; height: 24; radius: 12; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter; x: root.dndEnabled ? 25 : 3; Behavior on x { NumberAnimation { duration: 140 } } }
                                    MouseArea { anchors.fill: parent; onClicked: { root.dndEnabled = !root.dndEnabled; Shell.setRingerMode(root.dndEnabled ? "mute" : "sound") } }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Auto-DND in Fullscreen"; font.pixelSize: 14; font.weight: Font.DemiBold; color: root.ink }
                                    Text { text: "Suppress popups while gaming"; font.pixelSize: 11; color: root.inkSub }
                                }
                                Rectangle {
                                    width: 52; height: 30; radius: 15; color: root.dndGaming ? "#00A8E8" : Theme.surfaceHigh
                                    Rectangle { width: 24; height: 24; radius: 12; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter; x: root.dndGaming ? 25 : 3; Behavior on x { NumberAnimation { duration: 140 } } }
                                    MouseArea { anchors.fill: parent; onClicked: root.dndGaming = !root.dndGaming }
                                }
                            }
                            Text { text: "LOCK SCREEN CONTENT"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            Rectangle {
                                Layout.fillWidth: true; height: 36; radius: 18
                                color: Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.65)
                                border.width: 1; border.color: root.glassBorder
                                RowLayout {
                                    anchors.fill: parent; anchors.margins: 3; spacing: 2
                                    Repeater {
                                        model: ["Show All", "Hide Sensitive", "Off"]
                                        delegate: Rectangle {
                                            required property string modelData
                                            readonly property bool act: root.lockNotifMode === modelData
                                            Layout.fillWidth: true; Layout.fillHeight: true; radius: 15
                                            color: act ? "#00D4FF" : "transparent"
                                            Text { anchors.centerIn: parent; text: modelData; font.pixelSize: 11; font.weight: act ? Font.Bold : Font.Medium; color: act ? "#0F172A" : root.ink }
                                            MouseArea { anchors.fill: parent; onClicked: root.lockNotifMode = modelData }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // --- SYSTEM & KERNEL UPDATES (29_ajustes_actualizaciones_kernel_5e533848.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "updates"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: upTop.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: upTop; anchors.fill: parent; anchors.margins: 16; spacing: 12
                            Text { text: "MAINLINE KERNEL STATUS"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            Rectangle {
                                implicitWidth: kPill.implicitWidth + 24; height: 34; radius: 17
                                color: Theme.dark ? Qt.rgba(0,0.83,1,0.16) : Qt.rgba(0,0.72,0.92,0.14)
                                border.width: 1; border.color: "#00B8E6"
                                Text { id: kPill; anchors.centerIn: parent; text: "Linux " + Shell.kernelVersion + " · sm8250-timelm"; font.pixelSize: 13; font.weight: Font.Bold; color: root.ink }
                            }
                            Text { text: "APT upgradable packages: " + Shell.aptUpdates; font.pixelSize: 13; font.weight: Font.DemiBold; color: root.ink }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                Rectangle {
                                    Layout.fillWidth: true; height: 42; radius: 21; color: "#00D4FF"
                                    Text { anchors.centerIn: parent; text: "Check APT Updates"; font.pixelSize: 12; font.weight: Font.Bold; color: "#0F172A" }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            Shell.checkAptUpdates()
                                            root.toastRequested("Paquetes actualizables: " + Shell.aptUpdates)
                                        }
                                    }
                                }
                                Rectangle {
                                    Layout.fillWidth: true; height: 42; radius: 21; color: Theme.surfaceHigh
                                    Text { anchors.centerIn: parent; text: "Run apt upgrade"; font.pixelSize: 12; font.weight: Font.DemiBold; color: root.ink }
                                    MouseArea { anchors.fill: parent; onClicked: { Shell.openAptUpgrade(); root.closeRequested() } }
                                }
                            }
                        }
                    }
                }

                // --- ABOUT DEVICE & KERNEL (19_ajustes_acerca_dispositivo_20af8c89.jpg) ---
                ColumnLayout {
                    visible: root.currentPage === "about"
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: abTop.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: abTop; anchors.fill: parent; anchors.margins: 16; spacing: 12
                            RowLayout {
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    Text { text: "LG V60 ThinQ 5G"; font.pixelSize: 22; font.weight: Font.Bold; color: root.ink }
                                    Text { text: "Qualcomm Snapdragon 865 (SM8250) · Adreno 650"; font.pixelSize: 12; color: root.inkSub }
                                }
                                Rectangle {
                                    implicitWidth: tlLbl.implicitWidth + 18; height: 26; radius: 13
                                    color: "#00B8E6"
                                    Text { id: tlLbl; anchors.centerIn: parent; text: "timelm"; font.pixelSize: 11; font.weight: Font.Bold; color: "#FFFFFF" }
                                }
                            }
                            Flow {
                                Layout.fillWidth: true; spacing: 8
                                Repeater {
                                    model: ["8 GB LPDDR5", "Storage: " + Shell.diskText, "Mainline Linux"]
                                    delegate: Rectangle {
                                        required property string modelData
                                        implicitWidth: spLbl.implicitWidth + 20; height: 30; radius: 15
                                        color: Theme.dark ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.68)
                                        border.width: 1; border.color: root.glassBorder
                                        Text { id: spLbl; anchors.centerIn: parent; text: modelData; font.pixelSize: 11; font.weight: Font.DemiBold; color: root.ink }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: abBot.implicitHeight + 28
                        radius: 24; color: root.glassBg; border.width: 1; border.color: root.glassBorder
                        ColumnLayout {
                            id: abBot; anchors.fill: parent; anchors.margins: 16; spacing: 10
                            Text { text: "SOFTWARE & MAINLINE SPECIFICATIONS"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 0.7; color: root.inkSub }
                            Repeater {
                                model: [
                                    { k: "Linux Kernel", v: Shell.kernelVersion },
                                    { k: "OS Environment", v: "Mobian / Debian · v60-shell" },
                                    { k: "Wayland Compositor", v: "KWin · Mesa Turnip" },
                                    { k: "Storage (/)", v: Shell.diskText + " (" + Shell.diskPct + "%)" },
                                    { k: "Hardware", v: "Wi-Fi 6 · BT 5.1 · Quad DAC · DP-Alt" }
                                ]
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Text { Layout.fillWidth: true; text: modelData.k; font.pixelSize: 12; color: root.inkSub }
                                    Text { text: modelData.v; font.pixelSize: 12; font.weight: Font.Bold; color: root.ink }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 10
                        Rectangle {
                            Layout.fillWidth: true; height: 44; radius: 22
                            color: root.glassBg; border.width: 1; border.color: root.glassBorder
                            Text { anchors.centerIn: parent; text: "Export dmesg Report"; font.pixelSize: 12; font.weight: Font.DemiBold; color: root.ink }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    Shell.exportSystemReport()
                                    root.toastRequested("Reporte guardado en Documentos")
                                }
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true; height: 44; radius: 22
                            color: "#00D4FF"
                            Text { anchors.centerIn: parent; text: "Linux Settings"; font.pixelSize: 12; font.weight: Font.Bold; color: "#0F172A" }
                            MouseArea { anchors.fill: parent; onClicked: Shell.openSettings() }
                        }
                    }
                }
            }
        }
    }
}
