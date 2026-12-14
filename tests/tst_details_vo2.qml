import QtQuick 2.9
import QtTest 1.1
import "../src/qml/details/DetailsVo2.js" as Vo2
import "../src/qml/details/DetailsHikes.js" as Hikes
import "../src/qml/details/DetailModel.js" as Model

// The VO2 Max detail pages and the shared "last hikes" page
// (GLANCE_DETAILS.md): the value with its rating and the day it was last
// updated, the band scale, the four race predictions with their trend, and
// the last hikes. Run with
//   qmltestrunner tests/tst_details_vo2.qml
TestCase {
    name: "DetailsVo2"

    // Wednesday 13 May 2026, 10:30 local.
    readonly property real now: new Date(2026, 4, 13, 10, 30).getTime()
    readonly property real day: 86400000
    readonly property real week: 7 * 86400000

    function bands() {
        return [
            { id: "very-poor", label: "Very poor", lo: 15, hi: 34 },
            { id: "poor", label: "Poor", lo: 34, hi: 38 },
            { id: "fair", label: "Fair", lo: 38, hi: 43 },
            { id: "good", label: "Good", lo: 43, hi: 48 },
            { id: "excellent", label: "Excellent", lo: 48, hi: 53 },
            { id: "superior", label: "Superior", lo: 53, hi: 65 }
        ]
    }

    function trendOf(base) {
        var out = []
        for (var i = 0; i < 4; i++)
            out.push({ t: now - (3 - i) * week, sec: base - i * 30 })
        return out
    }

    function detail(extra) {
        var d = {
            v: 1, available: true,
            vo2: { value: 52.4, updatedMs: now - 5 * day, basisType: "run",
                   basisStartMs: now - 5 * day, stale: false,
                   ratingId: "excellent", ratingLabel: "Excellent",
                   bands: bands() },
            predictions: {
                vdot: 52.4,
                races: [
                    { id: "5k", label: "5K", meters: 5000, sec: 1282 },
                    { id: "10k", label: "10K", meters: 10000, sec: 2653 },
                    { id: "half", label: "Half marathon", meters: 21097.5,
                      sec: 5870 },
                    { id: "marathon", label: "Marathon", meters: 42195,
                      sec: 12300 }
                ],
                trend: { "5k": trendOf(1300), "10k": trendOf(2700),
                         "half": trendOf(6000), "marathon": [] }
            },
            hikes: [
                { t: now - 3 * day, name: "Ridge", distanceM: 8200,
                  ascentM: 600, durationSec: 7500, predictedSec: 7740,
                  deltaSec: -240 },
                { t: now - 20 * day, name: "Lake", distanceM: 12000,
                  ascentM: 900, durationSec: 12000, predictedSec: 11400,
                  deltaSec: 600 }
            ]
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

    // ---- pages ----

    function test_first_page_is_the_value_with_rating_and_last_update() {
        var pages = Vo2.build(ctx(detail({})))
        var p = pages[0]
        compare(p.id, "vo2")
        compare(p.header.value, "52")
        compare(p.header.unit, "ml/kg/min")
        compare(p.header.label, "Excellent")
        compare(p.header.sub, "Updated Friday")
        compare(p.body.kind, "strip")
        compare(p.body.bar.segments.length, 6)
        verify(p.body.bar.marker > 0.6 && p.body.bar.marker < 0.9)
        compare(p.body.legend.length, 6)
        compare(p.body.legend[0].value, "<34")
        compare(p.body.legend[3].value, "43\u201348")
        compare(p.body.legend[5].value, "53+")
        compare(p.footer, "From a run on 8 May")
    }

    function test_pages_are_vo2_four_races_and_the_hikes() {
        var pages = Vo2.build(ctx(detail({})))
        compare(pages.length, 6)
        var ids = []
        for (var i = 0; i < pages.length; i++)
            ids.push(pages[i].id)
        compare(ids.join(","),
                "vo2,race-5k,race-10k,race-half,race-marathon,hikes")
        compare(Model.validatePages(pages).length, 0)
    }

    function test_race_page_shows_the_time_and_a_four_week_trend() {
        var p = Vo2.build(ctx(detail({})))[1]
        compare(p.header.value, "21:22")
        compare(p.header.label, "5K prediction")
        compare(p.header.sub, "From VO2 max 52")
        compare(p.body.kind, "trend")
        compare(p.body.points.length, 4)
        compare(p.body.values[0], "21:40")
        compare(p.body.values[3], "20:10")
        // Faster is higher: the newest point is the highest.
        verify(p.body.points[3] > p.body.points[0])
        compare(p.body.labels.length, 4)
    }

    function test_hour_long_predictions_use_hours() {
        var p = Vo2.build(ctx(detail({})))[3]
        compare(p.header.value, "1:37:50")
        compare(p.header.label, "Half marathon prediction")
    }

    function test_race_trend_needs_two_weeks_of_workouts() {
        var marathon = Vo2.build(ctx(detail({})))[4]
        compare(marathon.header.value, "3:25:00")
        compare(marathon.body.kind, "text")
        var d = detail({})
        d.predictions.trend["5k"] = [{ t: now - day, sec: 1300 }]
        compare(Vo2.build(ctx(d))[1].body.kind, "text")
        // Two workouts in the same week are one slot, so still no trend.
        d.predictions.trend["5k"] = [{ t: now - day, sec: 1300 },
                                     { t: now - 2 * day, sec: 1290 }]
        compare(Vo2.build(ctx(d))[1].body.kind, "text")
        d.predictions.trend["5k"] = [{ t: now - 2 * day, sec: 1290 },
                                     { t: now - day, sec: 1300 }]
        compare(Vo2.build(ctx(d))[1].body.kind, "text")
        // Points older than four weeks fall off the chart.
        d.predictions.trend["5k"] = [{ t: now - 9 * week, sec: 1300 },
                                     { t: now - day, sec: 1290 }]
        compare(Vo2.build(ctx(d))[1].body.kind, "text")
    }

    function test_personal_bands_set_the_ranges_and_marker() {
        var d = detail({})
        d.vo2.bands = bands().map(function (b) {
            return { id: b.id, label: b.label, lo: b.lo + 10, hi: b.hi + 10 }
        })
        var p = Vo2.build(ctx(d))[0]
        compare(p.body.legend[3].value, "53\u201358")
        // 52.4 is now inside the third band, left of where it was.
        var before = Vo2.build(ctx(detail({})))[0].body.bar.marker
        verify(p.body.bar.marker < before)
    }

    function test_bad_bands_fall_back_to_the_catalogue_ranges() {
        var d = detail({})
        d.vo2.bands = d.vo2.bands.slice(2)
        compare(Vo2.build(ctx(d))[0].body.legend.length, 6)
        d = detail({})
        d.vo2.bands[3].hi = d.vo2.bands[3].lo
        compare(Vo2.build(ctx(d))[0].body.legend[3].value, "43\u201348")
    }

    function test_stale_basis_is_said_in_the_footer() {
        var d = detail({})
        d.vo2.stale = true
        d.vo2.basisType = "hike"
        d.vo2.basisStartMs = now - 40 * day
        compare(Vo2.build(ctx(d))[0].footer,
                "From a hike on 3 Apr (older than 4 weeks)")
    }

    // ---- empty states ----

    function test_without_a_record_it_is_one_text_page() {
        var pages = Vo2.build(ctx(null))
        compare(pages.length, 1)
        compare(pages[0].body.kind, "text")
        compare(pages[0].body.text, "No VO2 max yet")
        compare(Model.validatePages(pages).length, 0)
    }

    function test_unavailable_detail_gives_the_reason() {
        var pages = Vo2.build(ctx({ v: 1, available: false,
                                    reason: "no-hr" }))
        compare(pages.length, 1)
        compare(pages[0].body.hint, "Wear the watch on a run")
        compare(Vo2.build(ctx({ v: 1, available: false,
                                reason: "no-workouts" }))[0].body.hint,
                "Record a run or hike with heart rate")
    }

    function test_unknown_version_or_value_is_treated_as_no_data() {
        compare(Vo2.build(ctx({ v: 2, available: true,
                                vo2: { value: 50 } }))[0].body.kind, "text")
        var d = detail({})
        d.vo2.value = 0
        compare(Vo2.build(ctx(d)).length, 1)
        d.vo2.value = NaN
        compare(Vo2.build(ctx(d)).length, 1)
    }

    function test_unknown_fields_are_ignored() {
        var d = detail({})
        d.futureField = { a: 1 }
        d.vo2.extra = "x"
        compare(Vo2.build(ctx(d)).length, 6)
    }

    function test_a_malformed_race_drops_only_its_page() {
        var d = detail({})
        d.predictions.races[1].sec = -1
        d.predictions.races.push(null)
        var pages = Vo2.build(ctx(d))
        compare(pages.length, 5)
        compare(pages[2].id, "race-half")
    }

    function test_missing_predictions_and_hikes_keep_the_first_page() {
        var d = detail({})
        delete d.predictions
        delete d.hikes
        var pages = Vo2.build(ctx(d))
        compare(pages.length, 2)
        compare(pages[0].id, "vo2")
        compare(pages[1].id, "hikes")
        compare(pages[1].body.kind, "text")
    }

    // ---- last hikes ----

    function test_hike_rows_compare_the_time_with_the_prediction() {
        var p = Hikes.page(detail({}).hikes, ctx(null), "hikes", "vo2max")
        compare(p.body.kind, "rows")
        var r = p.body.items
        compare(r.length, 2)
        compare(r[0].label, "10 May \u00b7 8.2 km")
        compare(r[0].value, "2:05:00")
        compare(r[0].sub, "Predicted 2:09:00 \u00b7 -4 min")
        compare(r[0].icon, "ios-arrow-round-down")
        compare(r[0].color, "green")
        compare(r[1].sub, "Predicted 3:10:00 \u00b7 +10 min")
        compare(r[1].icon, "ios-arrow-round-up")
        compare(r[1].color, "orange")
        compare(Model.validate(p).length, 0)
    }

    function test_only_five_hikes_and_miles_follow_the_unit() {
        var list = []
        for (var i = 0; i < 8; i++)
            list.push({ t: now - i * day, distanceM: 1609.344,
                        durationSec: 1000, predictedSec: 1000, deltaSec: 0 })
        var p = Hikes.page(list, { miles: true }, "hikes", "vo2max")
        compare(p.body.items.length, 5)
        compare(Hikes.rows(list, {}).length, 5)
        compare(p.body.items[0].label.split(" \u00b7 ")[1], "1 mi")
        compare(p.body.items[0].icon, "")
    }

    function test_a_hike_without_a_prediction_says_so() {
        var p = Hikes.page([{ t: now - day, distanceM: 5000,
                              durationSec: 3600 }], ctx(null), "hikes", "x")
        compare(p.body.items[0].sub, "No prediction")
        compare(p.body.items[0].icon, "")
    }

    function test_hike_delta_text_rounds_and_uses_hours() {
        compare(Hikes.deltaText(30), "on time")
        compare(Hikes.deltaText(-59), "on time")
        compare(Hikes.deltaText(61), "+1 min")
        compare(Hikes.deltaText(-300), "-5 min")
        compare(Hikes.deltaText(3900), "+1:05 h")
        compare(Hikes.deltaText(NaN), "--")
    }

    function test_hikes_without_a_duration_are_skipped() {
        var p = Hikes.page([{ t: now, durationSec: 0 }, null,
                            { t: now - day, distanceM: 2000,
                              durationSec: 1800, predictedSec: 1800,
                              deltaSec: 0 }], ctx(null), "hikes", "x")
        compare(p.body.items.length, 1)
        compare(Hikes.page([], ctx(null), "hikes", "x").body.text,
                "No hikes yet")
    }
}
