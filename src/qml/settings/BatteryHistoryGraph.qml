/*
 * Copyright (C) 2024 - AsteroidOS Contributors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <http://www.gnu.org/licenses/>.
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.ui 1.0

/*
 * BatteryHistoryGraph — Canvas-drawn 7-day battery history chart with
 * smooth bezier curves and a daemon-supplied prediction.
 */
Canvas {
    id: graph

    property var historyData: []
    property var predictionData: ({})
    property real currentLevel: -1
    property bool isCharging: false
    property string titleText: ""

    // Repaint when theme changes
    property int _themeVersion: Theme.version
    on_ThemeVersionChanged: requestPaint()

    onHistoryDataChanged: requestPaint()
    onPredictionDataChanged: requestPaint()
    onCurrentLevelChanged: requestPaint()
    onIsChargingChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    Connections {
        target: UiScale
        onTextSizeChanged: requestPaint()
        onFontFamilyChanged: requestPaint()
    }

    onPaint: {
        var ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)

        if (width <= 0 || height <= 0) return

        var fontBase = Math.max(10, Math.round(height * 0.18))
        var fontSize = UiScale.textPx(fontBase)
        var dayFontSize = UiScale.textPx(
            Math.max(10, Math.round(height * 0.16)))
        var nowFontSize = UiScale.textPx(
            Math.max(10, Math.round(height * 0.16)))
        var canvasFontFamily = UiScale.fontFamily || Theme.fontFamily

        var leftPad   = Math.max(width * 0.14, fontSize * 2.2)
        var rightPad  = width * 0.03
        var topPad    = Math.max(height * 0.08, nowFontSize + 4)
        var bottomPad = Math.max(height * 0.22, dayFontSize + 6)

        var chartW = width - leftPad - rightPad
        var chartH = height - topPad - bottomPad
        var chartBottom = topPad + chartH

        var now = Math.floor(Date.now() / 1000)
        var historySpan = 7 * 24 * 3600
        var predictionSpan = 24 * 3600
        var totalSpan   = historySpan + predictionSpan
        var startTime   = now - historySpan

        function timeToX(t) {
            return leftPad + ((t - startTime) / totalSpan) * chartW
        }
        function levelToY(l) {
            return topPad + chartH * (1.0 - l / 100.0)
        }

        // --- Grid background (Garmin-style) ---
        // Horizontal lines at 0%, 25%, 50%, 75%, 100%
        ctx.strokeStyle = Theme.graphGrid
        ctx.lineWidth = 1
        var hGridLevels = [0, 25, 50, 75, 100]
        for (var g = 0; g < hGridLevels.length; g++) {
            var gy = levelToY(hGridLevels[g])
            ctx.beginPath()
            ctx.moveTo(leftPad, gy)
            ctx.lineTo(leftPad + chartW, gy)
            ctx.stroke()
        }
        // Vertical lines — one per day
        for (var vd = 0; vd <= 8; vd++) {
            var vx = timeToX(startTime + vd * 24 * 3600)
            ctx.beginPath()
            ctx.moveTo(vx, topPad)
            ctx.lineTo(vx, chartBottom)
            ctx.stroke()
        }

        // --- Y-axis labels ---
        ctx.fillStyle = Theme.graphYAxisLabel
        ctx.font = fontSize + "px " + canvasFontFamily
        ctx.textAlign = "right"
        ctx.textBaseline = "middle"
        ctx.fillText("100", leftPad - 3, levelToY(100))
        ctx.fillText("50",  leftPad - 3, levelToY(50))

        // --- Day labels ---
        ctx.font = dayFontSize + "px " + canvasFontFamily
        ctx.fillStyle = Theme.graphXAxisLabel
        ctx.textAlign = "center"
        ctx.textBaseline = "top"
        var dayAbbr = ["S","M","T","W","T","F","S"]
        for (var d = 0; d < 7; d++) {
            var dayMid = startTime + d * 24 * 3600 + 12 * 3600
            var dx = timeToX(dayMid)
            var dd = new Date(dayMid * 1000)
            ctx.fillText(dayAbbr[dd.getDay()], dx, chartBottom + 3)
        }

        // --- "Now" vertical marker ---
        var nowX = timeToX(now)
        ctx.strokeStyle = Theme.graphNowLine
        ctx.lineWidth = 1
        ctx.beginPath()
        ctx.moveTo(nowX, topPad)
        ctx.lineTo(nowX, chartBottom)
        ctx.stroke()

        ctx.font = nowFontSize + "px " + canvasFontFamily
        ctx.fillStyle = Theme.graphNowText
        ctx.textAlign = "center"
        ctx.textBaseline = "bottom"
        ctx.fillText("now", nowX, topPad - 1)

        // --- Battery history ---
        if (historyData.length > 0) {
            var sorted = historyData.slice().sort(function(a, b) {
                return a.timestamp - b.timestamp
            })

            // Filter to visible range
            var visible = []
            for (var i = 0; i < sorted.length; i++) {
                if (sorted[i].timestamp >= startTime
                        && sorted[i].timestamp <= now) {
                    visible.push(sorted[i])
                }
            }

            if (visible.length >= 2) {
                // Build point arrays
                var pts = []
                for (var i = 0; i < visible.length; i++) {
                    pts.push({
                        x: timeToX(Math.max(visible[i].timestamp, startTime)),
                        y: levelToY(visible[i].level)
                    })
                }

                // --- Smooth bezier curve using Catmull-Rom spline ---
                // continuePath: draws bezier segments from current pen position
                function traceSmoothSegments(ctx, pts) {
                    if (pts.length < 2) return
                    if (pts.length === 2) {
                        ctx.lineTo(pts[1].x, pts[1].y)
                        return
                    }
                    var tension = 0.3
                    for (var i = 0; i < pts.length - 1; i++) {
                        var p0 = pts[Math.max(0, i - 1)]
                        var p1 = pts[i]
                        var p2 = pts[i + 1]
                        var p3 = pts[Math.min(pts.length - 1, i + 2)]
                        var cp1x = p1.x + (p2.x - p0.x) * tension
                        var cp1y = p1.y + (p2.y - p0.y) * tension
                        var cp2x = p2.x - (p3.x - p1.x) * tension
                        var cp2y = p2.y - (p3.y - p1.y) * tension
                        ctx.bezierCurveTo(cp1x, cp1y, cp2x, cp2y, p2.x, p2.y)
                    }
                }

                // --- Gradient fill under smooth curve ---
                ctx.beginPath()
                ctx.moveTo(pts[0].x, chartBottom)
                ctx.lineTo(pts[0].x, pts[0].y)
                traceSmoothSegments(ctx, pts)
                ctx.lineTo(pts[pts.length - 1].x, chartBottom)
                ctx.closePath()

                var grad = ctx.createLinearGradient(0, topPad, 0, chartBottom)
                grad.addColorStop(0.0, Theme.graphFillTop)
                grad.addColorStop(Theme.graphFillHold, Theme.graphFillTop)
                grad.addColorStop(0.65, Theme.graphFillMid)
                grad.addColorStop(1.0, Theme.graphFillBottom)
                ctx.fillStyle = grad
                ctx.fill()

                // --- Green overlay for charging segments ---
                for (var i = 0; i < visible.length - 1; i++) {
                    if (visible[i].charging) {
                        var cx1 = timeToX(visible[i].timestamp)
                        var cy1 = levelToY(visible[i].level)
                        var cx2 = timeToX(visible[i + 1].timestamp)
                        var cy2 = levelToY(visible[i + 1].level)
                        ctx.beginPath()
                        ctx.moveTo(cx1, chartBottom)
                        ctx.lineTo(cx1, cy1)
                        ctx.lineTo(cx2, cy2)
                        ctx.lineTo(cx2, chartBottom)
                        ctx.closePath()
                        var cGrad = ctx.createLinearGradient(0, Math.min(cy1, cy2), 0, chartBottom)
                        cGrad.addColorStop(0.0, Theme.graphChargingTop)
                        cGrad.addColorStop(0.5, Theme.graphChargingMid)
                        cGrad.addColorStop(1.0, Theme.graphChargingBottom)
                        ctx.fillStyle = cGrad
                        ctx.fill()
                    }
                }

                // --- Smooth stroke on top (the visible line) ---

                // --- Grid glow through gradient fill ---
                // Re-draw grid lines inside the filled area with orange tint
                ctx.save()
                ctx.beginPath()
                ctx.moveTo(pts[0].x, chartBottom)
                ctx.lineTo(pts[0].x, pts[0].y)
                traceSmoothSegments(ctx, pts)
                ctx.lineTo(pts[pts.length - 1].x, chartBottom)
                ctx.closePath()
                ctx.clip()
                ctx.lineWidth = 1
                ctx.strokeStyle = Theme.graphGlow
                for (var gh = 0; gh < hGridLevels.length; gh++) {
                    var ghy = levelToY(hGridLevels[gh])
                    ctx.beginPath()
                    ctx.moveTo(leftPad, ghy)
                    ctx.lineTo(leftPad + chartW, ghy)
                    ctx.stroke()
                }
                for (var gv = 0; gv <= 8; gv++) {
                    var gvx = timeToX(startTime + gv * 24 * 3600)
                    ctx.beginPath()
                    ctx.moveTo(gvx, topPad)
                    ctx.lineTo(gvx, chartBottom)
                    ctx.stroke()
                }
                ctx.restore()

                ctx.beginPath()
                ctx.moveTo(pts[0].x, pts[0].y)
                traceSmoothSegments(ctx, pts)
                ctx.strokeStyle = Theme.graphLineColor
                ctx.lineWidth = 2.5
                ctx.stroke()

            } else if (visible.length === 1) {
                // Do not imply battery telemetry between the one reported point
                // and now. Draw only the daemon observation.
                var px = timeToX(Math.max(visible[0].timestamp, startTime))
                var py = levelToY(visible[0].level)

                // Dot at current position
                ctx.beginPath()
                ctx.arc(px, py, 4, 0, 2 * Math.PI)
                ctx.fillStyle = Theme.graphLineColor
                ctx.fill()
            }
        }

        // --- Prediction dashed line ---
        var projection = predictionData || ({})
        var projectionCharging = projection.charging === true
            || (projection.charging === null && isCharging)
        var projectionHours = projectionCharging
            ? Number(projection.hoursToFull)
            : Number(projection.hoursRemaining)
        var projectionEndLevel = projectionCharging ? 100 : 0

        if (currentLevel >= 0 && currentLevel <= 100
                && projectionHours > 0
                && (!projectionCharging || currentLevel < 100)) {
            var predStartX = nowX
            var predStartY = levelToY(currentLevel)
            var projectionEndX =
                timeToX(now + projectionHours * 3600)
            var projectionEndY = levelToY(projectionEndLevel)
            var chartRight = leftPad + chartW

            if (projectionEndX > chartRight) {
                var ratio = (chartRight - predStartX)
                    / (projectionEndX - predStartX)
                projectionEndX = chartRight
                projectionEndY = predStartY
                    + ratio * (projectionEndY - predStartY)
            }

            ctx.strokeStyle = Theme.graphNowText
            ctx.lineWidth = 1.5
            var pdx = projectionEndX - predStartX
            var pdy = projectionEndY - predStartY
            var dist = Math.sqrt(pdx * pdx + pdy * pdy)
            if (dist > 0) {
                var dashLength = 5
                var gapLength = 4
                var drawn = 0
                var drawSegment = true
                while (drawn < dist) {
                    var segmentLength = drawSegment
                        ? dashLength : gapLength
                    if (drawn + segmentLength > dist)
                        segmentLength = dist - drawn
                    var startRatio = drawn / dist
                    var endRatio = (drawn + segmentLength) / dist
                    if (drawSegment) {
                        ctx.beginPath()
                        ctx.moveTo(
                            predStartX + startRatio * pdx,
                            predStartY + startRatio * pdy)
                        ctx.lineTo(
                            predStartX + endRatio * pdx,
                            predStartY + endRatio * pdy)
                        ctx.stroke()
                    }
                    drawn += segmentLength
                    drawSegment = !drawSegment
                }
            }
        }
    }
}
