/*
 * SettingsPanel.qml — In-process settings panel for bolide-shell.
 * Loads settings/main.qml directly in the compositor process,
 * eliminating the separate process startup + QML compilation overhead.
 */
import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.shellui 1.0

Item {
    id: settingsPanel
    anchors.fill: parent
    visible: false
    z: 10  // Above app layer, below gesture area
    LayoutMirroring.enabled:
        Qt.application.layoutDirection === Qt.RightToLeft

    property bool active: false
    property bool directWorkoutsActive: false
    property bool workoutsFromSettings: false
    property bool displayOn: true
    property bool sourcePrepared: false
    property bool preparationFailed: false
    property var preparedMainComponent: null
    readonly property bool preparedMainComponentReady:
        preparedMainComponent
        && preparedMainComponent.status === Component.Ready
    readonly property int physicalWakeHardCeilingMs: 770
    readonly property int wakePreloadDelayMs:
        physicalWakeHardCeilingMs + 130
    readonly property bool settingsBackgroundSuspended:
        !!settingsLoader.item && settingsLoader.item.backgroundSuspended
    property real showRequestedAtMs: 0
    property real preloadRequestedAtMs: 0
    property string pendingPage: ""
    property bool glanceDetailPage: false
    property bool openedFromWatchface: false
    // Opened straight from the glance list or the watchface, so the first back
    // goes there, not to a Settings menu the page never came from.
    readonly property bool leaveOnFirstBack:
        glanceDetailPage || openedFromWatchface

    function prepareMainComponent() {
        if (preparedMainComponent)
            return
        preparationFailed = false
        var component = Qt.createComponent(
            "qrc:/qml/settings/main.qml",
            Component.Asynchronous)
        preparedMainComponent = component
        function reportPreparedStatus() {
            if (component !== preparedMainComponent)
                return
            if (component.status === Component.Ready) {
                preparationFailed = false
                console.warn(
                    "[SHELL] Prepared Settings menu ready")
            } else if (component.status === Component.Error) {
                preparationFailed = true
                console.warn(
                    "[SHELL] Failed to prepare Settings menu: "
                    + component.errorString())
            }
        }
        component.statusChanged.connect(reportPreparedStatus)
        reportPreparedStatus()
    }

    function preload() {
        prepareMainComponent()
        if (settingsLoader.item || settingsLoader.status === Loader.Loading)
            return
        preloadRequestedAtMs = Date.now()
        settingsLoader.active = true
    }

    function schedulePreload() {
        if (settingsLoader.item || active || sourcePrepared
                || wakePreloadTimer.running)
            return
        wakePreloadTimer.restart()
    }

    function reportVisible() {
        if (!active || directWorkoutsActive || !settingsLoader.item || showAnim.running
                || showRequestedAtMs === 0
                || !settingsLoader.item.menuReady)
            return
        if (settingsLoader.item.resumeBackground)
            settingsLoader.item.resumeBackground()
        console.warn("[SHELL] Settings content visible in "
                     + (Date.now() - showRequestedAtMs)
                     + "ms")
        showRequestedAtMs = 0
    }

    function show() {
        wakePreloadTimer.stop()
        hideAnim.stop()
        leaveWorkouts()
        glanceDetailPage = false
        openedFromWatchface = false
        showRequestedAtMs = Date.now()
        if (settingsLoader.item) {
            // Reset to root menu so we don't resume on a sub-page
            if (settingsLoader.item.backToMainMenu)
                settingsLoader.item.backToMainMenu()
        } else {
            preload()
        }
        visible = true
        active = true
        showAnim.start()
    }

    function showPage(key) {
        if (key === "workouts") {
            fitnessHost.closeGlance()
            showWorkouts()
            return
        }
        pendingPage = key
        show()
        glanceDetailPage = /-detail$/.test(key)
        openPendingPage()
    }

    function showWatchfacePage() {
        showPage("watchface")
        openedFromWatchface = true
    }

    function showWorkouts() {
        wakePreloadTimer.stop()
        if (fitnessHost)
            fitnessHost.preload()
        pendingPage = ""
        showRequestedAtMs = Date.now()
        var alreadyVisible = active && !hideAnim.running
        if (!directWorkoutsActive)
            workoutsFromSettings = alreadyVisible
        hideAnim.stop()
        directWorkoutsActive = true
        visible = true
        active = true
        if (!alreadyVisible)
            showAnim.start()
    }

    function showGlance(data) {
        fitnessHost.openGlance(data)
        showWorkouts()
    }

    function leaveWorkouts() {
        if (!directWorkoutsActive)
            return
        directWorkoutsActive = false
        workoutsFromSettings = false
        fitnessHost.closeGlance()
        fitnessHost.setViewActive(false)
    }

    function openPendingPage() {
        if (!settingsLoader.item || pendingPage === "")
            return
        if (settingsLoader.item.openPageDirect)
            settingsLoader.item.openPageDirect(pendingPage)
        else if (settingsLoader.item.openPage)
            settingsLoader.item.openPage(pendingPage)
        pendingPage = ""
    }

    function retryFailedLoad() {
        if (directWorkoutsActive) {
            var workoutsSource = directWorkoutsLoader.source
            directWorkoutsLoader.source = ""
            directWorkoutsLoader.source = workoutsSource
            return
        }

        var oldComponent = preparedMainComponent
        settingsLoader.active = false
        settingsLoader.source = ""
        preparationFailed = false
        preparedMainComponent = null
        if (oldComponent && oldComponent.destroy)
            oldComponent.destroy()
        prepareMainComponent()
        settingsLoader.source = ""
        settingsLoader.active = true
    }

    function recoverFromFailedLoad() {
        if (!goBack())
            hide()
    }

    function hide() {
        pendingPage = ""
        if (!active || hideAnim.running)
            return
        if (directWorkoutsActive && !workoutsFromSettings) {
            showAnim.stop()
            hideAnim.stop()
            visible = false
            active = false
            leaveWorkouts()
            return
        }
        showAnim.stop()
        hideAnim.start()
    }

    function suspend() {
        wakePreloadTimer.stop()
        showAnim.stop()
        hideAnim.stop()
        visible = false
        active = false
        x = width
        showRequestedAtMs = 0
        preloadRequestedAtMs = 0
        pendingPage = ""
        leaveWorkouts()
        if (settingsLoader.item) {
            if (settingsLoader.item.backToMainMenu)
                settingsLoader.item.backToMainMenu()
            if (settingsLoader.item.suspendBackground)
                settingsLoader.item.suspendBackground()
        }
    }

    readonly property bool glanceDetailOpen:
        directWorkoutsActive
        ? !!fitnessHost && Object.keys(fitnessHost.activeGlance || {}).length > 0
        : glanceDetailPage

    // A short screen-off keeps the open page: the panel times out after a few
    // seconds, which is quickly reached while reading or thinking. A glance
    // was only looked at, so the next wake shows the time.
    function displayTurnedOff(keep) {
        if (!keep || !active || hideAnim.running
                || (glanceDetailOpen && !liveWorkoutOpen)) {
            suspend()
            return
        }
        showAnim.stop()
        x = 0
        visible = false
    }

    // A running workout stays in front for as long as it takes, also when it
    // was started or opened from a glance.
    readonly property bool liveWorkoutOpen:
        active && directWorkoutsActive && !!fitnessHost
        && fitnessHost.workoutActive

    function dropStalePage() {
        if (active && !liveWorkoutOpen)
            suspend()
    }

    function displayTurningOn() {
        if (active)
            visible = true
    }

    function unload() {
        suspend()
        settingsLoader.active = false
        settingsLoader.source = ""
        sourcePrepared = false
    }

    // Pop one layer in settings navigation; returns true if popped
    function goBack() {
        if (!active || hideAnim.running)
            return false
        if (directWorkoutsActive) {
            if (workoutsFromSettings)
                leaveWorkouts()
            else
                hide()
            return true
        }
        if (leaveOnFirstBack && settingsLoader.item
                && settingsLoader.item.onFirstLayer
                && settingsLoader.item.onFirstLayer()) {
            hide()
            return true
        }
        if (settingsLoader.item && settingsLoader.item.goBack)
            return settingsLoader.item.goBack()
        return false
    }

    // Slide in from right (same as app windows)
    NumberAnimation {
        id: showAnim
        target: settingsPanel
        property: "x"
        from: settingsPanel.width
        to: 0
        duration: 200
        easing.type: Easing.OutQuint
        onStarted: settingsPanel.visible = true
        onStopped: settingsPanel.reportVisible()
    }

    SequentialAnimation {
        id: hideAnim
        NumberAnimation {
            target: settingsPanel
            property: "x"
            from: 0
            to: settingsPanel.width
            duration: 200
            easing.type: Easing.OutQuint
        }
        ScriptAction {
            script: {
                settingsPanel.visible = false
                settingsPanel.active = false
                settingsPanel.leaveWorkouts()
            }
        }
    }

    Timer {
        id: wakePreloadTimer
        interval: wakePreloadDelayMs
        repeat: false
        onTriggered: settingsPanel.preload()
    }

    Connections {
        target: fitnessHost
        function onWorkoutsPageRequested() {
            console.warn(
                "[SHELL] Workouts requested at " + Date.now())
            settingsPanel.showWorkouts()
        }
    }

    Connections {
        target: glanceRegistry
        function onGlanceActivationRequested(data) {
            settingsPanel.showGlance(data)
        }
        function onSettingsPageRequested(pageKey) {
            if (pageKey)
                settingsPanel.showPage(pageKey)
            else
                settingsPanel.show()
        }
    }

    onDisplayOnChanged: {
        if (fitnessHost)
            fitnessHost.setDisplayOn(displayOn)
        if (displayOn && directWorkoutsActive && directWorkoutsLoader.item)
            directWorkoutsLoader.item.updateRouteActivity()
    }

    Component.onCompleted: {
        if (fitnessHost)
            fitnessHost.setDisplayOn(displayOn)
    }

    // Background
    Rectangle {
        anchors.fill: parent
        color: "black"
    }

    Loader {
        id: settingsLoader
        z: 1
        // The menu exists before the page requested on top of it does.
        visible: !settingsPanel.directWorkoutsActive
                 && settingsPanel.pendingPage === ""
        anchors.fill: parent
        asynchronous: true
        active: false
        sourceComponent:
            settingsPanel.preparedMainComponentReady
            ? settingsPanel.preparedMainComponent
            : undefined
        source: ""

        onStatusChanged: {
            if (status === Loader.Ready) {
                sourcePrepared = true
                if (preloadRequestedAtMs > 0)
                    console.warn("[SHELL] Settings preload ready in "
                                 + (Date.now() - preloadRequestedAtMs)
                                 + "ms")
                preloadRequestedAtMs = 0
                settingsPanel.reportVisible()
                settingsPanel.openPendingPage()
                if (!settingsPanel.displayOn && !settingsPanel.active)
                    settingsPanel.suspend()
            }
            if (status === Loader.Error) {
                sourcePrepared = false
                console.warn("[SHELL] Failed to load settings QML: " + settingsLoader.sourceComponent)
            }
        }

        Connections {
            target: settingsLoader.item
            ignoreUnknownSignals: true
            function onMenuReadyChanged() {
                settingsPanel.reportVisible()
            }
            function onBackRequested() {
                if (!settingsPanel.directWorkoutsActive
                        && !settingsPanel.goBack())
                    settingsPanel.hide()
            }
            function onWatchfaceChosen() {
                if (settingsPanel.openedFromWatchface)
                    settingsPanel.hide()
            }
        }
    }

    Loader {
        id: directWorkoutsLoader
        anchors.fill: parent
        z: 2
        active:
            settingsPanel.directWorkoutsActive
            || fitnessHost.preparedFitnessComponentReady
        visible: settingsPanel.directWorkoutsActive
        asynchronous: true
        source: "qrc:/qml/settings/WorkoutsPage.qml"
        onLoaded: {
            item.routeActive = Qt.binding(function() {
                return settingsPanel.directWorkoutsActive
            })
        }
        Connections {
            target: directWorkoutsLoader.item
            function onBackRequested() {
                settingsPanel.goBack()
            }
        }
        onStatusChanged: {
            if (status === Loader.Error)
                console.warn(
                    "[SHELL] Failed to preload direct Workouts: "
                    + source)
        }
    }

    Rectangle {
        id: loaderErrorState
        visible:
            settingsPanel.active
            && (settingsPanel.preparationFailed
                || (settingsPanel.directWorkoutsActive
                 && directWorkoutsLoader.status === Loader.Error)
                || (!settingsPanel.directWorkoutsActive
                    && settingsLoader.status === Loader.Error))
        anchors.centerIn: parent
        width: Math.min(
            parent.width
            - 2 * (DeviceSpecs.hasRoundScreen
                   ? Dims.w(12) : Dims.w(6)),
            Dims.w(78))
        height: loaderErrorColumn.height + Dims.h(10)
        radius: Dims.l(5)
        color: "#E0181818"
        border.color: "#55FFFFFF"
        border.width: 1
        z: 110

        Column {
            id: loaderErrorColumn
            width: parent.width - Dims.w(8)
            anchors.centerIn: parent
            spacing: Dims.h(2)

            Label {
                width: parent.width
                text:
                    settingsPanel.directWorkoutsActive
                    ? qsTr("Workouts unavailable")
                    : qsTr("Settings unavailable")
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
                text:
                    qsTr("Retry loading this screen or go back and continue.")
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
                    onClicked: settingsPanel.retryFailedLoad()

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
                    onClicked: settingsPanel.recoverFromFailedLoad()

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
