/*
 * Dashboard: the most information on one screen. Date and time, the heart
 * rate range of the last twelve hours, and dials for steps, battery and
 * weather.
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.ui 1.0
import "qrc:/qml/faces" as Faces
import "qrc:/qml/faces/FaceData.js" as FaceData
import "qrc:/qml/glances" as Glances
import "qrc:/qml/GShockLcd.js" as Weather

Item {
    id: face

    readonly property bool round: DeviceSpecs.hasRoundScreen
    readonly property real unit: Math.min(width, height)
    readonly property bool ambient: info.ambient
    readonly property color dayColor: "#FF7A59"
    readonly property color heartColor: "#FF4D6A"
    readonly property color stepColor: "#FFC23D"
    readonly property color batteryColor: "#46E6A0"
    readonly property color weatherColor: "#5CC8FF"

    readonly property var forecast: sky.patch
    readonly property bool forecastReady:
        info.previewMode || forecast.state === "ready"
    readonly property string weatherIcon: info.previewMode ? "ios-partly-sunny"
        : forecastReady ? Weather.weatherIconName(forecast.id) : ""

    Faces.FaceModel {
        id: info
        history: "heart_rate"
        onAwakeChanged: if (awake) sky.refresh()
        onDayKeyChanged: sky.refresh()
    }
    Glances.GlanceSourceWeather { id: sky }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    Item {
        id: board
        anchors.centerIn: parent
        width: face.round ? face.unit * 0.76 : face.width * 0.92
        height: face.round ? face.unit * 0.84 : face.height * 0.93
        readonly property real cell: width / 100

        Column {
            x: board.cell * 4
            y: board.height * 0.045
            width: board.cell * 34

            Faces.FaceText {
                width: parent.width
                height: board.cell * 9
                horizontalAlignment: Text.AlignLeft
                text: Qt.formatDate(info.now, "dddd").toUpperCase()
                px: board.cell * 7
                font.weight: Font.Bold
                color: face.ambient ? "#6A6A6A" : face.dayColor
            }
            Faces.FaceText {
                width: parent.width
                height: board.cell * 11
                horizontalAlignment: Text.AlignLeft
                text: Qt.formatDate(info.now, "MMM d")
                    + (info.twelveHour ? "  " + info.amPmText : "")
                px: board.cell * 8.5
                color: face.ambient ? "#7A7A7A" : "#D8D8DE"
            }
        }
        Faces.FaceText {
            id: clock
            anchors.right: parent.right
            anchors.rightMargin: board.cell * 3
            width: board.cell * 57
            height: board.height * 0.24
            horizontalAlignment: Text.AlignRight
            text: info.hourText + ":" + info.minuteText
            px: board.cell * 24
            font.family: UiScale.fontFamily || "Montserrat"
            font.weight: Font.Normal
            color: face.ambient ? "#B8B8B8" : "#FFFFFF"
        }

        Rectangle {
            id: heartTile
            y: board.height * 0.265
            width: parent.width
            height: board.height * 0.385
            radius: board.cell * 7
            color: "#17171B"
            visible: !face.ambient
            readonly property var range: FaceData.heartRange(info.heartSlots)

            Icon {
                x: board.cell * 5
                y: board.cell * 4.5
                width: board.cell * 9
                height: width
                name: "ios-heart"
                color: face.heartColor
            }
            Faces.FaceText {
                x: board.cell * 16
                y: board.cell * 2.5
                width: board.cell * 40
                height: board.cell * 13
                horizontalAlignment: Text.AlignLeft
                text: info.heartKnown
                    ? qsTr("%1 bpm").arg(info.heartText) : qsTr("No reading")
                px: board.cell * 9.5
                font.weight: Font.Bold
                color: "#FFFFFF"
                opacity: info.heartStale ? 0.6 : 1
            }
            Faces.FaceText {
                anchors.right: parent.right
                anchors.rightMargin: board.cell * 5
                y: board.cell * 2.5
                width: board.cell * 32
                height: board.cell * 13
                horizontalAlignment: Text.AlignRight
                text: heartTile.range
                    ? heartTile.range.lo + "\u2013" + heartTile.range.hi : ""
                px: board.cell * 7
                color: "#9A9AA2"
            }

            // One bar per half hour from its lowest to its highest reading.
            Canvas {
                id: chart
                anchors.fill: parent
                anchors.topMargin: board.cell * 18
                anchors.leftMargin: board.cell * 5
                anchors.rightMargin: board.cell * 5
                anchors.bottomMargin: board.cell * 4
                renderTarget: Canvas.Image

                readonly property var slots: info.heartSlots
                onSlotsChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                onPaint: {
                    var ctx = getContext("2d")
                    ctx.reset()
                    var step = width / FaceData.HEART_SLOTS
                    var bar = step * 0.52
                    var range = heartTile.range
                    ctx.fillStyle = "#3A3A42"
                    for (var h = 0; h <= FaceData.HEART_SLOTS; h += 6)
                        ctx.fillRect(Math.min(width - 1, h * step), 0, 1, height)
                    if (!range)
                        return
                    var low = range.lo - 4
                    var scale = (height - bar) / Math.max(30, range.hi - low + 4)
                    var fill = ctx.createLinearGradient(0, 0, 0, height)
                    fill.addColorStop(0, "#FF9A5C")
                    fill.addColorStop(1, "#FF3D6E")
                    ctx.strokeStyle = fill
                    ctx.lineWidth = bar
                    ctx.lineCap = "round"
                    for (var i = 0; i < slots.length; ++i) {
                        if (!slots[i])
                            continue
                        var x = (i + 0.5) * step
                        var bottom = height - bar / 2 - (slots[i].lo - low) * scale
                        var top = height - bar / 2 - (slots[i].hi - low) * scale
                        ctx.beginPath()
                        ctx.moveTo(x, bottom)
                        ctx.lineTo(x, Math.min(top, bottom - 0.5))
                        ctx.stroke()
                    }
                }
            }
        }

        // Steps, battery and weather. A fill of -1 has no arc.
        Repeater {
            model: [
                { "icon": "ios-walk", "tint": face.stepColor },
                { "icon": info.charging ? "ios-battery-charging"
                                        : "ios-battery-full",
                  "tint": face.batteryColor },
                { "icon": face.weatherIcon !== "" ? face.weatherIcon
                                                  : "ios-cloud-outline",
                  "tint": face.weatherColor }
            ]
            Item {
                id: dial
                readonly property real fill: index === 0
                    ? (info.stepsKnown ? info.steps / info.stepGoal : 0)
                    : index === 1 ? info.batteryLevel / 100 : -1

                width: Math.min(board.cell * 31, board.height * 0.31)
                height: width
                x: (board.width - width) / 2 * index
                y: board.height - height
                visible: !face.ambient

                Canvas {
                    anchors.fill: parent
                    renderTarget: Canvas.Image
                    readonly property real fill: FaceData.clamp01(dial.fill)
                    onFillChanged: requestPaint()
                    onWidthChanged: requestPaint()

                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.reset()
                        var line = width * 0.09
                        var from = Math.PI * 0.75
                        var sweep = Math.PI * 1.5
                        function arc(amount, alpha) {
                            ctx.globalAlpha = alpha
                            ctx.beginPath()
                            ctx.arc(width / 2, height / 2, (width - line) / 2,
                                    from, from + sweep * amount, false)
                            ctx.stroke()
                        }
                        ctx.lineCap = "round"
                        ctx.lineWidth = line
                        ctx.strokeStyle = modelData.tint
                        arc(1, 0.22)
                        if (dial.fill > 0)
                            arc(fill, 1)
                    }
                }
                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: dial.width * 0.20
                    width: dial.width * 0.30
                    height: width
                    name: modelData.icon
                    color: modelData.tint
                }
                Faces.FaceText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: dial.width * 0.50
                    width: dial.width * 0.74
                    height: dial.width * 0.28
                    text: index === 0 ? info.stepsText
                        : index === 1 ? info.batteryText
                        : info.previewMode ? "21\u00b0"
                        : face.forecastReady
                          ? FaceData.degrees(face.forecast.maxK, sky.fahrenheit)
                          : "--"
                    px: dial.width * 0.25
                    font.weight: Font.Bold
                    color: "#FFFFFF"
                }
            }
        }
    }
}
