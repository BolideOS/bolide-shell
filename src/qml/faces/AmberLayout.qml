/*
 * AmberLayout.qml: the instrument panel of watchfaces 031 and 032 in LCD
 * segments: battery and heart rate gauges with the weather and steps between
 * them, the time with the moon beside it, the week, and the date between two
 * readings. A face gives it its FaceModel and the two colours. Rectangular
 * screens use the whole rectangle, round ones keep it all inside the circle.
 */

import QtQuick 2.12
import org.bolide.ui 1.0
import org.asteroid.utils 1.0
import "FaceData.js" as FaceData

Item {
    id: layout

    property QtObject model
    property bool round: DeviceSpecs.hasRoundScreen
    // The time, the date, the needles and the steps bar, and everything else.
    property color accent: "#FFB000"
    property color ink: accent

    readonly property bool ambient: model.ambient
    // Designed at 320 x 360, or 360 x 360 when round.
    readonly property real u: round ? Math.min(width, height) / 360
        : Math.min(width / 320, height / 360)
    readonly property color lit: ambient ? Qt.darker(ink, 1.7) : ink
    readonly property color hot: ambient ? Qt.darker(accent, 1.7) : accent
    readonly property color quiet: Qt.rgba(ink.r * 0.5, ink.g * 0.5, ink.b * 0.5, 1)
    readonly property color edge: ambient ? "transparent" : "#B0000000"
    readonly property string narrow: UiScale.fontFamily || "Roboto Condensed"

    // Centres and rows in design units.
    readonly property var at: round ? {
        "gauge": 86, "gaugeY": 104, "gaugeR": 46, "value": 112, "valueX": 90,
        "icon": 20, "weather": 20, "temp": 50, "caption": 77, "steps": 92,
        "bar": 121, "time": 141, "timeH": 80, "moon": 41, "half": 180,
        "week": 229, "weekW": 266, "date": 266, "dateH": 40, "month": 307,
        "side": 105, "sideY": 271
    } : {
        "gauge": 44, "gaugeY": 72, "gaugeR": 58, "value": 91, "valueX": 52,
        "icon": 6, "weather": 3, "temp": 39, "caption": 73, "steps": 90,
        "bar": 122, "time": 134, "timeH": 90, "moon": 16, "half": 160,
        "week": 231, "weekW": 308, "date": 265, "dateH": 48, "month": 317,
        "side": 58, "sideY": 275
    }

    function px(value) {
        return Math.round(value * u)
    }

    FaceWeather {
        id: weather
        model: layout.model
    }

    Item {
        id: sheet
        objectName: "amberSheet"
        anchors.centerIn: parent
        width: layout.px(layout.round ? 360 : 320)
        height: layout.px(360)

        // Minute marks around a round dial.
        Repeater {
            model: layout.round && !layout.ambient ? 12 : 0
            Rectangle {
                x: layout.px(180 + 170 * Math.sin(index * Math.PI / 6)) - width / 2
                y: layout.px(180 - 170 * Math.cos(index * Math.PI / 6)) - height / 2
                width: layout.px(7)
                height: width
                rotation: index * 30
                color: layout.lit
                border.color: layout.edge
                antialiasing: true
            }
        }

        // ---- battery and heart rate ----
        Repeater {
            model: 2

            Item {
                readonly property bool isLeft: index === 0
                readonly property bool known:
                    isLeft ? layout.model.batteryKnown : layout.model.heartKnown
                readonly property real centre: isLeft ? layout.at.gauge
                    : 2 * layout.at.half - layout.at.gauge
                // Ambient has only the battery, so it moves to the middle.
                readonly property real middle: layout.ambient ? layout.at.half
                    : isLeft ? layout.at.valueX
                    : 2 * layout.at.half - layout.at.valueX
                // Gauges and readings of the battery stay on when ambient.
                visible: isLeft || !layout.ambient

                NeedleGauge {
                    objectName: isLeft ? "batteryGauge" : "heartGauge"
                    visible: !layout.ambient
                    x: layout.px(parent.centre)
                    y: layout.px(layout.at.gaugeY)
                    radius: layout.px(layout.at.gaugeR)
                    from: isLeft ? -15 : 195
                    to: isLeft ? 82 : 98
                    known: parent.known
                    // 40 to 180 beats a minute.
                    level: FaceData.clamp01(isLeft ? layout.model.batteryLevel / 100
                        : (layout.model.heartBpm - 40) / 140)
                    ink: layout.lit
                    accent: layout.hot
                }

                Repeater {
                    model: 2
                    FaceText {
                        readonly property bool full: index === 0
                        readonly property real offset: full
                            ? -0.42 * layout.at.gaugeR : 0.52 * layout.at.gaugeR
                        visible: !layout.ambient
                        x: layout.px(centre + (isLeft ? offset : -offset)) - width / 2
                        y: layout.px(layout.at.gaugeY + layout.at.gaugeR
                            * (full ? -0.72 : 0.12)) - height / 2
                        width: layout.px(34)
                        height: layout.px(16)
                        text: full ? (isLeft ? qsTr("FULL") : qsTr("HIGH"))
                            : qsTr("LOW")
                        font.family: layout.narrow
                        font.weight: Font.Bold
                        px: layout.px(13)
                        color: layout.lit
                    }
                }

                LcdText {
                    objectName: isLeft ? "batteryValue" : "heartValue"
                    x: layout.px(parent.middle) - width / 2
                    y: layout.px(layout.at.value)
                    size: layout.px(layout.round ? 22 : 26)
                    cells: 3
                    text: isLeft ? (parent.known ? layout.model.batteryLevel + "%" : "--")
                        : layout.model.heartText
                    ink: layout.lit
                    ambient: layout.ambient
                }

                LcdText {
                    readonly property real reach: layout.round ? 40 : 37
                    x: layout.px(parent.middle + (isLeft ? -reach : reach)) - width / 2
                    y: layout.px(layout.at.value + (layout.round ? 2 : 3))
                    size: layout.px(layout.round ? 17 : 20)
                    text: !isLeft ? "\ue905" : "\ue907"
                    ink: layout.lit
                    ambient: layout.ambient
                }
            }
        }

        // ---- weather and steps ----
        Item {
            visible: !layout.ambient

            LcdText {
                x: layout.px(layout.at.half) - width / 2
                y: layout.px(layout.at.weather)
                size: layout.px(layout.round ? 28 : 33)
                text: weather.glyph
                ink: layout.lit
                ghost: "transparent"
            }

            LcdText {
                objectName: "amberTemperature"
                x: layout.px(layout.at.half) - width / 2
                y: layout.px(layout.at.temp)
                size: layout.px(layout.round ? 22 : 26)
                cells: 3
                text: weather.high
                ink: layout.lit
            }

            Rectangle {
                x: layout.px(layout.at.half - 44)
                y: layout.px(layout.at.caption - 5)
                width: layout.px(88)
                height: Math.max(1, layout.px(1.5))
                color: layout.quiet
            }

            FaceText {
                x: layout.px(layout.at.half) - width / 2
                y: layout.px(layout.at.caption - 2)
                width: layout.px(70)
                height: layout.px(16)
                text: qsTr("STEPS")
                font.family: layout.narrow
                font.weight: Font.Bold
                px: layout.px(14)
                color: layout.lit
            }

            LcdText {
                objectName: "amberSteps"
                x: layout.px(layout.at.half) - width / 2
                y: layout.px(layout.at.steps)
                size: layout.px(layout.round ? 24 : 27)
                cells: 4
                text: layout.model.stepsKnown ? String(layout.model.steps) : "--"
                ink: layout.lit
            }

            Rectangle {
                x: layout.px(layout.at.half - 42)
                y: layout.px(layout.at.bar)
                width: layout.px(84)
                height: layout.px(6)
                radius: height / 2
                color: Qt.rgba(layout.accent.r * 0.3, layout.accent.g * 0.3,
                               layout.accent.b * 0.3, 0.7)
                border.color: "#90000000"

                Rectangle {
                    objectName: "amberGoal"
                    width: parent.width * FaceData.clamp01(
                        layout.model.steps / layout.model.stepGoal)
                    height: parent.height
                    radius: height / 2
                    visible: width >= height
                    color: layout.accent
                }
            }
        }

        // Rules under the gauges and over the side readings.
        Repeater {
            model: layout.ambient || layout.round ? 0 : 4
            Rectangle {
                x: layout.px(index % 2 ? 218 : 8)
                y: layout.px(index < 2 ? 124 : 265)
                width: layout.px(94)
                height: Math.max(1, layout.px(1.5))
                color: layout.quiet
            }
        }

        // ---- time ----
        LcdText {
            id: clock
            objectName: "amberTime"
            // A little smaller beside AM/PM.
            readonly property real tall: layout.at.timeH
                - (layout.model.twelveHour && !layout.round ? 6 : 0)
            x: layout.px(layout.at.half) - width / 2
            y: layout.px(layout.at.time + (layout.at.timeH - tall) / 2)
            size: layout.px(tall)
            cells: 5
            text: layout.model.hourText + ":" + layout.model.minuteText
            ink: layout.hot
            ambient: layout.ambient
        }

        LcdText {
            objectName: "amberAmPm"
            x: layout.px(2 * layout.at.half - (layout.round ? 34 : 3)) - width
            y: clock.y
            size: layout.px(layout.round ? 22 : 24)
            text: layout.model.twelveHour
                ? (layout.model.hours < 12 ? "AM" : "PM") : ""
            ink: layout.lit
            ambient: layout.ambient
        }

        Canvas {
            id: moon
            objectName: "amberMoon"
            readonly property real phase:
                Math.round(FaceData.moonPhase(layout.model.now.getTime()) * 50) / 50
            readonly property color ink: layout.lit
            visible: !layout.ambient
            x: layout.px(layout.at.moon) - width / 2
            y: layout.px(layout.at.time + layout.at.timeH / 2) - height / 2
            width: layout.px(24)
            height: width
            onPhaseChanged: requestPaint()
            onInkChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                ctx.translate(width / 2, height / 2)
                var r = width / 2 - 2
                var side = phase <= 0.5 ? 1 : -1
                var bulge = Math.cos(2 * Math.PI * phase)
                function disc(width, color) {
                    ctx.beginPath()
                    ctx.arc(0, 0, r, 0, 2 * Math.PI)
                    ctx.lineWidth = width
                    ctx.strokeStyle = color
                    ctx.stroke()
                }
                disc(3.5, "#B0000000")
                // Down the lit limb and back up the terminator.
                ctx.beginPath()
                for (var i = 0; i <= 48; ++i) {
                    var a = Math.PI * (i <= 24 ? i : 48 - i) / 24
                    ctx.lineTo(side * (i <= 24 ? 1 : bulge) * r * Math.sin(a),
                               -r * Math.cos(a))
                }
                ctx.fillStyle = ink
                ctx.fill()
                disc(1.5, ink)
            }
        }

        // ---- week ----
        Row {
            objectName: "amberWeek"
            x: layout.px(layout.at.half) - width / 2
            y: layout.px(layout.at.week)

            Repeater {
                model: 7
                FaceText {
                    readonly property int day:
                        (Qt.locale().firstDayOfWeek + index) % 7
                    readonly property bool today: day === layout.model.now.getDay()
                    width: layout.px(layout.at.weekW / 7)
                    height: layout.px(30)
                    visible: today || !layout.ambient
                    text: Qt.locale().dayName(day, Locale.ShortFormat)
                        .substr(0, 2).toUpperCase()
                    font.family: layout.narrow
                    font.weight: Font.Bold
                    px: layout.px(layout.round ? 25 : 28)
                    color: today ? layout.lit : layout.quiet
                }
            }
        }

        // ---- date ----
        LcdText {
            objectName: "amberDay"
            x: layout.px(layout.at.half) - width / 2
            y: layout.px(layout.at.date)
            size: layout.px(layout.at.dateH)
            cells: 2
            text: String(layout.model.now.getDate())
            ink: layout.hot
            ambient: layout.ambient
        }

        FaceText {
            objectName: "amberMonth"
            x: layout.px(layout.at.half) - width / 2
            y: layout.px(layout.at.month)
            width: layout.px(84)
            height: layout.px(layout.round ? 26 : 32)
            text: Qt.locale().monthName(layout.model.now.getMonth(),
                                        Locale.ShortFormat)
                .replace(/\./g, "").toUpperCase()
            font.family: layout.narrow
            font.weight: Font.Bold
            px: layout.px(layout.round ? 24 : 30)
            color: layout.lit
        }

        Repeater {
            model: layout.ambient ? 0 : 2
            Rectangle {
                x: layout.px(layout.at.half + (index ? 45 : -45))
                y: layout.px(layout.at.sideY - 3)
                width: Math.max(1, layout.px(1.5))
                height: layout.px(layout.round ? 55 : 76)
                color: layout.quiet
            }
        }

        // Today's low, and the active hours of today.
        Repeater {
            model: layout.ambient ? 0 : 2

            Item {
                readonly property bool low: index === 0
                readonly property real centre: low ? layout.at.side
                    : 2 * layout.at.half - layout.at.side

                LcdText {
                    objectName: low ? "amberLow" : "amberActive"
                    x: layout.px(parent.centre) - width / 2
                    y: layout.px(layout.at.sideY)
                    size: layout.px(layout.round ? 24 : 28)
                    cells: low ? 3 : 2
                    text: low ? weather.low : layout.model.activeHours < 0
                        ? "--" : String(layout.model.activeHours)
                    ink: layout.lit
                }

                Row {
                    x: layout.px(parent.centre) - width / 2
                    y: layout.px(layout.at.sideY + (layout.round ? 30 : 36))
                    height: layout.px(18)
                    spacing: layout.px(3)

                    LcdText {
                        anchors.verticalCenter: parent.verticalCenter
                        size: layout.px(layout.round ? 15 : 18)
                        text: low ? "\ue908" : "\ue906"
                        ink: layout.lit
                        ghost: "transparent"
                    }

                    FaceText {
                        height: parent.height
                        text: low ? qsTr("LOW") : qsTr("ACTIVE")
                        font.family: layout.narrow
                        font.weight: Font.Bold
                        px: layout.px(14)
                        color: layout.lit
                    }
                }
            }
        }
    }
}
