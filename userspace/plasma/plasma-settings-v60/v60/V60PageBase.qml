/*
 * LG V60 ThinQ — Shared frosted-glass page shell for native V60 settings pages.
 */
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support

Kirigami.Page {
    id: page
    titleDelegate: null
    header: null

    padding: 0
    leftPadding: 0
    rightPadding: 0
    topPadding: 0
    bottomPadding: 0

    property string pageTitle: ""
    property string badgeText: ""
    property string badgeIcon: "configure"
    property string wallpaperUrl: ""
    default property alias content: bodyCol.data

    Plasma5Support.DataSource {
        id: wpSrc
        engine: "executable"
        connectedSources: []
        onNewData: (src, data) => {
            const out = (data.stdout || "").trim()
            if (out.length > 0) page.wallpaperUrl = out
            disconnectSource(src)
        }
        Component.onCompleted: {
            connectSource("grep -m1 '^Image=file://' ~/.config/plasma-org.kde.plasma.mobileshell-appletsrc 2>/dev/null | cut -d= -f2-")
        }
    }

    background: Item {
        Rectangle {
            anchors.fill: parent
            color: "#8EC5E8"
        }
        Image {
            anchors.fill: parent
            source: page.wallpaperUrl
            fillMode: Image.PreserveAspectCrop
            visible: source !== ""
        }
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0.90, 0.95, 1.0, 0.14)
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        contentWidth: width
        contentHeight: mainCol.implicitHeight + 36
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        ColumnLayout {
            id: mainCol
            width: flick.width
            y: 12
            spacing: 12

            // Top bar with frosted Back pill
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    radius: 20
                    color: backMa.pressed ? Qt.rgba(0.86, 0.93, 1.0, 0.92) : Qt.rgba(0.95, 0.98, 1.0, 0.80)
                    border.width: 1
                    border.color: Qt.rgba(1.0, 1.0, 1.0, 0.95)

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 20; height: 20
                        source: "go-previous-symbolic"
                        isMask: true
                        color: "#0F2942"
                    }

                    MouseArea {
                        id: backMa
                        anchors.fill: parent
                        onClicked: {
                            const ps = applicationWindow().pageStack
                            if (ps && ps.depth > 1) ps.pop()
                        }
                    }
                }

                Rectangle {
                    visible: page.pageTitle.length > 0
                    implicitHeight: 40
                    implicitWidth: Math.min(titleLbl.implicitWidth + 32, mainCol.width - 52)
                    radius: 20
                    color: Qt.rgba(0.95, 0.98, 1.0, 0.84)
                    border.width: 1
                    border.color: Qt.rgba(1.0, 1.0, 1.0, 0.95)

                    Controls.Label {
                        id: titleLbl
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, parent.width - 24)
                        text: page.pageTitle
                        font.pixelSize: 20
                        font.weight: Font.Bold
                        color: "#0F2942"
                        elide: Text.ElideRight
                    }
                }
            }

            // Optional hardware badge pill
            Rectangle {
                visible: page.badgeText.length > 0
                implicitHeight: 28
                implicitWidth: badgeRow.implicitWidth + 20
                radius: 14
                color: Qt.rgba(0.95, 0.98, 1.0, 0.78)
                border.width: 1
                border.color: Qt.rgba(1.0, 1.0, 1.0, 0.92)

                RowLayout {
                    id: badgeRow
                    anchors.centerIn: parent
                    spacing: 6
                    Kirigami.Icon {
                        Layout.preferredWidth: 14; Layout.preferredHeight: 14
                        Layout.alignment: Qt.AlignVCenter
                        source: page.badgeIcon
                        isMask: page.badgeIcon.indexOf("-symbolic") >= 0
                        color: "#0F2942"
                    }
                    Controls.Label {
                        text: page.badgeText
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: "#0F2942"
                    }
                }
            }

            ColumnLayout {
                id: bodyCol
                Layout.fillWidth: true
                spacing: 12
            }
        }
    }
}
