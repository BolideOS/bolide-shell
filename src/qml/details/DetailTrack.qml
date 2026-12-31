/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailTrack.qml: body kind "track" {points: [[lat, lon]], miles}. The
 * breadcrumb of a workout on black, north up: green start, red end and a
 * scale bar. No map tiles and no network. The line is painted once on a
 * Canvas and only composited after that.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.bolide.glances 1.0
import "DetailTrack.js" as Track

Item {
    id: root
    property var spec: ({})
    property color accent: GlanceStyle.textPrimary

    readonly property real dot: GlanceStyle.trendDot * 3
    readonly property real footHeight:
        GlanceStyle.detailLine + GlanceStyle.detailGap
    readonly property var map: Track.project(
        spec.points || [], width, height - footHeight, dot)
    readonly property var scaleHint: Track.scaleBar(
        map.metresPerPx, width * 0.35, !!spec.miles)
    implicitHeight: GlanceStyle.chartHeight

    onMapChanged: route.requestPaint()

    Canvas {
        id: route
        objectName: "detailTrackCanvas"
        width: parent.width
        height: Math.max(0, parent.height - root.footHeight)
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var xy = root.map.xy
            if (xy.length < 2)
                return
            ctx.lineWidth = GlanceStyle.trendLine * 1.5
            ctx.lineJoin = "round"
            ctx.lineCap = "round"
            ctx.strokeStyle = GlanceStyle.textPrimary
            ctx.beginPath()
            ctx.moveTo(xy[0][0], xy[0][1])
            for (var i = 1; i < xy.length; i++)
                ctx.lineTo(xy[i][0], xy[i][1])
            ctx.stroke()
        }
    }

    // The start is drawn larger, so a loop still shows both ends.
    Repeater {
        model: root.map.xy.length > 1 ? 2 : 0

        Rectangle {
            readonly property var at:
                root.map.xy[index === 0 ? 0 : root.map.xy.length - 1] || [0, 0]
            objectName: index === 0 ? "trackStart" : "trackEnd"
            width: index === 0 ? root.dot : root.dot * 0.65
            height: width
            radius: width / 2
            x: at[0] - width / 2
            y: at[1] - height / 2
            color: GlanceStyle.resolve(index === 0 ? "green" : "red")
        }
    }

    Item {
        visible: !!root.scaleHint
        width: parent.width
        height: GlanceStyle.detailLine
        anchors.bottom: parent.bottom

        Rectangle {
            id: bar
            objectName: "trackScaleBar"
            width: root.scaleHint ? root.scaleHint.px : 0
            height: GlanceStyle.trendLine
            anchors.verticalCenter: parent.verticalCenter
            color: GlanceStyle.textSecondary
        }

        Label {
            objectName: "trackScaleText"
            anchors.left: bar.right
            anchors.leftMargin: GlanceStyle.iconMargin
            anchors.verticalCenter: parent.verticalCenter
            text: root.scaleHint ? root.scaleHint.text : ""
            font: GlanceStyle.detailRowFont
            color: GlanceStyle.textSecondary
        }

        Label {
            id: north
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: "N"
            font: GlanceStyle.detailRowBoldFont
            color: GlanceStyle.textSecondary
        }

        Icon {
            anchors.right: north.left
            anchors.verticalCenter: parent.verticalCenter
            width: GlanceStyle.iconSize
            height: GlanceStyle.iconSize
            name: "ios-arrow-round-up"
            color: GlanceStyle.textSecondary
        }
    }
}
