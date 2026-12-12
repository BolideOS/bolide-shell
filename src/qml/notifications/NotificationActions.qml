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
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.launcher 1.0
import org.bolide.shellui 1.0

Item {
    id: actions
    LayoutMirroring.enabled:
        Qt.application.layoutDirection === Qt.RightToLeft

    readonly property real safeInset:
        DeviceSpecs.hasRoundScreen
        ? Math.max(Dims.w(8), width * 0.1)
        : Dims.w(5)

    property QtObject panelsGrid
    property QtObject notification
    property QtObject notificationModel

    property bool forbidLeft:  true
    property bool forbidRight: true
    property bool forbidBottom: false

    property string timestampStr: ""

    onNotificationChanged: {
        if(notification !== undefined && notification !== null)
            updateTimestamp()
    }

    function updateTimestamp() {
        var currentTime = new Date
        var delta = (currentTime.getTime() - notification.timestamp.getTime())

        if(delta < 60*1000)
            //% "Now"
            timestampStr = qsTr("Now") + localeManager.changesObserver
        else {
            delta = parseInt(delta/(1000*60))
            if(delta < 60) {
                //% "m"
                timestampStr = delta + qsTr("Minute Abbrev") + localeManager.changesObserver
            } else {
                delta = parseInt(delta/60)
                if(delta < 60) {
                    //% "h"
                    timestampStr = delta + qsTr("Hour Abbrev") + localeManager.changesObserver
                } else {
                    delta = parseInt(delta/24)
                    //% "d"
                    timestampStr = delta + qsTr("Day Abbrev") + localeManager.changesObserver
                }
            }
        }
    }

    Connections {
        target: panelsGrid
        function onCurrentHorizontalPosChanged() {
            if(forbidBottom)
                layerStack.pop(layerStack.currentLayer)
            updateTimestamp()
        }
    }

    NotificationSnoozer { id: snoozer }

    LayerStack {
        id: layerStack
        win: null
        firstPage: actionsComponent
        onLayersChanged: {
            actions.forbidBottom = layers.length > 0
            leftIndicator.visible = layers.length > 0
            leftIndicator.animateFar()
            if(panelsGrid !== null)
                panelsGrid.changeAllowedDirections()
        }
    }

    Component {
        id: actionsComponent

        Item {
            Flickable {
                id: actionFlick
                anchors.fill: parent
                clip: true
                contentWidth: width
                contentHeight:
                    Math.max(height, column.height + 2 * actions.safeInset)
                flickableDirection: Flickable.VerticalFlick
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: column

                    anchors.horizontalCenter: parent.horizontalCenter
                    y:
                        Math.max(
                            actions.safeInset,
                            (actionFlick.height - height) / 2)
                    width: Math.min(
                        Dims.w(55),
                        parent.width - 2 * actions.safeInset)
                    spacing: Math.max(Dims.h(5), Dims.l(2))

                    NotificationButton {
                        //% "Snooze"
                        text: qsTr("Snooze") + localeManager.changesObserver
                        width: parent.width
                        onClicked: layerStack.push(snoozeLayer)
                    }

                    NotificationButton {
                        //% "Dismiss all"
                        text: qsTr("Dismiss All") + localeManager.changesObserver
                        width: parent.width
                        onClicked: {
                            for(var i = 0 ; i < notificationModel.itemCount ; i++) {
                                var notifI = notificationModel.get(i)
                                if (notifI.userRemovable) {
                                    notifI.removeRequested()
                                }
                            }
                        }
                    }

                    NotificationButton {
                        //% "Dismiss"
                        text: qsTr("Dismiss") + localeManager.changesObserver
                        width: parent.width
                        onClicked: if (notification.userRemovable) notification.removeRequested()
                    }
                }
            }
        }
    }

    Component {
        id: snoozeLayer

        Item {
            id: snoozeLayerContent
            property var pop

            PageHeader {
                id: title
                //% "Snooze"
                text: qsTr("Snooze")
            }

            Item {
                anchors {
                    top: title.bottom
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                    leftMargin: actions.safeInset
                    rightMargin: actions.safeInset
                    bottomMargin: Dims.h(8)
                }

                Grid {
                    id: snoozeGrid
                    anchors.centerIn: parent
                    readonly property real preferredCell:
                        Math.max(Dims.l(26), UiScale.controlPx(44))
                    columns:
                        Math.max(
                            1,
                            Math.min(
                                2,
                                Math.floor(
                                    (parent.width + spacing)
                                    / (preferredCell + spacing))))
                    readonly property real cellSize:
                        Math.max(
                            UiScale.controlPx(44),
                            Math.min(
                                preferredCell,
                                (parent.width
                                 - spacing * (columns - 1))
                                / columns))
                    spacing: Math.max(Dims.l(4), 6)
                    width:
                        cellSize * columns
                        + spacing * (columns - 1)

                    NotificationButton {
                        //% "m"
                        text: "10" + qsTr("Minute Abbrev") + localeManager.changesObserver
                        onClicked: {
                            if(snoozer.snooze(notification, 10))
                                notification.removeRequested()
                        }
                        width: snoozeGrid.cellSize
                        height: width
                    }

                    NotificationButton {
                        //% "m"
                        text: "30" + qsTr("Minute Abbrev") + localeManager.changesObserver
                        onClicked: {
                            if(snoozer.snooze(notification, 30))
                                notification.removeRequested()
                        }
                        width: snoozeGrid.cellSize
                        height: width
                    }

                    NotificationButton {
                        //% "h"
                        text: "1" + qsTr("Hour Abbrev") + localeManager.changesObserver
                        onClicked: {
                            if(snoozer.snooze(notification, 60))
                                notification.removeRequested()
                        }
                        width: snoozeGrid.cellSize
                        height: width
                    }

                    NotificationButton {
                        //% "h"
                        text: "3" + qsTr("Hour Abbrev") + localeManager.changesObserver
                        onClicked: {
                            if(snoozer.snooze(notification, 180))
                                notification.removeRequested()
                        }
                        width: snoozeGrid.cellSize
                        height: width
                    }
                }
            }
        }
    }

    Row {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Dims.h(3)
        anchors.horizontalCenter: parent.horizontalCenter

        Icon {
            name: {
                if(notification==null)
                    return "";

                function noicon(str) {
                    return str === "" || str === null || str === undefined;
                }
                // icon for asteroid internal, appIcon for notifications from android
                if(noicon(notification.icon) && noicon(notification.appIcon))
                    return "ios-mail-outline";
                if(noicon(notification.icon) && !noicon(notification.appIcon))
                    return notification.appIcon;
                if(!noicon(notification.icon) && noicon(notification.appIcon))
                    return notification.icon;

                // prefer asteroid internal
                return notification.icon;
            }
            height: timestamp.height
            width: height
        }

        Label {
            id: timestamp
            color: "#b0b0b0"
            text: timestampStr
            font {
                pixelSize: UiScale.textPx(Dims.l(6))
                family: UiScale.fontFamily
            }
            wrapMode: Text.NoWrap
        }
    }

    Indicator { id: leftIndicator; edge: Qt.LeftEdge }
}
