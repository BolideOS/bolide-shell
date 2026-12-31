/*
 * Copyright (C) 2026 - BolideOS Contributors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import Nemo.DBus 2.0
import "PowerManagementUi.js" as PowerManagementUi

// The power profile (sensors and GPS) each workout type runs with. powerd
// stores the choice; a row opens WorkoutProfileChoicePage to change it.
Item {
    id: root
    objectName: "workoutPowerPage"

    readonly property real rowHeight: UiScale.controlPx(Dims.h(19))

    // [{type, profileId}] and the profile choices; null until loaded.
    property var assignments: null
    property var choices: null
    property bool loadFailed: false
    property int loadRequest: 0

    onVisibleChanged: {
        if (visible && (assignments !== null || loadFailed))
            powerd.load()
    }

    // The same icons as on the Workouts page. bolide-fitness ships its own.
    function workoutIcon(type) {
        switch (type) {
        case "outdoor_run": return "ios-run"
        case "outdoor_walk": return "ios-walk"
        case "indoor_run": return "bolide-sport-indoor-run"
        case "treadmill": return "bolide-sport-treadmill"
        case "hike": return "ios-hike"
        case "ultra_hike": return "bolide-sport-mountain"
        case "cycling": return "ios-bicycle"
        case "swimming": return "bolide-sport-swim"
        case "strength": return "bolide-sport-strength"
        case "yoga": return "bolide-sport-yoga"
        }
        return "ios-stopwatch"
    }

    function workoutName(type) {
        switch (type) {
        //% "Outdoor run"
        case "outdoor_run": return qsTr("Outdoor run")
        //% "Walk"
        case "outdoor_walk": return qsTr("Walk")
        //% "Indoor run"
        case "indoor_run": return qsTr("Indoor run")
        //% "Treadmill"
        case "treadmill": return qsTr("Treadmill")
        //% "Hike"
        case "hike": return qsTr("Hike")
        //% "Ultra hike"
        case "ultra_hike": return qsTr("Ultra hike")
        //% "Cycling"
        case "cycling": return qsTr("Cycling")
        //% "Swimming"
        case "swimming": return qsTr("Swimming")
        //% "Strength"
        case "strength": return qsTr("Strength")
        //% "Yoga"
        case "yoga": return qsTr("Yoga")
        //% "Other"
        case "other": return qsTr("Other")
        }
        return PowerManagementUi.readableName(type)
    }

    function profileName(id) {
        if (choices === null && !loadFailed)
            //% "Loading"
            return qsTr("Loading")
        for (var i = 0; choices !== null && i < choices.length; i++) {
            if (choices[i].id === id)
                return choices[i].name
        }
        return id !== "" ? PowerManagementUi.readableName(id)
            //% "Not set"
            : qsTr("Not set")
    }

    Component { id: choiceLayer; WorkoutProfileChoicePage {} }

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: true

        function read(method, parse, store) {
            var request = root.loadRequest
            function fail(error) {
                if (request !== root.loadRequest)
                    return
                console.log("Workout profiles", method, "failed:", error)
                root.loadFailed = true
            }
            typedCall(method, [], function(result) {
                if (request !== root.loadRequest)
                    return
                var value = parse(result)
                if (value === null)
                    fail("invalid reply")
                else
                    store(value)
            }, fail)
        }

        function load() {
            ++root.loadRequest
            root.loadFailed = false
            read("GetWorkoutProfiles",
                 PowerManagementUi.workoutAssignmentsFromJson,
                 function(value) { root.assignments = value })
            read("GetWorkoutProfileChoices",
                 PowerManagementUi.workoutChoicesFromJson,
                 function(value) { root.choices = value })
        }

        function profilesChanged() {
            load()
        }

        Component.onCompleted: load()
    }

    Flickable {
        objectName: "workoutPowerFlickable"
        anchors {
            top: pageTitle.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            bottomMargin: Dims.h(3)
        }
        contentHeight: contentColumn.implicitHeight
        contentWidth: width
        flickableDirection: Flickable.VerticalFlick
        clip: true

        Column {
            id: contentColumn
            width: parent.width
            spacing: Dims.h(1.5)
            bottomPadding: DeviceSpecs.hasRoundScreen ? Dims.h(14) : Dims.h(8)

            AdaptiveLabel {
                objectName: "workoutLoadError"
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.loadFailed
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                //% "Couldn't load workout profiles"
                text: qsTr("Couldn't load workout profiles")
                color: Theme.healthBad
                font.pixelSize: UiScale.textPx(Dims.l(4))
                font.family: Theme.fontFamily
            }

            Repeater {
                model: root.assignments

                delegate: CompactListItem {
                    objectName: "workoutRow_" + modelData.type
                    width: contentColumn.width
                    height: Math.max(root.rowHeight, implicitHeight)
                    title: root.workoutName(modelData.type)
                    subtitle: root.profileName(modelData.profileId)
                    iconName: root.workoutIcon(modelData.type)
                    onClicked: {
                        if (root.choices !== null)
                            layerStack.push(choiceLayer, {
                                workoutType: modelData.type,
                                title: root.workoutName(modelData.type),
                                choices: root.choices,
                                currentId: modelData.profileId
                            })
                    }
                }
            }
        }
    }

    PageTitle {
        id: pageTitle
        //% "Workouts"
        text: qsTr("Workouts")
    }
}
