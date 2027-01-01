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
    // Laid out as the gradient runs, with outwards in the middle.
    readonly property var directions: [
        "nw", "n", "ne", "w", "radial", "e", "sw", "s", "se"
    ]
    readonly property bool round: DeviceSpecs.hasRoundScreen
    readonly property real rowWidth: width * (round ? 0.72 : 0.96)

    // Asks for a colour; done(color) takes the answer.
    signal colorRequested(color current, var done)

    FaceColors {
        id: colors
        objectName: "faceColors"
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
        y: Dims.h(root.round ? 4 : 1)
        height: Dims.h(colors.gradient ? 28 : root.round ? 50 : 62)
        width: height * root.width / Math.max(1, root.height)

        Item {
            anchors.fill: parent
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: preview.width
                    height: preview.height
                    radius: width * (root.round ? 0.5 : 0.2)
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
                    && !(item && item.ownColours === true)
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
        y: preview.y + preview.height + Dims.h(2)

        readonly property real cellWidth:
            root.rowWidth / (colors.gradient ? 3 : 2)
        readonly property real cellHeight: Dims.h(colors.gradient ? 18 : 26)

        FaceColorButton {
            objectName: "faceColorFirst"
            width: tabs.cellWidth
            height: tabs.cellHeight
            text: colors.gradient ? qsTr("From") : qsTr("Color")
            tint: colors.first
            onClicked: root.colorRequested(colors.first, colors.setFirst)
        }
        FaceColorButton {
            objectName: "faceColorSecond"
            width: tabs.cellWidth
            height: tabs.cellHeight
            text: colors.gradient ? qsTr("To") : qsTr("+ Second")
            tint: colors.last
            onClicked: root.colorRequested(colors.last, colors.setSecond)
        }
        FaceColorButton {
            objectName: "faceColorSingle"
            width: tabs.cellWidth
            height: tabs.cellHeight
            visible: colors.gradient
            text: qsTr("One color")
            tint: colors.first
            onClicked: colors.setSecond("")
        }
    }

    Grid {
        id: compass
        anchors.horizontalCenter: parent.horizontalCenter
        y: tabs.y + tabs.height + Dims.h(2)
        columns: 3
        visible: colors.gradient

        readonly property real cellHeight:
            (root.height * (root.round ? 0.88 : 0.99) - y) / 3

        Repeater {
            model: root.directions
            FaceColorButton {
                objectName: "faceGradient-" + modelData
                width: root.rowWidth / 3
                height: compass.cellHeight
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
