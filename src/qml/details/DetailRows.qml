/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailRows.qml: body kind "rows"
 *   { items: [{icon, label, sub, value, color, bar}] }
 * One row per item, the height shared out evenly: optional icon, label with
 * a small second line, the value on the right and an optional GlanceBar
 * gauge underneath (the air-quality page, the 4-day forecast, the weekly
 * lists). Builders keep to the few rows that fit one screen.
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

    readonly property var items: spec.items || []
    readonly property real rowHeight: Math.min(
        height / Math.max(1, items.length), GlanceStyle.detailRowMax)
    // The least a row needs is its one line. With room for it, the gauge or
    // the sub line goes under it; a very large text size leaves no room, and
    // then the rows show their label and value only.
    readonly property real rowNeed:
        measure.implicitHeight * 2 + GlanceStyle.lineSpacing
    readonly property bool roomForSecondLine:
        height >= items.length * rowNeed
    implicitHeight: items.length * measure.implicitHeight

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
                objectName: "detailRow"
                width: parent.width
                height: root.rowHeight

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
                    y: modelData.bar && root.roomForSecondLine
                       ? (parent.height - height - GlanceStyle.barBlock) / 2
                       : (parent.height - height) / 2
                    height: Math.max(rowLabel.height, rowValue.height)

                    Label {
                        id: rowLabel
                        anchors.left: parent.left
                        anchors.right: rowValue.left
                        anchors.rightMargin: GlanceStyle.itemSpacing
                        text: modelData.label || ""
                        font: GlanceStyle.detailRowFont
                        color: GlanceStyle.textPrimary
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Label {
                        id: rowValue
                        anchors.right: parent.right
                        text: modelData.value || "--"
                        font: GlanceStyle.detailRowBoldFont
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
