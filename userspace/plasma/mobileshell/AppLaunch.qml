// SPDX-FileCopyrightText: 2023 Devin Lin <devin@kde.org>
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick

// NOTE: This is a singleton in the mobileshell library, so we need to be careful to
// make this load as fast as possible (since it may be loaded in other processes ex. lockscreen).

pragma Singleton

QtObject {
    id: root

    property var _helper: null

    function _ensureHelper() {
        if (root._helper) {
            return true;
        }
        root._helper = Qt.createQmlObject(`
            import QtQuick
            import org.kde.taskmanager as TaskManager
            import org.kde.plasma.private.mobileshell as MobileShell
            import org.kde.plasma.private.mobileshell.windowplugin as WindowPlugin

            QtObject {
                id: helper
                property var tasksModel: TaskManager.TasksModel {
                    filterByVirtualDesktop: false
                    filterByActivity: false
                    filterMinimized: false
                    filterByScreen: false
                    filterHidden: true
                    sortMode: TaskManager.TasksModel.SortLastActivated
                    groupMode: TaskManager.TasksModel.GroupDisabled
                }

                function tryActivateTask(storageId) {
                    const sid = String(storageId || "").toLowerCase();
                    if (!sid) {
                        return false;
                    }
                    const base = sid.replace(/\\.desktop$/, "");
                    const shortBase = base.indexOf(".") >= 0 ? base.split(".").pop() : base;
                    const genericSuffixes = ["browser", "app", "settings", "player", "client"];
                    const allowShort = shortBase.length >= 4 && genericSuffixes.indexOf(shortBase) === -1;
                    const count = tasksModel.rowCount();
                    for (let i = 0; i < count; i++) {
                        const idx = tasksModel.index(i, 0);
                        const isWin = tasksModel.data(idx, TaskManager.AbstractTasksModel.IsWindow);
                        if (isWin === false) {
                            continue;
                        }
                        const launcher = String(tasksModel.data(idx, TaskManager.AbstractTasksModel.LauncherUrlWithoutIcon) || "").toLowerCase();
                        const appId = String(tasksModel.data(idx, TaskManager.AbstractTasksModel.AppId) || "").toLowerCase();
                        const appBase = appId.replace(/\\.desktop$/, "");
                        const matched =
                            (launcher && (launcher.endsWith("/" + sid) || launcher === ("applications:" + sid) || launcher.endsWith(":" + sid))) ||
                            (appBase && (appBase === base || (allowShort && (appBase === shortBase || appBase.endsWith("." + shortBase)))));
                        if (matched) {
                            WindowPlugin.WindowUtil.requestShowingDesktop(false);
                            tasksModel.requestActivate(idx);
                            return true;
                        }
                    }
                    return false;
                }

                function activateFast(storageId) {
                    return WindowPlugin.WindowUtil.activateWindowByStorageId(storageId);
                }

                function run(storageId) {
                    if (WindowPlugin.WindowUtil.activateWindowByStorageId(storageId)) {
                        return;
                    }
                    if (tryActivateTask(storageId)) {
                        return;
                    }
                    MobileShell.ShellUtil.launchApp(storageId);
                }
            }
        `, root, "appLaunchHelper");
        return root._helper !== null;
    }

    /**
     * Activates an application by storage id if it is already running, or launch the application.
     */
    function launchOrActivateApp(storageId) {
        const hadHelper = root._helper !== null;
        if (!_ensureHelper()) {
            return;
        }
        if (hadHelper || root._helper.tasksModel.rowCount() > 0) {
            root._helper.run(storageId);
            return;
        }
        if (root._helper.activateFast(storageId)) {
            return;
        }
        // First invocation: let TasksModel populate existing windows over Wayland before launching
        const t = Qt.createQmlObject('import QtQuick; Timer { interval: 120; repeat: false }', root, "appLaunchTimer");
        t.triggered.connect(() => {
            root._helper.run(storageId);
            t.destroy();
        });
        t.start();
    }
}
