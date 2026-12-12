/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * GlanceInstalledApps.qml: the installed apps a glance can show by name
 * (see GlanceCatalog.installedApps). Settings -> Glances loads this lazily,
 * only while the page is open; it has its own LauncherModel because the
 * shell's one lives in MainScreen. It updates on the model's own signals
 * and never polls.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.nemomobile.lipstick 0.1
import "../GlanceCatalog.js" as GlanceCatalog

Item {
    id: root

    // [{id, title, icon, filePath}] of every addable app.
    property var apps: []

    function refresh() {
        apps = GlanceCatalog.installedApps(launchers)
    }

    LauncherModel {
        id: launchers
    }

    Connections {
        target: launchers
        function onItemCountChanged() { root.refresh() }
        function onItemAdded() { root.refresh() }
        function onItemRemoved() { root.refresh() }
    }

    Component.onCompleted: refresh()
}
