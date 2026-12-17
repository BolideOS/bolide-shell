import QtQuick 2.12
import QtTest 1.12
import "../src/qml/GShockLcd.js" as Gs

// Data and dot-matrix logic of the G-Shock LCD watchface (022-gshock-lcd.qml).
// Everything here is pure and uses explicit epoch values, so the results do
// not depend on the host's timezone. Run with:
//   QT_QPA_PLATFORM=offscreen qmltestrunner -input tests/tst_gshock_lcd.qml
TestCase {
    name: "GShockLcd"

    readonly property real hour: 3600000
    // 2026-12-17 18:09:30 UTC, a Thursday.
    readonly property real now: Date.UTC(2026, 11, 17, 18, 9, 30)

    function row(ts, avg, count) {
        return { ts: ts, min: 0, max: 0, avg: avg, count: count === undefined ? 1 : count }
    }

    function litCount(frame) {
        var n = 0
        for (var r = 0; r < frame.length; ++r)
            for (var c = 0; c < frame[r].length; ++c)
                n += frame[r][c]
        return n
    }

    // ---- hourly step buckets ----

    function test_chart_window_is_the_last_twelve_epoch_hours() {
        var from = Gs.chartFromMs(now)
        compare(from, Date.UTC(2026, 11, 17, 7, 0, 0))
        compare(Gs.hourStartMs(now), Date.UTC(2026, 11, 17, 18, 0, 0))
        compare(Gs.hourStartMs(now) - from, 11 * hour)
    }

    function test_parse_sums_avg_times_count_into_the_right_hour() {
        var from = Gs.chartFromMs(now)
        var reply = JSON.stringify([
            row(from, 100, 3),
            row(from + 5 * hour, 40.4, 5),
            row(from + 11 * hour, 7, 1)
        ])
        var values = Gs.parseStepBuckets(reply, now)
        compare(values.length, 12)
        compare(values[0], 300)
        compare(values[5], 202)
        compare(values[11], 7)
        compare(values[1], 0)
    }

    function test_parse_ignores_rows_outside_the_window_or_off_the_hour() {
        var from = Gs.chartFromMs(now)
        var reply = JSON.stringify([
            row(from - hour, 999),
            row(from + 12 * hour, 999),
            row(from + 2 * hour + 60000, 999),
            row(from + 2 * hour, 11)
        ])
        var values = Gs.parseStepBuckets(reply, now)
        compare(Gs.peakOf(values), 11)
        compare(values[2], 11)
    }

    function test_parse_accumulates_rows_that_share_an_hour() {
        var from = Gs.chartFromMs(now)
        var values = Gs.parseStepBuckets(
            JSON.stringify([row(from, 10), row(from, 5)]), now)
        compare(values[0], 15)
    }

    function test_parse_rejects_malformed_replies() {
        var from = Gs.chartFromMs(now)
        var bad = [
            "{}",
            "not json",
            JSON.stringify([null]),
            JSON.stringify([{ ts: from, avg: "x", count: 1 }]),
            JSON.stringify([row(from, -1)]),
            JSON.stringify([row(from, 1, -2)])
        ]
        for (var i = 0; i < bad.length; ++i) {
            var threw = false
            try {
                Gs.parseStepBuckets(bad[i], now)
            } catch (e) {
                threw = true
            }
            verify(threw, "reply " + i + " must be rejected: " + bad[i])
        }
    }

    function test_empty_history_is_twelve_zero_buckets() {
        var values = Gs.parseStepBuckets("[]", now)
        compare(values.length, 12)
        compare(Gs.peakOf(values), 0)
    }

    // ---- bar levels ----

    function test_bars_scale_to_the_peak_and_any_steps_light_one_segment() {
        var levels = Gs.barLevels([1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 500, 1000])
        compare(levels.length, 12)
        compare(levels[11], 8)
        compare(levels[10], 4)
        compare(levels[0], 1)
        compare(levels[1], 0)
    }

    function test_quiet_day_does_not_inflate_tiny_counts() {
        // Below MIN_SCALE the chart keeps a fixed scale, so 5 steps stay small.
        var levels = Gs.barLevels([5, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 100])
        compare(levels[0], 1)
        compare(levels[11], 8)
    }

    // ---- LCD text ----

    function test_cell_text_right_aligns_clamps_and_dashes_unknown() {
        compare(Gs.cellText(8342, 5), " 8342")
        compare(Gs.cellText(0, 5), "    0")
        compare(Gs.cellText(123456, 5), "99999")
        compare(Gs.cellText(72, 3), " 72")
        compare(Gs.cellText(undefined, 3), " --")
        compare(Gs.cellText(NaN, 3), " --")
        compare(Gs.cellText(-4, 3), " --")
    }

    function test_heart_rate_label_shows_age_only_when_stale() {
        compare(Gs.heartRateLabel(false, 0), "HR")
        compare(Gs.heartRateLabel(true, 2 * 60000), "HR")
        compare(Gs.heartRateLabel(true, 25 * 60000), "HR 25M")
        compare(Gs.heartRateLabel(true, 5 * hour), "HR 5H")
        compare(Gs.heartRateLabel(true, 3 * 24 * hour), "HR 3D")
        compare(Gs.heartRateLabel(true, 400 * 24 * hour), "HR 99D")
    }

    // ---- weather ----

    function test_weather_needs_a_fresh_forecast_and_a_code() {
        var stamp = Math.floor(now / 1000) - 3600
        var fresh = Gs.weatherIconState(stamp, 802, now)
        verify(fresh.ready)
        compare(fresh.keyDay, 0)

        var older = Gs.weatherIconState(stamp - 86400, 802, now)
        verify(older.ready)
        compare(older.keyDay, 1)

        verify(!Gs.weatherIconState(0, 802, now).ready)
        verify(!Gs.weatherIconState(undefined, 802, now).ready)
        verify(!Gs.weatherIconState(stamp, 0, now).ready)
        verify(!Gs.weatherIconState(stamp - 6 * 86400, 802, now).ready)
        // A timestamp in the future is not a valid forecast.
        verify(!Gs.weatherIconState(stamp + 3 * 86400, 802, now).ready)
    }

    function test_weather_codes_map_to_installed_icons() {
        compare(Gs.weatherIconName(800), "ios-sunny")
        compare(Gs.weatherIconName(801), "ios-partly-sunny")
        compare(Gs.weatherIconName(803), "ios-cloudy")
        compare(Gs.weatherIconName(211), "ios-thunderstorm")
        compare(Gs.weatherIconName(502), "ios-rainy")
        compare(Gs.weatherIconName(511), "ios-snow")
        compare(Gs.weatherIconName(904), "ios-flame")
        compare(Gs.weatherIconName("800"), "ios-sunny")
        // Unknown or missing codes have no icon, so the face shows the
        // crossed-out cloud instead of a wrong one.
        compare(Gs.weatherIconName(0), "")
        compare(Gs.weatherIconName(999), "")
        compare(Gs.weatherIconName(undefined), "")
        var stamp = Math.floor(now / 1000) - 3600
        compare(Gs.weatherIconState(stamp, 800, now).name, "ios-sunny")
        verify(!Gs.weatherIconState(stamp, 999, now).ready)
        compare(Gs.weatherIconState(stamp, 999, now).name, "")
    }

    // ---- dot matrix ----

    function test_weekday_name_wraps_and_names_all_seven_days() {
        compare(Gs.weekdayName(0), "SUN")
        compare(Gs.weekdayName(4), "THU")
        compare(Gs.weekdayName(6), "SAT")
        compare(Gs.weekdayName(7), "SUN")
        compare(Gs.weekdayName(-1), "SAT")
    }

    function test_every_weekday_letter_has_a_glyph() {
        for (var d = 0; d < 7; ++d) {
            var name = Gs.weekdayName(d)
            for (var i = 0; i < name.length; ++i) {
                var glyph = Gs.FONT[name.charAt(i)]
                verify(glyph !== undefined, "no glyph for " + name.charAt(i))
                compare(glyph.length, 7)
            }
        }
    }

    function test_frame_has_matrix_size_and_stays_binary() {
        var frame = Gs.matrixFrame(4, Gs.barLevels([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 200]))
        compare(frame.length, Gs.MATRIX_ROWS)
        for (var r = 0; r < frame.length; ++r) {
            compare(frame[r].length, Gs.MATRIX_COLS)
            for (var c = 0; c < frame[r].length; ++c)
                verify(frame[r][c] === 0 || frame[r][c] === 1)
        }
    }

    function test_bar_height_matches_its_level() {
        var levels = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 3, 8]
        var frame = Gs.matrixFrame(2, levels)
        for (var b = 0; b < 12; ++b) {
            var col = Gs.BAR_FIRST_COL + b * 2
            var lit = 0
            for (var r = 0; r < Gs.BAR_BASE_ROW; ++r)
                lit += frame[r][col]
            compare(lit, levels[b], "bar " + b)
        }
        compare(frame[Gs.BAR_BASE_ROW - 8][Gs.BAR_FIRST_COL + 11 * 2], 1)
        compare(frame[Gs.BAR_BASE_ROW - 4][Gs.BAR_FIRST_COL + 10 * 2], 0)
    }

    function test_today_is_raised_in_the_week_strip() {
        for (var d = 0; d < 7; ++d) {
            var frame = Gs.matrixFrame(d, null)
            for (var k = 0; k < 7; ++k) {
                var col = Gs.WEEK_FIRST_COL + k * 2
                compare(frame[Gs.BAR_BASE_ROW + 1][col], 1)
                compare(frame[Gs.BAR_BASE_ROW][col], k === d ? 1 : 0, "day " + d + " pip " + k)
            }
        }
    }

    function test_baseline_ticks_every_third_bar_from_the_newest() {
        var frame = Gs.matrixFrame(1, Gs.barLevels([]))
        for (var b = 0; b < 12; ++b) {
            var col = Gs.BAR_FIRST_COL + b * 2
            compare(frame[Gs.BAR_BASE_ROW + 1][col], (11 - b) % 3 === 0 ? 1 : 0, "bar " + b)
        }
    }

    function test_unknown_history_is_a_dashed_baseline_without_bars() {
        var known = Gs.matrixFrame(1, Gs.barLevels([]))
        var unknown = Gs.matrixFrame(1, null)
        var knownBase = 0
        var unknownBase = 0
        for (var c = Gs.BAR_FIRST_COL; c < Gs.MATRIX_COLS; ++c) {
            knownBase += known[Gs.BAR_BASE_ROW][c]
            unknownBase += unknown[Gs.BAR_BASE_ROW][c]
            for (var r = 0; r < Gs.BAR_BASE_ROW; ++r)
                compare(unknown[r][c], 0, "no bar may light while unknown")
        }
        compare(knownBase, 24)
        compare(unknownBase, 6)
    }

    function test_all_zero_steps_differs_from_unknown() {
        verify(litCount(Gs.matrixFrame(1, Gs.barLevels([]))) !==
               litCount(Gs.matrixFrame(1, null)))
    }

    function test_cut_corners_are_hidden_but_the_middle_is_visible() {
        verify(!Gs.matrixCellVisible(0.0, 0.0, 0))
        verify(!Gs.matrixCellVisible(1.0, 0.0, 0))
        verify(Gs.matrixCellVisible(0.5, 0.5, 0))
        verify(Gs.matrixCellVisible(0.0, 1.0, 0))
    }
}
