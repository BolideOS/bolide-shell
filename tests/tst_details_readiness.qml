import QtQuick 2.9
import QtTest 1.1
import "../src/qml/details/DetailsReadiness.js" as Readiness
import "../src/qml/details/DetailModel.js" as Model
import "../src/qml/GlanceData.js" as GlanceData
import "../src/qml/GlanceCatalog.js" as Catalog

// The Readiness glance row and detail (GLANCE_DETAILS.md, "Bolide Readiness
// v1"): the 5-100 number on the five readiness bands and what it is made
// of. Run with
//   qmltestrunner tests/tst_details_readiness.qml
TestCase {
    name: "DetailsReadiness"

    // Wednesday 13 May 2026, 10:30 local.
    readonly property real now: new Date(2026, 4, 13, 10, 30).getTime()
    readonly property real hour: 3600000

    function detail(extra) {
        var d = {
            v: 1, available: true, score: 71, id: "moderate",
            label: "Moderate", charge: 82,
            drain: { training: 6.5, awake: 4.5 },
            components: [
                { id: "sleep", weight: 0.45, value: 0.82, available: true },
                { id: "recovery", weight: 0.25, value: 0.9, available: true },
                { id: "load", weight: 0.15, value: 0.7, available: true },
                { id: "resting-hr", weight: 0.15, value: 0, available: false }
            ],
            inputs: { sleepScore: 82, recoveryHours: 12.4, acwr: 1.05,
                      todayTrimp: 26, hoursAwake: 3 },
            nightEndMs: now - 3 * hour, updatedMs: now - 5 * 60000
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

    function test_two_pages_validate() {
        var pages = Readiness.build(ctx(detail()))
        compare(pages.length, 2)
        compare(pages[0].id, "readiness")
        compare(pages[1].id, "drivers")
        compare(Model.validatePages(pages).length, 0,
                Model.validatePages(pages).join("; "))
    }

    function test_first_page_is_the_number_on_the_band_scale() {
        var p = Readiness.build(ctx(detail()))[0]
        compare(p.header.value, "71")
        compare(p.header.label, "Moderate")
        compare(p.header.sub, "82 charge \u2212 11 used")
        compare(p.body.kind, "strip")
        compare(p.body.legend.length, 5)
        compare(p.body.legend[0].label, "Poor")
        compare(p.body.legend[0].value, "0\u201325")
        compare(p.body.legend[4].label, "Prime")
        compare(p.body.legend[4].value, "90+")
        // 71 is inside the third (50-75) band of five.
        verify(p.body.bar.marker > 0.5 && p.body.bar.marker < 0.7)
        compare(p.footer, "Updated 10:25")
    }

    function test_the_number_is_the_published_one_not_recomputed() {
        compare(Readiness.build(ctx(detail({ score: 90, label: "Prime" })))[0]
                    .header.value, "90")
        compare(Readiness.build(ctx(detail({ score: 5, label: "Poor" })))[0]
                    .header.label, "Poor")
    }

    function test_drivers_page_lists_what_the_score_is_made_of() {
        var p = Readiness.build(ctx(detail()))[1]
        compare(p.body.kind, "rows")
        compare(p.body.items.length, 5)
        compare(p.body.items[0].label, "Sleep")
        compare(p.body.items[0].value, "82%")
        compare(p.body.items[0].sub, "Score 82")
        compare(p.body.items[1].value, "90%")
        compare(p.body.items[1].sub, "12 h to recover")
        compare(p.body.items[2].value, "70%")
        compare(p.body.items[2].sub, "Acute : chronic 1.05")
        compare(p.body.items[4].label, "Used today")
        compare(p.body.items[4].value, "\u221211")
        compare(p.body.items[4].sub, "Training 7 \u00b7 Awake 5")
    }

    function test_an_input_without_data_shows_dashes_and_why() {
        var p = Readiness.build(ctx(detail()))[1]
        compare(p.body.items[3].label, "Resting heart rate")
        compare(p.body.items[3].value, "--")
        compare(p.body.items[3].sub, "Needs 3 days of heart rate")
        var bare = Readiness.build(ctx(detail({
            components: [{ id: "sleep", weight: 1, value: 0.8,
                           available: true }],
            inputs: { sleepScore: 80, todayTrimp: 0, hoursAwake: 2 }
        })))[1]
        compare(bare.body.items[1].value, "--")
        compare(bare.body.items[1].sub, "No workout to recover from")
        compare(bare.body.items[2].sub, "Needs 4 weeks of workouts")
    }

    function test_resting_heart_rate_reads_the_signed_difference() {
        var up = Readiness.build(ctx(detail({
            components: [{ id: "resting-hr", weight: 0.15, value: 0.5,
                           available: true }],
            inputs: { sleepScore: 82, restingDeltaBpm: 4.2, todayTrimp: 0,
                      hoursAwake: 1 }
        })))[1]
        compare(up.body.items[3].value, "50%")
        compare(up.body.items[3].sub, "+4 bpm vs this week")
        var down = Readiness.build(ctx(detail({
            components: [{ id: "resting-hr", weight: 0.15, value: 1,
                           available: true }],
            inputs: { sleepScore: 82, restingDeltaBpm: -2.4, todayTrimp: 0,
                      hoursAwake: 1 }
        })))[1]
        compare(down.body.items[3].sub, "\u22122 bpm vs this week")
    }

    function test_recovered_is_said_not_zero_hours() {
        var p = Readiness.build(ctx(detail({
            inputs: { sleepScore: 82, recoveryHours: 0, acwr: 1,
                      todayTrimp: 0, hoursAwake: 3 }
        })))[1]
        compare(p.body.items[1].sub, "Recovered")
    }

    function test_no_record_is_one_honest_page() {
        var pages = Readiness.build(ctx(null))
        compare(pages.length, 1)
        compare(pages[0].body.text, "No readiness yet")
        compare(pages[0].body.hint, "Wear the watch while you sleep")
        compare(Model.validatePages(pages).length, 0)
    }

    function test_old_sleep_asks_for_a_night_of_wear() {
        var pages = Readiness.build(ctx({ v: 1, available: false,
                                          reason: "stale-sleep" }))
        compare(pages.length, 1)
        compare(pages[0].body.hint, "Wear the watch overnight to refresh")
    }

    function test_a_different_version_or_a_zero_score_is_not_read() {
        compare(Readiness.build(ctx(detail({ v: 2 }))).length, 1)
        compare(Readiness.build(ctx(detail({ score: 0 }))).length, 1)
    }

    // ---- the glance row ----

    function entry() {
        return Catalog.entry("readiness", [])
    }

    function test_catalogue_entry_opens_the_readiness_detail() {
        var e = entry()
        compare(e.title, "Readiness")
        compare(e.target, "detail")
        compare(e.detail, "readiness-detail")
        compare(e.fitnessId, "training-readiness")
        verify(Catalog.ids.indexOf("readiness") >= 0)
    }

    function test_glance_shows_the_number_on_the_band_scale() {
        var m = GlanceData.cardModel(entry(),
            { value: "71", metric: 71, label: "Moderate", unit: "/ 100",
              available: true, hasBaseline: true },
            null, { now: now, use12h: false })
        compare(m.title, "Readiness")
        compare(m.noData, false)
        verify(m.bar.marker > 0.5 && m.bar.marker < 0.7)
    }

    function test_glance_without_sleep_says_so() {
        var none = GlanceData.cardModel(entry(), null, null,
                                        { now: now, use12h: false })
        compare(none.noData, true)
        var fresh = GlanceData.cardModel(
            entry(), { value: "--", available: false, hasBaseline: false },
            null, { now: now, use12h: false })
        compare(fresh.noData, true)
        compare(fresh.textLeft, "No sleep yet")
    }
}
