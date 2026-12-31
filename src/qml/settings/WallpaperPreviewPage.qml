import QtQuick 2.9
import Nemo.Configuration 1.0
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import "../Wallpaper.js" as Wallpaper

// Shows a wallpaper full screen before it is used. Nothing changes until
// "Set" is pressed.
Item {
    id: root
    objectName: "wallpaperPreview"

    property string source: ""
    property var picker: null
    readonly property string shownSource:
        Wallpaper.isFollowing(source)
        ? Wallpaper.canonicalSource(watchWallpaper.value)
        : Wallpaper.canonicalSource(source)
    readonly property bool failed:
        !Wallpaper.isSolid(shownSource)
        && (picture.status === Image.Error || scene.status === Loader.Error)

    // QML wallpapers read these by name.
    property color bgCenterColor: Wallpaper.sceneCenterColor
    property color bgOuterColor: Wallpaper.sceneOuterColor

    signal accepted()
    signal cancelled()

    ConfigurationValue {
        id: watchWallpaper
        key: "/desktop/bolide/background-filename"
        defaultValue: Wallpaper.defaultSource(Wallpaper.shellRoot)
    }

    Rectangle {
        anchors.fill: parent
        color: Wallpaper.solidColor(root.shownSource)
    }

    // The page below must not react to touches on the picture.
    MouseArea { anchors.fill: parent }

    Image {
        id: picture
        objectName: "wallpaperPreviewImage"
        anchors.fill: parent
        source: Wallpaper.isSolid(root.shownSource)
            || /\.qml$/i.test(root.shownSource) ? "" : root.shownSource
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
    }

    Loader {
        id: scene
        anchors.fill: parent
        source: /\.qml$/i.test(root.shownSource) ? root.shownSource : ""
        asynchronous: true
    }

    AdaptiveLabel {
        anchors.centerIn: parent
        width: parent.width * 0.8
        visible: root.failed
        text: qsTr("This picture can't be opened")
        color: Theme.textPrimary
        font.pixelSize: UiScale.textPx(Dims.l(5.5))
        font.family: Theme.fontFamily
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }

    Row {
        id: buttons
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(14) : Dims.w(1)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(14) : Dims.w(1)
            bottomMargin: DeviceSpecs.hasRoundScreen ? Dims.h(12) : Dims.h(1)
        }

        AdaptiveActionButton {
            objectName: "wallpaperPreviewCancel"
            width: buttons.width / 2
            height: Math.max(implicitHeight, Dims.h(22))
            text: qsTr("Cancel")
            background: "#C0303030"
            onClicked: root.cancelled()
        }

        AdaptiveActionButton {
            objectName: "wallpaperPreviewSet"
            width: buttons.width / 2
            height: Math.max(implicitHeight, Dims.h(22))
            enabled: !root.failed
            text: qsTr("Set")
            onClicked: root.accepted()
        }
    }
}
