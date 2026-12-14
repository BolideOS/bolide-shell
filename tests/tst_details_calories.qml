import QtQuick 2.9
import QtTest 1.1
import "../src/qml/details/DetailsCalories.js" as Calories
import "../src/qml/details/DetailsDaily.js" as Daily
import "../src/qml/details/DetailModel.js" as Model

// The Calories detail (GLANCE_DETAILS.md): the energy burnt so far with its
// active and rest split and the projected total, then the week's active
// energy. Run with
//   qmltestrunner tests/tst_details_calories.qml
TestCase {
    name: "DetailsCalories"

    // Friday 15 May 2026, 14:30 local.
    readonly property real now: new Date(2026, 4, 15, 14, 30).getTime()

    function dayStart(day) { return new Date(2026, 4, day).getTime() }

    function detail(extra) {
        var d = {
            v: 1, available: true,
            today: { total: 1109, rest: 1088, active: 21,
                     projectedTotal: 1824, projectedActive: 60,
                     bmr: 1700, bmrFormula: "mifflin-st-jeor" },
            week: [],
            weekAvgActive: 451
        }
        var a = [180, 520, 640, 300, 760, 900, 21]
        for (var i = 0; i < 7; i++)
            d.week.push({ t: dayStart(9 + i), active: a[i] })
        for (var k in extra)
            d[k] = extra[k]
        return d
    }

    function ctx(d, extra) {
        var c = { nowMs: now, detail: d }
        for (var k in extra)
            c[k] = extra[k]
        return c
    }

    function test_two_pages_validate() {
        var pages = Calories.build(ctx(detail()))
        compare(pages.length, 2)
        compare(pages[0].id, "today")
        compare(pages[1].id, "week")
        compare(Model.validatePages(pages).length, 0)
    }

    function test_today_page_shows_the_total_and_its_split() {
        var p = Calories.build(ctx(detail()))[0]
        compare(p.header.value, "1,109")
        compare(p.header.unit, "kcal")
        compare(p.header.label, "Burnt so far")
        compare(p.header.sub, "Rest by Mifflin-St Jeor")
        compare(p.body.kind, "strip")
        var legend = p.body.legend
        compare(legend.length, 3)
        compare(legend[0].label, "Active")
        compare(legend[0].value, "21")
        compare(legend[1].label, "Rest")
        compare(legend[1].value, "1,088")
        compare(legend[2].label, "Projected total")
        compare(legend[2].value, "1,824")
        compare(p.footer, "Estimate for today")
    }

    function test_the_bar_fills_to_the_share_of_the_projected_day() {
        var p = Calories.build(ctx(detail()))[0]
        var segs = p.body.bar.segments
        compare(segs.length, 1)
        compare(segs[0].from, 0)
        fuzzyCompare(segs[0].to, 1109 / 1824, 0.0001)
        compare(p.body.bar.track, true)
        // A total past the projection (a very active day) fills the bar, no more.
        var over = Calories.build(ctx(detail({ today: { total: 2000, rest: 1500,
            active: 500, projectedTotal: 1900, bmrFormula: "katch-mcardle" } })))[0]
        compare(over.body.bar.segments[0].to, 1)
        compare(over.header.sub, "Rest by Katch-McArdle")
    }

    function test_nothing_burnt_yet_draws_an_empty_track() {
        var p = Calories.build(ctx(detail({ today: { total: 0, rest: 0,
            active: 0, projectedTotal: 1800 } })))[0]
        compare(p.header.value, "0")
        compare(p.body.bar.segments[0].to, 0)
        compare(Model.validate(p).length, 0)
    }

    function test_an_unknown_part_reads_as_dashes_and_no_formula_is_named() {
        var p = Calories.build(ctx(detail({ today: { total: 900,
            projectedTotal: 1800 } })))[0]
        compare(p.header.sub, "")
        compare(p.body.legend[0].value, "--")
        compare(p.body.legend[1].value, "--")
    }

    function test_an_average_profile_is_said_on_the_first_page() {
        var p = Calories.build(ctx(detail({ assumedProfile: true })))[0]
        compare(p.footer, "Average profile used")
    }

    function test_week_page_shows_the_average_and_a_bar_per_day() {
        var p = Calories.build(ctx(detail()))[1]
        compare(p.header.value, "451")
        compare(p.header.unit, "avg")
        compare(p.header.label, "Active calories")
        compare(p.body.kind, "bars")
        compare(p.body.items.length, 7)
        compare(p.body.items[0].label, "S")     // Saturday 9 May
        compare(p.body.items[0].value, 180)
        compare(p.body.items[5].value, 900)
        compare(p.body.items[6].label, "F")
        compare(p.body.items[6].value, 21)
        compare(p.body.items[0].color, "orange")
        compare(p.body.goal, 0)
    }

    function test_a_day_without_energy_is_a_hairline() {
        var d = detail()
        d.week[2].active = 0
        d.week[3].active = null
        var items = Calories.build(ctx(d))[1].body.items
        compare(items[2].value, 0)
        compare(items[3].value, 0)
    }

    function test_without_a_week_there_is_one_page() {
        var pages = Calories.build(ctx(detail({ week: [] })))
        compare(pages.length, 1)
        compare(pages[0].id, "today")
    }

    function test_empty_states() {
        var cases = [undefined, null, {}, { v: 2, available: true,
                         today: { total: 5 } },
                     { v: 1, available: false, reason: "no-data" },
                     { v: 1, available: true, today: { total: "x" } }]
        for (var i = 0; i < cases.length; i++) {
            var pages = Calories.build(ctx(cases[i]))
            compare(pages.length, 1, "case " + i)
            compare(pages[0].body.kind, "text")
            compare(pages[0].body.text, "No calories yet")
            compare(Model.validatePages(pages).length, 0)
        }
        compare(Calories.build(undefined).length, 1)
    }

    function test_unknown_fields_are_ignored() {
        var d = detail({ somethingNew: { a: 1 } })
        d.today.extra = 7
        compare(Calories.build(ctx(d)).length, 2)
    }
}
