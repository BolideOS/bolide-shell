import QtQuick 2.9
import Nemo.Configuration 1.0
import "SwipePages.js" as SwipePages

// Keeps the pages left and right of the watchface where the wearer put them.
Item {
    id: root

    property QtObject panelsGrid
    property Component events
    property Component notifications
    property Component workout

    property QtObject notificationsPanel: null
    property int notificationsColumn: -1
    readonly property bool notificationsWaiting:
        notificationsPanel !== null && !notificationsPanel.modelEmpty
    readonly property bool waitingLeft:
        notificationsWaiting && notificationsColumn < 0
    readonly property bool waitingRight:
        notificationsWaiting && notificationsColumn > 0

    property var placed: null

    ConfigurationValue {
        id: setting
        key: SwipePages.key
        defaultValue: SwipePages.defaultText
        onValueChanged: if (root.placed) root.arrange()
    }

    function arrange() {
        var columns = SwipePages.columns(setting.value)
        if (JSON.stringify(columns) === JSON.stringify(placed))
            return

        if (placed) {
            panelsGrid.moveTo(0, 0)
            if (notificationsPanel)
                notificationsPanel.clear()
            notificationsPanel = null
            for (var old in placed)
                panelsGrid.removePanel(placed[old], 0)
        }

        placed = columns
        if (columns.notifications !== undefined)
            notificationsColumn = columns.notifications
        for (var page in columns) {
            var panel = panelsGrid.addPanel(
                columns[page], 0, root[page],
                page === "notifications"
                    ? { "firstColumn": columns[page] } : {})
            if (page === "notifications")
                notificationsPanel = panel
        }
        panelsGrid.changeAllowedDirections()
        panelsGrid.hideOffscreen()
    }
}
