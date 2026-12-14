/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailHypnogram.qml: body kind "hypnogram"
 *   { rows, segments: [{from, to, color, row}],
 *     legend: [{label, color}], labels: [{at, text}] }
 * The phases of a night against the clock: a legend of the phase colours,
 * then one row per phase (row 0 on top) in which a block marks when that
 * phase lasted (`from`/`to` are 0..1 of the night), then the clock labels
 * (`at` is 0..1). Rectangles and labels only, drawn once.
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

    readonly property var segments: spec.segments || []
    readonly property var legend: spec.legend || []
    readonly property var clockLabels: spec.labels || []
    readonly property int rowCount: Math.max(1, spec.rows || 1)
    readonly property real legendBlock:
        legend.length > 0 ? legendRow.height + GlanceStyle.detailGap : 0
    readonly property real labelBlock:
        clockLabels.length > 0 ? GlanceStyle.detailSmallSize
                                 + GlanceStyle.detailGap : 0
    readonly property real rowHeight: Math.min(
        GlanceStyle.hypnogramRowMax,
        Math.max(0, height - legendBlock - labelBlock) / rowCount)
    readonly property real plotHeight: rowHeight * rowCount

    implicitHeight: legendBlock + labelBlock
                    + rowCount * GlanceStyle.hypnogramRowMin

    Flow {
        id: legendRow
        objectName: "detailHypnogramLegend"
        visible: root.legend.length > 0
        width: parent.width
        spacing: GlanceStyle.iconMargin

        Repeater {
            model: root.legend

            Row {
                spacing: GlanceStyle.lineSpacing

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: GlanceStyle.dotSize
                    height: width
                    radius: width / 2
                    color: GlanceStyle.resolve(modelData.color)
                }

                Label {
                    text: modelData.label || ""
                    font: GlanceStyle.detailRowFont
                    color: GlanceStyle.textPrimary
                }
            }
        }
    }

    Item {
        id: plot
        objectName: "detailHypnogramPlot"
        y: root.legendBlock
        width: parent.width
        height: root.plotHeight

        Repeater {
            model: root.segments

            Rectangle {
                objectName: "detailHypnogramBlock"
                x: Math.round(modelData.from * plot.width)
                y: modelData.row * root.rowHeight + GlanceStyle.separatorHeight
                width: Math.max(
                    GlanceStyle.chartBarMin,
                    Math.round(modelData.to * plot.width) - x)
                height: Math.max(
                    GlanceStyle.chartBarMin,
                    root.rowHeight - 2 * GlanceStyle.separatorHeight)
                radius: Math.min(height, GlanceStyle.chartBarGap)
                color: GlanceStyle.resolve(modelData.color)
            }
        }
    }

    Repeater {
        model: root.clockLabels

        Label {
            objectName: "detailHypnogramLabel"
            text: modelData.text || ""
            font: GlanceStyle.detailRowFont
            color: GlanceStyle.textSecondary
            x: Math.max(0, Math.min(
                   root.width - implicitWidth,
                   modelData.at * root.width - implicitWidth / 2))
            y: root.legendBlock + root.plotHeight + GlanceStyle.detailGap
        }
    }
}
