/*
 * Copyright (C) 2017 Florent Revest <revestflo@gmail.com>
 * All rights reserved.
 *
 * You may use this file under the terms of BSD license as follows:
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions are met:
 *     * Redistributions of source code must retain the above copyright
 *       notice, this list of conditions and the following disclaimer.
 *     * Redistributions in binary form must reproduce the above copyright
 *       notice, this list of conditions and the following disclaimer in the
 *       documentation and/or other materials provided with the distribution.
 *     * Neither the name of the author nor the
 *       names of its contributors may be used to endorse or promote products
 *       derived from this software without specific prior written permission.
 *
 * THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
 * WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
 * DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDERS OR CONTRIBUTORS BE LIABLE FOR
 * ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
 * (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
 * LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
 * ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
 * (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
 * SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
 */

import QtQuick 2.9
import org.nemomobile.lipstick 0.1
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.shellui 1.0

Item {
    id: notifPanel
    LayoutMirroring.enabled:
        Qt.application.layoutDirection === Qt.RightToLeft

    readonly property real safeInset:
        DeviceSpecs.hasRoundScreen
        ? Math.max(Dims.w(8), width * 0.1)
        : Dims.w(5)

    property QtObject panelsGrid
    // The grid column this panel sits in, negative left of the watchface. The
    // newest notification is shown here and older ones follow outwards, each
    // with its actions above it.
    property int firstColumn: -1
    readonly property int side: firstColumn < 0 ? -1 : 1
    property bool forbidTop:
        shown.length > 0 && shown[0].view.forbidTop
    property bool modelEmpty: notifModel.itemCount === 0
    property var shown: []
    property bool cleared: false

    onForbidTopChanged: panelsGrid.changeAllowedDirections()

    NotificationListModel {
        id: notifModel
        onItemAdded: notifPanel.arrange()
        onRowsRemoved: notifPanel.arrange()
        onRowsMoved: notifPanel.arrange()
    }

    function shownFor(notification) {
        for (var i = 0; i < shown.length; i++) {
            if (shown[i].notification === notification)
                return shown[i]
        }
        return null
    }

    function create(notification) {
        var view = notificationViewComp.createObject(notifPanel)
        var actions = notificationActionsComp.createObject(notifPanel)
        view.panelsGrid = panelsGrid
        actions.panelsGrid = panelsGrid
        actions.notificationModel = notifModel
        view.notification = notification
        actions.notification = notification
        return { "notification": notification,
                 "view": view, "actions": actions }
    }

    function release(entries) {
        for (var i = 0; i < entries.length; i++) {
            entries[i].view.destroy()
            entries[i].actions.destroy()
        }
    }

    // Lines the panels up with the model. Whoever is reading a notification
    // stays on it; if it was the one removed, the next one takes its place,
    // and the watchface when none are left. Nobody else is moved.
    function arrange() {
        if (cleared)
            return

        var reading = (panelsGrid.currentHorizontalPos - firstColumn) * side
        var current = reading >= 0 && reading < shown.length
            ? shown[reading] : null
        var next = []
        for (var i = 0; i < notifModel.itemCount; i++) {
            var notification = notifModel.get(i)
            next.push(shownFor(notification) || create(notification))
        }
        var gone = shown.filter(function(entry) {
            return next.indexOf(entry) === -1
        })

        for (i = 0; i < Math.max(shown.length, next.length); i++) {
            var column = firstColumn + side * i
            var entry = next[i]
            panelsGrid.placePanel(column, -1, entry ? entry.actions : undefined)
            if (i > 0)
                panelsGrid.placePanel(column, 0, entry ? entry.view : undefined)
            else if (entry)
                panelsGrid.placeInside(notifPanel, entry.view)
        }
        shown = next
        release(gone)

        if (current) {
            var index = next.indexOf(current)
            if (next.length === 0)
                panelsGrid.moveTo(0, 0)
            else if (index === -1)
                panelsGrid.moveTo(
                    firstColumn + side * Math.min(reading, next.length - 1), 0)
            else if (index !== reading)
                panelsGrid.moveTo(
                    firstColumn + side * index, panelsGrid.currentVerticalPos)
        }
        panelsGrid.changeAllowedDirections()
    }

    // Takes every panel this one added back out of the grid.
    function clear() {
        cleared = true
        for (var i = 0; i < shown.length; i++) {
            panelsGrid.placePanel(firstColumn + side * i, -1, undefined)
            if (i > 0)
                panelsGrid.placePanel(firstColumn + side * i, 0, undefined)
        }
        release(shown)
        shown = []
    }

    Component {
        id: notificationActionsComp
        NotificationActions {}
    }
    Component {
        id: notificationViewComp
        NotificationView    {}
    }

    Icon {
        id: emptyIndicator
        visible: modelEmpty
        width: Dims.w(27)
        height: width
        name: "ios-mail-outline"
        opacity: 0.8
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -Dims.h(9)
    }

    Label {
        visible: modelEmpty
        anchors.topMargin: Dims.h(4)
        anchors.top: emptyIndicator.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: notifPanel.safeInset
        anchors.rightMargin: notifPanel.safeInset
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        //% "No notifications"
        text: qsTr("No Notifications") + localeManager.changesObserver
        font {
            pixelSize: UiScale.textPx(Dims.l(6))
            family: UiScale.fontFamily
        }
        opacity: 0.8
    }
}

