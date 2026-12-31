/*
 * Copyright (C) 2023 - Darrel Griët <dgriet@gmail.com>
 * Copyright (C) 2022 - Timo Könnecke <github.com/eLtMosen>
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
import QtGraphicalEffects 1.0
import org.asteroid.controls 1.0
import org.bolide.ui 1.0
import "qrc:/qml/desktop.js" as Desktop


Item {
    id: root
    property int itemIndexOffset: 4
    property var selectedLauncherItem: null
    // Scaling for when the launcher is shown as full screen (1.0) or in the settings app (0.5).
    property var viewScale: (root.width > root.height ? root.height : root.width) / Dims.l(100)
    property alias currentIndex: pv.currentIndex
    property alias count: pv.count
    clip: true

    function getAtOffset(index) {
        // Calculate the item index/offset using the itemIndexOffset constant taking into account overflow.
        if (index + itemIndexOffset >= launcherModel.itemCount) {
            index = index - launcherModel.itemCount + itemIndexOffset
        } else {
            index += itemIndexOffset
        }
        return index
    }

    // Only a press on an icon beside the hub or on the spinning wheel turns it.
    // Decided before the press reaches the icons, so an earlier turn does not
    // block leaving.
    Connections {
        target: grid
        ignoreUnknownSignals: true
        function onCurrentVerticalPosChanged() { root.setTurning(false) }
        function onTouchPressed() { root.setTurning(pv.moving) }
    }

    function setTurning(turning) {
        if (grid.currentVerticalPos === 1) {
            forbidTop = turning
            grid.changeAllowedDirections()
        }
    }

    // Above and below the hub the wheel moves sideways, so a swipe down there
    // leaves the launcher.
    function pressTurnsWheel(item, mouse) {
        var p = item.mapToItem(root, mouse.x, mouse.y)
        return Math.abs(p.x - root.width / 2) > Math.abs(p.y - root.height / 2)
    }

    PathView {
        id: pv
        property int borderRadius: pv.width*0.71
        property var prevOffset: 0
        anchors.fill: parent
        model: launcherModel
        focus: true
        pathItemCount: 8
        path: Path {
            startX: pv.width/2-pv.borderRadius/2
            startY: pv.height/2-pv.borderRadius/2 + pv.borderRadius/2 - 1
            PathArc {
                x: pv.width/2-pv.borderRadius/2
                y: pv.height/2-pv.borderRadius/2 + pv.borderRadius/2 + 1
                radiusX: pv.borderRadius/2
                radiusY: radiusX
                useLargeArc: true
            }
        }
        delegate: MouseArea {
            id: launcherItem
            width: Math.max(
                PathView.view.width / 3.5, UiScale.controlPx(44))
            height: Math.max(width, UiScale.controlPx(44))
            onPressed: {
                forbidTop = root.pressTurnsWheel(launcherItem, mouse)
                grid.changeAllowedDirections()
                root.selectedLauncherItem = model.object

                launcherCenterColor = alb.centerColor(root.selectedLauncherItem.filePath);
                launcherOuterColor = alb.outerColor(root.selectedLauncherItem.filePath);
            }
            onClicked: Desktop.launchApplication(model.object)

            Item {
                id: circleWrapper
                width: Math.min(parent.height * 0.8, parent.width)
                height: width
                anchors.centerIn: parent
                Rectangle {
                    id: circle
                    anchors.centerIn: parent
                    width: parent.width
                    height: parent.height
                    radius: width/2
                    opacity: launcherItem.pressed | fakePressed ? 0.8 : 1.0
                    color: (root.selectedLauncherItem == model.object) ? alb.centerColor(model.object.filePath) : "#f4f4f4"
                    Behavior on opacity {
                        PropertyAnimation { target: circle; duration: 70 }
                    }
                    Behavior on color {
                        PropertyAnimation { target: circle; property: "color"; duration: 70 }
                    }
                }
            }

            DropShadow {
                anchors.fill: circleWrapper
                horizontalOffset: 0
                verticalOffset: 0
                radius: 8.0
                samples: 17
                color: "#80000000"
                source: circleWrapper
                cached: true
            }

            Icon {
                id: icon
                anchors.centerIn: circleWrapper
                width: circleWrapper.width * 0.70
                height: width
                opacity: launcherItem.pressed | fakePressed ? 1.0 : 0.9
                name: model.object.iconId === "" ? "ios-help" : model.object.iconId
                color: (root.selectedLauncherItem == model.object) ? "#ffffff" : "#000000"
                Behavior on color {
                    PropertyAnimation { target: icon; property: "color"; duration: 70 }
                }
            }
        }

        onMovementStarted: {
            prevOffset = offset
        }

        onCurrentItemChanged: {
            var entry = launcherModel.get(getAtOffset(pv.currentIndex))
            if (!entry)
                return
            root.selectedLauncherItem = entry.object !== undefined ? entry.object : entry
        }
        onOffsetChanged: {
            var movedDifference = Math.abs(prevOffset - offset)
            // Use `1` as the threshold interval while dragging. Avoid jumpy behaviour.
            if (movedDifference > 1 && movedDifference < launcherModel.itemCount - 1) {
                offset = prevOffset
                return
            }

            prevOffset = offset

            var itemOffset = launcherModel.itemCount - offset;
            var index = getAtOffset(itemOffset)
            var lowerStop = Math.floor(index)
            var upperStop = lowerStop + 1
            var ratio = index % 1

            if (upperStop >= launcherModel.itemCount) upperStop = 0

            var upperCenterColor = alb.centerColor(launcherModel.get(upperStop).filePath);
            var lowerCenterColor = alb.centerColor(launcherModel.get(lowerStop).filePath);

            launcherCenterColor = Qt.rgba(
                    upperCenterColor.r * ratio + lowerCenterColor.r * (1-ratio),
                    upperCenterColor.g * ratio + lowerCenterColor.g * (1-ratio),
                    upperCenterColor.b * ratio + lowerCenterColor.b * (1-ratio)
                );

            var upperOuterColor = alb.outerColor(launcherModel.get(upperStop).filePath);
            var lowerOuterColor = alb.outerColor(launcherModel.get(lowerStop).filePath);
            launcherOuterColor = Qt.rgba(
                    upperOuterColor.r * ratio + lowerOuterColor.r * (1-ratio),
                    upperOuterColor.g * ratio + lowerOuterColor.g * (1-ratio),
                    upperOuterColor.b * ratio + lowerOuterColor.b * (1-ratio)
                );
        }
        layer.enabled: true
        layer.effect: ShaderEffect {

            fragmentShader: "
                #ifdef GL_ES
                precision mediump float;
                #endif
                varying highp vec2 qt_TexCoord0;
                uniform sampler2D source;
                void main(void)
                {
                    vec4 sourceColor = texture2D(source, qt_TexCoord0);
                    float alpha = 1.0;
                    float x = qt_TexCoord0.x - 0.5;
                    float y = qt_TexCoord0.y - 0.5;

                    // Behind the bar, hide all items.
                    if (abs(y) < 0.125 && x < 0.0) {
                        alpha = 0.0;
                    }

                    // Soften the transition between the bar and above/below it.
                    if (abs(y) > 0.125 && x < 0.0) {
                        alpha = abs(y) * 5.0;
                    }

                    if (alpha > 1.0) alpha = 1.0;
                    gl_FragColor = sourceColor * alpha;
                }"
        }
        Item {
            id: barLeft
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: width/2
            clip: true
            width: Math.ceil(root.width * 0.26)
            height: Math.max(
                root.width * 0.26,
                UiScale.controlPx(44),
                currentAppLabel.height + Dims.h(4))
            Rectangle {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: -width/4
                width: parent.width*2
                height: parent.height
                radius: height/2
                color: barRight.color
            }
        }
        MouseArea {
            anchors.fill: parent
            onPressed: {
                forbidTop = false
                grid.changeAllowedDirections()
            }
            onWheel: {
                var delta = wheel.angleDelta.y !== 0
                    ? wheel.angleDelta.y / 15 : wheel.pixelDelta.y / 8
                if (delta !== 0) {
                    pv.offset += delta * 0.01
                    snapTimer.restart()
                }
                wheel.accepted = true
            }
        }

        Timer {
            id: snapTimer
            interval: 500
            running: false
            repeat: false
            onTriggered: {
                // Snap to index instead of staying at offset.
                pv.currentIndex = pv.currentIndex + 1
                pv.currentIndex = pv.currentIndex - 1
            }
        }
    }

    Rectangle {
        id: barRight
        anchors.centerIn: parent
        // Avoid overlap by moving to the right a pixel if needed.
        anchors.horizontalCenterOffset: Math.ceil(-width/2)
        clip: true
        width: Math.ceil(root.width * 0.9)
        height: barLeft.height
        color: "#66000000"
    }
    Label {
        id: currentAppLabel
        anchors.left: parent.left
        anchors.leftMargin: root.width * 0.05
        anchors.verticalCenter: parent.verticalCenter
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        width: root.width * 0.66
        height: Math.max(implicitHeight, UiScale.controlPx(44))
        font.pixelSize: UiScale.textPx(Dims.l(12))
        font.family: UiScale.fontFamily || "Roboto Condensed"
        font.letterSpacing: Dims.l(0.2)
        font.styleName: "SemiCondensed Bold"
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        style: Text.Normal
        text: (root.selectedLauncherItem ? root.selectedLauncherItem.title : "")
              + localeManager.changesObserver
        opacity: currentAppMouseArea.pressed ? 0.5 : 1.0
        MouseArea {
            id: currentAppMouseArea
            anchors.fill: parent
            onPressed: {
                forbidTop = false
                grid.changeAllowedDirections()
            }
            onClicked: Desktop.launchApplication(root.selectedLauncherItem)
        }

        layer.enabled: true
        layer.effect: DropShadow {
            transparentBorder: true
            horizontalOffset: 0
            verticalOffset: 0
            radius: 3.0
            samples: 3
            color: "#80000000"
        }
    }

    Component.onCompleted: {
        toLeftAllowed = false
        toRightAllowed = false
        toTopAllowed = false
        toBottomAllowed = true
        forbidBottom = false
        forbidLeft = false
        forbidRight = false
        launcherColorOverride = false

        pv.positionViewAtIndex(-itemIndexOffset, PathView.Beginning)

        var entry = launcherModel.get(getAtOffset(pv.currentIndex))
        if (entry) {
            launcherCenterColor = alb.centerColor(entry.filePath);
            launcherOuterColor = alb.outerColor(entry.filePath);
        }
    }
}