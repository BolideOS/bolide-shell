import QtQuick 2.9
import QtTest 1.1
import "../src/qml/glances/AlarmGlance.js" as AlarmGlance

// The next time an alarm rings and which alarms the Alarm glance lists. The
// clock is always an argument. Run with
//   qmltestrunner tests/tst_alarmglance.qml
TestCase {
    name: "AlarmGlance"

    // Wednesday 2026-03-11 10:00 local time.
    readonly property real wed10: new Date(2026, 2, 11, 10, 0, 0, 0).getTime()

    function at(day, hour, minute) {
        return new Date(2026, 2, day, hour, minute, 0, 0).getTime()
    }

    function test_a_one_shot_alarm_rings_today_if_still_ahead() {
        compare(AlarmGlance.nextRing(wed10, 11, 30, ""), at(11, 11, 30))
    }

    function test_a_one_shot_alarm_that_has_passed_rings_tomorrow() {
        compare(AlarmGlance.nextRing(wed10, 7, 15, ""), at(12, 7, 15))
    }

    function test_an_alarm_at_this_exact_minute_waits_a_day() {
        compare(AlarmGlance.nextRing(wed10, 10, 0, ""), at(12, 10, 0))
    }

    function test_weekday_letters_are_case_sensitive() {
        // Wednesday 10:00; "t" is Tuesday, "T" is Thursday.
        compare(AlarmGlance.nextRing(wed10, 12, 0, "T"), at(12, 12, 0))
        compare(AlarmGlance.nextRing(wed10, 12, 0, "t"), at(17, 12, 0))
        compare(AlarmGlance.nextRing(wed10, 12, 0, "w"), at(11, 12, 0))
        // Saturday is "s", Sunday "S".
        compare(AlarmGlance.nextRing(wed10, 12, 0, "s"), at(14, 12, 0))
        compare(AlarmGlance.nextRing(wed10, 12, 0, "S"), at(15, 12, 0))
    }

    function test_weekdays_skip_the_weekend() {
        // Friday 2026-03-13 18:00: the next weekday ring is Monday.
        var fri = new Date(2026, 2, 13, 18, 0, 0, 0).getTime()
        compare(AlarmGlance.nextRing(fri, 6, 45, "mtwTf"), at(16, 6, 45))
        compare(AlarmGlance.nextRing(fri, 6, 45, "sS"), at(14, 6, 45))
    }

    function test_a_weekly_alarm_that_just_rang_comes_back_in_a_week() {
        compare(AlarmGlance.nextRing(wed10, 9, 0, "w"), at(18, 9, 0))
    }

    function test_bad_input_never_rings() {
        compare(AlarmGlance.nextRing(wed10, 24, 0, ""), -1)
        compare(AlarmGlance.nextRing(wed10, 7, 60, ""), -1)
        compare(AlarmGlance.nextRing(wed10, -1, 0, ""), -1)
        compare(AlarmGlance.nextRing(wed10, "7", 0, ""), -1)
        compare(AlarmGlance.nextRing(NaN, 7, 0, ""), -1)
        // Days that name no weekday never ring (timed adds no recurrence).
        compare(AlarmGlance.nextRing(wed10, 7, 0, "xyz"), -1)
    }

    function test_summary_lists_enabled_alarms_soonest_first() {
        var s = AlarmGlance.summary(wed10, [
            { hour: 6, minute: 30, enabled: true, days: "mtwTfsS" },
            { hour: 22, minute: 0, enabled: true, days: "" },
            { hour: 12, minute: 0, enabled: false, days: "" },
            { hour: 11, minute: 15, enabled: true, days: "w" }
        ])
        compare(s.state, "ready")
        compare(s.alarms.length, 3)
        compare(s.alarms[0].hour, 11)
        compare(s.alarms[0].minute, 15)
        compare(s.alarms[0].nextMs, at(11, 11, 15))
        compare(s.alarms[1].nextMs, at(11, 22, 0))
        compare(s.alarms[2].nextMs, at(12, 6, 30))
        compare(s.alarms[0].dayOffset, 0)
        compare(s.alarms[2].dayOffset, 1)
        compare(s.nextMs, at(11, 11, 15))
        compare(s.nextDayOffset, 0)
    }

    function test_two_alarms_at_the_same_time_are_listed_once() {
        var s = AlarmGlance.summary(wed10, [
            { hour: 7, minute: 0, enabled: true, days: "" },
            { hour: 7, minute: 0, enabled: true, days: "mtwTfsS" }
        ])
        compare(s.alarms.length, 1)
    }

    function test_no_enabled_alarm_is_an_empty_ready_state() {
        var s = AlarmGlance.summary(wed10, [
            { hour: 7, minute: 0, enabled: false, days: "" }
        ])
        compare(s.state, "ready")
        compare(s.alarms.length, 0)
        compare(s.nextMs, -1)
        compare(AlarmGlance.summary(wed10, []).alarms.length, 0)
        compare(AlarmGlance.summary(wed10, null).alarms.length, 0)
    }

    function test_the_day_offset_counts_calendar_days_not_hours() {
        // 23:50 to 00:10 is tomorrow even though it is 20 minutes away.
        var late = new Date(2026, 2, 11, 23, 50, 0, 0).getTime()
        var s = AlarmGlance.summary(late, [
            { hour: 0, minute: 10, enabled: true, days: "" }
        ])
        compare(s.alarms[0].dayOffset, 1)
        compare(s.nextDayOffset, 1)
    }
}
