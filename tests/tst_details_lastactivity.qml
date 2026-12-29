import QtQuick 2.9
import QtTest 1.1
import "../src/qml/details/DetailsLastActivity.js" as LastActivity
import "../src/qml/details/DetailModel.js" as Model
import "../src/qml/GlanceData.js" as GlanceData
import "../src/qml/GlanceCatalog.js" as Catalog

// The Last Activity glance row and detail (GLANCE_DETAILS.md): the last
// workout's day, distance, time, pace and the week's distance for the same
// kind of activity. Run with
//   qmltestrunner tests/tst_details_lastactivity.qml
TestCase {
    name: "DetailsLastActivity"

    // Friday 15 May 2026, 10:30 local.
    readonly property real now: new Date(2026, 4, 15, 10, 30).getTime()
    readonly property real thursday: new Date(2026, 4, 14, 7, 5).getTime()

    function detail(extra, workout) {
        var d = {
            v: 1, available: true,
            workout: {
                startMs: thursday, type: "run", name: "Morning run",
                durationSec: 4217, distanceM: 15010, paceSecPerKm: 281,
                avgHr: 152, maxHr: 171, calories: 930, ascentM: 120
            },
            weekly: { distanceM: 31000, count: 3 }
        }
        for (var k in workout)
            d.workout[k] = workout[k]
        for (var j in extra)
            d[j] = extra[j]
        return d
    }

    function ctx(d, extra) {
        var c = { nowMs: now, use12h: false, miles: false, detail: d }
        for (var k in extra)
            c[k] = extra[k]
        return c
    }

    function test_two_pages_validate() {
        var pages = LastActivity.build(ctx(detail()))
        compare(pages.length, 2)
        compare(pages[0].id, "activity")
        compare(pages[1].id, "details")
        compare(Model.validatePages(pages).length, 0)
    }

    function test_summary_page_reads_like_the_reference() {
        var p = LastActivity.build(ctx(detail()))[0]
        compare(p.header.value, "15.01")
        compare(p.header.unit, "km")
        compare(p.header.label, "Yesterday")
        compare(p.header.sub, "Morning run \u00b7 07:05")
        var items = p.body.items
        compare(items[0].label, "Time")
        compare(items[0].value, "1:10:17")
        compare(items[1].label, "Pace")
        compare(items[1].value, "4:41 /km")
        compare(items[2].label, "Weekly")
        compare(items[2].value, "31.00 km")
        compare(items[2].sub, "3 activities this week")
        // Starting a workout is the Start Workout glance's job.
        verify(!p.action)
    }

    function test_history_pages_follow_the_summary() {
        var history = []
        for (var i = 0; i < 6; i++)
            history.push({ startMs: now - i * 86400000 - 3600000,
                           type: "yoga", name: "", durationSec: 600 + i,
                           distanceM: 0, avgHr: i === 0 ? 98 : 0 })
        history[1].type = "run"
        history[1].distanceM = 5200
        var pages = LastActivity.build(ctx(detail({ history: history })))
        compare(pages.map(function(p) { return p.id }),
                ["activity", "history", "history1", "details"])
        compare(Model.validatePages(pages).length, 0)
        compare(pages[1].body.items.length, 3)
        compare(pages[2].body.items.length, 3)
        compare(pages[1].body.items[0].label, "Yoga")
        compare(pages[1].body.items[0].sub, "Today 09:30 \u00b7 98 bpm")
        compare(pages[1].body.items[0].value, "10:00")
        compare(pages[1].body.items[1].sub,
                "Yesterday 09:30 \u00b7 5.20 km")
        compare(pages[1].body.items[2].sub, "Wed 09:30")
        compare(pages[2].body.items[0].label, "Yoga")
    }

    function test_weekday_and_twelve_hour_clock() {
        var older = LastActivity.build(ctx(
            detail({}, { startMs: new Date(2026, 4, 11, 17, 40).getTime() }),
            { use12h: true }))[0]
        compare(older.header.label, "Monday")
        compare(older.header.sub, "Morning run \u00b7 05:40 PM")
    }

    function test_miles_convert_distance_pace_weekly_and_ascent() {
        var pages = LastActivity.build(ctx(detail(), { miles: true }))
        compare(pages[0].header.value, "9.33")
        compare(pages[0].header.unit, "mi")
        compare(pages[0].body.items[1].value, "7:32 /mi")
        compare(pages[0].body.items[2].value, "19.26 mi")
        compare(pages[1].body.items[3].value, "+394 ft")
    }

    function test_details_page_lists_only_what_was_recorded() {
        var p = LastActivity.build(ctx(detail()))[1]
        compare(p.body.items.length, 4)
        compare(p.body.items[0].value, "152 bpm")
        compare(p.body.items[1].value, "171 bpm")
        compare(p.body.items[2].value, "930 kcal")
        compare(p.body.items[3].value, "+120 m")
        var some = LastActivity.build(ctx(detail({}, {
            maxHr: 0, calories: 0, ascentM: 0 })))[1]
        compare(some.body.items.length, 1)
        compare(some.body.items[0].value, "152 bpm")
        // Nothing recorded: no second page at all.
        var none = LastActivity.build(ctx(detail({}, {
            avgHr: 0, maxHr: 0, calories: 0, ascentM: 0 })))
        compare(none.length, 1)
    }

    function test_activity_without_distance_leads_with_its_time() {
        var p = LastActivity.build(ctx(detail({}, {
            type: "strength", name: "Gym", distanceM: 0,
            paceSecPerKm: 0, durationSec: 2700 })))[0]
        compare(p.header.value, "45:00")
        compare(p.header.unit, "")
        compare(p.body.items.length, 1)
        compare(p.body.items[0].label, "Weekly")
        var one = LastActivity.build(ctx(detail({
            weekly: { distanceM: 0, count: 1 } }, { distanceM: 0 })))[0]
        compare(one.body.items[one.body.items.length - 1].sub,
                "1 activity this week")
    }

    function test_no_activity_says_so() {
        var none = LastActivity.build(ctx({ v: 1, available: false,
                                            reason: "no-data" }))
        compare(none.length, 1)
        compare(none[0].body.text, "No activity yet")
        compare(LastActivity.build(ctx(null))[0].body.text, "No activity yet")
        compare(LastActivity.build(ctx(detail({ v: 2 })))[0].body.text,
                "No activity yet")
        compare(LastActivity.build(ctx(detail({}, { startMs: 0 })))[0]
                .body.text, "No activity yet")
    }

    function test_catalogue_entry_opens_the_detail_and_draws_two_values() {
        var e = Catalog.entry("workouts", [])
        compare(e.title, "Last Activity")
        compare(e.layout, "value-pair")
        compare(e.target, "detail")
        compare(e.detail, "last-activity-detail")
        compare(e.fitnessId, "recent-activity")
        var m = GlanceData.cardModel(
            e, { id: "recent-activity", available: true,
                 value: "15.01 km", valueLeft: "15.01 km",
                 valueRight: "1:10:17" }, null, {})
        verify(!m.noData)
        compare(m.textLeft, "15.01 km")
        compare(m.textRight, "1:10:17")
        var empty = GlanceData.cardModel(e, null, null, {})
        verify(empty.noData)
        compare(empty.textLeft, "No workouts yet")
    }
}
