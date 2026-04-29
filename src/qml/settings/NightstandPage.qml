/*
 * Copyright (C) 2023 - Timo Könnecke <github.com/eLtMosen>
 * Copyright (C) 2022 - Ed Beroset <github.com/beroset>
 * Copyright (C) 2020 - Darrel Griët <idanlcontact@gmail.com>
 * Copyright (C) 2015 - Florent Revest <revestflo@gmail.com>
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

import QtQuick 2.12
import QtQuick.Layouts 1.3
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.asteroid.theme 1.0
import org.asteroid.settings 1.0
import org.nemomobile.systemsettings 1.0 as NemoSystemSettings
import Nemo.Configuration 1.0
import Nemo.Mce 1.0

Item {
    ConfigurationValue {
        id: nightstandBrightness
        key: "/desktop/bolide/nightstand/brightness"
        defaultValue: 30
    }

    ConfigurationValue {
        id: nightstandDelay
        key: "/desktop/bolide/nightstand/delay"
        defaultValue: 5
    }

    ConfigurationValue {
        id: nightstandEnabled
        key: "/desktop/bolide/nightstand/enabled"
        defaultValue: true
    }

    ConfigurationValue {
        id: nightstandUseCustomWatchface
        key: "/desktop/bolide/nightstand/use-custom-watchface"
        defaultValue: false
    }

    ConfigurationValue {
        id: nightstandAlwaysOnDisplay
        key: "/desktop/bolide/nightstand/always-on-display"
        defaultValue: true
    }

    NemoSystemSettings.DisplaySettings {
        id: displaySettings
    }

    MceChargerType {
        id: mceChargerType
    }


    property string rowHeight: Dims.h(25)

    Flickable {
        anchors.fill: parent
        contentHeight: onOffSettings.implicitHeight
        boundsBehavior: Flickable.DragOverBounds
        flickableDirection: Flickable.VerticalFlick
        anchors {
            topMargin: Dims.l(10)
            bottomMargin: Dims.l(15)
        }

        Item { width: parent.width; height: Dims.l(15) }

        Column {
            id: onOffSettings

            anchors.fill: parent

            LabeledSwitch {
                //% "Enable"
                text: qsTr("Nightstand Enable")
                width: parent.width
                height: rowHeight
                checked: nightstandEnabled.value
                onCheckedChanged: nightstandEnabled.value = checked
            }

            Column {
                width: parent.width
                opacity: nightstandEnabled.value ? 1.0 : 0.4
                enabled: nightstandEnabled.value

                Behavior on opacity {
                    NumberAnimation {
                        duration: 200;
                        easing.type: Easing.OutQuad
                    }
                }

                Label {
                    //% "Brightness"
                    text: qsTr("Nightstand Brightness")
                    width: parent.width
                    height: Dims.l(12)
                    font.pixelSize: Dims.l(6)
                    font.family: Theme.fontFamily
                    verticalAlignment: Text.AlignBottom
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }

                ThemedSlider {
                    width: parent.width
                    height: rowHeight
                    stepSize: 10
                    value: nightstandBrightness.value
                    onValueChanged: nightstandBrightness.value = value
                }

                Label {
                    //% "Delay"
                    text: qsTr("Nightstand Delay")
                    width: parent.width
                    height: Dims.l(12)
                    font.pixelSize: Dims.l(6)
                    font.family: Theme.fontFamily
                    verticalAlignment: Text.AlignBottom
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }

                ThemedSlider {
                    width: parent.width
                    height: rowHeight
                    stepSize: 5
                    max: 30
                    unitMarker: "s"
                    value: nightstandDelay.value
                    onValueChanged: nightstandDelay.value = value
                }

                LabeledSwitch {
                    height: rowHeight
                    width: parent.width
                    //% "Always on Display"
                    text: qsTr("Always On Display")
                    checked: nightstandAlwaysOnDisplay.value
                    onCheckedChanged: {
                        // only alter displaySettings if Nightstand mode is
                        // active and we're currently on a charger
                        if (nightstandEnabled.value && mceChargerType.type != MceChargerType.None) {
                            displaySettings.lowPowerModeEnabled = checked
                        }
                    }
                }
            }

            Item { width: parent.width; height: Dims.h(6) }

            LabeledSwitch {
                width: parent.width
                height: rowHeight
                //% "Custom watchface"
                text: qsTr("Nightstand Custom Watchface")
                checked: nightstandUseCustomWatchface.value
                opacity: nightstandEnabled.value ? 1.0 : 0.4
                onCheckedChanged: nightstandUseCustomWatchface.value = checked
                enabled: nightstandEnabled.value
            }

            LabeledActionButton {
                width: parent.width
                height: rowHeight
                //% "Select watchface"
                text: qsTr("Nightstand Watchface")
                icon: "ios-arrow-dropright"
                opacity: nightstandEnabled.value && nightstandUseCustomWatchface.value ? 1.0 : 0.4
                enabled: nightstandEnabled.value && nightstandUseCustomWatchface.value
                onClicked: function() { layerStack.push(nightstandWatchfaceLayer) }
            }

            Item { width: parent.width; height: Dims.l(10) }
        }
    }

    PageTitle {
        text: qsTr("Nightstand Page")
    }
}
