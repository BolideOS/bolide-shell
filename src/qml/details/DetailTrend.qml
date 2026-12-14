/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailTrend.qml: body kind "trend"
 *   { points: [number|null], labels: [string], values: [string], color,
 *     min, max, showValues, dots }
 * A small line chart (the weekly trend under a prediction, ref8). A null
 * point is skipped, and the line is only drawn between neighbouring points
 * that both exist. A label or value that would touch the one before it is
 * left out. Rectangles only: dots and rotated line segments.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.bolide.glances 1.0
import "DetailLayout.js" as Layout

Item {
    id: root
    property var spec: ({})
    property color accent: GlanceStyle.textPrimary

    readonly property var points: spec.points || []
    readonly property var labels: spec.labels || []
    readonly property var values: spec.values || []
    readonly property color lineColor:
        spec.color ? GlanceStyle.resolve(spec.color) : accent
    readonly property real slot: width / Math.max(1, points.length)
    readonly property real valueBlock:
        spec.showValues ? GlanceStyle.detailLine + GlanceStyle.detailGap : 0
    readonly property real labelBlock:
        GlanceStyle.detailLine + GlanceStyle.detailGap
    readonly property real plotTop: valueBlock + GlanceStyle.trendDot
    readonly property real plotHeight:
        Math.max(1, height - labelBlock - plotTop - GlanceStyle.trendDot)
    implicitHeight: plotTop + GlanceStyle.trendDot + labelBlock
                    + GlanceStyle.chartMinHeight
    readonly property real low: {
        if (spec.min !== undefined)
            return spec.min
        var best = null
        for (var i = 0; i < points.length; i++)
            if (points[i] !== null && points[i] !== undefined
                    && (best === null || points[i] < best))
                best = points[i]
        return best === null ? 0 : best
    }
    readonly property real high: {
        if (spec.max !== undefined)
            return spec.max
        var best = null
        for (var i = 0; i < points.length; i++)
            if (points[i] !== null && points[i] !== undefined
                    && (best === null || points[i] > best))
                best = points[i]
        return best === null ? low + 1 : Math.max(best, low + 1e-6)
    }

    FontMetrics { id: metrics; font: GlanceStyle.detailRowFont }
    readonly property var centres: {
        var out = []
        for (var i = 0; i < points.length; i++)
            out.push(px(i))
        return out
    }
    function column(list) {
        var out = []
        for (var i = 0; i < points.length; i++)
            out.push(list[i] || "")
        return out
    }
    readonly property var labelShown: Layout.fitting(
        column(labels), centres, metrics, GlanceStyle.detailGap)
    readonly property var valueShown: spec.showValues
        ? Layout.fitting(column(values), centres, metrics,
                         GlanceStyle.detailGap)
        : []

    function has(i) {
        return i >= 0 && i < points.length
               && points[i] !== null && points[i] !== undefined
    }
    function px(i) { return (i + 0.5) * slot }
    function py(i) {
        return plotTop + (1 - (points[i] - low) / (high - low)) * plotHeight
    }

    Repeater {
        model: Math.max(0, root.points.length - 1)

        Rectangle {
            objectName: "detailTrendLine"
            readonly property bool drawn: root.has(index) && root.has(index + 1)
            readonly property real dx: root.px(index + 1) - root.px(index)
            readonly property real dy:
                drawn ? root.py(index + 1) - root.py(index) : 0
            visible: drawn
            x: root.px(index)
            y: drawn ? root.py(index) - GlanceStyle.trendLine / 2 : 0
            width: Math.sqrt(dx * dx + dy * dy)
            height: GlanceStyle.trendLine
            transformOrigin: Item.Left
            rotation: Math.atan2(dy, dx) * 180 / Math.PI
            color: root.lineColor
        }
    }

    Repeater {
        model: root.points.length

        Item {
            objectName: "detailTrendPoint"
            x: root.px(index)
            width: 0
            height: root.height

            Rectangle {
                // `dots: false` draws a dense line without its dots; a point
                // with no neighbour has no line, so it keeps its dot.
                visible: root.has(index) && (root.spec.dots !== false
                                             || !(root.has(index - 1)
                                                  || root.has(index + 1)))
                width: GlanceStyle.trendDot * 2
                height: width
                radius: width / 2
                x: -width / 2
                y: root.has(index) ? root.py(index) - height / 2 : 0
                color: root.lineColor
            }

            Label {
                visible: root.spec.showValues && root.has(index)
                         && !!root.valueShown[index]
                anchors.horizontalCenter: parent.horizontalCenter
                y: 0
                text: root.values[index] || ""
                font: GlanceStyle.detailRowFont
                color: GlanceStyle.textPrimary
            }

            Label {
                visible: !!root.labelShown[index]
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.height - height
                text: root.labels[index] || ""
                font: GlanceStyle.detailRowFont
                color: GlanceStyle.textSecondary
            }
        }
    }
}
