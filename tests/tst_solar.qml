import QtQuick 2.12
import QtTest 1.12
import "../src/qml/glances/Solar.js" as Solar

// Solar position / rise-set-twilight maths (Solar.js). All UTC-anchored
// cases use explicit Date.UTC() instants so the results do not depend on
// the host's timezone; only the small, clearly-marked local-time section at
// the bottom (formatClock/localDayStartMs/addDays) uses local Date values,
// matching how those functions are meant to be used.
//
// Reference values for the astronomical assertions were cross-checked with
// PyEphem 4.2.1 (obs.pressure = 0, so it reports the same refraction-free
// geometric values Solar.js computes) rather than taken on faith from the
// NOAA low-precision formulae this file also implements, so the test is not
// simply checking the implementation against itself. All comparisons use a
// tolerance of at least +/-2 minutes, matching the stated accuracy of the
// NOAA low-precision method. Run with:
//   qmltestrunner-qt5 -input tests/tst_solar.qml
TestCase {
    name: "Solar"

    readonly property int minute: 60000
    readonly property int twoMinutes: 2 * 60000

    function verifyClose(actualMs, expectedMs, toleranceMs, msg) {
        var diff = Math.abs(actualMs - expectedMs)
        verify(diff <= toleranceMs,
               msg + " diff=" + (diff / 1000).toFixed(1) + "s "
               + "actual=" + new Date(actualMs).toISOString()
               + " expected=" + new Date(expectedMs).toISOString())
    }

    // ---- elevation / azimuth ----

    function test_seattle_solstice_noon_elevation_matches_known_maximum() {
        // Seattle's noon elevation at the June solstice is 90 - |lat - 23.44|
        // = 90 - 24.17 = 65.83 deg; PyEphem transit altitude agrees to 0.01 deg.
        var el = Solar.elevationDeg(Date.UTC(2024, 5, 21, 20, 11, 19),
                                     47.6062, -122.3321)
        fuzzyCompare(el, 65.83, 0.2)
    }

    function test_equator_equinox_noon_elevation_is_close_to_the_zenith() {
        // 2024-03-20 is equinox day; at the equator the Sun passes within a
        // fraction of a degree of the zenith (PyEphem: 89.85 deg at transit).
        var el = Solar.elevationDeg(Date.UTC(2024, 2, 20, 12, 7, 18), 0.0, 0.0)
        fuzzyCompare(el, 89.85, 0.3)
    }

    function test_azimuth_is_due_south_ish_at_local_solar_noon() {
        var az = Solar.azimuthDeg(Date.UTC(2024, 5, 21, 20, 11, 19),
                                   47.6062, -122.3321)
        verify(az > 170 && az < 190, "azimuth at transit should be near 180: " + az)
    }

    function test_azimuth_always_stays_in_the_0_360_range() {
        var samples = [
            Date.UTC(2024, 0, 1, 0, 0, 0),
            Date.UTC(2024, 5, 21, 6, 0, 0),
            Date.UTC(2024, 11, 21, 18, 0, 0)
        ]
        for (var i = 0; i < samples.length; i++) {
            var az = Solar.azimuthDeg(samples[i], 46.8, 8.0)
            verify(az >= 0 && az < 360, "azimuth out of range: " + az)
        }
    }

    // ---- crossings(): rise/set over a 24h window ----

    function test_seattle_solstice_sunrise_and_sunset_match_the_almanac() {
        // NOAA/USNO-style published values for Seattle (47.6062N 122.3321W)
        // on 2024-06-21 are sunrise ~12:11 UTC, sunset ~04:11 UTC the next
        // day; PyEphem (pressure=0, horizon=-0.8333) gives 12:09:44 and
        // 2024-06-22 04:12:52. The window starts at 06:00 UTC (a few hours
        // after the Sun has set for the night) so it cleanly contains one
        // rise followed by one set, rather than the "Sun already up at
        // window start" edge case exercised separately below.
        var c = Solar.crossings(Date.UTC(2024, 5, 21, 6, 0, 0),
                                 47.6062, -122.3321, -0.8333)
        compare(c.state, "normal")
        verifyClose(c.rise, Date.UTC(2024, 5, 21, 12, 11, 0), twoMinutes, "sunrise")
        verifyClose(c.set, Date.UTC(2024, 5, 22, 4, 12, 0), twoMinutes, "sunset")
    }

    function test_window_starting_while_the_sun_is_already_up_returns_set_before_rise() {
        // Same place/day, but the window starts at UTC midnight: Seattle's
        // previous evening's daylight (UTC-7 in June) spills a few hours
        // past UTC midnight, so the first *downward* crossing in-window
        // (the tail of that sunset) happens before the first *upward* one
        // (this morning's sunrise). Both must still be returned.
        var c = Solar.crossings(Date.UTC(2024, 5, 21, 0, 0, 0),
                                 47.6062, -122.3321, -0.8333)
        compare(c.state, "normal")
        verify(c.rise !== null && c.set !== null)
        verify(c.set < c.rise, "expected set before rise, got set=" +
               new Date(c.set).toISOString() + " rise=" + new Date(c.rise).toISOString())
        verifyClose(c.set, Date.UTC(2024, 5, 21, 4, 11, 0), twoMinutes, "early set")
        verifyClose(c.rise, Date.UTC(2024, 5, 21, 12, 11, 0), twoMinutes, "rise")
    }

    function test_equator_equinox_day_length_is_about_twelve_hours() {
        var c = Solar.crossings(Date.UTC(2024, 2, 20, 0, 0, 0), 0.0, 0.0, -0.8333)
        compare(c.state, "normal")
        verifyClose(c.rise, Date.UTC(2024, 2, 20, 6, 3, 0), twoMinutes, "equator sunrise")
        verifyClose(c.set, Date.UTC(2024, 2, 20, 18, 11, 0), twoMinutes, "equator sunset")
        var dayLen = c.set - c.rise
        verifyClose(dayLen, 12 * 3600000 + 7 * minute + 30000, twoMinutes, "day length")
    }

    function test_polar_day_at_78n_midsummer_never_dips_below_the_horizon() {
        var c = Solar.crossings(Date.UTC(2024, 5, 21, 0, 0, 0), 78.0, 0.0, -0.8333)
        compare(c.state, "alwaysAbove")
        compare(c.rise, null)
        compare(c.set, null)
    }

    function test_polar_night_at_78n_midwinter_never_rises() {
        var c = Solar.crossings(Date.UTC(2024, 11, 21, 0, 0, 0), 78.0, 0.0, -0.8333)
        compare(c.state, "alwaysBelow")
        compare(c.rise, null)
        compare(c.set, null)
    }

    // ---- dayEvents(): full set of twilight events for one day ----

    function test_alps_midsummer_twilight_events_are_in_chronological_order() {
        // 46.8N is just below the ~48.5N "midnight sun fringe" for civil/
        // nautical/astronomical twilight at the June solstice, so all four
        // thresholds still produce both a dawn and a dusk on this date;
        // PyEphem confirms each (astro dawn ~00:40 to astro dusk ~22:20).
        var ev = Solar.dayEvents(Date.UTC(2024, 5, 21, 0, 0, 0), 46.8, 8.0)
        compare(ev.state, "normal")
        var order = [ev.astronomicalDawn, ev.nauticalDawn, ev.civilDawn,
                     ev.sunrise, ev.solarNoon, ev.sunset,
                     ev.civilDusk, ev.nauticalDusk, ev.astronomicalDusk]
        for (var i = 0; i < order.length; i++)
            verify(order[i] !== null, "event " + i + " should not be null")
        for (i = 0; i < order.length - 1; i++)
            verify(order[i] < order[i + 1],
                   "events out of order at index " + i + ": " +
                   new Date(order[i]).toISOString() + " >= " +
                   new Date(order[i + 1]).toISOString())
        verify(ev.dayLengthMs > 0 && ev.dayLengthMs < 24 * 3600000)
    }

    function test_equator_equinox_day_length_via_dayEvents_matches_crossings() {
        var ev = Solar.dayEvents(Date.UTC(2024, 2, 20, 0, 0, 0), 0.0, 0.0)
        compare(ev.state, "normal")
        fuzzyCompare(ev.solarNoonElevationDeg, 89.85, 0.3)
        verifyClose(ev.dayLengthMs, 12 * 3600000 + 7 * minute + 30000, twoMinutes,
                    "equator day length")
    }

    function test_polar_day_and_night_day_length_are_the_extremes() {
        var day = Solar.dayEvents(Date.UTC(2024, 5, 21, 0, 0, 0), 78.0, 0.0)
        compare(day.state, "alwaysAbove")
        compare(day.sunrise, null)
        compare(day.sunset, null)
        compare(day.dayLengthMs, 86400000)

        var night = Solar.dayEvents(Date.UTC(2024, 11, 21, 0, 0, 0), 78.0, 0.0)
        compare(night.state, "alwaysBelow")
        compare(night.sunrise, null)
        compare(night.sunset, null)
        compare(night.dayLengthMs, 0)
    }

    // Mutation guard: if someone "simplifies" SUNRISE_SUNSET_DEG from -0.833
    // to 0 inside Solar.js, this must fail. A -0.833 degree threshold is
    // reached while the Sun is still a touch below the 0 degree (geometric
    // horizon) threshold, so dayEvents().sunrise must be measurably earlier
    // (several minutes, at this latitude) than a 0 degree crossing.
    function test_the_standard_minus_0_833_degree_threshold_is_actually_used() {
        var events = Solar.dayEvents(Date.UTC(2024, 5, 21, 6, 0, 0), 47.6062, -122.3321)
        var geometricHorizon = Solar.crossings(Date.UTC(2024, 5, 21, 6, 0, 0),
                                                47.6062, -122.3321, 0)
        var diffMinutes = (geometricHorizon.rise - events.sunrise) / minute
        verify(diffMinutes > 2 && diffMinutes < 15,
               "expected the -0.833 deg sunrise to be a few minutes before the " +
               "0 deg crossing, got " + diffMinutes + " minutes")
    }

    // ---- horizonDipDeg() ----

    function test_horizon_dip_is_zero_at_or_below_ground_level() {
        compare(Solar.horizonDipDeg(0), 0)
        compare(Solar.horizonDipDeg(-5), 0)
    }

    function test_horizon_dip_matches_the_nautical_almanac_formula() {
        // dip = 1.76 * sqrt(metres) arc-minutes; at 2000 m that is 78.7' = 1.31 deg.
        fuzzyCompare(Solar.horizonDipDeg(2000), 1.31, 0.02)
    }

    // ---- mountainDarkness() ----

    function test_mountains_lose_the_evening_sun_well_before_the_flat_horizon_does() {
        var md = Solar.mountainDarkness(Date.UTC(2024, 5, 21, 0, 0, 0), 46.8, 8.0,
                                         { skylineDeg: 10 })
        compare(md.skylineDeg, 10)
        verify(md.lossMs !== null && md.gainMs !== null)
        verify(md.lossMs > 0 && md.lossMs < 90 * minute,
               "lossMs out of plausible range: " + md.lossMs)
        verify(md.gainMs > 0 && md.gainMs < 90 * minute,
               "gainMs out of plausible range: " + md.gainMs)
        verify(md.terrainDusk > md.terrainSunset,
               "terrainDusk should be after terrainSunset")
    }

    function test_an_open_skyline_at_ground_level_matches_the_flat_horizon() {
        var md = Solar.mountainDarkness(Date.UTC(2024, 5, 21, 0, 0, 0), 46.8, 8.0,
                                         { skylineDeg: 0, observerElevationM: 0 })
        compare(md.dipDeg, 0)
        verify(Math.abs(md.terrainSunset - md.flatSunset) < 1000,
               "skyline 0 / elevation 0 should reproduce the flat sunset")
        verify(Math.abs(md.terrainSunrise - md.flatSunrise) < 1000)
    }

    function test_a_taller_skyline_always_brings_sunset_forward() {
        var s5 = Solar.mountainDarkness(Date.UTC(2024, 5, 21, 0, 0, 0), 46.8, 8.0,
                                         { skylineDeg: 5 }).terrainSunset
        var s10 = Solar.mountainDarkness(Date.UTC(2024, 5, 21, 0, 0, 0), 46.8, 8.0,
                                          { skylineDeg: 10 }).terrainSunset
        var s15 = Solar.mountainDarkness(Date.UTC(2024, 5, 21, 0, 0, 0), 46.8, 8.0,
                                          { skylineDeg: 15 }).terrainSunset
        verify(s5 > s10 && s10 > s15,
               "expected strictly earlier sunset as skylineDeg grows: " +
               new Date(s5).toISOString() + " / " + new Date(s10).toISOString() +
               " / " + new Date(s15).toISOString())
    }

    function test_mountainDarkness_defaults_to_a_flat_open_horizon() {
        var md = Solar.mountainDarkness(Date.UTC(2024, 5, 21, 0, 0, 0), 46.8, 8.0)
        compare(md.skylineDeg, 0)
        compare(md.dipDeg, 0)
        verify(Math.abs(md.terrainSunset - md.flatSunset) < 1000)
    }

    // ---- horizonThresholds() / lightClass() / shared scan ----

    function test_horizonThresholds_default_to_the_flat_horizon_limits() {
        var t = Solar.horizonThresholds()
        fuzzyCompare(t.sun, -0.833, 0.001)
        compare(t.civil, -6)
        compare(t.nautical, -12)
        compare(t.astronomical, -18)
        compare(t.dipDeg, 0)
        compare(t.skylineDeg, 0)
    }

    function test_horizonThresholds_follow_the_skyline_and_the_observer_height() {
        var ridge = Solar.horizonThresholds({ skylineDeg: 12 })
        fuzzyCompare(ridge.sun, 12 - 0.833, 0.001)
        compare(ridge.civil, 6)
        compare(ridge.nautical, 0)
        compare(ridge.astronomical, -6)
        var high = Solar.horizonThresholds({ observerElevationM: 2500 })
        verify(high.sun < -0.833 - 1.4 && high.sun > -0.833 - 1.6,
               "dip of 2500 m should be about 1.47 deg: " + high.sun)
        // A skyline wins over the observer-height dip.
        compare(Solar.horizonThresholds({ skylineDeg: 5,
                                          observerElevationM: 2500 }).sun,
                5 - 0.833)
        compare(Solar.horizonThresholds({ skylineDeg: -3 }).skylineDeg, 0)
    }

    function test_lightClass_walks_down_through_the_twilights() {
        var t = Solar.horizonThresholds()
        compare(Solar.lightClass(30, t), 0)
        compare(Solar.lightClass(-0.5, t), 0)
        compare(Solar.lightClass(-1, t), 1)
        compare(Solar.lightClass(-6, t), 1)
        compare(Solar.lightClass(-7, t), 2)
        compare(Solar.lightClass(-13, t), 3)
        compare(Solar.lightClass(-19, t), 4)
        var ridge = Solar.horizonThresholds({ skylineDeg: 10 })
        compare(Solar.lightClass(5, ridge), 1)
        compare(Solar.lightClass(11, ridge), 0)
    }

    function test_mountainDarkness_carries_the_flat_day_events_too() {
        var day = Date.UTC(2024, 5, 21, 0, 0, 0)
        var md = Solar.mountainDarkness(day, 46.8, 8.0, { skylineDeg: 10 })
        var ev = Solar.dayEvents(day, 46.8, 8.0)
        compare(md.flat.sunrise, ev.sunrise)
        compare(md.flat.sunset, ev.sunset)
        compare(md.flat.solarNoon, ev.solarNoon)
        compare(md.flatDusk, ev.civilDusk)
        verify(md.terrainDawn > md.flatDawn)
        verify(md.terrainDusk < md.flatDusk)
    }

    function test_a_shared_scan_gives_the_same_crossings_as_a_fresh_one() {
        var day = Date.UTC(2024, 2, 20, 0, 0, 0)
        var samples = Solar.sampleElevations(day, 51.5, -0.1)
        compare(samples.length, 145)
        var a = Solar.crossingsIn(samples, 51.5, -0.1, -6)
        var b = Solar.crossings(day, 51.5, -0.1, -6)
        compare(a.rise, b.rise)
        compare(a.set, b.set)
        compare(a.state, b.state)
    }

    // ---- local-time helpers ----

    function test_localDayStartMs_is_local_midnight_on_or_before_now() {
        var now = Date.now()
        var start = Solar.localDayStartMs(now)
        var d = new Date(start)
        compare(d.getHours(), 0)
        compare(d.getMinutes(), 0)
        compare(d.getSeconds(), 0)
        verify(start <= now && now - start < 86400000)
    }

    function test_addDays_always_lands_on_local_midnight() {
        var start = Solar.localDayStartMs(new Date(2024, 0, 15, 12, 0, 0).getTime())
        for (var n = -40; n <= 40; n += 7) {
            var d = new Date(Solar.addDays(start, n))
            compare(d.getHours(), 0, "offset " + n)
            compare(d.getMinutes(), 0, "offset " + n)
        }
    }

    function test_addDays_is_dst_safe_across_a_spring_forward_transition() {
        // Clocks spring forward at 02:00 local on 2024-03-10 in US zones
        // (23 h wall-clock day), so the transition falls *within* March 10,
        // between its own midnight and March 11's. Skip the DST-specific
        // half of this check on a host whose local timezone does not
        // observe DST there (getTimezoneOffset() would be unchanged), so
        // the test stays meaningful without being tied to one timezone.
        var day10Noon = new Date(2024, 2, 10, 12, 0, 0)
        var day11Noon = new Date(2024, 2, 11, 12, 0, 0)
        var dstStart = Solar.localDayStartMs(day10Noon.getTime())
        var naiveNextDay = dstStart + 86400000
        var safeNextDay = Solar.addDays(dstStart, 1)

        compare(new Date(safeNextDay).getHours(), 0)
        compare(new Date(safeNextDay).getDate(), 11)

        if (day10Noon.getTimezoneOffset() !== day11Noon.getTimezoneOffset()) {
            verify(safeNextDay !== naiveNextDay,
                   "expected addDays to differ from naive +24h across the DST jump")
        }
    }

    function test_formatClock_zero_pads_24_hour_time() {
        var d = new Date(2024, 0, 1, 5, 3, 0)
        compare(Solar.formatClock(d.getTime(), false), "05:03")
        var e = new Date(2024, 0, 1, 23, 59, 0)
        compare(Solar.formatClock(e.getTime(), false), "23:59")
    }

    function test_formatClock_12_hour_handles_noon_and_midnight() {
        compare(Solar.formatClock(new Date(2024, 0, 1, 0, 0, 0).getTime(), true), "12:00 AM")
        compare(Solar.formatClock(new Date(2024, 0, 1, 12, 0, 0).getTime(), true), "12:00 PM")
        compare(Solar.formatClock(new Date(2024, 0, 1, 13, 30, 0).getTime(), true), "1:30 PM")
    }

    function test_formatDuration_omits_hours_when_zero() {
        compare(Solar.formatDuration(3 * 3600000 + 14 * minute), "3H 14M")
        compare(Solar.formatDuration(42 * minute), "42M")
        compare(Solar.formatDuration(0), "0M")
    }
}
