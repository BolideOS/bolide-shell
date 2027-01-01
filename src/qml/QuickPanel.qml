/*
 * Copyright (C) 2025 Timo Könnecke <github.com/eLtMosen>
 *               2015 Florent Revest <revestflo@gmail.com>
 *               2014 Aleksi Suomalainen <suomalainen.aleksi@gmail.com>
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
import QtGraphicalEffects 1.0
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.launcher 1.0
import org.bolide.ui 1.0
import org.nemomobile.systemsettings 1.0
import Nemo.Configuration 1.0
import Nemo.DBus 2.0
import Nemo.Ngf 1.0
import Connman 0.2
import org.bolide.settings 1.0
import "desktop.js" as Desktop
import "quickpanel/QuickPanelLayout.js" as Layout
import "sound"

Item {
    id: rootitem
    width: parent.width
    height: parent.height
    LayoutMirroring.enabled:
        Qt.application.layoutDirection === Qt.RightToLeft

    property bool forbidLeft: true
    property bool forbidRight: true
    // Bound to the compositor display state by MainScreen so the charging
    // animations stop while the display is off.
    property bool displayActive: true
    readonly property real panelSafeInset:
        DeviceSpecs.hasRoundScreen
        ? Math.max(Dims.w(7), width * 0.085)
        : Dims.w(3)
    readonly property real cellSpacing:
        Math.max(Dims.l(2), 6)
    readonly property real preferredToggleSize:
        Math.max(Dims.l(26), UiScale.controlPx(44))
    readonly property int columns:
        Math.max(
            1,
            Math.min(
                3,
                Math.floor(
                    (width - 2 * panelSafeInset + cellSpacing)
                    / (preferredToggleSize + cellSpacing))))
    readonly property real toggleSize:
        Math.max(
            UiScale.controlPx(44),
            Math.min(
                preferredToggleSize,
                (width - 2 * panelSafeInset
                 - cellSpacing * (columns - 1))
                / columns))
    readonly property real batterySectionHeight:
        Math.max(
            Dims.l(25),
            UiScale.textPx(Dims.l(9)) + Dims.l(16))

    QtObject { id: batteryChargePercentage; property bool known: powerdDisplay.batteryKnown; property int percent: powerdDisplay.batteryLevel; property string displayText: known && powerdDisplay.batteryLevel >= 0 ? powerdDisplay.batteryLevel + "%" : "--" }

    readonly property bool isCharging:
        powerdDisplay.chargingVisualActive

    AppLauncher { id: appLauncher }

    ConfigurationValue {
        id: sliderToggles
        key: "/desktop/bolide/quickpanel/slider"
        defaultValue: Layout.defaultOrder
    }

    ConfigurationValue {
        id: toggleEnabled
        key: "/desktop/bolide/quickpanel/enabled"
        defaultValue: Layout.defaultEnabled
    }

    ConfigurationValue {
        id: layoutVersion
        key: "/desktop/bolide/quickpanel/layout-version"
        defaultValue: 0
    }

    Component.onCompleted: {
        if (Number(layoutVersion.value) >= Layout.version)
            return
        sliderToggles.value =
            Layout.migratedOrder(sliderToggles.value, layoutVersion.value)
        layoutVersion.value = Layout.version
    }

    ConfigurationValue {
        id: options
        key: "/desktop/bolide/quickpanel/options"
        defaultValue: {
            "batteryBottom": true,
            "batteryAnimation": true,
            "batteryColored": false,
            "particleDesign": "diamonds"
        }
    }

    DBusInterface {
        id: login1DBus
        bus: DBus.SystemBus
        service: "org.freedesktop.login1"
        path: "/org/freedesktop/login1"
        iface: "org.freedesktop.login1.Manager"
    }

    NonGraphicalFeedback { id: feedback; event: "press" }
    ProfileControl { id: profileControl }
    SoundLevels {
        id: soundLevels
        control: volumeControl
    }

    NetworkTechnology {
        id: wifiStatus
        path: "/net/connman/technology/wifi"
    }

    // Follows the headless Songs player; see musiccontrol.h.
    MusicControl { id: musicControl }

    // All actions share one adaptive, horizontally paged grid.

    readonly property var allToggleIds:
        Layout.visibleToggles(sliderToggles.value, toggleEnabled.value,
                              musicControl.hasTrack)

    readonly property var toggleRegistry: {
        const map = {
            "lockButton": lockButtonComponent,
            "settingsButton": settingsButtonComponent,
            "brightnessToggle": brightnessToggleComponent,
            "bluetoothToggle": bluetoothToggleComponent,
            "hapticsToggle": hapticsToggleComponent,
            "airplaneModeToggle": airplaneModeToggleComponent,
            "powerOffToggle": powerOffToggleComponent,
            "rebootToggle": rebootToggleComponent,
            "musicButton": musicButtonComponent,
            "flashlightButton": flashlightButtonComponent
        };

        if (DeviceSpecs.hasWlan) {
            map["wifiToggle"] = wifiToggleComponent;
        }
        if (DeviceSpecs.hasSpeaker) {
            map["soundToggle"] = soundToggleComponent;
        }

        return map;
    }

    readonly property var allToggleComponents: {
        var comps = []
        for (var i = 0; i < allToggleIds.length; i++) {
            var c = toggleRegistry[allToggleIds[i]]
            if (c) comps.push(c)
        }
        return comps
    }

    readonly property int rows:
        Math.max(
            1,
            Math.min(
                2,
                Math.floor(
                    (height - batterySectionHeight
                     - Dims.l(12) + cellSpacing)
                    / (toggleSize + cellSpacing))))
    readonly property int itemsPerPage: columns * rows
    readonly property int pageCount: Math.ceil(allToggleComponents.length / itemsPerPage)

    Connections {
        target: grid
        function onCurrentVerticalPosChanged() {
            if (grid.currentVerticalPos === -1) {
                togglePager.positionViewAtBeginning()
            }
        }
    }

    // Battery + caption at top
    Item {
        id: batterySection
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: rootitem.batterySectionHeight

            ValueMeter {
                id: valueMeter
                visible: batteryChargePercentage.known
                width: toggleSize * 1.8
                height: Dims.l(8)
                valueLowerBound: 0
                valueUpperBound: 100
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    top: parent.top
                    topMargin: Dims.l(6)
                }
                value: batteryChargePercentage.percent

                Behavior on value {
                    NumberAnimation {
                        duration: 250
                        easing.type: Easing.InOutQuad
                    }
                }

                isIncreasing: isCharging
                enableAnimations: batteryChargePercentage.known
                    && options.value.batteryAnimation
                    && rootitem.displayActive
                particleDesign: options.value.particleDesign

                fillColor: {
                    if (!batteryChargePercentage.known)
                        return Qt.rgba(1, 1, 1, 0.15)
                    if (!options.value.batteryColored) return Qt.rgba(1, 1, 1, 0.3)

                    const percent = batteryChargePercentage.percent
                    if (percent <= 20) {
                        const t = (20 - percent) / 20
                        return Qt.rgba(1, 0.65 * (1 - t), 0, 0.3)
                    }
                    if (percent <= 50) {
                        const t = (50 - percent) / 30
                        return Qt.rgba(t, 1 - (t * 0.35), 0, 0.3)
                    }
                    return Qt.rgba(0, 1, 0, 0.3)
                }

                Behavior on fillColor {
                    ColorAnimation { duration: 300 }
                }
            }

            Icon {
                id: flashIcon
                width: Dims.l(8)
                height: Dims.l(8)
                name: "ios-flash"
                anchors.centerIn: valueMeter
                visible: isCharging
                opacity: 1.0

                SequentialAnimation on opacity {
                    running: isCharging && options.value.batteryAnimation
                        && rootitem.displayActive
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.7; duration: 1500; easing.type: Easing.InOutQuad }
                    NumberAnimation { to: 1.0; duration: 1500; easing.type: Easing.InOutQuad }
                }
            }

            Label {
                id: valueMeterCaption
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    top: valueMeter.bottom
                    topMargin: Dims.l(1)
                }

                font {
                    pixelSize: UiScale.textPx(Dims.l(9))
                    family: UiScale.fontFamily || "Noto Sans"
                    styleName: "Condensed Medium"
                }

                text: batteryChargePercentage.displayText
            }
        }

        // Toggle pager — horizontal ListView, 6 per page (2 rows × 3 cols)
    ListView {
        id: togglePager
        anchors {
            top: batterySection.bottom
            left: parent.left
            right: parent.right
            leftMargin: rootitem.panelSafeInset
            rightMargin: rootitem.panelSafeInset
        }
        height:
            toggleSize * rows
            + cellSpacing * Math.max(0, rows - 1)
        orientation: ListView.Horizontal
        snapMode: ListView.SnapOneItem
        clip: true
        interactive: true
        pressDelay: 120
        boundsBehavior: Flickable.StopAtBounds
        highlightRangeMode: ListView.StrictlyEnforceRange

        model: {
            var pages = []
            for (var i = 0; i < allToggleComponents.length; i += itemsPerPage) {
                pages.push(allToggleComponents.slice(i, i + itemsPerPage))
            }
            return pages
        }

        delegate: Item {
            width: togglePager.width
            height: togglePager.height

            Grid {
                columns: rootitem.columns
                spacing: cellSpacing
                anchors.centerIn: parent
                width: toggleSize * rootitem.columns + cellSpacing * (rootitem.columns - 1)
                height:
                    toggleSize * rootitem.rows
                    + cellSpacing * (rootitem.rows - 1)

                Repeater {
                    model: modelData
                    delegate: Loader {
                        width: toggleSize
                        height: toggleSize
                        sourceComponent: modelData
                    }
                }
            }
        }

        Component.onCompleted: positionViewAtBeginning()
    }

    PageDot {
        id: pageDots
        visible: pageCount > 1
        height: Dims.l(4)
        anchors {
            top: togglePager.bottom
            topMargin: Dims.l(2)
            horizontalCenter: parent.horizontalCenter
        }
        currentIndex: togglePager.currentIndex
        dotNumber: pageCount
        opacity: 0.5
    }

    property var _remorseAction: null

    RemorseTimer {
        id: remorseTimer
        duration: 3000
        gaugeSegmentAmount: 6
        gaugeStartDegree: -130
        gaugeEndFromStartDegree: 265
        //% "Tap to cancel"
        cancelText: qsTrId("id-tap-to-cancel")
        onTriggered: { if (_remorseAction) _remorseAction(); _remorseAction = null }
        onCancelled: _remorseAction = null
    }

    Component {
        id: brightnessToggleComponent
        QuickPanelToggle {
            icon: "ios-sunny"
            onClicked: if (Desktop.showBrightness) Desktop.showBrightness()
        }
    }

    Component {
        id: hapticsToggleComponent
        QuickPanelToggle {
            icon: "ios-watch-vibrating"
            checkable: true
            checked: profileControl.profile == "general"

            onClicked: {
                if(checked) {
                    profileControl.profile = "silent"
                } else {
                    profileControl.profile = "general";
                    feedbackDelayTimer.start();
                }
            }

            Timer {
                id: feedbackDelayTimer
                interval: 125
                repeat: false
                onTriggered: feedback.play()
            }
        }
    }

    Component {
        id: airplaneModeToggleComponent
        QuickPanelToggle {
            icon: "ios-plane-outline"
            checkable: true
            checked: airplaneControl.active

            // Airplane mode is powerd's radio kill switch: it shuts Wi-Fi,
            // Bluetooth and the modem down whatever the power profile says.
            AirplaneControl {
                id: airplaneControl
            }

            onClicked: airplaneControl.toggle()
        }
    }

    Component {
        id: wifiToggleComponent
        QuickPanelToggle {
            icon: wifiStatus.connected ? "ios-wifi" : "ios-wifi-outline"

            checkable: true
            checked: wifiRadio.requested

            // Wi-Fi is demand-gated, so the toggle asks powerd for the radio
            // (Connman's Powered flag alone does nothing while it is off).
            RadioControl {
                id: wifiRadio
                radio: "wifi"
            }

            onClicked: wifiRadio.toggle()
            onPressAndHold: {
                if (Desktop.showSettingsPage)
                    Desktop.showSettingsPage("wifi")
            }
        }
    }

    Component {
        id: bluetoothToggleComponent
        QuickPanelToggle {
            id: bluetoothToggle

            icon: btStatus.connected ? "ios-bluetooth-connected" : "ios-bluetooth"

            checkable: true
            checked: btRadio.requested
            // Passive: it only follows BlueZ and never scans, so a busy
            // bluetoothd cannot stall the panel.
            BluetoothModel {
                id: btStatus
            }

            RadioControl {
                id: btRadio
                radio: "bluetooth"
            }

            onClicked: btRadio.toggle()
            onPressAndHold: {
                if (Desktop.showSettingsPage)
                    Desktop.showSettingsPage("bluetooth")
            }
        }
    }

    Component {
        id: soundToggleComponent
        QuickPanelToggle {
            icon: soundLevels.icon
            checkable: true
            checked: !soundLevels.silent

            onClicked: soundLevels.toggleMute()
            onPressAndHold: {
                if (Desktop.showSettingsPage)
                    Desktop.showSettingsPage("sound")
            }
        }
    }

    Component {
        id: lockButtonComponent
        QuickPanelToggle {
            icon: "ios-lock"
            enabled: powerdDisplay.serviceAvailable
            onClicked: {
                if (Desktop.coverScreen)
                    Desktop.coverScreen()
                powerdDisplay.requestDisplayOff()
            }
        }
    }

    Component {
        id: settingsButtonComponent
        QuickPanelToggle {
            icon: "ios-settings"
            onClicked: {
                var t = Date.now()
                console.warn("[SHELL] Settings button clicked at " + t)
                if (Desktop.showSettings) {
                    if (Desktop.requestInteractionBoost)
                        Desktop.requestInteractionBoost()
                    Desktop.showSettings()
                    console.warn("[SHELL] Settings request forwarded in "
                                 + (Date.now() - t) + "ms")
                } else {
                    // Fallback to external launch if showSettings not wired
                    console.warn("[SHELL] showSettings not available, falling back to invoker")
                    Desktop.launchTimestamp = t
                    appLauncher.launchApp("bolide-settings")
                }
            }
        }
    }

    Component {
        id: musicButtonComponent
        QuickPanelToggle {
            // With a track loaded this is the now-playing control: it shows
            // pause while music plays (also after the app was closed) and
            // play when paused. With nothing loaded it opens Songs.
            icon: musicControl.hasTrack
                ? (musicControl.playing ? "ios-pause" : "ios-play")
                : "ios-musical-notes-outline"
            checkable: musicControl.hasTrack
            checked: musicControl.playing
            onClicked: {
                if (musicControl.hasTrack)
                    musicControl.toggle()
                else
                    appLauncher.launchApp("bolide-music")
            }
        }
    }

    Component {
        id: flashlightButtonComponent
        QuickPanelToggle {
            icon: "ios-bulb-outline"
            onClicked: appLauncher.launchApp("asteroid-flashlight")
        }
    }

    Component {
        id: powerOffToggleComponent
        QuickPanelToggle {
            icon: "ios-power-outline"
            onClicked: {
                //% "Powering off in"
                remorseTimer.action = qsTrId("id-power-off");
                _remorseAction = function() {
                    console.error("Power off from the quick panel");
                    login1DBus.call("PowerOff", [false]);
                };
                remorseTimer.start();
            }
        }
    }

    Component {
        id: rebootToggleComponent
        QuickPanelToggle {
            icon: "ios-sync"
            onClicked: {
                //% "Rebooting in"
                remorseTimer.action = qsTrId("id-reboot");
                _remorseAction = function() {
                    console.error("Restart from the quick panel");
                    login1DBus.call("SetRebootParameter", [""]);
                    login1DBus.call("Reboot", [false]);
                };
                remorseTimer.start();
            }
        }
    }
}
