/*
 *  SPDX-FileCopyrightText: 2015 Marco Martin <mart@kde.org>
 *  SPDX-FileCopyrightText: 2021 Devin Lin <devin@kde.org>
 *
 *  SPDX-License-Identifier: GPL-2.0-or-later
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import QtQuick.Effects

import org.kde.kirigami as Kirigami
import org.kde.taskmanager 0.1 as TaskManager
import org.kde.kquickcontrolsaddons 2.0
import org.kde.plasma.private.mobileshell.state as MobileShellState

Item {
    id: root

    property bool shadow: false
    property color backgroundColor
    property var foregroundColorGroup

    property NavigationPanelAction leftAction
    property NavigationPanelAction middleAction
    property NavigationPanelAction rightAction

    property NavigationPanelAction leftCornerAction
    property NavigationPanelAction rightCornerAction

    property real leftPadding: 0
    property real rightPadding: 0

    property bool isVertical: false
    readonly property bool effectiveVertical: isVertical || (height > width && width > 0)

    // Personalización en vivo desde v60-nav-config.py / v60-nav-backd
    property var buttonOrder: ["tasks", "home", "back", "close"]
    property var buttonVisible: ({
        tasks: true,
        home: true,
        back: true,
        close: true,
        rotate: true,
        keyboard: true
    })

    function applyPanelLayout(p) {
        if (!p) return;
        if (p.order && p.order.length > 0) {
            root.buttonOrder = p.order;
        }
        if (p.visible) {
            root.buttonVisible = p.visible;
        }
    }

    property string _navToken: ""

    function _readNavToken(forceReload) {
        if (!forceReload && root._navToken.length > 0) {
            return root._navToken;
        }
        try {
            var r = new XMLHttpRequest();
            r.open("GET", "file:///run/user/1000/v60-nav-back.token", false);
            r.send();
            if (r.responseText) {
                root._navToken = r.responseText.trim();
            }
        } catch (e) {}
        return root._navToken;
    }

    function fetchPanelLayout(retried) {
        var tok = root._readNavToken(!!retried);
        var xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18923/panel-layout?token=" + encodeURIComponent(tok), true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 403 && !retried) {
                    root._navToken = "";
                    root.fetchPanelLayout(true);
                    return;
                }
                if (xhr.status === 200) {
                    try {
                        root.applyPanelLayout(JSON.parse(xhr.responseText));
                    } catch (e) {}
                }
            }
        };
        xhr.send();
    }

    function watchPanelLayout() {
        var tok = root._readNavToken(false);
        var xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18923/panel-watch?token=" + encodeURIComponent(tok), true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (typeof watchRestartTimer === "undefined" || !watchRestartTimer) {
                    return;
                }
                if (xhr.status === 403) {
                    root._navToken = "";
                    watchRestartTimer.interval = 200;
                } else if (xhr.status === 200) {
                    try {
                        var obj = JSON.parse(xhr.responseText);
                        if (obj && obj.panel && typeof root !== "undefined" && root) {
                            root.applyPanelLayout(obj.panel);
                        }
                    } catch (e) {}
                    watchRestartTimer.interval = 50;
                } else {
                    watchRestartTimer.interval = 2500;
                }
                watchRestartTimer.restart();
            }
        };
        xhr.send();
    }

    Timer {
        id: watchRestartTimer
        interval: 100
        repeat: false
        onTriggered: root.watchPanelLayout()
    }

    Component.onCompleted: {
        fetchPanelLayout();
        watchPanelLayout();
    }

    // drop shadow for icons
    MultiEffect {
        anchors.fill: icons
        visible: shadow
        source: icons
        blurMax: 6
        shadowEnabled: true
        shadowVerticalOffset: 1
        shadowOpacity: 0.8
    }

    // background colour
    Rectangle {
        anchors.fill: parent
        color: root.backgroundColor
    }

    Item {
        id: icons
        anchors {
            fill: parent
            topMargin: root.effectiveVertical ? root.leftPadding : 0
            bottomMargin: root.effectiveVertical ? root.rightPadding : 0
            leftMargin: root.effectiveVertical ? 0 : root.leftPadding
            rightMargin: root.effectiveVertical ? 0 : root.rightPadding
        }

        readonly property var activeOrder: {
            var res = [];
            for (var i = 0; i < root.buttonOrder.length; i++) {
                var id = root.buttonOrder[i];
                if (root.buttonVisible[id] !== false) {
                    res.push(id);
                }
            }
            return res;
        }
        readonly property int visibleCount: Math.max(1, activeOrder.length)
        readonly property real spanLength: root.effectiveVertical ? icons.height : icons.width
        readonly property real buttonLength: Math.min(Kirigami.Units.gridUnit * 8, spanLength * 0.88 / visibleCount)
        readonly property real startOffset: Math.max(0, (spanLength - visibleCount * buttonLength) / 2)
        readonly property real cornerSize: Kirigami.Units.gridUnit * 2

        function slotOf(id) {
            return activeOrder.indexOf(id);
        }

        // Botón esquina: Rotación sugerida
        NavigationPanelButton {
            id: leftCornerButton
            visible: (root.buttonVisible.rotate !== false) && (root.leftCornerAction ? root.leftCornerAction.visible : false)
            Kirigami.Theme.colorSet: root.foregroundColorGroup
            Kirigami.Theme.inherit: false
            enabled: root.leftCornerAction ? root.leftCornerAction.enabled : false
            shrinkSize: root.leftCornerAction ? root.leftCornerAction.shrinkSize : 0
            iconSource: root.leftCornerAction ? root.leftCornerAction.iconSource : ""
            x: root.effectiveVertical ? 0 : 0
            y: root.effectiveVertical ? Math.max(0, icons.height - icons.cornerSize) : 0
            width: root.effectiveVertical ? icons.width : icons.cornerSize
            height: root.effectiveVertical ? icons.cornerSize : icons.height
            onClicked: {
                if (enabled && root.leftCornerAction) {
                    root.leftCornerAction.triggered();
                }
            }
        }

        // Botón Multitarea ("tasks")
        NavigationPanelButton {
            id: leftButton
            readonly property int slot: icons.slotOf("tasks")
            visible: slot >= 0 && (root.leftAction ? root.leftAction.visible : false)
            Kirigami.Theme.colorSet: root.foregroundColorGroup
            Kirigami.Theme.inherit: false
            enabled: root.leftAction ? root.leftAction.enabled : false
            shrinkSize: root.leftAction ? root.leftAction.shrinkSize : 0
            iconSource: root.leftAction ? root.leftAction.iconSource : ""
            x: root.effectiveVertical ? 0 : (icons.startOffset + Math.max(0, slot) * icons.buttonLength)
            y: root.effectiveVertical ? (icons.startOffset + Math.max(0, slot) * icons.buttonLength) : 0
            width: root.effectiveVertical ? icons.width : icons.buttonLength
            height: root.effectiveVertical ? icons.buttonLength : icons.height
            onClicked: {
                if (enabled && root.leftAction) {
                    root.leftAction.triggered();
                }
            }
        }

        // Botón Inicio ("home")
        NavigationPanelButton {
            id: middleButton
            readonly property int slot: icons.slotOf("home")
            visible: slot >= 0 && (root.middleAction ? root.middleAction.visible : false)
            Kirigami.Theme.colorSet: root.foregroundColorGroup
            Kirigami.Theme.inherit: false
            enabled: root.middleAction ? root.middleAction.enabled : false
            shrinkSize: root.middleAction ? root.middleAction.shrinkSize : 0
            iconSource: root.middleAction ? root.middleAction.iconSource : ""
            x: root.effectiveVertical ? 0 : (icons.startOffset + Math.max(0, slot) * icons.buttonLength)
            y: root.effectiveVertical ? (icons.startOffset + Math.max(0, slot) * icons.buttonLength) : 0
            width: root.effectiveVertical ? icons.width : icons.buttonLength
            height: root.effectiveVertical ? icons.buttonLength : icons.height
            onClicked: {
                if (enabled && root.middleAction) {
                    root.middleAction.triggered();
                }
            }
        }

        // Botón Atrás ("back")
        NavigationPanelButton {
            id: backButton
            readonly property int slot: icons.slotOf("back")
            visible: slot >= 0
            Kirigami.Theme.colorSet: root.foregroundColorGroup
            Kirigami.Theme.inherit: false
            enabled: true
            shrinkSize: 0
            iconSource: "go-previous"
            x: root.effectiveVertical ? 0 : (icons.startOffset + Math.max(0, slot) * icons.buttonLength)
            y: root.effectiveVertical ? (icons.startOffset + Math.max(0, slot) * icons.buttonLength) : 0
            width: root.effectiveVertical ? icons.width : icons.buttonLength
            height: root.effectiveVertical ? icons.buttonLength : icons.height
            onClicked: {
                function sendBack(retried) {
                    var tok = root._readNavToken(!!retried);
                    var xhr = new XMLHttpRequest();
                    xhr.open("GET", "http://127.0.0.1:18923/back?token=" + encodeURIComponent(tok), true);
                    xhr.onreadystatechange = function() {
                        if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 403 && !retried) {
                            root._navToken = "";
                            sendBack(true);
                        }
                    };
                    xhr.send();
                }
                sendBack(false);
            }
        }

        // Botón Cerrar App ("close")
        NavigationPanelButton {
            id: rightButton
            readonly property int slot: icons.slotOf("close")
            visible: slot >= 0 && (root.rightAction ? root.rightAction.visible : false)
            Kirigami.Theme.colorSet: root.foregroundColorGroup
            Kirigami.Theme.inherit: false
            enabled: root.rightAction ? root.rightAction.enabled : false
            shrinkSize: root.rightAction ? root.rightAction.shrinkSize : 0
            iconSource: root.rightAction ? root.rightAction.iconSource : ""
            x: root.effectiveVertical ? 0 : (icons.startOffset + Math.max(0, slot) * icons.buttonLength)
            y: root.effectiveVertical ? (icons.startOffset + Math.max(0, slot) * icons.buttonLength) : 0
            width: root.effectiveVertical ? icons.width : icons.buttonLength
            height: root.effectiveVertical ? icons.buttonLength : icons.height
            onClicked: {
                if (enabled && root.rightAction) {
                    root.rightAction.triggered();
                }
            }
        }

        // Botón esquina: Teclado virtual
        NavigationPanelButton {
            id: rightCornerButton
            visible: (root.buttonVisible.keyboard !== false) && (root.rightCornerAction ? root.rightCornerAction.visible : false)
            Kirigami.Theme.colorSet: root.foregroundColorGroup
            Kirigami.Theme.inherit: false
            enabled: root.rightCornerAction ? root.rightCornerAction.enabled : false
            shrinkSize: root.rightCornerAction ? root.rightCornerAction.shrinkSize : 0
            iconSource: root.rightCornerAction ? root.rightCornerAction.iconSource : ""
            x: root.effectiveVertical ? 0 : Math.max(0, icons.width - icons.cornerSize)
            y: root.effectiveVertical ? 0 : 0
            width: root.effectiveVertical ? icons.width : icons.cornerSize
            height: root.effectiveVertical ? icons.cornerSize : icons.height
            onClicked: {
                if (enabled && root.rightCornerAction) {
                    root.rightCornerAction.triggered();
                }
            }
        }
    }
}
