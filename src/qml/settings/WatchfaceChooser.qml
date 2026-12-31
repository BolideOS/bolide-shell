import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0

Item {
    id: root
    objectName: "watchfaceChooser"

    property string openingWatchface: ""
    property alias watchface: watchfacePage.watchface

    signal selected(string source)
    signal canceled()

    function restoreOpeningWatchface() {
        if (openingWatchface.length > 0
                && watchfacePage.watchface !== openingWatchface)
            watchfacePage.watchface = openingWatchface
    }

    function selectWatchface(source) {
        watchfacePage.selectWatchface(source)
    }

    function cancel() {
        restoreOpeningWatchface()
        canceled()
    }

    onOpeningWatchfaceChanged: restoreOpeningWatchface()

    Component.onCompleted: {
        if (openingWatchface.length === 0)
            openingWatchface = watchfacePage.watchface
        else
            restoreOpeningWatchface()
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.appCenterColor
    }

    WatchfacePage {
        id: watchfacePage
        objectName: "chooserWatchfacePage"
        anchors.fill: parent
        backgroundSettingsEnabled: false
        topInset: title.height
        bottomInset: cancelButton.height + Dims.h(5)
        onSelectionCommitted: root.selected(source)
    }

    PageTitle {
        id: title
        text: qsTr("Watch face")
    }

    AdaptiveActionButton {
        id: cancelButton
        objectName: "watchfaceChooserCancel"
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(8) : Dims.w(4)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(8) : Dims.w(4)
            bottomMargin: DeviceSpecs.hasRoundScreen ? Dims.h(7) : Dims.h(4)
        }
        height: Math.max(UiScale.controlPx(44), implicitHeight)
        text: qsTr("Cancel")
        icon: "ios-close"
        onClicked: root.cancel()
    }

    SwipeBackArea {
        anchors.fill: parent
        z: 10
        onBack: root.cancel()
    }
}
