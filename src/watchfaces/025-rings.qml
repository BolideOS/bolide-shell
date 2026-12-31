/*
 * Rings: today at a glance. Three rings close as the day goes on: steps
 * against the goal, hours with real movement, and the battery. The numbers
 * sit in the corners of the screen (in the middle on a round one).
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import "qrc:/qml/faces" as Faces
import "qrc:/qml/faces/FaceData.js" as FaceData

Item {
    id: face

    readonly property bool round: DeviceSpecs.hasRoundScreen
    readonly property real unit: Math.min(width, height)
    readonly property bool ambient: info.ambient
    readonly property color stepColor: "#FFB02E"
    readonly property color activeColor: "#3DF5C4"
    readonly property color heartColor: "#FF6B7A"
    readonly property color batteryColor: "#B79BFF"
    readonly property var values: [
        info.stepsText,
        info.activeHours >= 0 ? qsTr("%1 h").arg(info.activeHours) : "--",
        info.batteryText, info.heartText
    ]

    Faces.FaceModel {
        id: info
        history: "steps"
    }

    // Four readings in the corners, clockwise from the top left. The label is
    // on the outer line, where the rounded glass leaves less room.
    Repeater {
        model: [
            { "label": qsTr("STEPS"), "tint": face.stepColor },
            { "label": qsTr("ACTIVE"), "tint": face.activeColor },
            { "label": info.charging ? qsTr("CHARGING") : qsTr("BATTERY"),
              "tint": face.batteryColor },
            { "label": qsTr("PULSE"), "tint": face.heartColor }
        ]
        Item {
            readonly property bool atRight: index === 1 || index === 2
            readonly property bool below: index >= 2
            readonly property int align:
                atRight ? Text.AlignRight : Text.AlignLeft

            width: face.unit * 0.27
            height: face.unit * 0.145
            x: atRight ? face.width - width - face.unit * 0.055
                       : face.unit * 0.055
            y: below ? face.height - height - face.unit * 0.05
                     : face.unit * 0.05
            visible: !face.round && !face.ambient
            opacity: index === 3 && info.heartStale ? 0.6 : 1

            Faces.FaceText {
                y: parent.below ? parent.height - height : 0
                width: parent.width
                height: face.unit * 0.06
                horizontalAlignment: parent.align
                text: modelData.label
                px: face.unit * 0.045
                font.weight: Font.Bold
                color: modelData.tint
            }
            Faces.FaceText {
                y: parent.below ? 0 : parent.height - height
                width: parent.width
                height: face.unit * 0.085
                horizontalAlignment: parent.align
                text: face.values[index]
                px: face.unit * 0.075
                font.weight: Font.Bold
                color: "#FFFFFF"
            }
        }
    }

    Canvas {
        id: rings
        anchors.centerIn: parent
        width: face.unit
        height: face.unit
        renderTarget: Canvas.Image

        readonly property real thick: width * 0.062
        readonly property real gap: width * 0.012
        readonly property real outer:
            width * (face.round ? 0.47 : 0.43) - thick / 2
        // Everything that changes the picture; -1 draws an empty track.
        readonly property var fills: [
            info.stepsKnown
                ? FaceData.clamp01(info.steps / info.stepGoal) : -1,
            info.activeHours >= 0
                ? FaceData.clamp01(info.activeHours
                                   / FaceData.ACTIVE_HOURS_GOAL) : -1,
            info.batteryKnown ? info.batteryLevel / 100 : -1
        ]
        readonly property string state: fills.join() + face.ambient
        onStateChanged: requestPaint()
        onWidthChanged: requestPaint()

        // From the darker start to the brighter tip of each ring.
        readonly property var tints: [
            ["#FF5E3A", "#FFC73D"], ["#0FA99C", "#5CFFCB"],
            ["#6A4DFF", "#CDB4FF"]
        ]

        function radius(index) {
            return outer - index * (thick + gap)
        }

        function drawRing(ctx, index) {
            var mid = width / 2
            var r = radius(index)
            var top = -Math.PI / 2
            var tint = tints[index]
            var fill = fills[index]
            var line = face.ambient ? Math.max(2, width * 0.008) : thick

            ctx.lineCap = "butt"
            ctx.lineWidth = line
            if (!face.ambient) {
                // The track is dark glass, so it shows on any wallpaper.
                ctx.strokeStyle = "rgba(0,0,0,0.55)"
                ctx.beginPath()
                ctx.arc(mid, mid, r, 0, Math.PI * 2, false)
                ctx.stroke()
            }
            ctx.globalAlpha = face.ambient ? 0.18 : 0.3
            ctx.strokeStyle = face.ambient ? "#808080" : tint[0]
            ctx.beginPath()
            ctx.arc(mid, mid, r, 0, Math.PI * 2, false)
            ctx.stroke()
            ctx.globalAlpha = 1
            if (!(fill > 0))
                return
            var end = top + Math.PI * 2 * fill
            if (face.ambient) {
                ctx.strokeStyle = "#6E6E6E"
                ctx.beginPath()
                ctx.arc(mid, mid, r, top, end, false)
                ctx.stroke()
                return
            }

            function cap(angle, color) {
                ctx.fillStyle = color
                ctx.beginPath()
                ctx.arc(mid + r * Math.cos(angle), mid + r * Math.sin(angle),
                        line / 2, 0, Math.PI * 2, false)
                ctx.fill()
            }
            cap(top, tint[0])
            // The gradient runs counterclockwise from the top.
            var sweep = ctx.createConicalGradient(mid, mid, Math.PI / 2)
            sweep.addColorStop(0, tint[1])
            sweep.addColorStop(1 - fill, tint[1])
            sweep.addColorStop(1, tint[0])
            ctx.strokeStyle = sweep
            ctx.beginPath()
            ctx.arc(mid, mid, r, top, end, false)
            ctx.stroke()
            // A soft shadow lifts the tip off a ring that is almost closed.
            if (fill > 0.93) {
                var ahead = end + line * 0.22 / r
                cap(ahead, "rgba(0,0,0,0.35)")
            }
            cap(end, tint[1])
        }

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            for (var i = 0; i < 3; ++i)
                drawRing(ctx, i)
        }

        Repeater {
            model: ["ios-walk", "ios-flame", "ios-flash"]
            Icon {
                width: rings.thick * 0.72
                height: width
                x: (rings.width - width) / 2
                y: rings.height / 2 - rings.radius(index) - height / 2
                name: modelData
                color: rings.fills[index] > 0 ? "#000000" : rings.tints[index][1]
                visible: !face.ambient
            }
        }
    }

    Column {
        anchors.centerIn: rings
        width: face.unit * (face.round ? 0.52 : 0.46)

        Faces.FaceText {
            width: parent.width
            height: face.unit * 0.075
            text: Qt.formatDate(info.now, "ddd d").toUpperCase()
            px: face.unit * 0.055
            font.weight: Font.Bold
            font.letterSpacing: face.unit * 0.004
            color: face.ambient ? "#6A6A6A" : face.stepColor
        }
        Faces.FaceText {
            width: parent.width
            height: face.unit * 0.19
            text: info.hourText + ":" + info.minuteText
            px: face.unit * 0.175
            font.weight: Font.Bold
            color: face.ambient ? "#B8B8B8" : "#FFFFFF"
        }
        Faces.FaceText {
            width: parent.width
            height: face.unit * 0.075
            text: face.round && !face.ambient
                ? info.stepsText + "  \u2665 " + info.heartText
                : info.amPmText
            px: face.unit * 0.055
            font.weight: Font.Bold
            color: face.ambient ? "#6A6A6A" : "#9A9AA2"
        }
    }
}
