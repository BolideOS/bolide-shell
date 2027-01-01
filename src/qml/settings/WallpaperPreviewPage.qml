import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import "../Wallpaper.js" as Wallpaper

// Shows a wallpaper full screen before it is used or deleted. Nothing changes
// until "Set" or "Delete" is pressed.
Item {
    id: root
    objectName: "wallpaperPreview"
    clip: true

    property string source: ""
    property var picker: null
    property bool deleting: false
    property bool deleteFailed: false
    readonly property string shownSource:
        Wallpaper.canonicalSource(source)
    readonly property bool failed:
        !Wallpaper.isSolid(shownSource)
        && (picture.status === Image.Error || scene.status === Loader.Error)

    // QML wallpapers read these by name.
    property color bgCenterColor: Wallpaper.sceneCenterColor
    property color bgOuterColor: Wallpaper.sceneOuterColor

    signal accepted()
    signal deleteAccepted()
    signal cancelled()

    Rectangle {
        anchors.fill: parent
        color: Wallpaper.solidColor(root.shownSource)
    }

    // The page below must not react to touches on the picture.
    MouseArea { anchors.fill: parent }

    // As large as behind the watch face, so the visible part is the same.
    Image {
        id: picture
        objectName: "wallpaperPreviewImage"
        anchors.centerIn: parent
        width: Dims.w(110)
        height: Dims.h(110)
        source: Wallpaper.isSolid(root.shownSource)
            || /\.qml$/i.test(root.shownSource) ? "" : root.shownSource
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
    }

    Loader {
        id: scene
        anchors.fill: picture
        source: /\.qml$/i.test(root.shownSource) ? root.shownSource : ""
        asynchronous: true
    }

    AdaptiveLabel {
        anchors.centerIn: parent
        width: parent.width * 0.8
        visible: root.failed && !root.deleting
        text: qsTr("This picture can't be opened")
        color: Theme.textPrimary
        font.pixelSize: UiScale.textPx(Dims.l(5.5))
        font.family: Theme.fontFamily
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }

    Rectangle {
        anchors.centerIn: question
        width: parent.width
        height: question.height + Dims.h(6)
        visible: root.deleting
        color: "#C0000000"
    }

    AdaptiveLabel {
        id: question
        objectName: "wallpaperDeleteQuestion"
        anchors.horizontalCenter: parent.horizontalCenter
        y: DeviceSpecs.hasRoundScreen ? Dims.h(18) : Dims.h(6)
        width: parent.width * (DeviceSpecs.hasRoundScreen ? 0.66 : 0.9)
        visible: root.deleting
        text: root.deleteFailed ? qsTr("This wallpaper can't be deleted")
                                : qsTr("Delete this wallpaper?")
        color: Theme.textPrimary
        font.pixelSize: UiScale.textPx(Dims.l(7))
        font.family: Theme.fontFamily
        font.bold: true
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
            objectName: root.deleting ? "wallpaperPreviewDelete"
                                      : "wallpaperPreviewSet"
            width: buttons.width / 2
            height: Math.max(implicitHeight, Dims.h(22))
            enabled: root.deleting ? !root.deleteFailed : !root.failed
            text: root.deleting ? qsTr("Delete") : qsTr("Set")
            onClicked: root.deleting ? root.deleteAccepted() : root.accepted()
        }
    }
}
