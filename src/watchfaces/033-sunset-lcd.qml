/*
 * Sunset: an orange back-lit LCD with slanted segments in a dark bezel. Date
 * and battery on top, a huge time, then the weekday with steps and today's
 * weather beside a step goal dial. A chosen face colour becomes the back
 * light. Ambient mode shows only the time and date, lit on black.
 */

import QtQuick 2.12
import org.asteroid.utils 1.0
import "qrc:/qml" as Shell
import "qrc:/qml/faces" as Faces
import "qrc:/qml/faces/FaceData.js" as FaceData

Item {
    id: face
    objectName: "sunsetLcdWatchface"

    property bool round: DeviceSpecs.hasRoundScreen
    readonly property real u: round ? Math.min(width, height) / 360
        : Math.min(width / 320, height / 360)
    readonly property bool ambient: info.ambient
    readonly property color ink: ambient ? "#B8681C" : "#1E0E02"
    // The back light; the shell tints white, so a chosen colour starts there.
    readonly property color lamp: colors.plain ? "#FF9526" : "#FFFFFF"
    readonly property real goal: info.stepsKnown
        ? FaceData.clamp01(info.steps / info.stepGoal) : 0
    readonly property string weekday:
        Qt.locale().dayName(info.now.getDay(), Locale.ShortFormat)

    // Design units of 320 x 360, or 360 x 360 when round. Windows are
    // [x, y, width, height, radius].
    readonly property var at: round ? {
        "windows": [[82, 34, 112, 70, 14], [200, 34, 80, 70, 14],
                    [14, 110, 332, 146, 20], [78, 260, 142, 72, 14],
                    [222, 250, 76, 76, 38]],
        "dateX": 138, "dateY": 64, "dateH": 30, "captionY": 40,
        "batteryX": 240, "batteryY": 66, "batteryH": 26,
        "left": 40, "right": 320, "rowY": 120, "time": 148, "timeH": 98,
        "box": [85, 273, 52, 46], "boxH": 24, "statX": 141, "statEdge": 214,
        "statY": 272, "statH": 19, "dial": [260, 288, 30]
    } : {
        "windows": [[6, 6, 194, 84, 14], [206, 6, 108, 84, 14],
                    [6, 96, 308, 160, 16], [6, 262, 200, 92, 14],
                    [214, 258, 100, 100, 50]],
        "dateX": 103, "dateY": 34, "dateH": 46, "captionY": 11,
        "batteryX": 260, "batteryY": 42, "batteryH": 34,
        "left": 20, "right": 300, "rowY": 107, "time": 142, "timeH": 96,
        "box": [14, 282, 72, 50], "boxH": 28, "statX": 92, "statEdge": 198,
        "statY": 280, "statH": 22, "dial": [264, 308, 40]
    }

    function px(value) {
        return Math.round(value * u)
    }

    Shell.FaceColors { id: colors }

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
            GradientStop { position: 0; color: "#3B271A" }
            GradientStop { position: 1; color: "#140C07" }
        }
    }

    Item {
        id: sheet
        objectName: "sunsetSheet"
        anchors.centerIn: parent
        width: face.px(face.round ? 360 : 320)
        height: face.px(360)

        Repeater {
            model: face.ambient ? [] : face.at.windows

            Rectangle {
                x: face.px(modelData[0])
                y: face.px(modelData[1])
                width: face.px(modelData[2])
                height: face.px(modelData[3])
                radius: face.px(modelData[4])
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.lighter(face.lamp, 1.08) }
                    GradientStop { position: 1; color: Qt.darker(face.lamp, 1.12) }
                }
            }
        }

        // ---- date and battery ----
        Faces.FaceText {
            visible: !face.ambient
            x: face.px(face.at.dateX) - width / 2
            y: face.px(face.at.captionY)
            width: face.px(90)
            height: face.px(18)
            text: qsTr("DATE")
            style: Text.Normal
            font.weight: Font.Bold
            px: face.px(14)
            color: face.ink
        }

        Faces.LcdText {
            objectName: "sunsetDate"
            // Ambient keeps the date close over the time.
            x: (face.ambient ? sheet.width / 2 : face.px(face.at.dateX)) - width / 2
            y: face.px(face.ambient ? face.at.time - face.at.dateH - 18
                                    : face.at.dateY)
            size: face.px(face.at.dateH)
            text: FaceData.dayMonth(info.now,
                                    Qt.locale().dateFormat(Locale.ShortFormat))
            ink: face.ink
            panel: true
            slant: true
            ambient: face.ambient
        }

        Faces.LcdText {
            visible: !face.ambient
            x: face.px(face.at.batteryX) - width / 2
            y: face.px(face.at.captionY)
            size: face.px(20)
            text: "\ue907"
            ink: face.ink
            panel: true
            ghost: "transparent"
        }

        Faces.LcdText {
            objectName: "sunsetBattery"
            visible: !face.ambient
            x: face.px(face.at.batteryX) - width / 2
            y: face.px(face.at.batteryY)
            size: face.px(face.at.batteryH)
            cells: 3
            text: info.batteryKnown ? info.batteryText : "--"
            ink: face.ink
            panel: true
            slant: true
        }

        // ---- time ----
        Faces.LcdText {
            objectName: "sunsetMode"
            visible: info.twelveHour || !face.ambient
            x: face.px(face.at.left)
            y: face.px(face.at.rowY)
            size: face.px(22)
            text: info.twelveHour ? (info.hours < 12 ? "AM" : "PM") : "24H"
            ink: face.ink
            panel: true
            ambient: face.ambient
        }

        Row {
            visible: !face.ambient
            x: face.px(face.at.right) - width
            y: face.px(face.at.rowY)
            spacing: face.px(5)

            Faces.LcdText {
                size: face.px(20)
                text: "\ue905"
                ink: face.ink
                panel: true
                ghost: "transparent"
            }

            Faces.LcdText {
                objectName: "sunsetHeart"
                size: face.px(22)
                cells: 3
                text: info.heartText
                ink: face.ink
                panel: true
                slant: true
            }
        }

        Faces.LcdText {
            objectName: "sunsetTime"
            x: sheet.width / 2 - width / 2
            y: face.px(face.at.time)
            size: face.px(face.at.timeH)
            cells: 5
            text: info.hourText + ":" + info.minuteText
            ink: face.ink
            panel: true
            slant: true
            ambient: face.ambient
        }

        // ---- weekday, steps and weather ----
        Rectangle {
            visible: !face.ambient
            x: face.px(face.at.box[0])
            y: face.px(face.at.box[1])
            width: face.px(face.at.box[2])
            height: face.px(face.at.box[3])
            radius: face.px(5)
            color: "transparent"
            border.color: face.ink
            border.width: Math.max(1, face.px(3))

            Faces.LcdText {
                objectName: "sunsetWeekday"
                anchors.centerIn: parent
                size: face.px(face.at.boxH)
                text: FaceData.lcdWord(face.weekday).substr(0, 3)
                ink: face.ink
                panel: true
            }
        }

        Repeater {
            model: face.ambient ? 0 : 2

            Item {
                readonly property bool steps: index === 0
                y: face.px(face.at.statY + index * (face.at.statH + 12))

                Faces.LcdText {
                    x: face.px(face.at.statX)
                    size: face.px(face.round ? 16 : 20)
                    visible: !face.round || parent.steps
                    text: parent.steps ? "\ue906" : "\ue908"
                    ink: face.ink
                    panel: true
                    ghost: "transparent"
                }

                Faces.LcdText {
                    objectName: parent.steps ? "sunsetSteps" : "sunsetWeather"
                    x: face.px(face.at.statEdge) - width
                    size: face.px(face.at.statH)
                    cells: parent.steps ? 4 : 0
                    text: !parent.steps ? weather.high + "/" + weather.low
                        : info.stepsKnown ? String(info.steps) : "--"
                    ink: face.ink
                    panel: true
                    slant: true
                }
            }
        }

        // ---- step goal dial ----
        Item {
            id: dial
            objectName: "sunsetDial"
            readonly property real radius: face.px(face.at.dial[2])
            visible: !face.ambient
            x: face.px(face.at.dial[0])
            y: face.px(face.at.dial[1])

            Repeater {
                model: 12

                Rectangle {
                    readonly property real angle: index * Math.PI / 6
                    readonly property bool on: index < Math.round(face.goal * 12)
                    x: dial.radius * Math.sin(angle) - width / 2
                    y: -dial.radius * Math.cos(angle) - height / 2
                    width: dial.radius * 0.24
                    height: dial.radius * 0.3
                    rotation: index * 30
                    color: on ? face.ink : Qt.rgba(face.ink.r, face.ink.g,
                                                   face.ink.b, 0.14)
                    antialiasing: true
                }
            }

            Faces.LcdText {
                x: -width / 2
                y: -height - face.px(1)
                size: dial.radius * 0.44
                text: "\ue906"
                ink: face.ink
                panel: true
                ghost: "transparent"
            }

            Faces.LcdText {
                objectName: "sunsetGoal"
                x: -width / 2
                y: face.px(3)
                size: dial.radius * 0.46
                cells: 3
                text: info.stepsKnown
                    ? Math.round(face.goal * 100) + "%" : "--"
                ink: face.ink
                panel: true
            }
        }
    }
}
