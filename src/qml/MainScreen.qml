/*
 * Copyright (C) 2026 Timo Könnecke <github.com/moWerk>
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
import Nemo.Time 1.0
import Nemo.Configuration 1.0
import Nemo.DBus 2.0
import org.nemomobile.lipstick 0.1
import org.nemomobile.systemsettings 1.0
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.launcher 1.0
import org.bolide.ui 1.0
import "desktop.js" as Desktop
import "settings/BatteryUi.js" as BatteryUi
import "Wallpaper.js" as Wallpaper
import "quickpanel/Brightness.js" as Brightness
import "swipepages"

Item {
    id: desktop
    width: Dims.w(100)
    height: Dims.h(100)
    z: splash.visible ? 10 : 0
    LayoutMirroring.enabled:
        Qt.application.layoutDirection === Qt.RightToLeft

    visible: Lipstick.compositor.homeActive || aboutToOpen || aboutToClose || aboutToMinimize
    enabled: visible

    AppLauncherBackground { id: alb }

    property var defaultCenterColor: Wallpaper.sceneCenterColor
    property var defaultOuterColor: Wallpaper.sceneOuterColor

    property var bgCenterColor: defaultCenterColor
    property var bgOuterColor: defaultOuterColor

    property var launcherCenterColor: defaultCenterColor
    property var launcherOuterColor: defaultOuterColor
    property var launcherColorOverride: false

    property var displayAmbient: Lipstick.compositor.displayAmbient

    property var compositor: Lipstick.compositor

    property bool watchfaceChooserRequested: false
    readonly property bool watchfaceChooserActive:
        watchfaceChooserRequested

    property bool brightnessRequested: false
    property var brightnessWakes: []

    property bool aboutToOpen: false
    property bool aboutToClose: false
    property bool aboutToMinimize: false

    /*
     * The nightstand property is for use by watchfaces to signal them to, for example,
     * enable a visual display of battery charge level, as with a ring around the perimeter
     * of the watch that wouldn't normally be displayed.
     */
    property alias nightstand: nightstandMode.active

    function canOpenWatchfaceChooser() {
        return !watchfaceChooserRequested
            && desktop.visible && Lipstick.compositor.displayOn
            && wallClock.enabled
            && !displayAmbient
            && grid.currentHorizontalPos === 0
            && grid.currentVerticalPos === 0
    }

    function openWatchfaceChooser() {
        if (!canOpenWatchfaceChooser()) {
            console.warn("[HOLD] chooser blocked: requested=" + watchfaceChooserRequested
                         + " visible=" + desktop.visible
                         + " displayOn=" + Lipstick.compositor.displayOn
                         + " wallClock=" + wallClock.enabled
                         + " ambient=" + displayAmbient
                         + " pos=" + grid.currentHorizontalPos + "," + grid.currentVerticalPos)
            return false
        }
        console.warn("[HOLD] chooser opened")
        watchfaceChooserRequested = true
        return true
    }

    function finishWatchfaceChooser() {
        watchfaceChooserRequested = false
        grid.moveTo(0, 0)
    }

    function cancelWatchfaceChooser() {
        if (!watchfaceChooserRequested)
            return false
        if (watchfaceChooserLoader.status === Loader.Ready
                && watchfaceChooserLoader.item) {
            watchfaceChooserLoader.item.cancel()
        } else {
            finishWatchfaceChooser()
        }
        return true
    }

    // Undoes a darker level that was never swiped away.
    function abandonBrightness() {
        if (brightnessLoader.item)
            brightnessLoader.item.abandon()
        brightnessRequested = false
    }

    // A screen too dim to read cannot be fixed by reading a menu, so waking it
    // three times in a row makes it bright. A nightstand is dim on purpose.
    function noteWake() {
        if (displayAmbient || nightstandMode.active)
            return
        brightnessWakes = Brightness.recentWakes(brightnessWakes, Date.now())
        if (!Brightness.needsRescue(
                    brightnessWakes, displaySettings.brightness))
            return
        console.warn("[SHELL] Woken repeatedly while dim: full brightness")
        brightnessWakes = []
        displaySettings.brightness = Brightness.maximum
    }

    onAboutToCloseChanged: {
        if (watchfaceChooserRequested)
            cancelWatchfaceChooser()
        abandonBrightness()
        grid.moveTo(0, 0)
    }
    onAboutToMinimizeChanged: {
        if (watchfaceChooserRequested)
            cancelWatchfaceChooser()
        abandonBrightness()
        grid.moveTo(0, 0)
    }
    onDisplayAmbientChanged: {
        if (!displayAmbient)
            return
        if (watchfaceChooserRequested)
            cancelWatchfaceChooser()
        abandonBrightness()
        screenCover.visible = false
    }

    Component.onCompleted: {
        Desktop.desktop = desktop
        Desktop.panelsGrid = grid
        Desktop.showBrightness = function() { brightnessRequested = true }
        Desktop.coverScreen = function() { screenCover.visible = true }
        Desktop.showNotifications = function() {
            grid.moveTo(sidePages.notificationsColumn, 0)
        }
        Desktop.requestInteractionBoost = function(durationMs) {
            powerProfileDbus.typedCall(
                "RequestInteractionBoost",
                [{"type": "i", "value": durationMs > 0 ? durationMs : 5000}],
                function(accepted) {
                    if (accepted !== true)
                        console.warn(
                            "[LAUNCH] Powerd rejected interaction boost")
                },
                function(error) {
                    console.warn(
                        "[LAUNCH] Powerd interaction boost unavailable: "
                        + error)
                })
        }
        LipstickSettings.lockScreen(true)
        if(firstRun.isFirstRun())
            firstRunComponent.createObject(desktop)
        nightstandAodController.sync()
    }

    Splash {
        id: splash
        z: 9
    }

    Component {
        id: firstRunComponent
        Item {
            anchors.fill: parent
            z: 8
            Tutorial { }
            FirstRunConfig { }
        }
    }

    ConfigurationValue {
        id: bipLevel
        key: "/org/bolideos/settings/burn-in-protection-level"
        defaultValue: DeviceSpecs.needsBurnInProtection ? 1.0 : 0.0
    }

    Item {
        id: burnInProtectionManager

        // Maximum offset before components from other grid becomes visible.
        property int maximumWidthOffset: Dims.w(27)
        property int maximumHeightOffset: Dims.h(27)

        property int leftOffset: Dims.w(2)
        property int rightOffset: Dims.w(2)
        property int topOffset: Dims.h(2)
        property int bottomOffset: Dims.h(2)

        // The maximum allowed movement in x and y direction.
        property int widthOffset
        property int heightOffset

        // Enable/disable burn in protection.
        enabled: DeviceSpecs.needsBurnInProtection && bipLevel.value > 0.0
        readonly property real bipMultiplier: Math.max(0.0, Math.min(1.0, bipLevel.value))

        onHeightOffsetChanged: {
            topOffset = heightOffset/2
            bottomOffset = topOffset
        }

        onWidthOffsetChanged: {
            leftOffset = widthOffset/2
            rightOffset = leftOffset
        }

        onLeftOffsetChanged: if (leftOffset > maximumWidthOffset/2) leftOffset = maximumWidthOffset/2
        onRightOffsetChanged: if (rightOffset > maximumWidthOffset/2) rightOffset = maximumWidthOffset/2
        onTopOffsetChanged: if (topOffset > maximumHeightOffset/2) topOffset = maximumHeightOffset/2
        onBottomOffsetChanged: if (bottomOffset > maximumHeightOffset/2) bottomOffset = maximumHeightOffset/2

        function setActiveWatchFaceArea(x, y, w, h) {
            leftOffset = Math.min(x, maximumWidthOffset/2)
            topOffset = Math.min(y, maximumHeightOffset/2)
            rightOffset = Math.min(Dims.w(100)-w-x, maximumWidthOffset/2)
            bottomOffset = Math.min(Dims.h(100)-h-y, maximumHeightOffset/2)
        }
        function setCenterWatchFaceArea(w, h) {
            widthOffset = Dims.w(100)-w
            heightOffset = Dims.h(100)-h
        }
        function resetOffsets() {
            leftOffset = Dims.w(2)
            rightOffset = Dims.w(2)
            topOffset = Dims.h(2)
            bottomOffset = Dims.h(2)
        }
    }

    WallClock {
        id: wallClock
        enabled: desktop.visible && Lipstick.compositor.displayOn
        updateFrequency: WallClock.Minute
    }

    ConfigurationValue {
        id: use12H
        key: "/org/bolideos/settings/use-12h-format"
        defaultValue: false
    }

    Timer {
        id: wallClockAmbientTimeout
        interval: 200
        repeat: false
        onTriggered: Lipstick.compositor.setAmbientUpdatesEnabled(false)
    }

    LauncherModel {
        id: launcherModel
    }

    DisplaySettings { 
        id: displaySettings
    }

    Connections {
        target: Lipstick.compositor
        function onDisplayAboutToBeOn() {
            wallClockAmbientTimeout.stop()
            screenCover.visible = false
            wallClock.enabled = true
            nightstandAodController.sync()
        }
        function onDisplayAboutToBeOff() {
            wallClock.enabled = false
            abandonBrightness()
        }
        function onDisplayOn() {
            grid.animateIndicators()
            wallpaperDarkener.opacity = 0
            if (Lipstick.compositor.ambientEnabled) grid.moveTo(0, 0)
            noteWake()
        }
        function onDisplayAmbientChanged() { wallpaperAnimation.duration = 300 }
        function onDisplayAmbientEntered() {
            wallpaperDarkener.opacity = 1
            grid.hideOffscreen();
        }
        function onDisplayAmbientLeft() {
            if (burnInProtectionManager.enabled) {
                leftIndicator.anchors.verticalCenterOffset = 0
                rightIndicator.anchors.verticalCenterOffset = 0
            }
        }
        function onDisplayAmbientUpdate() {
            // Perform burn in protection
            if (burnInProtectionManager.enabled) {
                var xRange = (burnInProtectionManager.leftOffset + burnInProtectionManager.rightOffset) * burnInProtectionManager.bipMultiplier
                var yRange = (burnInProtectionManager.topOffset + burnInProtectionManager.bottomOffset) * burnInProtectionManager.bipMultiplier
                grid.contentX = Math.random() * xRange - burnInProtectionManager.leftOffset * burnInProtectionManager.bipMultiplier
                grid.contentY = Math.random() * yRange - burnInProtectionManager.topOffset * burnInProtectionManager.bipMultiplier

                var onLeft = sidePages.notificationsColumn < 0
                var hint = onLeft ? leftIndicator : rightIndicator
                hint.anchors.horizontalCenterOffset = (onLeft ? 1 : -1) * (Math.random() * 2) * hint.finWidth
                hint.anchors.verticalCenterOffset = (Math.random() - 0.5) * 4 * hint.finWidth
            }
            // Give watchface some time to update, then go back to deep sleep.
            wallClockAmbientTimeout.start();
        }
    }

    ConfigurationValue {
        id: watchFaceSource
        key: "/desktop/bolide/watchface"
        defaultValue: "file:///usr/share/bolide-launcher/watchfaces/000-default-digital.qml"
        onValueChanged: burnInProtectionManager.resetOffsets()
    }

    ConfigurationValue {
        id: appLauncherSource
        key: "/desktop/bolide/applauncher"
        defaultValue: "file:///usr/share/bolide-launcher/applauncher/006-glances.qml"
    }

    ConfigurationValue {
        id: watchfaceNightstandSource
        key: "/desktop/bolide/nightstand/watchface"
        defaultValue: "file:///usr/share/bolide-launcher/watchfaces/000-default-digital.qml"
    }

    ConfigurationValue {
        id: nightstandBrightness
        key: "/desktop/bolide/nightstand/brightness"
        defaultValue: 30
    }

    // Brightness to return to when leaving nightstand mode; -1 when not dimmed.
    ConfigurationValue {
        id: nightstandSavedBrightness
        key: "/desktop/bolide/nightstand/saved-brightness"
        defaultValue: -1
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

    FaceColors { id: faceColors }

    // Ambient/AOD custom watchface (distinct from the docked Nightstand one
    // above). Default unchanged: off keeps the regular active watchface.
    ConfigurationValue {
        id: ambientUseCustomWatchface
        key: "/desktop/bolide/watchface/ambient-use-custom"
        defaultValue: false
    }

    ConfigurationValue {
        id: watchfaceAmbientSource
        key: "/desktop/bolide/watchface/ambient"
        defaultValue: "file:///usr/share/bolide-launcher/watchfaces/023-lowpower.qml"
    }

    ConfigurationValue {
        id: nightstandAlwaysOnDisplay
        key: "/desktop/bolide/nightstand/always-on-display"
        defaultValue: false
        onValueChanged: nightstandAodController.sync()
    }

    ConfigurationValue {
        id: nightstandAodOverrideActive
        key: "/desktop/bolide/nightstand/aod-override-active"
        defaultValue: false
    }

    ConfigurationValue {
        id: nightstandAodOverrideProfileId
        key: "/desktop/bolide/nightstand/aod-override-profile-id"
        defaultValue: ""
    }

    ConfigurationValue {
        id: nightstandAodOverridePrevious
        key: "/desktop/bolide/nightstand/aod-override-previous"
        defaultValue: false
    }

    ConfigurationValue {
        id: nightstandAodOverrideApplied
        key: "/desktop/bolide/nightstand/aod-override-applied"
        defaultValue: false
    }

    ConfigurationValue {
        id: nightstandAodOverrideFault
        key: "/desktop/bolide/nightstand/aod-override-fault"
        defaultValue: ""
    }

    ConfigurationValue {
        id: nightstandAodRetryRequest
        key: "/desktop/bolide/nightstand/aod-retry-request"
        defaultValue: 0
        onValueChanged: nightstandAodController.sync()
    }

    DBusInterface {
        id: powerProfileDbus
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: true

        function activeProfileChanged(newId) {
            nightstandAodController.activeProfileId = newId || ""
            nightstandAodController.profileChanged()
        }

        function profilesChanged() {
            nightstandAodController.profileChanged()
        }
    }

    // powerdDisplay already watches only the org.bolideos.powerd owner, so
    // this avoids waking the shell for every system-bus NameOwnerChanged.
    Connections {
        target: powerdDisplay

        function onServiceAvailableChanged() {
            if (powerdDisplay.serviceAvailable)
                nightstandAodController.sync()
        }
    }

    Item {
        id: nightstandMode
        readonly property bool active: ready || nightstandDelayTimer.running
        readonly property bool ready: nightstandEnabled.value
            && powerdDisplay.serviceAvailable
            && powerdDisplay.telemetryKnown
            && powerdDisplay.chargerConnected
        // The dimmed level is persisted by powerd, so the level to return to
        // is kept in settings and survives a shell restart or reboot while
        // docked.
        function restoreBrightness() {
            if (nightstandSavedBrightness.value > 0) {
                displaySettings.brightness = nightstandSavedBrightness.value
                nightstandSavedBrightness.value = -1
            }
        }
        function reconcile() {
            if (powerdDisplay.serviceAvailable
                    && powerdDisplay.telemetryKnown
                    && !ready && !nightstandDelayTimer.running)
                restoreBrightness()
        }
        Component.onCompleted: reconcile()
        Connections {
            target: powerdDisplay
            function onTelemetryKnownChanged() { nightstandMode.reconcile() }
            function onServiceAvailableChanged() { nightstandMode.reconcile() }
        }
        onReadyChanged: {
            if (ready) {
                if (nightstandDelayTimer.running) {
                    // timer was holding off, so cancel timer
                    nightstandDelayTimer.stop()
                } else {
                    // enter nightstand mode
                    if (nightstandSavedBrightness.value < 0)
                        nightstandSavedBrightness.value =
                            displaySettings.brightness > 0
                            ? displaySettings.brightness : 100
                    displaySettings.brightness =
                        Math.max(10, nightstandBrightness.value)
                }
            } else {
                if (nightstandEnabled.value) {
                    // start off-charger timer
                    nightstandDelayTimer.restart()
                } else {
                    // mode disabled, so 
                    // exit nightstand mode immediately
                    nightstandDelayTimer.stop()
                    restoreBrightness()
                }
            }
            nightstandAodController.sync()
        }
        Timer {
            id: nightstandDelayTimer
            interval: nightstandDelay.value * 1000
            repeat: false
            onTriggered: {
                // timer expired, so restore brightness
                nightstandMode.restoreBrightness()
            }
        }
    }

    Item {
        id: nightstandAodController
        visible: false

        property bool busy: false
        property bool syncRequested: false
        property bool profileChangePending: false
        property bool profileInspectionBusy: false
        property string activeProfileId: ""
        property int generation: 0
        property string transactionKind: ""
        property string transactionProfileId: ""
        property int transactionGeneration: -1
        readonly property string baseProfileId:
            nightstandAodOverrideProfileId.value
        readonly property bool overrideApplied:
            nightstandAodOverrideApplied.value

        function clearOverride() {
            nightstandAodOverrideActive.value = false
            nightstandAodOverrideProfileId.value = ""
            nightstandAodOverridePrevious.value = false
            nightstandAodOverrideApplied.value = false
        }

        function finish() {
            busy = false
            transactionKind = ""
            transactionProfileId = ""
            transactionGeneration = -1
            if (profileChangePending || syncRequested) {
                profileChangePending = false
                syncRequested = false
                inspectProfileChange()
            }
        }

        function fault(message) {
            nightstandAodOverrideFault.value = message
            nightstandAodOverrideApplied.value = false
        }

        function applyFailure(mayHaveMutated, detail) {
            var state = BatteryUi.nightstandApplyFailure(
                nightstandAlwaysOnDisplay.value, mayHaveMutated, detail)
            nightstandAodOverrideActive.value = state.overrideActive
            if (!state.overrideActive) {
                nightstandAodOverrideProfileId.value = ""
                nightstandAodOverridePrevious.value = false
            }
            nightstandAodOverrideApplied.value = state.applied
            nightstandAodOverrideFault.value = state.fault
        }

        function restoreFailure(detail) {
            var state = BatteryUi.nightstandRestoreFailure(
                nightstandAlwaysOnDisplay.value, detail)
            nightstandAodOverrideActive.value = state.overrideActive
            nightstandAodOverrideApplied.value = state.applied
            nightstandAodOverrideFault.value = state.fault
        }

        function sync() {
            ++generation
            syncRequested = true
            if (busy || profileInspectionBusy) {
                profileChangePending = true
                return
            }
            syncRequested = false
            profileChangePending = false
            inspectProfileChange()
        }

        function profileChanged() {
            ++generation
            profileChangePending = true
            if (!busy && !profileInspectionBusy) {
                profileChangePending = false
                inspectProfileChange()
            }
        }

        function inspectProfileChange() {
            if (busy || profileInspectionBusy) {
                profileChangePending = true
                return
            }

            profileInspectionBusy = true
            var inspectedGeneration = generation
            powerProfileDbus.typedCall("GetActiveProfile", [],
                function(profileId) {
                    if (!profileId) {
                        var emptyProfile =
                            BatteryUi.nightstandEmptyActiveProfileAction(
                                nightstandAodOverrideActive.value === true,
                                nightstandAodOverrideApplied.value === true)
                        if (emptyProfile.action === "fault") {
                            finishProfileInspectionFailure(
                                inspectedGeneration,
                                qsTr("Nightstand active profile read-back was empty"))
                        } else {
                            finishProfileInspection(
                                inspectedGeneration, "none", "", null)
                        }
                        return
                    }
                    activeProfileId = profileId
                    powerProfileDbus.typedCall("GetProfile",
                        [{"type": "s", "value": profileId}],
                        function(result) {
                            var profile
                            try {
                                profile = JSON.parse(result)
                            } catch (error) {
                                finishProfileInspectionFailure(
                                    inspectedGeneration,
                                    qsTr("Nightstand profile change read-back was invalid"))
                                return
                            }
                            var action = BatteryUi.nightstandProfileChangeAction({
                                "busy": busy,
                                "docked": nightstandMode.ready,
                                "requested":
                                    nightstandAlwaysOnDisplay.value === true,
                                "overrideActive":
                                    nightstandAodOverrideActive.value === true,
                                "overrideApplied": overrideApplied,
                                "baseProfileId": baseProfileId,
                                "activeProfileId": profileId,
                                "actualAod":
                                    BatteryUi.profileAodEnabled(profile),
                                "previousAod":
                                    nightstandAodOverridePrevious.value === true
                            })
                            finishProfileInspection(
                                inspectedGeneration, action, profileId, profile)
                        }, function(error) {
                            finishProfileInspectionFailure(
                                inspectedGeneration,
                                qsTr("Nightstand profile change read-back failed: %1").arg(error))
                        })
                }, function(error) {
                    finishProfileInspectionFailure(
                        inspectedGeneration,
                        qsTr("Nightstand active profile read-back failed: %1").arg(error))
                })
        }

        function finishProfileInspectionFailure(inspectedGeneration, detail) {
            profileInspectionBusy = false
            if (inspectedGeneration !== generation || profileChangePending) {
                profileChangePending = false
                inspectProfileChange()
                return
            }
            fault(detail)
        }

        function finishProfileInspection(inspectedGeneration, action,
                                         profileId, profile) {
            profileInspectionBusy = false
            if (inspectedGeneration !== generation || profileChangePending) {
                profileChangePending = false
                inspectProfileChange()
                return
            }

            if (action === "none") {
                if (nightstandMode.ready && nightstandAlwaysOnDisplay.value
                        && BatteryUi.profileAodEnabled(profile) === true) {
                    nightstandAodOverrideApplied.value = true
                    nightstandAodOverrideFault.value = ""
                } else if (!nightstandAodOverrideActive.value) {
                    nightstandAodOverrideApplied.value = false
                    nightstandAodOverrideFault.value = ""
                }
                return
            }
            if (action === "confirm_apply") {
                nightstandAodOverrideApplied.value = true
                nightstandAodOverrideFault.value = ""
                return
            }
            if (action === "confirm_restore") {
                clearOverride()
                nightstandAodOverrideFault.value = ""
                return
            }
            if (action === "apply") {
                apply()
                return
            }
            if (action === "restore") {
                restore(false)
                return
            }
            if (action === "restore_then_apply") {
                restore(nightstandMode.ready
                    && nightstandAlwaysOnDisplay.value)
            }
        }

        function apply() {
            if (!nightstandMode.ready || !nightstandAlwaysOnDisplay.value
                    || busy || nightstandAodOverrideActive.value)
                return

            busy = true
            transactionKind = "apply-read"
            transactionProfileId = ""
            transactionGeneration = generation
            nightstandAodOverrideFault.value = ""
            powerProfileDbus.typedCall("GetActiveProfile", [],
                function(profileId) {
                    if (!profileId) {
                        applyFailure(false,
                            qsTr("Nightstand AOD unavailable: no active profile"))
                        finish()
                        return
                    }

                    powerProfileDbus.typedCall("GetProfile",
                        [{"type": "s", "value": profileId}],
                        function(result) {
                            var profile
                            try {
                                profile = JSON.parse(result)
                            } catch (error) {
                                applyFailure(false,
                                    qsTr("Nightstand AOD unavailable: invalid profile"))
                                finish()
                                return
                            }

                            var previous = BatteryUi.profileAodEnabled(profile)
                            if (previous === true) {
                                clearOverride()
                                nightstandAodOverrideApplied.value = true
                                nightstandAodOverrideFault.value = ""
                                finish()
                                return
                            }
                            if (previous === null) {
                                applyFailure(false,
                                    qsTr("Nightstand AOD unavailable: profile AOD state unknown"))
                                finish()
                                return
                            }

                            nightstandAodOverrideActive.value = true
                            nightstandAodOverrideProfileId.value = profileId
                            nightstandAodOverridePrevious.value = previous
                            nightstandAodOverrideApplied.value = false
                            updateProfile(profileId,
                                BatteryUi.profileWithAod(profile, true),
                                true, false)
                        }, function(error) {
                            applyFailure(false,
                                qsTr("Nightstand AOD unavailable: %1").arg(error))
                            finish()
                        })
                }, function(error) {
                    applyFailure(false,
                        qsTr("Nightstand AOD unavailable: %1").arg(error))
                    finish()
                })
        }

        function updateProfile(profileId, profile, applyingOverride,
                               reapplyAfterRestore) {
            transactionKind = applyingOverride ? "apply" : "restore"
            transactionProfileId = profileId
            transactionGeneration = generation
            powerProfileDbus.typedCall("UpdateProfile",
                [{"type": "s", "value": JSON.stringify(profile)}],
                function(success) {
                    if (success !== true) {
                        if (applyingOverride) {
                            clearOverride()
                            applyFailure(false,
                                qsTr("bolide-powerd rejected the Nightstand AOD apply"))
                        } else {
                            restoreFailure(
                                qsTr("bolide-powerd rejected the Nightstand AOD restore"))
                        }
                        finish()
                        return
                    }
                    verifyProfile(profileId,
                        BatteryUi.profileAodEnabled(profile),
                        applyingOverride, reapplyAfterRestore)
                }, function(error) {
                    if (applyingOverride) {
                        applyFailure(true,
                            qsTr("Nightstand AOD apply is unconfirmed: %1").arg(error))
                    } else {
                        restoreFailure(
                            qsTr("Nightstand AOD restore is unconfirmed: %1").arg(error))
                    }
                    finish()
                })
        }

        function verifyProfile(profileId, expected, applyingOverride,
                               reapplyAfterRestore) {
            powerProfileDbus.typedCall("GetProfile",
                [{"type": "s", "value": profileId}],
                function(result) {
                    var profile
                    try {
                        profile = JSON.parse(result)
                    } catch (error) {
                        if (applyingOverride) {
                            applyFailure(true,
                                qsTr("Nightstand AOD read-back was invalid: %1").arg(error))
                        } else {
                            restoreFailure(
                                qsTr("Nightstand AOD restore read-back was invalid: %1").arg(error))
                        }
                        finish()
                        return
                    }

                    if (BatteryUi.profileAodEnabled(profile) !== expected) {
                        if (applyingOverride) {
                            applyFailure(true,
                                qsTr("Nightstand AOD read-back differs from the requested state"))
                        } else {
                            restoreFailure(
                                qsTr("Nightstand AOD restore read-back differs from the previous state"))
                        }
                        finish()
                        return
                    }

                    if (applyingOverride) {
                        nightstandAodOverrideFault.value = ""
                        nightstandAodOverrideApplied.value = true
                    } else {
                        var restoration =
                            BatteryUi.nightstandRestoreVerification({
                                "overrideActive":
                                    nightstandAodOverrideActive.value === true,
                                "baseProfileId": baseProfileId,
                                "previousAod":
                                    nightstandAodOverridePrevious.value === true
                            }, profileId, BatteryUi.profileAodEnabled(profile))
                        if (!restoration.restored) {
                            restoreFailure(
                                qsTr("Nightstand AOD restore did not verify the base profile"))
                            finish()
                            return
                        }
                        clearOverride()
                        nightstandAodOverrideFault.value = ""
                        if (reapplyAfterRestore)
                            syncRequested = true
                    }
                    finish()
                }, function(error) {
                    if (applyingOverride) {
                        applyFailure(true,
                            qsTr("Nightstand AOD read-back failed: %1").arg(error))
                    } else {
                        restoreFailure(
                            qsTr("Nightstand AOD restore read-back failed: %1").arg(error))
                    }
                    finish()
                })
        }

        function restore(reapplyAfterRestore) {
            if (busy) {
                syncRequested = true
                return
            }
            if (!nightstandAodOverrideActive.value) {
                nightstandAodOverrideApplied.value = false
                return
            }

            busy = true
            transactionKind = "restore-read"
            transactionProfileId =
                nightstandAodOverrideProfileId.value
            transactionGeneration = generation
            var profileId = BatteryUi.nightstandRestoreTarget({
                "overrideActive": nightstandAodOverrideActive.value === true,
                "baseProfileId": baseProfileId
            })
            var previous = nightstandAodOverridePrevious.value === true
            if (!profileId) {
                restoreFailure(
                    qsTr("Cannot restore Nightstand AOD: profile ID unavailable"))
                finish()
                return
            }

            powerProfileDbus.typedCall("GetProfile",
                [{"type": "s", "value": profileId}],
                function(result) {
                    var profile
                    try {
                        profile = JSON.parse(result)
                    } catch (error) {
                        restoreFailure(
                            qsTr("Cannot restore Nightstand AOD: invalid profile"))
                        finish()
                        return
                    }

                    var restoration =
                        BatteryUi.nightstandRestoreVerification({
                            "overrideActive":
                                nightstandAodOverrideActive.value === true,
                            "baseProfileId": baseProfileId,
                            "previousAod": previous
                        }, profileId, BatteryUi.profileAodEnabled(profile))
                    if (restoration.restored) {
                        clearOverride()
                        nightstandAodOverrideFault.value = ""
                        if (reapplyAfterRestore)
                            syncRequested = true
                        finish()
                        return
                    }

                    updateProfile(profileId,
                        BatteryUi.profileWithAod(profile, previous),
                        false, reapplyAfterRestore)
                }, function(error) {
                    restoreFailure(
                        qsTr("Cannot restore Nightstand AOD: %1").arg(error))
                    finish()
                })
        }

        Component.onDestruction: restore(false)
    }

    Connections {
        target: localeManager
        function onChangesObserverChanged() {
            var watchFaceSourceBackup = watchFaceSource.value
            watchFaceSource.value = ""
            watchFaceSource.value = watchFaceSourceBackup
            var appLauncherSourceBackup = appLauncherSource.value
            appLauncherSource.value = ""
            appLauncherSource.value = appLauncherSourceBackup
        }
    }

    Component {
        id: topPanel
        QuickPanel { displayActive: Lipstick.compositor.displayOn }
    }
    SidePages {
        id: sidePages
        panelsGrid: grid
        events: Component { Today { launcher: launcherModel } }
        notifications: Component { NotificationsPanel { panelsGrid: grid } }
        workout: Component { WorkoutPanel { } }
    }
    Component {
        id: centerPanel;
        Item {
            id: centerPanelItem
            readonly property bool watchfaceVisible:
                !desktop.watchfaceChooserRequested
                && grid.currentHorizontalPos === 0
                && grid.currentVerticalPos === 0
            property bool nightstandWatchfaceActive: nightstandMode.active && nightstandUseCustomWatchface.value && watchfaceNightstandSource.value != watchFaceSource.value
            property bool ambientWatchfaceActive: displayAmbient && !nightstandWatchfaceActive && ambientUseCustomWatchface.value && watchfaceAmbientSource.value != watchFaceSource.value
            readonly property bool watchfaceLoadError:
                nightstandWatchfaceActive
                ? nightstandWatchfaceLoader.status === Loader.Error
                : (ambientWatchfaceActive
                   ? ambientWatchfaceLoader.status === Loader.Error
                   : watchfaceLoader.status === Loader.Error)

            function retryWatchface() {
                var loader = nightstandWatchfaceActive
                    ? nightstandWatchfaceLoader
                    : (ambientWatchfaceActive ? ambientWatchfaceLoader : watchfaceLoader)
                loader.source = ""
                if (nightstandWatchfaceActive)
                    loader.source = Qt.binding(function() {
                        return watchfaceNightstandSource.value
                    })
                else if (ambientWatchfaceActive)
                    loader.source = Qt.binding(function() {
                        return watchfaceAmbientSource.value
                    })
                else
                    loader.source = Qt.binding(function() {
                        return watchFaceSource.value
                    })
            }

            function restoreDefaultWatchface() {
                if (nightstandWatchfaceActive)
                    watchfaceNightstandSource.value =
                        watchfaceNightstandSource.defaultValue
                else if (ambientWatchfaceActive)
                    watchfaceAmbientSource.value =
                        watchfaceAmbientSource.defaultValue
                else
                    watchFaceSource.value = watchFaceSource.defaultValue
            }

            // White is what the faces draw anyway, so it costs nothing.
            Item {
                objectName: "watchfaceStage"
                anchors.fill: parent
                layer.enabled: !faceColors.plain
                layer.effect: FaceTint {
                    tint: faceColors.first
                    tintTo: faceColors.last
                    direction: faceColors.direction
                }

                Loader {
                    id: nightstandWatchfaceLoader
                    active: centerPanelItem.nightstandWatchfaceActive
                    opacity: nightstandWatchfaceActive ? 1.0 : 0.0
                    visible: opacity
                    anchors.fill: parent
                    source: active ? watchfaceNightstandSource.value : ""
                    Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.InCirc } }
                }
                Loader {
                    id: ambientWatchfaceLoader
                    // Stay resident and visible (even at opacity 0) whenever the
                    // feature is configured, not just while displayAmbient is
                    // true: the face must be able to refresh its cached steps
                    // and heart-rate like any other face while fully awake, so
                    // it has fresh-ish data the instant ambient kicks in (it
                    // must not perform new health D-Bus calls while ambient).
                    active: ambientUseCustomWatchface.value
                        && watchfaceAmbientSource.value != watchFaceSource.value
                    visible: active
                    opacity: ambientWatchfaceActive ? 1.0 : 0.0
                    anchors.fill: parent
                    source: active ? watchfaceAmbientSource.value : ""
                    Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.InCirc } }
                }
                Loader {
                    id: watchfaceLoader
                    opacity: (!nightstandWatchfaceActive && !ambientWatchfaceActive) ? 1.0 : 0.0
                    visible: opacity
                    Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.InCirc} }
                    anchors.fill: parent
                    source: watchFaceSource.value
                }
            }

            Rectangle {
                id: watchfaceErrorState
                visible: watchfaceLoadError
                anchors.centerIn: parent
                width: Math.min(
                    parent.width
                    - 2 * (DeviceSpecs.hasRoundScreen
                           ? Dims.w(12) : Dims.w(6)),
                    Dims.w(76))
                height: watchfaceErrorColumn.height + Dims.h(8)
                radius: Dims.l(5)
                color: "#E0181818"
                border.color: "#55FFFFFF"
                border.width: 1
                z: 5

                Column {
                    id: watchfaceErrorColumn
                    width: parent.width - Dims.w(8)
                    anchors.centerIn: parent
                    spacing: Dims.h(2)

                    Label {
                        width: parent.width
                        text: qsTr("Watch face unavailable")
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        font {
                            pixelSize: UiScale.textPx(Dims.l(7))
                            family: UiScale.fontFamily
                            bold: true
                        }
                    }

                    Label {
                        width: parent.width
                        text: qsTr("Retry the selected source or restore the default watch face.")
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        color: "#B0FFFFFF"
                        font {
                            pixelSize: UiScale.textPx(Dims.l(5))
                            family: UiScale.fontFamily
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: Dims.w(2)

                        MouseArea {
                            width: (parent.width - parent.spacing) / 2
                            height: UiScale.controlPx(44)
                            onClicked: centerPanelItem.retryWatchface()

                            Rectangle {
                                anchors.fill: parent
                                radius: height / 2
                                color: parent.pressed ? "#803A7BD5" : "#603A7BD5"
                                border.color: "#80FFFFFF"
                            }

                            Label {
                                anchors.fill: parent
                                anchors.margins: Dims.w(2)
                                text: qsTr("Retry")
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                wrapMode: Text.WordWrap
                                font {
                                    pixelSize: UiScale.textPx(Dims.l(5))
                                    family: UiScale.fontFamily
                                    bold: true
                                }
                            }
                        }

                        MouseArea {
                            width: (parent.width - parent.spacing) / 2
                            height: UiScale.controlPx(44)
                            onClicked: centerPanelItem.restoreDefaultWatchface()

                            Rectangle {
                                anchors.fill: parent
                                radius: height / 2
                                color: parent.pressed ? "#80333333" : "#60333333"
                                border.color: "#60FFFFFF"
                            }

                            Label {
                                anchors.fill: parent
                                anchors.margins: Dims.w(2)
                                text: qsTr("Use default")
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                wrapMode: Text.WordWrap
                                font {
                                    pixelSize: UiScale.textPx(Dims.l(5))
                                    family: UiScale.fontFamily
                                    bold: true
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    Component {
        id: bottomPanel
        Loader {
            id: appLauncher
            property bool fakePressed:     false
            property bool toTopAllowed:    true
            property bool toBottomAllowed: true
            property bool toLeftAllowed:   true
            property bool toRightAllowed:  true
            property bool forbidTop: false
            property bool forbidBottom: false
            property bool forbidLeft: false
            property bool forbidRight: false
            source: appLauncherSource.value
            onStatusChanged: {
                if (appLauncher.status == Loader.Ready) {
                    Desktop.appLauncher = appLauncher.item
                }
            }

            Rectangle {
                visible: appLauncher.status === Loader.Error
                anchors.centerIn: parent
                width: Math.min(
                    parent.width
                    - 2 * (DeviceSpecs.hasRoundScreen
                           ? Dims.w(12) : Dims.w(6)),
                    Dims.w(76))
                height: launcherErrorColumn.height + Dims.h(8)
                radius: Dims.l(5)
                color: "#E0181818"
                border.color: "#55FFFFFF"
                border.width: 1
                z: 5

                Column {
                    id: launcherErrorColumn
                    width: parent.width - Dims.w(8)
                    anchors.centerIn: parent
                    spacing: Dims.h(2)

                    Label {
                        width: parent.width
                        text: qsTr("App launcher unavailable")
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        font {
                            pixelSize: UiScale.textPx(Dims.l(7))
                            family: UiScale.fontFamily
                            bold: true
                        }
                    }

                    Label {
                        width: parent.width
                        text: qsTr("Retry loading the selected launcher or return to the watch face.")
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        color: "#B0FFFFFF"
                        font {
                            pixelSize: UiScale.textPx(Dims.l(5))
                            family: UiScale.fontFamily
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: Dims.w(2)

                        MouseArea {
                            width: (parent.width - parent.spacing) / 2
                            height: UiScale.controlPx(44)
                            onClicked: {
                                appLauncher.source = ""
                                appLauncher.source = Qt.binding(function() {
                                    return appLauncherSource.value
                                })
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: height / 2
                                color: parent.pressed ? "#803A7BD5" : "#603A7BD5"
                                border.color: "#80FFFFFF"
                            }

                            Label {
                                anchors.fill: parent
                                anchors.margins: Dims.w(2)
                                text: qsTr("Retry")
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                wrapMode: Text.WordWrap
                                font {
                                    pixelSize: UiScale.textPx(Dims.l(5))
                                    family: UiScale.fontFamily
                                    bold: true
                                }
                            }
                        }

                        MouseArea {
                            width: (parent.width - parent.spacing) / 2
                            height: UiScale.controlPx(44)
                            onClicked: grid.moveTo(0, 0)

                            Rectangle {
                                anchors.fill: parent
                                radius: height / 2
                                color: parent.pressed ? "#80333333" : "#60333333"
                                border.color: "#60FFFFFF"
                            }

                            Label {
                                anchors.fill: parent
                                anchors.margins: Dims.w(2)
                                text: qsTr("Back")
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                wrapMode: Text.WordWrap
                                font {
                                    pixelSize: UiScale.textPx(Dims.l(5))
                                    family: UiScale.fontFamily
                                    bold: true
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    onLauncherColorOverrideChanged: {
        if (launcherColorOverride) {
            bgCenterColor = Qt.binding(function() { return defaultCenterColor })
            bgOuterColor = Qt.binding(function() { return defaultOuterColor })
            wallpaperDarkener.opacity = Math.abs(grid.normalizedVerOffset)*0.4
        } else {
            if (grid.normalizedVerOffset > 0) {
                bgCenterColor = Qt.binding(function() { return launcherCenterColor })
                bgOuterColor = Qt.binding(function() { return launcherOuterColor })
            }
            wallpaperDarkener.opacity = 0
        }
    }

    PanelsGrid {
        id: grid 
        anchors.fill: parent
        enabled: !desktop.watchfaceChooserRequested
            && !desktop.brightnessRequested
        pressAndHoldEnabled: desktop.canOpenWatchfaceChooser()
        onPressAndHold: desktop.openWatchfaceChooser()
        onTouchPressed: if (!displayAmbient) Desktop.touchBoost()
        Component.onCompleted: {
            addPanel(0, 0, centerPanel)
            var al = addPanel(0, 1, bottomPanel)
            addPanel(0, -1, topPanel)
            sidePages.arrange()

            rightIndicator.visible  = Qt.binding(function() { return ((grid.toLeftAllowed   || (grid.currentVerticalPos == 1 && al.toLeftAllowed ))   && (!displayAmbient || sidePages.waitingRight))})
            leftIndicator.visible   = Qt.binding(function() { return ((grid.toRightAllowed  || (grid.currentVerticalPos == 1 && al.toRightAllowed))   && (!displayAmbient || sidePages.waitingLeft))})
            topIndicator.visible    = Qt.binding(function() { return ((grid.toBottomAllowed || (grid.currentVerticalPos == 1 && al.toBottomAllowed )) && !displayAmbient)})
            bottomIndicator.visible = Qt.binding(function() { return ((grid.toTopAllowed    || (grid.currentVerticalPos == 1 && al.toTopAllowed ))    && !displayAmbient)})

            leftIndicator.keepExpanded = Qt.binding(function() { return sidePages.waitingLeft && grid.currentHorizontalPos == 0 && grid.currentVerticalPos == 0 })
            rightIndicator.keepExpanded = Qt.binding(function() { return sidePages.waitingRight && grid.currentHorizontalPos == 0 && grid.currentVerticalPos == 0 })
        }

        onNormalizedHorOffsetChanged: {
            if (displayAmbient) return
            wallpaperAnimation.duration = 0

            wallpaper.anchors.horizontalCenterOffset = normalizedHorOffset*width*(-0.05)
            wallpaperDarkener.opacity = Math.abs(normalizedHorOffset)*0.4
        }
        onNormalizedVerOffsetChanged: {
            if (!displayAmbient) {
                wallpaperAnimation.duration = 0

                wallpaper.anchors.verticalCenterOffset = height*normalizedVerOffset*(-0.05)
            }

            if(normalizedVerOffset == 1 && !launcherColorOverride) {
                bgCenterColor = Qt.binding(function() { return launcherCenterColor })
                bgOuterColor = Qt.binding(function() { return launcherOuterColor })
            }

            else if(normalizedVerOffset > 0 && !launcherColorOverride) {
                bgCenterColor = Qt.rgba(
                            launcherCenterColor.r * normalizedVerOffset + defaultCenterColor.r * (1-normalizedVerOffset),
                            launcherCenterColor.g * normalizedVerOffset + defaultCenterColor.g * (1-normalizedVerOffset),
                            launcherCenterColor.b * normalizedVerOffset + defaultCenterColor.b * (1-normalizedVerOffset)
                        );

                bgOuterColor = Qt.rgba(
                            launcherOuterColor.r * normalizedVerOffset + defaultOuterColor.r * (1-normalizedVerOffset),
                            launcherOuterColor.g * normalizedVerOffset + defaultOuterColor.g * (1-normalizedVerOffset),
                            launcherOuterColor.b * normalizedVerOffset + defaultOuterColor.b * (1-normalizedVerOffset)
                        );
            }
            else {
                bgCenterColor = Qt.binding(function() { return defaultCenterColor })
                bgOuterColor = Qt.binding(function() { return defaultOuterColor })
                if (!displayAmbient) wallpaperDarkener.opacity = Math.abs(normalizedVerOffset)*0.4
            }
        }
    }

    Loader {
        id: watchfaceChooserLoader
        objectName: "watchfaceChooserLoader"
        anchors.fill: parent
        z: 50
        active: desktop.watchfaceChooserRequested
        asynchronous: true
        source: active
            ? "qrc:/qml/settings/WatchfaceChooser.qml" : ""
        onLoaded: {
            if (item)
                item.openingWatchface = watchFaceSource.value
        }
        onStatusChanged: {
            if (status === Loader.Error) {
                console.warn(
                    "[SHELL] Failed to load watch-face chooser: "
                    + source)
                desktop.finishWatchfaceChooser()
            }
        }

        Connections {
            target: watchfaceChooserLoader.item
            ignoreUnknownSignals: true
            function onSelected(source) {
                if (source)
                    watchFaceSource.value = source
                desktop.finishWatchfaceChooser()
            }
            function onCanceled() {
                desktop.finishWatchfaceChooser()
            }
        }
    }

    Loader {
        id: brightnessLoader
        objectName: "brightnessLoader"
        anchors.fill: parent
        z: 45
        active: desktop.brightnessRequested
        asynchronous: true
        source: active ? "qrc:/qml/quickpanel/BrightnessPanel.qml" : ""
        onLoaded: item.display = displaySettings
        onStatusChanged: {
            if (status === Loader.Error) {
                console.warn(
                    "[SHELL] Failed to load brightness panel: " + source)
                desktop.brightnessRequested = false
            }
        }

        Connections {
            target: brightnessLoader.item
            ignoreUnknownSignals: true
            function onClosed() { desktop.brightnessRequested = false }
        }
    }

    // Answers the screen-off button at once; the panel itself follows a moment
    // later. Comes off by itself if the screen stays on after all.
    Rectangle {
        id: screenCover
        objectName: "screenCover"
        anchors.fill: parent
        z: 60
        color: "black"
        visible: false

        MouseArea { anchors.fill: parent; preventStealing: true }

        Timer {
            interval: 3000
            running: screenCover.visible
            onTriggered: screenCover.visible = false
        }
    }

    NotificationIndicator {
        id: notifIndic
        firstColumn: sidePages.notificationsColumn
        anchors.top: parent.top
        anchors.topMargin: Dims.h(5)
        height: Math.max(Dims.h(8), UiScale.controlPx(28))
        width: parent.width
        panelsGrid: grid
    }

    // Muted so the edge hints never compete with the watchface or menus.
    Indicator { id: rightIndicator; edge: Qt.RightEdge; opacity: 0.4 }
    Indicator { id: leftIndicator; edge: Qt.LeftEdge; opacity: 0.4 }
    Indicator { id: topIndicator; edge: Qt.TopEdge; opacity: 0.4 }
    Indicator { id: bottomIndicator; edge: Qt.BottomEdge; opacity: 0.4 }

    Timer {
        id: lockscreenDelay
        interval: 150
        repeat: false
        onTriggered: {
            grid.moveTo(0, 0)
            screenCover.visible = false
        }
    }

    Connections {
        target: Lipstick.compositor
        function onDisplayOff() {
            if (watchfaceChooserRequested)
                cancelWatchfaceChooser()
            lockscreenDelay.start()
        }
     }

// Wallpaper
    ConfigurationValue {
        id: wallpaperSource
        key: "/desktop/bolide/background-filename"
        defaultValue: Wallpaper.defaultSource(Wallpaper.shellRoot)

        function updateWallpaper() {
            var configured = String(wallpaperSource.value || "")
            var source = Wallpaper.canonicalSource(
                configured, Wallpaper.shellRoot)
            if (!Wallpaper.isSolid(source)
                    && !Wallpaper.isBundledImage(source, Wallpaper.shellRoot)
                    && !FileInfo.exists(source)) {
                source = Wallpaper.defaultSource(Wallpaper.shellRoot)
            }
            if (source !== configured) {
                wallpaperSource.value = source
                return
            }
            if (Wallpaper.isSolid(source)) {
                wallpaperLoader.source = ""
                wallpaperLoader.sourceComponent = undefined
            } else if (/\.qml$/i.test(source)) {
                wallpaperLoader.sourceComponent = undefined
                wallpaperLoader.source = source
            } else {
                wallpaperLoader.source = ""
                wallpaperLoader.sourceComponent = imageWallpaper
            }
        }

        function useFallback() {
            wallpaperSource.value =
                Wallpaper.defaultSource(Wallpaper.shellRoot)
        }

        function selectSolid(color) {
            wallpaperSource.value = Wallpaper.solidSource(color)
        }

        Component.onCompleted: updateWallpaper()
        onValueChanged: updateWallpaper()
    }

    Item {
        id: wallpaper
        width: Dims.w(110)
        height:  Dims.h(110)
        visible: wallpaperDarkener.opacity != 1.0
        enabled: visible
        z: -100
        anchors.verticalCenter: parent.verticalCenter
        anchors.horizontalCenter: parent.horizontalCenter
        Behavior on opacity { NumberAnimation { duration: 400 } }

        Rectangle {
            id: solidWallpaper
            anchors.fill: parent
            color: Wallpaper.solidColor(wallpaperSource.value)
            visible: Wallpaper.isSolid(wallpaperSource.value)
        }

        Rectangle {
            anchors.fill: parent
            color: "#000000"
            visible: !solidWallpaper.visible
        }

        Component {
            id: imageWallpaper
            Image {
                source: wallpaperSource.value
                fillMode: Image.PreserveAspectCrop
                onStatusChanged: {
                    if (status === Image.Error)
                        wallpaperSource.useFallback()
                }
            }
        }

        Loader {
            id: wallpaperLoader
            anchors.fill: parent
            onStatusChanged: {
                if (status === Loader.Error)
                    wallpaperSource.useFallback()
            }
        }

        function hasImageFailure() {
            if (wallpaperLoader.status === Loader.Error)
                return true
            if (!wallpaperLoader.item
                    || typeof wallpaperLoader.item.status === "undefined")
                return false
            return wallpaperLoader.item.status === Image.Error
        }
    }

    Rectangle {
        id: wallpaperDarkener
        anchors.fill: wallpaper
        z: -99
        color: "#000000"
        opacity: 0.0
        visible: opacity != 0.0
        Behavior on opacity { NumberAnimation { id:wallpaperAnimation } }
    }

}
