// SPDX-FileCopyrightText: 2025 Devin Lin <devin@kde.org>
// SPDX-License-Identifier: GPL-2.0-or-later
// LG V60 ThinQ — Unified frosted-glass container for ALL Plasma KCM & V60 pages.

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Templates as T
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support

Item {
    id: root

    property var pageStack
    property Kirigami.Page page
    property bool autoDestroyPage
    property string wallpaperUrl: ""

    readonly property bool showBackButton: root.QQC2.StackView.index > 0

    Plasma5Support.DataSource {
        id: wpSrc
        engine: "executable"
        connectedSources: []
        onNewData: (src, data) => {
            const out = (data.stdout || "").trim()
            if (out.length > 0) root.wallpaperUrl = out
            disconnectSource(src)
        }
        Component.onCompleted: {
            connectSource("grep -m1 '^Image=file://' ~/.config/plasma-org.kde.plasma.mobileshell-appletsrc 2>/dev/null | cut -d= -f2-")
        }
    }

    // Real Gundam wallpaper + frosted mist behind every Plasma KCM page
    Item {
        id: v60Backdrop
        anchors.fill: parent
        z: -100

        Rectangle {
            anchors.fill: parent
            color: "#8EC5E8"
        }
        Image {
            anchors.fill: parent
            source: root.wallpaperUrl
            fillMode: Image.PreserveAspectCrop
            visible: source !== ""
        }
        // Match V60PageBase.qml transparency so the wallpaper looks identical on ALL pages
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0.90, 0.95, 1.0, 0.16)
        }
    }

    Component.onDestruction: {
        if (page && autoDestroyPage) {
            page.destroy();
        }
    }

    onPageChanged: {
        if (!page) {
            return;
        }
        page.parent = pageParent;
        page.anchors.fill = pageParent;
        page.visible = true;
    }

    ColumnLayout {
        spacing: 0
        anchors.fill: parent

        PageHeader {
            id: pageHeader
            visible: root.page ? root.page.titleDelegate : false
            titleDelegate: root.page ? root.page.titleDelegate : null
            actions: root.page ? root.page.actions : []
            showBackButton: root.showBackButton
            pageStack: root.pageStack
        }

        Item {
            id: pageParent
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Force unified light frosted Kirigami palette on every KCM underneath
            Kirigami.Theme.inherit: false
            Kirigami.Theme.colorSet: Kirigami.Theme.View
            Kirigami.Theme.backgroundColor: Qt.rgba(0.96, 0.98, 1.0, 0.80)
            Kirigami.Theme.alternateBackgroundColor: Qt.rgba(1.0, 1.0, 1.0, 0.65)
            Kirigami.Theme.textColor: "#0F172A"
            Kirigami.Theme.disabledTextColor: "#64748B"
            Kirigami.Theme.highlightColor: "#2563EB"
            Kirigami.Theme.highlightedTextColor: "#FFFFFF"
            Kirigami.Theme.activeBackgroundColor: Qt.rgba(0.15, 0.39, 0.92, 0.14)
            Kirigami.Theme.activeTextColor: "#1D4ED8"
            Kirigami.Theme.linkColor: "#0284C7"
            Kirigami.Theme.positiveTextColor: "#16A34A"
            Kirigami.Theme.neutralTextColor: "#D97706"
            Kirigami.Theme.negativeTextColor: "#DC2626"
        }
    }
}
