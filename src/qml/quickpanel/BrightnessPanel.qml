import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import "Brightness.js" as Brightness

/*
 * Full-screen brightness control. The left half is darker, the right half
 * brighter, so it also works on a screen that cannot be read. A level only
 * counts once it is swiped away: if the screen turns off first, a darker level
 * than before is undone.
 */
Rectangle {
    id: root
    objectName: "brightnessPanel"

    // Anything with a writable `brightness` in percent.
    property var display: null
    property int openedLevel: 0
    property int level: 0
    property bool ready: false

    signal closed()

    color: Theme.appCenterColor

    function change(direction) {
        var next = Brightness.step(level, direction)
        if (next === level)
            return
        level = next
        display.brightness = next
    }

    function confirm() {
        closed()
    }

    function abandon() {
        if (ready && level < openedLevel)
            display.brightness = openedLevel
        closed()
    }

    onDisplayChanged: {
        if (!display || ready)
            return
        openedLevel = display.brightness
        level = openedLevel
        ready = true
    }

    Label {
        id: title
        anchors {
            top: parent.top
            topMargin: DeviceSpecs.hasRoundScreen ? Dims.h(9) : Dims.h(4)
            horizontalCenter: parent.horizontalCenter
        }
        //% "Brightness"
        text: qsTr("Brightness")
        font.pixelSize: UiScale.textPx(Dims.l(5.5))
        font.family: Theme.fontFamily
    }

    Label {
        id: value
        objectName: "brightnessValue"
        anchors {
            top: title.bottom
            horizontalCenter: parent.horizontalCenter
        }
        text: root.level + "%"
        font.pixelSize: UiScale.textPx(Dims.l(11))
        font.family: Theme.fontFamily
    }

    Item {
        id: buttons
        anchors {
            top: value.bottom
            topMargin: Dims.h(1)
            left: parent.left
            right: parent.right
        }
        height: Math.min(root.width, root.height) * 0.3

        Repeater {
            model: [
                { "name": "brightnessDarker", "icon": "ios-remove", "at": 0.27 },
                { "name": "brightnessBrighter", "icon": "ios-add", "at": 0.73 }
            ]

            delegate: Rectangle {
                readonly property bool pressed:
                    area.pressed && !area.swiping
                    && (area.startX < root.width / 2) === (modelData.at < 0.5)

                objectName: modelData.name
                x: buttons.width * modelData.at - width / 2
                width: buttons.height
                height: width
                radius: width / 2
                color: pressed ? "#c8c8c8" : "#f0f0f0"

                Icon {
                    anchors.centerIn: parent
                    width: parent.width * 0.6
                    height: width
                    name: modelData.icon
                    color: "#161616"
                }
            }
        }
    }

    Column {
        anchors {
            top: buttons.bottom
            topMargin: Dims.h(2)
            horizontalCenter: parent.horizontalCenter
        }
        width: parent.width * (DeviceSpecs.hasRoundScreen ? 0.7 : 0.92)

        Label {
            width: parent.width
            //% "Swipe to keep"
            text: qsTr("Swipe to keep")
            font.pixelSize: UiScale.textPx(Dims.l(5.5))
            font.family: Theme.fontFamily
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }

        Label {
            width: parent.width
            //% "Too dim? Turn the screen on 3 times."
            text: qsTr("Too dim? Turn the screen on 3 times.")
            font.pixelSize: UiScale.textPx(Dims.l(4.2))
            font.family: Theme.fontFamily
            color: Theme.textSecondary
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
    }

    MouseArea {
        id: area
        objectName: "brightnessTouchArea"
        anchors.fill: parent
        preventStealing: true

        property real startX: 0
        property real startY: 0
        property bool swiping: false

        function moved(mouse) {
            return Math.max(Math.abs(mouse.x - startX),
                            Math.abs(mouse.y - startY))
        }

        onPressed: {
            startX = mouse.x
            startY = mouse.y
            swiping = false
        }
        onPositionChanged: {
            if (moved(mouse) > width * 0.2)
                swiping = true
        }
        onReleased: {
            if (swiping || moved(mouse) > width * 0.2)
                root.confirm()
            else
                root.change(startX < width / 2 ? -1 : 1)
        }
        onCanceled: swiping = false
    }
}
