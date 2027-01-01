import QtQuick 2.9
import org.bolide.theme 1.0
import org.bolide.shellui 1.0

// A list of settings pages: the first page of Settings and each group on it.
// `entries` holds {title, iconName, pageKey} and maybe subtitle, a function
// that returns the small text below the title. One MouseArea handles taps,
// drags and the sideways swipe back, so a swipe never opens a row.
SnapListView {
    id: menu

    property var entries: []

    signal pageRequested(string key)
    signal backRequested()

    model: entries

    delegate: CompactListItem {
        title: modelData.title
        iconName: modelData.iconName
        subtitle: {
            var entry = menu.entries[index]
            return entry && entry.subtitle ? entry.subtitle() : ""
        }
        highlight: ListView.isCurrentItem
        onClicked: {
            menu.currentIndex = index
            menu.pageRequested(modelData.pageKey)
        }
    }

    MouseArea {
        anchors.fill: parent
        z: 100
        preventStealing: true

        property real pressX: 0
        property real pressY: 0
        property real pressContentY: 0
        property int pressIndex: 0
        property bool moved: false
        property bool sideways: false

        onPressed: {
            pressX = mouse.x
            pressY = mouse.y
            pressContentY = menu.contentY
            pressIndex = menu.currentIndex
            moved = false
            sideways = false
        }
        onPositionChanged: {
            var delta = mouse.y - pressY
            var across = Math.abs(mouse.x - pressX)
            if (!moved && across > 8 && across > Math.abs(delta))
                sideways = true
            if (sideways)
                return
            if (Math.abs(delta) > 8)
                moved = true
            if (moved)
                menu.contentY = pressContentY - delta
        }
        onReleased: {
            if (sideways) {
                if (mouse.x - pressX >= width * 0.15)
                    menu.backRequested()
                return
            }
            if (!moved) {
                var row = menu.indexAt(menu.width / 2,
                                       menu.contentY + mouse.y)
                if (row < 0)
                    row = menu.currentIndex
                var target = Math.max(0, Math.min(menu.count - 1, row))
                menu.currentIndex = target
                menu.positionViewAtIndex(target, ListView.Center)
                var page = menu.entries[target]
                if (page)
                    menu.pageRequested(page.pageKey)
                return
            }

            var next = menu.indexAt(menu.width / 2,
                                    menu.contentY + menu.height / 2)
            if (next < 0) {
                var delta = mouse.y - pressY
                var step = Math.max(
                    1, Math.round(Math.abs(delta) / menu.itemHeight))
                next = delta < 0 ? pressIndex + step : pressIndex - step
            }
            next = Math.max(0, Math.min(menu.count - 1, next))
            menu.currentIndex = next
            menu.positionViewAtIndex(next, ListView.Center)
        }
        onCanceled: moved = true
    }
}
