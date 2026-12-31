import QtQuick 2.9
import QtTest 1.1
import Nemo.DBus 2.0
import "../src/qml/details/DetailsLastActivity.js" as LastActivity
import "../src/qml/details/DetailsActivity.js" as Activity
import "../src/qml/details/DetailTrack.js" as Track
import "../src/qml/details/DetailModel.js" as Model
import "../src/qml/GlanceData.js" as GlanceData
import "../src/qml/GlanceCatalog.js" as Catalog

// The Last Activity glance row and detail (GLANCE_DETAILS.md): the last
// workout's day, distance, time, pace and the week's distance for the same
// kind of activity, the taps that open one activity or start a new one, and
// that activity's pages. Run with
//   QML2_IMPORT_PATH=tests/mock-qml-powerui qmltestrunner \
//       -input tests/tst_details_lastactivity.qml
TestCase {
    name: "DetailsLastActivity"
    // Shown, so that taps and swipes reach the detail pages.
    visible: true
    width: 320
    height: 360
    when: windowShown

    // Friday 15 May 2026, 10:30 local.
    readonly property real now: new Date(2026, 4, 15, 10, 30).getTime()
    readonly property real thursday: new Date(2026, 4, 14, 7, 5).getTime()

    // What a detail page reaches for in the shell.
    QtObject {
        id: glanceRegistry
        property var records: []
        signal glancesChanged()
        function allGlances() { return records }
    }

    QtObject {
        id: fitnessHost
        property bool ready: true
        property int workoutsRequests: 0
        function requestWorkoutsPage() { workoutsRequests++ }
    }

    // Stands in for the settings layer stack: one page on top of another.
    Item {
        id: stack
        anchors.fill: parent
        property var layers: []

        function push(component, properties) {
            var p = {}
            for (var key in properties)
                p[key] = properties[key]
            p.width = width
            p.height = height
            p.pop = function() { stack.pop() }
            var page = component.createObject(stack, p)
            for (var i = 0; i < layers.length; i++)
                layers[i].visible = false
            layers = layers.concat([page])
        }
        function pop() {
            var next = layers.slice()
            next.pop().destroy()
            layers = next
            if (next.length)
                next[next.length - 1].visible = true
        }
    }

    function cleanup() {
        while (stack.layers.length)
            stack.pop()
        MockBus.reset()
        Activity.cache.splice(0, Activity.cache.length)
        fitnessHost.workoutsRequests = 0
    }

    function detail(extra, workout) {
        var d = {
            v: 1, available: true,
            workout: {
                startMs: thursday, type: "run", name: "Morning run",
                durationSec: 4217, distanceM: 15010, paceSecPerKm: 281,
                avgHr: 152, maxHr: 171, calories: 930, ascentM: 120
            },
            weekly: { distanceM: 31000, count: 3 }
        }
        for (var k in workout)
            d.workout[k] = workout[k]
        for (var j in extra)
            d[j] = extra[j]
        return d
    }

    function ctx(d, extra) {
        var c = { nowMs: now, use12h: false, miles: false, detail: d }
        for (var k in extra)
            c[k] = extra[k]
        return c
    }

    function test_pages_validate() {
        var pages = LastActivity.build(ctx(detail()))
        compare(pages.map(function(p) { return p.id }),
                ["activity", "start", "details"])
        compare(Model.validatePages(pages).length, 0)
    }

    function test_start_page_is_a_big_button_one_swipe_away() {
        var p = LastActivity.build(ctx(detail()))[1]
        compare(p.body.kind, "button")
        compare(p.body.text, "Start workout")
        compare(p.body.action, "start")
    }

    function test_summary_page_reads_like_the_reference() {
        var p = LastActivity.build(ctx(detail()))[0]
        compare(p.header.value, "15.01")
        compare(p.header.unit, "km")
        compare(p.header.label, "Yesterday")
        compare(p.header.sub, "Morning run \u00b7 07:05")
        var items = p.body.items
        compare(items[0].label, "Time")
        compare(items[0].value, "1:10:17")
        compare(items[1].label, "Pace")
        compare(items[1].value, "4:41 /km")
        compare(items[2].label, "Weekly")
        compare(items[2].value, "31.00 km")
        compare(items[2].sub, "3 activities this week")
        // A record without its workout session cannot be opened.
        verify(!p.action)
        var tappable = LastActivity.build(ctx(detail({}, {
            sessionId: "s1" })))[0]
        compare(tappable.action, "open:s1")
        compare(tappable.footer, "Tap for details")
    }

    function test_history_pages_follow_the_summary() {
        var history = []
        for (var i = 0; i < 6; i++)
            history.push({ startMs: now - i * 86400000 - 3600000,
                           type: "yoga", name: "", durationSec: 600 + i,
                           distanceM: 0, avgHr: i === 0 ? 98 : 0 })
        history[1].type = "run"
        history[1].distanceM = 5200
        history[1].sessionId = "s1"
        var pages = LastActivity.build(ctx(detail({ history: history })))
        compare(pages.map(function(p) { return p.id }),
                ["activity", "start", "history", "history1", "details"])
        compare(Model.validatePages(pages).length, 0)
        compare(pages[2].body.items.length, 3)
        compare(pages[3].body.items.length, 3)
        compare(pages[2].body.items[0].label, "Yoga")
        compare(pages[2].body.items[0].sub, "Today 09:30 \u00b7 98 bpm")
        compare(pages[2].body.items[0].value, "10:00")
        compare(pages[2].body.items[1].sub, "Yesterday 09:30")
        compare(pages[2].body.items[2].sub, "Wed 09:30")
        compare(pages[3].body.items[0].label, "Yoga")
        verify(!pages[2].body.items[0].action)
        compare(pages[2].body.items[1].action, "open:s1")
    }

    function test_weekday_and_twelve_hour_clock() {
        var older = LastActivity.build(ctx(
            detail({}, { startMs: new Date(2026, 4, 11, 17, 40).getTime() }),
            { use12h: true }))[0]
        compare(older.header.label, "Monday")
        compare(older.header.sub, "Morning run \u00b7 05:40 PM")
    }

    function test_miles_convert_distance_pace_weekly_and_ascent() {
        var pages = LastActivity.build(ctx(detail(), { miles: true }))
        compare(pages[0].header.value, "9.33")
        compare(pages[0].header.unit, "mi")
        compare(pages[0].body.items[1].value, "7:32 /mi")
        compare(pages[0].body.items[2].value, "19.26 mi")
        compare(pages[2].body.items[3].value, "+394 ft")
    }

    function test_details_page_lists_only_what_was_recorded() {
        var p = LastActivity.build(ctx(detail()))[2]
        compare(p.body.items.length, 4)
        compare(p.body.items[0].value, "152 bpm")
        compare(p.body.items[1].value, "171 bpm")
        compare(p.body.items[2].value, "930 kcal")
        compare(p.body.items[3].value, "+120 m")
        var some = LastActivity.build(ctx(detail({}, {
            maxHr: 0, calories: 0, ascentM: 0 })))[2]
        compare(some.body.items.length, 1)
        compare(some.body.items[0].value, "152 bpm")
        // Nothing recorded: no details page at all.
        var none = LastActivity.build(ctx(detail({}, {
            avgHr: 0, maxHr: 0, calories: 0, ascentM: 0 })))
        compare(none.length, 2)
    }

    function test_activity_without_distance_leads_with_its_time() {
        var p = LastActivity.build(ctx(detail({}, {
            type: "strength", name: "Gym", distanceM: 0,
            paceSecPerKm: 0, durationSec: 2700 })))[0]
        compare(p.header.value, "45:00")
        compare(p.header.unit, "")
        compare(p.body.items.length, 1)
        compare(p.body.items[0].label, "Weekly")
        var one = LastActivity.build(ctx(detail({
            weekly: { distanceM: 0, count: 1 } }, { distanceM: 0 })))[0]
        compare(one.body.items[one.body.items.length - 1].sub,
                "1 activity this week")
    }

    function test_no_activity_says_so() {
        var none = LastActivity.build(ctx({ v: 1, available: false,
                                            reason: "no-data" }))
        compare(none.map(function(p) { return p.id }), ["activity", "start"])
        compare(none[0].body.text, "No activity yet")
        compare(LastActivity.build(ctx(null))[0].body.text, "No activity yet")
        compare(LastActivity.build(ctx(detail({ v: 2 })))[0].body.text,
                "No activity yet")
        compare(LastActivity.build(ctx(detail({}, { startMs: 0 })))[0]
                .body.text, "No activity yet")
    }

    function test_catalogue_entry_opens_the_detail_and_draws_two_values() {
        var e = Catalog.entry("workouts", [])
        compare(e.title, "Last Activity")
        compare(e.layout, "value-pair")
        compare(e.target, "detail")
        compare(e.detail, "last-activity-detail")
        compare(e.fitnessId, "recent-activity")
        var m = GlanceData.cardModel(
            e, { id: "recent-activity", available: true,
                 value: "15.01 km", valueLeft: "15.01 km",
                 valueRight: "1:10:17" }, null, {})
        verify(!m.noData)
        compare(m.textLeft, "15.01 km")
        compare(m.textRight, "1:10:17")
        var empty = GlanceData.cardModel(e, null, null, {})
        verify(empty.noData)
        compare(empty.textLeft, "No workouts yet")
    }

    // ---- One activity ---------------------------------------------------

    function summary(id, extra) {
        var hr = []
        var elevation = []
        for (var i = 0; i < 60; i++) {
            hr.push(i === 20 ? null : 120 + (i % 17) * 3)
            elevation.push(200 + 40 * Math.sin(i / 9))
        }
        var s = {
            v: 1, found: true, session_id: id, type: "run",
            name: "Morning run", start_ms: thursday,
            end_ms: thursday + 4217000, elapsed_s: 4217, moving_s: 4100,
            distance_m: 15010, steps: 12500, cadence_spm: 172, avg_hr: 152,
            max_hr: 171, min_hr: 98, hr_zone_s: [120, 300, 900, 2000, 600],
            effort: { load: 230, label: "Very hard" }, avg_speed_mps: 3.66,
            max_speed_mps: 4.8, avg_pace_s_per_km: 273, ascent_m: 120,
            descent_m: 118, hr: hr, elevation: elevation,
            track: [[47.6000, -122.3300], [47.6100, -122.3300],
                    [47.6100, -122.3100], [47.6010, -122.3120]]
        }
        for (var k in extra) {
            if (extra[k] === undefined)
                delete s[k]
            else
                s[k] = extra[k]
        }
        return JSON.stringify(s)
    }

    function activityPages(extra, c) {
        var record = { sessionId: "s1", startMs: thursday, type: "run",
                       name: "Morning run", durationSec: 4217,
                       distanceM: 15010 }
        if (extra && extra.distance_m === undefined && "distance_m" in extra)
            record.distanceM = 0
        var x = { nowMs: now, miles: false, use12h: false, loading: false,
                  record: record,
                  summary: Activity.parseSummary(summary("s1", extra), "s1") }
        for (var k in c)
            x[k] = c[k]
        return Activity.build(x)
    }

    function ids(pages) {
        return pages.map(function(p) { return p.id })
    }

    function test_activity_pages() {
        var pages = activityPages({})
        compare(ids(pages),
                ["overview", "heart", "effort", "pace", "climb", "map"])
        compare(Model.validatePages(pages).length, 0)
        compare(pages[0].header.value, "1:10:17")
        compare(pages[0].body.items.map(function(r) { return r.value }),
                ["15.01 km", "12500", "152 bpm"])
        compare(pages[1].body.kind, "trend")
        compare(pages[1].header.label, "Average \u00b7 max 171")
        compare(pages[2].header.value, "Very hard")
        compare(pages[2].body.items.length, 5)
        compare(pages[2].body.items[3].text, "33")
        compare(pages[3].header.value, "4:33")
        compare(pages[3].body.items[0].value, "1:08:20")
        compare(pages[3].body.items[2].value, "13.2 km/h")
        compare(pages[3].body.items[3].value, "17.3 km/h")
        compare(pages[4].header.value, "120")
        compare(pages[4].header.label, "Up \u00b7 down 118 m")
        compare(pages[5].body.kind, "track")

        var miles = activityPages({}, { miles: true })
        compare(miles[0].body.items[0].value, "9.33 mi")
        compare(miles[3].header.unit, "/mi")
        compare(miles[3].body.items[3].value, "10.7 mph")
        compare(miles[4].header.unit, "ft")
    }

    function test_pages_without_data_are_left_out() {
        var indoor = activityPages({ type: "strength", distance_m: undefined,
                                     track: undefined, elevation: undefined,
                                     ascent_m: undefined,
                                     descent_m: undefined,
                                     max_speed_mps: undefined })
        compare(ids(indoor), ["overview", "heart", "effort"])
        var noHr = activityPages({ avg_hr: undefined, max_hr: undefined,
                                   min_hr: undefined, hr: undefined,
                                   hr_zone_s: [0, 0, 0, 0, 0],
                                   effort: undefined, track: [[47, 8]],
                                   elevation: [null, 3], ascent_m: undefined,
                                   descent_m: undefined })
        compare(ids(noHr), ["overview", "pace"])
        // A short flat walk: no chart for a few metres of barometer noise.
        var flat = activityPages({ elevation: [10, 11, 12, 10],
                                   ascent_m: undefined,
                                   descent_m: undefined })
        verify(ids(flat).indexOf("climb") < 0)
    }

    function test_loading_shows_the_overview_alone() {
        var pages = activityPages({}, { loading: true, summary: null })
        compare(ids(pages), ["overview"])
        compare(pages[0].header.value, "1:10:17")
        compare(pages[0].footer, "Loading details")
        compare(Model.validatePages(pages).length, 0)
        var bad = Activity.parseSummary("not json", "s1")
        compare(bad, null)
        compare(Activity.parseSummary(summary("s2", {}), "s1"), null)
        compare(Activity.parseSummary(
                    '{"v":1,"found":false,"session_id":"s1"}', "s1"), null)
    }

    function controller() {
        var component = Qt.createComponent("../src/qml/details/ActivityDetail.qml")
        compare(component.status, Component.Ready, component.errorString())
        return createTemporaryObject(component, stack)
    }

    function test_late_reply_is_ignored() {
        MockBus.hold("GetWorkoutSummary")
        var c = controller()
        c.record = { sessionId: "s1", startMs: thursday, durationSec: 600 }
        verify(c.loading)
        c.record = { sessionId: "s2", startMs: thursday, durationSec: 900 }
        compare(MockBus.held.length, 2)
        compare(MockBus.held[1].args[0].value, "s2")
        MockBus.held[0].success(summary("s1", {}))
        compare(c.summary, null)
        verify(c.loading)
        MockBus.held[1].success(summary("s2", {}))
        compare(c.summary.session_id, "s2")
        verify(!c.loading)
        verify(c.pages.length > 1)
    }

    function test_failure_shows_what_is_known_and_stops_loading() {
        MockBus.fail("GetWorkoutSummary", "org.freedesktop.DBus.Error.NoReply")
        var c = controller()
        c.record = { sessionId: "s1", startMs: thursday, type: "walk",
                     name: "", durationSec: 600, avgHr: 101 }
        verify(!c.loading)
        compare(ids(c.pages), ["overview"])
        compare(c.pages[0].header.label, "Walk")
        compare(c.pages[0].body.items[0].value, "101 bpm")
        compare(c.pages[0].footer, "")
    }

    function test_cache_keeps_the_last_three_activities() {
        MockBus.handle("GetWorkoutSummary", function(args) {
            return summary(args[0].value, {})
        })
        var c = controller()
        var order = ["a", "b", "c", "d", "d", "b", "a"]
        for (var i = 0; i < order.length; i++)
            c.record = { sessionId: order[i], startMs: thursday }
        // "d" and "b" were still cached, "a" had been dropped.
        compare(MockBus.callsTo("GetWorkoutSummary").map(function(call) {
            return call.args[0].value
        }), ["a", "b", "c", "d", "a"])
    }

    // ---- Taps -------------------------------------------------------------

    function history() {
        return [
            { sessionId: "s1", startMs: thursday, type: "run",
              name: "Morning run", durationSec: 4217, distanceM: 15010,
              avgHr: 152 },
            { sessionId: "s2", startMs: thursday - 86400000, type: "strength",
              name: "Gym", durationSec: 2700, distanceM: 0, avgHr: 121 },
            { startMs: thursday - 2 * 86400000, type: "walk", name: "",
              durationSec: 1800, distanceM: 2000, avgHr: 0 }
        ]
    }

    function openDetail() {
        glanceRegistry.records = [{
            id: "recent-activity", available: true,
            detail: detail({ history: history() }, { sessionId: "s1" }) }]
        var component = Qt.createComponent(
            "../src/qml/settings/GlanceDetailPage.qml")
        compare(component.status, Component.Ready, component.errorString())
        stack.push(component, { detailKey: "last-activity" })
        var pager = findChild(stack.layers[0], "detailPager")
        tryCompare(pager, "positioned", true)
        compare(pager.count, 4)
        return pager
    }

    function showPage(pager, index) {
        pager.goTo(index)
        tryCompare(pager, "currentIndex", index)
        var view = findChild(pager, "detailPagerView")
        tryVerify(function() { return !!view.currentItem })
        waitForRendering(view.currentItem)
        return view.currentItem
    }

    function findAll(item, name, out) {
        out = out || []
        for (var i = 0; i < item.children.length; i++) {
            if (item.children[i].objectName === name)
                out.push(item.children[i])
            findAll(item.children[i], name, out)
        }
        return out
    }

    function test_tap_on_a_row_opens_it_and_back_returns_to_the_row() {
        MockBus.handle("GetWorkoutSummary", function(args) {
            return summary(args[0].value, args[0].value === "s2"
                           ? { type: "strength", name: "Gym" } : {})
        })
        var pager = openDetail()
        var page = showPage(pager, 2)
        var rows = findAll(page, "detailRowAction")
        compare(rows.length, 3)
        verify(rows[1].enabled)
        verify(!rows[2].enabled)
        compare(rows[1].width, 320)
        verify(rows[1].height >= 60, "row height " + rows[1].height)
        mouseClick(rows[1])
        compare(stack.layers.length, 2)
        var top = stack.layers[1]
        compare(top.detailKey, "activity")
        compare(top.record.sessionId, "s2")
        compare(MockBus.callsTo("GetWorkoutSummary")[0].args[0].value, "s2")
        var inner = findChild(top, "detailPager")
        tryCompare(inner, "positioned", true)
        compare(inner.currentIndex, 0)
        for (var i = 0; i < inner.count; i++)
            showPage(inner, i)
        // The back swipe pops the stacked page; the list is where it was.
        stack.pop()
        compare(stack.layers.length, 1)
        verify(stack.layers[0].visible)
        compare(pager.currentIndex, 2)
    }

    function test_latest_activity_and_start_button() {
        MockBus.handle("GetWorkoutSummary", function(args) {
            return summary(args[0].value, {})
        })
        var pager = openDetail()
        var page = showPage(pager, 0)
        mouseClick(page, page.width / 2, page.height / 2)
        compare(stack.layers.length, 2)
        compare(stack.layers[1].record.sessionId, "s1")
        var inner = findChild(stack.layers[1], "detailPager")
        tryCompare(inner, "positioned", true)
        compare(inner.count, 6)
        for (var i = 0; i < inner.count; i++)
            showPage(inner, i)
        var canvas = findChild(inner, "detailTrackCanvas")
        verify(!!canvas && canvas.width > 200 && canvas.height > 150)
        stack.pop()
        page = showPage(pager, 1)
        var button = findChild(page, "detailButtonArea")
        verify(button.width >= 240 && button.height >= 90,
               button.width + "x" + button.height)
        mouseClick(button)
        compare(fitnessHost.workoutsRequests, 1)
        compare(stack.layers.length, 1)
    }

    function test_swipe_over_a_row_scrolls_and_opens_nothing() {
        var pager = openDetail()
        var page = showPage(pager, 2)
        var row = findAll(page, "detailRowAction")[0]
        mouseDrag(row, row.width / 2, row.height / 2, 0, -200, Qt.LeftButton,
                  Qt.NoModifier, 10)
        tryCompare(pager, "currentIndex", 3)
        compare(stack.layers.length, 1)
    }

    function test_sideways_swipe_is_not_a_tap() {
        var pager = openDetail()
        var page = showPage(pager, 0)
        mouseDrag(page, 260, 170, -200, 0, Qt.LeftButton, Qt.NoModifier, 10)
        compare(stack.layers.length, 1)
        page = showPage(pager, 1)
        mouseDrag(findChild(page, "detailButtonArea"), 220, 40, -180, 0,
                  Qt.LeftButton, Qt.NoModifier, 10)
        compare(fitnessHost.workoutsRequests, 0)
        page = showPage(pager, 2)
        mouseDrag(findAll(page, "detailRowAction")[0], 260, 30, -200, 0,
                  Qt.LeftButton, Qt.NoModifier, 10)
        compare(stack.layers.length, 1)
        // A finger that wobbles is still a tap.
        var other = findAll(page, "detailRowAction")[1]
        mousePress(other, 160, 30)
        mouseMove(other, 175, 35)
        mouseRelease(other, 175, 35)
        compare(stack.layers.length, 2)
    }

    // ---- Map geometry ---------------------------------------------------

    function test_track_projection_is_north_up_and_keeps_aspect() {
        var p = Track.project([[0, 0], [0, 0.01], [0.01, 0.01]], 200, 200, 10)
        compare(Math.round(p.xy[0][0]), 10)
        compare(Math.round(p.xy[0][1]), 190)
        compare(Math.round(p.xy[1][0]), 190)
        compare(Math.round(p.xy[2][1]), 10)
        fuzzyCompare(p.metresPerPx, 0.01 * 111195 / 180, 0.01)
        // At 60 degrees a degree of longitude is half a degree of latitude.
        var q = Track.project([[60, 10], [60.01, 10.01]], 200, 200, 10)
        fuzzyCompare(q.xy[1][0] - q.xy[0][0], 90, 0.1)
        fuzzyCompare(q.xy[0][1] - q.xy[1][1], 180, 0.1)
    }

    function test_track_geometry_edge_cases() {
        var across = Track.project([[0, 179.999], [0, -179.999]], 200, 200, 10)
        verify(across.metresPerPx < 2, across.metresPerPx)
        verify(!Track.moved([[47, 8]]))
        verify(!Track.moved([[47, 8], [47.00001, 8]]))
        verify(Track.moved([[47, 8], [47.001, 8]]))
        // Noise is not zoomed to fill the screen.
        var still = Track.project([[47, 8], [47.00002, 8]], 200, 200, 10)
        fuzzyCompare(still.metresPerPx, 100 / 180, 0.001)
        compare(Track.project([], 200, 200, 10).xy.length, 0)
        compare(Track.project([[91, 0], [NaN, 0]], 200, 200, 10).xy.length, 0)
    }

    function test_scale_bar_reads_round_numbers() {
        compare(Track.scaleBar(6, 100, false).text, "500 m")
        compare(Track.scaleBar(30, 100, false).text, "2 km")
        compare(Track.scaleBar(6, 100, true).text, "0.2 mi")
        compare(Track.scaleBar(1, 100, true).text, "200 ft")
        compare(Track.scaleBar(6, 100, false).px, 500 / 6)
        compare(Track.scaleBar(0, 100, false), null)
    }
}
