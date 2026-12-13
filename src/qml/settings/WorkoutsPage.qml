import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0

Item {
    id: root
    anchors.fill: parent
    property bool routeActive: false
    property bool reloadBlocked: false
    property bool glanceRouteFailed: false
    signal backRequested()

    readonly property var fallbackGlancePages: ({
        "readiness": "readiness",
        "training-readiness": "readiness",
        "training-status": "trends",
        "sleep": "sleep-overview",
        "heart-rate": "heart-rate-history",
        "steps": "steps-history",
        "hrv-status": "body-metrics",
        "stress": "body-metrics",
        "pulse-ox": "body-metrics",
        "respiration": "body-metrics",
        "temperature": "body-metrics",
        "calories": "body-metrics",
        "floors-climbed": "body-metrics",
        "distance": "workouts",
        "altitude": "workouts",
        "body-battery": "readiness",
        "recovery-time": "trends",
        "endurance": "trends",
        "sensors-lab": "sensors-lab-detail"
    })

    // The Fitness UI is created already pointed at the requested page (see
    // syncFitnessView) so it never builds or shows its default page first.
    property string armedPageId: ""

    function glancePageId(data) {
        if (!data || Object.keys(data).length === 0)
            return ""
        var route = data.route || {}
        var id = data.id || data.glanceId
        var pageId = data.pageId || route.screenId || route.folderId
        // A saved registry entry may still point the two history cards at the
        // old general Health detail until Fitness publishes its fresh data.
        if (!pageId || (pageId === "body-metrics" && (id === "heart-rate" || id === "steps")))
            pageId = fallbackGlancePages[id]
        return typeof pageId === "string" ? pageId : ""
    }

    function openActiveGlance() {
        if (!routeActive || !fitnessView.item)
            return
        var data = fitnessHost.activeGlance || {}
        if (Object.keys(data).length === 0) {
            if (fitnessView.item.navState === "l2")
                fitnessView.item.backToL1()
            glanceRouteFailed = false
            return
        }
        var pageId = glancePageId(data)
        glanceRouteFailed = pageId.length === 0
            || fitnessView.item.openGlance(pageId, true) === false
        if (glanceRouteFailed)
            console.warn("[SHELL] Unknown Fitness detail route: " + pageId)
    }

    // A view that was created on the requested page is already there; only a
    // view that missed it (changed request, unknown page) is routed.
    function landOnActiveGlance() {
        var item = fitnessView.item
        if (item && armedPageId.length > 0
                && item.navState === "l2"
                && glancePageId(fitnessHost.activeGlance) === armedPageId) {
            glanceRouteFailed = false
            return
        }
        openActiveGlance()
    }

    readonly property bool fitnessViewWanted: fitnessHost.ready
        && root.routeActive
        && !root.reloadBlocked
    onFitnessViewWantedChanged: syncFitnessView()

    function syncFitnessView() {
        if (!fitnessViewWanted) {
            fitnessView.active = false
            return
        }
        if (fitnessView.active)
            return
        armedPageId = glancePageId(fitnessHost.activeGlance)
        fitnessView.setSource(
            fitnessHost.qmlEntryUrl,
            armedPageId.length > 0
                ? { "initialPageId": armedPageId, "initialReturnToHost": true }
                : {})
        fitnessView.active = true
    }

    function updateRouteActivity() {
        if (routeActive) {
            fitnessHost.preload()
            if (fitnessView.status === Loader.Ready)
                fitnessHost.setViewActive(true)
            else
                fitnessHost.setViewActive(false)
            if (fitnessView.status === Loader.Ready)
                fitnessHost.markWorkoutsViewReady()
        } else {
            glanceRouteFailed = false
            fitnessHost.setViewActive(false)
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#050505"
    }

    Component.onCompleted: {
        console.warn(
            "[SHELL] Workouts page created at " + Date.now())
        syncFitnessView()
        updateRouteActivity()
    }
    onRouteActiveChanged: updateRouteActivity()
    Component.onDestruction: {
        fitnessHost.setViewActive(false)
    }

    Timer {
        id: reloadTimer
        interval: 0
        repeat: false
        onTriggered: root.reloadBlocked = false
    }

    function retryFitnessView() {
        root.reloadBlocked = true
        fitnessHost.preload()
        reloadTimer.restart()
    }

    Loader {
        id: fitnessView
        anchors.fill: parent
        asynchronous: true
        active: false
        onStatusChanged: {
            if (status === Loader.Ready) {
                if (root.routeActive) {
                    fitnessHost.setViewActive(true)
                    root.landOnActiveGlance()
                    if (!root.glanceRouteFailed) {
                        fitnessHost.markWorkoutsViewReady()
                        console.warn("[SHELL] Fitness view ready at " + Date.now())
                    }
                }
            }
        }
        visible: !root.glanceRouteFailed
    }

    Connections {
        target: fitnessView.item
        ignoreUnknownSignals: true
        function onGlanceBackRequested() {
            root.backRequested()
        }
    }

    Connections {
        target: fitnessHost
        function onActiveGlanceChanged() {
            root.openActiveGlance()
        }
    }

    Icon {
        id: loadingIndicator
        anchors.centerIn: parent
        width: Dims.l(9)
        height: width
        name: "ios-sync"
        color: Theme.textSecondary
        visible: !fitnessHost.ready

        NumberAnimation on rotation {
            from: 0
            to: 360
            duration: 900
            loops: Animation.Infinite
            running: loadingIndicator.visible
        }
    }

    AdaptiveLabel {
        anchors {
            left: parent.left
            right: parent.right
            top: parent.verticalCenter
            margins: Dims.w(8)
            topMargin: Dims.h(8)
        }
        visible: fitnessHost.error.length > 0
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: fitnessHost.error
        color: Theme.textSecondary
        font.pixelSize: UiScale.textPx(Dims.l(4.2))
    }

    Rectangle {
        visible: fitnessView.status === Loader.Error || root.glanceRouteFailed
        anchors.centerIn: parent
        width: parent.width * 0.84
        height: fitnessErrorColumn.implicitHeight + Dims.h(8)
        radius: Dims.l(4)
        color: "#E0181818"
        border.color: "#66FFFFFF"
        z: 8

        Column {
            id: fitnessErrorColumn
            anchors.centerIn: parent
            width: parent.width - Dims.w(8)
            spacing: Dims.h(3)

            AdaptiveLabel {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: root.glanceRouteFailed
                    ? qsTr("Fitness detail unavailable") : qsTr("Workout view unavailable")
                color: Theme.textPrimary
                font.pixelSize: UiScale.textPx(Dims.l(5.5))
                font.family: Theme.fontFamily
            }

            AdaptiveActionButton {
                width: parent.width
                height: Math.max(UiScale.controlPx(44), implicitHeight)
                text: root.glanceRouteFailed ? qsTr("Back") : qsTr("Retry")
                icon: root.glanceRouteFailed ? "ios-arrow-back" : "ios-refresh"
                onClicked: root.glanceRouteFailed
                    ? root.backRequested() : root.retryFitnessView()
            }
        }
    }
}
