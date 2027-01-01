/*
 * NeedleGauge.qml: a small instrument with a needle, for watchfaces. The item
 * is the pivot; the arc runs from `from` (empty) to `to` (full), in degrees
 * counterclockwise from 3 o'clock. It is only painted again when its size or
 * colour changes; the needle just turns.
 */

import QtQuick 2.12

Item {
    id: gauge

    property real radius: 50
    property real from: 0
    property real to: 90
    // 0 to 1, no needle when unknown.
    property real level: 0
    property bool known: true
    property color ink: "#FFFFFF"
    property color accent: "#FFB000"

    readonly property real angle: from + (to - from) * level

    Canvas {
        id: scaleArc
        readonly property color ink: gauge.ink
        x: -width / 2
        y: -height / 2
        width: 2 * Math.ceil(gauge.radius + 3)
        height: width
        onInkChanged: requestPaint()
        onWidthChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            ctx.translate(width / 2, height / 2)
            var r = gauge.radius
            function arc(width, color) {
                ctx.beginPath()
                ctx.arc(0, 0, r, -gauge.from * Math.PI / 180,
                        -gauge.to * Math.PI / 180, gauge.to > gauge.from)
                ctx.lineWidth = width
                ctx.strokeStyle = color
                ctx.stroke()
            }
            function tick(a, inner, width, color) {
                ctx.beginPath()
                ctx.moveTo(inner * Math.cos(a), -inner * Math.sin(a))
                ctx.lineTo((r - 2) * Math.cos(a), -(r - 2) * Math.sin(a))
                ctx.lineWidth = width
                ctx.strokeStyle = color
                ctx.stroke()
            }
            arc(4, "#A0000000")
            arc(1.6, ink)
            for (var i = 0; i <= 10; ++i) {
                var a = (gauge.from + (gauge.to - gauge.from) * i / 10) * Math.PI / 180
                var inner = r * (i % 5 ? 0.86 : 0.78)
                tick(a, inner, i % 5 ? 3.5 : 4.5, "#A0000000")
                tick(a, inner + 0.5, i % 5 ? 1.5 : 2.5, ink)
            }
        }
    }

    Item {
        visible: gauge.known
        rotation: -gauge.angle

        Rectangle {
            x: -gauge.radius * 0.24
            y: -height / 2
            width: gauge.radius * 1.02
            height: Math.max(3, gauge.radius * 0.07)
            radius: height / 2
            color: gauge.accent
            border.color: "#90000000"
            border.width: 0.5
            antialiasing: true
        }
    }

    Rectangle {
        x: -width / 2
        y: x
        width: Math.round(gauge.radius * 0.24)
        height: width
        radius: width / 2
        color: gauge.accent
        border.color: "#A0000000"
        border.width: 1

        Rectangle {
            anchors.centerIn: parent
            width: Math.max(2, parent.width * 0.3)
            height: width
            radius: width / 2
            color: "#101010"
        }
    }
}
