/*
 * Copyright (C) 2022 - Timo Könnecke <github.com/eLtMosen>
 *               2022 - Darrel Griët <dgriet@gmail.com>
 *               2015 - Florent Revest <revestflo@gmail.com>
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
import QtGraphicalEffects 1.0
import Qt.labs.folderlistmodel 2.1
import Nemo.Configuration 1.0
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.settings 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import "../Wallpaper.js" as Wallpaper


Item {
    id: root

    property string assetPath: "file:///usr/share/bolide-shell/wallpapers/"
    readonly property bool pureBlack: wallpaperSource.value === Wallpaper.pureBlack
    readonly property var solidChoices: [
        {name: qsTr("Midnight"), color: "#08101F"},
        {name: qsTr("Navy"), color: "#10284A"},
        {name: qsTr("Forest"), color: "#12382B"},
        {name: qsTr("Plum"), color: "#331933"},
        {name: qsTr("Wine"), color: "#3A0D16"},
        {name: qsTr("Charcoal"), color: "#252525"}
    ]

    // A tap only asks for a preview, a long press for a question; the page that
    // shows them calls select() or remove().
    signal previewRequested(string source)
    signal deleteRequested(string source)

    function select(source) {
        wallpaperSource.value = source
    }

    function remove(source) {
        var position = grid.contentY - grid.originY
        if (!store.remove(assetPath, source.substring(source.lastIndexOf("/") + 1)))
            return false
        grid.keptPosition = position
        // A picture and its scene are one wallpaper.
        if (withoutSuffix(wallpaperSource.value) === withoutSuffix(source)) {
            var standard = Wallpaper.defaultSource(assetPath)
            select(FileInfo.exists(standard) ? standard : Wallpaper.pureBlack)
        }
        return true
    }

    function withoutSuffix(source) {
        return String(source).replace(/\.[^.\/]*$/, "")
    }

    function sourceFor(fileName, fileBaseName) {
        var scene = folderModel.folder + "/" + fileBaseName + ".qml"
        return qmlWallpapersModel.indexOf(scene) !== -1
            ? scene : folderModel.folder + "/" + fileName
    }

    function showSelected() {
        if (grid.keptPosition >= 0) {
            grid.forceLayout()
            grid.contentY = grid.originY + Math.max(0, Math.min(
                grid.keptPosition, grid.contentHeight - grid.height))
            return
        }
        if (pureBlack) {
            grid.positionViewAtBeginning()
            return
        }
        for (var i = 0; i < folderModel.count; i++) {
            var file = folderModel.folder + "/" + folderModel.get(i, "fileName")
            var scene = folderModel.folder + "/"
                + folderModel.get(i, "fileBaseName") + ".qml"
            if (wallpaperSource.value === file
                    || wallpaperSource.value === scene) {
                grid.positionViewAtIndex(i, GridView.Center)
                return
            }
        }
    }

    ConfigurationValue {
        id: wallpaperSource
        objectName: "wallpaperSource"

        key: "/desktop/bolide/background-filename"
        defaultValue: Wallpaper.defaultSource(assetPath)
    }

    WallpaperStore { id: store }

    FolderListModel {
        id: qmlWallpapersModel

        folder: assetPath + "full"
        showDirs: false
        nameFilters: ["*.qml"]
    }

    GridView {
        id: grid
        objectName: "wallpaperGrid"

        // Where the list was when a picture was deleted.
        property real keptPosition: -1

        cellWidth: width / 2
        cellHeight: Math.max(Dims.h(36), UiScale.controlPx(88))
        anchors.fill: parent
        visible: true

        model: FolderListModel {
            id: folderModel

            folder: assetPath + "full"
            showDirs: false
            nameFilters: ["*.jpg", "*.png", "*.svg"]
        }

        // The rows exist only after the model has told the view about them.
        onCountChanged: if (count > 0) Qt.callLater(root.showSelected)

        // For a plain watchface without a picture behind it.
        header: Component {
            Item {
                objectName: "pureBlackChoice"
                width: grid.width
                height: UiScale.controlPx(88)

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.previewRequested(Wallpaper.pureBlack)
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    color: "#000000"
                    radius: 2
                    border.width: root.pureBlack ? 3 : 1
                    border.color: root.pureBlack
                        ? Theme.textPrimary : Theme.menuBorderColor

                    AdaptiveLabel {
                        anchors.centerIn: parent
                        width: parent.width * 0.6
                        text: qsTr("Pure black")
                        color: Theme.textPrimary
                        font.pixelSize: UiScale.textPx(Dims.l(6))
                        font.family: Theme.fontFamily
                        font.bold: true
                        horizontalAlignment: Text.AlignHCenter
                    }

                    Icon {
                        name: "ios-checkmark-circle"
                        anchors {
                            right: parent.right
                            rightMargin: Dims.w(3)
                            verticalCenter: parent.verticalCenter
                        }
                        height: width
                        width: Math.min(parent.height * 0.5, Dims.w(10))
                        visible: root.pureBlack
                    }
                }
            }
        }

        footer: Component {
            Item {
                width: grid.width
                height: solidColumn.implicitHeight + Dims.h(10)

                Column {
                    id: solidColumn
                    width: parent.width
                    anchors.top: parent.top
                    spacing: Dims.h(3)

                    AdaptiveLabel {
                        width: parent.width
                        text: qsTr("Solid colors")
                        color: Theme.textPrimary
                        font.pixelSize: UiScale.textPx(Dims.l(5.5))
                        font.family: Theme.fontFamily
                        font.bold: true
                        horizontalAlignment: Text.AlignHCenter
                    }

                    Flow {
                        id: solidPalette
                        objectName: "solidWallpaperChoices"
                        width: parent.width
                        spacing: Dims.w(3)
                        flow: Flow.LeftToRight

                        Repeater {
                            model: root.solidChoices
                            delegate: Item {
                                objectName: "solidWallpaper-" + modelData.color
                                width: (solidPalette.width - 2 * solidPalette.spacing) / 3
                                height: UiScale.controlPx(68)

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: root.previewRequested(
                                        Wallpaper.solidSource(modelData.color))
                                }

                                Rectangle {
                                    id: swatch
                                    width: Math.min(
                                        UiScale.controlPx(44),
                                        parent.width - Dims.w(4))
                                    height: width
                                    radius: width / 2
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    color: modelData.color
                                    border.width:
                                        wallpaperSource.value
                                            === Wallpaper.solidSource(modelData.color)
                                        ? 3 : 1
                                    border.color:
                                        wallpaperSource.value
                                            === Wallpaper.solidSource(modelData.color)
                                        ? Theme.textPrimary : "#80FFFFFF"
                                }

                                AdaptiveLabel {
                                    anchors {
                                        top: swatch.bottom
                                        topMargin: Dims.h(1)
                                        horizontalCenter: parent.horizontalCenter
                                    }
                                    width: parent.width
                                    text: modelData.name
                                    horizontalAlignment: Text.AlignHCenter
                                    font.pixelSize: UiScale.textPx(Dims.l(3.5))
                                    font.family: Theme.fontFamily
                                    color: Theme.textPrimary
                                }
                            }
                        }
                    }
                }
            }
        }

        delegate: Component {
            id: fileDelegate

            Item {
                objectName: "wallpaperChoice-" + fileBaseName
                width: grid.cellWidth
                height: grid.cellHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    color: "transparent"
                    border.color: Theme.menuBorderColor
                    border.width: 1
                    radius: 2

                    Image {
                        id: img

                        anchors.fill: parent
                        anchors.margins: 1
                        fillMode: Image.PreserveAspectCrop
                        readonly property string scaledPreview:
                            assetPath + Math.round(Dims.w(50))
                            + "/" + fileName
                        source: FileInfo.exists(scaledPreview)
                            ? scaledPreview : folderModel.folder + "/" + fileName
                        // Bound the decode when the full-size image is the
                        // only source available.
                        sourceSize.width: grid.cellWidth
                        sourceSize.height: grid.cellHeight
                        asynchronous: true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.previewRequested(
                        root.sourceFor(fileName, fileBaseName))
                    onPressAndHold: root.deleteRequested(
                        root.sourceFor(fileName, fileBaseName))
                }

                Rectangle {
                    id: highlightSelection

                    property bool notSelected:
                        wallpaperSource.value
                            !== folderModel.folder + "/" + fileName
                        && wallpaperSource.value
                            !== folderModel.folder + "/" + fileBaseName + ".qml"

                    anchors.fill: parent
                    anchors.margins: 2
                    color: "#30000000"
                    visible: opacity
                    opacity: notSelected ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 100 } }
                }

                Icon {
                    name: "ios-checkmark-circle"
                    anchors {
                        bottom: parent.bottom
                        bottomMargin: parent.height * 0.05
                        horizontalCenter: parent.horizontalCenter
                        horizontalCenterOffset: index % 2 ?
                                                    -parent.height * 0.4 :
                                                    parent.height * 0.38
                    }
                    height: width
                    width: parent.width * 0.3
                    visible: wallpaperSource.value
                            === folderModel.folder + "/" + fileName
                        || wallpaperSource.value
                            === folderModel.folder + "/" + fileBaseName + ".qml"

                    layer.enabled: visible
                    layer.effect: DropShadow {
                        transparentBorder: true
                        horizontalOffset: 2
                        verticalOffset: 2
                        radius: 8.0
                        samples: 17
                        color: "#88000000"
                    }
                }
            }
        }
    }

    AdaptiveLabel {
        anchors.centerIn: parent
        width: parent.width * 0.82
        visible: folderModel.status === FolderListModel.Ready
            && folderModel.count === 0
        //% "No wallpapers found"
        text: qsTr("Choose a solid color below")
        font.pixelSize: UiScale.textPx(Dims.l(5))
        font.family: Theme.fontFamily
        opacity: 0.8
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }
}