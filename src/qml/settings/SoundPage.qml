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
import "../sound"


Item {
    id: soundPage

    VolumeControl { id: volumeControl }

    // Audio is demand-gated off to save battery, so PulseAudio often has no
    // volume to report. Until it does, this holds the last level that was set.
    SoundLevels {
        id: soundLevels
        control: volumeControl
    }

    // Never dimmed to look unavailable, whether or not PulseAudio is up:
    // muted is a solid dark disc with a light ring, unmuted a solid light disc.
    Rectangle {
        id: soundBackground
        objectName: "soundMuteButton"
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -Dims.h(24)
        color: soundLevels.muted ? (muteButton.pressed ? "#3a3a3a" : "#222222")
                               : (muteButton.pressed ? "#c8c8c8" : "#f0f0f0")
        border.width: soundLevels.muted ? Math.max(2, width * 0.025) : 0
        border.color: "#8c8c8c"
        radius: width/2
        opacity: 1
        width: Math.max(Dims.w(27), UiScale.controlPx(56))
        height: width

        MouseArea {
            id: muteButton
            objectName: "soundMuteArea"

            anchors.fill: parent
            onClicked: soundLevels.toggleMute()
        }
    }

    Icon {
        objectName: "soundMuteIcon"
        anchors.fill: soundBackground
        anchors.margins: Dims.l(3)
        color: soundLevels.muted ? "white" : "#161616"
        name: soundLevels.icon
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
            objectName: "soundVolumeSlider"
            width: parent.width
            height: Math.max(Dims.h(25), UiScale.controlPx(44))
            stepSize: 10
            valueLabelVisible: !soundLevels.muted
            value: soundLevels.level
            onValueEdited: soundLevels.setVolume(value)
        }
    }
}
