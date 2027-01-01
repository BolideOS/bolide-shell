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
            return ["030-colossus", "031-amber", "032-amber-duo",
                    "033-sunset-lcd", "034-dual-dial", "035-winter-lcd"]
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
        readonly property var timeItems: ({
            "031-amber": "amberTime",
            "032-amber-duo": "amberTime",
            "033-sunset-lcd": "sunsetTime",
            "034-dual-dial": "dualDialTime",
            "035-winter-lcd": "winterTime"
        })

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

        // powerd answers nothing, there is no forecast and no battery reading.
        function test_unknown_is_not_made_up_data() {
            return [
                { tag: "031-amber", dashes: ["batteryValue", "heartValue",
                    "amberSteps", "amberTemperature", "amberLow", "amberActive"] },
                { tag: "033-sunset-lcd", dashes: ["sunsetBattery", "sunsetHeart",
                    "sunsetSteps", "sunsetWeather", "sunsetGoal"] },
                { tag: "034-dual-dial", dashes: ["dualDialSteps", "dualDialHeart",
                    "dualDialBatteryValue", "dualDialActiveValue",
                    "dualDialHigh", "dualDialLow"] },
                { tag: "035-winter-lcd", dashes: ["winterBattery", "winterSteps",
                    "winterHeart", "winterInfo"] }
            ]
        }
        function test_unknown_is_not_made_up(data) {
            root.watchfacePreview = false
            root.powerdDisplay.batteryKnown = false
            load(data.tag, 320, 360, false)
            verify(MockBus.callsTo("GetHealthSummary").length > 0)
            for (var i = 0; i < data.dashes.length; ++i) {
                var text = read(data.dashes[i])
                verify(text.indexOf("--") >= 0, data.dashes[i] + ": " + text)
            }
        }

        function test_preview_uses_samples_data() {
            return [
                { tag: "031-amber", battery: "batteryValue",
                  heart: "heartValue", steps: "amberSteps" },
                { tag: "033-sunset-lcd", battery: "sunsetBattery",
                  heart: "sunsetHeart", steps: "sunsetSteps" },
                { tag: "034-dual-dial", battery: "dualDialBatteryValue",
                  heart: "dualDialHeart", steps: "dualDialSteps" },
                { tag: "035-winter-lcd", battery: "winterBattery",
                  heart: "winterHeart", steps: "winterSteps" }
            ]
        }
        function test_preview_uses_samples(data) {
            load(data.tag, 320, 360, false)
            verify(read(data.battery).indexOf("78") === 0, read(data.battery))
            compare(read(data.heart), "72")
            compare(read(data.steps), "5480")
            compare(MockBus.callsTo("GetHealthSummary").length, 0)
        }

        // Each text item that is drawn, with the corners of what it draws.
        function corners(item, found) {
            for (var i = 0; i < item.children.length; ++i) {
                var child = item.children[i]
                if (!child.visible || child.opacity === 0)
                    continue
                if (child.text === undefined) {
                    corners(child, found)
                } else if (child.text !== "") {
                    var width = child.width, left = 0
                    if (child.contentWidth !== undefined && child.contentWidth < width) {
                        left = child.horizontalAlignment === Text.AlignHCenter
                            ? (width - child.contentWidth) / 2
                            : child.horizontalAlignment === Text.AlignRight
                            ? width - child.contentWidth : 0
                        width = child.contentWidth
                    }
                    for (var n = 0; n < 4; ++n)
                        found.push({ text: child.text, at: child.mapToItem(loader,
                            left + (n % 2) * width,
                            Math.floor(n / 2) * child.height) })
                }
            }
            return found
        }

        function test_text_stays_on_the_screen_data() {
            var cases = []
            var screens = [[454, 454, true], [360, 360, true], [320, 360, false]]
            faces().slice(1).forEach(function(face) {
                screens.forEach(function(screen) {
                    cases.push({ tag: face.tag + " " + screen[0] + "x" + screen[1],
                        face: face.tag, width: screen[0], height: screen[1],
                        round: screen[2] })
                })
            })
            return cases
        }
        function test_text_stays_on_the_screen(data) {
            root.use12H.value = true
            load(data.face, data.width, data.height, data.round)
            var found = corners(loader.item, [])
            verify(found.length > 0)
            var radius = data.width / 2
            for (var i = 0; i < found.length; ++i) {
                var at = found[i].at
                var where = found[i].text + " at " + Math.round(at.x) + ","
                    + Math.round(at.y)
                if (data.round)
                    verify(Math.hypot(at.x - radius, at.y - radius) <= radius + 2, where)
                else
                    verify(at.x >= -1 && at.y >= -1 && at.x <= data.width + 1
                           && at.y <= data.height + 1, where)
            }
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
