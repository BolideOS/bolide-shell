import QtQuick 2.12
import QtTest 1.12
import Nemo.DBus 2.0
import "../src/qml/faces"
import "../src/qml/faces/FaceData.js" as FaceData

// Data and geometry of the watchfaces from 025 on; tst_watchfaces loads the
// faces from 030 themselves. Run with:
//   QT_QPA_PLATFORM=offscreen qmltestrunner \
//       -import tests/mock-qml-powerui -input tests/tst_faces.qml
TestCase {
    name: "Faces"
    when: windowShown
    visible: true

    // What the shell offers a face.
    property var wallClock: ({ time: new Date(now), enabled: true })

    Component { id: faceModel; FaceModel {} }

    readonly property real slot: 1800000
    readonly property real now: Date.UTC(2026, 11, 17, 18, 9, 30)

    function summary(fields) {
        var reply = {
            version: 1, day: "2026-12-17", available: true,
            steps: { available: true, total: 4321, sample_count: 9 },
            heart_rate: { available: true, bpm: 71.6, ts_ms: now - 60000 }
        }
        for (var key in fields)
            reply[key] = fields[key]
        return FaceData.parseSummary(JSON.stringify(reply), "2026-12-17")
    }

    function test_summary() {
        compare(summary({}), { steps: 4321, heartBpm: 72, heartMs: now - 60000 })
        // No rows yet today is a real zero; a gap in recording is not.
        var none = { available: false, total: 0, sample_count: 0 }
        compare(summary({ available: false, steps: none }).steps, 0)
        none.gap_seconds = 600
        compare(summary({ available: false, steps: none }).steps, -1)
        compare(summary({ steps: { available: true, total: null } }).steps, -1)
        compare(summary({ heart_rate: { available: false } }).heartBpm, -1)
        compare(summary({ heart_rate: null }).heartBpm, -1)
    }

    function test_summary_of_another_day_is_refused() {
        var refused = false
        try { summary({ day: "2026-12-16" }) } catch (error) { refused = true }
        verify(refused)
    }

    function test_active_hours_count_the_sum_of_a_bucket() {
        compare(FaceData.activeHours(JSON.stringify([
            { ts: 1, min: 0, max: 90, avg: 25, count: 10 },
            { ts: 2, min: 0, max: 249, avg: 249, count: 1 },
            { ts: 3, min: 0, max: 90, avg: 60.5, count: 20 },
            { ts: 4, min: 0, max: 0, avg: 0, count: 0 }
        ])), 2)
        compare(FaceData.activeHours("[]"), 0)
    }

    // A powerd that only knows the metrics the real one stores.
    function test_history_is_read_from_the_stored_metric_data() {
        return [{ tag: "hr", minutes: 30 }, { tag: "steps", minutes: 60 }]
    }
    function test_history_is_read_from_the_stored_metric(data) {
        var day = Qt.formatDate(new Date(now), "yyyy-MM-dd")
        MockBus.reset()
        MockBus.handle("GetHealthSummary", function() {
            return JSON.stringify({ version: 1, day: day, available: true,
                steps: { available: true, total: 900, sample_count: 3 },
                heart_rate: { available: true, bpm: 70, ts_ms: now - 60000 } })
        })
        MockBus.handle("GetHealthDataAggregated", function(args) {
            return args[0].value !== data.tag ? "[]" : JSON.stringify([
                { ts: args[1].value, min: 60, max: 80, avg: 70, count: 5 }])
        })
        var model = createTemporaryObject(faceModel, this, { history: data.tag })
        verify(model.awake)
        var asked = MockBus.callsTo("GetHealthDataAggregated")
        compare(asked.length, 1)
        compare(asked[0].args[2].value, now)
        compare(asked[0].args[3].value, data.minutes)
        if (data.tag === "hr")
            compare(model.heartSlots[0], { lo: 60, hi: 80 })
        else
            compare(model.activeHours, 1)
    }

    function test_heart_slots_end_with_the_current_half_hour() {
        var from = FaceData.heartFromMs(now)
        compare(from, Date.UTC(2026, 11, 17, 6, 30))
        var slots = FaceData.heartSlots(JSON.stringify([
            { ts: from - slot, min: 40, max: 41, avg: 40, count: 1 },
            { ts: from, min: 52, max: 60, avg: 55, count: 4 },
            { ts: from + slot, min: 0, max: 60, avg: 55, count: 4 },
            { ts: from + 23 * slot, min: 90, max: 131, avg: 100, count: 4 },
            { ts: from + 24 * slot, min: 190, max: 191, avg: 190, count: 1 }
        ]), from)
        compare(slots.length, 24)
        compare(slots[0], { lo: 52, hi: 60 })
        compare(slots[1], null)
        compare(slots[23], { lo: 90, hi: 131 })
        compare(FaceData.heartRange(slots), { lo: 52, hi: 131 })
        compare(FaceData.heartRange([null, null]), null)
        compare(FaceData.heartRange([]), null)
    }

    function test_degrees() {
        compare(FaceData.degrees(273, false), "0\u00b0")
        compare(FaceData.degrees(294, false), "21\u00b0")
        compare(FaceData.degrees(294, true), "70\u00b0")
    }

    function test_sky_is_defined_and_seamless_all_day() {
        for (var minute = 0; minute <= 1440; ++minute) {
            var sky = FaceData.skyAt(minute)
            for (var key in sky)
                verify(/^#[0-9a-f]{6}$/.test(sky[key]), minute + " " + key)
        }
        compare(FaceData.skyAt(0), FaceData.skyAt(1440))
    }

    function test_edge_follows_the_sides_and_the_corner() {
        function at(degrees, w, h, r) {
            return FaceData.edgePoint(degrees * Math.PI / 180, w, h, r)
        }
        fuzzyCompare(at(0, 160, 180, 60).y, -180, 1e-6)
        fuzzyCompare(at(90, 160, 180, 60).x, 160, 1e-6)
        fuzzyCompare(at(270, 160, 180, 60).x, -160, 1e-6)
        // On the corner the distance to its centre is the radius.
        var corner = at(42, 160, 180, 60)
        fuzzyCompare(Math.sqrt(Math.pow(corner.x - 100, 2)
                               + Math.pow(-corner.y - 120, 2)), 60, 1e-6)
        // A full radius makes a circle.
        for (var angle = 0; angle < 360; angle += 15) {
            var point = at(angle, 180, 180, 180)
            fuzzyCompare(Math.sqrt(point.x * point.x + point.y * point.y),
                         180, 1e-6)
        }
    }

    // New and full moons from the almanac; the average month is off by hours.
    function test_moon_phase_data() {
        return [
            { tag: "new", ms: Date.UTC(2024, 0, 11, 11, 57), phase: 0 },
            { tag: "eclipse", ms: Date.UTC(2024, 3, 8, 18, 21), phase: 0 },
            { tag: "full", ms: Date.UTC(2025, 2, 14, 6, 55), phase: 0.5 },
            { tag: "autumn full", ms: Date.UTC(2025, 9, 7, 3, 47), phase: 0.5 },
            { tag: "before 2000", ms: Date.UTC(1999, 7, 11, 11, 8), phase: 0 }
        ]
    }
    function test_moon_phase(data) {
        var phase = FaceData.moonPhase(data.ms)
        verify(phase >= 0 && phase < 1, phase)
        var off = Math.abs(phase - data.phase)
        verify(Math.min(off, 1 - off) < 0.035, phase)
    }

    function test_days_until_christmas_data() {
        return [
            { tag: "eve", date: new Date(2026, 11, 24, 23, 59), days: 1 },
            { tag: "day", date: new Date(2026, 11, 25, 0, 0), days: 0 },
            { tag: "after", date: new Date(2026, 11, 26, 12, 0), days: 364 },
            { tag: "before a leap year", date: new Date(2027, 11, 31), days: 360 },
            { tag: "new year", date: new Date(2026, 0, 1), days: 358 }
        ]
    }
    function test_days_until_christmas(data) {
        compare(FaceData.daysUntilChristmas(data.date), data.days)
    }

    function test_week_number() {
        compare(FaceData.isoWeek(new Date(2025, 11, 29)), 1)
        compare(FaceData.isoWeek(new Date(2027, 0, 3)), 53)
        compare(FaceData.isoWeek(new Date(2025, 2, 14)), 11)
    }

    function test_day_and_month_follow_the_locale_order() {
        var date = new Date(2025, 2, 4)
        compare(FaceData.dayMonth(date, "M/d/yy"), "03-04")
        compare(FaceData.dayMonth(date, "dd.MM.yy"), "04-03")
    }

    function test_segment_words() {
        compare(FaceData.lcdWord("d\u00e9c."), "DEC")
        compare(FaceData.lcdWord("Merry Christmas"), "MERRY CHRISTMAS")
        // Segments have no such letters, so it stays a word to print.
        compare(FaceData.lcdWord("\u0441\u0431"), "\u0421\u0411")
    }
}
