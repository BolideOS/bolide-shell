/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailRows.qml: body kind "rows"
 *   { items: [{icon, label, sub, value, color, bar, action}] }
 * One row per item, the height shared out evenly: optional icon, label with
 * a small second line, the value on the right and an optional GlanceBar
 * gauge underneath (the air-quality page, the 4-day forecast, the weekly
 * lists). Builders keep to the few rows that fit one screen. A row with an
 * `action` is a tap target over its whole width and height, with a chevron
 * and a pressed state; a swipe still scrolls the pager.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.bolide.glances 1.0
import "../"

Item {
    id: root
    property var spec: ({})
    property color accent: GlanceStyle.textPrimary
    signal actionTriggered(string action)

    readonly property real chevronRoom:
        GlanceStyle.iconSize + GlanceStyle.iconMargin
    readonly property var allItems: spec.items || []
    readonly property real lineHeight: measure.implicitHeight
    // The least a row needs is its one line. With room for it, the gauge or
    // the sub line goes under it; a very large text size leaves no room, and
    // then the rows show their label and value only.
    readonly property real rowNeed: lineHeight * 2 + GlanceStyle.lineSpacing
    readonly property bool roomForSecondLine:
        height >= allItems.length * rowNeed

    // A label that does not fit beside its value wraps to a second line.
    function labelLines(item) {
        var room = width - (item.icon ? GlanceStyle.iconSize
                                        + GlanceStyle.iconMargin : 0)
                   - (item.action ? chevronRoom : 0)
                   - bold.advanceWidth(item.value || "--")
                   - GlanceStyle.itemSpacing
        return plain.advanceWidth(item.label || "") + 2 <= room ? 1 : 2
    }
    function underNeed(item) {
        if (!roomForSecondLine)
            return 0
        return item.bar ? GlanceStyle.barBlock + GlanceStyle.lineSpacing
                        : (item.sub ? lineHeight : 0)
    }
    function need(item, wrap) {
        return (wrap ? labelLines(item) : 1) * lineHeight + underNeed(item)
    }
    // How many rows fit when each gets the room of the tallest.
    function fitCount(wrap) {
        var best = 1
        var tallest = 0
        for (var i = 0; i < allItems.length; i++) {
            tallest = Math.max(tallest, need(allItems[i], wrap))
            if ((i + 1) * tallest <= height)
                best = i + 1
        }
        return Math.min(best, allItems.length)
    }
    // A long label wraps to a second line while that keeps every row; when
    // the wrapped rows would push one out, the labels stay on one line and
    // end in an ellipsis instead, so no row is lost to a long label. Only
    // when even that is too much are the later rows left out.
    readonly property bool wrapLabels: fitCount(true) >= fitCount(false)
    readonly property int shown: fitCount(wrapLabels)
    readonly property var items: allItems.slice(0, shown)
    readonly property real tallestNeed: {
        var tallest = 0
        for (var i = 0; i < items.length; i++)
            tallest = Math.max(tallest, need(items[i], wrapLabels))
        return tallest
    }
    readonly property real rowHeight: Math.max(tallestNeed, Math.min(
        height / Math.max(1, items.length), GlanceStyle.detailRowMax))
    implicitHeight: allItems.length * lineHeight

    FontMetrics { id: bold; font: GlanceStyle.detailRowBoldFont }
    FontMetrics { id: plain; font: GlanceStyle.detailRowFont }

    Label {
        id: measure
        visible: false
        text: "Ag"
        font: GlanceStyle.detailRowFont
    }

    Column {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width

        Repeater {
            model: root.items

            Item {
                id: row
                objectName: "detailRow"
                width: parent.width
                height: root.rowHeight
                // What sits under the label line, so a long label wraps to
                // a second line only when the row still has the room.
                readonly property real underHeight: root.underNeed(modelData)
                readonly property bool tappable: !!modelData.action

                Rectangle {
                    visible: tapArea.pressed
                    anchors.fill: tapArea
                    color: GlanceStyle.pressed
                }

                DetailTapArea {
                    id: tapArea
                    objectName: "detailRowAction"
                    anchors.fill: parent
                    // Out to the screen edges, past the page's side insets.
                    anchors.leftMargin: -GlanceStyle.detailSideInset
                    anchors.rightMargin: -GlanceStyle.detailSideInset
                    enabled: row.tappable
                    onTapped: root.actionTriggered(String(modelData.action))
                }

                Icon {
                    visible: row.tappable
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: GlanceStyle.iconSize
                    height: GlanceStyle.iconSize
                    name: "ios-arrow-forward"
                    color: GlanceStyle.textSecondary
                }

                Icon {
                    id: rowIcon
                    visible: !!modelData.icon
                    anchors.left: parent.left
                    anchors.verticalCenter: valueLine.verticalCenter
                    width: GlanceStyle.iconSize
                    height: GlanceStyle.iconSize
                    name: modelData.icon || ""
                    color: GlanceStyle.resolve(modelData.color)
                }

                Item {
                    id: valueLine
                    anchors.left: rowIcon.visible ? rowIcon.right : parent.left
                    anchors.leftMargin: rowIcon.visible
                                        ? GlanceStyle.iconMargin : 0
                    anchors.right: parent.right
                    anchors.rightMargin: row.tappable ? root.chevronRoom : 0
                    y: modelData.bar && root.roomForSecondLine
                       ? (parent.height - height - GlanceStyle.barBlock) / 2
                       : (parent.height - height) / 2
                    height: Math.max(rowLabel.height, rowValue.height)

                    Label {
                        id: rowLabel
                        objectName: "detailRowLabel"
                        anchors.left: parent.left
                        anchors.right: rowValue.left
                        anchors.rightMargin: GlanceStyle.itemSpacing
                        text: modelData.label || ""
                        font: GlanceStyle.detailRowFont
                        color: GlanceStyle.textPrimary
                        wrapMode: Text.WordWrap
                        maximumLineCount:
                            root.wrapLabels
                            && row.height >= 2 * root.lineHeight
                                             + row.underHeight ? 2 : 1
                        elide: Text.ElideRight
                    }

                    // The label keeps the room its text needs, up to under
                    // half the line; a value that is wider than the rest
                    // shrinks to fit, and ends in an ellipsis only after that.
                    Label {
                        id: rowValue
                        anchors.right: parent.right
                        width: Math.min(
                            bold.advanceWidth(text) + 2,
                            Math.max(0, valueLine.width
                                        - GlanceStyle.itemSpacing
                                        - Math.min(plain.advanceWidth(
                                                       modelData.label || "")
                                                   + 2,
                                                   valueLine.width * 0.45)))
                        height: root.lineHeight
                        horizontalAlignment: Text.AlignRight
                        verticalAlignment: Text.AlignVCenter
                        text: modelData.value || "--"
                        font: GlanceStyle.detailRowBoldFont
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: Math.round(
                            GlanceStyle.detailRowSize * 0.65)
                        elide: Text.ElideRight
                        color: GlanceStyle.textPrimary
                    }
                }

                Label {
                    visible: root.roomForSecondLine && !!modelData.sub
                             && !modelData.bar
                    anchors.left: valueLine.left
                    anchors.right: valueLine.right
                    anchors.top: valueLine.bottom
                    text: modelData.sub || ""
                    font: GlanceStyle.detailRowFont
                    color: GlanceStyle.textSecondary
                    elide: Text.ElideRight
                }

                GlanceBar {
                    visible: root.roomForSecondLine && !!modelData.bar
                    anchors.left: valueLine.left
                    anchors.right: valueLine.right
                    anchors.top: valueLine.bottom
                    anchors.topMargin: GlanceStyle.lineSpacing
                    spec: modelData.bar || null
                }
            }
        }
    }
}
