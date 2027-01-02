import QtQuick 2.9
import QtTest 1.1
import "../src/qml/GlanceCatalog.js" as GlanceCatalog
import "../src/qml/GlanceData.js" as GlanceData

// Logic of the glance list: the catalogue helpers Settings -> Glances and the
// list share, and the card model GlanceCard draws. Run with
//   qmltestrunner tests/tst_glances.qml
TestCase {
    name: "Glances"

    readonly property var apps: [
        { id: "app:bolide-calculator.desktop", title: "Calculator",
          icon: "ios-calculator-outline", filePath: "/usr/share/applications/bolide-calculator.desktop" },
        { id: "app:stopwatch.desktop", title: "Stopwatch",
          icon: "ios-stopwatch-outline", filePath: "/usr/share/applications/stopwatch.desktop" }
    ]

    function entryFor(id) {
        return GlanceCatalog.entry(id, apps)
    }

    function model(id, record, patch, ctx) {
        return GlanceData.cardModel(entryFor(id), record || null,
                                    patch || null, ctx || {})
    }

    // ---- catalogue ----

    function test_older_fitness_ids_map_to_the_published_one() {
        compare(GlanceCatalog.publishedId("training_status"), "training-status")
        compare(GlanceCatalog.publishedId("steps"), "steps")
        compare(GlanceCatalog.publishedId(undefined), "")
    }

    function test_default_list_is_the_confirmed_one() {
        compare(GlanceCatalog.listKey, "/desktop/bolide/glances/list")
        compare(JSON.stringify(GlanceCatalog.defaultList), JSON.stringify([
            "start-workout", "steps", "heart-rate", "calories",
            "app:bolide-calculator.desktop", "calendar"]))
        verify(GlanceCatalog.ids.indexOf("recovery-time") >= 0)
        verify(GlanceCatalog.ids.indexOf("workouts") >= 0)
        verify(GlanceCatalog.ids.indexOf("activity") < 0)
        verify(GlanceCatalog.defaultList.indexOf("workouts") < 0)
        verify(GlanceCatalog.defaultList.indexOf("recovery-time") < 0)
    }

    function test_start_workout_glance_opens_the_workout_list() {
        var entry = entryFor("start-workout")
        compare(entry.target, "workouts")
        compare(GlanceData.cardModel(entry, null, null, {}).layout,
                "name-only")
    }

    // Health, Altimeter, Floors Climbed, Body Battery, Pulse Ox and
    // Temperature were removed on request: stored lists that still name them
    // lose them silently.
    function test_removed_glances_are_dropped_from_stored_lists() {
        var removed = ["health", "altitude", "floors-climbed", "body-battery",
                       "pulse-ox", "temperature"]
        for (var i = 0; i < removed.length; i++) {
            compare(GlanceCatalog.entry(removed[i], apps), null)
            verify(GlanceCatalog.ids.indexOf(removed[i]) < 0)
            verify(!GlanceCatalog.isKnown(removed[i], apps))
        }
        var stored = ["steps", "health", "altitude", "calories",
                      "floors-climbed", "pulse-ox", "body-battery",
                      "temperature", "calendar"]
        compare(JSON.stringify(GlanceCatalog.normalizedList(stored, apps)),
                JSON.stringify(["steps", "calories", "calendar"]))
        compare(JSON.stringify(GlanceCatalog.rows(stored, apps)),
                JSON.stringify(["steps", "calories", "calendar", "edit"]))
        compare(GlanceCatalog.withAdded(["steps"], apps, "health"), null)
    }

    function test_every_catalogue_id_resolves_to_a_known_layout() {
        for (var i = 0; i < GlanceCatalog.ids.length; i++) {
            var e = entryFor(GlanceCatalog.ids[i])
            verify(e !== null, GlanceCatalog.ids[i])
            verify(GlanceCatalog.layouts.indexOf(e.layout) >= 0, e.id)
            verify(e.title.length > 0, e.id)
            verify(e.accent.length > 0, e.id)
        }
        compare(entryFor("edit").target, "settings")
        compare(entryFor("edit").layout, "name-only")
    }

    function test_normalising_drops_unknown_duplicate_and_edit_ids() {
        compare(JSON.stringify(GlanceCatalog.normalizedList(
            ["steps", "bogus", "steps", "edit", "calendar", "app:gone.desktop"],
            apps)), JSON.stringify(["steps", "calendar"]))
        compare(JSON.stringify(GlanceCatalog.normalizedList("nonsense", apps)),
                JSON.stringify(GlanceCatalog.defaultList))
        compare(GlanceCatalog.normalizedList([], apps).length, 0)
    }

    function test_unread_launcher_keeps_app_ids_so_saving_cannot_drop_them() {
        var stored = ["steps", "app:stopwatch.desktop"]
        compare(JSON.stringify(GlanceCatalog.normalizedList(stored, null)),
                JSON.stringify(stored))
        compare(JSON.stringify(
            GlanceCatalog.withAdded(stored, null, "calendar")),
            JSON.stringify(["steps", "app:stopwatch.desktop", "calendar"]))
        compare(GlanceCatalog.isKnown("app:", null), false)
        compare(GlanceCatalog.title("app:stopwatch.desktop", null), "stopwatch")
    }

    function test_add_remove_and_move() {
        var stored = ["steps", "heart-rate", "calories"]
        compare(JSON.stringify(GlanceCatalog.withAdded(stored, apps, "weather")),
                JSON.stringify(["steps", "heart-rate", "calories", "weather"]))
        compare(GlanceCatalog.withAdded(stored, apps, "steps"), null)
        compare(GlanceCatalog.withAdded(stored, apps, "bogus"), null)
        compare(GlanceCatalog.withAdded(stored, apps, "edit"), null)
        compare(JSON.stringify(
            GlanceCatalog.withRemoved(stored, apps, "heart-rate")),
            JSON.stringify(["steps", "calories"]))
        compare(GlanceCatalog.withRemoved(stored, apps, "weather"), null)
        compare(JSON.stringify(
            GlanceCatalog.movedList(stored, apps, "steps", 1)),
            JSON.stringify(["heart-rate", "steps", "calories"]))
        compare(GlanceCatalog.movedList(stored, apps, "steps", -1), null)
        compare(GlanceCatalog.movedList(stored, apps, "calories", 1), null)
        compare(JSON.stringify(
            GlanceCatalog.reorderedList(stored, apps, "calories", 0)),
            JSON.stringify(["calories", "steps", "heart-rate"]))
    }

    function test_available_ids_are_everything_not_added() {
        var stored = ["steps", "app:stopwatch.desktop"]
        var available = GlanceCatalog.availableIds(stored, apps)
        verify(available.indexOf("steps") < 0)
        verify(available.indexOf("app:stopwatch.desktop") < 0)
        verify(available.indexOf("workouts") >= 0)
        verify(available.indexOf("recovery-time") >= 0)
        verify(available.indexOf("app:bolide-calculator.desktop") >= 0)
        compare(available.length,
                GlanceCatalog.ids.length - 1 + apps.length - 1)
    }

    function test_rows_always_end_with_the_edit_row() {
        compare(JSON.stringify(GlanceCatalog.rows([], apps)),
                JSON.stringify(["edit"]))
        var rows = GlanceCatalog.rows(["steps"], apps)
        compare(rows[rows.length - 1], "edit")
        compare(rows.length, 2)
    }

    // The shipped launcher entries: file names as the image installs them
    // (meta-bolide lipstick.conf). appId() compares the base name, so a
    // target that is not one of these never launches anything.
    readonly property var shippedLauncher: [
        { filePath: "/usr/share/applications/bolide-fitness.desktop", title: "Fitness", iconId: "ios-fitness" },
        { filePath: "/usr/share/applications/bolide-calendar.desktop", title: "Calendar", iconId: "ios-calendar-outline" },
        { filePath: "/usr/share/applications/bolide-calculator.desktop", title: "Calculator", iconId: "ios-calculator-outline" },
        { filePath: "/usr/share/applications/asteroid-stopwatch.desktop", title: "Stopwatch", iconId: "ios-stopwatch" },
        { filePath: "/usr/share/applications/asteroid-weather.desktop", title: "Weather", iconId: "ios-sunny" },
        { filePath: "/usr/share/applications/asteroid-alarmclock.desktop", title: "Alarm Clock", iconId: "ios-alarm-outline" },
        { filePath: "/usr/share/applications/bolide-music.desktop", title: "Songs", iconId: "ios-musical-notes-outline" }
    ]

    function launcherOf(items) {
        return {
            itemCount: items.length,
            items: items,
            get: function (i) { return this.items[i] }
        }
    }

    function test_installed_apps_skip_glance_apps_and_duplicates() {
        var launcher = launcherOf([
            { filePath: "/a/asteroid-stopwatch.desktop", title: "Stopwatch", iconId: "ios-stopwatch" },
            { filePath: "/a/bolide-calendar.desktop", title: "Calendar", iconId: "ios-calendar" },
            { filePath: "/a/bolide-fitness.desktop", title: "Fitness", iconId: "ios-fitness" },
            { filePath: "/b/asteroid-stopwatch.desktop", title: "Stopwatch", iconId: "ios-stopwatch" },
            { filePath: "/a/asteroid-weather.desktop", title: "Weather", iconId: "ios-sunny" }
        ])
        var found = GlanceCatalog.installedApps(launcher)
        compare(found.length, 1)
        compare(found[0].id, "app:asteroid-stopwatch.desktop")
        compare(GlanceCatalog.installedApps(null).length, 0)
    }

    function test_calendar_and_weather_are_not_offered_twice() {
        var ids = GlanceCatalog.installedApps(launcherOf(shippedLauncher))
            .map(function (app) { return app.id })
        compare(JSON.stringify(ids), JSON.stringify([
            "app:bolide-calculator.desktop", "app:asteroid-stopwatch.desktop"]))
    }

    // The Calendar glance used to point at a base name no desktop file has,
    // so a tap launched nothing.
    function test_glance_targets_resolve_to_shipped_launcher_items() {
        var launcher = launcherOf(shippedLauncher)
        compare(entryFor("calendar").target, "app:bolide-calendar.desktop")
        compare(entryFor("weather").target, "detail")
        compare(entryFor("weather").detail, "weather-detail")
        compare(entryFor("weather").appId, "app:asteroid-weather.desktop")
        compare(GlanceCatalog.launcherItem(launcher, entryFor("calendar").target)
                .title, "Calendar")
        compare(GlanceCatalog.launcherItem(launcher, entryFor("weather").appId)
                .title, "Weather")
        compare(GlanceCatalog.launcherItem(
            launcher, GlanceCatalog.calendarAppId).filePath,
            "/usr/share/applications/bolide-calendar.desktop")
        compare(GlanceCatalog.launcherItem(launcher, "app:calendar.desktop"), null)
        compare(GlanceCatalog.launcherItem(null, "app:bolide-calendar.desktop"), null)
    }

    function test_every_catalogue_app_target_is_a_shipped_launcher_item() {
        var launcher = launcherOf(shippedLauncher)
        var checked = 0
        var all = GlanceCatalog.ids.concat(GlanceCatalog.defaultList)
        for (var i = 0; i < all.length; i++) {
            var e = entryFor(all[i])
            if (!e)
                continue
            var target = GlanceCatalog.isApp(e.target) ? e.target
                : GlanceCatalog.isApp(e.id) ? e.id : ""
            if (!target)
                continue
            checked++
            verify(GlanceCatalog.launcherItem(launcher, target) !== null,
                   all[i] + " -> " + target)
        }
        verify(checked >= 3)
    }

    // ---- card models ----

    function test_steps_fill_towards_the_goal() {
        var card = model("steps", { value: "6500", goal: 10000, available: true })
        compare(card.layout, "progress")
        compare(card.textLeft, "6,500")
        compare(card.textRight, "/ 10,000")
        compare(card.bar.segments.length, 1)
        fuzzyCompare(card.bar.segments[0].to, 0.65, 0.001)
        compare(card.bar.segments[0].thick, true)
        compare(card.noData, false)
    }

    function test_goal_beyond_one_is_capped() {
        var card = model("calories", { value: "3100", goal: 2500, available: true })
        fuzzyCompare(card.bar.segments[0].to, 1, 0.001)
    }

    function test_missing_record_is_a_no_data_card_with_an_empty_track() {
        var card = model("steps", null)
        compare(card.noData, true)
        compare(card.bar.segments.length, 0)
        verify(card.textLeft.length > 0)
        var name = model("weather", null, { state: "loading" })
        compare(name.noData, true)
        var ready = model("weather", null, { state: "ready", id: 800,
                                             minK: 283.15, maxK: 293.15 })
        compare(ready.noData, false)
        verify(ready.textRight.length > 0)
    }

    function test_failed_source_degrades_to_a_name_only_card() {
        var card = model("calendar", null, { state: "failed" })
        compare(card.layout, "name-only")
        compare(card.title, "Calendar")
        compare(card.bar, null)
        compare(card.textLeft, "")
    }

    function test_app_glance_is_name_only() {
        var card = model("app:stopwatch.desktop")
        compare(card.layout, "name-only")
        compare(card.title, "Stopwatch")
        compare(card.icon, "ios-stopwatch-outline")
        compare(card.textLeft, "")
        compare(card.items.length, 0)
    }

    function test_notifications_count_only_todays() {
        var now = new Date(2026, 5, 1, 10, 0, 0).getTime()
        var midnight = new Date(2026, 5, 1, 0, 0, 0).getTime()
        var card = model("notifications", null, {
            state: "ready",
            times: [now - 60000, midnight, midnight - 1, now - 86400000, null]
        }, { now: now })
        compare(card.layout, "counts")
        compare(card.noData, false)
        compare(card.items.length, 0)
        // 1 min ago and exactly midnight count; yesterday does not; a
        // notification without a time counts.
        compare(card.textLeft, "3 today")
        compare(GlanceData.notificationsToday([midnight - 1], now), 0)
        compare(GlanceData.notificationsToday([midnight], now), 1)
    }

    function test_notifications_cap_and_empty_state() {
        var now = new Date(2026, 5, 1, 10, 0, 0).getTime()
        var many = []
        for (var i = 0; i < 250; i++)
            many.push(now - 1000)
        compare(model("notifications", null,
                      { state: "ready", times: many },
                      { now: now }).textLeft, "99+ today")

        var none = model("notifications", null,
                         { state: "ready", times: [now - 90000000] },
                         { now: now })
        compare(none.noData, true)
        compare(none.textLeft, "No notifications today")
        compare(model("notifications", null, { state: "ready", times: [] },
                      { now: now }).textLeft, "No notifications today")
        // The next day's list drops yesterday's notifications.
        compare(model("notifications", null,
                      { state: "ready", times: [now - 1000] },
                      { now: now + 86400000 }).noData, true)
    }

    function test_notifications_tap_opens_the_notification_panel_not_an_app() {
        var entry = entryFor("notifications")
        compare(entry.target, "notifications")
        compare(entry.detail, undefined)
    }

    function test_calendar_timeline_marks_now_and_names_the_next_event() {
        var now = new Date(2026, 5, 1, 10, 0, 0).getTime()
        var start = new Date(2026, 5, 1, 14, 30, 0).getTime()
        var card = model("calendar", null, {
            state: "ready",
            events: [{ start: start, end: start + 3600000, title: "Dentist" }]
        }, { now: now, use12h: false })
        compare(card.layout, "timeline")
        verify(card.bar.marker !== null && card.bar.marker !== undefined)
        verify(card.bar.segments.length >= 1)
        verify(card.textLeft.indexOf("14:30") >= 0)
        verify(card.textLeft.indexOf("Dentist") >= 0)

        var empty = model("calendar", null, { state: "ready", events: [] },
                          { now: now })
        verify(empty.textLeft.length > 0)
        compare(empty.noData, false)
    }

    function test_twelve_hour_clock_is_honoured() {
        var now = new Date(2026, 5, 1, 10, 0, 0).getTime()
        var start = new Date(2026, 5, 1, 14, 30, 0).getTime()
        var card = model("calendar", null, {
            state: "ready",
            events: [{ start: start, end: start + 3600000, title: "Dentist" }]
        }, { now: now, use12h: true })
        verify(card.textLeft.indexOf("2:30") >= 0)
    }

    // ---- VO2 Max row: prediction on the left, value on the right ----

    function vo2Record(extra) {
        var r = { value: "52", unit: "ml/kg/min", metric: 52, available: true,
                  hasBaseline: true, predictionText: "5k 21:22" }
        for (var k in extra)
            r[k] = extra[k]
        return r
    }

    function test_vo2_row_shows_the_prediction_and_the_value() {
        var card = model("vo2max", vo2Record({}))
        compare(card.layout, "scale")
        compare(card.noData, false)
        compare(card.title, "VO2 Max \u00b7 Excellent")
        compare(card.textLeft, "5k 21:22")
        compare(card.textRight, "52")
        compare(card.bar.segments.length, 6)
        verify(card.bar.marker > 0 && card.bar.marker < 1)
    }

    function test_vo2_personal_bands_replace_the_default_ranges() {
        // The same reading sits in a lower band when the ranges move up.
        var bands = []
        var base = GlanceCatalog.vo2maxBands
        for (var i = 0; i < base.length; i++)
            bands.push({ lo: base[i].lo + 10, hi: base[i].hi + 10,
                         label: "Band " + i })
        var card = model("vo2max", vo2Record({ bands: bands }))
        compare(card.title, "VO2 Max \u00b7 Band 2")
        // Wrong count or a reversed range: the catalogue's bands are kept.
        compare(model("vo2max", vo2Record({ bands: bands.slice(1) })).title,
                "VO2 Max \u00b7 Excellent")
        bands[2] = { lo: 40, hi: 30, label: "Bad" }
        compare(model("vo2max", vo2Record({ bands: bands })).title,
                "VO2 Max \u00b7 Excellent")
    }

    function test_vo2_without_a_prediction_falls_back_to_the_grade() {
        var card = model("vo2max", vo2Record({ predictionText: "" }))
        compare(card.textLeft, "Excellent")
        compare(card.textRight, "52")
    }

    function test_vo2_without_workouts_is_a_no_data_card() {
        var none = model("vo2max", null)
        compare(none.noData, true)
        compare(none.title, "VO2 Max")
        var unknown = model("vo2max", { value: "--", metric: -1,
                                        available: false, hasBaseline: false })
        compare(unknown.noData, true)
        compare(unknown.textLeft, "No workouts yet")
        compare(unknown.textRight, "")
        compare(unknown.title, "VO2 Max")
    }

    function test_vo2_opens_its_detail_page() {
        var e = entryFor("vo2max")
        compare(e.target, "detail")
        compare(e.detail, "vo2-detail")
    }

    // ---- alarm ----

    function alarmPatch(times, offset, use12h) {
        var base = new Date(2026, 2, 11, 0, 0, 0, 0)
        return {
            state: "ready", use12h: !!use12h, nextDayOffset: offset || 0,
            alarms: times.map(function(t) {
                return { nextMs: new Date(2026, 2, 11 + (t[2] || 0),
                                          t[0], t[1], 0, 0).getTime() }
            })
        }
    }

    // The old plain Alarm app entry keeps its id, so a stored list that has
    // it still shows the glance, which launches the same app.
    function test_alarm_keeps_the_app_id_and_launches_the_alarm_app() {
        var e = entryFor("app:asteroid-alarmclock.desktop")
        compare(e.layout, "alarm")
        compare(e.source, "alarm")
        compare(e.target, "app:asteroid-alarmclock.desktop")
        compare(e.title, "Alarm")
        verify(GlanceCatalog.ids.indexOf("app:asteroid-alarmclock.desktop") >= 0)
        var stored = ["steps", "app:asteroid-alarmclock.desktop", "calendar"]
        compare(JSON.stringify(GlanceCatalog.normalizedList(stored, apps)),
                JSON.stringify(stored))
        // It is offered once: not again as a plain app of the launcher.
        var found = GlanceCatalog.installedApps(launcherOf(shippedLauncher))
        compare(found.filter(function(app) {
            return app.id === "app:asteroid-alarmclock.desktop"
        }).length, 0)
        var available = GlanceCatalog.availableIds(["steps"], found)
        compare(available.filter(function(id) {
            return id === "app:asteroid-alarmclock.desktop"
        }).length, 1)
    }

    function test_alarm_shows_the_times_that_are_set_soonest_first() {
        var card = model("app:asteroid-alarmclock.desktop", null,
                         alarmPatch([[11, 15], [22, 0]]))
        compare(card.layout, "alarm")
        compare(card.noData, false)
        compare(card.textLeft, "11:15  22:00")
        compare(card.textRight, "Today")
        compare(card.bar, null)
    }

    function test_alarm_names_the_day_of_the_soonest_alarm() {
        compare(model("app:asteroid-alarmclock.desktop", null,
                      alarmPatch([[6, 30, 1]], 1)).textRight, "Tomorrow")
        // Friday 2026-03-13.
        compare(model("app:asteroid-alarmclock.desktop", null,
                      alarmPatch([[6, 30, 2]], 2)).textRight, "Fri")
    }

    function test_alarm_lists_three_times_and_counts_the_rest() {
        var card = model("app:asteroid-alarmclock.desktop", null,
                         alarmPatch([[6, 0], [7, 0], [8, 0], [9, 0], [10, 0]]))
        compare(card.textLeft, "06:00  07:00  08:00  +2")
    }

    function test_alarm_in_the_12_hour_clock_lists_two_to_stay_on_one_line() {
        var card = model("app:asteroid-alarmclock.desktop", null,
                         alarmPatch([[6, 5], [13, 30], [21, 0]], 0, true))
        compare(card.textLeft, "06:05 AM  01:30 PM  +1")
    }

    function test_alarm_without_a_set_alarm_says_so() {
        var none = model("app:asteroid-alarmclock.desktop", null,
                         { state: "ready", alarms: [] })
        compare(none.noData, true)
        compare(none.textLeft, "No alarms")
        compare(none.textRight, "")
        var pending = model("app:asteroid-alarmclock.desktop", null, null)
        compare(pending.noData, true)
        compare(pending.textLeft, "No data")
        var failed = model("app:asteroid-alarmclock.desktop", null,
                           { state: "failed" })
        compare(failed.layout, "name-only")
    }

    function musicPatch(hasTrack, playing, title) {
        return { state: "ready", hasTrack: hasTrack, playing: playing,
                 title: title }
    }

    // The glance keeps the id Songs had as a plain app entry; a tap opens
    // that app.
    function test_songs_glance_keeps_the_app_id_and_is_offered_once() {
        var e = entryFor("app:bolide-music.desktop")
        compare(e.layout, "music")
        compare(e.source, "music")
        compare(e.target, "music")
        compare(e.appId, "app:bolide-music.desktop")
        compare(e.title, "Songs")
        verify(GlanceCatalog.ids.indexOf("app:bolide-music.desktop") >= 0)
        var stored = ["steps", "app:bolide-music.desktop"]
        compare(JSON.stringify(GlanceCatalog.normalizedList(stored, apps)),
                JSON.stringify(stored))
        var found = GlanceCatalog.installedApps(launcherOf(shippedLauncher))
        compare(found.filter(function(app) {
            return app.id === "app:bolide-music.desktop"
        }).length, 0)
        compare(GlanceCatalog.launcherItem(
            launcherOf(shippedLauncher), e.appId).title, "Songs")
    }

    function test_songs_glance_shows_the_song_and_whether_it_plays() {
        var playing = model("app:bolide-music.desktop", null,
                            musicPatch(true, true, "Test Sound"))
        compare(playing.layout, "music")
        compare(playing.noData, false)
        compare(playing.textLeft, "Test Sound")
        compare(playing.textRight, "Playing")
        compare(playing.bar, null)
        var paused = model("app:bolide-music.desktop", null,
                           musicPatch(true, false, "Test Sound"))
        compare(paused.textRight, "Paused")
    }

    function test_songs_glance_without_a_song_says_nothing_is_playing() {
        var none = model("app:bolide-music.desktop", null,
                         musicPatch(false, false, ""))
        compare(none.noData, true)
        compare(none.textLeft, "Nothing playing")
        compare(none.textRight, "")
        var pending = model("app:bolide-music.desktop", null, null)
        compare(pending.noData, true)
        compare(pending.textLeft, "Nothing playing")
        var failed = model("app:bolide-music.desktop", null,
                           { state: "failed" })
        compare(failed.layout, "name-only")
    }

    function test_heart_rate_shows_the_last_reading_with_its_history() {
        var line = [0, 58, 62, 71, 96, 0, 64, 61]
        var m = model("heart-rate", { value: "62", unit: "bpm",
                                      available: true, sparkline: line,
                                      sparkMin: 50, sparkMax: 130 })
        compare(m.layout, "spark")
        compare(m.noData, false)
        compare(m.textLeft, "62 bpm")
        compare(m.textRight, "")
        compare(m.bar, null)
        compare(m.spark.values.length, 8)
        compare(m.spark.values[0], 0)
        compare(m.spark.values[4], 96)
        compare(m.spark.min, 50)
        compare(m.spark.max, 130)
        // The caller's range never clips a reading outside it.
        var wide = model("heart-rate", { value: "62", unit: "bpm",
                                         sparkline: [40, 190],
                                         sparkMin: 50, sparkMax: 130 })
        compare(wide.spark.min, 40)
        compare(wide.spark.max, 190)
        // Without a range the slots' own extremes are used.
        var own = model("heart-rate", { value: "62", unit: "bpm",
                                        sparkline: [60, 0, 90] })
        compare(own.spark.min, 60)
        compare(own.spark.max, 90)
    }

    function test_heart_rate_without_history_or_data_draws_no_graph() {
        var plain = model("heart-rate", { value: "62", unit: "bpm" })
        compare(plain.textLeft, "62 bpm")
        compare(plain.spark, null)
        var gaps = model("heart-rate", { value: "62", unit: "bpm",
                                         sparkline: [0, 0, 0] })
        compare(gaps.spark, null)
        var none = model("heart-rate", null)
        compare(none.noData, true)
        compare(none.textLeft, "No data")
        compare(none.spark, null)
        var gone = model("heart-rate", { value: "--", available: false,
                                         sparkline: [60, 70] })
        compare(gone.noData, true)
        compare(gone.spark, null)
        var longLine = []
        for (var i = 0; i < 200; i++)
            longLine.push(60 + i % 5)
        compare(model("heart-rate", { value: "62", sparkline: longLine })
                    .spark.values.length, GlanceData.maxSparkSlots)
    }

    function test_sleep_shows_the_time_asleep_first_then_the_score() {
        var bars = [{ stage: "deep", width: 60 }, { stage: "light", width: 200 },
                    { stage: "rem", width: 90 }, { stage: "awake", width: 20 }]
        var m = model("sleep", { available: true, score: 90,
                                 durationMinutes: 404, barSegments: bars })
        compare(m.noData, false)
        compare(m.textLeft, "6h 44m")
        compare(m.textRight, "90")
        compare(m.bar.segments.length, 4)
        compare(m.bar.segments[0].color, "stage:deep")
        // No score yet: the time stays, the right side stays empty.
        var plain = model("sleep", { available: true, durationMinutes: 45 })
        compare(plain.textLeft, "45m")
        compare(plain.textRight, "")
        var none = model("sleep", null)
        compare(none.noData, true)
        compare(none.textLeft, "No data")
        compare(model("sleep", { available: false, score: 80,
                                 durationMinutes: 400 }).noData, true)
        // A night that did not end today shows its date, not its score.
        var wake = new Date(2026, 4, 15, 6, 20).getTime()
        var night = { available: true, score: 90, durationMinutes: 404,
                      detail: { night: { endMs: wake } } }
        compare(model("sleep", night, null,
                      { now: wake + 3600000 }).textRight, "90")
        compare(model("sleep", night, null,
                      { now: wake + 86400000 }).textRight, "15 May")
    }

    function test_sleep_opens_its_detail_page() {
        var entry = entryFor("sleep")
        compare(entry.target, "detail")
        compare(entry.detail, "sleep-detail")
    }

    function test_every_layout_builds_with_and_without_data() {
        var seen = {}
        for (var i = 0; i < GlanceCatalog.ids.length; i++) {
            var id = GlanceCatalog.ids[i]
            var empty = model(id, null, null)
            var filled = model(id, { value: "42", goal: 100, progress: 0.42,
                                     label: "Good", available: true })
            verify(GlanceCatalog.layouts.indexOf(empty.layout) >= 0, id)
            verify(GlanceCatalog.layouts.indexOf(filled.layout) >= 0, id)
            seen[filled.layout] = true
            verify(filled.title.length > 0, id)
        }
        verify(seen["progress"] && seen["scale"] && seen["status"]
               && seen["counts"] && seen["timeline"] && seen["value-pair"]
               && seen["sleep-stages"] && seen["spark"])
    }
}
