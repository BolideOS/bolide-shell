/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailDial.qml: body kind "dial"
 *   { segments: [{from, to, color}], marker, centre: {value, label},
 *     legend: [{label, value, color}], originDeg, ticks }
 * A 24-hour ring (the sun screen). `segments` colour fractions of the day;
 * midnight sits at the bottom (`originDeg` 180) so noon is at the top.
 * `marker` is the current time as a fraction, drawn as a dot on the ring.
 * `legend` lists the sunrise, sunset and twilight times, one per line under
 * the ring; at a very large text size the later lines are left out so the
 * ring keeps a usable size. The ring is drawn once from short rotated Rectangles; it
 * has no Canvas, no timer and no animation.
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
    implicitHeight: GlanceStyle.dialMinDiameter
    // The centre text is left out when the ring is too small to hold it.
    readonly property real centreWidth:
        diameter - 2 * GlanceStyle.ringThickness - 2 * GlanceStyle.detailGap
    readonly property bool centreFits: spec.centre
        && centreWidth >= Math.max(
            centreValueMetrics.advanceWidth(spec.centre.value || ""),
            centreLabelMetrics.advanceWidth(spec.centre.label || ""))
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
            visible: root.centreFits
            width: root.centreWidth

            Label {
                visible: !!(root.spec.centre && root.spec.centre.value)
                width: parent.width
                text: root.spec.centre ? (root.spec.centre.value || "") : ""
                font: GlanceStyle.detailRowBoldFont
                color: GlanceStyle.textPrimary
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }

            Label {
                visible: !!(root.spec.centre && root.spec.centre.label)
                width: parent.width
                text: root.spec.centre ? (root.spec.centre.label || "") : ""
                font: GlanceStyle.detailRowFont
                color: GlanceStyle.textSecondary
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
        }
    }

    Column {
        objectName: "detailDialLegend"
        anchors.top: ring.bottom
        anchors.topMargin: GlanceStyle.detailGap
        width: parent.width

        Repeater {
            model: root.legend.slice(0, root.legendShown)

            Item {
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
                    anchors.right: legendValue.left
                    anchors.rightMargin: GlanceStyle.itemSpacing
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.label || ""
                    font: GlanceStyle.detailRowFont
                    color: GlanceStyle.textSecondary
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
