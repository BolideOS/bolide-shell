import QtQuick 2.9
import QtTest 1.1
import "../src/qml/details/DetailsSleep.js" as Sleep
import "../src/qml/details/DetailModel.js" as Model

// The Sleep detail (GLANCE_DETAILS.md): the night with its score and phases,
// the phases against the clock, the average phases and the score's
// components. Run with
//   qmltestrunner tests/tst_details_sleep.qml
TestCase {
    name: "DetailsSleep"

    // The night of 14 to 15 May 2026, 22:50 to 06:20 local.
    function at(h, m, day) {
        return new Date(2026, 4, day === undefined ? 15 : day, h, m).getTime()
    }

    function run(fromH, fromM, fromDay, toH, toM, toDay, stage) {
        return { startMs: at(fromH, fromM, fromDay), endMs: at(toH, toM, toDay),
                 stage: stage }
    }

    function timeline() {
        return [
            run(22, 50, 14, 23, 0, 14, 0),
            run(23, 0, 14, 0, 0, 15, 1),
            run(0, 0, 15, 1, 30, 15, 2),
            run(1, 30, 15, 3, 0, 15, 1),
            run(3, 0, 15, 4, 0, 15, 3),
            run(4, 0, 15, 5, 30, 15, 1),
            run(5, 30, 15, 6, 20, 15, 3)
        ]
    }

    function detail(extra) {
        var d = {
            v: 1, available: true,
            night: {
                startMs: at(22, 50, 14), endMs: at(6, 20), totalMin: 404,
                inBedMin: 450, deepMin: 95, lightMin: 216, remMin: 93,
                awakeMin: 10, score: 90, scoreId: "bolide-sleep-v1",
                scoreLabel: "Excellent", restfulness: "calm",
                restfulnessLabel: "Calm Sleep"
            },
            components: [
                { id: "duration", weight: 0.35, value: 0.95, available: true },
                { id: "efficiency", weight: 0.2, value: 0.9, available: true },
                { id: "deep", weight: 0.15, value: 0.7, available: true },
                { id: "rem", weight: 0.15, value: 0.4, available: true },
                { id: "waso", weight: 0.1, value: 1, available: true },
                { id: "consistency", weight: 0.05, value: 0,
                  available: false }
            ],
            timeline: timeline(), hasTimeline: true,
            averages: { nights: 5, totalMin: 410, deepMin: 80, lightMin: 220,
                        remMin: 95, awakeMin: 15 }
        }
        for (var k in extra)
            d[k] = extra[k]
        return d
    }

    function ctx(d, extra) {
        var c = { nowMs: at(9, 0), use12h: false, detail: d }
        for (var k in extra)
            c[k] = extra[k]
        return c
    }

    function test_an_older_night_says_its_date() {
        compare(Sleep.build(ctx(detail()))[0].caption, "SLEEP")
        compare(Sleep.build(ctx(detail(), { nowMs: at(9, 0, 17) }))[0].caption,
                "SLEEP \u00b7 15 MAY")
    }

    function test_four_pages_validate() {
        var pages = Sleep.build(ctx(detail()))
        compare(pages.length, 4)
        compare(pages[0].id, "night")
        compare(pages[1].id, "phases")
        compare(pages[2].id, "average")
        compare(pages[3].id, "score")
        compare(Model.validatePages(pages).length, 0)
    }

    function test_night_page_has_the_time_asleep_score_and_phases() {
        var p = Sleep.build(ctx(detail()))[0]
        compare(p.header.value, "6h 44m")
        compare(p.header.label, "Score 90 \u00b7 Excellent")
        compare(p.header.sub, "Calm Sleep")
        compare(p.footer, "22:50 \u2013 06:20")
        compare(p.body.kind, "strip")
        compare(p.body.legend.length, 4)
        compare(p.body.legend[0].label, "Deep")
        compare(p.body.legend[0].value, "1h 35m")
        compare(p.body.legend[1].value, "3h 36m")
        compare(p.body.legend[2].value, "1h 33m")
        compare(p.body.legend[3].label, "Awake")
        compare(p.body.legend[3].value, "10m")
        compare(p.body.legend[3].color, "stage:awake")
    }

    function test_the_phase_bar_follows_the_night_in_time_order() {
        var segs = Sleep.build(ctx(detail()))[0].body.bar.segments
        verify(segs.length >= 5)
        compare(segs[0].from, 0)
        compare(segs[0].color, "stage:awake")
        compare(segs[segs.length - 1].to, 1)
        for (var i = 1; i < segs.length; i++) {
            fuzzyCompare(segs[i].from, segs[i - 1].to, 1e-9)
            verify(segs[i].color !== segs[i - 1].color)
        }
        // The deep stretch (00:00 to 01:30) is 70 to 160 minutes into 450.
        var deep = segs.filter(function(s) { return s.color === "stage:deep" })
        compare(deep.length, 1)
        fuzzyCompare(deep[0].from, 70 / 450, 0.02)
        fuzzyCompare(deep[0].to, 160 / 450, 0.02)
    }

    function test_a_night_without_a_timeline_gets_proportional_phases() {
        var d = detail({ timeline: [], hasTimeline: false })
        var pages = Sleep.build(ctx(d))
        var segs = pages[0].body.bar.segments
        compare(segs.length, 4)
        compare(segs[0].color, "stage:light")
        fuzzyCompare(segs[0].to - segs[0].from, 216 / 414, 1e-9)
        compare(segs[3].to, 1)
        // The chart needs the timeline: its page says so.
        compare(pages[1].id, "phases")
        compare(pages[1].body.kind, "text")
        compare(pages[1].body.text, "No phase chart for this night")
        compare(Model.validatePages(pages).length, 0)
    }

    function test_a_short_waking_is_not_lost_in_its_column() {
        var start = at(1, 0)
        var end = start + 72 * 5 * 60000
        // One column is five minutes. Two awake minutes are 40 percent of
        // it, one minute only 20 percent.
        var list = [
            { startMs: start, endMs: start + 10 * 60000, stage: 1 },
            { startMs: start + 10 * 60000, endMs: start + 12 * 60000,
              stage: 0 },
            { startMs: start + 12 * 60000, endMs: start + 20 * 60000,
              stage: 1 },
            { startMs: start + 20 * 60000, endMs: start + 21 * 60000,
              stage: 0 },
            { startMs: start + 21 * 60000, endMs: end, stage: 2 }
        ]
        var runs = Sleep.phaseColumns(list, start, end, 72)
        var awake = runs.filter(function(r) { return r.stage === "awake" })
        compare(awake.length, 1)
        fuzzyCompare(awake[0].from, 10 / 360, 1e-9)
        // Gaps in the timeline stay gaps, they are not painted over.
        var holes = Sleep.phaseColumns(
            [{ startMs: start, endMs: start + 50 * 60000, stage: 1 },
             { startMs: start + 100 * 60000, endMs: end, stage: 2 }],
            start, end, 72)
        verify(holes.length === 2)
        verify(holes[0].to < holes[1].from)
    }

    function test_stage_numbers_and_names_both_work_and_unknown_is_ignored() {
        var start = at(1, 0)
        var end = start + 60 * 60000
        var runs = Sleep.phaseColumns(
            [{ startMs: start, endMs: start + 30 * 60000, stage: 2 },
             { startMs: start + 30 * 60000, endMs: end, stage: "rem" },
             { startMs: start, endMs: end, stage: 9 }],
            start, end, 12)
        compare(runs.length, 2)
        compare(runs[0].stage, "deep")
        compare(runs[1].stage, "rem")
        compare(Sleep.phaseColumns([], start, end, 12).length, 0)
        compare(Sleep.phaseColumns(null, start, end, 12).length, 0)
        compare(Sleep.phaseColumns([{ startMs: start, endMs: end, stage: 1 }],
                                   end, start, 12).length, 0)
    }

    function test_phases_page_is_a_hypnogram_with_clock_labels() {
        var p = Sleep.build(ctx(detail()))[1]
        compare(p.caption, "SLEEP PHASES")
        compare(p.footer, "22:50 \u2013 06:20")
        var b = p.body
        compare(b.kind, "hypnogram")
        compare(b.rows, 4)
        compare(b.legend.length, 4)
        compare(b.legend[0].label, "Awake")
        compare(b.legend[3].label, "Deep")
        var rows = { "stage:awake": 0, "stage:rem": 1, "stage:light": 2,
                     "stage:deep": 3 }
        for (var i = 0; i < b.segments.length; i++) {
            var s = b.segments[i]
            compare(s.row, rows[s.color])
            verify(s.from >= 0 && s.to <= 1 && s.to > s.from)
        }
        // 23, 00, 01 ... 06 are eight whole hours: every second one is named.
        var texts = b.labels.map(function(l) { return l.text })
        compare(texts.join(" "), "23 01 03 05")
        compare(b.labels[0].at > 0 && b.labels[0].at < 0.1, true)
        for (var j = 1; j < b.labels.length; j++)
            verify(b.labels[j].at > b.labels[j - 1].at && b.labels[j].at < 1)
        var twelve = Sleep.build(ctx(detail(), { use12h: true }))[1]
        compare(twelve.body.labels.map(function(l) { return l.text })
                    .join(" "), "11p 1a 3a 5a")
        compare(twelve.footer, "10:50 PM \u2013 06:20 AM")
    }

    function test_average_page_shows_the_average_night() {
        var p = Sleep.build(ctx(detail()))[2]
        compare(p.header.value, "6h 50m")
        compare(p.header.label, "Average of 5 nights")
        compare(p.footer, "Last 5 nights")
        compare(p.body.kind, "strip")
        compare(p.body.legend[0].value, "1h 20m")
        compare(p.body.legend[1].value, "3h 40m")
        compare(p.body.legend[2].value, "1h 35m")
        compare(p.body.legend[3].value, "15m")
        var one = Sleep.build(ctx(detail({
            averages: { nights: 1, totalMin: 404, deepMin: 95, lightMin: 216,
                        remMin: 93, awakeMin: 10 } })))[2]
        compare(one.header.label, "This night only")
        compare(one.footer, "")
    }

    function test_average_and_score_pages_are_left_out_without_their_data() {
        var pages = Sleep.build(ctx(detail({ averages: null, components: [] })))
        compare(pages.length, 2)
        pages = Sleep.build(ctx(detail({
            averages: { nights: 0, totalMin: 0 } })))
        compare(pages.length, 3)
        compare(pages[2].id, "score")
    }

    function test_score_page_lists_the_components() {
        var p = Sleep.build(ctx(detail()))[3]
        compare(p.header.value, "90")
        compare(p.header.unit, "/ 100")
        compare(p.header.label, "Excellent")
        compare(p.footer, "Bolide Sleep Score v1")
        compare(p.body.kind, "bars")
        compare(p.body.max, 100)
        compare(p.body.items.length, 6)
        compare(p.body.items[0].label, "Dur")
        compare(p.body.items[0].value, 95)
        compare(p.body.items[0].text, "95")
        compare(p.body.items[0].color, "green")
        compare(p.body.items[3].color, "red")
        compare(p.body.items[2].color, "orange")
        // A component the night could not measure is shown as unknown.
        compare(p.body.items[5].text, "--")
        compare(p.body.items[5].color, "grey")
        compare(p.body.items[5].value, 0)
    }

    function test_a_night_without_a_score_still_shows_its_phases() {
        var n = detail().night
        n.score = -1
        n.scoreLabel = ""
        var pages = Sleep.build(ctx(detail({ night: n, components: [] })))
        compare(pages[0].header.label, "")
        compare(pages[0].header.sub, "Calm Sleep")
        compare(pages.length, 3)
        compare(Model.validatePages(pages).length, 0)
    }

    function test_no_night_says_so_on_one_page() {
        var bad = [null, undefined, { v: 1, available: false },
                   { v: 2, available: true, night: { totalMin: 400 } },
                   { v: 1, available: true },
                   { v: 1, available: true, night: { totalMin: 0 } },
                   { v: 1, available: true, night: { totalMin: "x" } }]
        for (var i = 0; i < bad.length; i++) {
            var pages = Sleep.build(ctx(bad[i]))
            compare(pages.length, 1, "case " + i)
            compare(pages[0].body.kind, "text")
            compare(pages[0].body.text, "No sleep yet")
            compare(Model.validatePages(pages).length, 0)
        }
        compare(Sleep.build({}).length, 1)
    }

    function test_the_hypnogram_kind_is_validated() {
        var page = Model.page("p", "sleep", "X", null,
                              { kind: "hypnogram", segments: [] }, "")
        compare(Model.validate(page).length, 1)
        page.body.segments = [{ from: 0, to: 1, row: 0, color: "red" }]
        compare(Model.validate(page).length, 0)
    }

    // Beluga's sensor hub knows light and deep sleep only.
    function test_a_sensor_without_rem_shows_no_rem() {
        var d = detail({
            timeline: [
                run(23, 0, 14, 1, 0, 15, 1), run(1, 0, 15, 2, 0, 15, 2),
                run(2, 0, 15, 2, 30, 15, 0), run(2, 30, 15, 6, 0, 15, 1)]
        })
        d.night.remMin = 0
        d.averages.remMin = 0
        d.components[3].available = false
        var pages = Sleep.build(ctx(d))
        compare(pages.length, 4)
        for (var i = 0; i < pages.length; i++) {
            compare(Model.validate(pages[i]).length, 0)
            verify(JSON.stringify(pages[i]).toLowerCase().indexOf("rem") < 0)
        }
        compare(pages[1].body.rows, 3)
        var rows = { "stage:awake": 0, "stage:light": 1, "stage:deep": 2 }
        pages[1].body.segments.forEach(function (s) {
            compare(s.row, rows[s.color])
        })
    }
}
