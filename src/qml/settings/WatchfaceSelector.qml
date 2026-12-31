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
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import "../FaceNames.js" as FaceNames
import "../Wallpaper.js" as Wallpaper
import Nemo.Configuration 1.0
import Nemo.Time 1.0

Item {
    id: watchfaceSelector
    property bool nightstand: false
    readonly property bool watchfacePreview: true
    signal selectionCommitted(string source)
    readonly property string previewRoot:
        "file:///usr/share/bolide-shell/watchfaces-preview"

    readonly property var previewSizes: [112, 128, 144, 160, 182]
    readonly property int idealPreviewSize: Math.round(Dims.w(40))
    readonly property int previewSize: {
        let best = previewSizes[0];
        let minDiff = Math.abs(best - idealPreviewSize);

        for (let i = 1, n = previewSizes.length; i < n; ++i) {
            const size = previewSizes[i];
            const diff = Math.abs(size - idealPreviewSize);

            if (diff < minDiff || (diff === minDiff && size > best)) {
                minDiff = diff;
                best = size;
            }
        }
        return best;
    }

    function selectSource(source) {
        if (!source || String(source) === "")
            return
        watchface = source
        selectionCommitted(source)
    }

    readonly property real nameHeight: UiScale.textPx(Dims.l(8))

    GridView {
        id: grid
        objectName: "watchfacePreviewGrid"
        cellWidth: width / 2
        cellHeight: Math.max(Dims.h(36), UiScale.controlPx(88))
            + watchfaceSelector.nameHeight
        anchors.fill: parent
        clip: true

        model: FolderListModel {
            id: folderModel
            folder: assetPath + "watchfaces"
            showDirs: false
            nameFilters: ["*.qml"]
            onCountChanged: {
                var i = 0
                while (i < folderModel.count){
                    var fileName = folderModel.get(i, "fileName")
                    if(watchface === folderModel.folder + "/" + fileName)
                        grid.positionViewAtIndex(i, GridView.Center)

                    i = i+1
                }
            }
        }

        Item {
            id: burnInProtectionManager

            property int leftOffset
            property int rightOffset
            property int topOffset
            property int bottomOffset
            property int widthOffset
            property int heightOffset
        }

        WallClock {
            id: wallClock
            enabled: true
            updateFrequency: WallClock.Minute
        }

        QtObject {
            id: localeManager
            property string changesObserver: ""
        }

        delegate: Component {

            Item {
                id: cell
                width: grid.cellWidth
                height: grid.cellHeight

                readonly property bool selected:
                    watchface === folderModel.folder + "/" + fileName

                Rectangle {
                    id: maskArea

                    width: Dims.w(40)
                    height: parent.height - watchfaceSelector.nameHeight
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: "transparent"
                    radius: DeviceSpecs.hasRoundScreen ?
                                width :
                                Dims.w(3)
                    clip: true

                    Image {
                        id: previewPng

                        readonly property string previewFolder:
                            `${watchfaceSelector.previewRoot}/${previewSize}/`
                        readonly property string previewImg: `${previewFolder}${fileName.slice(0, -4)}.png`
                        property bool previewExists: FileInfo.exists(previewImg)

                        z: 1
                        anchors.centerIn: parent
                        width: Math.min(parent.width, parent.height)
                        height: width
                        source: !previewExists ? "" : previewImg
                        asynchronous: true
                        fillMode: Image.PreserveAspectFit
                        mipmap: true
                    }

                    Loader {
                        id: previewQml

                        z: 2
                        visible: !previewPng.previewExists
                        active: visible
                        anchors.centerIn: parent
                        width: Math.min(parent.width, parent.height)
                        height: width
                        source: folderModel.folder + "/" + fileName
                        asynchronous: true
                        onStatusChanged: {
                            if (status === Loader.Error)
                                console.warn(
                                    "[SHELL] Watchface preview failed: "
                                    + source)
                        }
                    }

                    AdaptiveLabel {
                        z: 3
                        anchors {
                            fill: parent
                            margins: Dims.w(4)
                        }
                        visible: !previewPng.previewExists
                            && previewQml.status === Loader.Error
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        wrapMode: Text.WordWrap
                        text: qsTr("No preview")
                        color: Theme.textPrimary
                        font.pixelSize: UiScale.textPx(Dims.l(3.5))
                        font.family: Theme.fontFamily
                    }

                    Image {
                        id: wallpaperBack

                        readonly property string previewSizePath:
                            "wallpapers/"
                            + Math.round(Dims.w(50))
                            + "/"
                        property string wallpaperPreviewImg: {
                            return Wallpaper.previewSource(
                                wallpaperSource.value,
                                Wallpaper.shellRoot,
                                Math.round(Dims.w(50)))
                        }

                        z: 0
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectFit
                        visible: opacity
                        opacity: cell.selected ? 1 : 0
                        source: opacity > 0
                            && FileInfo.exists(wallpaperPreviewImg)
                            ? wallpaperPreviewImg : ""
                        Behavior on opacity { NumberAnimation { duration: 100 } }
                    }

                    Rectangle {
                        z: 0
                        anchors.fill: wallpaperBack
                        radius: maskArea.radius
                        color: Wallpaper.solidColor(wallpaperSource.value)
                        visible: cell.selected
                            && Wallpaper.isSolid(wallpaperSource.value)
                    }

                    layer.enabled: true
                    layer.effect: OpacityMask {
                        maskSource:
                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.min(wallpaperBack.width, wallpaperBack.height)
                                height: width
                                radius: maskArea.radius
                            }
                    }
                }

                AdaptiveLabel {
                    objectName: "watchfaceName"
                    anchors {
                        horizontalCenter: parent.horizontalCenter
                        top: maskArea.bottom
                    }
                    width: parent.width * 0.96
                    height: watchfaceSelector.nameHeight
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignTop
                    text: FaceNames.label(fileName)
                    color: cell.selected ? Theme.textAccent
                                         : Theme.textPrimary
                    font.pixelSize: UiScale.textPx(Dims.l(5))
                    font.family: Theme.fontFamily
                    font.bold: cell.selected
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 12
                    maximumLineCount: 1
                }

                MouseArea {
                    z: 10
                    anchors.fill: parent
                    onClicked: watchfaceSelector.selectSource(
                        folderModel.folder + "/" + fileName)
                }

                Icon {
                    name: "ios-checkmark-circle"

                    z: 100
                    width: parent.width * .3
                    height: width
                    visible: cell.selected
                    anchors {
                        bottom: maskArea.bottom
                        bottomMargin: DeviceSpecs.hasRoundScreen ?
                                          -parent.height * .03 :
                                          -parent.height * .08
                        horizontalCenter: parent.horizontalCenter
                        horizontalCenterOffset: index % 2 ?
                                                    DeviceSpecs.hasRoundScreen ?
                                                        -parent.height * .45 :
                                                        -parent.height * .40 :
                                                        DeviceSpecs.hasRoundScreen ?
                                                            parent.height * .45 :
                                                            parent.height * .40
                    }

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
}
