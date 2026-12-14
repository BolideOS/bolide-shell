import QtQuick 2.9
import QtTest 1.1
import "../src/qml/details/DetailsTrainingEffect.js" as Effect
import "../src/qml/details/DetailModel.js" as Model
import "../src/qml/GlanceData.js" as GlanceData
import "../src/qml/GlanceCatalog.js" as Catalog

// The Training Effect glance row and detail (GLANCE_DETAILS.md): aerobic and
// anaerobic scores on the 0-5 scale, and what they were computed from. Run
// with
//   qmltestrunner tests/tst_details_trainingeffect.qml
TestCase {
    name: "DetailsTrainingEffect"

    // Wednesday 13 May 2026, 10:30 local.
    readonly property real now: new Date(2026, 4, 13, 10, 30).getTime()
    readonly property real hour: 3600000

    function detail(extra) {
        var d = {
            v: 1, available: true,
            workoutStartMs: now - 3 * hour, workoutName: "Morning run",
            workoutType: "run", durationSec: 2700, aerobic: 3.4,
            anaerobic: 1.2, trimp: 96, minutesAbove85: 12,
            minutesAbove90: 3, ageHours: 2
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

    // ---- the detail ----

    function test_three_pages_validate() {
        var pages = Effect.build(ctx(detail()))
        compare(pages.length, 3)
        compare(pages[0].id, "aerobic")
        compare(pages[1].id, "anaerobic")
        compare(pages[2].id, "workout")
        compare(Model.validatePages(pages).length, 0,
                Model.validatePages(pages).join("; "))
    }

    function test_aerobic_page_names_the_band_and_the_workout() {
        var p = Effect.build(ctx(detail()))[0]
        compare(p.header.value, "3.4")
        compare(p.header.label, "Improving")
        compare(p.header.sub, "Morning run \u00b7 Today 07:30")
        compare(p.body.kind, "strip")
        compare(p.body.legend.length, 6)
        compare(p.body.legend[0].label, "No benefit")
        compare(p.body.legend[0].value, "0\u20131")
        compare(p.body.legend[5].value, "5+")
        verify(p.body.bar.marker > 0.5 && p.body.bar.marker < 0.67)
    }

    function test_anaerobic_page_reads_the_second_score() {
        var p = Effect.build(ctx(detail()))[1]
        compare(p.header.value, "1.2")
        compare(p.header.label, "Minor")
    }

    function test_a_whole_score_keeps_its_decimal() {
        var p = Effect.build(ctx(detail({ aerobic: 5 })))[0]
        compare(p.header.value, "5.0")
        compare(p.header.label, "Overreaching")
        compare(Effect.build(ctx(detail({ aerobic: 0 })))[0].header.label,
                "No benefit")
    }

    function test_the_band_edges_agree_with_the_published_scale() {
        // 0.95 rounds to 1.0 and is "Minor" in the page and in the glance.
        var p = Effect.build(ctx(detail({ aerobic: 0.96 })))[0]
        compare(p.header.value, "1.0")
        compare(p.header.label, "Minor")
        compare(Effect.build(ctx(detail({ aerobic: 2.99 })))[0].header.label,
                "Improving")
    }

    function test_workout_page_lists_the_inputs() {
        var p = Effect.build(ctx(detail()))[2]
        compare(p.body.kind, "rows")
        compare(p.body.items[0].label, "Morning run")
        compare(p.body.items[0].value, "45:00")
        compare(p.body.items[1].value, "96")
        compare(p.body.items[2].value, "12 min")
        compare(p.body.items[3].value, "3 min")
    }

    function test_unnamed_workout_falls_back_to_its_type() {
        var p = Effect.build(ctx(detail({ workoutName: "" })))[0]
        compare(p.header.sub, "run \u00b7 Today 07:30")
    }

    function test_missing_inputs_show_dashes_not_zero() {
        var p = Effect.build(ctx(detail({ trimp: undefined,
                                          minutesAbove85: undefined,
                                          durationSec: undefined })))[2]
        compare(p.body.items[0].value, "--")
        compare(p.body.items[1].value, "--")
        compare(p.body.items[2].value, "--")
    }

    function test_no_record_is_one_honest_page() {
        var pages = Effect.build(ctx(null))
        compare(pages.length, 1)
        compare(pages[0].body.text, "No training effect yet")
        compare(Model.validatePages(pages).length, 0)
    }

    function test_no_heart_rate_says_to_wear_the_watch() {
        var pages = Effect.build(ctx({ v: 1, available: false,
                                       reason: "no-hr" }))
        compare(pages[0].body.hint, "Wear the watch during a workout")
    }

    function test_a_different_version_is_not_read() {
        compare(Effect.build(ctx(detail({ v: 2 }))).length, 1)
    }

    // ---- the glance row ----

    function entry() {
        return Catalog.entry("training-effect", [])
    }

    function record(extra) {
        var r = { value: "3.4", metric: 3.4, available: true,
                  aerobicText: "Aerobic 3.4", anaerobicText: "Anaerobic 1.2" }
        for (var k in extra)
            r[k] = extra[k]
        return r
    }

    function test_catalogue_entry_opens_the_effect_detail() {
        var e = entry()
        compare(e.target, "detail")
        compare(e.detail, "training-effect-detail")
        verify(Catalog.ids.indexOf("training-effect") >= 0)
    }

    function test_glance_shows_both_scores_on_the_band_scale() {
        var m = GlanceData.cardModel(entry(), record(), null,
                                     { now: now, use12h: false })
        compare(m.title, "Training Effect")
        compare(m.textLeft, "Aerobic 3.4")
        compare(m.textRight, "Anaerobic 1.2")
        compare(m.noData, false)
        verify(m.bar.marker > 0.5 && m.bar.marker < 0.67)
    }

    function test_glance_without_a_score_says_so() {
        var m = GlanceData.cardModel(entry(), null, null,
                                     { now: now, use12h: false })
        compare(m.noData, true)
        compare(m.textLeft, "No data")
        var fresh = GlanceData.cardModel(
            entry(), { value: "", available: false, hasBaseline: false },
            null, { now: now, use12h: false })
        compare(fresh.noData, true)
        compare(fresh.textLeft, "No workouts yet")
    }

    function test_rightFrom_missing_falls_back_to_the_value() {
        var m = GlanceData.cardModel(entry(), record({ anaerobicText: "" }),
                                     null, { now: now, use12h: false })
        compare(m.textRight, "3.4")
    }
}
