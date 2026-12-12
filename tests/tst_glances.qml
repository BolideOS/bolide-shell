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
            "steps", "heart-rate", "calories",
            "app:bolide-calculator.desktop", "calendar"]))
        verify(GlanceCatalog.ids.indexOf("floors-climbed") >= 0)
        verify(GlanceCatalog.ids.indexOf("workouts") >= 0)
        verify(GlanceCatalog.ids.indexOf("activity") < 0)
        verify(GlanceCatalog.defaultList.indexOf("workouts") < 0)
        verify(GlanceCatalog.defaultList.indexOf("floors-climbed") < 0)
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
        verify(available.indexOf("floors-climbed") >= 0)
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
        { filePath: "/usr/share/applications/asteroid-weather.desktop", title: "Weather", iconId: "ios-sunny" }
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
        compare(entryFor("weather").target, "app:asteroid-weather.desktop")
        compare(GlanceCatalog.launcherItem(launcher, entryFor("calendar").target)
                .title, "Calendar")
        compare(GlanceCatalog.launcherItem(launcher, entryFor("weather").target)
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

    function test_notifications_show_the_top_three_sources_with_capped_counts() {
        var card = model("notifications", null, {
            state: "ready",
            counts: [
                { app: "Mail", icon: "ios-mail", count: 4 },
                { app: "Chat", icon: "ios-chatbubbles", count: 250 },
                { app: "Calls", icon: "ios-call", count: 2 },
                { app: "Other", icon: "ios-apps", count: 1 }
            ]
        })
        compare(card.layout, "counts")
        compare(card.items.length, 3)
        compare(card.items[0].text, "99+")
        compare(card.items[1].text, "4")
        compare(card.items[2].text, "2")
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
               && seen["sleep-stages"])
    }
}
