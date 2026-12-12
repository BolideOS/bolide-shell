/*
 * Copyright (C) 2023 - Timo Könnecke <github.com/eLtMosen>
 * Copyright (C) 2017 - Florent Revest <revestflo@gmail.com>
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <http://www.gnu.org/licenses/>.
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.bolide.settings 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import Nemo.Configuration 1.0


Item {
    VolumeControl { id: volumeControl }

    ConfigurationValue {
        id: preMuteLevel

        key: "/desktop/bolide/pre-mute-level"
        defaultValue: 80
    }

    Rectangle {
        id: soundBackground
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -Dims.h(24)
        color: "black"
        radius: width/2
        opacity: preMuteLevel.value > 0 ? 0.2 : 0.4
        width: Math.max(Dims.w(27), UiScale.controlPx(56))
        height: width

        MouseArea {
            id: muteButton

            anchors.fill: parent
            onClicked: [ volumeControl.volume, preMuteLevel.value ] = [ preMuteLevel.value, volumeControl.volume ]
        }
    }

    Icon {
        anchors.fill: soundBackground
        anchors.margins: Dims.l(3)
        name: preMuteLevel.value > 0 ? "ios-sound-indicator-mute" :
              volumeControl.volume > "70" ? "ios-sound-indicator-high" :
              volumeControl.volume > "30" ? "ios-sound-indicator-mid" :
              volumeControl.volume > "0" ? "ios-sound-indicator-low" : "ios-sound-indicator-off"
    }

    Column {
        width: parent.width
        anchors {
            top: soundBackground.bottom
            topMargin: Dims.h(5)
        }

        AdaptiveLabel {
            //% "Volume"
            text: qsTr("Sound Percentage")
            width: parent.width
            height: Math.max(Dims.l(12), UiScale.textPx(Dims.l(6)) * 1.4)
            font.pixelSize: UiScale.textPx(Dims.l(6))
            font.family: Theme.fontFamily
            verticalAlignment: Text.AlignBottom
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }

        ThemedSlider {
            width: parent.width
            height: Math.max(Dims.h(25), UiScale.controlPx(44))
            stepSize: 10
            valueLabelVisible: preMuteLevel.value == 0
            value: Math.max(volumeControl.volume, preMuteLevel.value)
            onValueEdited: {
                [ volumeControl.volume, preMuteLevel.value ] = [ value, 0 ]
            }
        }
    }
}

