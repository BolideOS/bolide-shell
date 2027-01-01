import QtQuick 2.9
import QtTest 1.1
import "../src/qml/details/DetailsSun.js" as Sun
import "../src/qml/details/DetailModel.js" as Model
import "../src/qml/glances/Solar.js" as Solar
import "../src/qml/glances/SunGlance.js" as SunGlance
import "../src/qml/GlanceData.js" as GlanceData

// The Sun detail pages (GLANCE_DETAILS.md): one page per day with the dial,
// the times, the mountain model and the empty state. Run with
//   qmltestrunner tests/tst_details_sun.qml
// The location is picked so that solar noon falls in the middle of the host's
// local day, whatever the host time zone is.
TestCase {
    name: "DetailsSun"

    // 12 May 2026, 10:30 local.
    readonly property real now: new Date(2026, 4, 12, 10, 30).getTime()
    readonly property real lon: lonForHostZone()

    function lonForHostZone() {
        var l = -new Date(2026, 4, 12).getTimezoneOffset() / 4
        if (l > 180)
            l -= 360
        if (l < -180)
            l += 360
        return l
    }

    function ctx(extra) {
        var c = { "nowMs": now, "use12h": false, "lat": 46.5, "lon": lon,
                  "elevationM": 0, "horizonDeg": 0 }
        for (var k in extra)
            c[k] = extra[k]
        return c
    }

    // The legend lines hold two times each: rise and set, dawn and dusk.
    readonly property var cells: ({
        "Sunrise": ["Rise/Set", "value"], "Sunset": ["Rise/Set", "value2"],
        "Ridge rise": ["Ridge", "value"], "Ridge set": ["Ridge", "value2"],
        "Dawn": ["Dawn/Dusk", "value"], "Dusk": ["Dawn/Dusk", "value2"],
        "Day length": ["Day/Noon", "value"],
        "Solar noon": ["Day/Noon", "value2"]
    })

    // The ridge line carries its angle in the label ("Ridge 10°").
    function row(page, label) {
        var legend = page.body.legend
        for (var i = 0; i < legend.length; i++)
            if (legend[i].label === label
                    || legend[i].label.indexOf(label + " ") === 0)
                return legend[i]
        return null
    }

    // The time shown for a named event, or null when the page has none.
    function time(page, name) {
        var line = row(page, cells[name][0])
        return line ? line[cells[name][1]] : null
    }

    function daylightShare(page) {
        var total = 0
        var segments = page.body.segments
        for (var i = 0; i < segments.length; i++)
            if (segments[i].color === "daylight")
                total += segments[i].to - segments[i].from
        return total
    }

    // ---- days ----

    function test_the_pager_opens_on_today_and_has_a_month_of_days() {
        compare(Sun.pageCount, 30)
        var today = Sun.pageAt(Sun.initialIndex, ctx({}))
        compare(today.body.centre.value, "Today")
        compare(Sun.pageAt(Sun.initialIndex + 1, ctx({})).body.centre.value,
                "Tomorrow")
        compare(Sun.pageAt(Sun.initialIndex - 1, ctx({})).body.centre.value,
                "Yesterday")
        compare(Sun.pageAt(0, ctx({})).id, "sun--7")
        compare(Sun.pageAt(Sun.pageCount - 1, ctx({})).id, "sun-22")
    }

    function test_every_day_is_a_valid_dial_page_with_the_horizon_action() {
        var pages = []
        for (var i = 0; i < Sun.pageCount; i++)
            pages.push(Sun.pageAt(i, ctx({})))
        compare(Model.validatePages(pages).length, 0)
        for (var j = 0; j < pages.length; j++) {
            compare(pages[j].body.kind, "dial")
            compare(pages[j].action, "horizon")
        }
    }

    function test_the_times_move_from_day_to_day() {
        var today = Sun.pageAt(Sun.initialIndex, ctx({}))
        var later = Sun.pageAt(Sun.initialIndex + 20, ctx({}))
        verify(time(today, "Sunset") !== time(later, "Sunset"))
    }

    function test_only_today_has_the_now_marker() {
        var today = Sun.pageAt(Sun.initialIndex, ctx({}))
        var start = Solar.localDayStartMs(now)
        var span = Solar.addDays(start, 1) - start
        fuzzyCompare(today.body.marker, (now - start) / span, 0.0001)
        compare(Sun.pageAt(Sun.initialIndex + 1, ctx({})).body.marker, -1)
        compare(Sun.pageAt(Sun.initialIndex - 1, ctx({})).body.marker, -1)
    }

    // ---- the times ----

    function test_the_legend_has_the_times_the_sun_maths_gives() {
        var page = Sun.pageAt(Sun.initialIndex, ctx({}))
        var day = Solar.localDayStartMs(now)
        var ev = Solar.dayEvents(day, 46.5, lon)
        compare(page.body.legend.length, 3)
        compare(time(page, "Sunrise"),
                GlanceData.formatTime(ev.sunrise, false))
        compare(time(page, "Sunset"),
                GlanceData.formatTime(ev.sunset, false))
        compare(time(page, "Dawn"),
                GlanceData.formatTime(ev.civilDawn, false))
        compare(time(page, "Dusk"),
                GlanceData.formatTime(ev.civilDusk, false))
        compare(time(page, "Solar noon"),
                GlanceData.formatTime(ev.solarNoon, false))
        compare(time(page, "Day length"),
                GlanceData.durationText(ev.dayLengthMs / 60000))
    }

    function test_twelve_hour_clocks_are_used_when_asked() {
        var page = Sun.pageAt(Sun.initialIndex, ctx({ "use12h": true }))
        verify(/(AM|PM)$/.test(time(page, "Sunset")))
    }

    function test_every_legend_line_holds_two_times_and_the_page_needs_them_all() {
        for (var offset = 0; offset < 2; offset++) {
            var page = Sun.pageAt(Sun.initialIndex,
                                  ctx({ "horizonDeg": offset * 10 }))
            compare(page.body.legend.length, 3)
            for (var i = 0; i < 3; i++) {
                verify(page.body.legend[i].value2 !== undefined)
                verify(page.body.legend[i].value !== "")
            }
            compare(page.body.fitLegend, true)
        }
    }

    function test_the_ridge_angle_is_in_its_legend_label_too() {
        var legend = Sun.pageAt(Sun.initialIndex,
                                ctx({ "horizonDeg": 10 })).body.legend
        compare(legend[1].label, "Ridge 10\u00B0")
        compare(Sun.pageAt(Sun.initialIndex, ctx({})).body.legend[1].label,
                "Dawn/Dusk")
    }

    function test_without_a_ridge_rise_and_set_are_the_glances_times() {
        // The glance counts the observer's height; so must the detail.
        var c = ctx({ "elevationM": 400 })
        var page = Sun.pageAt(Sun.initialIndex, c)
        var day = Solar.localDayStartMs(now)
        var t = SunGlance.dayTimes(day, { "lat": c.lat, "lon": c.lon,
                                          "elevationM": 400, "horizonDeg": 0 })
        compare(time(page, "Sunrise"), GlanceData.formatTime(t.sunrise, false))
        compare(time(page, "Sunset"), GlanceData.formatTime(t.sunset, false))
    }

    function test_the_town_and_the_ridge_are_named_on_the_caption() {
        compare(Sun.pageAt(Sun.initialIndex, ctx({})).caption, "SUN")
        compare(Sun.pageAt(Sun.initialIndex, ctx({ "horizonDeg": 10 })).caption,
                "SUN \u00B7 RIDGE 10\u00B0")
        compare(Sun.pageAt(Sun.initialIndex, ctx({ "town": "Seattle" })).caption,
                "SEATTLE")
        compare(Sun.pageAt(Sun.initialIndex,
                           ctx({ "town": "Seattle", "horizonDeg": 10 })).caption,
                "SEATTLE \u00B7 RIDGE 10\u00B0")
    }

    function test_the_dial_runs_from_night_through_day_and_back() {
        var page = Sun.pageAt(Sun.initialIndex, ctx({}))
        var segments = page.body.segments
        compare(segments[0].from, 0)
        compare(segments[segments.length - 1].to, 1)
        for (var i = 1; i < segments.length; i++)
            compare(segments[i].from, segments[i - 1].to)
        compare(segments[0].color, "night")
        var colors = segments.map(function(s) { return s.color })
        verify(colors.indexOf("daylight") > 0)
        verify(colors.indexOf("civil") > 0)
        // 14 to 16 hours of daylight in May at 46.5 degrees.
        var share = daylightShare(page)
        verify(share > 0.55 && share < 0.72, "daylight share " + share)
    }

    // ---- the mountains ----

    function test_open_horizon_footer_invites_a_ridge() {
        var page = Sun.pageAt(Sun.initialIndex, ctx({}))
        verify(page.footer.indexOf("Open horizon") === 0, page.footer)
        verify(page.footer.indexOf("Tap") > 0)
    }

    function test_a_ridge_brings_dusk_forward_and_shrinks_the_day() {
        var open = Sun.pageAt(Sun.initialIndex, ctx({}))
        var ridge = Sun.pageAt(Sun.initialIndex, ctx({ "horizonDeg": 15 }))
        compare(ridge.body.legend.length, 3)
        verify(time(ridge, "Ridge set") !== null)
        verify(time(ridge, "Ridge rise") !== null)
        compare(time(ridge, "Sunset"), time(open, "Sunset"))
        verify(time(ridge, "Ridge set") < time(open, "Sunset"))
        verify(time(ridge, "Dusk") < time(open, "Dusk"))
        verify(daylightShare(ridge) < daylightShare(open))
        verify(ridge.footer.indexOf("Ridge 15\u00B0: dusk ") === 0,
               ridge.footer)
        verify(ridge.footer.indexOf("sooner") > 0)
    }

    function test_a_higher_ridge_darkens_the_dial_more() {
        var five = daylightShare(Sun.pageAt(Sun.initialIndex,
                                            ctx({ "horizonDeg": 5 })))
        var thirty = daylightShare(Sun.pageAt(Sun.initialIndex,
                                              ctx({ "horizonDeg": 30 })))
        verify(thirty < five, thirty + " vs " + five)
    }

    function test_the_observer_height_lets_the_sun_last_a_little_longer() {
        var low = Sun.pageAt(Sun.initialIndex, ctx({}))
        var high = Sun.pageAt(Sun.initialIndex, ctx({ "elevationM": 3000 }))
        verify(time(high, "Sunset") >= time(low, "Sunset"))
        verify(daylightShare(high) >= daylightShare(low))
    }

    function test_horizon_presets_step_through_and_wrap() {
        compare(Sun.nextHorizon(0), 5)
        compare(Sun.nextHorizon(5), 10)
        compare(Sun.nextHorizon(10), 15)
        compare(Sun.nextHorizon(15), 20)
        compare(Sun.nextHorizon(20), 30)
        compare(Sun.nextHorizon(30), 0)
        compare(Sun.nextHorizon(12), 15)
        compare(Sun.nextHorizon(100), 0)
        compare(Sun.nextHorizon(NaN), 5)
        compare(Sun.nextHorizon(undefined), 5)
    }

    // ---- polar and empty ----

    function test_polar_day_is_one_daylight_ring_without_rise_and_set() {
        var june = new Date(2026, 5, 21, 12, 0).getTime()
        var page = Sun.pageAt(Sun.initialIndex,
                              ctx({ "nowMs": june, "lat": 78, "lon": 15 }))
        compare(page.body.segments.length, 1)
        compare(page.body.segments[0].color, "daylight")
        compare(time(page, "Sunrise"), "--")
        compare(time(page, "Sunset"), "--")
        compare(time(page, "Day length"), "24h")
        compare(Model.validate(page).length, 0)
    }

    function test_polar_night_has_no_daylight() {
        var december = new Date(2026, 11, 21, 12, 0).getTime()
        var page = Sun.pageAt(Sun.initialIndex,
                              ctx({ "nowMs": december, "lat": 78, "lon": 15 }))
        compare(daylightShare(page), 0)
        compare(time(page, "Sunrise"), "--")
        compare(time(page, "Day length"), "--")
    }

    function test_without_a_location_the_page_offers_to_choose_a_town() {
        var unset = Sun.pageAt(Sun.initialIndex,
                               ctx({ "lat": 1000, "lon": 1000 }))
        compare(unset.body.kind, "text")
        compare(unset.body.text, "No town set")
        compare(unset.action, "town")
        compare(Model.validate(unset).length, 0)
        var nan = Sun.pageAt(Sun.initialIndex, ctx({ "lat": NaN }))
        compare(nan.body.text, "No town set")
        for (var i = 0; i < Sun.pageCount; i++)
            compare(Sun.pageAt(i, ctx({ "lat": 1000, "lon": 1000 })).body.kind,
                    "text")
    }

    function test_building_a_month_of_days_is_cheap() {
        var start = Date.now()
        for (var i = 0; i < Sun.pageCount; i++)
            Sun.pageAt(i, ctx({ "horizonDeg": 10 }))
        verify(Date.now() - start < 1500, "took " + (Date.now() - start) + " ms")
    }
}
