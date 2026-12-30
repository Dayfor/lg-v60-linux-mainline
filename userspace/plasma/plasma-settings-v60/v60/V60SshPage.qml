/*
 * LG V60 ThinQ — SSH Server Settings
 * Live control and status for OpenSSH (ssh.service) with active sessions view.
 */
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support

V60PageBase {
    id: root
    pageTitle: "SSH"
    badgeText: root.sshActive ? ("Activo · Puerto " + root.sshPort) : "Detenido"
    badgeIcon: "utilities-terminal-symbolic"

    property bool sshActive: false
    property bool sshEnabled: false
    property string sshPort: "22"
    property string sshIp: "--"
    property string sshUser: "mobian"
    property var activeSessions: []
    property bool copied: false

    Plasma5Support.DataSource {
        id: sh
        engine: "executable"
        connectedSources: []
        onNewData: (src, data) => {
            const out = (data.stdout || "").trim()
            if (src.indexOf("V60_SSH_POLL") >= 0 && out.length > 0) {
                root.parsePoll(out)
            }
            disconnectSource(src)
        }
        function run(cmd) { disconnectSource(cmd); connectSource(cmd) }
        function poll() {
            const cmd = "# V60_SSH_POLL\n"
                + "ACT=$(systemctl is-active ssh 2>/dev/null || echo inactive)\n"
                + "ENA=$(systemctl is-enabled ssh 2>/dev/null || echo disabled)\n"
                + "PORT=$(grep -E '^Port ' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null | awk '{print $2; exit}')\n"
                + "[ -z \"$PORT\" ] && PORT=22\n"
                + "IP=$(ip -4 -br addr show wlp1s0 2>/dev/null | awk '{print $3}' | cut -d/ -f1)\n"
                + "[ -z \"$IP\" ] && IP=$(hostname -I 2>/dev/null | awk '{print $1}')\n"
                + "echo \"META|$ACT|$ENA|$PORT|$IP|$(whoami)\"\n"
                + "ss -tnH sport = :\"$PORT\" 2>/dev/null | awk '{print \"SESS|\"$5}'\n"
            run(cmd)
        }
    }

    function parsePoll(text) {
        const sess = []
        const lines = text.split("\n")
        for (let i = 0; i < lines.length; i++) {
            const l = lines[i].trim()
            if (l.indexOf("META|") === 0) {
                const p = l.split("|")
                if (p.length >= 6) {
                    root.sshActive = (p[1] === "active")
                    root.sshEnabled = (p[2] === "enabled")
                    root.sshPort = p[3] || "22"
                    root.sshIp = p[4] || "--"
                    root.sshUser = p[5] || "mobian"
                }
            } else if (l.indexOf("SESS|") === 0) {
                const raw = l.substring(5).replace("[::ffff:", "").replace("]", "")
                if (raw.length > 0) sess.push(raw)
            }
        }
        root.activeSessions = sess
    }

    readonly property string sshCmd: "ssh " + (root.sshPort !== "22" ? ("-p " + root.sshPort + " ") : "") + root.sshUser + "@" + root.sshIp

    Timer { interval: 3500; running: root.visible; repeat: true; triggeredOnStart: true; onTriggered: sh.poll() }
    Timer { id: rePoll; interval: 900; repeat: false; onTriggered: sh.poll() }
    Timer { id: copyReset; interval: 1800; repeat: false; onTriggered: root.copied = false }

    // === CARD 1: CONTROL DEL SERVIDOR ===
    V60GlassCard {
        contentSpacing: 0

        Controls.Label {
            Layout.fillWidth: true; Layout.bottomMargin: 6
            text: "SERVIDOR OPENSSH"
            font.pixelSize: 11; font.weight: Font.Bold; color: "#64748B"
        }

        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 56; spacing: 10
            ColumnLayout {
                Layout.fillWidth: true; spacing: 1
                Controls.Label { Layout.fillWidth: true; text: "Servidor SSH"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A" }
                Controls.Label {
                    Layout.fillWidth: true
                    text: root.sshActive ? "En ejecución (aceptando conexiones)" : "Detenido"
                    font.pixelSize: 12; color: root.sshActive ? "#15803D" : "#475569"
                }
            }
            V60Switch {
                Layout.preferredWidth: 50; Layout.preferredHeight: 28; Layout.alignment: Qt.AlignVCenter
                checked: root.sshActive
                onToggled: (val) => {
                    root.sshActive = val
                    sh.run("sudo -n /usr/bin/systemctl " + (val ? "start" : "stop") + " ssh")
                    rePoll.restart()
                }
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }

        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 56; spacing: 10
            ColumnLayout {
                Layout.fillWidth: true; spacing: 1
                Controls.Label { Layout.fillWidth: true; text: "Iniciar con el sistema"; font.pixelSize: 15; font.weight: Font.DemiBold; color: "#0F172A" }
                Controls.Label {
                    Layout.fillWidth: true
                    text: root.sshEnabled ? "Habilitado al encender el V60" : "Solo manual"
                    font.pixelSize: 12; color: "#475569"
                }
            }
            V60Switch {
                Layout.preferredWidth: 50; Layout.preferredHeight: 28; Layout.alignment: Qt.AlignVCenter
                checked: root.sshEnabled
                onToggled: (val) => {
                    root.sshEnabled = val
                    sh.run("sudo -n /usr/bin/systemctl " + (val ? "enable" : "disable") + " ssh")
                    rePoll.restart()
                }
            }
        }
    }

    // === CARD 2: DATOS DE CONEXIÓN ===
    V60GlassCard {
        contentSpacing: 0

        Controls.Label {
            Layout.fillWidth: true; Layout.bottomMargin: 6
            text: "DATOS DE CONEXIÓN"
            font.pixelSize: 11; font.weight: Font.Bold; color: "#64748B"
        }

        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 50; spacing: 8
            Controls.Label { Layout.fillWidth: true; text: "Comando"; font.pixelSize: 14; color: "#475569" }
            Controls.Label { text: root.sshCmd; font.pixelSize: 13; font.weight: Font.DemiBold; color: "#0F172A" }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }

        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 46; spacing: 8
            Controls.Label { Layout.fillWidth: true; text: "Dirección IP"; font.pixelSize: 14; color: "#475569" }
            Controls.Label { text: root.sshIp; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#0F172A" }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }

        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 46; spacing: 8
            Controls.Label { Layout.fillWidth: true; text: "Puerto"; font.pixelSize: 14; color: "#475569" }
            Controls.Label { text: root.sshPort; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#0F172A" }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }

        RowLayout {
            Layout.fillWidth: true; Layout.preferredHeight: 46; spacing: 8
            Controls.Label { Layout.fillWidth: true; text: "Usuario"; font.pixelSize: 14; color: "#475569" }
            Controls.Label { text: root.sshUser; font.pixelSize: 14; font.weight: Font.DemiBold; color: "#0F172A" }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: 8
            implicitHeight: 38
            radius: 19
            color: root.copied ? Qt.rgba(0.09, 0.64, 0.29, 0.18) : Qt.rgba(0.15, 0.39, 0.92, 0.14)
            border.width: 1
            border.color: root.copied ? "#16A34A" : "#2563EB"

            Controls.Label {
                anchors.centerIn: parent
                text: root.copied ? "Comando copiado" : "Copiar comando SSH"
                font.pixelSize: 13; font.weight: Font.DemiBold
                color: root.copied ? "#15803D" : "#1D4ED8"
            }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    sh.run("printf '%s' '" + root.sshCmd + "' | WAYLAND_DISPLAY=wayland-0 XDG_RUNTIME_DIR=/run/user/1000 wl-copy 2>/dev/null || true")
                    root.copied = true
                    copyReset.restart()
                }
            }
        }
    }

    // === CARD 3: SESIONES ACTIVAS ===
    V60GlassCard {
        contentSpacing: 0

        Controls.Label {
            Layout.fillWidth: true; Layout.bottomMargin: 6
            text: "SESIONES ACTIVAS (" + root.activeSessions.length + ")"
            font.pixelSize: 11; font.weight: Font.Bold; color: "#64748B"
        }

        Controls.Label {
            visible: root.activeSessions.length === 0
            Layout.fillWidth: true
            text: "No hay clientes SSH conectados en este momento."
            font.pixelSize: 13; color: "#64748B"
        }

        Repeater {
            model: root.activeSessions
            delegate: ColumnLayout {
                Layout.fillWidth: true; spacing: 0
                Rectangle { visible: index > 0; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(0.06, 0.14, 0.24, 0.08) }
                RowLayout {
                    Layout.fillWidth: true; Layout.preferredHeight: 44; spacing: 10
                    Kirigami.Icon { Layout.preferredWidth: 18; Layout.preferredHeight: 18; source: "network-connect-symbolic"; isMask: true; color: "#15803D" }
                    Controls.Label { Layout.fillWidth: true; text: modelData; font.pixelSize: 13; font.weight: Font.DemiBold; color: "#0F172A"; elide: Text.ElideRight }
                    Controls.Label { text: "Activa"; font.pixelSize: 11; font.weight: Font.Bold; color: "#15803D" }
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
            Controls.Label { text: "systemctl · ssh.service · ss -tn"; font.pixelSize: 11; font.weight: Font.Medium; color: "#334155" }
        }
        MouseArea { anchors.fill: parent; onClicked: sh.poll() }
    }
}
