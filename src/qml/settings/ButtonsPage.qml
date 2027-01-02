import QtQuick 2.9
import Nemo.DBus 2.0
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import "../buttons/ButtonActions.js" as ButtonActions

// What the buttons beside the power key open.
Item {
    id: root
    objectName: "buttonsPage"

    property bool loaded: false
    property var codes: []
    property var actions: ({})

    readonly property var pageOptions: [
        //% "Today"
        { "id": "today", "title": qsTr("Today") },
        //% "Start workout"
        { "id": "workout", "title": qsTr("Start workout") },
        //% "Notifications"
        { "id": "notifications", "title": qsTr("Notifications") },
        //% "Launcher"
        { "id": "launcher", "title": qsTr("Launcher") },
        //% "Screen on or off"
        { "id": "screen", "title": qsTr("Screen on or off") },
        //% "Nothing"
        { "id": "none", "title": qsTr("Nothing") }
    ]

    function choose(code, action) {
        powerd.typedCall("SetButtonAction",
            [{ "type": "i", "value": code }, { "type": "s", "value": action }],
            function(accepted) {
                if (!accepted)
                    console.warn("Button choice rejected by powerd:", action)
                powerd.load()
            }, function(error) {
                console.warn("Button choice not saved:", error)
                powerd.load()
            })
    }

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: true

        function load() {
            typedCall("GetButtons", [], function(json) {
                var nextCodes = []
                var nextActions = {}
                ButtonActions.parsed(json).forEach(function(button) {
                    nextCodes.push(button.code)
                    nextActions[button.code] = button.action
                })
                // The rows are only rebuilt when the buttons change.
                if (nextCodes.join() !== root.codes.join())
                    root.codes = nextCodes
                root.actions = nextActions
                root.loaded = true
            }, function(error) {
                console.warn("Buttons unavailable:", error)
                root.loaded = true
            })
        }

        function buttonsChanged() {
            load()
        }

        Component.onCompleted: load()
    }

    Loader {
        id: appsLoader
        active: root.codes.length > 0
        asynchronous: true
        source: "../glances/GlanceInstalledApps.qml"
    }

    Flickable {
        objectName: "buttonsFlickable"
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

            PageHint {
                objectName: "noButtonsLabel"
                visible: root.loaded && root.codes.length === 0
                //% "This watch has no button that can be changed."
                text: qsTr("This watch has no button that can be changed.")
            }

            Repeater {
                model: root.codes

                delegate: Column {
                    id: choices
                    readonly property int code: modelData

                    width: contentColumn.width
                    spacing: contentColumn.spacing

                    PageHint {
                        text: root.codes.length === 1
                            //% "Bottom button opens"
                            ? qsTr("Bottom button opens")
                            //% "Button %1 opens"
                            : qsTr("Button %1 opens").arg(index + 1)
                    }

                    Repeater {
                        model: root.pageOptions
                        delegate: optionRow
                    }

                    PageHint {
                        visible: apps.count > 0
                        //% "Apps"
                        text: qsTr("Apps")
                    }

                    Repeater {
                        id: apps
                        model: appsLoader.item ? appsLoader.item.apps : []
                        delegate: optionRow
                    }

                    Component {
                        id: optionRow

                        CompactListItem {
                            readonly property bool current:
                                root.actions[choices.code] === modelData.id

                            objectName: "button_" + choices.code
                                        + "_" + modelData.id
                            width: contentColumn.width
                            height: Math.max(UiScale.controlPx(Dims.h(17)),
                                             implicitHeight)
                            title: modelData.title
                            iconName: current ? "ios-radio-button-on"
                                              : "ios-radio-button-off"
                            highlight: current
                            onClicked: root.choose(choices.code, modelData.id)
                        }
                    }
                }
            }
        }
    }

    PageTitle {
        id: pageTitle
        //% "Buttons"
        text: qsTr("Buttons")
    }
}
