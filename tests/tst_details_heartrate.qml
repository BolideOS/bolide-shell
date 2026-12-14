import QtQuick 2.9
import QtTest 1.1
import "../src/qml/details/DetailsHeartRate.js" as HR
import "../src/qml/details/DetailModel.js" as Model

// The Heart Rate detail (GLANCE_DETAILS.md): the last reading with the
// 12-hour graph and the week's resting rate. Run with
//   qmltestrunner tests/tst_details_heartrate.qml
TestCase {
    name: "DetailsHeartRate"

    // Friday 15 May 2026, 14:40 local: the current half hour starts 14:30.
    readonly property real now: new Date(2026, 4, 15, 14, 40).getTime()

    function at(h, m, day) {
        return new Date(2026, 4, day === undefined ? 15 : day, h, m).getTime()
    }

    function detail(extra) {
        var d = {
            v: 1, available: true,
            last: { bpm: 62, tMs: at(14, 35), ageMin: 5 },
            last12h: [
                { t: at(3, 10), avg: 60, min: 58, max: 62 },
                { t: at(8, 0), avg: 70, min: 64, max: 80 },
                { t: at(8, 10), avg: 90, min: 80, max: 100 },
                { t: at(14, 35), avg: 62, min: 60, max: 64 }],
            min12: 58, max12: 100, min24: 47, max24: 131,
            week: [], restingAvg7: 49
        }
        var rest = [52, 50, 46, null, 49, 51, 53]
        for (var i = 0; i < 7; i++) {
            var day = { t: new Date(2026, 4, 9 + i).getTime() }
            if (rest[i] !== null) {
                day.resting = rest[i]
                day.min = rest[i] - 3
                day.max = 130 + i
                day.avg = 70
            }
            d.week.push(day)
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

    function test_two_pages_validate() {
        var pages = HR.build(ctx(detail()))
        compare(pages.length, 2)
        compare(pages[0].id, "now")
        compare(pages[1].id, "week")
        compare(Model.validatePages(pages).length, 0)
    }

    function test_now_page_shows_the_last_reading_and_ranges() {
        var p = HR.build(ctx(detail()))[0]
        compare(p.header.value, "62")
        compare(p.header.unit, "bpm")
        compare(p.header.label, "Last 12 h 58\u2013100")
        compare(p.header.sub, "5 min ago \u00b7 24 h 47\u2013131")
        compare(p.footer, "Last 12 hours")
        compare(p.body.kind, "trend")
        compare(p.body.dots, false)
        compare(p.body.points.length, 24)
    }

    function test_the_graph_has_half_hour_slots_ending_at_this_half_hour() {
        var body = HR.build(ctx(detail()))[0].body
        // Slot 23 is 14:30, slot 0 is 03:00.
        compare(body.points[23], 62)
        compare(body.points[0], 60)
        // 08:00 and 08:10 share a slot: their mean.
        compare(body.points[10], 80)
        compare(body.points[11], null)
        // A label every third hour, counted back from the newest slot.
        compare(body.labels[23], "14")
        compare(body.labels[17], "11")
        compare(body.labels[11], "08")
        compare(body.labels[5], "05")
        compare(body.labels[22], "")
        var twelve = HR.build(ctx(detail(), { use12h: true }))[0].body
        compare(twelve.labels[23], "2p")
        compare(twelve.labels[11], "8a")
    }

    function test_readings_outside_the_window_are_ignored() {
        var d = detail({ last12h: [
            { t: at(2, 0), avg: 99, min: 99, max: 99 },
            { t: at(15, 30), avg: 99, min: 99, max: 99 },
            { t: at(12, 0), avg: 65, min: 65, max: 65 },
            { t: at(13, 0), avg: 70, min: 70, max: 70 },
            { t: at(13, 10), avg: 72, min: 72, max: 72 },
            { t: at(13, 40), avg: 0, min: 0, max: 0 }] })
        var body = HR.build(ctx(d))[0].body
        compare(body.kind, "trend")
        compare(body.points[18], 65)
        compare(body.points[20], 71)
        var count = 0
        for (var i = 0; i < 24; i++)
            if (body.points[i] !== null)
                count++
        compare(count, 2)
    }

    function test_one_filled_slot_is_not_a_graph() {
        var d = detail({ last12h: [
            { t: at(13, 0), avg: 70, min: 70, max: 70 },
            { t: at(13, 10), avg: 72, min: 72, max: 72 }] })
        compare(HR.build(ctx(d))[0].body.kind, "text")
    }

    function test_few_readings_say_so_but_keep_the_number() {
        var p = HR.build(ctx(detail({ last12h: [] })))[0]
        compare(p.header.value, "62")
        compare(p.body.kind, "text")
        compare(p.body.text, "Too few readings in the last 12 hours")
    }

    function test_without_ranges_the_label_says_last_reading() {
        var d = detail({ min12: undefined, max12: undefined,
                         min24: undefined, max24: undefined })
        var p = HR.build(ctx(d))[0]
        compare(p.header.label, "Last reading")
        compare(p.header.sub, "5 min ago")
        compare(HR.ageText(0), "Just now")
        compare(HR.ageText(125), "2 h ago")
        compare(HR.ageText(3000), "2 d ago")
        compare(HR.ageText(-1), "")
    }

    function test_week_page_leads_with_the_resting_average() {
        var p = HR.build(ctx(detail()))[1]
        compare(p.header.value, "49")
        compare(p.header.unit, "bpm")
        compare(p.header.label, "7-day avg. resting")
        compare(p.header.sub, "6 days with a resting rate")
        compare(p.body.kind, "trend")
        compare(p.body.points.length, 7)
        compare(p.body.points[0], 52)
        compare(p.body.points[3], null)
        compare(p.body.values[0], "52")
        compare(p.body.values[3], "")
        compare(p.body.labels[0], "S")
        compare(p.body.showValues, true)
        compare(p.footer, "Daily resting rate. Week 43\u2013136")
    }

    function test_week_page_falls_back_to_the_average_heart_rate() {
        var d = detail({ restingAvg7: undefined })
        for (var i = 0; i < 7; i++)
            delete d.week[i].resting
        var p = HR.build(ctx(d))[1]
        compare(p.header.value, "70")
        compare(p.header.label, "7-day average")
        compare(p.body.kind, "text")
        compare(p.body.text, "Not enough resting readings yet")
        compare(p.header.sub, "0 days with a resting rate")
    }

    function test_no_week_leaves_one_page() {
        compare(HR.build(ctx(detail({ week: [] }))).length, 1)
        var bare = []
        for (var i = 0; i < 7; i++)
            bare.push({ t: new Date(2026, 4, 9 + i).getTime() })
        compare(HR.build(ctx(detail({ week: bare }))).length, 1)
    }

    function test_no_heart_rate_says_so() {
        for (var d of [null, { v: 1, available: false, reason: "no-data" },
                       detail({ v: 2 }), { v: 1, available: true },
                       detail({ last: { bpm: 0 } })]) {
            var pages = HR.build(ctx(d))
            compare(pages.length, 1)
            compare(pages[0].body.text, "No heart rate yet")
        }
    }
}
