import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import "../desktop.js" as Desktop

/*
 * Fitness's own page for starting a workout, shown beside the watchface. Its
 * buttons open the full Workouts view on the page they name; the page looks
 * them up on an object called `app`.
 */
Item {
    id: app
    objectName: "workoutSwipePanel"

    property string activeWorkoutType: ""

    function enterWorkoutStart(typeId) {
        open("workout-start:" + typeId)
    }

    function enterAllWorkouts() {
        open("workouts")
    }

    function open(pageId) {
        if (Desktop.showFitnessGlance)
            Desktop.showFitnessGlance({ "pageId": pageId })
    }

    // Fitness starts on first use. Starting it takes a moment, so it waits for
    // the swipe to finish.
    Timer {
        interval: 300
        running: app.visible && !fitnessHost.ready
        onTriggered: fitnessHost.preload()
    }

    Loader {
        id: page
        objectName: "workoutSwipeLoader"
        property var folderData: ({})
        anchors.fill: parent
        asynchronous: true
        active: fitnessHost.ready
        source: active
            ? String(fitnessHost.qmlEntryUrl)
                .replace(/[^\/]*$/, "WorkoutFolderPage.qml")
            : ""
        onStatusChanged: {
            if (status === Loader.Error)
                console.warn("[SHELL] Workout swipe page failed: " + source)
        }
    }

    Label {
        anchors.centerIn: parent
        width: parent.width * 0.8
        visible: page.status !== Loader.Ready
        text: page.status === Loader.Error || fitnessHost.error.length > 0
            //% "Workouts unavailable"
            ? qsTr("Workouts unavailable")
            //% "Workouts"
            : qsTr("Workouts")
        color: Theme.textSecondary
        font.pixelSize: UiScale.textPx(Dims.l(6))
        font.family: Theme.fontFamily
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }
}
