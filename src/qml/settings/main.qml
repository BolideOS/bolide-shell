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
import org.asteroid.settings 1.0
import org.asteroid.theme 1.0
import Nemo.Configuration 1.0

Application {
    id: app

    centerColor: Theme.appCenterColor
    outerColor: Theme.appOuterColor

    // Provide bgCenterColor/bgOuterColor for QML wallpapers (e.g. flatmesh.qml)
    // that expect these from the launcher's context.
    property color bgCenterColor: Theme.appCenterColor
    property color bgOuterColor: Theme.appOuterColor

    ConfigurationValue {
        id: wallpaperSource
        key: "/desktop/bolide/background-filename"
        defaultValue: ""

        function updateWallpaper() {
            var endsWithQml = /qml$/;
            if (wallpaperSource.value && wallpaperSource.value !== "") {
                if (endsWithQml.test(wallpaperSource.value)) {
                    wallpaperLoader.sourceComponent = undefined
                    wallpaperLoader.source = wallpaperSource.value
                } else {
                    wallpaperLoader.source = ""
                    wallpaperLoader.sourceComponent = imageWallpaper
                }
            } else {
                wallpaperLoader.source = ""
                wallpaperLoader.sourceComponent = undefined
            }
        }
        Component.onCompleted: updateWallpaper()
        onValueChanged: updateWallpaper()
    }

    Component {
        id: imageWallpaper
        Image {
            source: wallpaperSource.value
            fillMode: Image.PreserveAspectCrop
        }
    }

    Loader {
        id: wallpaperLoader
        anchors.fill: parent
        z: 1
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

    Component { id: quickPanelLayer;         QuickPanelPage { } }
    Component { id: timeLayer;                  TimePage       { } }
    Component { id: dateLayer;                  DatePage       { } }
    Component { id: timezoneLayer;              TimezonePage   { } }
    Component { id: languageLayer;              LanguagePage   { } }
    Component { id: bluetoothLayer;             BluetoothPage  { } }
    Component { id: displayLayer;               DisplayPage    { } }
    Component { id: soundLayer;                 SoundPage      { } }
    Component { id: nightstandLayer;            NightstandPage { } }
    Component { id: nightstandWatchfaceLayer;   NightstandWatchfacePage { } }
    Component { id: unitsLayer;                 UnitsPage      { } }
    Component { id: wallpaperLayer;             WallpaperPage  { } }
    Component { id: watchfaceLayer;             WatchfacePage  { } }
    Component { id: launcherLayer;              LauncherPage   { } }
    Component { id: usbLayer;                   USBPage        { } }
    Component { id: powerLayer;                 PowerPage      { } }
    Component { id: powerManagerLayer;          PowerManagerPage { } }
    Component { id: aboutLayer;                 AboutPage      { } }
    Component { id: themeLayer;                 ThemePage      { } }

    TiltToWake { id: tiltToWake }

    LayerStack {
        id: layerStack
        z: 2

        firstPage: firstPageComponent
    }

    Component {
        id: firstPageComponent

        SnapListView {
            id: settingsList

            model: ListModel { id: menuModel }

            delegate: CompactListItem {
                title: model.title
                iconName: model.pageKey === "quickpanel"
                    ? (options.value.batteryBottom ? "ios-quickpanel-batterybottom" : "ios-quickpanel-batterytop")
                    : model.iconName
                highlight: ListView.isCurrentItem
                onClicked: {
                    settingsList.currentIndex = index
                    settingsList.openPage(model.pageKey)
                }
            }

            Component.onCompleted: {
                //% "Display"
                menuModel.append({title: qsTr("Display Page"), iconName: "ios-display-outline", pageKey: "display"})
                //% "Nightstand"
                menuModel.append({title: qsTr("Nightstand Page"), iconName: "ios-moon-outline", pageKey: "nightstand"})
                //% "Quick Panel"
                menuModel.append({title: qsTr("Quickpanel Page"), iconName: "ios-quickpanel-batterybottom", pageKey: "quickpanel"})
                if (DeviceSpecs.hasSpeaker) {
                    //% "Sound"
                    menuModel.append({title: qsTr("Sound Page"), iconName: "ios-sound-outline", pageKey: "sound"})
                }
                //% "Wallpaper"
                menuModel.append({title: qsTr("Wallpaper Page"), iconName: "ios-wallpaper-outline", pageKey: "wallpaper"})
                //% "Theme"
                menuModel.append({title: qsTr("Theme Page"), iconName: "ios-color-palette-outline", pageKey: "theme"})
                //% "Watchface"
                menuModel.append({title: qsTr("Watchface Page"), iconName: "ios-watchface-outline", pageKey: "watchface"})
                //% "Launcher"
                menuModel.append({title: qsTr("Launcher Page"), iconName: "ios-launcher-outline", pageKey: "launcher"})
                //% "Time"
                menuModel.append({title: qsTr("Time Page"), iconName: "ios-clock-outline", pageKey: "time"})
                //% "Date"
                menuModel.append({title: qsTr("Date Page"), iconName: "ios-date-outline", pageKey: "date"})
                //% "Units"
                menuModel.append({title: qsTr("Units Page"), iconName: "ios-units-outline", pageKey: "units"})
                //% "Language"
                menuModel.append({title: qsTr("Language Page"), iconName: "ios-earth-outline", pageKey: "language"})
                //% "Time zone"
                menuModel.append({title: qsTr("Timezone Page"), iconName: "ios-globe-outline", pageKey: "timezone"})
                //% "Bluetooth"
                menuModel.append({title: qsTr("Bluetooth Page"), iconName: "ios-bluetooth-outline", pageKey: "bluetooth"})
                //% "USB"
                menuModel.append({title: qsTr("Usb Page"), iconName: "ios-usb", pageKey: "usb"})
                //% "Power"
                menuModel.append({title: qsTr("Power Page"), iconName: "ios-power-outline", pageKey: "power"})
                //% "Power Manager"
                menuModel.append({title: qsTr("Power Manager Page"), iconName: "ios-battery-full", pageKey: "powermanager"})
                //% "About"
                menuModel.append({title: qsTr("About Page"), iconName: "ios-help-circle-outline", pageKey: "about"})
            }

            function openPage(key) {
                var pages = {
                    "display": displayLayer,
                    "nightstand": nightstandLayer,
                    "quickpanel": quickPanelLayer,
                    "sound": soundLayer,
                    "wallpaper": wallpaperLayer,
                    "watchface": watchfaceLayer,
                    "launcher": launcherLayer,
                    "time": timeLayer,
                    "date": dateLayer,
                    "units": unitsLayer,
                    "language": languageLayer,
                    "timezone": timezoneLayer,
                    "bluetooth": bluetoothLayer,
                    "usb": usbLayer,
                    "power": powerLayer,
                    "powermanager": powerManagerLayer,
                    "about": aboutLayer,
                    "theme": themeLayer
                }
                if (pages[key]) layerStack.push(pages[key])
            }
        }
    }
    function backToMainMenu() {
        while (layerStack.layers.length > 0) {
            layerStack.pop(layerStack.currentLayer)
        }
    }

    function canGoBack() {
        return layerStack.layers.length > 0
    }

    function goBack() {
        if (layerStack.layers.length > 0) {
            layerStack.pop(layerStack.currentLayer)
            return true
        }
        return false
    }
}
