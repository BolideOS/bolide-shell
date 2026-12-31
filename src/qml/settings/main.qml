/*
 * Copyright (C) 2023 - Timo Könnecke <github.com/eLtMosen>
 * Copyright (C) 2016 - Sylvia van Os <iamsylvie@openmailbox.org>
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

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.settings 1.0
import org.bolide.theme 1.0
import Nemo.Configuration 1.0
import org.asteroid.utils 1.0
import "../Wallpaper.js" as Wallpaper

Application {
    id: app

    centerColor: Theme.appCenterColor
    outerColor: Theme.appOuterColor
    property bool menuReady: false
    property bool backgroundSuspended: false

    // Provide bgCenterColor/bgOuterColor for QML wallpapers (e.g. flatmesh.qml)
    // that expect these from the launcher's context.
    property color bgCenterColor: Theme.appCenterColor
    property color bgOuterColor: Theme.appOuterColor

    ConfigurationValue {
        id: wallpaperSource
        key: "/desktop/bolide/background-filename"
        defaultValue: Wallpaper.defaultSource(Wallpaper.shellRoot)

        function updateWallpaper() {
            if (app.backgroundSuspended)
                return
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

        Component.onCompleted: updateWallpaper()
        onValueChanged: updateWallpaper()
    }

    function suspendBackground() {
        if (backgroundSuspended)
            return
        backgroundSuspended = true
        wallpaperLoader.source = ""
        wallpaperLoader.sourceComponent = undefined
    }

    function resumeBackground() {
        if (!backgroundSuspended)
            return
        backgroundSuspended = false
        wallpaperSource.updateWallpaper()
    }

    Component {
        id: imageWallpaper
        Image {
            source: wallpaperSource.value
            asynchronous: true
            cache: true
            fillMode: Image.PreserveAspectCrop
            onStatusChanged: {
                if (status === Image.Error)
                    wallpaperSource.useFallback()
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Wallpaper.solidColor(wallpaperSource.value)
        visible: Wallpaper.isSolid(wallpaperSource.value)
        z: 0
    }

    Loader {
        id: wallpaperLoader
        anchors.fill: parent
        z: 1
        asynchronous: true
        onStatusChanged: {
            if (status === Loader.Error)
                wallpaperSource.useFallback()
        }
    }

    // Keeps menu text legible over bright or busy wallpapers.
    Rectangle {
        objectName: "settingsWallpaperScrim"
        anchors.fill: parent
        z: 2
        color: "black"
        opacity: 0.65
        visible: !Wallpaper.isSolid(wallpaperSource.value)
    }

    ConfigurationValue {
        id: options
        key: "/desktop/bolide/quickpanel/options"
        defaultValue: {
            "batteryBottom": true,
            "batteryAnimation": true,
            "batteryColored": false
        }
    }

    ConfigurationValue {
        id: themeConfig
        key: "/org/bolideos/settings/theme"
        defaultValue: "classic"
    }

    Component.onCompleted: {
        if (themeConfig.value !== "classic")
            Theme.loadTheme(themeConfig.value)
    }

    Component { id: quickPanelLayer; QuickPanelPage {} }
    Component { id: swipePagesLayer; SwipePagesPage {} }
    Component { id: glancesLayer; GlancesPage {} }
    Component { id: timeLayer; TimePage {} }
    Component { id: dateLayer; DatePage {} }
    Component { id: timezoneLayer; TimezonePage {} }
    Component { id: languageLayer; LanguagePage {} }
    Component { id: bluetoothLayer; BluetoothPage {} }
    Component { id: wifiLayer; WiFiPage {} }
    Component { id: syncScheduleLayer; SyncSchedulePage {} }
    Component { id: displayLayer; DisplayPage {} }
    Component { id: soundLayer; SoundPage {} }
    Component { id: nightstandLayer; NightstandPage {} }
    Component {
        id: nightstandWatchfaceLayer
        NightstandWatchfacePage {}
    }
    Component {
        id: ambientWatchfaceLayer
        AmbientWatchfacePage {}
    }
    Component { id: unitsLayer; UnitsPage {} }
    Component { id: calendarLayer; CalendarPage {} }
    Component {
        id: wallpaperLayer
        WallpaperPage {
            id: wallpaperPage
            onPreviewRequested: app.previewWallpaper(wallpaperPage, source)
        }
    }
    Component {
        id: wallpaperPreviewLayer
        WallpaperPreviewPage {
            onCancelled: app.backRequested()
            onAccepted: {
                picker.select(source)
                layerStack.pop(layerStack.currentLayer)
                app.backRequested()
            }
        }
    }
    Component {
        id: watchfaceLayer
        WatchfacePage {
            onBackgroundSettingsRequested:
                layerStack.push(strideBackgroundLayer)
        }
    }
    Component {
        id: strideBackgroundLayer
        Item {
            objectName: "strideBackgroundPage"
            WallpaperPage {
                id: backgroundPicker
                anchors.fill: parent
                anchors.topMargin: title.height
                configurationKey: "/desktop/bolide/watchfaces/stride/background"
                defaultBackground: "solid:#000000"
                offerWatchWallpaper: true
                onPreviewRequested:
                    app.previewWallpaper(backgroundPicker, source)
            }
            PageTitle {
                id: title
                text: qsTr("Background")
            }
        }
    }
    Component { id: launcherLayer; LauncherPage {} }
    Component { id: usbLayer; USBPage {} }
    Component { id: powerLayer; PowerPage {} }
    Component { id: powerManagerLayer; PowerManagerPage {} }
    Component { id: powerManagementLayer; PowerManagementPage {} }
    Component { id: workoutPowerLayer; WorkoutPowerPage {} }
    Component { id: healthLayer; HealthPage {} }
    Component { id: weatherDetailLayer; GlanceDetailPage { detailKey: "weather" } }
    Component { id: sunDetailLayer; GlanceDetailPage { detailKey: "sun" } }
    Component { id: vo2DetailLayer; GlanceDetailPage { detailKey: "vo2" } }
    Component { id: trainingDetailLayer; GlanceDetailPage { detailKey: "training" } }
    Component { id: trainingEffectDetailLayer; GlanceDetailPage { detailKey: "training-effect" } }
    Component { id: enduranceDetailLayer; GlanceDetailPage { detailKey: "endurance" } }
    Component { id: lastActivityDetailLayer; GlanceDetailPage { detailKey: "last-activity" } }
    Component { id: stepsDetailLayer; GlanceDetailPage { detailKey: "steps" } }
    Component { id: heartRateDetailLayer; GlanceDetailPage { detailKey: "heart-rate" } }
    Component { id: sleepDetailLayer; GlanceDetailPage { detailKey: "sleep" } }
    Component { id: caloriesDetailLayer; GlanceDetailPage { detailKey: "calories" } }
    Component { id: readinessDetailLayer; GlanceDetailPage { detailKey: "readiness" } }
    Component { id: aboutLayer; AboutPage {} }
    Component { id: themeLayer; ThemePage {} }

    Item {
        id: layerStack
        objectName: "settingsLayerStack"
        anchors.fill: parent
        z: 3
        property Component firstPage: firstPageComponent
        property var firstPageItem: null
        property var layers: []
        property var pendingIncubator: null
        property string pendingPageKey: ""
        property real pageRequestedAtMs: 0
        // True while a page requested from outside the Settings menu is
        // being created: the menu it is stacked on must not be shown.
        property bool directPagePending: false
        readonly property var currentLayer:
            layers.length > 0
            ? layers[layers.length - 1]
            : null
        readonly property bool pageCreationPending:
            pendingIncubator !== null

        function prepareProperties(properties, depth) {
            var result = {}
            if (properties) {
                for (var key in properties)
                    result[key] = properties[key]
            }
            result.width = Qt.binding(function() {
                return layerStack.width
            })
            result.height = Qt.binding(function() {
                return layerStack.height
            })
            result.depth = depth
            result.x = 0
            result.y = 0
            result.clip = true
            result.visible = depth > 0 ? true : false
            result.pop = function() {
                return layerStack.pop(layerStack.currentLayer)
            }
            return result
        }

        function updateRootVisibility() {
            if (firstPageItem)
                firstPageItem.visible =
                    layers.length === 0 && !directPagePending
        }

        function createFirstPage() {
            if (firstPageItem || !firstPage
                    || firstPage.status !== Component.Ready)
                return
            firstPageItem = firstPage.createObject(
                layerStack, prepareProperties({}, 0))
            if (!firstPageItem) {
                console.warn(
                    "[SHELL] Failed to create Settings root: "
                    + firstPage.errorString())
                return
            }
            updateRootVisibility()
        }

        function clearPendingIncubator() {
            var incubator = pendingIncubator
            pendingIncubator = null
            pendingPageKey = ""
            pageRequestedAtMs = 0
            directPagePending = false
            updateRootVisibility()
            if (incubator && incubator.clear)
                incubator.clear()
        }

        function finishPush(incubator, status) {
            if (incubator !== pendingIncubator)
                return
            if (status === Component.Loading
                    || status === Component.Null)
                return

            var key = pendingPageKey
            var requestedAtMs = pageRequestedAtMs
            if (status === Component.Error || !incubator.object) {
                console.warn(
                    "[SHELL] Failed to create Settings page"
                    + (key.length ? " " + key : ""))
                if (pendingIncubator)
                    clearPendingIncubator()
                return
            }

            var layer = incubator.object
            pendingIncubator = null
            pendingPageKey = ""
            pageRequestedAtMs = 0
            directPagePending = false
            if (firstPageItem)
                firstPageItem.visible = false
            for (var i = 0; i < layers.length; i++)
                layers[i].visible = false
            var next = layers.slice()
            next.push(layer)
            layer.visible = true
            layers = next
            if (requestedAtMs > 0) {
                console.warn(
                    "[SHELL] Settings page " + key + " ready in "
                    + (Date.now() - requestedAtMs) + "ms")
            }
        }

        function push(component, properties) {
            if (!component) {
                console.warn(
                    "[SHELL] Cannot push a null Settings component")
                return null
            }
            if (component.status !== Component.Ready) {
                console.warn(
                    "[SHELL] Settings component is not ready")
                return null
            }
            var queuedPageKey = pendingPageKey
            var queuedPageRequestedAtMs = pageRequestedAtMs
            if (pendingIncubator)
                clearPendingIncubator()
            pendingPageKey = queuedPageKey
            pageRequestedAtMs = queuedPageRequestedAtMs
            var pageProperties =
                prepareProperties(properties, layers.length + 1)
            pageProperties.visible = false
            var incubator = component.incubateObject(
                layerStack, pageProperties, Qt.Asynchronous)
            if (!incubator) {
                console.warn(
                    "[SHELL] Failed to incubate Settings page: "
                    + component.errorString())
                return null
            }
            pendingIncubator = incubator
            incubator.onStatusChanged = function(status) {
                layerStack.finishPush(incubator, status)
            }
            finishPush(incubator, incubator.status)
            return incubator
        }

        function pop(layer) {
            if (pageCreationPending) {
                clearPendingIncubator()
                return true
            }
            if (layers.length === 0)
                return false
            if (layer && layer !== layers[layers.length - 1])
                return false
            var next = layers.slice()
            var removed = next.pop()
            if (removed)
                removed.destroy()
            layers = next
            for (var i = 0; i < layers.length; i++)
                layers[i].visible = i === layers.length - 1
            updateRootVisibility()
            return true
        }

        Component.onCompleted: createFirstPage()
        onFirstPageChanged: createFirstPage()

        SwipeBackArea {
            objectName: "settingsSwipeBack"
            anchors.fill: parent
            z: 10
            // The menu below the pages handles its own sideways swipes.
            swipeEnabled: !!layerStack.currentLayer
                && layerStack.currentLayer.reordering !== true
            onBack: app.backRequested()
        }
    }

    // The panel around Settings answers this: one page back, or close.
    signal backRequested()

    function previewWallpaper(picker, source) {
        if (!layerStack.pageCreationPending)
            layerStack.push(wallpaperPreviewLayer,
                            {"picker": picker, "source": source})
    }

    // openPage(key) keeps its original single-argument signature so existing
    // QMetaObject::invokeMethod callers (C++ tests, the D-Bus deep-link path)
    // keep matching it by arity. openPageWithProperties(key, properties)
    // carries the new optional "properties" payload, forwarded to
    // layerStack.push() as initial property values, e.g.
    // {"highlightSection": "wifi"} for the Power management deep links below.
    function openPage(key) {
        return openPageWithProperties(key, undefined)
    }

    function openPageWithProperties(key, properties) {
        if (key === "workouts") {
            fitnessHost.requestWorkoutsPage()
            return true
        }
        var pages = {
            "quickpanel": quickPanelLayer,
            "swipepages": swipePagesLayer,
            "glances": glancesLayer,
            "time": timeLayer,
            "date": dateLayer,
            "timezone": timezoneLayer,
            "language": languageLayer,
            "bluetooth": bluetoothLayer,
            "wifi": wifiLayer,
            // Scheduled sync lives under Battery > Radios & sync; this key
            // is kept so existing callers still land on that section.
            "syncschedule": powerManagementLayer,
            "display": displayLayer,
            "sound": soundLayer,
            "nightstand": nightstandLayer,
            "nightstandwatchface": nightstandWatchfaceLayer,
            "ambientwatchface": ambientWatchfaceLayer,
            "units": unitsLayer,
            "calendar": calendarLayer,
            "wallpaper": wallpaperLayer,
            "watchface": watchfaceLayer,
            "launcher": launcherLayer,
            "usb": usbLayer,
            "power": powerLayer,
            "powermanager": powerManagerLayer,
            "powermanagement": powerManagementLayer,
            "workoutpower": workoutPowerLayer,
            "health": healthLayer,
            "weather-detail": weatherDetailLayer,
            "sun-detail": sunDetailLayer,
            "vo2-detail": vo2DetailLayer,
            "training-detail": trainingDetailLayer,
            "training-effect-detail": trainingEffectDetailLayer,
            "endurance-detail": enduranceDetailLayer,
            "last-activity-detail": lastActivityDetailLayer,
            "steps-detail": stepsDetailLayer,
            "heart-rate-detail": heartRateDetailLayer,
            "sleep-detail": sleepDetailLayer,
            "calories-detail": caloriesDetailLayer,
            "readiness-detail": readinessDetailLayer,
            "about": aboutLayer,
            "theme": themeLayer
        }
        var page = pages[key]
        if (!page) {
            console.warn("[SHELL] Unknown settings page: " + key)
            return false
        }
        if (key === "syncschedule" && !properties)
            properties = {"highlightSection": "sync"}
        console.warn("[SHELL] Opening settings page " + key)
        layerStack.pendingPageKey = key
        layerStack.pageRequestedAtMs = Date.now()
        var incubator = layerStack.push(page, properties)
        if (!incubator) {
            layerStack.pendingPageKey = ""
            layerStack.pageRequestedAtMs = 0
            return false
        }
        return true
    }

    // Entry point for pages requested from outside the Settings menu
    // (the Glances editor, the D-Bus settingsPageRequested path). The root
    // menu stays hidden until the requested page is ready, so the user never
    // sees a menu they did not ask for while the page is being created.
    function openPageDirect(key) {
        var opened = openPage(key)
        if (opened && layerStack.pageCreationPending) {
            layerStack.directPagePending = true
            layerStack.updateRootVisibility()
        }
        return opened
    }

    Component {
        id: firstPageComponent

        SnapListView {
            id: settingsList
            objectName: "settingsRootList"
            anchors.fill: parent

            model: ListModel { id: menuModel }

            delegate: CompactListItem {
                title: model.title
                iconName: model.pageKey === "quickpanel"
                    ? (options.value.batteryBottom ? "ios-quickpanel-batterybottom" : "ios-quickpanel-batterytop")
                    : model.iconName
                highlight: ListView.isCurrentItem
                onClicked: {
                    settingsList.currentIndex = index
                    app.openPage(model.pageKey)
                }
            }

            MouseArea {
                id: settingsListInput
                anchors.fill: parent
                z: 100
                preventStealing: true

                property real pressX: 0
                property real pressY: 0
                property real pressContentY: 0
                property int pressIndex: 0
                property bool moved: false
                property bool sideways: false

                onPressed: {
                    pressX = mouse.x
                    pressY = mouse.y
                    pressContentY = settingsList.contentY
                    pressIndex = settingsList.currentIndex
                    moved = false
                    sideways = false
                }
                onPositionChanged: {
                    var delta = mouse.y - pressY
                    var across = Math.abs(mouse.x - pressX)
                    if (!moved && across > 8 && across > Math.abs(delta))
                        sideways = true
                    if (sideways)
                        return
                    if (Math.abs(delta) > 8)
                        moved = true
                    if (moved)
                        settingsList.contentY = pressContentY - delta
                }
                onReleased: {
                    if (sideways) {
                        if (mouse.x - pressX >= width * 0.15)
                            app.backRequested()
                        return
                    }
                    if (!moved) {
                        var row = settingsList.indexAt(
                            settingsList.width / 2,
                            settingsList.contentY + mouse.y)
                        if (row < 0)
                            row = settingsList.currentIndex
                        var target = Math.max(
                            0, Math.min(menuModel.count - 1, row))
                        settingsList.currentIndex = target
                        settingsList.positionViewAtIndex(
                            target, ListView.Center)
                        var page = menuModel.get(target)
                        if (page)
                            app.openPage(page.pageKey)
                        return
                    }

                    var next = settingsList.indexAt(
                        settingsList.width / 2,
                        settingsList.contentY
                            + settingsList.height / 2)
                    if (next < 0) {
                        var delta = mouse.y - pressY
                        var step = Math.max(
                            1, Math.round(Math.abs(delta)
                                          / settingsList.itemHeight))
                        next = pressIndex
                        if (delta < 0)
                            next += step
                        else
                            next -= step
                    }
                    next = Math.max(
                        0, Math.min(menuModel.count - 1, next))
                    settingsList.currentIndex = next
                    settingsList.positionViewAtIndex(
                        next, ListView.Center)
                }
                onCanceled: moved = true
            }

            Component.onCompleted: {
                app.menuReady = true
                //% "Display"
                menuModel.append({title: qsTr("Display"), iconName: "ios-display-outline", pageKey: "display"})
                //% "Nightstand"
                menuModel.append({title: qsTr("Nightstand"), iconName: "ios-moon-outline", pageKey: "nightstand"})
                //% "Quick Panel"
                menuModel.append({title: qsTr("Quick Panel"), iconName: "ios-quickpanel-batterybottom", pageKey: "quickpanel"})
                //% "Swipe pages"
                menuModel.append({title: qsTr("Swipe pages"), iconName: "ios-swap", pageKey: "swipepages"})
                //% "Glances"
                menuModel.append({title: qsTr("Glances"), iconName: "ios-star-outline", pageKey: "glances"})
                if (DeviceSpecs.hasSpeaker) {
                    //% "Sound"
                    menuModel.append({title: qsTr("Sound"), iconName: "ios-sound-outline", pageKey: "sound"})
                }
                //% "Wallpaper"
                menuModel.append({title: qsTr("Wallpaper"), iconName: "ios-wallpaper-outline", pageKey: "wallpaper"})
                //% "Theme"
                menuModel.append({title: qsTr("Theme"), iconName: "ios-color-palette-outline", pageKey: "theme"})
                //% "Watch face"
                menuModel.append({title: qsTr("Watch face"), iconName: "ios-watchface-outline", pageKey: "watchface"})
                //% "Launcher"
                menuModel.append({title: qsTr("Launcher"), iconName: "ios-launcher-outline", pageKey: "launcher"})
                //% "Time"
                menuModel.append({title: qsTr("Time"), iconName: "ios-clock-outline", pageKey: "time"})
                //% "Date"
                menuModel.append({title: qsTr("Date"), iconName: "ios-date-outline", pageKey: "date"})
                //% "Units"
                menuModel.append({title: qsTr("Units"), iconName: "ios-units-outline", pageKey: "units"})
                //% "Calendar"
                menuModel.append({title: qsTr("Calendar"), iconName: "ios-calendar-outline", pageKey: "calendar"})
                //% "Language"
                menuModel.append({title: qsTr("Language"), iconName: "ios-earth-outline", pageKey: "language"})
                //% "Time zone"
                menuModel.append({title: qsTr("Time zone"), iconName: "ios-globe-outline", pageKey: "timezone"})
                if (DeviceSpecs.hasWlan) {
                    //% "Wi-Fi"
                    menuModel.append({title: qsTr("Wi-Fi"), iconName: "ios-wifi-outline", pageKey: "wifi"})
                }
                //% "Bluetooth"
                menuModel.append({title: qsTr("Bluetooth"), iconName: "ios-bluetooth-outline", pageKey: "bluetooth"})
                //% "USB"
                menuModel.append({title: qsTr("USB"), iconName: "ios-usb", pageKey: "usb"})
                //% "Power"
                menuModel.append({title: qsTr("Power"), iconName: "ios-power-outline", pageKey: "power"})
                //% "Battery Profile Manager"
                menuModel.append({title: qsTr("Battery"), iconName: "ios-battery-full", pageKey: "powermanager"})
                //% "Health"
                menuModel.append({title: qsTr("Health"), iconName: "ios-heart-outline", pageKey: "health"})
                //% "About"
                menuModel.append({title: qsTr("About"), iconName: "ios-help-circle-outline", pageKey: "about"})
            }

        }
    }
    function backToMainMenu() {
        layerStack.clearPendingIncubator()
        while (layerStack.layers.length > 0) {
            layerStack.pop(layerStack.currentLayer)
        }
    }

    // True while the page on screen is the first one opened from the root.
    function onFirstLayer() {
        return layerStack.layers.length
            + (layerStack.pageCreationPending ? 1 : 0) === 1
    }

    function canGoBack() {
        return layerStack.layers.length > 0
            || layerStack.pageCreationPending
    }

    function goBack() {
        if (layerStack.pageCreationPending) {
            layerStack.pop()
            return true
        }
        if (layerStack.layers.length > 0) {
            layerStack.pop(layerStack.currentLayer)
            return true
        }
        return false
    }
}
