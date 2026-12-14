import QtQuick 2.9
import QtTest 1.1
import "../src/qml/details/DetailsTraining.js" as Training
import "../src/qml/details/DetailsTrainingEffect.js" as Effect
import "../src/qml/details/DetailModel.js" as Model

// The Training Status detail (load focus, VO2 max of the week, 7 day load,
// recovery time) and the Training Effect detail (aerobic, anaerobic, last
// workout), GLANCE_DETAILS.md. Run with
//   qmltestrunner tests/tst_details_training.qml
TestCase {
    name: "DetailsTraining"

    // Wednesday 13 May 2026, 10:30 local.
    readonly property real now: new Date(2026, 4, 13, 10, 30).getTime()
    readonly property real day: 86400000
    readonly property real hour: 3600000

    function last7() {
        var out = []
        var loads = [0, 62, 0, 88, 40, 0, 120]
        for (var i = 0; i < 7; i++)
            out.push({ t: now - (6 - i) * day, load: loads[i] })
        return out
    }

    function week() {
        var out = []
        for (var i = 0; i < 7; i++) {
            var p = { t: now - (6 - i) * day }
            if (i === 1 || i === 3 || i === 6)
                p.value = 50 + i * 0.4
            out.push(p)
        }
        return out
    }

    function detail(extra) {
        var d = {
            v: 1, available: true,
            status: { id: "productive", label: "Productive",
                      reason: "Load is rising and VO2 max is steady" },
            load: { acute7: 44, chronic28: 38, acwr: 1.16, total7: 310,
                    optimalLo: 213, optimalHi: 346, daysWithLoad: 12,
                    daysSinceLast: 0, last7: last7() },
            focus: { lowAerobic: 0.45, highAerobic: 0.38, anaerobic: 0.17,
                     targets: { lowAerobic: 0.6, highAerobic: 0.3,
                                anaerobic: 0.1 },
                     suggestionId: "base", suggestionLabel: "Base" },
            next: { source: "watch", id: "base", label: "Easy aerobic run",
                    detail: "Keep it conversational", durationMin: 45 },
            recovery: { hoursRemaining: 18, totalHours: 36,
                        lastSessionStartMs: now - 5 * hour,
                        lastSessionTrimp: 120, stateId: "recovering",
                        label: "Recovering as expected" },
            vo2: { value: 52.4, ratingId: "excellent",
                   ratingLabel: "Excellent" },
            week: week()
        }
        for (var k in extra)
            d[k] = extra[k]
        return d
    }

    function ctx(d, extra) {
        var c = { nowMs: now, use12h: false, detail: d }
        for (var k in extra)
            c[k] = extra[k]
        return c
    }

    function ids(pages) {
        var out = []
        for (var i = 0; i < pages.length; i++)
            out.push(pages[i].id)
        return out
    }

    // ---- pages ----

    function test_four_pages_in_the_order_of_the_reference() {
        var pages = Training.build(ctx(detail()))
        compare(ids(pages).join(","), "focus,vo2-week,load,recovery")
        compare(Model.validatePages(pages).length, 0,
                Model.validatePages(pages).join("; "))
    }

    function test_load_focus_page_leads_with_the_next_workout() {
        var p = Training.build(ctx(detail()))[0]
        compare(p.header.value, "45")
        compare(p.header.unit, "min")
        compare(p.header.label, "Easy aerobic run")
        compare(p.header.sub, "Based on your load focus")
        compare(p.footer, "")
        compare(p.body.kind, "rows")
        compare(p.body.items.length, 3)
        compare(p.body.items[0].label, "Low aerobic")
        compare(p.body.items[0].value, "45%")
        compare(p.body.items[0].sub, "Target 60%")
    }

    function test_a_microcore_suggestion_says_where_it_came_from() {
        var d = detail({ next: { source: "microcore", id: "tempo",
                                 label: "Tempo intervals", durationMin: 50 } })
        var p = Training.build(ctx(d))[0]
        compare(p.header.sub, "Suggested by MicroCore")
        compare(p.header.label, "Tempo intervals")
    }

    function test_focus_rows_colour_follows_the_target() {
        var p = Training.build(ctx(detail()))[0]
        // Low aerobic 45% is below its 60% target, high aerobic 38% above
        // its 30% target, anaerobic 17% above 10%.
        compare(p.body.items[0].color, "orange")
        compare(p.body.items[1].color, "purple")
        var onTarget = detail({ focus: { lowAerobic: 0.6, highAerobic: 0.3,
                                         anaerobic: 0.1,
                                         targets: { lowAerobic: 0.6,
                                                    highAerobic: 0.3,
                                                    anaerobic: 0.1 } } })
        var q = Training.build(ctx(onTarget))[0]
        compare(q.body.items[0].color, "green")
        compare(q.body.items[2].color, "green")
        // The marker is inside the green third.
        verify(q.body.items[0].bar.marker > 1 / 3
               && q.body.items[0].bar.marker < 2 / 3)
    }

    function test_no_focus_numbers_says_so_instead_of_empty_rows() {
        var d = detail({ focus: {}, next: null })
        var p = Training.build(ctx(d))[0]
        compare(p.body.kind, "text")
        compare(p.header.value, "")
    }

    function test_vo2_week_page_plots_the_days_that_have_a_reading() {
        var p = Training.build(ctx(detail()))[1]
        compare(p.header.value, "52")
        compare(p.header.unit, "ml/kg/min")
        compare(p.header.label, "Excellent")
        compare(p.body.kind, "trend")
        compare(p.body.points.length, 7)
        compare(p.body.points[0], null)
        compare(p.body.points[1], 50.4)
        compare(p.body.labels[6], Model.shortWeekday(now))
    }

    function test_vo2_week_with_one_reading_has_no_trend() {
        var only = [{ t: now, value: 51 }]
        var p = Training.build(ctx(detail({ week: only })))[1]
        compare(p.body.kind, "text")
        compare(p.header.value, "52")
    }

    function test_vo2_week_without_vo2_is_an_empty_page() {
        var p = Training.build(ctx(detail({ vo2: null })))[1]
        compare(p.body.kind, "text")
        compare(p.body.text, "No VO2 max yet")
    }

    function test_load_page_draws_a_bar_per_day_with_the_total() {
        var p = Training.build(ctx(detail()))[2]
        compare(p.header.value, "310")
        compare(p.header.label, "Productive")
        compare(p.header.sub, "Optimal 213\u2013346")
        compare(p.body.kind, "bars")
        compare(p.body.items.length, 7)
        compare(p.body.items[6].value, 120)
        compare(p.body.items[6].text, "120")
        compare(p.body.items[0].value, 0)
        compare(p.body.items[0].text, "")
        // Inside the optimal range: green.
        compare(p.body.items[6].color, "green")
    }

    function test_load_colour_tells_under_and_over_loading() {
        var over = detail()
        over.load.total7 = 500
        compare(Training.build(ctx(over))[2].body.items[6].color, "orange")
        var under = detail()
        under.load.total7 = 100
        compare(Training.build(ctx(under))[2].body.items[6].color, "blue")
    }

    function test_load_page_without_a_baseline_still_shows_the_days() {
        var d = detail()
        d.load.optimalLo = undefined
        d.load.optimalHi = undefined
        var p = Training.build(ctx(d))[2]
        compare(p.header.sub, "No baseline yet")
        compare(p.body.kind, "bars")
    }

    function test_recovery_page_counts_the_hours_left() {
        var p = Training.build(ctx(detail()))[3]
        compare(p.header.value, "18")
        compare(p.header.unit, "hours")
        compare(p.header.label, "Recovering as expected")
        compare(p.body.kind, "strip")
        // Half of the 36 hours are over.
        compare(p.body.bar.marker, 0.5)
        compare(p.body.legend[0].label, "Last workout")
        compare(p.body.legend[1].label, "Training load")
        compare(p.body.legend[1].value, "120")
        compare(p.body.legend[2].label, "Ready")
        // 18 h from 10:30 on Wednesday is 04:30 on Thursday.
        compare(p.body.legend[2].value, "Tomorrow 04:30")
    }

    function test_recovered_page_has_no_ready_line() {
        var d = detail()
        d.recovery.hoursRemaining = 0
        d.recovery.label = "Recovered"
        var p = Training.build(ctx(d))[3]
        compare(p.header.value, "0")
        compare(p.header.label, "Recovered")
        compare(p.body.bar.marker, 1)
        for (var i = 0; i < p.body.legend.length; i++)
            verify(p.body.legend[i].label !== "Ready")
    }

    function test_one_hour_is_singular() {
        var d = detail()
        d.recovery.hoursRemaining = 1
        compare(Training.build(ctx(d))[3].header.unit, "hour")
    }

    function test_twelve_hour_clock_is_honoured() {
        var d = detail()
        var p = Training.build(ctx(d, { use12h: true }))[3]
        compare(p.body.legend[2].value, "Tomorrow 04:30 AM")
    }

    // ---- empty states ----

    function test_no_record_is_one_honest_page() {
        var pages = Training.build(ctx(null))
        compare(pages.length, 1)
        compare(pages[0].body.kind, "text")
        compare(pages[0].body.text, "No training data yet")
        compare(Model.validatePages(pages).length, 0)
    }

    function test_unavailable_record_is_one_honest_page() {
        var pages = Training.build(ctx({ v: 1, available: false,
                                         reason: "no-workouts" }))
        compare(pages.length, 1)
        compare(pages[0].body.hint, "Record a workout with heart rate")
    }

    function test_a_different_contract_version_is_not_read() {
        var d = detail()
        d.v = 2
        compare(Training.build(ctx(d)).length, 1)
    }

    function test_a_missing_part_empties_only_its_page() {
        var d = detail({ recovery: null, load: null })
        var pages = Training.build(ctx(d))
        compare(pages.length, 4)
        compare(pages[0].body.kind, "rows")
        compare(pages[2].body.kind, "text")
        compare(pages[3].body.kind, "text")
        compare(Model.validatePages(pages).length, 0)
    }
}
