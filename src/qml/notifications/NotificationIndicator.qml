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
import QtMultimedia 5.4
import org.nemomobile.lipstick 0.1
import org.asteroid.controls 1.0
import org.bolide.shellui 1.0

// The row of icons over the notifications, with the one being read in the
// middle and a clock towards the watchface.
Item {
    id: notifIndic
    property QtObject panelsGrid
    // The grid column of the newest notification, see NotificationsPanel.
    property int firstColumn: -1
    readonly property int side: firstColumn < 0 ? -1 : 1
    readonly property int currentIndex:
        panelsGrid ? (panelsGrid.currentHorizontalPos - firstColumn) * side : 0
    property real iconSize:
        Math.min(height, UiScale.controlPx(Dims.l(5)))

    visible: panelsGrid && currentIndex >= 0
        && panelsGrid.currentVerticalPos === 0
        && !Lipstick.compositor.displayAmbient

    Item {
        x: notifIndic.width / 2 - iconSize / 2
            - side * notifIndic.currentIndex * iconSize

        Rectangle {
            visible: notifModel.itemCount !== 0
            x: side < 0 ? iconSize * 1.1 : -iconSize * 0.1 - width
            width: 1
            height: iconSize
            color: "#8e8e8e"
        }

        Icon {
            visible: notifModel.itemCount !== 0
            x: side < 0 ? iconSize * 1.2 : -iconSize * 1.2
            name: "ios-time"
            color: "#8e8e8e"
            width: iconSize
            height: iconSize
        }

        Repeater {
            model: notifModel

            delegate: Icon {
                readonly property QtObject notification: model.object

                x: side * index * iconSize
                width: iconSize
                height: iconSize
                name: notification
                    ? notification.icon || notification.appIcon
                        || "ios-mail-outline"
                    : ""
                color: index === notifIndic.currentIndex
                    ? "#FFFFFF" : "#8e8e8e"
            }
        }
    }

    NotificationListModel {
        id: notifModel
        onItemAdded: if (populated) notifIndic.playSound()
    }

    // Built for one sound at a time: a SoundEffect keeps its audio stream, and
    // with it the speaker, for as long as it exists.
    function playSound() {
        notifSound.active = false
        notifSound.active = true
    }

    Loader {
        id: notifSound
        active: false
        sourceComponent: SoundEffect {
            source: "file:///usr/share/sounds/notification.wav"
            Component.onCompleted: play()
            onPlayingChanged:
                if (!playing) Qt.callLater(notifIndic.soundEnded)
        }
    }

    function soundEnded() {
        if (notifSound.item && !notifSound.item.playing)
            notifSound.active = false
    }
}
