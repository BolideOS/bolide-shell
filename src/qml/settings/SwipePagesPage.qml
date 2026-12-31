import QtQuick 2.9
import Nemo.Configuration 1.0
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import "../swipepages/SwipePages.js" as SwipePages

// What a swipe to the left or right on the watchface opens.
Item {
    id: root
    objectName: "swipePagesPage"

    readonly property var chosen: SwipePages.parsed(setting.value)
    readonly property var pageOptions: [
        //% "Events"
        { "page": "events", "title": qsTr("Events") },
        //% "Notifications"
        { "page": "notifications", "title": qsTr("Notifications") },
        //% "Start workout"
        { "page": "workout", "title": qsTr("Start workout") }
    ]
    readonly property var swipes: [
        //% "Swipe left opens"
        { "swipe": "left", "title": qsTr("Swipe left opens") },
        //% "Swipe right opens"
        { "swipe": "right", "title": qsTr("Swipe right opens") }
    ]

    ConfigurationValue {
        id: setting
        key: SwipePages.key
        defaultValue: SwipePages.defaultText
    }

    Flickable {
        objectName: "swipePagesFlickable"
        anchors {
            top: pageTitle.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
        }
        contentHeight: contentColumn.implicitHeight
        contentWidth: width
        flickableDirection: Flickable.VerticalFlick
        clip: true

        Column {
            id: contentColumn
            width: parent.width
            spacing: Dims.h(1.5)
            bottomPadding: DeviceSpecs.hasRoundScreen ? Dims.h(14) : Dims.h(8)

            Repeater {
                model: root.swipes

                delegate: Column {
                    id: choices
                    readonly property string swipe: modelData.swipe

                    width: contentColumn.width
                    spacing: contentColumn.spacing

                    AdaptiveLabel {
                        width: parent.width
                        topPadding: Dims.h(2)
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: modelData.title
                        color: Theme.textSecondary
                        font.pixelSize: UiScale.textPx(Dims.l(5))
                        font.family: Theme.fontFamily
                    }

                    Repeater {
                        model: root.pageOptions

                        delegate: CompactListItem {
                            readonly property bool current:
                                root.chosen[choices.swipe] === modelData.page

                            objectName: "swipePage_" + choices.swipe
                                        + "_" + modelData.page
                            width: contentColumn.width
                            height: Math.max(UiScale.controlPx(Dims.h(17)),
                                             implicitHeight)
                            title: modelData.title
                            iconName: current ? "ios-radio-button-on"
                                              : "ios-radio-button-off"
                            highlight: current
                            onClicked: setting.value = SwipePages.chosen(
                                setting.value, choices.swipe, modelData.page)
                        }
                    }
                }
            }

            AdaptiveLabel {
                width: parent.width
                topPadding: Dims.h(2)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                //% "With Start workout chosen, the page it replaces is one more swipe the same way."
                text: qsTr("With Start workout chosen, the page it replaces is one more swipe the same way.")
                color: Theme.textSecondary
                font.pixelSize: UiScale.textPx(Dims.l(5))
                font.family: Theme.fontFamily
            }
        }
    }

    PageTitle {
        id: pageTitle
        //% "Swipe pages"
        text: qsTr("Swipe pages")
    }
}
