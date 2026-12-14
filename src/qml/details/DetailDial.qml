/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailDial.qml: body kind "dial"
 *   { segments: [{from, to, color}], marker, centre: {value, label},
 *     legend: [{label, value, value2, color}], originDeg, ticks, fitLegend }
 * A 24-hour ring (the sun screen). `segments` colour fractions of the day;
 * midnight sits at the bottom (`originDeg` 180) so noon is at the top.
 * `marker` is the current time as a fraction, drawn as a dot on the ring.
 * `legend` lists the sunrise, sunset and twilight times under the ring, one
 * line each; a line with a `value2` holds two times side by side (rise and
 * set). With `fitLegend` the page counts on every line and the ring takes
 * what is left; at a very large text size the later lines are left out so the
 * ring keeps a usable size. The ring is drawn once from short rotated
 * Rectangles; it has no Canvas, no timer and no animation.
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
    readonly property int tickCount: spec.ticks > 0 ? spec.ticks : 96
    readonly property real originDeg:
        spec.originDeg !== undefined ? spec.originDeg : 180
    readonly property var legend: spec.legend || []
    readonly property real legendRow:
        legendMeasure.implicitHeight + GlanceStyle.lineSpacing
    readonly property int legendShown: Math.max(0, Math.min(
        legend.length,
        Math.floor((height - GlanceStyle.dialMinDiameter
                    - GlanceStyle.detailGap) / legendRow)))
    readonly property real diameter:
        Math.max(0, Math.min(width, height - legendShown * legendRow
                                    - GlanceStyle.detailGap))
    // What the page counts on: a comfortable ring and, with `fitLegend`,
    // every legend line. It may take as little as `minimumHeight`, and then
    // shows fewer lines and a smaller ring.
    implicitHeight: spec.fitLegend && legend.length > 0
        ? GlanceStyle.dialPreferredDiameter + GlanceStyle.detailGap
          + legend.length * legendRow
        : GlanceStyle.dialMinDiameter
    // The page keeps this body whole and drops its caption and footer
    // before it takes a legend line away.
    readonly property bool bodyFirst: !!spec.fitLegend && legend.length > 0
    readonly property real minimumHeight: GlanceStyle.dialMinDiameter
    // The centre text shrinks to `centreShrink` of its size to fit the ring,
    // and is left out, line by line, when even that is too wide.
    readonly property real centreShrink: 0.72
    // A legend label shrinks this far before it is cut short.
    readonly property real labelShrink: 0.7
    readonly property real centreWidth:
        diameter - 2 * GlanceStyle.ringThickness - GlanceStyle.detailGap
    readonly property bool centreValueFits: !!(spec.centre && spec.centre.value)
        && centreWidth >= centreShrink
            * centreValueMetrics.advanceWidth(spec.centre.value)
    readonly property bool centreLabelFits: !!(spec.centre && spec.centre.label)
        && centreWidth >= centreShrink
            * centreLabelMetrics.advanceWidth(spec.centre.label)
    // One width for every first time and one for every second, so the two
    // columns of a legend line up. The second column is narrower (clock
    // times only), which leaves the labels more room.
    readonly property real firstColumn: columnWidth("value")
    readonly property real secondColumn: columnWidth("value2")
    function columnWidth(key) {
        var widest = 0
        for (var i = 0; i < legend.length; i++) {
            if (legend[i].value2 === undefined)
                continue
            widest = Math.max(widest, centreValueMetrics.advanceWidth(
                String(legend[i][key] || "--")))
        }
        return Math.ceil(widest)
    }
    readonly property real marker:
        spec.marker !== undefined && spec.marker !== null ? spec.marker : -1

    FontMetrics { id: centreValueMetrics; font: GlanceStyle.detailRowBoldFont }
    FontMetrics { id: centreLabelMetrics; font: GlanceStyle.detailRowFont }

    Label {
        id: legendMeasure
        visible: false
        text: "Ag"
        font: GlanceStyle.detailRowFont
    }

    function colorAt(fraction) {
        for (var i = 0; i < segments.length; i++)
            if (fraction >= segments[i].from && fraction < segments[i].to)
                return GlanceStyle.resolve(segments[i].color)
        return GlanceStyle.track
    }

    Item {
        id: ring
        objectName: "detailDial"
        width: root.diameter
        height: root.diameter
        anchors.horizontalCenter: parent.horizontalCenter

        Repeater {
            model: root.tickCount

            Item {
                x: ring.width / 2
                y: ring.height / 2
                width: 0
                height: 0
                rotation: ((index + 0.5) / root.tickCount * 360
                           + root.originDeg) % 360

                Rectangle {
                    objectName: "detailDialTick"
                    x: -width / 2
                    y: -ring.height / 2
                    width: GlanceStyle.ringTick
                    height: GlanceStyle.ringThickness
                    color: root.colorAt((index + 0.5) / root.tickCount)
                }
            }
        }

        Item {
            visible: root.marker >= 0
            x: ring.width / 2
            y: ring.height / 2
            width: 0
            height: 0
            rotation: (root.marker * 360 + root.originDeg) % 360

            Rectangle {
                objectName: "detailDialMarker"
                width: GlanceStyle.ringThickness * 1.6
                height: width
                radius: width / 2
                x: -width / 2
                y: -ring.height / 2 + (GlanceStyle.ringThickness - height) / 2
                color: GlanceStyle.textPrimary
            }
        }

        Column {
            anchors.centerIn: parent
            visible: root.centreValueFits || root.centreLabelFits
            width: root.centreWidth

            Label {
                visible: root.centreValueFits
                width: parent.width
                text: root.spec.centre ? (root.spec.centre.value || "") : ""
                font: GlanceStyle.detailRowBoldFont
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: Math.floor(
                    GlanceStyle.detailRowSize * root.centreShrink)
                color: GlanceStyle.textPrimary
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }

            Label {
                visible: root.centreLabelFits
                width: parent.width
                text: root.spec.centre ? (root.spec.centre.label || "") : ""
                font: GlanceStyle.detailRowFont
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: Math.floor(
                    GlanceStyle.detailRowSize * root.centreShrink)
                color: GlanceStyle.textSecondary
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
        }
    }

    // Rows are placed by index, not by a Column (see DetailPage.qml).
    Item {
        objectName: "detailDialLegend"
        anchors.top: ring.bottom
        anchors.topMargin: GlanceStyle.detailGap
        width: parent.width
        height: root.legendShown * root.legendRow

        Repeater {
            model: root.legend.slice(0, root.legendShown)

            Item {
                readonly property bool paired: modelData.value2 !== undefined
                y: index * root.legendRow
                width: parent.width
                height: root.legendRow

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
                    anchors.right: parent.paired ? firstValue.left
                                                 : legendValue.left
                    anchors.rightMargin: GlanceStyle.itemSpacing
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.label || ""
                    font: GlanceStyle.detailRowFont
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: Math.floor(
                        GlanceStyle.detailRowSize * root.labelShrink)
                    color: GlanceStyle.textSecondary
                    elide: Text.ElideRight
                }

                Label {
                    id: firstValue
                    visible: parent.paired
                    anchors.right: legendValue.left
                    anchors.rightMargin: GlanceStyle.itemSpacing
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.firstColumn
                    text: modelData.value || "--"
                    font: GlanceStyle.detailRowBoldFont
                    color: GlanceStyle.textPrimary
                    horizontalAlignment: Text.AlignRight
                }

                // The only value of a one-value line, the second of a pair.
                Label {
                    id: legendValue
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.paired ? root.secondColumn : implicitWidth
                    text: (parent.paired ? modelData.value2 : modelData.value)
                          || "--"
                    font: GlanceStyle.detailRowBoldFont
                    color: GlanceStyle.textPrimary
                    horizontalAlignment: Text.AlignRight
                }
            }
        }
    }
}
