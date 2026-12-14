/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailStrip.qml: body kind "strip"
 *   { bar: {segments, marker, gaps}, legend: [{label, value, color}] }
 * One wide segmented bar (a fitness band scale, the sleep phases of a
 * night) with a legend of its colours underneath. The bar is a GlanceBar,
 * so a detail and its glance draw a scale the same way.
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

    readonly property var legend: spec.legend || []
    readonly property real legendRowHeight:
        GlanceStyle.detailLine + GlanceStyle.lineSpacing
    // The bar with the gap under it, and the fewest legend rows the page
    // may be cut down to (all of them unless the builder says otherwise).
    readonly property real barBlock:
        stripBar.implicitHeight + (legend.length > 0 ? GlanceStyle.detailGap
                                                     : 0)
    readonly property int minRows: Math.min(
        legend.length, spec.legendMinRows !== undefined
                       ? spec.legendMinRows : legend.length)
    // How many rows the room allows, and which: the window around the
    // focused row, or the first rows when no row is the one.
    readonly property int rows: Math.max(minRows, Math.min(
        legend.length, Math.floor((height - barBlock) / legendRowHeight)))
    readonly property int firstRow: {
        var focus = spec.legendFocus === undefined ? 0 : spec.legendFocus
        return Math.max(0, Math.min(legend.length - rows,
                                    focus - Math.floor((rows - 1) / 2)))
    }
    readonly property var shownLegend: legend.slice(firstRow, firstRow + rows)

    // What the page counts on: the bar and every legend row. It may take
    // as little as `minimumHeight`, and then shows fewer rows.
    implicitHeight: barBlock + legend.length * legendRowHeight
    readonly property real minimumHeight: barBlock + minRows * legendRowHeight

    Column {
        id: stripColumn
        // Centred when there is room, from the top when there is not.
        y: Math.max(0, (root.height - height) / 2)
        width: parent.width
        spacing: GlanceStyle.detailGap

        GlanceBar {
            id: stripBar
            objectName: "detailStripBar"
            width: parent.width
            spec: root.spec.bar || null
        }

        Column {
            width: parent.width

            Repeater {
                model: root.shownLegend

                Item {
                    objectName: "detailLegendRow"
                    width: parent.width
                    height: root.legendRowHeight

                    Rectangle {
                        id: swatch
                        anchors.verticalCenter: parent.verticalCenter
                        width: GlanceStyle.dotSize
                        height: width
                        radius: width / 2
                        color: GlanceStyle.resolve(modelData.color)
                    }

                    Label {
                        anchors.left: swatch.right
                        anchors.leftMargin: GlanceStyle.iconMargin
                        anchors.right: legendValue.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.label || ""
                        font: GlanceStyle.detailRowFont
                        color: GlanceStyle.textPrimary
                        elide: Text.ElideRight
                    }

                    Label {
                        id: legendValue
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.value || "--"
                        font: GlanceStyle.detailRowBoldFont
                        color: GlanceStyle.textPrimary
                    }
                }
            }
        }
    }
}
