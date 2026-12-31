/*
 * Meridian: an analog dial that uses the whole screen. The minute track and
 * the numerals follow the edge of the glass (a circle on a round screen).
 * Hour and minute hands only; there are no seconds.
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
    readonly property color accent: "#FF8A1F"
    readonly property real hourAngle:
        (info.hours % 12) * 30 + info.minutes * 0.5
    readonly property real minuteAngle: info.minutes * 6

    // The track: distance `inset` from the edge of the screen.
    function edge(angle, inset) {
        var halfWidth = width / 2 - inset
        var halfHeight = height / 2 - inset
        return FaceData.edgePoint(angle, halfWidth, halfHeight,
            round ? Math.min(halfWidth, halfHeight)
                  : Math.max(0, unit * 0.21 - inset))
    }

    Faces.FaceModel {
        id: info
        history: ""
    }

    Canvas {
        id: dial
        anchors.fill: parent
        renderTarget: Canvas.Image

        readonly property bool dim: face.ambient
        onDimChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            ctx.translate(width / 2, height / 2)
            ctx.lineCap = "round"
            for (var i = 0; i < 60; ++i) {
                var fifth = i % 5 === 0
                if (dim && !fifth)
                    continue
                var angle = i * Math.PI / 30
                var from = face.edge(angle, face.unit * 0.022)
                var to = face.edge(angle, face.unit * (fifth ? 0.075 : 0.05))
                var line = face.unit * (fifth ? 0.014 : 0.006)
                ctx.beginPath()
                ctx.moveTo(from.x, from.y)
                ctx.lineTo(to.x, to.y)
                if (!dim) {
                    // A dark edge separates the mark from the wallpaper.
                    ctx.lineWidth = line + face.unit * 0.008
                    ctx.strokeStyle = "rgba(0,0,0,0.5)"
                    ctx.stroke()
                }
                ctx.lineWidth = line
                ctx.strokeStyle = dim ? "#5A5A5A"
                    : i === 0 ? face.accent : fifth ? "#FFFFFF" : "#C8C8CE"
                ctx.stroke()
            }
        }
    }

    Repeater {
        model: 12
        Faces.FaceText {
            readonly property var at:
                face.edge(index * Math.PI / 6, face.unit * 0.145)
            width: face.unit * 0.16
            height: face.unit * 0.13
            x: face.width / 2 + at.x - width / 2
            y: face.height / 2 + at.y - height / 2
            text: index === 0 ? 12 : index
            px: face.unit * 0.105
            visible: !face.ambient || index % 3 === 0
            color: face.ambient ? "#6A6A6A"
                : index % 3 === 0 ? "#FFFFFF" : "#D0D0D6"
        }
    }

    Faces.FaceText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: face.height / 2 - face.unit * (face.round ? 0.25 : 0.27)
        width: face.unit * 0.40
        height: face.unit * 0.085
        text: Qt.formatDate(info.now, "ddd d").toUpperCase()
        px: face.unit * 0.062
        font.weight: Font.Bold
        color: face.ambient ? "#6A6A6A" : face.accent
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: face.height / 2 + face.unit * (face.round ? 0.09 : 0.13)
        spacing: face.unit * (face.round ? 0.005 : 0.02)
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
                width: face.unit * (face.round ? 0.14 : 0.165)
                opacity: index === 1 && info.heartStale ? 0.6 : 1
                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: face.unit * 0.06
                    height: width
                    name: modelData.icon
                    color: "#D8D8DE"
                }
                Faces.FaceText {
                    width: parent.width
                    height: face.unit * 0.07
                    text: modelData.text
                    px: face.unit * 0.055
                    color: "#D8D8DE"
                }
            }
        }
    }

    // A hand: a thin neck out of the hub and a rounded blade.
    Repeater {
        model: [
            { "reach": 0.265, "blade": 0.052, "main": false },
            { "reach": 0.40, "blade": 0.040, "main": true }
        ]
        Item {
            id: hand
            readonly property color tint: face.ambient ? "#9A9A9A"
                : modelData.main ? face.accent : "#FFFFFF"
            anchors.centerIn: parent
            rotation: modelData.main ? face.minuteAngle : face.hourAngle

            Rectangle {
                antialiasing: true
                width: face.unit * 0.016
                height: face.unit * 0.09
                x: -width / 2
                y: -height
                color: hand.tint
            }
            Rectangle {
                antialiasing: true
                width: face.unit * modelData.blade
                height: face.unit * (modelData.reach - 0.07)
                radius: width / 2
                x: -width / 2
                y: -face.unit * modelData.reach
                color: face.ambient ? "#000000" : hand.tint
                border.width: face.ambient ? Math.max(1, face.unit * 0.006)
                                           : Math.max(1, face.unit * 0.004)
                border.color: face.ambient ? hand.tint : "#000000"
            }
        }
    }
    Rectangle {
        anchors.centerIn: parent
        width: face.unit * 0.05
        height: width
        radius: width / 2
        antialiasing: true
        color: "#000000"
        border.width: face.unit * 0.014
        border.color: face.ambient ? "#9A9A9A" : face.accent
    }
}
