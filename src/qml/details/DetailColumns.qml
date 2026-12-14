/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailColumns.qml: body kind "columns"
 *   { items: [{top, icon, value, bottom, color}] }
 * Equal-width columns, e.g. the hourly weather: hour, condition icon,
 * temperature, wind. A column with no value yet shows a dash, so a missing
 * hour never shifts the others. When the text size is so large that a
 * column's text would be cut off, the later columns are left out instead
 * (the first ones are the soonest).
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.bolide.glances 1.0

Item {
    id: root
    property var spec: ({})
    property color accent: GlanceStyle.textPrimary

    readonly property var allItems: spec.items || []
    readonly property real needWidth: {
        var need = 0
        for (var i = 0; i < allItems.length; i++) {
            var it = allItems[i]
            need = Math.max(need,
                            bold.advanceWidth(it.value || "--"),
                            plain.advanceWidth(it.top || ""),
                            plain.advanceWidth(it.bottom || ""))
        }
        return Math.ceil(need + GlanceStyle.itemSpacing)
    }
    readonly property var items: allItems.slice(
        0, Math.max(1, Math.min(allItems.length,
                                Math.floor(width / Math.max(1, needWidth)))))
    readonly property real columnWidth:
        width / Math.max(1, items.length)

    FontMetrics { id: bold; font: GlanceStyle.detailRowBoldFont }
    FontMetrics { id: plain; font: GlanceStyle.detailRowFont }
    implicitHeight: columnsRow.implicitHeight

    Row {
        id: columnsRow
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width

        Repeater {
            model: root.items

            Column {
                objectName: "detailColumn"
                width: root.columnWidth
                spacing: GlanceStyle.detailGap

                Label {
                    width: parent.width
                    text: modelData.top || ""
                    font: GlanceStyle.detailRowFont
                    color: GlanceStyle.textSecondary
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }

                Item {
                    width: parent.width
                    height: GlanceStyle.detailIconSize

                    Icon {
                        anchors.centerIn: parent
                        visible: !!modelData.icon
                        width: GlanceStyle.detailIconSize
                        height: GlanceStyle.detailIconSize
                        name: modelData.icon || ""
                        color: GlanceStyle.resolve(modelData.color)
                    }
                }

                Label {
                    width: parent.width
                    text: modelData.value || "--"
                    font: GlanceStyle.detailRowBoldFont
                    color: GlanceStyle.textPrimary
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }

                Label {
                    visible: !!modelData.bottom
                    width: parent.width
                    text: modelData.bottom || ""
                    font: GlanceStyle.detailRowFont
                    color: GlanceStyle.textSecondary
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }
            }
        }
    }
}
