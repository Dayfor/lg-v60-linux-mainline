/*
 * LG V60 ThinQ — Ajustes de USB (real Type-C data role + configfs gadget switcher)
 */
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support

V60PageBase {
    id: root
    pageTitle: "Ajustes de USB"
    badgeText: (root.udcState === "configured" ? ("Conectado · " + root.udcSpeed) : (root.partnerConnected ? "Cable conectado" : "Sin cable USB")) + " · " + root.modeLabel(root.activeMode)
    badgeIcon: "drive-removable-media-usb-symbolic"

    property string dataRole: "device"
    property string powerRole: "sink"
    property string activeMode: "mtp"
    property bool partnerConnected: false
    property string udcName: "a600000.usb"
    property string usbIp: ""
    property string udcState: "not attached"
    property string udcSpeed: ""
    property bool transcodeOn: false
    property bool busy: false
    property string noticeMsg: ""

    function modeLabel(m) {
        if (m === "mtp") return "Archivos"
        if (m === "rndis" || m === "ecm" || m === "ncm") return "Módem USB"
        if (m === "midi") return "MIDI"
        if (m === "ptp") return "Imágenes"
        if (m === "charge") return "Solo carga"
        return m
    }

    Plasma5Support.DataSource {
        id: sh
        engine: "executable"
        connectedSources: []
        onNewData: (src, data) => {
            const out = (data.stdout || "").trim()
            const err = (data.stderr || "").trim()
            if (src.indexOf("V60_USB_STATUS") >= 0 && out.length > 0) {
                const lines = out.split("\n")
                const p = lines[0].split("|")
                if (p.length >= 6) {
                    root.dataRole = p[0] || "device"
                    root.powerRole = p[1] || "sink"
                    root.activeMode = p[2] || "charge"
                    root.partnerConnected = (p[3] === "1")
                    root.udcName = p[4] || "a600000.usb"
                    root.usbIp = p[5] || ""
                }
                if (p.length >= 8) {
                    root.udcState = p[6] || "not attached"
                    root.udcSpeed = p[7] || ""
                }
                if (lines.length >= 2) root.transcodeOn = (lines[1].trim() === "1")
            } else if (src.indexOf("V60_USB_ROLE") >= 0) {
                if ((data["exit code"] || 0) !== 0 || err.length > 0) {
                    root.noticeMsg = "El dispositivo conectado no acepta cambiar el rol USB (I/O error / sin DR_SWAP)."
                } else {
                    root.noticeMsg = ""
                }
                sh.poll()
            }
            disconnectSource(src)
        }
        function run(cmd) { disconnectSource(cmd); connectSource(cmd) }
        function poll() {
            run("# V60_USB_STATUS\n/usr/local/bin/v60-usb-mode status 2>/dev/null\n[ -f ~/.config/v60/usb_transcode_hevc ] && echo 1 || echo 0")
        }
        function setRole(r) {
            root.busy = true
            root.noticeMsg = ""
            run("# V60_USB_ROLE\nsudo -n /usr/local/bin/v60-usb-mode role " + r)
            busyDone.restart()
            rePoll.restart()
        }
        function selectUse(id) {
            if (id === "mtp" || id === "ptp" || id === "midi") {
                root.busy = true
                root.activeMode = id
                root.noticeMsg = ""
                run("sudo -n /usr/local/bin/v60-usb-mode mode " + id)
                busyDone.restart()
                rePoll.restart()
            } else if (id === "modem") {
                root.busy = true
                root.activeMode = "rndis"
                root.noticeMsg = ""
                run("sudo -n /usr/local/bin/v60-usb-mode mode rndis")
                busyDone.restart()
                rePoll.restart()
            } else if (id === "charge") {
                root.busy = true
                root.activeMode = "charge"
                root.noticeMsg = ""
                run("sudo -n /usr/local/bin/v60-usb-mode mode charge")
                busyDone.restart()
                rePoll.restart()
            }
        }
    }

    Timer { interval: 3500; running: root.visible; repeat: true; triggeredOnStart: true; onTriggered: sh.poll() }
    Timer { id: rePoll; interval: 900; repeat: false; onTriggered: sh.poll() }
    Timer { id: busyDone; interval: 700; repeat: false; onTriggered: root.busy = false }

    // === CARD 1: USB CONTROLADO POR ===
    V60GlassCard {
        contentSpacing: 0
        Controls.Label {
            Layout.fillWidth: true; Layout.bottomMargin: 6
            text: "USB CONTROLADO POR"
            font.pixelSize: 11; font.weight: Font.Bold; color: "#64748B"
        }

        // Dispositivo conectado (Host OTG)
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: 54
            RowLayout {
                anchors.fill: parent; spacing: 12
                Rectangle {
                    Layout.preferredWidth: 20; Layout.preferredHeight: 20; radius: 10
                    color: "transparent"
                    border.width: 2
                    border.color: root.dataRole === "host" ? "#2563EB" : "#94A3B8"
                    Rectangle {
                        visible: root.dataRole === "host"
                        anchors.centerIn: parent; width: 10; height: 10; radius: 5; color: "#2563EB"
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Controls.Label { text: "Dispositivo conectado (Host OTG)"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A" }
                    Controls.Label { text: "Conectar pendrives, hubs, mandos o teclados"; font.pixelSize: 11; color: "#475569" }
                }
            }
            MouseArea { anchors.fill: parent; enabled: !root.busy; onClicked: sh.setRole("host") }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }

        // Este dispositivo (Device)
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: 54
            RowLayout {
                anchors.fill: parent; spacing: 12
                Rectangle {
                    Layout.preferredWidth: 20; Layout.preferredHeight: 20; radius: 10
                    color: "transparent"
                    border.width: 2
                    border.color: root.dataRole === "device" ? "#2563EB" : "#94A3B8"
                    Rectangle {
                        visible: root.dataRole === "device"
                        anchors.centerIn: parent; width: 10; height: 10; radius: 5; color: "#2563EB"
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Controls.Label { text: "Este dispositivo"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A" }
                    Controls.Label { text: "El PC controla el puerto USB del V60"; font.pixelSize: 11; color: "#475569" }
                }
            }
            MouseArea { anchors.fill: parent; enabled: !root.busy; onClicked: sh.setRole("device") }
        }
    }

    // === CARD 2: USAR USB PARA (orden exacto de tu imagen) ===
    V60GlassCard {
        contentSpacing: 0
        Controls.Label {
            Layout.fillWidth: true; Layout.bottomMargin: 6
            text: "Usar USB para"
            font.pixelSize: 12; font.weight: Font.Bold; color: "#475569"
        }

        Repeater {
            model: [
                { id: "mtp",    title: "Transferir archivos",     sub: "MTP · Almacenamiento V60" },
                { id: "modem",  title: "Módem USB",               sub: "RNDIS · Anclaje por cable" },
                { id: "midi",   title: "MIDI",                    sub: "Dispositivo MIDI USB (ALSA)" },
                { id: "ptp",    title: "Transferir imágenes",     sub: "PTP · Fotos y Videos" },
                { id: "charge", title: "Solo cargar el teléfono", sub: "" }
            ]
            delegate: ColumnLayout {
                Layout.fillWidth: true; spacing: 0
                readonly property bool isSelected: (modelData.id === "modem" && (root.activeMode === "rndis" || root.activeMode === "ecm" || root.activeMode === "ncm"))
                                                || (modelData.id === "charge" && root.activeMode === "charge")
                                                || (modelData.id === root.activeMode)
                Rectangle { visible: index > 0; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }
                Item {
                    Layout.fillWidth: true; Layout.preferredHeight: 54
                    RowLayout {
                        anchors.fill: parent; spacing: 12
                        Rectangle {
                            Layout.preferredWidth: 20; Layout.preferredHeight: 20; radius: 10
                            color: "transparent"
                            border.width: 2
                            border.color: isSelected ? "#2563EB" : "#94A3B8"
                            Rectangle {
                                visible: isSelected
                                anchors.centerIn: parent; width: 10; height: 10; radius: 5; color: "#2563EB"
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 1
                            Controls.Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignLeft
                                text: modelData.title
                                font.pixelSize: 15; font.weight: Font.DemiBold
                                color: "#0F172A"
                                elide: Text.ElideRight
                            }
                            Controls.Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignLeft
                                visible: modelData.sub.length > 0
                                text: modelData.sub
                                font.pixelSize: 11; color: "#64748B"; elide: Text.ElideRight
                            }
                        }
                    }
                    MouseArea { anchors.fill: parent; enabled: !root.busy; onClicked: sh.selectUse(modelData.id) }
                }
            }
        }
    }

    // === NOTICE IF MISSING COMPONENT ===
    Rectangle {
        visible: root.noticeMsg.length > 0
        Layout.fillWidth: true
        implicitHeight: noticeLbl.implicitHeight + 18
        radius: 16
        color: Qt.rgba(0.99, 0.95, 0.85, 0.92)
        border.width: 1; border.color: "#F59E0B"
        Controls.Label {
            id: noticeLbl
            anchors.fill: parent; anchors.margins: 10
            text: root.noticeMsg
            font.pixelSize: 12; color: "#78350F"; wrapMode: Text.Wrap
        }
    }

    // === CARD 3: OPCIONES DE TRANSFERENCIA DE ARCHIVOS ===
    V60GlassCard {
        contentSpacing: 0
        Controls.Label {
            Layout.fillWidth: true; Layout.bottomMargin: 6
            text: "Opciones de transferencia de archivos"
            font.pixelSize: 12; font.weight: Font.Bold; color: "#475569"
        }

        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 68; spacing: 12
            ColumnLayout {
                Layout.fillWidth: true; spacing: 2
                Controls.Label {
                    Layout.fillWidth: true
                    text: "Transcodificar vídeo exportado"
                    font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A"
                }
                Controls.Label {
                    Layout.fillWidth: true
                    text: "Convierte los vídeos HEVC al formato AVC para reproducirlos en el ordenador y en otros dispositivos."
                    font.pixelSize: 12; color: "#475569"; wrapMode: Text.Wrap
                }
            }
            V60Switch {
                Layout.preferredWidth: 50; Layout.preferredHeight: 28; Layout.alignment: Qt.AlignVCenter
                checked: root.transcodeOn
                onToggled: (val) => {
                    root.transcodeOn = val
                    sh.run("mkdir -p ~/.config/v60 && " + (val ? "touch ~/.config/v60/usb_transcode_hevc" : "rm -f ~/.config/v60/usb_transcode_hevc"))
                }
            }
        }
    }

    // === FOOTER STATUS ===
    Rectangle {
        Layout.fillWidth: true; implicitHeight: 36; radius: 18
        color: Qt.rgba(0.95, 0.98, 1.0, 0.80)
        border.width: 1; border.color: Qt.rgba(1.0, 1.0, 1.0, 0.92)
        RowLayout {
            anchors.centerIn: parent; spacing: 8
            Kirigami.Icon { Layout.preferredWidth: 15; Layout.preferredHeight: 15; source: "configure"; color: "#475569" }
            Controls.Label { text: root.udcName + " · FunctionFS activo · ffmpeg 9.1"; font.pixelSize: 11; color: "#334155" }
        }
        MouseArea { anchors.fill: parent; onClicked: sh.poll() }
    }
}
