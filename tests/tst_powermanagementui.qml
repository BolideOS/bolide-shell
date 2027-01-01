import QtQuick 2.9
import QtTest 1.1
import Nemo.DBus 2.0
import "../src/qml/settings/SyncSchedule.js" as SyncSchedule
import "../src/qml/settings/PowerManagementUi.js" as PowerManagementUi
import "../src/qml/settings"

// Coverage for the Power management page:
//  - the pure helpers: the screen-timeout label formatting and the Power
//    Saver (bedtime) schedule helpers in PowerManagementUi.js, and the
//    interval/clock formatting shared by the sync-on and sync-off ("radio
//    off") schedule rows (SyncSchedule.js);
//  - the BAND mode section, its time edit page and the page that hosts
//    them, driven against a fake powerd (tests/mock-qml-powerui, see
//    Nemo.DBus MockBus);
//  - the workout profile pages.
//
// Run it with the mock module tree on the import path:
//   QT_QPA_PLATFORM=offscreen qmltestrunner \
//       -import tests/mock-qml-powerui -input tests/tst_powermanagementui.qml
TestCase {
    id: testCase
    name: "PowerManagementUi"
    width: 360
    height: 900
    visible: true
    when: windowShown

    // Stands in for the shell's LayerStack: pushing a Component creates its
    // page in pageHost, popping destroys it again.
    Item { id: pageHost; anchors.fill: parent }

    QtObject {
        id: layerStack
        property var pushed: []
        property var popped: []
        property var current: null

        function push(component, properties) {
            pushed.push({component: component, properties: properties})
            current = component.createObject(pageHost, properties || {})
            return current
        }

        function pop(item) {
            popped.push(item)
            if (current)
                current.destroy()
            current = null
        }
    }

    QtObject {
        id: powerdDisplay
        property bool serviceAvailable: true
        property bool stateKnown: true
        property bool inputPolicySupported: true
        property bool chargerConnected: false
        property bool tiltEnabled: true
        property bool aodEnabled: false
        property string fault: ""
        property string stateStatus: ""
        function setTiltEnabled(value) {}
        function setAodEnabled(value) {}
    }

    Component { id: sectionComponent; BandScheduleSection { width: 360 } }
    Component { id: editPageComponent; BandScheduleEditPage {} }
    Component { id: pageComponent; PowerManagementPage { width: 360; height: 900 } }
    Component { id: startPageComponent; BandStartPage { width: 360; height: 400 } }
    Component { id: workoutPageComponent; WorkoutPowerPage { width: 360; height: 900 } }


    // ---- fixtures -------------------------------------------------------

    function localEpoch(dayOffset, hour, minute) {
        var now = new Date()
        return Math.floor(new Date(now.getFullYear(), now.getMonth(),
            now.getDate() + dayOffset, hour, minute).getTime() / 1000)
    }

    function bandJson(overrides) {
        var base = {
            "available": true,
            "enabled": true,
            "bedtime_minute": 23 * 60,
            "wake_minute": 7 * 60,
            "min_battery_percent": 20,
            "state": "armed",
            "next_entry_epoch": localEpoch(0, 23, 0),
            "next_wake_epoch": localEpoch(1, 7, 0),
            "vetoes": [],
            "last": {"entry_epoch": 0, "wake_epoch": 0, "reason": "unknown",
                     "exit_cause": "unknown", "hook": "unknown", "detail": ""},
            "estimated_percent_per_hour_min": 0.1,
            "estimated_percent_per_hour_max": 0.3
        }
        for (var key in overrides)
            base[key] = overrides[key]
        return JSON.stringify(base)
    }

    function serve(overrides) {
        var json = bandJson(overrides)
        MockBus.handle("GetBandSchedule", function() { return json })
    }

    // Accept every SetBandSchedule and remember the schedule it describes.
    function serveWritable(overrides) {
        var current = JSON.parse(bandJson(overrides))
        MockBus.handle("GetBandSchedule", function() {
            return JSON.stringify(current)
        })
        MockBus.handle("SetBandSchedule", function(args) {
            var update = JSON.parse(args[0].value)
            for (var key in update)
                current[key] = update[key]
            return true
        })
    }

    function find(item, name) {
        if (item.objectName === name)
            return item
        for (var i = 0; i < item.children.length; i++) {
            var hit = find(item.children[i], name)
            if (hit)
                return hit
        }
        return null
    }

    function setPayloads() {
        return MockBus.callsTo("SetBandSchedule").map(function(call) {
            return MockBus.payloadOf(call)
        })
    }

    function makeSection() {
        var section = createTemporaryObject(sectionComponent, pageHost)
        verify(section !== null)
        return section
    }

    function init() {
        MockBus.reset()
        layerStack.pushed = []
        layerStack.popped = []
    }

    // ---- BAND mode helpers -------------------------------------------

    function test_band_info_from_json_reads_every_field() {
        var info = PowerManagementUi.bandInfoFromJson(bandJson({
            "vetoes": ["charger", 7, "lease"],
            "last": {"entry_epoch": 100, "wake_epoch": 200, "reason": "window",
                     "exit_cause": "rtc", "hook": "pass", "detail": "ok"}
        }))
        verify(info !== null)
        compare(info.available, true)
        compare(info.enabled, true)
        compare(info.bedtimeMinute, 1380)
        compare(info.wakeMinute, 420)
        compare(info.minBatteryPercent, 20)
        compare(info.heartRate, false)
        compare(info.heartRateSupported, false)
        compare(info.state, "armed")
        compare(info.vetoes, ["charger", "lease"])
        compare(info.last.entryEpoch, 100)
        compare(info.last.exitCause, "rtc")
        compare(info.last.hook, "pass")
        compare(info.estimateMin, 0.1)
        compare(info.estimateMax, 0.3)

        var hr = PowerManagementUi.bandInfoFromJson(bandJson({
            "heart_rate": true, "heart_rate_supported": true}))
        compare(hr.heartRate, true)
        compare(hr.heartRateSupported, true)
        hr = PowerManagementUi.bandInfoFromJson(bandJson({
            "heart_rate": "yes", "heart_rate_supported": 1}))
        compare(hr.heartRate, false)
        compare(hr.heartRateSupported, false)
    }

    function test_band_info_from_json_rejects_garbage() {
        compare(PowerManagementUi.bandInfoFromJson(""), null)
        compare(PowerManagementUi.bandInfoFromJson("not json"), null)
        compare(PowerManagementUi.bandInfoFromJson("null"), null)
        compare(PowerManagementUi.bandInfoFromJson("[1]"), null)
        compare(PowerManagementUi.bandInfoFromJson("7"), null)
    }

    function test_band_info_from_json_defaults_and_bad_values() {
        var info = PowerManagementUi.bandInfoFromJson(JSON.stringify({
            "bedtime_minute": 1440, "wake_minute": -1,
            "min_battery_percent": 500, "state": 5
        }))
        compare(info.available, false)
        compare(info.enabled, false)
        compare(info.bedtimeMinute, 1320)
        compare(info.wakeMinute, 480)
        compare(info.minBatteryPercent, 0)
        compare(info.state, "disabled")
        compare(info.vetoes, [])
        compare(info.last.entryEpoch, 0)
        compare(info.last.reason, "unknown")
        compare(info.estimateMax, 0)
    }

    function test_band_update_json_only_sends_valid_keys() {
        compare(PowerManagementUi.bandUpdateJson({"enabled": true}),
                '{"enabled":true}')
        compare(PowerManagementUi.bandUpdateJson({"enabled": false}),
                '{"enabled":false}')
        compare(PowerManagementUi.bandUpdateJson({"wake_minute": 425}),
                '{"wake_minute":425}')
        compare(PowerManagementUi.bandUpdateJson({
            "enabled": true, "bedtime_minute": 0, "min_battery_percent": 15,
            "bogus": 1
        }), '{"enabled":true,"bedtime_minute":0,"min_battery_percent":15}')
        compare(PowerManagementUi.bandUpdateJson({"bedtime_minute": 1440}), "")
        compare(PowerManagementUi.bandUpdateJson({"wake_minute": 1.5}), "")
        compare(PowerManagementUi.bandUpdateJson({"enabled": "yes"}), "")
        compare(PowerManagementUi.bandUpdateJson({"heart_rate": true}),
                '{"heart_rate":true}')
        compare(PowerManagementUi.bandUpdateJson({"heart_rate": false}),
                '{"heart_rate":false}')
        compare(PowerManagementUi.bandUpdateJson({"heart_rate": 1}), "")
        compare(PowerManagementUi.bandUpdateJson({}), "")
        compare(PowerManagementUi.bandUpdateJson(null), "")
    }

    function test_band_day_word() {
        var now = new Date(2026, 5, 10, 21, 0).getTime() / 1000
        function at(day, hour, minute) {
            return new Date(2026, 5, day, hour, minute).getTime() / 1000
        }
        compare(PowerManagementUi.bandDayWord(at(10, 23, 0), now), "tonight")
        compare(PowerManagementUi.bandDayWord(at(11, 0, 30), now), "tonight")
        compare(PowerManagementUi.bandDayWord(at(11, 23, 0), now), "tomorrow")
        compare(PowerManagementUi.bandDayWord(at(13, 23, 0), now), "")
        compare(PowerManagementUi.bandDayWord(0, now), "")
        var morning = new Date(2026, 5, 10, 9, 0).getTime() / 1000
        compare(PowerManagementUi.bandDayWord(at(10, 13, 0), morning), "today")
        compare(PowerManagementUi.bandDayWord(at(10, 23, 0), morning), "tonight")
        compare(PowerManagementUi.bandDayWord(at(11, 0, 30), morning), "tomorrow")
    }

    function status(overrides) {
        var info = PowerManagementUi.bandInfoFromJson(bandJson(overrides))
        return PowerManagementUi.bandStatus(info, Date.now() / 1000)
    }

    function test_band_status_unavailable_and_off() {
        compare(PowerManagementUi.bandStatus(null, 1).id, "unavailable")
        compare(status({"available": false}).id, "unavailable")
        compare(status({"enabled": false, "state": "disabled"}).id, "off")
    }

    function test_band_status_armed_names_times() {
        var s = status({"next_entry_epoch": localEpoch(0, 23, 5),
                        "next_wake_epoch": localEpoch(1, 6, 45)})
        compare(s.id, "next")
        compare(s.bedtime, "23:05")
        compare(s.wake, "06:45")
        compare(s.day, "tonight")
        compare(status({"next_entry_epoch": localEpoch(1, 23, 0)}).day,
                "tomorrow")
    }

    function test_band_status_armed_without_epochs_uses_schedule() {
        var s = status({"next_entry_epoch": 0, "next_wake_epoch": 0,
                        "bedtime_minute": 22 * 60 + 30})
        compare(s.bedtime, "22:30")
        compare(s.wake, "07:00")
        compare(s.day, "")
    }

    function test_band_status_waiting_reasons() {
        compare(status({"state": "waiting_idle"}).reason, "idle")
        compare(status({"state": "waiting_idle",
                        "vetoes": ["display_on"]}).reason, "screen")
        compare(status({"state": "waiting_idle",
                        "vetoes": ["lease"]}).reason, "activity")
        compare(status({"state": "waiting_idle"}).id, "waiting")
    }

    function test_band_status_entering_and_failed() {
        compare(status({"state": "entering"}).id, "entering")
        var failed = status({"state": "failed",
                             "last": {"detail": "helper exited 3"}})
        compare(failed.id, "failed")
        compare(failed.tone, "bad")
        compare(failed.detail, "helper exited 3")
    }

    function test_band_status_vetoes() {
        var charging = status({"state": "suppressed", "vetoes": ["charger"]})
        compare(charging.id, "skipped")
        compare(charging.reason, "charger")
        compare(charging.tone, "normal")
        var battery = status({"state": "suppressed",
                              "vetoes": ["battery_low", "alarm_soon"]})
        compare(battery.reason, "battery_low")
        compare(battery.minBatteryPercent, 20)
        compare(status({"state": "suppressed",
                        "vetoes": ["alarm_soon"]}).reason, "alarm_soon")
        compare(status({"state": "suppressed", "vetoes": []}).reason, "unknown")
        var helper = status({"state": "armed", "vetoes": ["helper_missing"]})
        compare(helper.id, "skipped")
        compare(helper.reason, "helper_missing")
        compare(helper.tone, "warn")
        compare(status({"state": "suppressed",
                        "vetoes": ["charger", "rtc_invalid"]}).reason,
                "rtc_invalid")
    }

    function test_band_status_unknown_state_says_nothing() {
        compare(status({"state": "something_new"}).id, "unknown")
    }

    function test_band_last() {
        function lastOf(last) {
            return PowerManagementUi.bandLast(PowerManagementUi.bandInfoFromJson(
                bandJson({"last": last})))
        }
        compare(lastOf({"entry_epoch": 0}), null)
        compare(PowerManagementUi.bandLast(null), null)
        var timer = lastOf({"entry_epoch": localEpoch(-1, 23, 0),
                            "wake_epoch": localEpoch(0, 7, 0),
                            "exit_cause": "rtc", "hook": "pass"})
        compare(timer.id, "timer")
        compare(timer.time, "07:00")
        compare(timer.tone, "normal")
        // powerd records only the planned wake, so early exits carry no time.
        var key = lastOf({"entry_epoch": 1, "wake_epoch": localEpoch(0, 2, 15),
                          "exit_cause": "key"})
        compare(key.id, "key")
        compare(key.time, "")
        var charger = lastOf({"entry_epoch": 1,
                              "wake_epoch": localEpoch(0, 2, 15),
                              "exit_cause": "charger"})
        compare(charger.id, "charger")
        compare(charger.time, "")
        var ended = lastOf({"entry_epoch": 1, "wake_epoch": localEpoch(0, 2, 15),
                            "exit_cause": "unknown"})
        compare(ended.id, "ended")
        compare(ended.time, "")
        var open = lastOf({"entry_epoch": localEpoch(0, 23, 0)})
        compare(open.id, "entered")
        compare(open.time, "23:00")
        var bad = lastOf({"entry_epoch": 1, "wake_epoch": localEpoch(0, 7, 0),
                          "exit_cause": "rtc", "hook": "fail",
                          "detail": "no ack"})
        compare(bad.tone, "bad")
        compare(bad.detail, "no ack")
    }

    function test_band_estimate() {
        compare(PowerManagementUi.bandEstimate(0.06, 0.31),
                {"kind": "range", "lo": 0.1, "hi": 0.3})
        compare(PowerManagementUi.bandEstimate(0.1, 0.12),
                {"kind": "single", "value": 0.1})
        compare(PowerManagementUi.bandEstimate(0.01, 0.31),
                {"kind": "upto", "hi": 0.3})
        compare(PowerManagementUi.bandEstimate(0, 0.04), {"kind": "tiny"})
        compare(PowerManagementUi.bandEstimate(0, 0), {"kind": "none"})
        compare(PowerManagementUi.bandEstimate(0.5, 0.1), {"kind": "none"})
        compare(PowerManagementUi.bandEstimate("x", 1), {"kind": "none"})
    }

    // ---- BAND mode section -------------------------------------------

    function test_section_renders_the_schedule() {
        serve({})
        var section = makeSection()
        var toggle = find(section, "bandScheduleSwitch")
        compare(toggle.enabled, true)
        compare(toggle.checked, true)
        compare(find(section, "bandBedtimeButton").enabled, true)
        compare(find(section, "bandBedtimeButton").text, "Starts 23:00")
        compare(find(section, "bandWakeButton").text, "Ends 07:00")
        compare(find(section, "bandUnavailableLabel").visible, false)
        compare(find(section, "bandStatusLabel").text,
                "Next: starts at 23:00 (tonight), ends by 07:00")
        compare(find(section, "bandEstimateLabel").text,
                "About 0.1-0.3% battery per hour")
        verify(find(section, "bandCopyLabel").text.indexOf(
            "hold the side key for 15 seconds") >= 0)
        compare(MockBus.callsTo("SetBandSchedule").length, 0)
    }

    function chosenSensors(section) {
        return [find(section, "bandSensorsSteps").chosen,
                find(section, "bandSensorsHeartRate").chosen]
    }

    function test_heart_rate_row_is_selectable_only_when_supported() {
        serve({})
        var section = makeSection()
        var heart = find(section, "bandSensorsHeartRate")
        compare(chosenSensors(section), [true, false])
        compare(find(section, "bandSensorsSteps").enabled, true)
        compare(heart.enabled, false)
        compare(heart.subtitle, "Not supported on this watch")
        compare(find(section, "bandSensorsHint").visible, false)
        mouseClick(heart)
        compare(MockBus.callsTo("SetBandSchedule").length, 0)

        serve({"heart_rate_supported": true, "heart_rate": true})
        section = makeSection()
        heart = find(section, "bandSensorsHeartRate")
        compare(heart.enabled, true)
        compare(heart.subtitle, "Heart rate every 2 minutes")
        compare(chosenSensors(section), [false, true])
        compare(find(section, "bandSensorsHint").visible, true)

        serve({"heart_rate_supported": true, "available": false})
        section = makeSection()
        compare(find(section, "bandSensorsSteps").enabled, false)
        compare(find(section, "bandSensorsHeartRate").enabled, false)
        compare(chosenSensors(section), [false, false])
    }

    function test_sensor_rows_send_only_the_heart_rate_flag() {
        serveWritable({"heart_rate_supported": true})
        var section = makeSection()
        mouseClick(find(section, "bandSensorsHeartRate"))
        compare(setPayloads(), ['{"heart_rate":true}'])
        compare(chosenSensors(section), [false, true])
        compare(find(section, "bandScheduleSwitch").checked, true)
        mouseClick(find(section, "bandSensorsHeartRate"))
        compare(setPayloads(), ['{"heart_rate":true}'])
        mouseClick(find(section, "bandSensorsSteps"))
        compare(setPayloads(), ['{"heart_rate":true}', '{"heart_rate":false}'])
        compare(chosenSensors(section), [true, false])
    }

    function test_sensor_rows_keep_the_stored_value_after_a_failed_save() {
        serve({"heart_rate_supported": true})
        MockBus.handle("SetBandSchedule", function() { return false })
        var section = makeSection()
        var error = find(section, "bandSensorsError")
        compare(error.visible, false)
        mouseClick(find(section, "bandSensorsHeartRate"))
        compare(setPayloads(), ['{"heart_rate":true}'])
        compare(chosenSensors(section), [true, false])
        compare(error.visible, true)
        compare(find(section, "bandScheduleError").visible, false)

        MockBus.fail("SetBandSchedule", "org.freedesktop.DBus.Error.Failed")
        mouseClick(find(section, "bandScheduleSwitch"))
        compare(error.visible, false)
        compare(find(section, "bandScheduleError").visible, true)
        compare(find(section, "bandScheduleSwitch").checked, true)
    }

    function test_section_off_state_shows_unchecked_switch() {
        serve({"enabled": false, "state": "disabled"})
        var section = makeSection()
        compare(find(section, "bandScheduleSwitch").checked, false)
        compare(find(section, "bandScheduleSwitch").enabled, true)
        compare(find(section, "bandStatusLabel").text, "")
        compare(find(section, "bandBedtimeButton").enabled, false)
        compare(find(section, "bandWakeButton").enabled, true)
    }

    function test_section_is_disabled_when_powerd_says_unavailable() {
        serve({"available": false, "enabled": false, "state": "disabled"})
        var section = makeSection()
        compare(find(section, "bandScheduleSwitch").enabled, false)
        compare(find(section, "bandBedtimeButton").enabled, false)
        compare(find(section, "bandWakeButton").enabled, false)
        compare(find(section, "bandUnavailableLabel").visible, true)
        compare(find(section, "bandUnavailableLabel").text,
                "Not available on this build")
    }

    function test_section_is_disabled_when_powerd_lacks_the_method() {
        var section = makeSection()
        compare(MockBus.callsTo("GetBandSchedule").length, 1)
        compare(find(section, "bandScheduleSwitch").enabled, false)
        compare(find(section, "bandScheduleSwitch").checked, false)
        compare(find(section, "bandBedtimeButton").enabled, false)
        compare(find(section, "bandBedtimeButton").text, "Starts --:--")
        compare(find(section, "bandUnavailableLabel").visible, true)
        compare(find(section, "bandStatusLabel").visible, false)
        mouseClick(find(section, "bandScheduleSwitch"))
        mouseClick(find(section, "bandBedtimeButton"))
        compare(MockBus.callsTo("SetBandSchedule").length, 0)
        compare(layerStack.pushed.length, 0)
    }

    function test_section_is_disabled_on_a_garbled_reply() {
        MockBus.handle("GetBandSchedule", function() { return "<html>" })
        var section = makeSection()
        compare(find(section, "bandScheduleSwitch").enabled, false)
        compare(find(section, "bandUnavailableLabel").visible, true)
    }

    function test_section_toggle_sends_exactly_the_enabled_flag() {
        serveWritable({"enabled": false, "state": "disabled"})
        var section = makeSection()
        var toggle = find(section, "bandScheduleSwitch")
        compare(toggle.checked, false)
        mouseClick(toggle)
        compare(setPayloads(), ['{"enabled":true}'])
        compare(toggle.checked, true)
        mouseClick(toggle)
        compare(setPayloads(), ['{"enabled":true}', '{"enabled":false}'])
        compare(toggle.checked, false)
    }

    function test_section_switch_follows_powerd_when_it_refuses() {
        serve({"enabled": false, "state": "disabled"})
        MockBus.handle("SetBandSchedule", function() { return false })
        var section = makeSection()
        var toggle = find(section, "bandScheduleSwitch")
        mouseClick(toggle)
        compare(setPayloads(), ['{"enabled":true}'])
        compare(toggle.checked, false)
        compare(MockBus.callsTo("GetBandSchedule").length, 2)
    }

    function test_section_switch_survives_a_failing_write() {
        serve({"enabled": false, "state": "disabled"})
        MockBus.fail("SetBandSchedule", "org.freedesktop.DBus.Error.Failed")
        var section = makeSection()
        mouseClick(find(section, "bandScheduleSwitch"))
        compare(find(section, "bandScheduleSwitch").checked, false)
        compare(find(section, "bandScheduleSwitch").enabled, true)
    }

    function test_section_status_line_for_each_state() {
        var cases = [
            [{"state": "waiting_idle"}, "Waiting for the watch to be idle"],
            [{"state": "waiting_idle", "vetoes": ["display_on"]},
             "Waiting for the screen to turn off"],
            [{"state": "waiting_idle", "vetoes": ["lease"]},
             "Waiting for a running activity to finish"],
            [{"state": "entering"}, "Powering off now"],
            [{"state": "failed", "last": {"detail": "helper exited 3"}},
             "BAND mode failed: helper exited 3"],
            [{"state": "failed"}, "BAND mode failed to start"],
            [{"state": "suppressed", "vetoes": ["charger"]},
             "Skipped while charging"],
            [{"state": "suppressed", "vetoes": ["battery_low"]},
             "Skipped: battery is below 20%"],
            [{"state": "suppressed", "vetoes": ["alarm_soon"]},
             "Skipped: an alarm is due soon"],
            [{"state": "armed", "vetoes": ["rtc_invalid"]},
             "Unavailable: the watch clock is not set"],
            [{"state": "armed", "vetoes": ["helper_missing"]},
             "Unavailable: the power-off helper is missing"],
            [{"state": "armed", "vetoes": ["exit_hook_missing"]},
             "Unavailable: the restart hook is missing"],
            [{"state": "suppressed", "vetoes": ["window_too_short"]},
             "Skipped: start and end are too close together"],
            [{"state": "suppressed", "vetoes": ["suppressed"]},
             "Skipped until the next start"]
        ]
        for (var i = 0; i < cases.length; i++) {
            MockBus.reset()
            serve(cases[i][0])
            var section = makeSection()
            compare(find(section, "bandStatusLabel").text, cases[i][1],
                    JSON.stringify(cases[i][0]))
            compare(find(section, "bandStatusLabel").visible, true)
            section.destroy()
        }
    }

    function test_section_last_night_line() {
        serve({"last": {"entry_epoch": localEpoch(-1, 23, 0),
                        "wake_epoch": localEpoch(0, 7, 0),
                        "reason": "window", "exit_cause": "rtc",
                        "hook": "pass", "detail": ""}})
        var section = makeSection()
        compare(find(section, "bandLastLabel").text,
                "Last: woke by timer at 07:00")
        section.destroy()

        serve({"last": {"entry_epoch": localEpoch(-1, 23, 0),
                        "wake_epoch": localEpoch(0, 2, 30),
                        "exit_cause": "key", "hook": "pass"}})
        section = makeSection()
        compare(find(section, "bandLastLabel").text,
                "Last: ended early by key hold")
        section.destroy()

        serve({"last": {"entry_epoch": localEpoch(-1, 23, 0),
                        "wake_epoch": localEpoch(0, 3, 10),
                        "exit_cause": "charger", "hook": "pass"}})
        section = makeSection()
        compare(find(section, "bandLastLabel").text,
                "Last: ended early when charging started")
        section.destroy()

        serve({"last": {"entry_epoch": localEpoch(-1, 23, 0),
                        "wake_epoch": localEpoch(0, 3, 10),
                        "exit_cause": "unknown", "hook": "pass"}})
        section = makeSection()
        compare(find(section, "bandLastLabel").text, "Last: ended")
        section.destroy()

        serve({"last": {"entry_epoch": localEpoch(-1, 23, 0),
                        "wake_epoch": localEpoch(0, 7, 0),
                        "exit_cause": "rtc", "hook": "fail",
                        "detail": "no ack"}})
        section = makeSection()
        compare(find(section, "bandLastLabel").text,
                "Last: woke by timer at 07:00 The restart check failed: no ack")
    }

    function test_section_estimate_line_formats() {
        serve({"estimated_percent_per_hour_min": 0.2,
               "estimated_percent_per_hour_max": 0.2})
        var section = makeSection()
        compare(find(section, "bandEstimateLabel").text,
                "About 0.2% battery per hour")
        section.destroy()
        serve({"estimated_percent_per_hour_min": 0,
               "estimated_percent_per_hour_max": 0})
        section = makeSection()
        compare(find(section, "bandEstimateLabel").visible, false)
    }

    function test_section_refreshes_on_band_schedule_changed() {
        serveWritable({"enabled": false, "state": "disabled"})
        var section = makeSection()
        var toggle = find(section, "bandScheduleSwitch")
        compare(toggle.checked, false)
        var before = MockBus.callsTo("GetBandSchedule").length
        MockBus.handle("GetBandSchedule", function() {
            return bandJson({"enabled": true, "wake_minute": 6 * 60 + 30})
        })
        MockBus.emitSignal("BandScheduleChanged")
        compare(MockBus.callsTo("GetBandSchedule").length, before + 1)
        compare(toggle.checked, true)
        compare(find(section, "bandWakeButton").text, "Ends 06:30")
    }

    // ---- BAND mode time edit page ------------------------------------

    function test_buttons_open_the_edit_page_for_their_time() {
        serve({})
        var section = makeSection()
        mouseClick(find(section, "bandBedtimeButton"))
        compare(layerStack.pushed.length, 1)
        compare(layerStack.pushed[0].properties.field, "bedtime")
        compare(layerStack.current.field, "bedtime")
        layerStack.pop(layerStack.current)
        mouseClick(find(section, "bandWakeButton"))
        compare(layerStack.pushed.length, 2)
        compare(layerStack.current.field, "wake")
    }

    function test_edit_page_starts_on_the_stored_time() {
        serve({"bedtime_minute": 22 * 60 + 45, "wake_minute": 6 * 60 + 5})
        var bedtime = createTemporaryObject(
            editPageComponent, pageHost,
            {"field": "bedtime", "width": 360, "height": 900})
        verify(bedtime !== null)
        compare(find(bedtime, "bandHourSpinner").currentIndex, 22)
        compare(find(bedtime, "bandMinuteSpinner").currentIndex, 45)
        var wake = createTemporaryObject(
            editPageComponent, pageHost,
            {"field": "wake", "width": 360, "height": 900})
        compare(find(wake, "bandHourSpinner").currentIndex, 6)
        compare(find(wake, "bandMinuteSpinner").currentIndex, 5)
    }

    function test_editing_a_time_sends_only_that_time() {
        serveWritable({})
        var section = makeSection()
        mouseClick(find(section, "bandBedtimeButton"))
        var page = layerStack.current
        find(page, "bandHourSpinner").currentIndex = 22
        find(page, "bandMinuteSpinner").currentIndex = 30
        find(page, "bandEditConfirmButton").clicked()
        compare(setPayloads(), ['{"bedtime_minute":1350}'])
        compare(layerStack.popped.length, 1)
        compare(layerStack.current, null)

        // The section re-reads the stored schedule when powerd announces
        // the change.
        MockBus.emitSignal("BandScheduleChanged")
        compare(find(section, "bandBedtimeButton").text, "Starts 22:30")
        compare(find(section, "bandWakeButton").text, "Ends 07:00")

        mouseClick(find(section, "bandWakeButton"))
        page = layerStack.current
        compare(find(page, "bandHourSpinner").currentIndex, 7)
        find(page, "bandHourSpinner").currentIndex = 6
        find(page, "bandMinuteSpinner").currentIndex = 45
        find(page, "bandEditConfirmButton").clicked()
        compare(setPayloads()[1], '{"wake_minute":405}')
    }

    function test_edit_page_stays_open_when_powerd_rejects_the_time() {
        serve({})
        MockBus.handle("SetBandSchedule", function() { return false })
        var section = makeSection()
        mouseClick(find(section, "bandWakeButton"))
        var page = layerStack.current
        compare(find(page, "bandEditErrorLabel").visible, false)
        find(page, "bandEditConfirmButton").clicked()
        compare(layerStack.popped.length, 0)
        compare(find(page, "bandEditErrorLabel").visible, true)
    }

    function test_edit_page_stays_open_when_the_write_fails() {
        serve({})
        MockBus.fail("SetBandSchedule", "org.freedesktop.DBus.Error.Failed")
        var section = makeSection()
        mouseClick(find(section, "bandBedtimeButton"))
        find(layerStack.current, "bandEditConfirmButton").clicked()
        compare(layerStack.popped.length, 0)
        compare(find(layerStack.current, "bandEditErrorLabel").visible, true)
    }

    // ---- hosting page ---------------------------------------------------

    function test_page_hosts_the_band_section_instead_of_the_stub() {
        serve({})
        var page = createTemporaryObject(pageComponent, pageHost)
        verify(page !== null)
        verify(find(page, "sleepSectionHeader") !== null)
        verify(find(page, "bandScheduleSwitch") !== null)
        verify(find(page, "bandBedtimeButton") !== null)
        compare(find(page, "deepSleepWindowSwitch"), null)
        compare(find(page, "bandScheduleSwitch").enabled, true)
    }

    function test_page_keeps_the_section_disabled_on_an_older_powerd() {
        var page = createTemporaryObject(pageComponent, pageHost)
        verify(page !== null)
        verify(find(page, "sleepSectionHeader") !== null)
        compare(find(page, "bandScheduleSwitch").enabled, false)
        compare(find(page, "bandUnavailableLabel").visible, true)
    }

    function test_page_shows_only_the_linked_group() {
        serve({})
        var page = createTemporaryObject(
            pageComponent, pageHost, {"highlightSection": "wifi"})
        compare(find(page, "radiosSectionGroup").visible, true)
        compare(find(page, "screenSectionGroup").visible, false)
        compare(find(page, "sleepSectionGroup").visible, false)
    }

    // ---- Sync now -------------------------------------------------------

    function servePhone(state) {
        MockBus.handle("GetPhoneSyncState", function() {
            return JSON.stringify(state)
        })
    }

    function test_sync_now_is_hidden_on_an_older_powerd() {
        var page = createTemporaryObject(pageComponent, pageHost)
        compare(find(page, "phoneSyncSection").visible, false)
    }

    function test_sync_now_shows_what_happens() {
        servePhone({active: false, last_result: ""})
        var answer = "started"
        MockBus.handle("SyncNow", function() { return answer })
        var page = createTemporaryObject(pageComponent, pageHost)
        var button = find(page, "phoneSyncButton")
        var status = find(page, "phoneSyncStatus")
        compare(find(page, "phoneSyncSection").visible, true)
        verify(status.text.indexOf("Turns Bluetooth on") === 0)

        button.clicked()
        compare(MockBus.callsTo("SyncNow").length, 1)
        servePhone({active: true, last_result: ""})
        MockBus.emitSignal("PhoneSyncChanged")
        compare(button.enabled, false)
        verify(status.text.indexOf("Syncing") === 0)

        servePhone({active: false, last_result: "synced",
                    last_synced_ms: localEpoch(0, 9, 5) * 1000})
        MockBus.emitSignal("PhoneSyncChanged")
        compare(button.enabled, true)
        verify(status.text.indexOf("09:05") > 0)

        answer = "airplane"
        button.clicked()
        compare(status.text, "Airplane mode is on.")
        // The next state does not hide why it did not start.
        servePhone({active: false, last_result: "failed"})
        MockBus.emitSignal("PhoneSyncChanged")
        compare(status.text, "Airplane mode is on.")
    }

    function test_sync_now_status_wraps_inside_the_page() {
        servePhone({active: false, last_result: ""})
        var page = createTemporaryObject(pageComponent, pageHost)
        var status = find(page, "phoneSyncStatus")
        verify(status.lineCount > 1)
        verify(status.contentWidth <= status.width)
        verify(status.height >= status.contentHeight)
    }

    // ---- Workout power profiles -----------------------------------------

    function serveWorkouts(assignments) {
        MockBus.handle("GetWorkoutProfiles", function() {
            return JSON.stringify(assignments)
        })
        MockBus.handle("GetWorkoutProfileChoices", function() {
            return JSON.stringify([
                {"id": "week", "name": "Normal",
                 "description": "Everyday sensors.",
                 "heart_rate_ms": 600000, "gps_ms": 0},
                {"id": "health_outdoor", "name": "Outdoor",
                 "description": "", "heart_rate_ms": 1000, "gps_ms": 1000}])
        })
        MockBus.handle("SetWorkoutProfile", function(args) {
            assignments[args[0].value] = args[1].value
            return true
        })
    }

    function test_workout_parsers_reject_broken_replies() {
        var broken = ["", "<html>", "null", "5", "\"x\"", undefined]
        for (var i = 0; i < broken.length; i++) {
            compare(PowerManagementUi.workoutAssignmentsFromJson(broken[i]),
                    null)
            compare(PowerManagementUi.workoutChoicesFromJson(broken[i]), null)
        }
        compare(PowerManagementUi.workoutAssignmentsFromJson("[]"), null)
        compare(PowerManagementUi.workoutChoicesFromJson("{}"), null)
        compare(PowerManagementUi.workoutAssignmentsFromJson('{"other":5}'),
                [{"type": "other", "profileId": ""}])
        compare(PowerManagementUi.workoutChoicesFromJson(
                    '[null,{"name":"x"},{"id":"my_run","gps_ms":-4}]'),
                [{"id": "my_run", "name": "My run", "description": "",
                  "heartRateMs": 0, "gpsMs": 0}])
    }

    function test_workout_page_lists_types_in_order() {
        serveWorkouts({"zumba_dance": "gone_profile", "other": "",
                       "indoor_run": "week", "outdoor_run": "health_outdoor"})
        var page = createTemporaryObject(workoutPageComponent, pageHost)
        verify(page !== null)
        compare(page.assignments.map(function(row) {
            return [page.workoutName(row.type),
                    page.profileName(row.profileId)]
        }), [["Outdoor run", "Outdoor"], ["Indoor run", "Normal"],
             ["Other", "Not set"], ["Zumba dance", "Gone profile"]])
        compare(find(page, "workoutRow_indoor_run").subtitle, "Normal")
        compare(find(page, "workoutLoadError").visible, false)
    }

    function test_workout_page_saves_the_chosen_profile() {
        serveWorkouts({"outdoor_run": "week"})
        var page = createTemporaryObject(workoutPageComponent, pageHost)
        find(page, "workoutRow_outdoor_run").clicked()
        var choices = layerStack.current
        compare(find(choices, "workoutChoice_week").highlight, true)
        compare(find(choices, "workoutChoice_health_outdoor").subtitle,
                "Heart rate every 1 s, GPS every 1 s")
        find(choices, "workoutChoice_health_outdoor").clicked()
        var call = MockBus.callsTo("SetWorkoutProfile")[0]
        compare([call.args[0].value, call.args[1].value],
                ["outdoor_run", "health_outdoor"])
        compare(layerStack.popped.length, 1)
    }

    function test_workout_page_reports_a_refused_change() {
        serveWorkouts({"hike": "week"})
        MockBus.handle("SetWorkoutProfile", function() { return false })
        var page = createTemporaryObject(workoutPageComponent, pageHost)
        find(page, "workoutRow_hike").clicked()
        var choices = layerStack.current
        find(choices, "workoutChoice_health_outdoor").clicked()
        compare(layerStack.popped.length, 0)
        compare(find(choices, "workoutChoiceError").text,
                "Can't change this during a workout")
        compare(find(choices, "workoutChoice_week").highlight, true)

        MockBus.fail("SetWorkoutProfile", "org.freedesktop.DBus.Error.Failed")
        find(choices, "workoutChoice_health_outdoor").clicked()
        compare(find(choices, "workoutChoiceError").text, "Couldn't save")
        compare(layerStack.popped.length, 0)
    }

    function test_workout_page_reports_a_failed_load() {
        var page = createTemporaryObject(workoutPageComponent, pageHost)
        compare(find(page, "workoutLoadError").visible, true)
    }

    // ---- Always-on display and tilt wake --------------------------------

    function test_input_policy_switches_follow_the_backend() {
        var page = createTemporaryObject(pageComponent, pageHost)
        verify(page !== null)
        compare(find(page, "wakeOnTiltSwitch").enabled, true)
        compare(find(page, "alwaysOnDisplaySwitch").enabled, true)
        compare(find(page, "alwaysOnDisplayNote").text,
                "Saved")

        powerdDisplay.inputPolicySupported = false
        compare(find(page, "wakeOnTiltSwitch").enabled, false)
        compare(find(page, "alwaysOnDisplaySwitch").enabled, false)
        compare(find(page, "wakeOnTiltNote").text, "Not supported on this watch")
        compare(find(page, "alwaysOnDisplayNote").text,
                "Not supported on this watch")
        powerdDisplay.inputPolicySupported = true
    }

    function test_input_policy_note_defers_to_an_unknown_state() {
        powerdDisplay.inputPolicySupported = false
        powerdDisplay.stateKnown = false
        powerdDisplay.stateStatus = "unknown"
        var page = createTemporaryObject(pageComponent, pageHost)
        compare(find(page, "alwaysOnDisplaySwitch").enabled, false)
        compare(find(page, "alwaysOnDisplayNote").text,
                "Display policy unavailable: unknown")
        compare(find(page, "wakeOnTiltNote").text,
                "Turn this off to wake only by pressing the button.")
        powerdDisplay.inputPolicySupported = true
        powerdDisplay.stateKnown = true
        powerdDisplay.stateStatus = ""
    }

    // ---- Screen timeout -------------------------------------------------

    function test_timeout_choices_from_json() {
        compare(PowerManagementUi.timeoutChoicesFromJson(
            '{"choices":[5000,30000,120000]}'), [5000, 30000, 120000])
        compare(PowerManagementUi.timeoutChoicesFromJson(
            '{"choices":[5000,"x",-1,1.5,0,60000]}'), [5000, 60000])
        compare(PowerManagementUi.timeoutChoicesFromJson("[5000,7000]"), null)
        compare(PowerManagementUi.timeoutChoicesFromJson('{"choices":[]}'), null)
        compare(PowerManagementUi.timeoutChoicesFromJson('{"choices":5}'), null)
        compare(PowerManagementUi.timeoutChoicesFromJson("not json"), null)
        compare(PowerManagementUi.timeoutChoicesFromJson(undefined), null)
    }

    function test_page_reads_the_timeout_choices_object() {
        MockBus.handle("GetDisplayTimeoutChoicesMs", function() {
            return '{"choices":[5000,30000,120000]}'
        })
        MockBus.handle("GetDisplayTimeoutMs", function() { return 30000 })
        var page = createTemporaryObject(pageComponent, pageHost)
        compare(page.timeoutChoicesMs, [5000, 30000, 120000])
        compare(page.timeoutMs, 30000)
        compare(page.timeoutLabels, ["5 s", "30 s", "2 min"])
        compare(find(page, "screenTimeoutOption").currentIndex, 1)
    }

    function test_page_keeps_default_timeout_choices_on_a_bad_reply() {
        MockBus.handle("GetDisplayTimeoutChoicesMs", function() {
            return "[5000,30000]"
        })
        MockBus.handle("GetDisplayTimeoutMs", function() { return 15000 })
        var page = createTemporaryObject(pageComponent, pageHost)
        compare(page.timeoutChoicesMs,
                [5000, 7000, 15000, 30000, 60000, 120000, 300000])
        compare(page.timeoutMs, 15000)
    }

    function test_rejected_timeout_shows_the_value_powerd_keeps() {
        MockBus.handle("GetDisplayTimeoutMs", function() { return 7000 })
        MockBus.handle("SetDisplayTimeoutMs", function() { return false })
        var page = createTemporaryObject(pageComponent, pageHost)
        compare(page.timeoutMs, 7000)
        find(page, "screenTimeoutOption").valueChanged(60000)
        compare(MockBus.callsTo("SetDisplayTimeoutMs").length, 1)
        compare(page.timeoutMs, 7000)
    }

    function test_failed_timeout_write_shows_the_value_powerd_keeps() {
        MockBus.handle("GetDisplayTimeoutMs", function() { return 7000 })
        MockBus.fail("SetDisplayTimeoutMs", "org.freedesktop.DBus.Error.NoReply")
        var page = createTemporaryObject(pageComponent, pageHost)
        find(page, "screenTimeoutOption").valueChanged(60000)
        compare(page.timeoutMs, 7000)
    }

    function test_accepted_timeout_is_not_read_back() {
        MockBus.handle("GetDisplayTimeoutMs", function() { return 7000 })
        MockBus.handle("SetDisplayTimeoutMs", function() { return true })
        var page = createTemporaryObject(pageComponent, pageHost)
        var reads = MockBus.callsTo("GetDisplayTimeoutMs").length
        find(page, "screenTimeoutOption").valueChanged(60000)
        compare(page.timeoutMs, 60000)
        compare(MockBus.callsTo("GetDisplayTimeoutMs").length, reads)
    }

    // ---- Start now ------------------------------------------------------

    function test_start_now_stays_off_until_the_next_wake_up() {
        var evening = new Date(2026, 5, 10, 21, 0).getTime() / 1000
        compare(PowerManagementUi.startNowSeconds(23 * 60, evening), 7200)
        compare(PowerManagementUi.startNowSeconds(7 * 60, evening), 25200)
        compare(PowerManagementUi.startNowSeconds(21 * 60 + 1, evening), 240)
    }

    function test_start_button_opens_the_start_page() {
        serve({})
        var section = makeSection()
        mouseClick(find(section, "bandStartButton"))
        compare(layerStack.pushed.length, 1)
        verify(find(layerStack.current, "bandStartConfirmButton") !== null)
    }

    function test_start_now_asks_for_entry_once_the_screen_is_off() {
        serve({})
        MockBus.handle("EnterBand", function() {
            return '{"ok":true,"detail":"waiting_display_off"}'
        })
        var page = createTemporaryObject(startPageComponent, pageHost)
        var button = find(page, "bandStartConfirmButton")
        mouseClick(button)
        var calls = MockBus.callsTo("EnterBand")
        compare(calls.length, 1)
        verify(/^idle:\d+$/.test(MockBus.payloadOf(calls[0])))
        compare(find(page, "bandStartStatus").text, "Powering off now")
        compare(button.enabled, false)
    }

    function test_start_now_shows_why_powerd_refused() {
        serve({})
        MockBus.handle("EnterBand", function() {
            return '{"ok":false,"detail":"vetoes=display_on,charger"}'
        })
        var page = createTemporaryObject(startPageComponent, pageHost)
        mouseClick(find(page, "bandStartConfirmButton"))
        compare(find(page, "bandStartStatus").text,
                "Take the watch off the charger first.")
    }

    function test_start_now_is_blocked_while_charging() {
        serve({"vetoes": ["charger"]})
        MockBus.handle("EnterBand", function() {
            return '{"ok":true,"detail":"waiting_display_off"}'
        })
        var page = createTemporaryObject(startPageComponent, pageHost)
        var button = find(page, "bandStartConfirmButton")
        compare(button.opacity < 1, true)
        compare(find(page, "bandStartStatus").text,
                "Take the watch off the charger first.")
        mouseClick(button)
        compare(MockBus.callsTo("EnterBand").length, 0)
    }

    function test_start_now_tap_while_vetoed_rechecks_the_reason() {
        serve({"vetoes": ["charger"]})
        MockBus.handle("EnterBand", function() {
            return '{"ok":true,"detail":"waiting_display_off"}'
        })
        var page = createTemporaryObject(startPageComponent, pageHost)
        var button = find(page, "bandStartConfirmButton")
        var reads = MockBus.callsTo("GetBandSchedule").length

        // The charger came off without powerd announcing a new schedule.
        serve({"vetoes": ["lease"]})
        mouseClick(button)
        compare(MockBus.callsTo("GetBandSchedule").length, reads + 1)
        compare(MockBus.callsTo("EnterBand").length, 0)
        compare(find(page, "bandStartStatus").text,
                "A workout or other activity is still running.")

        serve({})
        mouseClick(button)
        compare(MockBus.callsTo("EnterBand").length, 0)
        compare(find(page, "bandStartStatus").text, "")
        compare(button.opacity, 1)

        mouseClick(button)
        compare(MockBus.callsTo("EnterBand").length, 1)
    }

    function test_start_now_rechecks_when_the_charger_changes() {
        serve({})
        var page = createTemporaryObject(startPageComponent, pageHost)
        compare(find(page, "bandStartStatus").text, "")
        var reads = MockBus.callsTo("GetBandSchedule").length

        serve({"vetoes": ["charger"]})
        powerdDisplay.chargerConnected = true
        compare(MockBus.callsTo("GetBandSchedule").length, reads + 1)
        compare(find(page, "bandStartStatus").text,
                "Take the watch off the charger first.")

        serve({})
        powerdDisplay.chargerConnected = false
        compare(MockBus.callsTo("GetBandSchedule").length, reads + 2)
        compare(find(page, "bandStartStatus").text, "")
    }

    function test_start_now_rechecks_when_shown_again() {
        serve({"vetoes": ["lease"]})
        var page = createTemporaryObject(startPageComponent, pageHost)
        compare(find(page, "bandStartStatus").text,
                "A workout or other activity is still running.")
        var reads = MockBus.callsTo("GetBandSchedule").length

        page.visible = false
        compare(MockBus.callsTo("GetBandSchedule").length, reads)
        serve({})
        page.visible = true
        compare(MockBus.callsTo("GetBandSchedule").length, reads + 1)
        compare(find(page, "bandStartStatus").text, "")
    }

    // ---- previously covered helpers -------------------------------------

    function test_timeout_label_matches_default_7s() {
        compare(PowerManagementUi.timeoutLabel(7000), "7 s")
    }

    function test_timeout_label_sub_second_uses_ms() {
        compare(PowerManagementUi.timeoutLabel(500), "500 ms")
    }

    function test_timeout_label_sub_minute_rounds_to_seconds() {
        compare(PowerManagementUi.timeoutLabel(5000), "5 s")
        compare(PowerManagementUi.timeoutLabel(15000), "15 s")
        compare(PowerManagementUi.timeoutLabel(30000), "30 s")
    }

    function test_timeout_label_minute_and_up_uses_minutes() {
        compare(PowerManagementUi.timeoutLabel(60000), "1 min")
        compare(PowerManagementUi.timeoutLabel(120000), "2 min")
        compare(PowerManagementUi.timeoutLabel(300000), "5 min")
    }

    function test_timeout_labels_covers_full_default_choice_list() {
        var choices = [5000, 7000, 15000, 30000, 60000, 120000, 300000]
        var labels = PowerManagementUi.timeoutLabels(choices)
        compare(labels, ["5 s", "7 s", "15 s", "30 s", "1 min", "2 min", "5 min"])
    }

    function test_sync_interval_text_off_and_minutes_and_hours() {
        compare(SyncSchedule.intervalText(0, "Off"), "Off")
        compare(SyncSchedule.intervalText(30, "Off"), "30 min")
        compare(SyncSchedule.intervalText(1440, "Off"), "24 h")
    }

    function test_sync_interval_text_reused_for_radio_off_schedule() {
        // Same function, different "zero" label: the off-schedule page
        // means "Not set" where the sync page means "Off".
        compare(SyncSchedule.intervalText(0, "Not set"), "Not set")
        compare(SyncSchedule.intervalText(60, "Not set"), "1 h")
    }

    function test_sync_index_of_interval_falls_back_to_zero() {
        compare(SyncSchedule.indexOfInterval(60), 2)
        compare(SyncSchedule.indexOfInterval(360), 5)
        compare(SyncSchedule.indexOfInterval(999999), 0)
    }

    function test_sync_clock_text_pads_hours_and_minutes() {
        compare(SyncSchedule.clockText(0), "00:00")
        compare(SyncSchedule.clockText(65), "01:05")
        compare(SyncSchedule.clockText(23 * 60 + 59), "23:59")
    }
}
