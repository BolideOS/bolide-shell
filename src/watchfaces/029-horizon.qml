/*
 * Horizon: the time in the sky and one small line on the ground. Everything
 * between them stays free, for wallpapers with their subject in the middle.
 */

import QtQuick 2.12
import org.bolide.ui 1.0
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import "qrc:/qml/faces" as Faces

Item {
    id: face

    readonly property bool round: DeviceSpecs.hasRoundScreen
    readonly property real unit: Math.min(width, height)
    readonly property bool ambient: info.ambient
    readonly property color ink: ambient ? "#8A8A8A" : "#FFFFFF"

    Faces.FaceModel {
        id: info
        history: ""
    }

    // Made by artwork/horizon-digits.
    FontLoader {
        id: digits
        source: "../watchfaces-img/horizon-digits.ttf"
    }

    Faces.FaceText {
        id: clock
        objectName: "horizonClock"
        anchors.horizontalCenter: parent.horizontalCenter
        y: face.height * (face.round ? 0.115 : 0.035)
        // The digits are as high as their font size.
        font.family: digits.name
        font.pixelSize: Math.round(face.unit * (face.round ? 0.18 : 0.225))
        font.weight: Font.Normal
        fontSizeMode: Text.FixedSize
        text: info.hourText + ":" + info.minuteText
        color: face.ink
    }

    Faces.FaceText {
        anchors.left: clock.right
        anchors.leftMargin: face.unit * 0.01
        anchors.bottom: clock.bottom
        width: face.unit * (face.round ? 0.08 : 0.13)
        height: face.unit * 0.075
        text: info.amPmText
        px: face.unit * 0.06
        font.weight: Font.Bold
        color: face.ink
    }

    Row {
        id: ground
        objectName: "horizonGround"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: face.height * (face.round ? 0.075 : 0.025)
        height: face.unit * 0.08
        spacing: face.unit * (face.round ? 0.03 : 0.055)

        Repeater {
            model: 3
            // Date, steps, battery.
            Row {
                readonly property string icon: index === 1 ? "ios-walk"
                    : index === 0 ? ""
                    : info.charging ? "ios-battery-charging" : "ios-battery-full"
                height: ground.height
                spacing: face.unit * 0.01
                // A round screen is narrow down here.
                visible: index === 0 || !face.ambient && !(face.round && index === 2)
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: face.unit * 0.066
                    height: width
                    visible: parent.icon !== ""
                    name: parent.icon
                    color: face.ink
                }
                Faces.FaceText {
                    height: parent.height
                    text: index === 1 ? info.stepsText
                        : index === 2 ? info.batteryText
                        : Qt.formatDate(info.now, "ddd d").toUpperCase()
                    // The width has to follow the size that is drawn.
                    fontSizeMode: Text.FixedSize
                    font.pixelSize: Math.round(Math.min(
                        UiScale.textPx(face.unit * 0.064), face.unit * 0.07))
                    font.weight: Font.Bold
                    color: face.ink
                }
            }
        }
    }
}
