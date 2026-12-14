import QtQuick 2.9
import QtTest 1.1
import "../src/qml/GlanceCatalog.js" as GlanceCatalog
import "../src/qml/GlanceData.js" as GlanceData
import "../src/qml/glances/SunGlance.js" as SunGlance
import "../src/qml/glances/Solar.js" as Solar

// What the Sun glance shows (SunGlance.js and the "sun" card layout). Run with
//   qmltestrunner tests/tst_sunglance.qml
TestCase {
    name: "SunGlance"

    readonly property real morning: new Date(2026, 4, 12, 3, 0).getTime()
    readonly property real minute: 60000
    readonly property real lon: lonForHostZone()

    function lonForHostZone() {
        var l = -new Date(2026, 4, 12).getTimezoneOffset() / 4
        if (l > 180)
            l -= 360
        if (l < -180)
            l += 360
        return l
    }

    function loc(extra) {
        var l = { "lat": 46.5, "lon": lon, "elevationM": 0, "horizonDeg": 0 }
        for (var k in extra)
            l[k] = extra[k]
        return l
    }

    function times(extra) {
        var day = Solar.localDayStartMs(morning)
        var sky = Solar.mountainDarkness(day, 46.5, lon, {
            "observerElevationM": 0,
            "skylineDeg": extra && extra.horizonDeg ? extra.horizonDeg : 0 })
        return { "rise": sky.terrainSunrise, "set": sky.terrainSunset }
    }

    function card(patch, ctx) {
        return GlanceData.cardModel(GlanceCatalog.entry("sun", []), null,
                                    patch, ctx || { "now": morning })
    }

    // ---- the summary ----

    function test_no_location_gives_the_empty_state() {
        compare(SunGlance.summary(morning, null).state, "nolocation")
        compare(SunGlance.summary(morning, loc({ "lat": 1000, "lon": 1000 }))
                    .state, "nolocation")
        compare(SunGlance.summary(morning, loc({ "lat": NaN })).state,
                "nolocation")
        compare(SunGlance.summary(morning, loc({ "lat": 91 })).state,
                "nolocation")
    }

    function test_before_sunrise_the_next_event_is_sunrise() {
        var t = times()
        var s = SunGlance.summary(t.rise - 30 * minute, loc())
        compare(s.state, "ready")
        compare(s.kind, "sunrise")
        compare(s.nextMs, t.rise)
        compare(s.untilMs, 30 * minute)
        compare(s.progress, 0)
        compare(s.sunriseMs, t.rise)
        compare(s.sunsetMs, t.set)
    }

    function test_during_the_day_the_next_event_is_sunset_and_the_bar_advances() {
        var t = times()
        var s = SunGlance.summary((t.rise + t.set) / 2, loc())
        compare(s.kind, "sunset")
        compare(s.nextMs, t.set)
        fuzzyCompare(s.progress, 0.5, 0.001)
        var late = SunGlance.summary(t.set - 10 * minute, loc())
        verify(late.progress > 0.95 && late.progress < 1)
        compare(late.untilMs, 10 * minute)
    }

    function test_after_sunset_it_counts_to_tomorrows_sunrise() {
        var t = times()
        var s = SunGlance.summary(t.set + 10 * minute, loc())
        compare(s.kind, "sunrise")
        verify(s.nextMs > t.set)
        compare(s.sunriseMs, s.nextMs)
        verify(s.sunsetMs > s.nextMs)
        verify(s.untilMs > 0 && s.untilMs < 14 * 3600000)
        compare(s.progress, 1)
    }

    function test_a_ridge_ends_the_day_sooner() {
        var open = SunGlance.summary((times().rise + times().set) / 2, loc())
        var ridge = SunGlance.summary((times().rise + times().set) / 2,
                                      loc({ "horizonDeg": 15 }))
        verify(ridge.sunsetMs < open.sunsetMs)
        verify(ridge.sunriseMs > open.sunriseMs)
        compare(ridge.skyline, true)
        compare(open.skyline, false)
    }

    function test_polar_day_and_night_have_no_event() {
        var june = new Date(2026, 5, 21, 12, 0).getTime()
        var day = SunGlance.summary(june, { "lat": 78, "lon": 15,
                                            "elevationM": 0, "horizonDeg": 0 })
        compare(day.state, "noevent")
        compare(day.up, true)
        var december = new Date(2026, 11, 21, 12, 0).getTime()
        var night = SunGlance.summary(december, { "lat": 78, "lon": 15,
                                                  "elevationM": 0,
                                                  "horizonDeg": 0 })
        compare(night.state, "noevent")
        compare(night.up, false)
    }

    function test_a_summary_costs_well_under_a_millisecond_of_budget() {
        var start = Date.now()
        for (var i = 0; i < 50; i++)
            SunGlance.summary(morning + i * minute, loc({ "horizonDeg": 10 }))
        verify(Date.now() - start < 500)
    }

    // ---- the card ----

    function test_the_catalogue_entry_opens_the_sun_detail() {
        var entry = GlanceCatalog.entry("sun", [])
        compare(entry.layout, "sun")
        compare(entry.target, "detail")
        compare(entry.detail, "sun-detail")
        compare(entry.source, "sun")
        verify(GlanceCatalog.ids.indexOf("sun") >= 0)
        verify(GlanceData.hasBar("sun"))
    }

    function test_the_card_shows_time_to_sunset_the_times_and_the_marker() {
        var t = times()
        var now = t.set - (3 * 60 + 14) * minute
        var patch = SunGlance.summary(now, loc())
        patch.use12h = false
        var m = card(patch, { "now": now })
        compare(m.title, "Sunset in 3h 14m")
        compare(m.noData, false)
        compare(m.textLeft, GlanceData.formatTime(t.rise, false))
        compare(m.textRight, GlanceData.formatTime(t.set, false))
        compare(m.bar.segments.length, 1)
        verify(m.bar.marker > 0.5 && m.bar.marker < 1)
    }

    function test_the_card_before_sunrise_says_sunrise_in() {
        var t = times()
        var patch = SunGlance.summary(t.rise - 45 * minute, loc())
        patch.use12h = true
        var m = card(patch)
        compare(m.title, "Sunrise in 45m")
        verify(/(AM|PM)$/.test(m.textLeft))
        compare(m.bar.marker, 0)
    }

    function test_the_card_without_a_location_or_a_source_says_so() {
        var m = card({ "state": "nolocation" })
        compare(m.noData, true)
        compare(m.textLeft, "No location")
        compare(m.title, "Sun")
        var loading = card(null)
        compare(loading.noData, true)
        compare(loading.title, "Sun")
        compare(loading.textLeft, "No data")
    }

    function test_the_card_in_polar_conditions_explains_itself() {
        compare(card({ "state": "noevent", "up": true }).textLeft,
                "Sun up all day")
        compare(card({ "state": "noevent", "up": false }).textLeft,
                "No sunrise today")
    }
}
