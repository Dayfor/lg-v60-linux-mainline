import QtQuick
import QtQuick.Layouts
import "."

Rectangle {
    id: root
    required property string widgetType
    required property int widgetIndex
    property bool editMode: false

    radius: Theme.radiusMd
    color: Qt.rgba(0.10, 0.12, 0.16, 0.78)
    border.width: editMode ? 1.5 : 1
    border.color: editMode ? Theme.accent : Qt.rgba(1, 1, 1, 0.16)
    implicitHeight: widgetType === "telemetry" ? 86 : (widgetType === "quicktools" ? 68 : 58)

    // Telemetry widget
    RowLayout {
        visible: root.widgetType === "telemetry"
        anchors.fill: parent
        anchors.leftMargin: 16; anchors.rightMargin: 16
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true; spacing: 2
            Text { text: "CPU"; font.pixelSize: 10; font.weight: Font.Bold; color: Qt.rgba(1,1,1,0.65) }
            Text { text: Shell.cpuTemp + "°C"; font.pixelSize: 18; font.weight: Font.Bold; color: Shell.cpuTemp >= 68 ? "#FF5C7A" : "#FFFFFF" }
        }
        Rectangle { width: 1; height: 36; color: Qt.rgba(1,1,1,0.14) }
        ColumnLayout {
            Layout.fillWidth: true; spacing: 2
            Text { text: "RAM"; font.pixelSize: 10; font.weight: Font.Bold; color: Qt.rgba(1,1,1,0.65) }
            Text { text: Shell.ramPct + "%"; font.pixelSize: 18; font.weight: Font.Bold; color: "#FFFFFF" }
        }
        Rectangle { width: 1; height: 36; color: Qt.rgba(1,1,1,0.14) }
        ColumnLayout {
            Layout.fillWidth: true; spacing: 2
            Text { text: Shell.charging ? "BAT ⚡" : "BAT"; font.pixelSize: 10; font.weight: Font.Bold; color: Qt.rgba(1,1,1,0.65) }
            Text { text: Shell.batteryPct + "%"; font.pixelSize: 18; font.weight: Font.Bold; color: Shell.charging ? "#4ADE80" : "#FFFFFF" }
        }
    }

    // Quick tools widget
    RowLayout {
        visible: root.widgetType === "quicktools"
        anchors.fill: parent; anchors.margins: 10; spacing: 8
        Repeater {
            model: [
                { l: ">_", c: "qmlkonsole" },
                { l: "Cam", c: "v60-camera.py" },
                { l: Shell.torchOn ? "Luz ON" : "Luz", c: "__torch__" }
            ]
            delegate: Rectangle {
                required property var modelData
                Layout.fillWidth: true; Layout.fillHeight: true; radius: 14
                color: (modelData.c === "__torch__" && Shell.torchOn) ? Theme.accent : Qt.rgba(1,1,1,0.12)
                Text { anchors.centerIn: parent; text: modelData.l; font.pixelSize: 13; font.weight: Font.Bold; color: "#FFFFFF" }
                MouseArea {
                    anchors.fill: parent
                    enabled: !root.editMode
                    onClicked: {
                        if (modelData.c === "__torch__") Shell.toggleTorch()
                        else Shell.launchApp(modelData.c)
                    }
                }
            }
        }
    }

    // Storage widget
    ColumnLayout {
        visible: root.widgetType === "storage"
        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
        anchors.topMargin: 10; anchors.bottomMargin: 10
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            Text { text: "ALMACENAMIENTO"; font.pixelSize: 10; font.weight: Font.Bold; color: Qt.rgba(1,1,1,0.70); Layout.fillWidth: true }
            Text { text: Shell.diskText; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
        }
        Rectangle {
            Layout.fillWidth: true; height: 7; radius: 3.5; color: Qt.rgba(1,1,1,0.16)
            Rectangle { width: parent.width * (Shell.diskPct / 100.0); height: parent.height; radius: 3.5; color: Theme.accent }
        }
    }

    // Greeting / Kernel widget
    RowLayout {
        visible: root.widgetType === "greeting"
        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
        Text {
            Layout.fillWidth: true
            text: "LG V60 · Linux " + Shell.kernelVersion
            font.pixelSize: 14; font.weight: Font.Bold; color: "#FFFFFF"
        }
        Text {
            text: "CPU " + Shell.cpuTemp + "°C"
            font.pixelSize: 12; font.weight: Font.DemiBold; color: Theme.accent
        }
    }

    // Edit-mode remove & reorder pill
    Rectangle {
        visible: root.editMode
        anchors.top: parent.top; anchors.right: parent.right
        anchors.topMargin: -8; anchors.rightMargin: -6
        width: 26; height: 26; radius: 13
        color: "#EF4444"
        Text { anchors.centerIn: parent; text: "−"; font.pixelSize: 16; font.weight: Font.Bold; color: "#FFFFFF" }
        MouseArea { anchors.fill: parent; onClicked: Shell.removeWidget(root.widgetIndex) }
    }
}
