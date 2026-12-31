import QtQuick 2.9
import QtTest 1.1
import "../src/qml/quickpanel/QuickPanelLayout.js" as Layout
import "../src/qml/quickpanel/Brightness.js" as Brightness
import "../src/qml/swipepages/SwipePages.js" as SwipePages
import "../src/qml/quickpanel"

// The pull-down's tile order, the brightness page and the setting for the
// pages beside the watchface. Run with
//   QML2_IMPORT_PATH=tests/mock-qml-powerui qmltestrunner -input tests/tst_quickpanel.qml
TestCase {
    id: tc
    name: "QuickPanel"
    when: windowShown
    visible: true
    width: 320
    height: 360

    QtObject {
        id: display
        property int brightness: 100
    }

    Component {
        id: panelComponent
        BrightnessPanel {
            width: tc.width
            height: tc.height
        }
    }

    SignalSpy {
        id: closed
        signalName: "closed"
    }

    function openAt(level) {
        display.brightness = level
        var panel = createTemporaryObject(panelComponent, tc,
                                          { "display": display })
        closed.target = panel
        closed.clear()
        return panel
    }

    function test_mute_and_airplane_lead_and_brightness_and_lock_are_on_page_two() {
        var ids = Layout.visibleToggles(Layout.defaultOrder, {}, false)
        compare(ids.slice(0, 2), ["soundToggle", "airplaneModeToggle"])
        verify(ids.indexOf("brightnessToggle") >= 6)
        verify(ids.indexOf("lockButton") >= 6)
        ids = Layout.visibleToggles(Layout.defaultOrder, {}, true)
        compare(ids.slice(0, 3),
                ["soundToggle", "airplaneModeToggle", "musicButton"])
        compare(ids.filter(function(id) { return id === "musicButton" }).length, 1)
    }

    function test_an_older_stored_order_is_replaced_once_and_a_later_one_is_kept() {
        var old = ["lockButton", "brightnessToggle", "soundToggle"]
        compare(Layout.migratedOrder(old, undefined), Layout.defaultOrder)
        compare(Layout.migratedOrder(old, Layout.version), old)
    }

    function test_hidden_tiles_stay_hidden_but_settings_cannot_be_lost() {
        var ids = Layout.visibleToggles(
            ["soundToggle", "soundToggle", "wifiToggle"],
            { "wifiToggle": false, "settingsButton": false }, false)
        compare(ids, ["soundToggle", "settingsButton"])
    }

    function test_brightness_steps_never_go_below_readable_or_the_wrong_way() {
        compare(Brightness.step(100, 1), 100)
        compare(Brightness.step(100, -1), 90)
        compare(Brightness.step(Brightness.minimum, -1), Brightness.minimum)
        // Set to 5% elsewhere: minus leaves it, plus jumps to the floor.
        compare(Brightness.step(5, -1), 5)
        compare(Brightness.step(5, 1), Brightness.minimum)
        compare(Brightness.step(47, 1), 60)
        compare(Brightness.step(47, -1), 40)
    }

    function test_three_quick_wakes_rescue_a_dim_screen_only() {
        var wakes = []
        wakes = Brightness.recentWakes(wakes, 1000)
        wakes = Brightness.recentWakes(wakes, 4000)
        verify(!Brightness.needsRescue(wakes, 20))
        wakes = Brightness.recentWakes(wakes, 7000)
        verify(Brightness.needsRescue(wakes, 20))
        verify(!Brightness.needsRescue(wakes, 80))
        wakes = Brightness.recentWakes(wakes, 60000)
        verify(!Brightness.needsRescue(wakes, 20))
    }

    function test_taps_change_the_light_and_only_a_swipe_closes_the_page() {
        var panel = openAt(100)
        mouseClick(panel, 60, 200)
        mouseClick(panel, 60, 200)
        compare(display.brightness, 80)
        mouseClick(panel, 260, 200)
        compare(display.brightness, 90)
        compare(closed.count, 0)

        mousePress(panel, 60, 200)
        mouseMove(panel, 160, 200)
        mouseMove(panel, 260, 200)
        mouseRelease(panel, 260, 200)
        compare(closed.count, 1)
        compare(display.brightness, 90)
    }

    function test_leaving_without_a_swipe_undoes_a_dimmer_screen_but_not_a_brighter_one() {
        var panel = openAt(100)
        mouseClick(panel, 60, 200)
        panel.abandon()
        compare(display.brightness, 100)
        compare(closed.count, 1)

        panel = openAt(50)
        mouseClick(panel, 260, 200)
        panel.abandon()
        compare(display.brightness, 60)
    }

    function test_buttons_do_not_overlap_the_text_and_fit_the_screen() {
        var panel = openAt(100)
        var darker = findChild(panel, "brightnessDarker")
        var brighter = findChild(panel, "brightnessBrighter")
        verify(darker && brighter)
        verify(darker.width >= 96)
        verify(darker.mapToItem(panel, darker.width, 0).x
               < brighter.mapToItem(panel, 0, 0).x)
        verify(darker.mapToItem(panel, 0, 0).x >= 0)
        verify(brighter.mapToItem(panel, brighter.width, 0).x <= panel.width)
        var value = findChild(panel, "brightnessValue")
        verify(value.mapToItem(panel, 0, value.height).y
               <= darker.mapToItem(panel, 0, 0).y)
    }

    function test_swipe_pages_parse_and_fall_back() {
        compare(SwipePages.parsed(undefined), { "left": "events", "right": "notifications" })
        compare(SwipePages.parsed("workout,workout"), { "left": "events", "right": "notifications" })
        compare(SwipePages.parsed("workout,events"), { "left": "workout", "right": "events" })
    }

    function test_choosing_the_other_sides_page_swaps_them() {
        compare(SwipePages.chosen("events,notifications", "left", "notifications"),
                "notifications,events")
        compare(SwipePages.chosen("events,notifications", "left", "workout"),
                "workout,notifications")
    }

    function test_a_replaced_page_stays_one_swipe_further() {
        compare(SwipePages.columns("events,notifications"),
                { "events": 1, "notifications": -1 })
        compare(SwipePages.columns("workout,notifications"),
                { "workout": 1, "notifications": -1, "events": 2 })
        compare(SwipePages.columns("events,workout"),
                { "events": 1, "workout": -1, "notifications": -2 })
    }
}
