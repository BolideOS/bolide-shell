import QtQuick 2.9
import QtTest 1.1
import "../src/qml/details/DetailModel.js" as Model

// The page model of the glance details (GLANCE_DETAILS.md): builders,
// validation and the date / time wording the detail screens share. Run with
//   qmltestrunner tests/tst_details.qml
TestCase {
    name: "DetailModel"

    // 12 May 2026, 10:30 local.
    readonly property real now: new Date(2026, 4, 12, 10, 30).getTime()

    function test_every_body_kind_builds_a_valid_page() {
        var bar = { "track": false, "gaps": true, "marker": 0.5,
                    "segments": [{ "from": 0, "to": 1, "color": "red", "thick": true }] }
        var bodies = [
            Model.columns([{ "top": "3 PM", "value": "21" }]),
            Model.rows([{ "label": "UV index", "value": "3" }]),
            Model.bars([{ "label": "Mon", "value": 4 }], { "max": 10 }),
            Model.trend([1, 2, 3], {}),
            Model.dial({ "segments": [{ "from": 0, "to": 1, "color": "daylight" }] }),
            Model.strip(bar, []),
            { "kind": "hypnogram",
              "segments": [{ "from": 0, "to": 1, "stage": "deep" }] },
            Model.track([[0, 0], [0.01, 0.01]], false),
            Model.button("Start workout", "ios-run", "start"),
            Model.textBody("No data", "")
        ]
        for (var i = 0; i < bodies.length; i++) {
            var page = Model.page("p" + i, "weather", "CAP", null, bodies[i], "")
            compare(Model.validate(page).length, 0, bodies[i].kind)
        }
        compare(Model.kinds.length, bodies.length)
    }

    function test_validate_rejects_pages_that_would_draw_nothing() {
        var bad = [
            Model.page("", "x", "", null, Model.textBody("a"), ""),
            Model.page("a", "x", "", null, { "kind": "pie" }, ""),
            Model.page("a", "x", "", null, { "kind": "columns", "items": [] }, ""),
            Model.page("a", "x", "", null, { "kind": "trend", "points": [1] }, ""),
            Model.page("a", "x", "", null, Model.textBody(""), ""),
            Model.page("a", "x", "", null, Model.dial({}), ""),
            Model.page("a", "x", "", null, Model.track([[0, 0]]), ""),
            Model.page("a", "x", "", null, Model.button("Go", "", ""), "")
        ]
        for (var i = 0; i < bad.length; i++)
            verify(Model.validate(bad[i]).length > 0, "case " + i)
        verify(Model.validate(null).length > 0)
    }

    function test_lists_are_cut_to_what_fits_one_screen() {
        var many = []
        for (var i = 0; i < 12; i++)
            many.push({ "label": "r" + i, "value": "1" })
        compare(Model.rows(many).items.length, Model.maxRows)
        compare(Model.columns(many).items.length, Model.maxColumns)
        compare(Model.dial({ "legend": many }).legend.length, Model.maxLegend)
    }

    function test_empty_page_says_what_is_missing() {
        var page = Model.emptyPage("hourly", "weather", "HOURLY",
                                   "No hourly forecast", "Sync weather")
        compare(page.body.kind, "text")
        compare(page.body.text, "No hourly forecast")
        compare(page.body.hint, "Sync weather")
        compare(Model.validate(page).length, 0)
    }

    function test_band_bar_marks_the_reading_and_greys_an_unknown_one() {
        var bands = [{ "lo": 0, "hi": 50, "w": 1, "color": "green" },
                     { "lo": 50, "hi": 100, "w": 1, "color": "red" }]
        var known = Model.bandBar(bands, 75)
        compare(known.segments.length, 2)
        fuzzyCompare(known.marker, 0.75, 0.0001)
        compare(known.segments[1].thick, true)
        var unknown = Model.bandBar(bands, undefined)
        compare(unknown.marker, -1)
        compare(unknown.segments[0].color, "grey")
    }

    function test_day_labels() {
        var day = 86400000
        compare(Model.dayLabel(now, now), "Today")
        compare(Model.dayLabel(now + day, now), "Tomorrow")
        compare(Model.dayLabel(now - day, now), "Yesterday")
        // 14 May 2026 is a Thursday.
        compare(Model.dayLabel(now + 2 * day, now), "Thursday")
        compare(Model.shortWeekday(now + 2 * day), "Thu")
        compare(Model.dateText(now), "12 May")
        compare(Model.daysBetween(now, now + 3 * day + 3600000), 3)
    }

    function test_hour_labels_follow_the_clock_setting() {
        var three = new Date(2026, 4, 12, 15, 0).getTime()
        var midnight = new Date(2026, 4, 12, 0, 5).getTime()
        compare(Model.hourLabel(three, false), "15")
        compare(Model.hourLabel(three, true), "3p")
        compare(Model.hourLabel(midnight, true), "12a")
        compare(Model.hourLabel(midnight, false), "00")
    }

    function test_updated_text() {
        var day = 86400000
        compare(Model.updatedText(0, now, false), "Never updated")
        compare(Model.updatedText(undefined, now, false), "Never updated")
        compare(Model.updatedText(now - 20000, now, false), "Updated just now")
        compare(Model.updatedText(now - 2 * 3600000, now, false), "Updated 08:30")
        compare(Model.updatedText(now - day, now, false), "Updated yesterday")
        // 8 May 2026 was a Friday, 4 days before.
        compare(Model.updatedText(now - 4 * day, now, false), "Updated Friday")
        compare(Model.updatedText(now - 20 * day, now, false), "Updated 22 Apr")
    }

    function test_clock_text() {
        compare(Model.clockText(205), "3:25")
        compare(Model.clockText(3725), "1:02:05")
        compare(Model.clockText(59.6), "1:00")
        compare(Model.clockText(-1), "--")
        compare(Model.clockText(undefined), "--")
    }

    function test_page_text_never_prints_undefined() {
        var page = Model.page("a", "x", undefined, Model.header(undefined, null, "", undefined),
                              Model.textBody("m"), undefined)
        compare(page.caption, "")
        compare(page.footer, "")
        compare(page.header.value, "")
    }
}
