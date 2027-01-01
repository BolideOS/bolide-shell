/*
 * Dual dial: a grey LCD in a dark metal body with date, week number, time and
 * week, a strip with steps and heart rate, and dials for battery and active
 * hours on both sides of the weather. A chosen face colour tints the LCD.
 * Ambient mode shows only the time and date, lit on black.
 */

import QtQuick 2.12
import org.bolide.ui 1.0
import org.asteroid.utils 1.0
import "qrc:/qml/faces" as Faces
import "qrc:/qml/faces/FaceData.js" as FaceData

Item {
    id: face
    objectName: "dualDialWatchface"

    property bool round: DeviceSpecs.hasRoundScreen
    readonly property real u: round ? Math.min(width, height) / 360
        : Math.min(width / 320, height / 360)
    readonly property bool ambient: info.ambient
    readonly property color ink: ambient ? "#9A9A9A" : "#15181A"
    readonly property color glass: "#B9BFC1"
    readonly property string narrow: UiScale.fontFamily || "Roboto Condensed"

    // Design units of 320 x 360, or 360 x 360 when round.
    readonly property var at: round ? {
        "dateTag": 88, "date": 124, "row": 43, "rowH": 22, "amPm": 211,
        "weekTag": 228, "weekEdge": 283, "time": 76, "timeH": 90,
        "days": 172, "daysW": 296, "strip": [30, 210, 300, 32],
        "walker": 48, "steps": 72, "bpm": 190, "heartEdge": 288,
        "statH": 22, "dials": [112, 248], "dialY": 292, "dialR": 43,
        "weather": [158, 250, 44, 84], "weatherH": [20, 17, 15]
    } : {
        "dateTag": 14, "date": 59, "row": 16, "rowH": 28, "amPm": 190,
        "weekTag": 228, "weekEdge": 306, "time": 58, "timeH": 100,
        "days": 168, "daysW": 302, "strip": [6, 214, 308, 36],
        "walker": 16, "steps": 44, "bpm": 176, "heartEdge": 280,
        "statH": 26, "dials": [57, 263], "dialY": 304, "dialR": 51,
        "weather": [112, 256, 96, 98], "weatherH": [28, 26, 19]
    }

    function px(value) {
        return Math.round(value * u)
    }

    Faces.FaceModel {
        id: info
        history: "steps"
    }

    Faces.FaceWeather {
        id: weather
        model: info
    }

    // The metal body.
    Rectangle {
        anchors.fill: parent
        visible: !face.ambient
        radius: face.round ? width / 2 : 0
        gradient: Gradient {
            GradientStop { position: 0; color: "#4A4D50" }
            GradientStop { position: 0.55; color: "#121314" }
            GradientStop { position: 1; color: "#303234" }
        }
    }

    Item {
        id: sheet
        objectName: "dualDialSheet"
        anchors.centerIn: parent
        // Ambient moves the lone time to the middle.
        anchors.verticalCenterOffset: face.ambient
            ? face.px(180 - face.at.time - face.at.timeH / 2) : 0
        width: face.px(face.round ? 360 : 320)
        height: face.px(360)

        // The main LCD; on a round screen the top of the circle.
        Rectangle {
            visible: !face.ambient && !face.round
            x: face.px(6)
            y: face.px(6)
            width: face.px(308)
            height: face.px(204)
            radius: face.px(18)
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.lighter(face.glass, 1.08) }
                GradientStop { position: 1; color: Qt.darker(face.glass, 1.1) }
            }
        }

        Item {
            visible: !face.ambient && face.round
            width: parent.width
            height: face.px(204)
            clip: true

            Rectangle {
                x: face.px(8)
                y: face.px(8)
                width: face.px(344)
                height: width
                radius: width / 2
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.lighter(face.glass, 1.08) }
                    GradientStop { position: 0.6; color: Qt.darker(face.glass, 1.1) }
                }
            }
        }

        // ---- date and week number ----
        Repeater {
            model: face.ambient ? 0 : 2

            Rectangle {
                readonly property bool date: index === 0
                x: face.px(date ? face.at.dateTag : face.at.weekTag)
                y: face.px(face.at.row + face.at.rowH / 2) - height / 2
                width: face.px(date ? (face.round ? 32 : 40) : (face.round ? 22 : 30))
                height: face.px(face.round ? 14 : 17)
                radius: face.px(3)
                color: face.ink

                Faces.FaceText {
                    anchors.fill: parent
                    text: parent.date ? qsTr("DATE") : qsTr("WK")
                    style: Text.Normal
                    font.family: face.narrow
                    font.weight: Font.Bold
                    px: face.px(face.round ? 12 : 14)
                    color: face.glass
                }
            }
        }

        Faces.LcdText {
            objectName: "dualDialDate"
            // Ambient keeps the date centred over the time.
            x: face.ambient ? sheet.width / 2 - width / 2 : face.px(face.at.date)
            y: face.px(face.ambient ? face.at.time - face.at.rowH - 14
                                    : face.at.row)
            size: face.px(face.at.rowH)
            text: FaceData.dayMonth(info.now,
                                    Qt.locale().dateFormat(Locale.ShortFormat))
            ink: face.ink
            panel: true
            ambient: face.ambient
        }

        Faces.LcdText {
            objectName: "dualDialAmPm"
            x: face.px(face.ambient ? (face.round ? 326 : 296) : face.at.amPm)
                - width / 2
            y: face.px(face.ambient ? face.at.time - 22
                                    : face.at.row + (face.round ? 4 : 5))
            size: face.px(face.round ? 16 : 19)
            text: info.twelveHour ? (info.hours < 12 ? "AM" : "PM") : ""
            ink: face.ink
            panel: true
            ambient: face.ambient
        }

        Faces.LcdText {
            objectName: "dualDialWeek"
            visible: !face.ambient
            x: face.px(face.at.weekEdge) - width
            y: face.px(face.at.row)
            size: face.px(face.at.rowH)
            text: FaceData.pad2(FaceData.isoWeek(info.now))
            ink: face.ink
            panel: true
        }

        Faces.LcdText {
            objectName: "dualDialTime"
            x: sheet.width / 2 - width / 2
            y: face.px(face.at.time)
            size: face.px(face.at.timeH)
            cells: 5
            text: info.hourText + ":" + info.minuteText
            ink: face.ink
            panel: true
            ambient: face.ambient
        }

        // ---- week ----
        Row {
            objectName: "dualDialWeekdays"
            visible: !face.ambient
            x: sheet.width / 2 - width / 2
            y: face.px(face.at.days)

            Repeater {
                model: 7

                Item {
                    readonly property int day:
                        (Qt.locale().firstDayOfWeek + index) % 7
                    readonly property bool today: day === info.now.getDay()
                    width: face.px(face.at.daysW / 7)
                    height: face.px(28)

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: face.px(1)
                        visible: parent.today
                        radius: face.px(3)
                        color: face.ink
                    }

                    Faces.FaceText {
                        anchors.fill: parent
                        text: Qt.locale().dayName(parent.day, Locale.ShortFormat)
                            .replace(/\./g, "").substr(0, 3).toUpperCase()
                        style: Text.Normal
                        font.family: face.narrow
                        font.weight: Font.Bold
                        px: face.px(19)
                        color: parent.today ? face.glass : face.ink
                    }
                }
            }
        }

        // ---- steps and heart rate ----
        Item {
            visible: !face.ambient

            Rectangle {
                x: face.px(face.at.strip[0])
                y: face.px(face.at.strip[1])
                width: face.px(face.at.strip[2])
                height: face.px(face.at.strip[3])
                radius: face.px(9)
                color: face.glass
            }

            Faces.LcdText {
                x: face.px(face.at.walker)
                y: face.px(face.at.strip[1] + face.at.strip[3] / 2) - height / 2
                size: face.px(face.at.statH - 2)
                text: "\ue906"
                ink: face.ink
                panel: true
                ghost: "transparent"
            }

            Faces.LcdText {
                objectName: "dualDialSteps"
                x: face.px(face.at.steps)
                y: face.px(face.at.strip[1] + face.at.strip[3] / 2) - height / 2
                size: face.px(face.at.statH)
                cells: 5
                text: info.stepsKnown ? String(info.steps) : "--"
                ink: face.ink
                panel: true
            }

            Rectangle {
                x: face.px(face.at.bpm)
                y: face.px(face.at.strip[1] + face.at.strip[3] / 2) - height / 2
                width: face.px(face.round ? 32 : 40)
                height: face.px(face.round ? 14 : 17)
                radius: face.px(3)
                color: face.ink

                Faces.FaceText {
                    anchors.fill: parent
                    text: qsTr("BPM")
                    style: Text.Normal
                    font.family: face.narrow
                    font.weight: Font.Bold
                    px: face.px(face.round ? 12 : 14)
                    color: face.glass
                }
            }

            Faces.LcdText {
                objectName: "dualDialHeart"
                x: face.px(face.at.heartEdge) - width
                y: face.px(face.at.strip[1] + face.at.strip[3] / 2) - height / 2
                size: face.px(face.at.statH)
                cells: 3
                text: info.heartText
                ink: face.ink
                panel: true
            }

            Faces.LcdText {
                x: face.px(face.at.heartEdge + 5)
                y: face.px(face.at.strip[1] + face.at.strip[3] / 2) - height / 2
                size: face.px(face.at.statH - 6)
                text: "\ue905"
                ink: face.ink
                panel: true
                ghost: "transparent"
            }
        }

        // ---- battery and active hours ----
        Repeater {
            model: face.ambient ? 0 : 2

            Item {
                id: dial
                readonly property bool battery: index === 0
                readonly property bool known: battery ? info.batteryKnown
                    : info.activeHours >= 0
                readonly property real level: !known ? 0 : FaceData.clamp01(
                    battery ? info.batteryLevel / 100
                            : info.activeHours / FaceData.ACTIVE_HOURS_GOAL)
                readonly property real radius: face.px(face.at.dialR)
                objectName: battery ? "dualDialBattery" : "dualDialActive"
                x: face.px(face.at.dials[index])
                y: face.px(face.at.dialY)

                Rectangle {
                    x: -dial.radius
                    y: -dial.radius
                    width: 2 * dial.radius
                    height: width
                    radius: width / 2
                    border.width: face.px(4)
                    border.color: "#6A6F72"
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.lighter(face.glass, 1.08) }
                        GradientStop { position: 1; color: Qt.darker(face.glass, 1.1) }
                    }
                }

                // Three quarters of a ring, open at the bottom.
                Repeater {
                    model: 20

                    Rectangle {
                        readonly property real angle: (135 + index * 270 / 19) * Math.PI / 180
                        x: dial.radius * 0.76 * Math.cos(angle) - width / 2
                        y: dial.radius * 0.76 * Math.sin(angle) - height / 2
                        width: dial.radius * 0.18
                        height: Math.max(1, dial.radius * 0.07)
                        rotation: 135 + index * 270 / 19
                        antialiasing: true
                        color: index < Math.round(dial.level * 20) ? face.ink
                            : Qt.rgba(face.ink.r, face.ink.g, face.ink.b, 0.14)
                    }
                }

                Faces.FaceText {
                    x: -width / 2
                    y: -dial.radius * 0.52 - height / 2
                    width: dial.radius
                    height: face.px(15)
                    text: dial.battery ? qsTr("BAT") : qsTr("ACT")
                    style: Text.Normal
                    font.family: face.narrow
                    font.weight: Font.Bold
                    px: face.px(face.round ? 12 : 14)
                    color: face.ink
                }

                Faces.LcdText {
                    objectName: dial.battery ? "dualDialBatteryValue" : "dualDialActiveValue"
                    x: -width / 2
                    y: -height / 2 + face.px(1)
                    size: dial.radius * 0.54
                    cells: dial.battery ? 3 : 2
                    text: !dial.known ? "--" : String(dial.battery
                        ? info.batteryLevel : info.activeHours)
                    ink: face.ink
                    panel: true
                }

                Faces.LcdText {
                    x: -width / 2
                    y: dial.radius * 0.4
                    size: dial.radius * 0.26
                    text: dial.battery ? "%" : "/" + FaceData.ACTIVE_HOURS_GOAL
                    ink: face.ink
                    panel: true
                    ghost: "transparent"
                }
            }
        }

        // ---- weather ----
        Item {
            visible: !face.ambient

            Rectangle {
                x: face.px(face.at.weather[0])
                y: face.px(face.at.weather[1])
                width: face.px(face.at.weather[2])
                height: face.px(face.at.weather[3])
                radius: face.px(10)
                color: face.glass
            }

            Column {
                x: face.px(face.at.weather[0] + face.at.weather[2] / 2) - width / 2
                y: face.px(face.at.weather[1] + face.at.weather[3] / 2) - height / 2
                spacing: face.px(face.round ? 5 : 7)

                Faces.LcdText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    size: face.px(face.at.weatherH[0])
                    text: weather.glyph
                    ink: face.ink
                    panel: true
                    ghost: "transparent"
                }

                Faces.LcdText {
                    objectName: "dualDialHigh"
                    anchors.horizontalCenter: parent.horizontalCenter
                    size: face.px(face.at.weatherH[1])
                    text: weather.high
                    ink: face.ink
                    panel: true
                }

                Faces.LcdText {
                    objectName: "dualDialLow"
                    anchors.horizontalCenter: parent.horizontalCenter
                    size: face.px(face.at.weatherH[2])
                    text: weather.low
                    ink: face.ink
                    panel: true
                }
            }
        }
    }
}
