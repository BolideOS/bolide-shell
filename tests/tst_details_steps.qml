import QtQuick 2.9
import QtTest 1.1
import "../src/qml/details/DetailsSteps.js" as Steps
import "../src/qml/details/DetailsDaily.js" as Daily
import "../src/qml/details/DetailModel.js" as Model

// The Steps detail (GLANCE_DETAILS.md): steps against the goal with the
// last 12 hours, the week as bars and the week's distance. Run with
//   qmltestrunner tests/tst_details_steps.qml
TestCase {
    name: "DetailsSteps"

    // Friday 15 May 2026, 14:30 local.
    readonly property real now: new Date(2026, 4, 15, 14, 30).getTime()

    function hour(h, day) {
        return new Date(2026, 4, day === undefined ? 15 : day, h).getTime()
    }
    function dayStart(day) { return new Date(2026, 4, day).getTime() }

    function detail(extra) {
        var hours = []
        var total = 0
        for (var i = 0; i < 12; i++) {
            var h = 3 + i
            var steps = h >= 7 ? 300 : 0
            total += steps
            hours.push(steps > 0 || h > 8 ? { t: hour(h), steps: steps,
                                              total: total }
                                          : { t: hour(h) })
        }
        var d = {
            v: 1, available: true,
            today: { steps: 2400, goal: 7500, goalSource: "default",
                     progress: 0.32 },
            last12h: hours,
            week: [],
            weekAvgSteps: 10054,
            distanceWeek: [],
            weekAvgDistanceM: 9100, strideM: 0.72, strideSource: "height"
        }
        var s = [8200, 11000, 7600, 5200, 9000, 14500, 3600]
        for (var j = 0; j < 7; j++) {
            d.week.push({ t: dayStart(9 + j), steps: s[j], goal: 7500,
                          goalMet: s[j] >= 7500 })
            d.distanceWeek.push({ t: dayStart(9 + j), meters: s[j] * 0.72,
                                  source: j === 4 ? "mixed" : "stride" })
        }
        for (var k in extra)
            d[k] = extra[k]
        return d
    }

    function ctx(d, extra) {
        var c = { nowMs: now, use12h: false, miles: false, detail: d }
        for (var k in extra)
            c[k] = extra[k]
        return c
    }

    function test_three_pages_validate() {
        var pages = Steps.build(ctx(detail()))
        compare(pages.length, 3)
        compare(pages[0].id, "today")
        compare(pages[1].id, "week")
        compare(pages[2].id, "distance")
        compare(Model.validatePages(pages).length, 0)
    }

    function test_today_page_shows_steps_goal_and_the_running_total() {
        var p = Steps.build(ctx(detail()))[0]
        compare(p.header.value, "2,400")
        compare(p.header.label, "/ 7,500")
        compare(p.header.sub, "Recommended daily steps")
        compare(p.footer, "Last 12 hours")
        compare(p.body.kind, "trend")
        compare(p.body.points.length, 12)
        // Leading quiet hours before the first reading stay empty, a quiet
        // hour afterwards carries the total.
        compare(p.body.points[0], null)
        compare(p.body.points[11], 2400)
        compare(p.body.min, 0)
        // The labels are every third hour so they do not collide.
        var shown = p.body.labels.filter(function(l) { return l !== "" })
        compare(shown.length, 4)
        compare(p.body.labels[11], "14")
    }

    function test_goal_notes_follow_the_source() {
        compare(Steps.build(ctx(detail({ today: { steps: 1, goal: 9000,
            goalSource: "user" } })))[0].header.sub, "Your daily goal")
        compare(Steps.build(ctx(detail({ today: { steps: 1, goal: 9000,
            goalSource: "adaptive" } })))[0].header.sub,
            "Goal follows your week")
    }

    function test_the_total_starts_again_after_midnight() {
        var hours = []
        for (var i = 0; i < 12; i++) {
            hours.push({ t: new Date(2026, 4, 14, 22 + i).getTime() })
        }
        // 22:00 23:00 | 00:00 01:00 ...: yesterday's total of 8000, then no data.
        hours[0].total = 7000
        hours[1].total = 8000
        var p = Steps.build(ctx(detail({ last12h: hours })))[0]
        compare(p.body.points[1], 8000)
        compare(p.body.points[2], 0)
        compare(p.body.points[3], 0)
    }

    function test_no_steps_in_twelve_hours_says_so_on_the_first_page() {
        var hours = []
        for (var i = 0; i < 12; i++)
            hours.push({ t: hour(3 + i) })
        var p = Steps.build(ctx(detail({ last12h: hours })))[0]
        compare(p.body.kind, "text")
        compare(p.body.text, "No steps counted in the last 12 hours")
        compare(p.header.value, "2,400")
    }

    function test_week_page_marks_days_at_goal_and_shows_the_average() {
        var p = Steps.build(ctx(detail()))[1]
        compare(p.header.value, "10,054")
        compare(p.header.unit, "avg")
        compare(p.header.sub, "5 days at goal")
        compare(p.body.kind, "bars")
        compare(p.body.items.length, 7)
        compare(p.body.goal, 7500)
        compare(p.body.items[0].label, "S")      // Saturday 9 May
        compare(p.body.items[0].value, 8200)
        compare(p.body.items[0].color, "green")
        compare(p.body.items[3].color, "steps")  // 5200: not at goal
        compare(p.body.items[6].label, "F")
        compare(p.footer, "Goal 7,500")
        var one = Steps.build(ctx(detail({ week: [
            { t: dayStart(15), steps: 8000, goal: 7500, goalMet: true }] })))[1]
        compare(one.header.sub, "1 day at goal")
    }

    function test_distance_page_converts_to_miles_and_names_its_basis() {
        var km = Steps.build(ctx(detail()))[2]
        compare(km.header.value, "9.1")
        compare(km.header.unit, "km avg")
        compare(km.body.items.length, 7)
        compare(km.body.items[0].value, 8200 * 0.72)
        compare(km.footer, "Stride 0.72 m from your height, GPS where recorded")
        var mi = Steps.build(ctx(detail(), { miles: true }))[2]
        compare(mi.header.value, "5.7")
        compare(mi.header.unit, "mi avg")
        compare(mi.footer, "Stride 2.4 ft from your height, GPS where recorded")
        var plain = Steps.build(ctx(detail({ distanceWeek: [
            { t: dayStart(15), meters: 5000, source: "stride" }],
            strideM: 0 })))[2]
        compare(plain.footer, "Estimated from steps")
    }

    function test_missing_weeks_leave_only_the_first_page() {
        var pages = Steps.build(ctx(detail({ week: [], distanceWeek: [] })))
        compare(pages.length, 1)
    }

    function test_no_steps_says_so() {
        for (var d of [null, { v: 1, available: false, reason: "no-data" },
                       detail({ v: 2 }), { v: 1, available: true }]) {
            var pages = Steps.build(ctx(d))
            compare(pages.length, 1)
            compare(pages[0].body.text, "No steps yet")
        }
    }

    function test_daily_helpers() {
        compare(Daily.count(10054.4), "10,054")
        compare(Daily.count(undefined), "0")
        compare(Daily.dayInitial(dayStart(11)), "M")
        compare(Daily.distanceValue(1609.344, true, 2), "1.00")
        compare(Daily.distanceValue(2500, false, 1), "2.5")
    }
}
