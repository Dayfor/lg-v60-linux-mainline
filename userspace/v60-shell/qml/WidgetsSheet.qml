import QtQuick
import QtQuick.Layouts
import "."

Rectangle {
    id: root
    property bool isWide: false
    signal closeRequested()

    color: Qt.rgba(0, 0, 0, 0.72)

    MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }

    Rectangle {
        id: sheet
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.isWide ? Math.min(parent.width - 48, 560) : parent.width
        height: Math.min(parent.height * 0.76, contentCol.implicitHeight + 48)
        topLeftRadius: 28
        topRightRadius: 28
        color: Theme.surface
        border.width: 1
        border.color: Theme.outline

        // Absorb taps inside sheet
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left; anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 12; anchors.leftMargin: 18; anchors.rightMargin: 18
            spacing: 12

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 40; height: 4; radius: 2
                color: Theme.outline
            }

            RowLayout {
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: "Widgets V60"; font.pixelSize: 20; font.weight: Font.Bold; color: Theme.textPrimary }
                Rectangle {
                    width: 34; height: 34; radius: 17; color: Theme.surfaceHigh
                    Text { anchors.centerIn: parent; text: "✕"; font.pixelSize: 14; color: Theme.textPrimary }
                    MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }
                }
            }

            Text {
                text: "Activos: " + Shell.widgets.length + " · Una sola fuente de verdad (widgets.json)"
                font.pixelSize: 11; color: Theme.textSecondary
            }

            Repeater {
                model: [
                    { type: "telemetry", title: "Telemetría del sistema", desc: "CPU °C, RAM %, Batería % y almacenamiento en vivo" },
                    { type: "quicktools", title: "Accesos rápidos", desc: "Terminal, Cámara, Linterna y Ajustes en 1 toque" },
                    { type: "storage", title: "Almacenamiento", desc: "Espacio usado / total del sistema raíz (/)" },
                    { type: "greeting", title: "Saludo & Kernel", desc: "Fecha actual y versión del kernel Linux" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    height: 66
                    radius: Theme.radiusMd
                    color: Theme.surfaceHigh

                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 14; spacing: 12
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 2
                            Text { text: modelData.title; font.pixelSize: 15; font.weight: Font.DemiBold; color: Theme.textPrimary }
                            Text { text: modelData.desc; font.pixelSize: 11; color: Theme.textSecondary; elide: Text.ElideRight; Layout.fillWidth: true }
                        }
                        Rectangle {
                            width: 78; height: 34; radius: 17; color: Theme.accent
                            Text { anchors.centerIn: parent; text: "+ Añadir"; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    Shell.addWidget(modelData.type)
                                    root.closeRequested()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
