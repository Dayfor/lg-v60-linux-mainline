/*
 * LG V60 ThinQ — Dispositivos conectados (Windows "Bluetooth & devices" style)
 * Shows ALL real connected devices across categories:
 *   1. Audio & Cameras (PipeWire / wpctl)
 *   2. Displays & External Output (DRM: DSI-1, DP-1)
 *   3. Input, Stylus, Gamepads & USB (proc/bus/input, lsusb)
 *   4. Network & Tethering Clients (ip neigh, dnsmasq.leases)
 *   5. Bluetooth Devices (BlueZ + v60-bt-router)
 *   6. Access Rules & History (MAC filter + blocked count)
 */
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.settings

V60PageBase {
    id: root
    pageTitle: "Dispositivos conectados"
    badgeText: root.totalSummary
    badgeIcon: "computer-laptop-symbolic"

    property string totalSummary: "Escaneando dispositivos..."
    property var displayItems: []
    property var audioItems: []
    property var inputItems: []
    property var usbItems: []
    property var netClients: []
    property var btDevices: []
    property bool macFilterOn: false
    property int blockedCount: 0

    Plasma5Support.DataSource {
        id: sh
        engine: "executable"
        connectedSources: []
        onNewData: (src, data) => {
            const out = (data.stdout || "").trim()
            if (src.indexOf("V60_DEV_SCAN") >= 0) {
                root.parseScan(out)
            }
            disconnectSource(src)
        }
        function run(cmd) { disconnectSource(cmd); connectSource(cmd) }
        function scan() {
            const cmd = "# V60_DEV_SCAN\n"
                + "echo '---DRM---'\n"
                + "for c in /sys/class/drm/card*-DP-* /sys/class/drm/card*-HDMI-*; do [ -f \"$c/status\" ] && [ \"$(cat \"$c/status\")\" = \"connected\" ] && echo \"$(basename \"$c\")|connected\"; done\n"
                + "echo '---AUDIO---'\n"
                + "XDG_RUNTIME_DIR=/run/user/1000 wpctl status 2>/dev/null | awk '/^Video$/{v=1;s=0;next} /^Settings$/{v=0;s=0;next} /Sinks:/{s=1;next} /Sources:/{s=2;next} /Filters:/{s=0;next} v==0 && s==1 && /[0-9]+\\./ && !/Audio Interno/ && !/Built-in Audio/{gsub(/^[ │*]+/,\"\"); print \"SINK|\"$0} v==0 && s==2 && /[0-9]+\\./ && !/Audio Interno/ && !/Built-in Audio/{gsub(/^[ │*]+/,\"\"); print \"SRC|\"$0}'\n"
                + "echo '---INPUT---'\n"
                + "grep -E '^N: Name=' /proc/bus/input/devices 2>/dev/null | cut -d'\"' -f2 | grep -viE '(dw7800|gpio-keys|pm8941|ydotoold|V60 Nav|mobian \\(MCS\\)|LG V60|LG SW42902|Headset Jack|DP0 Jack|Cover Switches)'\n"
                + "echo '---USB---'\n"
                + "lsusb 2>/dev/null | grep -v 'Linux Foundation' || true\n"
                + "echo '---NET---'\n"
                + "ip -4 neigh show 2>/dev/null | awk '$1 !~ /^127\\./ && NF>=4 {print $1\"|\"$3\"|\"$5\"|\"$NF}'\n"
                + "echo '---BT---'\n"
                + "bluetoothctl devices 2>/dev/null | while read -r _ mac name; do\n"
                + "  [ -z \"$mac\" ] && continue\n"
                + "  info=$(bluetoothctl info \"$mac\" 2>/dev/null)\n"
                + "  conn=$(echo \"$info\" | awk '/Connected:/{print $2; exit}')\n"
                + "  icon=$(echo \"$info\" | awk '/Icon:/{print $2; exit}')\n"
                + "  bat=$(echo \"$info\" | awk -F'[()]' '/Battery Percentage:/{print $2; exit}')\n"
                + "  echo \"$mac|$name|$conn|$icon|$bat\"\n"
                + "done\n"
                + "echo '---CFG---'\n"
                + "MF=0; [ -f ~/.config/v60/mac_filter_enabled ] && MF=1\n"
                + "BC=0; [ -f ~/.config/v60/blocked_macs.txt ] && BC=$(grep -cvE '^[[:space:]]*(#|$)' ~/.config/v60/blocked_macs.txt || echo 0)\n"
                + "echo \"$MF|$BC\"\n"
            run(cmd)
        }
    }

    function parseScan(text) {
        const sec = { DRM: [], AUDIO: [], INPUT: [], USB: [], NET: [], BT: [], CFG: [] }
        let cur = ""
        const lines = text.split("\n")
        for (let i = 0; i < lines.length; i++) {
            const l = lines[i].trim()
            if (l === "---DRM---") { cur = "DRM"; continue }
            if (l === "---AUDIO---") { cur = "AUDIO"; continue }
            if (l === "---INPUT---") { cur = "INPUT"; continue }
            if (l === "---USB---") { cur = "USB"; continue }
            if (l === "---NET---") { cur = "NET"; continue }
            if (l === "---BT---") { cur = "BT"; continue }
            if (l === "---CFG---") { cur = "CFG"; continue }
            if (l.length > 0 && cur.length > 0) sec[cur].push(l)
        }

        // Displays
        const displays = []
        for (let i = 0; i < sec.DRM.length; i++) {
            const p = sec.DRM[i].split("|")
            if (p.length < 2 || p[0].indexOf("Writeback") >= 0) continue
            const isConn = (p[1] === "connected")
            const label = p[0].indexOf("DSI") >= 0 ? "Pantalla interna (DSI-1)" : (p[0].indexOf("DP") >= 0 ? "Salida USB-C / DisplayPort" : p[0])
            displays.push({ name: label, status: isConn ? "Conectada" : "Desconectada", active: isConn })
        }

        // Audio & Cameras
        const audio = []
        for (let i = 0; i < sec.AUDIO.length; i++) {
            const p = sec.AUDIO[i].split("|")
            if (p.length < 2) continue
            const kind = p[0]
            const clean = p[1].replace(/^\d+\.\s*/, "")
            audio.push({
                kind: kind,
                name: clean,
                icon: kind === "SINK" ? "audio-speakers-symbolic" : (kind === "SRC" ? "audio-input-microphone-symbolic" : "camera-photo-symbolic"),
                tag: kind === "SINK" ? "Salida" : (kind === "SRC" ? "Micrófono" : "Cámara")
            })
        }

        // Input devices (touch, stylus, gamepads, keyboards, mice)
        const inputs = []
        for (let i = 0; i < sec.INPUT.length; i++) {
            const n = sec.INPUT[i]
            const nl = n.toLowerCase()
            let ic = "input-keyboard-symbolic"
            let tag = "Entrada"
            if (nl.indexOf("touch") >= 0) { ic = "input-touchscreen-symbolic"; tag = "Táctil" }
            else if (nl.indexOf("stylus") >= 0) { ic = "edit-symbolic"; tag = "Lápiz" }
            else if (nl.indexOf("xbox") >= 0 || nl.indexOf("controller") >= 0 || nl.indexOf("gamepad") >= 0) { ic = "input-gaming-symbolic"; tag = "Mando" }
            else if (nl.indexOf("mouse") >= 0) { ic = "input-mouse-symbolic"; tag = "Mouse" }
            else if (nl.indexOf("headset") >= 0 || nl.indexOf("jack") >= 0) { ic = "audio-headset-symbolic"; tag = "Puerto" }
            inputs.push({ name: n, icon: ic, tag: tag })
        }

        // USB peripherals
        const usbs = []
        for (let i = 0; i < sec.USB.length; i++) {
            const raw = sec.USB[i]
            const idx = raw.indexOf("ID ")
            usbs.push({ name: idx >= 0 ? raw.substring(idx + 13).trim() : raw })
        }

        // Network neighbors
        const nets = []
        const seen = {}
        for (let i = 0; i < sec.NET.length; i++) {
            const p = sec.NET[i].split("|")
            if (p.length < 4) continue
            const ip = p[0], dev = p[1], mac = p[2], st = p[3]
            if (st === "FAILED" || st === "INCOMPLETE" || mac.indexOf(":") < 0 || seen[ip]) continue
            seen[ip] = true
            nets.push({ ip: ip, mac: mac, iface: dev.indexOf("usb") >= 0 ? "USB RNDIS" : (dev.indexOf("wl") >= 0 ? "Wi-Fi" : dev.toUpperCase()) })
        }

        // Bluetooth
        const bts = []
        let btConn = 0
        for (let i = 0; i < sec.BT.length; i++) {
            const p = sec.BT[i].split("|")
            if (p.length < 3) continue
            const c = (p[2] === "yes")
            if (c) btConn++
            bts.push({ mac: p[0], name: p[1] || p[0], connected: c, icon: p[3] || "", battery: p[4] || "" })
        }

        if (sec.CFG.length > 0) {
            const cp = sec.CFG[0].split("|")
            if (cp.length >= 2) {
                root.macFilterOn = (cp[0] === "1")
                root.blockedCount = parseInt(cp[1]) || 0
            }
        }

        root.displayItems = displays
        root.audioItems = audio
        root.inputItems = inputs
        root.usbItems = usbs
        root.netClients = nets
        root.btDevices = bts
        root.totalSummary = (audio.length + inputs.length + usbs.length + btConn) + " dispositivos activos · " + bts.length + " BT"
    }

    function openRealKcm(id) {
        if (SettingsApp.loadModuleById(id)) {
            applicationWindow().loadActiveKCMPage()
        }
    }

    function btIconFor(iconName, devName) {
        const nl = (devName || "").toLowerCase()
        if (iconName.indexOf("audio") >= 0 || nl.indexOf("bud") >= 0 || nl.indexOf("head") >= 0 || nl.indexOf("speaker") >= 0)
            return "audio-headset-symbolic"
        if (iconName.indexOf("gaming") >= 0 || nl.indexOf("xbox") >= 0 || nl.indexOf("controller") >= 0)
            return "input-gaming-symbolic"
        if (iconName.indexOf("keyboard") >= 0) return "input-keyboard-symbolic"
        if (iconName.indexOf("mouse") >= 0) return "input-mouse-symbolic"
        return "network-bluetooth-symbolic"
    }

    Timer { interval: 5000; running: root.visible; repeat: true; triggeredOnStart: true; onTriggered: sh.scan() }
    Timer { id: reScan; interval: 1000; repeat: false; onTriggered: sh.scan() }

    // === CARD 1: AUDIO Y PANTALLAS EXTERNAS ===
    V60GlassCard {
        visible: root.displayItems.length > 0 || root.audioItems.length > 0
        contentSpacing: 0
        Controls.Label {
            Layout.fillWidth: true; Layout.bottomMargin: 6
            text: "AUDIO Y PANTALLAS EXTERNAS"
            font.pixelSize: 11; font.weight: Font.Bold; color: "#64748B"
        }

        Repeater {
            model: root.displayItems
            delegate: ColumnLayout {
                Layout.fillWidth: true; spacing: 0
                Rectangle { visible: index > 0; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }
                RowLayout {
                    Layout.fillWidth: true; Layout.preferredHeight: 46; spacing: 10
                    Kirigami.Icon { Layout.preferredWidth: 20; Layout.preferredHeight: 20; source: "video-display-symbolic"; isMask: true; color: "#2563EB" }
                    Controls.Label { Layout.fillWidth: true; text: modelData.name; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                    Rectangle {
                        implicitHeight: 22; implicitWidth: dLbl.implicitWidth + 14; radius: 11
                        color: Qt.rgba(0.09, 0.64, 0.29, 0.16)
                        Controls.Label { id: dLbl; anchors.centerIn: parent; text: modelData.status; font.pixelSize: 11; font.weight: Font.DemiBold; color: "#15803D" }
                    }
                }
            }
        }

        Repeater {
            model: root.audioItems
            delegate: ColumnLayout {
                Layout.fillWidth: true; spacing: 0
                Rectangle { visible: index > 0 || root.displayItems.length > 0; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }
                RowLayout {
                    Layout.fillWidth: true; Layout.preferredHeight: 46; spacing: 10
                    Kirigami.Icon { Layout.preferredWidth: 20; Layout.preferredHeight: 20; source: modelData.icon; isMask: true; color: "#2563EB" }
                    Controls.Label { Layout.fillWidth: true; text: modelData.name; font.pixelSize: 13; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                    Rectangle {
                        implicitHeight: 22; implicitWidth: aLbl.implicitWidth + 12; radius: 11
                        color: Qt.rgba(0.15, 0.39, 0.92, 0.12)
                        Controls.Label { id: aLbl; anchors.centerIn: parent; text: modelData.tag; font.pixelSize: 10; font.weight: Font.Bold; color: "#1D4ED8" }
                    }
                }
            }
        }
    }

    // === CARD 2: PERIFÉRICOS EXTERNOS (MANDOS, TECLADO, MOUSE, USB) ===
    V60GlassCard {
        contentSpacing: 0
        Controls.Label {
            Layout.fillWidth: true; Layout.bottomMargin: 6
            text: "MANDOS, TECLADO, MOUSE Y USB"
            font.pixelSize: 11; font.weight: Font.Bold; color: "#64748B"
        }

        Controls.Label {
            visible: root.inputItems.length === 0 && root.usbItems.length === 0
            Layout.fillWidth: true
            text: "No hay periféricos externos USB o de entrada conectados."
            font.pixelSize: 13; color: "#64748B"; wrapMode: Text.Wrap
        }

        Repeater {
            model: root.inputItems
            delegate: ColumnLayout {
                Layout.fillWidth: true; spacing: 0
                Rectangle { visible: index > 0; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }
                RowLayout {
                    Layout.fillWidth: true; Layout.preferredHeight: 44; spacing: 10
                    Kirigami.Icon { Layout.preferredWidth: 19; Layout.preferredHeight: 19; source: modelData.icon; isMask: true; color: "#2563EB" }
                    Controls.Label { Layout.fillWidth: true; text: modelData.name; font.pixelSize: 13; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                    Controls.Label { text: modelData.tag; font.pixelSize: 11; color: "#475569" }
                }
            }
        }

        Rectangle { visible: root.inputItems.length > 0 && root.usbItems.length > 0; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }
        Repeater {
            model: root.usbItems
            delegate: RowLayout {
                Layout.fillWidth: true; Layout.preferredHeight: 42; spacing: 10
                Kirigami.Icon { Layout.preferredWidth: 18; Layout.preferredHeight: 18; source: "drive-removable-media-usb-symbolic"; isMask: true; color: "#2563EB" }
                Controls.Label { Layout.fillWidth: true; text: modelData.name; font.pixelSize: 13; color: "#0F172A"; elide: Text.ElideRight }
                Controls.Label { text: "USB"; font.pixelSize: 11; font.weight: Font.Bold; color: "#2563EB" }
            }
        }
    }

    // === CARD 3: BLUETOOTH (ENLACE A BLUEZ) ===
    V60GlassCard {
        contentSpacing: 0
        Controls.Label {
            Layout.fillWidth: true; Layout.bottomMargin: 6
            text: "BLUETOOTH (CONECTADOS Y VINCULADOS)"
            font.pixelSize: 11; font.weight: Font.Bold; color: "#64748B"
        }

        Repeater {
            model: root.btDevices
            delegate: ColumnLayout {
                Layout.fillWidth: true; spacing: 0
                Rectangle { visible: index > 0; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }
                RowLayout {
                    Layout.fillWidth: true; Layout.preferredHeight: 52; spacing: 10
                    Kirigami.Icon { Layout.preferredWidth: 20; Layout.preferredHeight: 20; source: root.btIconFor(modelData.icon, modelData.name); isMask: true; color: modelData.connected ? "#2563EB" : "#475569" }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Controls.Label { Layout.fillWidth: true; text: modelData.name; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                        Controls.Label {
                            Layout.fillWidth: true
                            text: (modelData.connected ? "Conectado" : "Vinculado") + (modelData.battery.length > 0 ? (" · " + modelData.battery + "%") : "") + " · " + modelData.mac
                            font.pixelSize: 11; color: modelData.connected ? "#15803D" : "#64748B"; elide: Text.ElideRight
                        }
                    }
                    Rectangle {
                        implicitHeight: 26; implicitWidth: bLbl.implicitWidth + 16; radius: 13
                        color: modelData.connected ? Qt.rgba(0.15, 0.39, 0.92, 0.14) : Qt.rgba(0.06, 0.14, 0.24, 0.09)
                        Controls.Label { id: bLbl; anchors.centerIn: parent; text: modelData.connected ? "Desconectar" : "Conectar"; font.pixelSize: 11; font.weight: Font.DemiBold; color: modelData.connected ? "#1D4ED8" : "#0F2942" }
                        MouseArea { anchors.fill: parent; onClicked: { sh.run("bluetoothctl " + (modelData.connected ? "disconnect " : "connect ") + modelData.mac); reScan.restart() } }
                    }
                }
            }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: 44
            RowLayout {
                anchors.fill: parent; spacing: 8
                Kirigami.Icon { Layout.preferredWidth: 16; Layout.preferredHeight: 16; source: "list-add-symbolic"; isMask: true; color: "#2563EB" }
                Controls.Label { Layout.fillWidth: true; text: "Emparejar o configurar Bluetooth"; font.pixelSize: 13; font.weight: Font.DemiBold; color: "#2563EB" }
                Kirigami.Icon { Layout.preferredWidth: 16; Layout.preferredHeight: 16; source: "go-next-symbolic"; isMask: true; color: "#475569" }
            }
            MouseArea { anchors.fill: parent; onClicked: root.openRealKcm("kcm_bluetooth") }
        }
    }

    // === CARD 4: RED Y REGLAS DE ACCESO ===
    V60GlassCard {
        contentSpacing: 0
        Controls.Label {
            Layout.fillWidth: true; Layout.bottomMargin: 6
            text: "RED, ANCLAJE Y REGLAS DE ACCESO"
            font.pixelSize: 11; font.weight: Font.Bold; color: "#64748B"
        }

        Repeater {
            model: root.netClients
            delegate: ColumnLayout {
                Layout.fillWidth: true; spacing: 0
                Rectangle { visible: index > 0; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }
                RowLayout {
                    Layout.fillWidth: true; Layout.preferredHeight: 46; spacing: 10
                    Kirigami.Icon { Layout.preferredWidth: 18; Layout.preferredHeight: 18; source: "network-wireless-symbolic"; isMask: true; color: "#0F2942" }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Controls.Label { Layout.fillWidth: true; text: modelData.ip + " · " + modelData.iface; font.pixelSize: 13; font.weight: Font.DemiBold; color: "#0F172A" }
                        Controls.Label { Layout.fillWidth: true; text: "MAC: " + modelData.mac; font.pixelSize: 11; color: "#475569" }
                    }
                }
            }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }
        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 50; spacing: 10
            Controls.Label { Layout.fillWidth: true; text: "Filtro por dirección MAC"; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#0F172A" }
            V60Switch {
                Layout.preferredWidth: 50; Layout.preferredHeight: 28; Layout.alignment: Qt.AlignVCenter
                checked: root.macFilterOn
                onToggled: (val) => {
                    root.macFilterOn = val
                    sh.run("mkdir -p ~/.config/v60 && " + (val ? "touch ~/.config/v60/mac_filter_enabled" : "rm -f ~/.config/v60/mac_filter_enabled"))
                }
            }
        }
    }

    // === FOOTER REFRESH PILL ===
    Rectangle {
        Layout.fillWidth: true; implicitHeight: 36; radius: 18
        color: Qt.rgba(0.95, 0.98, 1.0, 0.80)
        border.width: 1; border.color: Qt.rgba(1.0, 1.0, 1.0, 0.92)
        RowLayout {
            anchors.centerIn: parent; spacing: 8
            Kirigami.Icon { Layout.preferredWidth: 15; Layout.preferredHeight: 15; source: "view-refresh-symbolic"; isMask: true; color: "#475569" }
            Controls.Label { text: "DRM · PipeWire · libinput · lsusb · BlueZ · ip neigh"; font.pixelSize: 11; font.weight: Font.Medium; color: "#334155" }
        }
        MouseArea { anchors.fill: parent; onClicked: sh.scan() }
    }
}
