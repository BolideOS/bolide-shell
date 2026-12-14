import QtQuick 2.9
import QtTest 1.1
import "../src/qml/details/DetailsEndurance.js" as Endurance
import "../src/qml/details/DetailModel.js" as Model
import "../src/qml/GlanceData.js" as GlanceData
import "../src/qml/GlanceCatalog.js" as Catalog

// The Endurance glance row and detail (GLANCE_DETAILS.md): the predicted
// time of the last hike's course against the time it took, and the shared
// "last hikes" page. Run with
//   qmltestrunner tests/tst_details_endurance.qml
TestCase {
    name: "DetailsEndurance"

    // Wednesday 13 May 2026, 10:30 local.
    readonly property real now: new Date(2026, 4, 13, 10, 30).getTime()
    readonly property real day: 86400000

    function detail(extra) {
        var d = {
            v: 1, available: true,
            course: { t: now - 3 * day, name: "Ridge loop",
                      distanceM: 9000, ascentM: 450 },
            predictedSec: 11000, previousSec: 11240, deltaSec: -240,
            vo2: 48.26,
            hikes: [
                { t: now - 3 * day, name: "Ridge loop", distanceM: 9000,
                  ascentM: 450, durationSec: 11240, predictedSec: 11500,
                  deltaSec: -260 },
                { t: now - 9 * day, name: "Lake", distanceM: 12000,
                  ascentM: 300, durationSec: 12600, predictedSec: 12000,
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

    function entry() {
        return Catalog.entry("endurance", [])
    }

    function record(d) {
        return { id: "endurance", available: true, value: "3:03:20",
                 valueLeft: "3:03:20", valueRight: "-4 min", detail: d }
    }

    function test_two_pages_validate() {
        var pages = Endurance.build(ctx(detail()))
        compare(pages.length, 2)
        compare(pages[0].id, "predicted")
        compare(pages[1].id, "hikes")
        compare(Model.validatePages(pages).length, 0)
    }

    function test_predicted_page_reads_the_prediction_against_last_time() {
        var p = Endurance.build(ctx(detail()))[0]
        compare(p.header.value, "3:03:20")
        compare(p.header.label, "-4 min vs last")
        var items = p.body.items
        compare(items[0].value, "9 km \u00b7 +450 m")
        compare(items[1].value, "3:07:20")
        compare(items[2].value, "48.3")
    }

    function test_slower_and_on_time_differences() {
        var slower = Endurance.build(ctx(detail({ deltaSec: 600 })))[0]
        compare(slower.header.label, "+10 min vs last")
        var even = Endurance.build(ctx(detail({ deltaSec: 20 })))[0]
        compare(even.header.label, "on time vs last")
        var none = Endurance.build(ctx(detail({ deltaSec: undefined })))[0]
        compare(none.header.label, "Predicted")
    }

    function test_imperial_course() {
        var p = Endurance.build(ctx(detail(), { miles: true }))[0]
        compare(p.body.items[0].value, "5.6 mi \u00b7 +1476 ft")
    }

    function test_hikes_page_lists_earlier_hikes() {
        var p = Endurance.build(ctx(detail()))[1]
        compare(p.body.kind, "rows")
        compare(p.body.items.length, 2)
        compare(p.body.items[0].value, "3:07:20")
        compare(p.body.items[1].icon, "ios-arrow-round-up")
    }

    function test_no_hikes_page_when_the_list_is_empty() {
        var p = Endurance.build(ctx(detail({ hikes: [] })))[1]
        compare(p.body.kind, "text")
        compare(p.body.text, "No hikes yet")
    }

    function test_unavailable_detail_says_why() {
        var none = Endurance.build(ctx({ v: 1, available: false,
                                         reason: "no-hike" }))
        compare(none.length, 1)
        compare(none[0].body.text, "No hikes yet")
        var vo2 = Endurance.build(ctx({ v: 1, available: false,
                                        reason: "no-vo2" }))
        compare(vo2[0].body.text, "No fitness estimate yet")
        compare(Endurance.build(ctx(null))[0].body.text, "No hikes yet")
        // An unknown contract version is treated as unavailable.
        compare(Endurance.build(ctx(detail({ v: 2 })))[0].body.text,
                "No hikes yet")
        // A prediction of zero is no prediction.
        compare(Endurance.build(ctx(detail({ predictedSec: 0 })))[0].body.text,
                "No hikes yet")
    }

    function test_catalogue_entry_opens_the_detail_and_draws_two_values() {
        var e = entry()
        compare(e.layout, "value-pair")
        compare(e.target, "detail")
        compare(e.detail, "endurance-detail")
        var m = GlanceData.cardModel(e, record(detail()), null, {})
        verify(!m.noData)
        compare(m.textLeft, "3:03:20")
        compare(m.textRight, "-4 min")
    }

    function test_glance_without_a_hike_shows_the_empty_text() {
        var m = GlanceData.cardModel(entry(), null, null, {})
        verify(m.noData)
        compare(m.textLeft, "No hikes yet")
        var empty = GlanceData.cardModel(
            entry(), { id: "endurance", available: false, value: "--",
                       label: "No hikes yet" }, null, {})
        verify(empty.noData)
        compare(empty.textLeft, "No hikes yet")
    }
}
