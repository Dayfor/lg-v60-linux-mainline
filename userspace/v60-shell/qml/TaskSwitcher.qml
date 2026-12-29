import QtQuick
import QtQuick.Layouts
import "."

Item {
    id: root
    property bool isWide: false
    signal closeRequested()
    signal toastRequested(string msg)

    readonly property color glassBg: Theme.dark ? Qt.rgba(0.10, 0.13, 0.18, 0.88) : Qt.rgba(0.92, 0.96, 0.99, 0.86)
    readonly property color glassBorder: Theme.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.88)
    readonly property color ink: Theme.dark ? "#F1F5F9" : "#0F172A"
    readonly property color inkSub: Theme.dark ? "#94A3B8" : "#475569"

    // Frosted backdrop (08_multitarea_task_switcher_98dec614.jpg)
    Rectangle {
        anchors.fill: parent
        color: Theme.dark ? Qt.rgba(0.05, 0.08, 0.12, 0.80) : Qt.rgba(0.84, 0.92, 0.97, 0.72)
        MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: Theme.barHeight + 16
        anchors.bottomMargin: Theme.navHeight + 16
        spacing: 16

        // Top RAM pill + lock badge
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 20
            Layout.rightMargin: 20
            spacing: 10

            Rectangle {
                implicitWidth: ramLbl.implicitWidth + 28
                height: 36; radius: 18
                color: root.glassBg
                border.width: 1; border.color: root.glassBorder
                Text {
                    id: ramLbl
                    anchors.centerIn: parent
                    text: "RAM: " + Shell.ramText + " · " + Shell.recentTasks.length + " active tasks"
                    font.pixelSize: 12; font.weight: Font.DemiBold; color: root.ink
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                width: 36; height: 36; radius: 18
                color: root.glassBg
                border.width: 1; border.color: root.glassBorder
                Canvas {
                    anchors.centerIn: parent; width: 16; height: 16
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = root.ink; ctx.lineWidth = 1.8; ctx.lineCap = "round"
                        ctx.strokeRect(3.5, 7.5, 9, 6.5)
                        ctx.beginPath(); ctx.arc(8, 7.5, 3, Math.PI, 0); ctx.stroke()
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        root.closeRequested()
                        Shell.locked = true
                    }
                }
            }
        }

        // Empty state when no tasks have been launched in this session
        Item {
            visible: Shell.recentTasks.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 8
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "No recent apps"
                    font.pixelSize: 18; font.weight: Font.Bold; color: root.ink
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Apps launched from v60-shell will appear here"
                    font.pixelSize: 12; color: root.inkSub
                }
            }
        }

        // Horizontal carousel of active task cards
        ListView {
            id: taskList
            visible: Shell.recentTasks.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            orientation: ListView.Horizontal
            snapMode: ListView.SnapToItem
            highlightRangeMode: ListView.StrictlyEnforceRange
            spacing: 16
            leftMargin: Math.max(20, (width - cardWidth) / 2)
            rightMargin: Math.max(20, (width - cardWidth) / 2)
            clip: true
            readonly property real cardWidth: Math.min(root.width - 56, 330)
            model: Shell.recentTasks

            delegate: Rectangle {
                id: tCard
                required property var modelData
                required property int index
                width: taskList.cardWidth
                height: taskList.height - 8
                radius: 26
                color: root.glassBg
                border.width: 1.5; border.color: root.glassBorder

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 12

                    // Card header: icon + title + memory pill
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Image {
                            width: 34; height: 34
                            fillMode: Image.PreserveAspectFit
                            source: {
                                var ic = tCard.modelData.icon || ""
                                if (ic === "") return ""
                                return ic.indexOf("/") === 0 ? ("file://" + ic) : ("image://icon/" + ic)
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: tCard.modelData.name
                            font.pixelSize: 15; font.weight: Font.Bold; color: root.ink
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            visible: tCard.modelData.memMb > 0
                            implicitWidth: memLbl.implicitWidth + 16
                            height: 24; radius: 12
                            color: Theme.dark ? Qt.rgba(1,1,1,0.10) : Qt.rgba(0,0,0,0.08)
                            Text {
                                id: memLbl
                                anchors.centerIn: parent
                                text: tCard.modelData.memMb + " MB"
                                font.pixelSize: 10; font.weight: Font.DemiBold; color: root.inkSub
                            }
                        }
                    }

                    // Preview card area
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 18
                        color: Theme.dark ? "#0D1117" : "#1E293B"
                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 10
                            Image {
                                Layout.alignment: Qt.AlignHCenter
                                width: 64; height: 64
                                fillMode: Image.PreserveAspectFit
                                source: {
                                    var ic = tCard.modelData.icon || ""
                                    if (ic === "") return ""
                                    return ic.indexOf("/") === 0 ? ("file://" + ic) : ("image://icon/" + ic)
                                }
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "Tap to reopen"
                                font.pixelSize: 12; color: "#94A3B8"
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                Shell.launchApp(tCard.modelData.exec)
                                root.closeRequested()
                            }
                        }
                    }

                    // Card quick actions row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Rectangle {
                            Layout.fillWidth: true; height: 36; radius: 18
                            color: Theme.dark ? Qt.rgba(1,1,1,0.10) : Qt.rgba(1,1,1,0.75)
                            Text { anchors.centerIn: parent; text: "Close"; font.pixelSize: 12; font.weight: Font.DemiBold; color: "#FF3B6B" }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: Shell.closeTask(tCard.index)
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true; height: 36; radius: 18
                            color: Theme.dark ? Qt.rgba(1,1,1,0.10) : Qt.rgba(1,1,1,0.75)
                            Text {
                                anchors.centerIn: parent
                                text: Shell.isFavorite(tCard.modelData.name) ? "Pinned" : "Pin App"
                                font.pixelSize: 12; font.weight: Font.DemiBold; color: root.ink
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    Shell.toggleFavorite(tCard.modelData.name)
                                    root.toastRequested(tCard.modelData.name + (Shell.isFavorite(tCard.modelData.name) ? " fijada" : " quitada"))
                                }
                            }
                        }
                    }
                }
            }
        }

        // Action pills: Screenshot + Clear all
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 12

            Rectangle {
                implicitWidth: shotLbl.implicitWidth + 28
                height: 40; radius: 20
                color: root.glassBg
                border.width: 1; border.color: root.glassBorder
                Text { id: shotLbl; anchors.centerIn: parent; text: "Screenshot"; font.pixelSize: 13; font.weight: Font.DemiBold; color: root.ink }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        root.closeRequested()
                        Shell.takeScreenshot()
                        root.toastRequested("Captura guardada en Imágenes")
                    }
                }
            }

            Rectangle {
                implicitWidth: clrLbl.implicitWidth + 36
                height: 40; radius: 20
                color: "#00D4FF"
                Text { id: clrLbl; anchors.centerIn: parent; text: "Clear all"; font.pixelSize: 13; font.weight: Font.Bold; color: "#0B1220" }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        Shell.clearAllTasks()
                        root.closeRequested()
                    }
                }
            }
        }
    }
}
