/*
 * ThemePage.qml — Theme selector for BolideOS Settings.
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0

Item {
    id: root

    SnapListView {
        id: themeList
        anchors.fill: parent
        model: Theme.themeNames

        delegate: CompactListItem {
            title: Theme.themeLabel(modelData)
            iconName: "ios-color-palette-outline"
            highlight: ListView.isCurrentItem
            onClicked: {
                themeList.currentIndex = index
                Theme.select(modelData)
            }
        }

        Component.onCompleted: {
            var idx = Theme.themeNames.indexOf(Theme.currentTheme)
            if (idx >= 0) {
                positionViewAtIndex(idx, ListView.Center)
                currentIndex = idx
            }
        }
    }
}
