/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * GlanceBar.qml: the graph line of a glance card. It draws the `bar` model
 * of GlanceData.js: an optional thin track, coloured segments (thin, or
 * thick for the one you are in / your progress) and a notch. Every size and
 * colour comes from GlanceStyle; segments are static and only redrawn when
 * the model changes. Nothing here animates or runs a timer.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.bolide.glances 1.0

Item {
    id: root

    // { track, gaps, marker, segments: [{from, to, color, thick}] } or null
    property var spec: null

    readonly property var segments:
        spec && spec.segments ? spec.segments : []
    readonly property real marker:
        spec && spec.marker !== undefined ? spec.marker : -1

    implicitHeight: Math.max(GlanceStyle.notchHeight, GlanceStyle.lineThick)
    height: implicitHeight

    Rectangle {
        objectName: "glanceBarTrack"
        visible: !!(root.spec && root.spec.track)
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: GlanceStyle.lineThin
        radius: GlanceStyle.barRadius
        color: GlanceStyle.track
    }

    Repeater {
        model: root.segments

        Rectangle {
            objectName: "glanceBarSegment"
            readonly property real gap:
                root.spec && root.spec.gaps ? GlanceStyle.segmentGap : 0
            readonly property real startX:
                Math.round(modelData.from * root.width) + gap / 2
            readonly property real endX:
                Math.round(modelData.to * root.width) - gap / 2

            anchors.verticalCenter: parent.verticalCenter
            x: Math.min(startX, Math.max(0, root.width - width))
            width: Math.min(
                root.width, Math.max(GlanceStyle.lineThick, endX - startX))
            height: modelData.thick
                    ? GlanceStyle.lineThick : GlanceStyle.lineThin
            radius: GlanceStyle.barRadius
            color: GlanceStyle.resolve(modelData.color)
        }
    }

    Rectangle {
        objectName: "glanceBarNotch"
        visible: root.marker >= 0
        x: Math.max(0, Math.min(
               root.width - width, root.marker * root.width - width / 2))
        anchors.verticalCenter: parent.verticalCenter
        width: GlanceStyle.notchWidth
        height: GlanceStyle.notchHeight
        radius: GlanceStyle.barRadius
        color: GlanceStyle.notch
    }
}
