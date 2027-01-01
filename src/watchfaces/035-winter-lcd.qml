/*
 * Winter LCD: a Christmas LCD with the battery as fir trees, a countdown to
 * 25 December, weather and date, a large time wearing a Santa hat, and steps
 * and heart rate. A chosen face colour tints the LCD. Ambient mode shows only
 * the time and date, lit on black.
 */

import QtQuick 2.12
import org.asteroid.utils 1.0
import "qrc:/qml/faces" as Faces
import "qrc:/qml/faces/FaceData.js" as FaceData

Item {
    id: face
    objectName: "winterLcdWatchface"

    property bool round: DeviceSpecs.hasRoundScreen
    readonly property real u: round ? Math.min(width, height) / 360
        : Math.min(width / 320, height / 360)
    readonly property bool ambient: info.ambient
    readonly property color ink: ambient ? "#7F8C76" : "#161B12"
    readonly property color glass: "#ADBDA2"

    // Design units of 320 x 360, or 360 x 360 when round.
    readonly property var at: round ? {
        "treeY": 24, "treeH": 18, "treeStep": 18,
        "rules": [[52, false], [88, true], [124, true], [244, true], [290, false]],
        "days": 60, "daysH": 20, "info": 96, "infoH": 19,
        "time": 140, "timeH": 94, "timeH12": 84, "timeEdge": 326, "amPm": 40,
        "steps": 252, "stepsH": 30, "wordH": 16,
        "bottom": 298, "giftH": 28, "gifts": [104, 228]
    } : {
        "treeY": 14, "treeH": 24, "treeStep": 23,
        "rules": [[46, false], [88, true], [128, true], [254, true], [306, false]],
        "days": 54, "daysH": 26, "info": 96, "infoH": 23,
        "time": 146, "timeH": 98, "timeH12": 88, "timeEdge": 310, "amPm": 14,
        "steps": 262, "stepsH": 36, "wordH": 18,
        "bottom": 314, "giftH": 34, "gifts": [36, 250]
    }

    readonly property int daysLeft: FaceData.daysUntilChristmas(info.now)
    readonly property string date: {
        var day = info.now.getDate()
        var month = FaceData.lcdWord(Qt.locale().monthName(info.now.getMonth(),
                                                           Locale.ShortFormat))
        var format = Qt.locale().dateFormat(Locale.ShortFormat)
        return FaceData.lcdWord(Qt.locale().dayName(info.now.getDay(),
                                                    Locale.ShortFormat)).substr(0, 3)
            + "/" + (format.indexOf("M") < format.indexOf("d")
                     ? month + " " + day : day + " " + month)
    }

    function px(value) {
        return Math.round(value * u)
    }

    Faces.FaceModel {
        id: info
    }

    Faces.FaceWeather {
        id: weather
        model: info
    }

    Rectangle {
        anchors.fill: parent
        visible: !face.ambient
        radius: face.round ? width / 2 : 0
        gradient: Gradient {
            GradientStop { position: 0; color: "#363C33" }
            GradientStop { position: 1; color: "#151812" }
        }
    }

    Item {
        id: sheet
        objectName: "winterSheet"
        anchors.centerIn: parent
        width: face.px(face.round ? 360 : 320)
        height: face.px(360)

        Rectangle {
            visible: !face.ambient
            x: face.px(face.round ? 6 : 5)
            y: x
            width: parent.width - 2 * x
            height: parent.height - 2 * y
            radius: face.round ? width / 2 : face.px(26)
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.lighter(face.glass, 1.08) }
                GradientStop { position: 1; color: Qt.darker(face.glass, 1.08) }
            }
        }

        // The printed rules between the rows.
        Canvas {
            anchors.fill: parent
            visible: !face.ambient
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                ctx.fillStyle = "#161B12"
                var thick = Math.max(1, face.px(2))
                face.at.rules.forEach(function(rule) {
                    var y = face.px(rule[0])
                    var half = width / 2 - face.px(18)
                    if (face.round) {
                        var from = rule[0] - 180
                        half = face.px(Math.sqrt(174 * 174 - from * from) - 12)
                    }
                    var step = rule[1] ? face.px(8) : 2 * half
                    for (var x = width / 2 - half; x < width / 2 + half - 1; x += step)
                        ctx.fillRect(x, y, rule[1] ? face.px(5) : step, thick)
                })
            }
        }

        // ---- battery as a row of fir trees ----
        Row {
            objectName: "winterTrees"
            visible: !face.ambient
            x: sheet.width / 2 - width / 2
            y: face.px(face.at.treeY)
            spacing: face.px(face.at.treeStep - face.at.treeH)

            Repeater {
                model: 5

                Faces.LcdText {
                    readonly property bool lit:
                        info.batteryKnown && index < Math.ceil(info.batteryLevel / 20)
                    size: face.px(face.at.treeH)
                    text: "\ue900"
                    ink: lit ? face.ink : Qt.rgba(face.ink.r, face.ink.g, face.ink.b, 0.14)
                    panel: true
                    ghost: "transparent"
                }
            }

            Item {
                width: face.px(8)
                height: 1
            }

            Faces.LcdText {
                objectName: "winterBattery"
                y: face.px(1)
                size: face.px(face.at.treeH - 2)
                cells: 4
                text: (info.batteryKnown ? info.batteryLevel : "--") + "%"
                ink: face.ink
                panel: true
            }
        }

        // ---- countdown between two snowflakes ----
        Faces.LcdText {
            id: countdown
            objectName: "winterCountdown"
            visible: !face.ambient
            x: sheet.width / 2 - width / 2
            y: face.px(face.at.days)
            size: face.px(face.daysLeft === 0 ? face.at.daysH - 2 : face.at.daysH)
            text: FaceData.lcdWord(face.daysLeft === 0 ? qsTr("MERRY CHRISTMAS")
                  : face.daysLeft === 1 ? qsTr("1 DAY LEFT")
                  : qsTr("%1 DAYS LEFT").arg(face.daysLeft))
            ink: face.ink
            panel: true
        }

        Repeater {
            model: face.ambient || face.daysLeft === 0 ? 0 : 2

            Faces.LcdText {
                x: index === 0 ? countdown.x - width - face.px(9)
                               : countdown.x + countdown.width + face.px(9)
                y: countdown.y + countdown.height / 2 - height / 2
                size: face.px(face.at.daysH - 4)
                text: "\ue901"
                ink: face.ink
                panel: true
                ghost: "transparent"
            }
        }

        // ---- weather, weekday and date ----
        Faces.LcdText {
            objectName: "winterInfo"
            x: sheet.width / 2 - width / 2
            y: face.px(face.ambient ? 180 - face.at.timeH / 2 - face.at.infoH - 16
                                    : face.at.info)
            size: face.px(face.at.infoH)
            text: face.ambient ? face.date
                : weather.glyph + weather.high + "/" + face.date
            ink: face.ink
            panel: true
            ambient: face.ambient
        }

        // ---- time ----
        Faces.LcdText {
            id: time
            objectName: "winterTime"
            // With AM/PM at its side the 12 hour time moves to the right.
            x: info.twelveHour ? face.px(face.at.timeEdge) - width
                               : sheet.width / 2 - width / 2
            y: face.px(face.ambient ? 180 - face.at.timeH / 2
                : face.at.time + (info.twelveHour
                                  ? (face.at.timeH - face.at.timeH12) / 2 : 0))
            size: face.px(info.twelveHour ? face.at.timeH12 : face.at.timeH)
            cells: 5
            text: info.hourText + ":" + info.minuteText
            ink: face.ink
            panel: true
            ambient: face.ambient
        }

        Faces.LcdText {
            objectName: "winterAmPm"
            x: face.px(face.at.amPm)
            y: time.y + time.height - height
            size: face.px(18)
            text: info.twelveHour ? (info.hours < 12 ? "AM" : "PM") : ""
            ink: face.ink
            panel: true
            ambient: face.ambient
        }

        // The hat sits on the top corner of the first lit digit.
        Faces.LcdText {
            readonly property real corner: time.x
                + (time.cells - time.text.length) * 0.66 * time.size
                + (time.text.charAt(0) === "1" ? 0.54 : 0.1) * time.size
            visible: !face.ambient
            x: corner - 0.4 * size
            y: time.y - 0.5 * size
            size: face.px(46)
            rotation: -14
            text: "\ue902"
            ink: face.ink
            panel: true
            ghost: "transparent"
            outline: face.glass
        }

        // ---- steps and the reindeer ----
        Row {
            objectName: "winterStepsRow"
            visible: !face.ambient
            x: sheet.width / 2 - width / 2
            y: face.px(face.at.steps)
            spacing: face.px(10)

            Faces.LcdText {
                y: face.px(face.at.stepsH - face.at.wordH)
                size: face.px(face.at.wordH)
                text: FaceData.lcdWord(qsTr("STEPS"))
                ink: face.ink
                panel: true
            }

            Faces.LcdText {
                objectName: "winterSteps"
                size: face.px(face.at.stepsH)
                cells: 5
                text: info.stepsKnown ? String(info.steps) : "--"
                ink: face.ink
                panel: true
            }

            Faces.LcdText {
                size: face.px(face.at.stepsH)
                text: "\ue903"
                ink: face.ink
                panel: true
                ghost: "transparent"
            }
        }

        // ---- gifts and heart rate ----
        Repeater {
            model: face.ambient ? 0 : 2

            Faces.LcdText {
                x: face.px(face.at.gifts[index])
                y: face.px(face.at.bottom)
                size: face.px(face.at.giftH)
                text: "\ue904"
                ink: face.ink
                panel: true
                ghost: "transparent"
            }
        }

        Row {
            visible: !face.ambient
            x: sheet.width / 2 - width / 2
            y: face.px(face.at.bottom)
            spacing: face.px(7)

            Faces.LcdText {
                y: face.px(face.at.giftH - face.at.wordH) / 2
                size: face.px(face.at.wordH)
                text: "\ue905"
                ink: face.ink
                panel: true
                ghost: "transparent"
            }

            Faces.LcdText {
                objectName: "winterHeart"
                size: face.px(face.at.giftH)
                cells: 3
                text: info.heartText
                ink: face.ink
                panel: true
            }
        }
    }
}
