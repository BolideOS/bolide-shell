/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * Garmin-style vertical glance list.
 *
 * Each app from launcherModel gets an entry. If the app has registered
 * glance data via GlanceRegistry (D-Bus), a rich card is shown:
 *   Line 1: Title (white, bold)
 *   Line 2: Range bar / sparkline (optional, based on data)
 *   Line 3: Label (left, dimmer)    Value (right, white)
 *
 * Apps without glance data show: icon + title (simple row).
 * Thin colored accent bar on the left edge per item.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.9
import QtGraphicalEffects 1.0
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.ui 1.0
import Nemo.Configuration 1.0
import "qrc:/qml/desktop.js" as Desktop

Flickable {
    id: glanceList
    LayoutMirroring.enabled:
        Qt.application.layoutDirection === Qt.RightToLeft

    property bool fakePressed: false
    readonly property real safeInset:
        DeviceSpecs.hasRoundScreen
        ? Math.max(Dims.w(6), width * 0.07)
        : Dims.w(5)
    readonly property bool registryAvailable:
        typeof glanceRegistry !== "undefined" && glanceRegistry !== null

    // Re-read glance data when registry signals changes
    property int glanceRevision: 0
    Connections {
        target: glanceList.registryAvailable ? glanceRegistry : null
        function onGlancesChanged() { glanceRevision++ }
    }

    ConfigurationValue {
        id: glanceOrder
        key: "/desktop/bolide/glances/order"
        defaultValue: [
            "workouts",
            "readiness",
            "training-status",
            "sleep",
            "steps",
            "heart-rate",
            "hrv-status",
            "stress",
            "pulse-ox",
            "respiration",
            "temperature",
            "sensors-lab",
            "calories",
            "distance",
            "endurance",
            "altitude",
            "floors-climbed",
            "body-battery",
            "recovery-time"
        ]
    }

    ConfigurationValue {
        id: hiddenGlances
        key: "/desktop/bolide/glances/hidden"
        defaultValue: []
    }

    property bool editMode: false
    readonly property var defaultOrder: [
        "workouts",
        "readiness",
        "training-status",
        "sleep",
        "steps",
        "heart-rate",
        "hrv-status",
        "stress",
        "pulse-ox",
        "respiration",
        "temperature",
        "sensors-lab",
        "calories",
        "distance",
        "endurance",
        "altitude",
        "floors-climbed",
        "body-battery",
        "recovery-time"
    ]
    readonly property var defaultCards: ({
        "workouts": {
            "id": "workouts",
            "title": "Workouts",
            "label": "Start or view",
            "valueRight": "Open",
            "icon": "ios-fitness-outline",
            "color": "#4CAF50",
            "mandatory": true,
            "progress": -1
        },
        "readiness": {
            "id": "readiness",
            "title": "Training Readiness",
            "label": "No data",
            "valueRight": "—",
            "icon": "ios-pulse-outline",
            "color": "#2196F3",
            "progress": -1,
            "barSegments": [
                {"color": "#F44336", "width": 0.2},
                {"color": "#FF9800", "width": 0.2},
                {"color": "#FFEB3B", "width": 0.2},
                {"color": "#8BC34A", "width": 0.2},
                {"color": "#00BCD4", "width": 0.2}
            ]
        },
        "training-status": {
            "id": "training-status",
            "title": "Training Status",
            "label": "No data",
            "valueRight": "—",
            "icon": "ios-trending-up",
            "color": "#4CAF50",
            "progress": -1
        },
        "sleep": {
            "id": "sleep",
            "title": "Sleep",
            "label": "No sleep data",
            "valueRight": "—",
            "icon": "ios-moon",
            "color": "#9C27B0",
            "progress": -1
        },
        "steps": {
            "id": "steps",
            "title": "Steps",
            "label": "Today",
            "valueRight": "—",
            "icon": "ios-walk",
            "color": "#8BC34A",
            "progress": -1
        },
        "heart-rate": {
            "id": "heart-rate",
            "title": "Heart Rate",
            "label": "No data",
            "valueRight": "—",
            "icon": "ios-heart-outline",
            "color": "#F44336",
            "progress": -1
        },
        "hrv-status": {
            "id": "hrv-status",
            "title": "HRV Status",
            "label": "No data",
            "valueRight": "—",
            "icon": "ios-pulse-outline",
            "color": "#9C27B0",
            "progress": -1
        },
        "stress": {
            "id": "stress",
            "title": "Stress",
            "label": "No data",
            "valueRight": "—",
            "icon": "ios-thermometer-outline",
            "color": "#E91E63",
            "progress": -1
        },
        "pulse-ox": {
            "id": "pulse-ox",
            "title": "Pulse Ox",
            "label": "No data",
            "valueRight": "—",
            "icon": "ios-water-outline",
            "color": "#2196F3",
            "progress": -1
        },
        "respiration": {
            "id": "respiration",
            "title": "Respiration",
            "label": "No data",
            "valueRight": "—",
            "icon": "ios-pulse-outline",
            "color": "#00BCD4",
            "progress": -1
        },
        "temperature": {
            "id": "temperature",
            "title": "Temperature",
            "label": "No data",
            "valueRight": "—",
            "icon": "ios-thermometer-outline",
            "color": "#FF9800",
            "progress": -1
        },
        "sensors-lab": {
            "id": "sensors-lab",
            "title": "Sensors Lab",
            "label": "Tap to open",
            "valueRight": "—",
            "icon": "ios-flask-outline",
            "color": "#FF9800",
            "progress": -1
        },
        "calories": {
            "id": "calories",
            "title": "Calories",
            "label": "Today",
            "valueRight": "—",
            "icon": "ios-flame-outline",
            "color": "#FF5722",
            "progress": -1
        },
        "distance": {
            "id": "distance",
            "title": "Distance",
            "label": "Today",
            "valueRight": "—",
            "icon": "ios-navigate-outline",
            "color": "#03A9F4",
            "progress": -1
        },
        "endurance": {
            "id": "endurance",
            "title": "Endurance",
            "label": "No data",
            "valueRight": "—",
            "icon": "ios-fitness-outline",
            "color": "#4CAF50",
            "progress": -1
        },
        "altitude": {
            "id": "altitude",
            "title": "Altitude",
            "label": "No data",
            "valueRight": "—",
            "icon": "ios-trending-up",
            "color": "#607D8B",
            "progress": -1
        },
        "floors-climbed": {
            "id": "floors-climbed",
            "title": "Floors Climbed",
            "label": "No data",
            "valueRight": "—",
            "icon": "ios-stats-outline",
            "color": "#795548",
            "progress": -1
        },
        "body-battery": {
            "id": "body-battery",
            "title": "Body Battery",
            "label": "No data",
            "valueRight": "—",
            "icon": "ios-battery-full",
            "color": "#8BC34A",
            "progress": -1
        },
        "recovery-time": {
            "id": "recovery-time",
            "title": "Recovery Time",
            "label": "No data",
            "valueRight": "—",
            "icon": "ios-time-outline",
            "color": "#3F51B5",
            "progress": -1
        }
    })

    readonly property var visibleFitnessCards: {
        glanceRevision
        var published = {}
        if (registryAvailable) {
            var all = glanceRegistry.allGlances()
            for (var i = 0; i < all.length; i++) {
                var record = all[i] || {}
                var id = record.id || record.glanceId || ""
                if (id === "training_status")
                    id = "training-status"
                else if (id === "recent-activity")
                    id = "workouts"
                else if (id === "training-readiness")
                    id = "readiness"
                if (id !== "")
                    published[id] = record
            }
        }

        var hidden = hiddenGlances.value || []
        var order = (glanceOrder.value || []).slice()
        for (var defaultIndex = 0;
             defaultIndex < defaultOrder.length;
             defaultIndex++) {
            if (order.indexOf(defaultOrder[defaultIndex]) < 0)
                order.push(defaultOrder[defaultIndex])
        }

        var cards = []
        for (var orderIndex = 0;
             orderIndex < order.length;
             orderIndex++) {
            var cardId = order[orderIndex]
            var fallback = defaultCards[cardId]
            if (!fallback)
                continue
            var card = {}
            for (var fallbackKey in fallback)
                card[fallbackKey] = fallback[fallbackKey]
            var live = published[cardId]
            if (live) {
                for (var liveKey in live)
                    card[liveKey] = live[liveKey]
                if (cardId === "workouts")
                    card.title = fallback.title
                card.valueRight =
                    live.value !== undefined
                    ? String(live.value)
                        + (live.unit ? " " + live.unit : "")
                    : card.valueRight
                if (live.scale && live.scale.colors) {
                    card.barSegments = []
                    for (var colorIndex = 0;
                         colorIndex < live.scale.colors.length;
                         colorIndex++) {
                        card.barSegments.push({
                            "color": live.scale.colors[colorIndex],
                            "width":
                                1 / live.scale.colors.length
                        })
                    }
                    card.progress =
                        live.scale.marker !== undefined
                        ? Number(live.scale.marker) / 100.0
                        : card.progress
                }
            }
            card.id = cardId
            card.slotId = cardId
            card.pinned = hidden.indexOf(cardId) < 0
            card.mandatory = cardId === "workouts"
            if (editMode || card.pinned || card.mandatory)
                cards.push(card)
        }
        return cards
    }

    function moveGlance(cardId, delta) {
        var order = (glanceOrder.value || []).slice()
        for (var i = 0; i < defaultOrder.length; i++) {
            if (order.indexOf(defaultOrder[i]) < 0)
                order.push(defaultOrder[i])
        }
        var from = order.indexOf(cardId)
        var to = Math.max(0, Math.min(order.length - 1, from + delta))
        if (from < 0 || from === to)
            return
        order.splice(from, 1)
        order.splice(to, 0, cardId)
        glanceOrder.value = order
    }

    function toggleGlance(cardId) {
        var hidden = (hiddenGlances.value || []).slice()
        var index = hidden.indexOf(cardId)
        if (index >= 0)
            hidden.splice(index, 1)
        else
            hidden.push(cardId)
        hiddenGlances.value = hidden
    }

    anchors.fill: parent
    contentHeight: glanceRows.height
    flickableDirection: Flickable.VerticalFlick
    clip: true
    boundsBehavior: Flickable.DragOverBounds

    // Keep the normal Garmin-style density without clipping larger text.
    property real cardHeight:
        Math.max(
            Math.round(height / 3),
            Dims.h(25),
            UiScale.textPx(Dims.l(8)) * 2
            + UiScale.textPx(Dims.l(7)) * 4
            + Dims.l(8))

    property int currentPos: 0
    property bool pullingFromTop: false

    function showPinnedGlances() {
        cancelFlick()
        editMode = false
        contentY = originY
    }

    function glancesOnScreen() {
        return grid.currentHorizontalPos === 0 && grid.currentVerticalPos === 1
    }

    onDragStarted: pullingFromTop = glancesOnScreen() && contentY <= originY
    onDragEnded: {
        // The Flickable may grab the pointer before the outer grid can.
        if (pullingFromTop && glancesOnScreen() && contentY < originY - height * 0.08) {
            showPinnedGlances()
            grid.moveTo(0, 0)
        }
        pullingFromTop = false
    }

    Connections {
        target:
            typeof fitnessHost !== "undefined" && fitnessHost !== null
            ? fitnessHost
            : null
        function onGlancesPageRequested() {
            glanceList.showPinnedGlances()
        }
    }

    onCurrentPosChanged: {
        rightIndicator.animate()
        leftIndicator.animate()
        topIndicator.animate()
        bottomIndicator.animate()
    }

    Connections {
        target: grid
        function onCurrentVerticalPosChanged() {
            if (grid.currentVerticalPos === 1) {
                showPinnedGlances()
                forbidTop = !glanceList.atYBeginning
                forbidBottom = true
                grid.changeAllowedDirections()
            }
        }
    }

    onAtYBeginningChanged: {
        if ((grid.currentHorizontalPos === 0) && (grid.currentVerticalPos === 1)) {
            forbidTop = !atYBeginning
            grid.changeAllowedDirections()
        }
    }

    Column {
        id: glanceRows
        width: parent.width

            Item {
                visible: glanceList.editMode
                width: parent.width
                height:
                    visible
                    ? Math.max(Dims.h(11), UiScale.controlPx(44))
                    : 0

                Label {
                    anchors.centerIn: parent
                    text: "Done"
                    font {
                        pixelSize: UiScale.textPx(Dims.l(7))
                        family: UiScale.fontFamily
                        bold: true
                    }
                    color: "white"
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: glanceList.editMode = false
                }
            }

        Repeater {
            model: glanceList.visibleFitnessCards

            Loader {
                id: glanceCardLoader
                width: glanceList.width
                height:
                    item
                    ? Math.max(
                        glanceList.cardHeight,
                        item.preferredHeight)
                    : glanceList.cardHeight
                source: "qrc:/qml/GlanceSummaryRow.qml"
                asynchronous: false
                property var glanceRecord: modelData

                onLoaded: {
                    item.width = Qt.binding(function() {
                        return glanceCardLoader.width
                    })
                    item.height = Qt.binding(function() {
                        return glanceCardLoader.height
                    })
                    item.cardData = Qt.binding(function() {
                        return glanceRecord
                    })
                    item.editMode = Qt.binding(function() {
                        return glanceList.editMode
                    })
                    item.pinned = Qt.binding(function() {
                        return glanceRecord.pinned
                    })
                    item.mandatory = Qt.binding(function() {
                        return glanceRecord.mandatory === true
                    })
                }

                Connections {
                    target: glanceCardLoader.item
                    ignoreUnknownSignals: true
                    function onActivate() {
                        if (glanceRecord.slotId === "workouts" && Desktop.showWorkouts)
                            Desktop.showWorkouts()
                        else if (glanceRecord.slotId !== "workouts" && Desktop.showFitnessGlance)
                            Desktop.showFitnessGlance(glanceRecord)
                        else
                            console.warn("[SHELL] Fitness navigation unavailable")
                    }
                    function onEditRequested() {
                        glanceList.editMode = true
                    }
                    function onMoveUpRequested() {
                        glanceList.moveGlance(
                            glanceRecord.slotId, -1)
                    }
                    function onMoveDownRequested() {
                        glanceList.moveGlance(
                            glanceRecord.slotId, 1)
                    }
                    function onTogglePinRequested() {
                        if (!glanceRecord.mandatory)
                            glanceList.toggleGlance(
                                glanceRecord.slotId)
                    }
                }
            }
        }

        Repeater {
            id: launcherRows
            model: launcherModel
            delegate: MouseArea {
        id: cardDelegate
        width: glanceList.width
            readonly property real preferredHeight:
                hasGlance
                ? richTitle.implicitHeight
                  + Dims.l(5)
                  + (rangeBar.visible
                     ? rangeBar.height + Dims.l(1.5)
                     : 0)
                  + (segmentBar.visible
                     ? segmentBar.height + Dims.l(1.5)
                     : 0)
                  + glanceMetadata.height
                  + Dims.l(2)
                : simpleTitle.implicitHeight + Dims.l(8)
        readonly property bool isFitnessApp: {
            var pathLooksLikeFitness = !!(
                appItem
                && appItem.filePath
                && String(appItem.filePath).indexOf(
                    "bolide-fitness.desktop") >= 0)
            var titleLooksLikeFitness = !!(
                appItem
                && String(appItem.title).toLowerCase().indexOf(
                    "workout") >= 0)
            var iconLooksLikeFitness = !!(
                appItem
                && String(appItem.iconId).indexOf("fitness") >= 0)
            var registryOwnsApp = !!(
                appItem
                && glanceList.registryAvailable
                && glanceRegistry.hasGlance(appItem.filePath))
            var glanceLooksLikeFitness = !!(
                glance
                && (glance.appId === "org.bolide.fitness"
                    || (glance.cardUrl
                        && String(glance.cardUrl).indexOf(
                            "FitnessGlanceCard.qml") >= 0)))
            return pathLooksLikeFitness
                || titleLooksLikeFitness
                || iconLooksLikeFitness
                || registryOwnsApp
                || glanceLooksLikeFitness
        }
        visible: !isFitnessApp
        height:
            isFitnessApp
            ? 0
            : Math.max(glanceList.cardHeight, preferredHeight)
        enabled: !glanceList.dragging
        readonly property var appItem:
            model && model.object ? model.object : null

        // Query glance data for this app (re-evaluated on glanceRevision change)
        property var glance: {
            glanceList.glanceRevision  // dependency trigger
            if (!glanceList.registryAvailable || !appItem)
                return {}
            return glanceRegistry.glanceForApp(appItem.filePath)
        }
        property bool hasGlance: !!(glance && glance.title !== undefined)

        onClicked: {
            if (appItem)
                Desktop.launchApplication(appItem)
        }

        // Press feedback
        Rectangle {
            anchors.fill: parent
            color: cardDelegate.pressed ? "#18FFFFFF" : "transparent"
            Behavior on color { ColorAnimation { duration: 100 } }
        }

        // Thin colored accent bar on the left
        Rectangle {
            id: accentBar
            anchors {
                left: parent.left
                leftMargin: glanceList.safeInset
                top: parent.top
                topMargin: Dims.l(2)
                bottom: parent.bottom
                bottomMargin: Dims.l(2)
            }
            width: Dims.l(0.8)
            radius: width / 2
            color: hasGlance && glance.color ? glance.color
                                             : appItem
                                               ? alb.centerColor(appItem.filePath)
                                               : "#666666"
        }

        // ── Rich glance card (has D-Bus data) ──────────────────────
        Item {
            id: richCard
            visible: hasGlance
            anchors {
                left: accentBar.right
                leftMargin: Dims.l(3)
                right: parent.right
                rightMargin: glanceList.safeInset
                top: parent.top
                topMargin: Dims.l(2)
                bottom: parent.bottom
                bottomMargin: Dims.l(2)
            }

            // Optional small icon next to title
            Icon {
                id: glanceIcon
                visible: !!(
                    hasGlance
                    && typeof glance.icon === "string"
                    && glance.icon !== "")
                anchors {
                    top: parent.top
                    topMargin: Dims.l(1)
                    left: parent.left
                }
                width: visible ? Dims.l(6) : 0
                height: width
                name: (hasGlance && glance.icon) ? glance.icon : ""
                color: accentBar.color
            }

            // Line 1: Title
            Label {
                id: richTitle
                anchors {
                    top: parent.top
                    topMargin: Dims.l(1)
                    left: glanceIcon.visible ? glanceIcon.right : parent.left
                    leftMargin: glanceIcon.visible ? Dims.l(1.5) : 0
                    right: parent.right
                }
                text: hasGlance && glance.title ? glance.title : ""
                font {
                    pixelSize: UiScale.textPx(Dims.l(8))
                    family: UiScale.fontFamily || "Roboto Condensed"
                    styleName: "Bold"
                }
                color: "white"
                wrapMode: Text.WordWrap
            }

            // Line 2: Range bar (visible if progress is defined)
            Rectangle {
                id: rangeBar
                visible: !!(
                    hasGlance
                    && glance.progress !== undefined
                    && glance.progress >= 0)
                anchors {
                    top: richTitle.bottom
                    topMargin: Dims.l(1.5)
                    left: parent.left
                    right: parent.right
                }
                height: visible ? Dims.l(1.2) : 0
                radius: height / 2
                color: "#30FFFFFF"

                Rectangle {
                    anchors {
                        left: parent.left
                        top: parent.top
                        bottom: parent.bottom
                    }
                    width: parent.width * Math.min(1.0, hasGlance ? (glance.progress || 0) : 0)
                    radius: parent.radius
                    color: accentBar.color
                }

                Rectangle {
                    visible: hasGlance && glance.progress > 0
                    anchors.verticalCenter: parent.verticalCenter
                    x: parent.width * Math.min(1.0, hasGlance ? (glance.progress || 0) : 0) - width / 2
                    width: Dims.l(1.8)
                    height: width
                    radius: width / 2
                    color: "white"
                }
            }

            // Line 2 alt: Multi-segment color bar (like Garmin Training Readiness)
            Row {
                id: segmentBar
                visible: !!(
                    hasGlance
                    && glance.barSegments !== undefined
                    && glance.barSegments.length > 0)
                anchors {
                    top: richTitle.bottom
                    topMargin: Dims.l(1.5)
                    left: parent.left
                    right: parent.right
                }
                height: visible ? Dims.l(1.2) : 0
                spacing: 1

                Repeater {
                    model: (hasGlance && glance.barSegments) ? glance.barSegments : []
                    Rectangle {
                        width: (segmentBar.width - (segmentBar.spacing * ((hasGlance && glance.barSegments) ? glance.barSegments.length - 1 : 0)))
                               * (modelData.width || (1.0 / ((hasGlance && glance.barSegments) ? glance.barSegments.length : 1)))
                        height: segmentBar.height
                        radius: height / 2
                        color: modelData.color || "#666"
                    }
                }
            }

            // Line 3: Label (left) + Value (right)
            Item {
                id: glanceMetadata
                anchors {
                    top: rangeBar.visible ? rangeBar.bottom
                       : segmentBar.visible ? segmentBar.bottom
                       : richTitle.bottom
                    topMargin: Dims.l(1.5)
                    left: parent.left
                    right: parent.right
                }
                height: Math.max(leftMetadata.height, glanceValueRight.height)

                Column {
                    id: leftMetadata
                    anchors {
                        left: parent.left
                        verticalCenter: parent.verticalCenter
                    }
                    width:
                        parent.width
                        - (glanceValueRight.visible
                           ? glanceValueRight.width + Dims.l(2)
                           : 0)
                    spacing: Dims.l(0.5)

                    Label {
                        id: glanceLabel
                        width: parent.width
                        text: hasGlance && glance.label ? glance.label : ""
                        font {
                            pixelSize: UiScale.textPx(Dims.l(7))
                            family: UiScale.fontFamily || "Roboto Condensed"
                        }
                        color: "#A0FFFFFF"
                        wrapMode: Text.WordWrap
                    }

                    Label {
                        id: glanceValue
                        visible:
                            hasGlance
                            && glance.value
                            && glance.value !== ""
                        width: parent.width
                        text: hasGlance && glance.value ? glance.value : ""
                        font {
                            pixelSize: UiScale.textPx(Dims.l(7))
                            family: UiScale.fontFamily || "Roboto Condensed"
                            styleName: "Bold"
                        }
                        color: "white"
                        wrapMode: Text.WordWrap
                    }
                }

                Label {
                    id: glanceValueRight
                    visible: !!(
                        hasGlance
                        && glance.valueRight !== undefined
                        && String(glance.valueRight) !== "")
                    anchors {
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }
                    width: parent.width * 0.4
                    text: hasGlance && glance.valueRight ? glance.valueRight : ""
                    font {
                        pixelSize: UiScale.textPx(Dims.l(7))
                        family: UiScale.fontFamily || "Roboto Condensed"
                        styleName: "Bold"
                    }
                    color: "white"
                    horizontalAlignment: Text.AlignRight
                    wrapMode: Text.WordWrap
                }
            }
        }

        // ── Simple row (no glance data) ────────────────────────────
        Item {
            id: simpleRow
            visible: !hasGlance
            anchors {
                left: accentBar.right
                leftMargin: Dims.l(3)
                right: parent.right
                rightMargin: glanceList.safeInset
                verticalCenter: parent.verticalCenter
            }
            height: simpleTitle.height

            Icon {
                id: simpleIcon
                anchors {
                    left: parent.left
                    verticalCenter: parent.verticalCenter
                }
                width: Dims.l(8)
                height: width
                name: !appItem || appItem.iconId === ""
                      ? "ios-help" : appItem.iconId
                color: accentBar.color
            }

            Label {
                id: simpleTitle
                anchors {
                    left: simpleIcon.right
                    leftMargin: Dims.l(2)
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                text: (appItem ? appItem.title : "")
                      + localeManager.changesObserver
                font {
                    pixelSize: UiScale.textPx(Dims.l(8))
                    family: UiScale.fontFamily || "Roboto Condensed"
                    styleName: "Bold"
                }
                color: "white"
                wrapMode: Text.WordWrap
            }
        }

        // Bottom separator line
        Rectangle {
            anchors {
                bottom: parent.bottom
                left: parent.left
                leftMargin: glanceList.safeInset
                right: parent.right
                rightMargin: glanceList.safeInset
            }
            height: 1
            color: "#15FFFFFF"
        }
            }
        }
    }

    Component.onCompleted: {
        toLeftAllowed = false
        toRightAllowed = false
        toBottomAllowed = false
        toTopAllowed = false
        forbidTop = !atYBeginning
        forbidBottom = true
        forbidLeft = false
        forbidRight = false
        launcherColorOverride = true
    }

    onContentYChanged: {
        var itemH = glanceList.cardHeight
        if (itemH > 0) {
            var lowerStop = Math.floor(contentY / itemH)
            var ratio = (contentY % itemH) / itemH
            currentPos = Math.round(lowerStop + ratio)
        }
    }
}
