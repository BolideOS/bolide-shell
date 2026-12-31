import QtQuick 2.9
import QtGraphicalEffects 1.0
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import Nemo.Configuration 1.0
import Nemo.Time 1.0
import ".."
import "../Wallpaper.js" as Wallpaper

// The colour of the white parts of every watchface, shown on the current one:
// one colour, or two with a gradient in between.
Item {
    id: root

    readonly property bool watchfacePreview: true
    readonly property var choices: [
        {name: qsTr("White"), color: "#FFFFFF"},
        {name: qsTr("Sky"), color: "#6EC1FF"},
        {name: qsTr("Mint"), color: "#5FE3C0"},
        {name: qsTr("Green"), color: "#7DE36B"},
        {name: qsTr("Yellow"), color: "#FFD84D"},
        {name: qsTr("Orange"), color: "#FF9A3C"},
        {name: qsTr("Red"), color: "#FF5C50"},
        {name: qsTr("Pink"), color: "#FF8AC4"},
        {name: qsTr("Violet"), color: "#B99BFF"}
    ]
    // Laid out as the gradient runs, with outwards in the middle.
    readonly property var directions: [
        "nw", "n", "ne", "w", "radial", "e", "sw", "s", "se"
    ]
    // What the grid of nine sets: "first", "second" or "direction".
    property string editing: "first"

    FaceColors {
        id: colors
        objectName: "faceColors"
        onGradientChanged: if (!gradient && root.editing === "direction")
            root.editing = "second"
    }
    ConfigurationValue {
        id: watchface
        key: "/desktop/bolide/watchface"
        defaultValue: "file:///usr/share/bolide-launcher/watchfaces/000-default-digital.qml"
    }
    ConfigurationValue {
        id: wallpaper
        key: "/desktop/bolide/background-filename"
        defaultValue: Wallpaper.defaultSource(Wallpaper.shellRoot)
    }
    ConfigurationValue {
        id: use12H
        key: "/org/bolideos/settings/use-12h-format"
        defaultValue: false
    }

    // What a watchface expects around it.
    Item {
        id: burnInProtectionManager
        property int leftOffset
        property int rightOffset
        property int topOffset
        property int bottomOffset
        property int widthOffset
        property int heightOffset
    }
    WallClock {
        id: wallClock
        enabled: true
        updateFrequency: WallClock.Minute
    }
    QtObject {
        id: localeManager
        property string changesObserver: ""
    }

    Item {
        id: preview
        anchors.horizontalCenter: parent.horizontalCenter
        y: DeviceSpecs.hasRoundScreen ? Dims.h(4) : Dims.h(1)
        height: Dims.h(28)
        width: height * root.width / Math.max(1, root.height)

        Item {
            anchors.fill: parent
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: preview.width
                    height: preview.height
                    radius: DeviceSpecs.hasRoundScreen ? width / 2
                                                       : width * 0.2
                }
            }

            Rectangle {
                anchors.fill: parent
                color: Wallpaper.solidColor(wallpaper.value)
            }
            Image {
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                source: Wallpaper.previewSource(
                    wallpaper.value, Wallpaper.shellRoot, 200)
            }
            Loader {
                objectName: "faceColorPreview"
                anchors.fill: parent
                asynchronous: true
                source: watchface.value
                layer.enabled: !colors.plain
                layer.effect: FaceTint {
                    tint: colors.first
                    tintTo: colors.last
                    direction: colors.direction
                }
            }
        }
    }

    Row {
        id: tabs
        anchors.horizontalCenter: parent.horizontalCenter
        y: preview.y + preview.height + Dims.h(1)

        readonly property real cellHeight: Dims.h(15)

        FaceColorButton {
            objectName: "faceColorFirst"
            width: swatches.cellWidth
            height: tabs.cellHeight
            text: colors.gradient ? qsTr("From") : qsTr("Color")
            tint: colors.first
            current: root.editing === "first"
            onClicked: root.editing = "first"
        }
        FaceColorButton {
            objectName: "faceColorSecond"
            width: swatches.cellWidth
            height: tabs.cellHeight
            text: colors.gradient ? qsTr("To") : qsTr("+ Second")
            tint: colors.last
            current: root.editing === "second"
            onClicked: root.editing = "second"
        }
        FaceColorButton {
            objectName: "faceColorDirection"
            width: swatches.cellWidth
            height: tabs.cellHeight
            enabled: colors.gradient
            arrow: colors.direction
            text: qsTr("Outwards")
            tint: colors.first
            tintTo: colors.last
            direction: colors.direction
            current: root.editing === "direction"
            onClicked: root.editing = "direction"
        }
    }

    Grid {
        id: swatches
        anchors.horizontalCenter: parent.horizontalCenter
        y: tabs.y + tabs.height + Dims.h(2)
        columns: 3

        readonly property real cellWidth:
            root.width * (DeviceSpecs.hasRoundScreen ? 0.24 : 0.32)
        readonly property real cellHeight:
            (root.height * (DeviceSpecs.hasRoundScreen ? 0.88 : 0.99) - y) / 3

        Repeater {
            model: root.editing === "direction" ? 0 : root.choices
            FaceColorButton {
                readonly property bool second: root.editing === "second"
                // A gradient to the same colour is no gradient.
                readonly property bool none: second
                    && Qt.colorEqual(modelData.color, colors.first)

                objectName: "faceColor" + modelData.color
                width: swatches.cellWidth
                height: swatches.cellHeight
                text: none ? qsTr("None") : modelData.name
                tint: modelData.color
                current: Qt.colorEqual(modelData.color,
                                       second ? colors.last : colors.first)
                onClicked: {
                    if (second)
                        colors.setSecond(none ? "" : modelData.color)
                    else
                        colors.setFirst(modelData.color)
                }
            }
        }
        Repeater {
            model: root.editing === "direction" ? root.directions : 0
            FaceColorButton {
                objectName: "faceGradient-" + modelData
                width: swatches.cellWidth
                height: swatches.cellHeight
                arrow: modelData
                text: qsTr("Outwards")
                tint: colors.first
                tintTo: colors.last
                direction: modelData
                current: colors.direction === modelData
                onClicked: colors.setDirection(modelData)
            }
        }
    }
}
