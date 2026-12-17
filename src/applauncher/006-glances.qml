/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * Garmin-style vertical glance list.
 *
 * The list is the user's choice, stored under GlanceCatalog.listKey: glances
 * (Fitness, Calendar, Notifications, Weather) and installed apps, in order,
 * followed by a permanent Edit row. Settings -> Glances edits the same key;
 * a long press on any card, or the Edit row, opens it.
 *
 * What a card shows comes from GlanceData.cardModel() (catalogue entry plus
 * the record Fitness published or the data of a system source) and is drawn
 * by GlanceCard, whose look comes from GlanceStyle. Nothing here is a layout
 * or style value.
 *
 * Battery: no timers or polling. The calendar, notification, weather and sun
 * sources are lazily loaded on the first visit of this page, only while a
 * glance in the list uses them, and update from their own signals.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.shellui 1.0
import org.bolide.glances 1.0
import Nemo.Configuration 1.0
import "qrc:/qml/desktop.js" as Desktop
import "qrc:/qml/GlanceCatalog.js" as GlanceCatalog
import "qrc:/qml/GlanceData.js" as GlanceData

ListView {
    id: glanceList
    model: glanceList.rows
    cacheBuffer: glanceList.rows.length * glanceList.cardHeight
    LayoutMirroring.enabled:
        Qt.application.layoutDirection === Qt.RightToLeft

    property bool fakePressed: false
    readonly property real safeInset:
        DeviceSpecs.hasRoundScreen
        ? Math.max(Dims.w(6), width * 0.07)
        : Dims.w(5)
    readonly property bool registryAvailable:
        typeof glanceRegistry !== "undefined" && glanceRegistry !== null

    // True once this page has been on screen; the system sources load then.
    property bool everShown: false
    // The wall clock the Calendar marker uses, taken whenever the page is
    // shown (no timer keeps it moving while it is off screen).
    property real nowMs: Date.now()

    // Re-read glance data when registry signals changes
    property int glanceRevision: 0
    Connections {
        target: glanceList.registryAvailable ? glanceRegistry : null
        function onGlancesChanged() { glanceRevision++ }
    }

    ConfigurationValue {
        id: glanceListValue
        key: GlanceCatalog.listKey
        defaultValue: GlanceCatalog.defaultList
        onValueChanged: glanceList.updateRows()
    }

    // The addable apps of the launcher; the model is read on change only.
    property var installedApps: []
    function refreshInstalledApps() {
        var apps = GlanceCatalog.installedApps(
            typeof launcherModel !== "undefined" ? launcherModel : null)
        if (JSON.stringify(apps) !== JSON.stringify(installedApps)) {
            installedApps = apps
            updateRows()
        }
    }
    Connections {
        target: typeof launcherModel !== "undefined" && launcherModel
                && launcherModel.itemCount !== undefined
                ? launcherModel : null
        ignoreUnknownSignals: true
        function onItemCountChanged() { glanceList.refreshInstalledApps() }
        function onItemAdded() { glanceList.refreshInstalledApps() }
        function onItemRemoved() { glanceList.refreshInstalledApps() }
    }

    // The stored ids in order plus the Edit row. The list is only replaced
    // when the ids change, so the launcher filling in its apps at startup
    // does not rebuild the cards over and over.
    property var rows: []
    function updateRows() {
        var next = GlanceCatalog.rows(glanceListValue.value, installedApps)
        if (next.join("\n") !== rows.join("\n"))
            rows = next
    }

    // Which system sources a glance of the list needs.
    readonly property var neededSources: {
        var needed = ({})
        for (var i = 0; i < rows.length; i++) {
            var wanted = GlanceCatalog.entry(rows[i], installedApps)
            if (wanted)
                needed[wanted.source] = true
        }
        return needed
    }

    // Fitness publishes by its own ids; the catalogue maps to them with
    // `fitnessId`.
    readonly property var publishedFitnessCards: {
        glanceRevision
        var published = {}
        if (registryAvailable) {
            var all = glanceRegistry.allGlances()
            for (var i = 0; i < all.length; i++) {
                var record = all[i] || {}
                var id = GlanceCatalog.publishedId(
                    record.id || record.glanceId)
                if (id !== "")
                    published[id] = record
            }
        }
        return published
    }

    Loader {
        id: calendarSource
        asynchronous: true
        active: glanceList.everShown
                && glanceList.neededSources.calendar === true
        source: "qrc:/qml/glances/GlanceSourceCalendar.qml"
    }
    Loader {
        id: notificationsSource
        asynchronous: true
        active: glanceList.everShown
                && glanceList.neededSources.notifications === true
        source: "qrc:/qml/glances/GlanceSourceNotifications.qml"
    }
    Loader {
        id: weatherSource
        asynchronous: true
        active: glanceList.everShown
                && glanceList.neededSources.weather === true
        source: "qrc:/qml/glances/GlanceSourceWeather.qml"
    }

    Loader {
        id: sunSource
        asynchronous: true
        active: glanceList.everShown
                && glanceList.neededSources.sun === true
        source: "qrc:/qml/glances/GlanceSourceSun.qml"
    }

    Loader {
        id: alarmSource
        asynchronous: true
        active: glanceList.everShown
                && glanceList.neededSources.alarm === true
        source: "qrc:/qml/glances/GlanceSourceAlarm.qml"
    }

    Loader {
        id: musicSource
        asynchronous: true
        active: glanceList.everShown
                && glanceList.neededSources.music === true
        source: "qrc:/qml/glances/GlanceSourceMusic.qml"
    }

    function patchFor(source) {
        var loader =
            source === "calendar" ? calendarSource
            : source === "notifications" ? notificationsSource
            : source === "weather" ? weatherSource
            : source === "sun" ? sunSource
            : source === "alarm" ? alarmSource
            : source === "music" ? musicSource
            : null
        return loader && loader.item ? loader.item.patch : null
    }

    readonly property var glanceContext: ({
        "now": nowMs,
        "use12h": calendarSource.item ? calendarSource.item.use12h : false,
        "fahrenheit":
            weatherSource.item ? weatherSource.item.fahrenheit : false
    })

    // Bring the sources up to date; called when the page is shown.
    function refreshSources() {
        nowMs = Date.now()
        if (calendarSource.item)
            calendarSource.item.refresh()
        if (weatherSource.item)
            weatherSource.item.refresh()
        if (sunSource.item)
            sunSource.item.refresh()
        if (alarmSource.item)
            alarmSource.item.refresh()
        if (notificationsSource.item)
            notificationsSource.item.refresh()
    }

    function openEditor() {
        if (Desktop.showSettingsPage)
            Desktop.showSettingsPage("glances")
        else
            console.warn("[SHELL] Glance settings navigation unavailable")
    }

    function launchInstalledApp(appIdentifier) {
        var item = GlanceCatalog.launcherItem(
            typeof launcherModel !== "undefined" ? launcherModel : null,
            appIdentifier)
        return item ? Desktop.launchApplication(item) : false
    }

    function activate(glanceEntry, record) {
        if (!glanceEntry)
            return
        switch (glanceEntry.target) {
        case "settings":
            openEditor()
            break
        case "notifications":
            grid.moveTo(-1, 0)
            break
        case "workouts":
            if (Desktop.showWorkouts)
                Desktop.showWorkouts()
            break
        case "glance":
            // The registry is empty after a boot until Fitness has run once;
            // WorkoutsPage routes a bare id through its fallback pages.
            if (!record)
                record = {
                    "id": glanceEntry.fitnessId,
                    "glanceId": glanceEntry.fitnessId
                }
            if (Desktop.showFitnessGlance)
                Desktop.showFitnessGlance(record)
            else
                console.warn("[SHELL] Fitness navigation unavailable")
            break
        case "detail":
            // The glance's own detail screen, a settings-layer page that
            // builds its pages only once it is opened.
            if (Desktop.showSettingsPage)
                Desktop.showSettingsPage(glanceEntry.detail)
            break
        case "app":
            launchInstalledApp(glanceEntry.id)
            break
        case "music":
            // The card shows what plays; a tap opens Songs, where the
            // songs, their places and play/pause are.
            launchInstalledApp(glanceEntry.appId)
            break
        default:
            launchInstalledApp(glanceEntry.target)
        }
    }

    anchors.fill: parent
    flickableDirection: Flickable.VerticalFlick
    clip: true
    boundsBehavior: Flickable.DragOverBounds

    // A card with a graph takes a third of the list; a name-only card is
    // shorter. A card never gets shorter than its content needs.
    readonly property real cardHeight:
        Math.max(1, Math.round(height / GlanceStyle.targetVisibleCards))

    property int currentPos: 0
    property bool pullingFromTop: false

    // The card under a line across the middle of the viewport is the selected
    // one. The line runs from the middle of the shortest card at the top of
    // the list to the middle of the shortest card at the bottom, so every
    // card, the first and the last too, is selected at some scroll position.
    readonly property real selectionInset: GlanceStyle.cardMinHeight / 2
    readonly property real scrollRange: Math.max(0, contentHeight - height)
    readonly property real scrollProgress:
        scrollRange > 0
        ? Math.min(1, Math.max(0, (contentY - originY) / scrollRange))
        : 0
    readonly property int selectedIndex:
        count > 0
        ? indexAt(width / 2, contentY + selectionInset
                             + scrollProgress * (height - 2 * selectionInset))
        : -1

    function showPinnedGlances() {
        cancelFlick()
        contentY = originY
    }

    function glancesOnScreen() {
        return grid.currentHorizontalPos === 0 && grid.currentVerticalPos === 1
    }

    function noteShown() {
        if (!glancesOnScreen())
            return
        everShown = true
        refreshSources()
        // The Fitness cards have no publisher after boot until the lazily
        // started runtime runs; the host defers that start, see
        // FitnessShellHost::scheduleGlanceRefresh().
        if (neededSources.fitness === true && hasFitnessHost())
            fitnessHost.scheduleGlanceRefresh()
    }

    function hasFitnessHost() {
        return typeof fitnessHost !== "undefined" && fitnessHost !== null
    }

    onDragStarted: {
        pullingFromTop = glancesOnScreen() && contentY <= originY
    }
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
                glanceList.noteShown()
            } else if (glanceList.hasFitnessHost()) {
                fitnessHost.cancelGlanceRefresh()
            }
        }
    }

    onAtYBeginningChanged: {
        if ((grid.currentHorizontalPos === 0) && (grid.currentVerticalPos === 1)) {
            forbidTop = !atYBeginning
            grid.changeAllowedDirections()
        }
    }

    delegate: Component {
        Loader {
            id: cardLoader
            objectName: "glanceCardLoader"
            readonly property var catalogEntry:
                GlanceCatalog.entry(modelData, glanceList.installedApps)
            readonly property var fitnessRecord:
                catalogEntry && catalogEntry.source === "fitness"
                ? glanceList.publishedFitnessCards[catalogEntry.fitnessId]
                  || null
                : null
            readonly property var glanceModel:
                catalogEntry
                ? GlanceData.cardModel(
                    catalogEntry, fitnessRecord,
                    glanceList.patchFor(catalogEntry.source),
                    glanceList.glanceContext)
                : null
            readonly property real baseHeight:
                catalogEntry && catalogEntry.layout === "name-only"
                ? GlanceStyle.cardMinHeight
                : glanceList.cardHeight

            width: glanceList.width
            height:
                !catalogEntry
                ? 0
                : item
                  ? Math.max(baseHeight, item.preferredHeight)
                  : baseHeight
            visible: !!catalogEntry
            source: "qrc:/qml/GlanceCard.qml"
            asynchronous: false

            onLoaded: {
                item.width = Qt.binding(function() {
                    return cardLoader.width
                })
                item.height = Qt.binding(function() {
                    return cardLoader.height
                })
                item.safeInset = Qt.binding(function() {
                    return glanceList.safeInset
                })
                item.glance = Qt.binding(function() {
                    return cardLoader.glanceModel
                })
                item.selected = Qt.binding(function() {
                    return index === glanceList.selectedIndex
                })
                item.enabled = Qt.binding(function() {
                    return !glanceList.dragging
                })
            }

            Connections {
                target: cardLoader.item
                ignoreUnknownSignals: true
                function onActivated() {
                    glanceList.activate(
                        cardLoader.catalogEntry, cardLoader.fitnessRecord)
                }
                function onLongPressed() {
                    glanceList.openEditor()
                }
            }
        }
    }

    Component.onCompleted: {
        updateRows()
        refreshInstalledApps()
        toLeftAllowed = false
        toRightAllowed = false
        toBottomAllowed = false
        toTopAllowed = false
        forbidTop = !atYBeginning
        forbidBottom = true
        forbidLeft = false
        forbidRight = false
        launcherColorOverride = true
        noteShown()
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
