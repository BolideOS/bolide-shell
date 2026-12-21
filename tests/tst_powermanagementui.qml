import QtQuick 2.9
import QtTest 1.1
import "../src/qml/settings/SyncSchedule.js" as SyncSchedule
import "../src/qml/settings/PowerManagementUi.js" as PowerManagementUi

// Pure-logic coverage for the Power management page's helpers: the
// screen-timeout label formatting (PowerManagementUi.js, new) and the
// interval/clock formatting shared by the sync-on and sync-off ("radio
// off") schedule rows (SyncSchedule.js, previously untested even though
// it already backed SyncSchedulePage/SyncScheduleEditPage).
TestCase {
    name: "PowerManagementUi"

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
        // means "Always on" where the sync page means "Off".
        compare(SyncSchedule.intervalText(0, "Always on"), "Always on")
        compare(SyncSchedule.intervalText(60, "Always on"), "1 h")
    }

    function test_sync_index_of_interval_falls_back_to_zero() {
        compare(SyncSchedule.indexOfInterval(60), 2)
        compare(SyncSchedule.indexOfInterval(999999), 0)
    }

    function test_sync_clock_text_pads_hours_and_minutes() {
        compare(SyncSchedule.clockText(0), "00:00")
        compare(SyncSchedule.clockText(65), "01:05")
        compare(SyncSchedule.clockText(23 * 60 + 59), "23:59")
    }
}
