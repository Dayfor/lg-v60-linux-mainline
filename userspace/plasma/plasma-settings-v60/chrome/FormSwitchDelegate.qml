/*
 * LG V60 ThinQ — FormSwitchDelegate override using our plush 50x28 pill switch
 * matching V60Switch.qml in Conexiones across ALL Plasma KCMs simultaneously.
 */

import QtQuick
import QtQuick.Templates as T
import QtQuick.Controls as Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

import "private" as Private

T.SwitchDelegate {
    id: root

    property string description: ""
    property Item leading: null
    property real leadingPadding: Kirigami.Units.smallSpacing
    property Item trailing: null
    property real trailingPadding: Kirigami.Units.smallSpacing

    horizontalPadding: 16
    verticalPadding: 12

    implicitWidth: contentItem.implicitWidth + leftPadding + rightPadding
    implicitHeight: Math.max(54, contentItem.implicitHeight + topPadding + bottomPadding)

    focusPolicy: Qt.StrongFocus
    hoverEnabled: !Kirigami.Settings.hasTransientTouchInput
    background: FormDelegateBackground { control: root }

    icon {
        width: Kirigami.Units.iconSizes.smallMedium
        height: Kirigami.Units.iconSizes.smallMedium
    }

    Layout.fillWidth: true

    Accessible.description: root.description
    Accessible.role: Accessible.CheckBox
    Accessible.onPressAction: switchItem.toggle()
    Accessible.onToggleAction: switchItem.toggle()

    contentItem: Private.FormDelegateLayout {
        leading: root.leading
        trailing: root.trailing
        leadingPadding: root.leadingPadding
        trailingPadding: root.trailingPadding

        Kirigami.Icon {
            visible: root.icon.name.length > 0 || root.icon.source.toString().length > 0
            source: root.icon.name.length > 0 ? root.icon.name : root.icon.source
            color: root.icon.color
            Layout.rightMargin: visible ? Private.FormCardUnits.horizontalSpacing : 0
            implicitWidth: visible ? root.icon.width : 0
            implicitHeight: visible ? root.icon.height : 0
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Private.FormCardUnits.verticalSpacing

            Controls.Label {
                Layout.fillWidth: true
                text: root.text
                font.pixelSize: 15
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                wrapMode: Text.Wrap
                maximumLineCount: 2
                color: root.enabled ? "#0F172A" : "#64748B"
                Accessible.ignored: true
            }

            Controls.Label {
                visible: root.description !== ""
                Layout.fillWidth: true
                text: root.description
                font.pixelSize: 12
                wrapMode: Text.Wrap
                color: "#475569"
                Accessible.ignored: true
            }
        }

        Controls.Switch {
            objectName: "checkControl"
            id: switchItem
            focusPolicy: Qt.NoFocus
            Layout.leftMargin: Private.FormCardUnits.horizontalSpacing
            Layout.preferredWidth: 50
            Layout.preferredHeight: 28
            Layout.alignment: Qt.AlignVCenter

            enabled: root.enabled
            checked: root.checked

            spacing: 0
            topPadding: 0
            leftPadding: 0
            rightPadding: 0
            bottomPadding: 0

            indicator: Rectangle {
                implicitWidth: 50
                implicitHeight: 28
                width: 50
                height: 28
                radius: 14
                opacity: switchItem.enabled ? 1.0 : 0.45
                color: switchItem.checked ? "#2563EB" : Qt.rgba(0.06, 0.14, 0.24, 0.18)
                border.width: 1
                border.color: switchItem.checked ? "#1D4ED8" : Qt.rgba(1.0, 1.0, 1.0, 0.65)

                Behavior on color { ColorAnimation { duration: 140 } }

                Rectangle {
                    width: 22
                    height: 22
                    radius: 11
                    y: 3
                    x: switchItem.checked ? (parent.width - width - 3) : 3
                    color: "#FFFFFF"

                    Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                }
            }

            onToggled: root.toggled()
            onClicked: root.clicked()
            onPressAndHold: root.pressAndHold()
            onDoubleClicked: root.doubleClicked()

            onCheckedChanged: {
                FormFieldHelper.setPropertyValue(root, "checked", checked);
                checked = Qt.binding(() => root.checked);
            }

            Accessible.ignored: true
        }
    }
}
