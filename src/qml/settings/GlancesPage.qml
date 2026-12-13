/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * Settings -> Glances: choose which glances and apps the glance list shows,
 * and in which order. The list is an ordered "added" list stored under
 * GlanceCatalog.listKey, the same key the glance list
 * (applauncher/006-glances.qml) reads, edited only through the shared
 * GlanceCatalog helpers so the two cannot disagree.
 *
 *   Added rows:  [handle] Title ............ [remove]
 *                drag the handle to reorder; "Reorder" swaps the remove
 *                button for up/down buttons (the fallback to dragging)
 *   Add section: every glance and installed app that is not added yet
 *
 * Every edit is saved at once (a drag when the finger lifts). Nothing here
 * polls or runs timers; the page is created when opened and destroyed when
 * closed, and it loads the launcher's app list only while it is open.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.9
import Nemo.Configuration 1.0
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import "../GlanceCatalog.js" as GlanceCatalog

Item {
    id: root
    property var pop

    // In reorder mode each row shows move arrows instead of the remove button.
    property bool reorderMode: false
    // True while a handle is held; the rows are then not rebuilt.
    property bool dragActive: false
    readonly property real rowHeight: UiScale.controlPx(44)

    // [{id, title, icon, filePath}] of the installed apps. Null until the
    // launcher has been read, so a save cannot drop apps that are installed.
    property var installedApps:
        appsLoader.item && appsLoader.item.apps.length > 0
        ? appsLoader.item.apps : null
    onInstalledAppsChanged: syncModels()

    // Set once, when the page is first shown. The installed apps and the
    // Add rows are created after that, so opening the page only costs the
    // rows that are on screen.
    property bool contentReady: false
    onVisibleChanged: {
        if (visible)
            contentReady = true
    }

    ListModel { id: addedModel }
    ListModel { id: availableModel }

    ConfigurationValue {
        id: glanceList
        key: GlanceCatalog.listKey
        defaultValue: GlanceCatalog.defaultList
        onValueChanged: root.syncModels()
    }

    Loader {
        id: appsLoader
        active: root.contentReady
        asynchronous: true
        source: "../glances/GlanceInstalledApps.qml"
    }

    function storedIds() {
        var ids = []
        for (var i = 0; i < addedModel.count; i++)
            ids.push(addedModel.get(i).glanceId)
        return ids
    }

    // Brings a model in line with `ids` in place, so the rows that stay are
    // kept and only the ones that changed are created or destroyed.
    function patchModel(model, ids) {
        for (var i = 0; i < ids.length; i++) {
            if (i >= model.count || model.get(i).glanceId !== ids[i]) {
                var from = -1
                for (var j = i + 1; from < 0 && j < model.count; j++) {
                    if (model.get(j).glanceId === ids[i])
                        from = j
                }
                if (from >= 0) {
                    model.move(from, i, 1)
                } else {
                    model.insert(i, {
                        "glanceId": ids[i],
                        "glanceTitle": GlanceCatalog.title(
                            ids[i], installedApps)
                    })
                }
            }
            // The apps can finish loading after the rows were built from ids
            // alone, so refresh any title that was a fallback.
            var title = GlanceCatalog.title(ids[i], installedApps)
            if (model.get(i).glanceTitle !== title)
                model.setProperty(i, "glanceTitle", title)
        }
        if (model.count > ids.length)
            model.remove(ids.length, model.count - ids.length)
    }

    // Brings both sections in line with the stored list.
    function syncModels() {
        if (dragActive)
            return
        patchModel(addedModel, GlanceCatalog.normalizedList(
            glanceList.value, installedApps))
        patchModel(availableModel, GlanceCatalog.availableIds(
            glanceList.value, installedApps))
    }

    function save(list) {
        if (!list)
            return
        glanceList.value = list
        syncModels()
    }

    function addGlance(glanceId) {
        save(GlanceCatalog.withAdded(
            glanceList.value, installedApps, glanceId))
    }

    function removeGlance(index) {
        if (index < 0 || index >= addedModel.count)
            return
        save(GlanceCatalog.withRemoved(
            glanceList.value, installedApps,
            addedModel.get(index).glanceId))
    }

    function moveGlance(index, delta) {
        if (index < 0 || index >= addedModel.count)
            return
        save(GlanceCatalog.movedList(
            glanceList.value, installedApps,
            addedModel.get(index).glanceId, delta))
    }

    // Live part of a drag: only the rows move; commitOrder() saves.
    function dragTo(index, target) {
        var to = Math.max(0, Math.min(addedModel.count - 1, target))
        if (index < 0 || index >= addedModel.count || to === index)
            return index
        addedModel.move(index, to, 1)
        return to
    }

    function commitOrder() {
        dragActive = false
        var ids = storedIds()
        var current = GlanceCatalog.normalizedList(
            glanceList.value, installedApps)
        if (ids.join("\n") !== current.join("\n"))
            glanceList.value = ids
        syncModels()
    }

    Component.onCompleted: syncModels()

    ListView {
        id: addedList
        objectName: "glancesList"
        anchors.fill: parent
        model: addedModel
        clip: true
        boundsBehavior: Flickable.DragOverBounds
        flickableDirection: Flickable.VerticalFlick

        // The row index under a point of the list's content.
        function rowAt(contentY) {
            var index = indexAt(width / 2, contentY)
            if (index >= 0)
                return index
            return contentY < headerItem.height ? 0 : addedModel.count - 1
        }

        header: Component {
            Item {
                width: addedList.width
                height: pageTitle.height + reorderButton.height

                AdaptiveActionButton {
                    id: reorderButton
                    objectName: "glancesReorderButton"
                    anchors {
                        top: parent.top
                        topMargin: pageTitle.height
                        left: parent.left
                        right: parent.right
                    }
                    height: implicitHeight
                    //% "Reorder"
                    text: root.reorderMode ? qsTr("Done") : qsTr("Reorder")
                    onClicked: root.reorderMode = !root.reorderMode
                }
            }
        }

        footer: Component {
            Column {
                width: addedList.width

                AdaptiveLabel {
                    objectName: "glancesAddTitle"
                    visible: availableModel.count > 0
                    width: parent.width
                    //% "Add"
                    text: qsTr("Add")
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignLeft
                    leftPadding: Dims.w(6)
                    rightPadding: Dims.w(6)
                    topPadding: Dims.h(3)
                    color: Theme.textPrimary
                    font.pixelSize: UiScale.textPx(Dims.l(4.4))
                    font.family: Theme.fontFamily
                    font.bold: true
                }

                // Each row is made asynchronously, a few at a time between
                // frames, so the rows below the screen never hold up a frame.
                Repeater {
                    model: root.contentReady ? availableModel : null

                    delegate: Loader {
                        width: addedList.width
                        height: item ? item.height : 0
                        asynchronous: true

                        sourceComponent: Item {
                            id: addRow
                            objectName: "glanceAddRow"
                            readonly property string rowGlanceId: glanceId

                            LayoutMirroring.enabled:
                                Qt.application.layoutDirection
                                === Qt.RightToLeft
                            LayoutMirroring.childrenInherit: true
                            height: Math.max(
                                root.rowHeight,
                                addTitle.implicitHeight + Dims.h(4))

                            Icon {
                                id: addIcon
                                width: Math.max(
                                    Dims.l(5), UiScale.textPx(Dims.l(5)))
                                height: width
                                anchors {
                                    left: parent.left
                                    leftMargin: Dims.w(6)
                                    verticalCenter: parent.verticalCenter
                                }
                                name: "ios-add-circle-outline"
                                color: Theme.textPrimary
                            }

                            AdaptiveLabel {
                                id: addTitle
                                anchors {
                                    left: addIcon.right
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                    leftMargin: Dims.w(3)
                                    rightMargin: Dims.w(6)
                                }
                                text: glanceTitle
                                wrapMode: Text.WordWrap
                                horizontalAlignment: Text.AlignLeft
                                color: Theme.textPrimary
                                font.pixelSize: UiScale.textPx(Dims.l(5.2))
                                font.family: Theme.fontFamily
                            }

                            MouseArea {
                                objectName: "glanceAdd"
                                anchors.fill: parent
                                onClicked: root.addGlance(addRow.rowGlanceId)
                            }
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: Dims.h(12)
                }
            }
        }

        delegate: Item {
            id: row
            objectName: "glanceSettingsRow"
            readonly property int rowIndex: index
            property bool held: false
            // The pointer, in the list's content, while the handle is held.
            property real pointerY: 0
            property real grabOffset: 0

            LayoutMirroring.enabled:
                Qt.application.layoutDirection === Qt.RightToLeft
            LayoutMirroring.childrenInherit: true
            width: addedList.width
            height: Math.max(
                root.rowHeight, rowTitle.implicitHeight + Dims.h(4))
            z: held ? 2 : 1
            // The held row follows the finger while its place in the list
            // is the row under it.
            transform: Translate {
                y: row.held ? row.pointerY - row.grabOffset - row.y : 0
            }

            Rectangle {
                anchors.fill: parent
                visible: row.held
                color: Theme.menuHighlightColor
            }

            Item {
                id: handle
                width: Math.min(root.rowHeight, Dims.w(14))
                height: parent.height
                anchors {
                    left: parent.left
                    leftMargin: Dims.w(2)
                }

                Icon {
                    width: Math.max(Dims.l(5), UiScale.textPx(Dims.l(5)))
                    height: width
                    anchors.centerIn: parent
                    name: "ios-reorder"
                    color: Theme.textPrimary
                }

                MouseArea {
                    objectName: "glanceDragHandle"
                    anchors.fill: parent
                    preventStealing: true

                    function pointerInList(mouse) {
                        return mapToItem(
                            addedList.contentItem, mouse.x, mouse.y).y
                    }

                    onPressed: {
                        root.dragActive = true
                        row.grabOffset = pointerInList(mouse) - row.y
                        row.pointerY = pointerInList(mouse)
                        row.held = true
                    }
                    onPositionChanged: {
                        if (!row.held)
                            return
                        row.pointerY = pointerInList(mouse)
                        root.dragTo(
                            row.rowIndex,
                            addedList.rowAt(row.pointerY - row.grabOffset
                                            + row.height / 2))
                    }
                    onReleased: {
                        row.held = false
                        root.commitOrder()
                    }
                    onCanceled: {
                        row.held = false
                        root.commitOrder()
                    }
                }
            }

            AdaptiveLabel {
                id: rowTitle
                anchors {
                    left: handle.right
                    right: controls.left
                    verticalCenter: parent.verticalCenter
                    leftMargin: Dims.w(1)
                    rightMargin: Dims.w(2)
                }
                text: glanceTitle
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignLeft
                color: Theme.textPrimary
                font.pixelSize: UiScale.textPx(Dims.l(5.2))
                font.family: Theme.fontFamily
            }

            Row {
                id: controls
                anchors {
                    right: parent.right
                    rightMargin: Dims.w(3)
                    verticalCenter: parent.verticalCenter
                }

                Item {
                    visible: !root.reorderMode
                    width: Math.min(root.rowHeight, Dims.w(16))
                    height: root.rowHeight

                    Icon {
                        width: Math.max(
                            Dims.l(5), UiScale.textPx(Dims.l(5)))
                        height: width
                        anchors.centerIn: parent
                        name: "ios-remove-circle-outline"
                        color: Theme.textPrimary
                    }

                    MouseArea {
                        objectName: "glanceRemove"
                        anchors.fill: parent
                        onClicked: root.removeGlance(row.rowIndex)
                    }
                }

                Repeater {
                    model: root.reorderMode ? [-1, 1] : []

                    delegate: Item {
                        readonly property int delta: modelData
                        readonly property bool available:
                            row.rowIndex + delta >= 0
                            && row.rowIndex + delta < addedModel.count
                        // Narrow but full-height, so long titles keep their
                        // room at the larger text sizes.
                        width: Math.min(root.rowHeight, Dims.w(16))
                        height: root.rowHeight

                        Icon {
                            width: Math.max(
                                Dims.l(5), UiScale.textPx(Dims.l(5)))
                            height: width
                            anchors.centerIn: parent
                            name: parent.delta < 0
                                ? "ios-arrow-up" : "ios-arrow-down"
                            color: parent.available
                                ? Theme.textPrimary : Theme.textDisabled
                        }

                        MouseArea {
                            objectName: parent.delta < 0
                                ? "glanceMoveUp" : "glanceMoveDown"
                            anchors.fill: parent
                            onClicked: root.moveGlance(
                                row.rowIndex, parent.delta)
                        }
                    }
                }
            }
        }
    }

    PageTitle {
        id: pageTitle
        //% "Glances"
        text: qsTr("Glances")
    }
}
