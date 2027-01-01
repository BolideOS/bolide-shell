import QtQuick 2.9
import Nemo.Configuration 1.0
import Nemo.Time 1.0
import org.nemomobile.systemsettings 1.0
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.settings 1.0
import org.bolide.shellui 1.0
import org.bolide.theme 1.0
import "../glances/SunGlance.js" as SunGlance

// Chooses the town the watch is in, which sets its time zone and the place
// that sunrise and sunset are computed for. Towns are typed on the nine big
// keys of a phone, one tap per letter.
Item {
    id: root
    objectName: "townPicker"

    signal chosen(var town)

    // The keys typed so far, as the digits of a phone.
    property string typed: ""
    property bool padShown: true
    property var towns: []
    readonly property bool roundScreen: DeviceSpecs.hasRoundScreen
    readonly property string fontFamily: UiScale.fontFamily || "Roboto Condensed"

    // How wide the screen is at a height, with a small margin.
    function widthAt(y) {
        if (!roundScreen)
            return width - Dims.w(2)
        var fromMiddle = 2 * y / height - 1
        return width * Math.sqrt(Math.max(0, 1 - fromMiddle * fromMiddle))
            - Dims.w(4)
    }

    function type(digit) {
        typed += digit
        refresh()
    }

    function erase() {
        typed = typed.slice(0, -1)
        refresh()
    }

    function clear() {
        typed = ""
        refresh()
    }

    function here(near) {
        return {
            "name": townName.value, "otherName": "", "region": townRegion.value,
            "zone": clock.timezone, "latitude": latitude.value,
            "longitude": longitude.value, "offset": near.offset
        }
    }

    function refresh() {
        opening.stop()
        var found = typed ? search.search(typed, 20)
                          : search.inZone(clock.timezone, 20)
        if (!typed && townName.value && found.length) {
            var current = here(found[0])
            found = [current].concat(found.filter(function(town) {
                return town.name !== current.name || town.region !== current.region
            }))
        }
        towns = found
        // Changing the rows in place is much faster than making new ones.
        for (var i = 0; i < found.length; ++i) {
            var row = {
                "name": found[i].otherName
                    ? found[i].name + " (" + found[i].otherName + ")"
                    : found[i].name,
                "region": found[i].region,
                "offset": found[i].offset,
                "current": !typed && i === 0 && !!townName.value
            }
            if (i < rows.count)
                rows.set(i, row)
            else
                rows.append(row)
        }
        if (rows.count > found.length)
            rows.remove(found.length, rows.count - found.length)
        list.positionViewAtBeginning()
    }

    function choose(town) {
        clock.timezone = town.zone
        townName.value = town.name
        townRegion.value = town.region
        latitude.value = town.latitude
        longitude.value = town.longitude
        chosen(town)
    }

    // The time in a zone OFFSET seconds from UTC.
    function timeText(time, offset) {
        var there = new Date(time.getTime() + offset * 1000)
        var hours = there.getUTCHours()
        var minutes = ("0" + there.getUTCMinutes()).slice(-2)
        if (!use12h.value)
            return ("0" + hours).slice(-2) + ":" + minutes
        return (hours % 12 || 12) + ":" + minutes + (hours < 12 ? " AM" : " PM")
    }

    TownSearch { id: search }

    // The first look into the list of towns takes a moment, so the page comes
    // first.
    Timer {
        id: opening
        interval: 50
        running: root.visible
        onTriggered: root.refresh()
    }

    DateTimeSettings {
        id: clock
        onTimezoneChanged: {
            if (!opening.running && !root.typed)
                root.refresh()
        }
    }
    WallClock {
        id: wallClock
        enabled: root.visible
        updateFrequency: WallClock.Minute
    }
    ConfigurationValue {
        id: use12h
        key: "/org/bolideos/settings/use-12h-format"
        defaultValue: false
    }
    ConfigurationValue {
        id: townName
        key: "/org/bolideos/location/name"
        defaultValue: ""
    }
    ConfigurationValue {
        id: townRegion
        key: "/org/bolideos/location/region"
        defaultValue: ""
    }
    ConfigurationValue {
        id: latitude
        key: "/org/bolideos/location/latitude"
        defaultValue: SunGlance.notSet
    }
    ConfigurationValue {
        id: longitude
        key: "/org/bolideos/location/longitude"
        defaultValue: SunGlance.notSet
    }

    ListModel { id: rows }

    Rectangle {
        id: box
        objectName: "townBox"
        y: Dims.h(root.roundScreen ? 7 : 1)
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.widthAt(y)
        height: Dims.h(13)
        radius: height / 2
        color: boxArea.pressed ? Theme.buttonActiveBackground
                               : Theme.buttonInactiveBackground

        Icon {
            id: lens
            anchors {
                left: parent.left
                leftMargin: Dims.w(3)
                verticalCenter: parent.verticalCenter
            }
            width: parent.height * 0.6
            height: width
            name: "ios-search"
            color: Theme.iconActive
        }

        Text {
            objectName: "townBoxText"
            anchors {
                left: lens.right
                leftMargin: Dims.w(2)
                right: parent.right
                rightMargin: Dims.w(4)
                verticalCenter: parent.verticalCenter
            }
            text: {
                if (!root.typed)
                    return qsTr("Your town")
                return root.towns.length ? root.towns[0].typed
                                         : root.typed.replace(/./g, "?")
            }
            color: root.typed ? Theme.textPrimary : Theme.textSecondary
            font.family: root.fontFamily
            font.pixelSize: Math.min(UiScale.textPx(Dims.l(4)), box.height * 0.66)
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: font.pixelSize * 0.6
            // The end is what was typed last.
            elide: Text.ElideLeft
        }

        MouseArea {
            id: boxArea
            anchors.fill: parent
            onClicked: root.padShown = true
        }
    }

    ListView {
        id: list
        objectName: "townList"
        anchors {
            top: box.bottom
            topMargin: Dims.h(1)
            bottom: root.padShown ? pad.top : parent.bottom
            bottomMargin: Dims.h(1)
            horizontalCenter: parent.horizontalCenter
        }
        width: Math.min(root.widthAt(y), parent.width - Dims.w(2))
        clip: true
        model: rows
        // Room for the results needs the keys out of the way.
        onMovementStarted: root.padShown = false

        delegate: Item {
            objectName: "townRow"
            width: list.width
            height: Math.max(UiScale.controlPx(Dims.h(8)),
                             name.height + region.height + Dims.h(1.5))

            Rectangle {
                anchors.fill: parent
                radius: Dims.l(3)
                color: Theme.menuHighlightColor
                visible: rowArea.pressed || model.current
            }

            Text {
                id: name
                anchors {
                    left: parent.left
                    leftMargin: Dims.w(3)
                    right: time.left
                    rightMargin: Dims.w(2)
                    bottom: parent.verticalCenter
                    bottomMargin: (region.height - height) / 2
                }
                text: model.name
                color: Theme.textPrimary
                font.family: root.fontFamily
                font.pixelSize: UiScale.textPx(Dims.l(3.9))
                elide: Text.ElideRight
            }

            Text {
                id: region
                anchors {
                    left: name.left
                    right: parent.right
                    rightMargin: Dims.w(3)
                    top: name.bottom
                }
                text: model.region
                color: Theme.textSecondary
                font.family: root.fontFamily
                font.pixelSize: UiScale.textPx(Dims.l(2.8))
                elide: Text.ElideRight
            }

            Text {
                id: time
                anchors {
                    right: parent.right
                    rightMargin: Dims.w(3)
                    baseline: name.baseline
                }
                text: root.timeText(wallClock.time, model.offset)
                color: Theme.textAccent
                font.family: root.fontFamily
                font.pixelSize: UiScale.textPx(Dims.l(3.2))
            }

            MouseArea {
                id: rowArea
                anchors.fill: parent
                onClicked: root.choose(root.towns[index])
            }
        }
    }

    Text {
        anchors.centerIn: list
        width: list.width
        visible: root.typed && !root.towns.length
        text: qsTr("No such town")
        color: Theme.textSecondary
        font.family: root.fontFamily
        font.pixelSize: UiScale.textPx(Dims.l(4))
        horizontalAlignment: Text.AlignHCenter
    }

    Column {
        id: pad
        objectName: "townPad"
        anchors {
            bottom: parent.bottom
            bottomMargin: Dims.h(root.roundScreen ? 10 : 1)
            horizontalCenter: parent.horizontalCenter
        }
        visible: root.padShown

        Repeater {
            model: [["", "abc", "def"], ["ghi", "jkl", "mno"],
                    ["pqrs", "tuv", "wxyz"]]

            Row {
                id: padRow
                readonly property int row: index
                readonly property real keyHeight: Dims.h(15)
                readonly property real topEdge: root.height
                    - pad.anchors.bottomMargin - (3 - row) * keyHeight
                // As wide as the screen where it is narrowest.
                readonly property real keyWidth: Math.min(
                    root.widthAt(topEdge), root.widthAt(topEdge + keyHeight)) / 3

                anchors.horizontalCenter: parent.horizontalCenter

                Repeater {
                    model: modelData

                    Item {
                        readonly property bool erases: modelData === ""

                        objectName: "townKey" + (erases ? "Erase" : modelData)
                        width: padRow.keyWidth
                        height: padRow.keyHeight

                        Rectangle {
                            anchors {
                                fill: parent
                                margins: Dims.l(0.6)
                            }
                            radius: Dims.l(3)
                            color: keyArea.pressed ? Theme.buttonActiveBackground
                                                   : Theme.buttonInactiveBackground
                        }
                        Icon {
                            anchors.centerIn: parent
                            visible: parent.erases
                            width: parent.height * 0.6
                            height: width
                            name: "ios-backspace-outline"
                            color: Theme.textPrimary
                        }
                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            color: Theme.textPrimary
                            font.family: root.fontFamily
                            font.pixelSize: Math.min(parent.height * 0.52,
                                                     parent.width * 0.4)
                        }
                        MouseArea {
                            id: keyArea
                            anchors.fill: parent
                            onClicked: {
                                if (parent.erases)
                                    root.erase()
                                else
                                    root.type(String(padRow.row * 3 + index + 1))
                            }
                            onPressAndHold: {
                                if (parent.erases)
                                    root.clear()
                            }
                        }
                    }
                }
            }
        }
    }
}
