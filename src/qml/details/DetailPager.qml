/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailPager.qml: the one multi-page detail screen every glance detail uses
 * (see GLANCE_DETAILS.md). It shows the `pages` of a detail model, one per
 * screen, snapped, with page dots. Pages move vertically by default; a
 * horizontal pager (the VO2 predictions) pages left/right. Swiping right
 * from the screen edge goes back, as for every other detail (that gesture
 * belongs to the settings layer, not to this item).
 *
 * Day mode (`showArrows`) is for date-paged details such as the sun screen:
 * every page is one day, the dots give way to a previous / next arrow pair
 * with big hit boxes, and the Up/Down keys step through the days like a
 * swipe does.
 *
 * Pages are created lazily as they scroll into view; nothing here runs a
 * timer or an animation. Every size and colour comes from GlanceStyle.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.bolide.glances 1.0

Item {
    id: root
    objectName: "detailPager"

    // [{id, accent, caption, header, body, footer}], see DetailPage.qml.
    property var pages: []
    // For long date-paged details the pages are built one at a time, when
    // they are first shown: pageAt(index) returns the page model and
    // pageCount says how many there are. Bump `revision` to rebuild them.
    property var pageAt: null
    property int pageCount: 0
    property int revision: 0
    property bool horizontal: false
    property bool showArrows: false
    // The page shown first.
    property int initialIndex: 0

    readonly property int count:
        pageAt ? pageCount : (pages ? pages.length : 0)
    readonly property int currentIndex: view.currentIndex
    readonly property bool canGoBackward: currentIndex > 0
    readonly property bool canGoForward: currentIndex < count - 1
    readonly property bool dotsVisible:
        !showArrows && count > 1 && count <= GlanceStyle.maxDots

    signal pageChanged(int index)
    // A horizontal detail dragged right past its first page: go back, like
    // the edge swipe does.
    signal backRequested()
    // A tap on a page that has an `action` (DetailModel.withAction).
    signal actionRequested(string action)

    // True once the first page has been put at `initialIndex`.
    property bool positioned: false
    // The index the first page was put at: while the view is still there, a
    // later change of `initialIndex` (a controller's bindings settle one at
    // a time) moves it, but never a page the user has moved to.
    property int placedIndex: -1
    // Pages are only made once the pager has a size: with none, every
    // delegate would be zero high and all of them would be built at once.
    readonly property bool sized: width > 0 && height > 0

    function specFor(index) {
        var unused = revision
        if (index < 0 || index >= count)
            return ({})
        return pageAt ? pageAt(index) : pages[index]
    }
    function goTo(index) {
        if (view.count === 0)
            return
        view.currentIndex = Math.max(0, Math.min(view.count - 1, index))
        view.positionViewAtIndex(view.currentIndex, ListView.Beginning)
    }
    onInitialIndexChanged: {
        if (positioned && view.currentIndex === placedIndex) {
            placedIndex = initialIndex
            goTo(initialIndex)
        }
    }
    function forward() { goTo(currentIndex + 1) }
    function backward() { goTo(currentIndex - 1) }

    focus: true
    Keys.onUpPressed: if (!horizontal) backward()
    Keys.onDownPressed: if (!horizontal) forward()
    Keys.onPressed: {
        if (event.key === Qt.Key_PageUp
                || (horizontal && event.key === Qt.Key_Left)) {
            backward()
            event.accepted = true
        } else if (event.key === Qt.Key_PageDown
                   || (horizontal && event.key === Qt.Key_Right)) {
            forward()
            event.accepted = true
        }
    }

    ListView {
        id: view
        objectName: "detailPagerView"
        anchors.fill: parent
        orientation: root.horizontal ? ListView.Horizontal : ListView.Vertical
        snapMode: ListView.SnapOneItem
        highlightRangeMode: ListView.StrictlyEnforceRange
        boundsBehavior: root.horizontal ? Flickable.DragOverBounds
                                        : Flickable.StopAtBounds
        flickDeceleration: 4000
        clip: true
        cacheBuffer: 0
        onCurrentIndexChanged: root.pageChanged(currentIndex)
        onDragEnded: {
            if (root.horizontal && currentIndex === 0
                    && horizontalOvershoot < -GlanceStyle.backOvershoot)
                root.backRequested()
        }

        // The view only settles on its current index once the model change
        // is complete, so the first page is placed from here, not from
        // onCountChanged (which fires in the middle of it).
        model: root.sized ? root.count : 0
        onModelChanged: {
            if (root.count === 0 || !root.sized) {
                root.positioned = false
            } else if (!root.positioned) {
                root.positioned = true
                root.placedIndex = root.initialIndex
                root.goTo(root.initialIndex)
            }
        }
        onCountChanged: {
            if (root.positioned && count > 0 && currentIndex >= count)
                root.goTo(count - 1)
        }
        delegate: DetailPage {
            width: view.width
            height: view.height
            topReserve: root.showArrows ? GlanceStyle.arrowTopReserve : 0
            bottomReserve: root.showArrows ? GlanceStyle.arrowBottomReserve : 0
            spec: root.specFor(index)
            onActionTriggered: root.actionRequested(action)
        }
    }

    // Page dots: right edge for a vertical pager, bottom for a horizontal one.
    // Every dot owns an equal slot, so the active (larger) one never shifts
    // its neighbours.
    Item {
        id: dots
        objectName: "detailDots"
        visible: root.dotsVisible
        readonly property real slot:
            GlanceStyle.dotSize * GlanceStyle.dotActiveScale
            + GlanceStyle.dotGap
        readonly property real extent: root.count * slot
        width: root.horizontal ? extent : slot
        height: root.horizontal ? slot : extent
        x: root.horizontal
           ? (root.width - width) / 2
           : root.width - width - GlanceStyle.dotGap
        y: root.horizontal
           ? root.height - height - GlanceStyle.detailBottomInset / 2
           : (root.height - height) / 2

        Repeater {
            model: root.dotsVisible ? root.count : 0

            Rectangle {
                readonly property bool active: index === root.currentIndex
                readonly property real size: GlanceStyle.dotSize
                    * (active ? GlanceStyle.dotActiveScale : 1)
                objectName: "detailDot"
                width: size
                height: size
                radius: size / 2
                x: root.horizontal
                   ? index * dots.slot + (dots.slot - size) / 2
                   : (dots.width - size) / 2
                y: root.horizontal
                   ? (dots.height - size) / 2
                   : index * dots.slot + (dots.slot - size) / 2
                color: active
                       ? GlanceStyle.textPrimary : GlanceStyle.track
            }
        }
    }

    DetailArrow {
        objectName: "detailPreviousArrow"
        visible: root.showArrows && root.canGoBackward
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        pointsUp: true
        onTriggered: root.backward()
    }

    DetailArrow {
        objectName: "detailNextArrow"
        visible: root.showArrows && root.canGoForward
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        pointsUp: false
        onTriggered: root.forward()
    }
}
