import QtQuick 2.9
import Nemo.DBus 2.0
import "../desktop.js" as Desktop
import "../GlanceCatalog.js" as GlanceCatalog
import "ButtonActions.js" as ButtonActions

// Opens what the wearer chose for a button. powerd has already lit the screen.
Item {
    id: root

    property bool homeActive: true
    // A ringing alarm keeps the screen until it is answered.
    property bool blocked: false
    property bool workoutsOpen: false
    property bool workoutRunning: false
    property string openAppFile: ""

    // Close the app or settings page in front of the watchface.
    signal leaveRequested()

    // A press that lit the screen always opens the page. With the page already
    // in view, the press goes back to the watchface.
    function press(action, woke) {
        if (blocked)
            return
        var wanted = ButtonActions.resolved(action)
        if (wanted === "workout") {
            if (workoutsOpen && (woke || workoutRunning))
                return
            var leave = workoutsOpen
            leaveRequested()
            if (leave)
                Desktop.openPanel(0, 0)
            else
                Desktop.showWorkouts()
            return
        }
        if (GlanceCatalog.isApp(wanted)) {
            var open = openAppFile !== ""
                && GlanceCatalog.appId(openAppFile) === wanted
            if (open && woke)
                return
            leaveRequested()
            if (open || Desktop.launchApp(wanted))
                return
            wanted = ButtonActions.defaultAction
        }
        var panel = Desktop.panelPosition(wanted)
        if (!panel)
            return
        var grid = Desktop.panelsGrid
        var showing = homeActive && !woke
            && grid.currentHorizontalPos === panel.column
            && grid.currentVerticalPos === panel.row
        leaveRequested()
        if (showing)
            Desktop.openPanel(0, 0)
        else
            Desktop.openPanel(panel.column, panel.row)
    }

    DBusInterface {
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: true

        function buttonPressed(code, action, woke) {
            root.press(action, woke)
        }
    }
}
