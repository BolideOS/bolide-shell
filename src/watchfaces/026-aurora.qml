/*
 * Aurora: the hour above the minute in giant numerals, filled with the colours
 * of the sky at this time of day: violet at night, gold at sunrise, blue by
 * day, orange and magenta at dusk. A slim column on the right has the rest.
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.ui 1.0
import "qrc:/qml/faces" as Faces
import "qrc:/qml/faces/FaceData.js" as FaceData

Item {
    id: face

    readonly property bool round: DeviceSpecs.hasRoundScreen
    readonly property real unit: Math.min(width, height)
    readonly property bool ambient: info.ambient
    // The sky moves on every quarter of an hour.
    readonly property int skyMinute:
        Math.floor((info.hours * 60 + info.minutes) / 15) * 15
    readonly property var sky: FaceData.skyAt(skyMinute)

    Faces.FaceModel {
        id: info
        history: ""
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    Item {
        id: safe
        anchors.centerIn: parent
        width: face.round ? face.unit * 0.80 : face.width * 0.91
        height: face.round ? face.unit * 0.74 : face.height * 0.90

        // Filling the text itself with the gradients needs no shader or
        // second texture. Ambient mode draws thin grey outlines instead.
        Canvas {
            id: numerals
            width: parent.width * 0.70
            height: parent.height
            renderTarget: Canvas.Image

            readonly property string family: UiScale.fontFamily || "Outfit"
            readonly property string state: [info.hourText, info.minuteText,
                face.skyMinute, face.ambient, family].join("/")
            onStateChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            FontMetrics {
                id: metrics
                font.family: numerals.family
                font.weight: Font.Black
                font.pixelSize: 100
            }

            function rgba(color, alpha) {
                return Qt.rgba(color.r, color.g, color.b, alpha)
            }

            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                // One size for both lines, so that a narrow "11" does not
                // tower over "48". The digits are then stretched a little to
                // use the height of the screen.
                var box = metrics.tightBoundingRect("0")
                var wide = Math.max(metrics.advanceWidth("00"),
                    metrics.advanceWidth(info.hourText),
                    metrics.advanceWidth(info.minuteText))
                var gap = height * 0.05
                // Round digits reach a little past the flat ones.
                var tall = height * 0.46
                var scale = Math.min(tall / box.height, width / wide)
                var stretch = Math.min(1.3, tall / (box.height * scale))
                var digit = box.height * scale * stretch
                var top = (height - 2 * digit - gap) / 2

                ctx.save()
                ctx.scale(1, stretch)
                ctx.font = Font.Black + " " + Math.floor(scale * 100)
                    + "px \"" + family + "\""
                // The outlines of the font overlap inside a digit.
                ctx.fillRule = Qt.WindingFill
                ctx.beginPath()
                ctx.text(info.hourText,
                    width - metrics.advanceWidth(info.hourText) * scale,
                    (top + digit) / stretch)
                ctx.text(info.minuteText,
                    width - metrics.advanceWidth(info.minuteText) * scale,
                    (top + 2 * digit + gap) / stretch)
                ctx.restore()
                ctx.fillRule = Qt.WindingFill

                if (face.ambient) {
                    // The black inside covers all but the outer line.
                    ctx.strokeStyle = "#8A8A8A"
                    ctx.lineWidth = Math.max(2, width * 0.018)
                    ctx.stroke()
                    ctx.fillStyle = "#000000"
                    ctx.fill()
                    return
                }

                var colors = face.sky
                var base = ctx.createLinearGradient(0, 0, width * 0.35, height)
                base.addColorStop(0.05, colors.top)
                base.addColorStop(0.95, colors.bottom)
                ctx.fillStyle = base
                ctx.fill()
                var glows = [
                    [0.95, 0.10, 0.42, Qt.lighter(colors.glowA, 1), 0.95],
                    [0.12, 0.52, 0.36, Qt.lighter(colors.glowB, 1), 0.80],
                    [0.92, 0.92, 0.34, Qt.lighter(colors.glowA, 1), 0.70]
                ]
                glows.forEach(function(glow) {
                    var x = width * glow[0]
                    var y = height * glow[1]
                    var light = ctx.createRadialGradient(
                        x, y, 0, x, y, height * glow[2])
                    light.addColorStop(0, rgba(glow[3], glow[4]))
                    light.addColorStop(1, rgba(glow[3], 0))
                    ctx.fillStyle = light
                    ctx.fill()
                })
            }
        }

        Item {
            id: side
            anchors.right: parent.right
            width: parent.width * 0.26
            height: parent.height

            Column {
                y: face.unit * 0.06
                width: parent.width

                Faces.FaceText {
                    width: parent.width
                    height: face.unit * 0.075
                    text: Qt.formatDate(info.now, "ddd").toUpperCase()
                    px: face.unit * 0.058
                    font.weight: Font.Bold
                    color: face.ambient ? "#6A6A6A" : face.sky.glowA
                }
                Faces.FaceText {
                    width: parent.width
                    height: face.unit * 0.13
                    text: info.now.getDate()
                    px: face.unit * 0.12
                    font.weight: Font.Bold
                    color: face.ambient ? "#8A8A8A" : "#FFFFFF"
                }
                Faces.FaceText {
                    width: parent.width
                    height: face.unit * 0.065
                    text: info.amPmText
                    px: face.unit * 0.05
                    font.weight: Font.Bold
                    color: face.ambient ? "#6A6A6A" : "#9A9AA2"
                }
            }

            Column {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: face.unit * 0.05
                width: parent.width
                spacing: face.unit * 0.022
                visible: !face.ambient

                Repeater {
                    model: [
                        { "icon": "ios-walk", "text": info.stepsText },
                        { "icon": "ios-heart", "text": info.heartText },
                        { "icon": info.charging ? "ios-battery-charging"
                                                : "ios-battery-full",
                          "text": info.batteryText }
                    ]
                    Column {
                        width: side.width
                        // A round screen has room for two of them.
                        visible: !face.round || index < 2
                        opacity: index === 1 && info.heartStale ? 0.6 : 1
                        Icon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: face.unit * 0.07
                            height: width
                            name: modelData.icon
                            color: face.sky.glowA
                        }
                        Faces.FaceText {
                            width: parent.width
                            height: face.unit * 0.07
                            text: modelData.text
                            px: face.unit * 0.06
                            font.weight: Font.Bold
                            color: "#FFFFFF"
                        }
                    }
                }
            }
        }
    }
}
