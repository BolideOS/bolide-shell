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
import org.bolide.theme 1.0
import org.bolide.ui 1.0


Item {
    id: root

    property string assetPath: "file:///usr/share/bolide-shell/wallpapers/"

    ConfigurationValue {
        id: wallpaperSource

        key: "/desktop/bolide/background-filename"
        defaultValue: assetPath + "full/000-flatmesh.qml"
    }

    FolderListModel {
        id: qmlWallpapersModel

        folder: assetPath + "full"
        nameFilters: ["*.qml"]
    }

    GridView {
        id: grid

        cellWidth: width / 2
        cellHeight: Math.max(Dims.h(36), UiScale.controlPx(88))
        anchors.fill: parent
        visible: folderModel.count > 0

        model: FolderListModel {
            id: folderModel

            folder: assetPath + "full"
            nameFilters: ["*.jpg", "*.png", "*.svg"]
            onCountChanged: {
                var i = 0
                while (i < folderModel.count){
                    var fileName = folderModel.get(i, "fileName")
                    var fileBaseName = folderModel.get(i, "fileBaseName")
                    if (wallpaperSource.value === folderModel.folder + "/" + fileName
                            || wallpaperSource.value === folderModel.folder + "/" + fileBaseName + ".qml") {
                        grid.positionViewAtIndex(i, GridView.Center)
                    }
                    i = i + 1
                }
            }
        }

        delegate: Component {
            id: fileDelegate

            Item {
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
                        asynchronous: true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if(qmlWallpapersModel.indexOf(folderModel.folder + "/" + fileBaseName + ".qml") !== -1)
                            wallpaperSource.value = folderModel.folder + "/" + fileBaseName + ".qml"
                        else
                            wallpaperSource.value = folderModel.folder + "/" + fileName
                    }
                }

                Rectangle {
                    id: highlightSelection

                    property bool notSelected:
                        wallpaperSource.value
                            !== folderModel.folder + "/" + fileName
                        && wallpaperSource.value
                            !== folderModel.folder + "/" + fileBaseName + ".qml"

                    anchors.fill: img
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
        text: qsTr("No Wallpapers")
        font.pixelSize: UiScale.textPx(Dims.l(5))
        font.family: Theme.fontFamily
        opacity: 0.8
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }
}