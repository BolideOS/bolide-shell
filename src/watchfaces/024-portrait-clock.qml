/*
 * Portrait Clock: a big clock along the bottom and one line of numbers at the
 * top. The middle stays free, so a face in the wallpaper is not covered.
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import "qrc:/qml/faces" as Faces

Item {
    id: face

    readonly property bool round: DeviceSpecs.hasRoundScreen
    readonly property real unit: Math.min(width, height)
    readonly property bool ambient: info.ambient
    readonly property color accent: "#5AA9FF"

    Faces.FaceModel {
        id: info
        history: ""
    }

    Item {
        anchors.centerIn: parent
        width: face.round ? face.unit * 0.66 : face.width * 0.90
        height: face.round ? face.unit * 0.80 : face.height * 0.93

        Row {
            id: numbers
            anchors.horizontalCenter: parent.horizontalCenter
            height: face.unit * 0.085
            spacing: face.unit * (face.round ? 0.02 : 0.045)
            visible: !face.ambient

            Repeater {
                model: [
                    { "icon": "ios-walk", "text": info.stepsText },
                    { "icon": "ios-heart", "text": info.heartText },
                    { "icon": info.charging ? "ios-battery-charging"
                                            : "ios-battery-full",
                      "text": info.batteryText }
                ]
                Row {
                    height: numbers.height
                    spacing: face.unit * 0.012
                    opacity: index === 1 && info.heartStale ? 0.7 : 1
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: face.unit * 0.07
                        height: width
                        name: modelData.icon
                        color: "#FFFFFF"
                    }
                    Faces.FaceText {
                        height: parent.height
                        text: modelData.text
                        fontSizeMode: Text.VerticalFit
                        px: face.unit * 0.068
                        font.weight: Font.Bold
                        color: "#FFFFFF"
                    }
                }
            }
        }

        Faces.FaceText {
            id: clock
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -height * 0.06
            width: parent.width * (face.round ? 0.86 : 0.72)
            height: face.unit * 0.23
            textFormat: Text.StyledText
            text: info.hourText + "<font color=\""
                + (face.ambient ? "#8A8A8A" : face.accent) + "\">:</font>"
                + info.minuteText
            px: face.unit * 0.25
            font.weight: Font.Bold
            color: face.ambient ? "#8A8A8A" : "#FFFFFF"
        }
        Faces.FaceText {
            anchors.left: parent.left
            anchors.verticalCenter: clock.verticalCenter
            width: parent.width * 0.14
            height: face.unit * 0.15
            visible: !face.round
            maximumLineCount: 2
            text: Qt.formatDate(info.now, "ddd").toUpperCase()
                + "\n" + info.now.getDate()
            px: face.unit * 0.06
            font.weight: Font.Bold
            color: face.ambient ? "#6A6A6A" : face.accent
        }
        Faces.FaceText {
            anchors.right: parent.right
            anchors.verticalCenter: clock.verticalCenter
            width: parent.width * 0.14
            height: face.unit * 0.08
            visible: !face.round
            text: info.amPmText
            px: face.unit * 0.06
            font.weight: Font.Bold
            color: face.ambient ? "#6A6A6A" : face.accent
        }
    }
}
