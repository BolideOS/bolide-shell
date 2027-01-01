import QtQuick 2.12
import QtTest 1.12
import Nemo.DBus 2.0

// The faces from 030 on, loaded as the shell loads them, with their resources.
// Built and run as tst_watchfaces, see CMakeLists.txt.
Item {
    id: root

    // What the shell offers a face.
    property var wallClock: QtObject {
        property date time: new Date(2025, 2, 14, 9, 7)
        property bool enabled: true
    }
    property var use12H: QtObject { property bool value: false }
    property bool displayAmbient: false
    property bool watchfacePreview: true
    property var powerdDisplay: QtObject {
        property bool batteryKnown: true
        property int batteryLevel: 64
        property bool chargingVisualActive: false
    }

    width: 454
    height: 454

    Rectangle {
        id: stage
        color: "black"
        Loader {
            id: loader
            anchors.fill: parent
        }
    }

    TestCase {
        name: "Watchfaces"
        when: windowShown

        function faces() {
            return ["030-colossus"]
                .map(function(face) { return { tag: face } })
        }

        function init() {
            loader.source = ""
            MockBus.reset()
            root.wallClock.time = new Date(2025, 2, 14, 9, 7)
            root.use12H.value = false
            root.displayAmbient = false
            root.watchfacePreview = true
            root.powerdDisplay.batteryKnown = true
        }

        function load(face, width, height, round) {
            stage.width = width
            stage.height = height
            loader.source = Qt.resolvedUrl("../src/watchfaces/" + face + ".qml")
            verify(loader.item, face)
            loader.item.round = round
            waitForRendering(stage)
            return loader.item
        }

        function read(name) {
            var item = findChild(loader.item, name)
            verify(item, name)
            return item.text
        }

        // The item that holds the time, on the faces that do not draw digits.
        readonly property var timeItems: ({})

        function shownTime(face) {
            if (face in timeItems)
                return read(timeItems[face])
            var digits = [0, 1, 2, 3].map(function(index) {
                var digit = findChild(loader.item, "colossusDigit" + index)
                return digit.visible ? digit.value : ""
            })
            return digits[0] + digits[1] + ":" + digits[2] + digits[3]
        }

        function test_time_data() { return faces() }
        function test_time(data) {
            load(data.tag, 320, 360, false)
            compare(shownTime(data.tag), "09:07")
            root.use12H.value = true
            compare(shownTime(data.tag), "9:07")
            root.wallClock.time = new Date(2025, 2, 14, 23, 58)
            compare(shownTime(data.tag), "11:58")
            root.use12H.value = false
            compare(shownTime(data.tag), "23:58")
        }

        // The digits have round corners, so look at the pixels, not the boxes.
        function test_digits_stay_in_the_circle_data() {
            return [{ tag: "24h", twelve: false }, { tag: "one digit", twelve: true }]
        }
        function test_digits_stay_in_the_circle(data) {
            root.use12H.value = data.twelve
            load("030-colossus", 360, 360, true)
            var image = grabImage(stage)
            var outside = 0, inside = 0
            for (var y = 0; y < 360; ++y) {
                for (var x = 0; x < 360; ++x) {
                    var lit = image.red(x, y) > 40
                    if (Math.hypot(x + 0.5 - 180, y + 0.5 - 180) > 180)
                        outside += lit
                    else
                        inside += lit
                }
            }
            compare(outside, 0)
            // And they still fill most of it.
            verify(inside > 0.4 * Math.PI * 180 * 180, inside)
        }

        function light(image) {
            var sum = 0, lit = 0, count = 0
            for (var y = 0; y < 360; y += 2) {
                for (var x = 0; x < 320; x += 2) {
                    var value = (image.red(x, y) + image.green(x, y)
                                 + image.blue(x, y)) / 765
                    sum += value
                    lit += value > 0.1
                    ++count
                }
            }
            return { mean: sum / count, lit: lit / count }
        }

        function test_ambient_is_mostly_dark_data() { return faces() }
        function test_ambient_is_mostly_dark(data) {
            load(data.tag, 320, 360, false)
            var awake = light(grabImage(stage))
            root.displayAmbient = true
            waitForRendering(stage)
            var ambient = light(grabImage(stage))
            verify(ambient.lit > 0.01, "shows the time: " + ambient.lit)
            verify(ambient.lit < 0.2, "lit " + ambient.lit)
            verify(ambient.mean < 0.6 * awake.mean,
                   ambient.mean + " of " + awake.mean)
        }
    }
}
