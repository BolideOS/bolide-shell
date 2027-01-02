/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * Single source of truth for the glances: which exist, how each one is
 * drawn, the default list and the rules for editing the one persisted list
 *
 *   /desktop/bolide/glances/list   array of ids, in display order
 *
 * A glance is shown if and only if it is in that list; nothing is mandatory
 * or pinned. The legacy `order` and `hidden` keys are ignored and left in
 * place. The Edit row is not stored: the list always ends with it.
 *
 * The glance list (applauncher/006-glances.qml) and Settings -> Glances both
 * call these helpers, so the list and the menu cannot disagree. Every
 * per-glance choice (layout, scale bands, texts) is data in this file or in
 * GlanceStyle.qml, never layout code. Pure functions only: no timers, no
 * I/O, nothing runs unless a page calls in.
 *
 * BSD License — see project root for full text.
 */

.pragma library

var listKey = "/desktop/bolide/glances/list"
var editId = "edit"
var appPrefix = "app:"
var calculatorId = "app:bolide-calculator.desktop"
var calendarAppId = "app:bolide-calendar.desktop"
var weatherAppId = "app:asteroid-weather.desktop"
// The alarm glance keeps the id the Alarm app had as a plain app entry, so a
// stored list that has it keeps it.
var alarmAppId = "app:asteroid-alarmclock.desktop"
// The Songs player's glance is filed under the id of its app for the same
// reason.
var musicAppId = "app:bolide-music.desktop"

// Shown when the list has never been edited.
var defaultList = [
    "start-workout",
    "steps",
    "heart-rate",
    "calories",
    calculatorId,
    "calendar"
]

// The card layouts of GLANCES_SPEC.md section 4.
var layouts = [
    "progress", "quality", "scale", "spark", "sleep-stages", "status",
    "value-pair",
    "dual-icon", "counts", "timeline", "sun", "alarm", "music", "name-only"
]

// Desktop files that have their own glance (or are Fitness) and so are not
// offered as a second, name-only entry. These are the installed file names:
// appId() compares the base name of the launcher item's file, so a shorter
// name matches nothing.
var excludedApps = [
    "bolide-fitness.desktop",
    "bolide-calendar.desktop",
    "asteroid-weather.desktop",
    "asteroid-alarmclock.desktop",
    "bolide-music.desktop"
]

// Scale bands. `w` is the share of the bar, `lo`/`hi` the value range the
// band covers; the notch moves linearly inside the band it is in.
//
// Training Effect, 0-5 (Firstbeat's published scale and band names). Both the
// aerobic and the anaerobic score are read against it; the last band is the
// "5.0" a very hard workout reaches.
var trainingEffectBands = [
    { "w": 1, "lo": 0, "hi": 1, "color": "grey", "label": "No benefit" },
    { "w": 1, "lo": 1, "hi": 2, "color": "blue", "label": "Minor" },
    { "w": 1, "lo": 2, "hi": 3, "color": "green", "label": "Maintaining" },
    { "w": 1, "lo": 3, "hi": 4, "color": "yellow", "label": "Improving" },
    { "w": 1, "lo": 4, "hi": 5, "color": "orange",
      "label": "Highly improving" },
    { "w": 1, "lo": 5, "hi": 5.5, "color": "red", "label": "Overreaching" }
]
var readinessBands = [
    { "w": 1, "lo": 0, "hi": 25, "color": "red", "label": "Poor" },
    { "w": 1, "lo": 25, "hi": 50, "color": "orange", "label": "Low" },
    { "w": 1, "lo": 50, "hi": 75, "color": "yellow", "label": "Moderate" },
    { "w": 1, "lo": 75, "hi": 90, "color": "green", "label": "High" },
    { "w": 1, "lo": 90, "hi": 100, "color": "blue", "label": "Prime" }
]
var stressBands = [
    { "w": 1, "lo": 0, "hi": 25, "color": "blue", "label": "Rest" },
    { "w": 1, "lo": 25, "hi": 50, "color": "yellow", "label": "Low" },
    { "w": 1, "lo": 50, "hi": 75, "color": "orange", "label": "Medium" },
    { "w": 1, "lo": 75, "hi": 100, "color": "red", "label": "High" }
]
// VO2 max, six fitness bands. The ranges are the person's own (age and
// sex), published by Fitness in the record's `bands`; these are the
// ranges for a 30-39 year old man, shown only until a record arrives.
var vo2maxBands = [
    { "w": 1, "lo": 15, "hi": 34, "color": "red", "label": "Very poor" },
    { "w": 1, "lo": 34, "hi": 38, "color": "orange", "label": "Poor" },
    { "w": 1, "lo": 38, "hi": 43, "color": "yellow", "label": "Fair" },
    { "w": 1, "lo": 43, "hi": 48, "color": "green", "label": "Good" },
    { "w": 1, "lo": 48, "hi": 53, "color": "blue", "label": "Excellent" },
    { "w": 1, "lo": 53, "hi": 65, "color": "purple", "label": "Superior" }
]
// HRV is a ratio to the 30-day baseline: a wide "Balanced" band in the
// middle, a short orange band on each side and red for a low reading.
var hrvBands = [
    { "w": 0.15, "lo": 0, "hi": 0.7, "color": "red", "label": "Poor" },
    { "w": 0.2, "lo": 0.7, "hi": 0.8, "color": "orange",
      "label": "Unbalanced" },
    { "w": 0.45, "lo": 0.8, "hi": 1.2, "color": "green",
      "label": "Balanced" },
    { "w": 0.2, "lo": 1.2, "hi": 1.6, "color": "orange", "label": "High" }
]

// Grades of the `quality` layout, best first: the fill length and colour
// both encode the grade. No glance uses this layout yet.
var qualityGrades = [
    { "min": 0.8, "color": "green", "label": "Good" },
    { "min": 0.6, "color": "yellow", "label": "Fair" },
    { "min": 0.4, "color": "orange", "label": "Average" },
    { "min": 0, "color": "red", "label": "Bad" }
]

// Fitness-backed glances. `fitnessId` is the id Fitness publishes under when
// it differs; `target` is what a tap opens ("glance" = the Fitness detail,
// "workouts" = the Fitness app); `showUnit` appends the published unit to
// the value; `noDataText` is the third line when there is no reading.
var fitness = {
    "workouts": {
        "title": "Last Activity", "layout": "value-pair",
        "icon": "ios-run", "accent": "workouts",
        "fitnessId": "recent-activity",
        "target": "detail", "detail": "last-activity-detail",
        "noDataText": "No workouts yet"
    },
    "readiness": {
        "title": "Readiness", "layout": "scale",
        "icon": "ios-pulse-outline", "accent": "readiness",
        "fitnessId": "training-readiness", "bands": readinessBands,
        "showUnit": false, "target": "detail",
        "detail": "readiness-detail", "baselineText": "No sleep yet"
    },
    "vo2max": {
        "title": "VO2 Max", "layout": "scale",
        "icon": "ios-pulse-outline", "accent": "vo2max",
        "bands": vo2maxBands, "bandsFromRecord": true,
        "leftFrom": "predictionText", "gradeInTitle": true,
        "showUnit": false, "target": "detail", "detail": "vo2-detail",
        "baselineText": "No workouts yet"
    },
    "training-status": {
        "title": "Training Status", "layout": "status",
        "icon": "ios-trending-up", "accent": "training-status",
        "fitnessAliases": ["training_status"], "textFrom": "value",
        "target": "detail", "detail": "training-detail"
    },
    "training-effect": {
        "title": "Training Effect", "layout": "scale",
        "icon": "ios-flash-outline", "accent": "training-effect",
        "bands": trainingEffectBands, "leftFrom": "aerobicText",
        "rightFrom": "anaerobicText",
        "showUnit": false, "target": "detail",
        "detail": "training-effect-detail",
        "baselineText": "No workouts yet"
    },
    "sleep": {
        "title": "Sleep", "layout": "sleep-stages",
        "icon": "ios-moon-outline", "accent": "sleep",
        "target": "detail", "detail": "sleep-detail"
    },
    "steps": {
        "title": "Steps", "layout": "progress",
        "icon": "ios-walk", "accent": "steps", "showUnit": false,
        "target": "detail", "detail": "steps-detail"
    },
    "heart-rate": {
        "title": "Heart Rate", "layout": "spark",
        "icon": "ios-heart-outline", "accent": "heart-rate",
        "showUnit": true, "noDataText": "No data",
        "target": "detail", "detail": "heart-rate-detail"
    },
    "hrv-status": {
        "title": "HRV Status", "layout": "scale",
        "icon": "ios-pulse-outline", "accent": "hrv",
        "bands": hrvBands, "showUnit": true, "valueFirst": true
    },
    "stress": {
        "title": "Stress", "layout": "scale",
        "icon": "ios-sad-outline", "accent": "stress",
        "bands": stressBands, "showUnit": false,
        "baselineText": "No data"
    },
    "respiration": {
        "title": "Respiration", "layout": "value-pair",
        "icon": "ios-pulse-outline", "accent": "respiration"
    },
    "wellness": {
        "title": "Wellness Check", "layout": "status",
        "icon": "ios-heart-outline", "accent": "wellness",
        "textFrom": "label", "noDataText": "Check now"
    },
    "sensors-lab": {
        "title": "Sensors Lab", "layout": "status",
        "icon": "ios-flask-outline", "accent": "sensors-lab",
        "textFrom": "label"
    },
    "calories": {
        "title": "Calories", "layout": "progress",
        "icon": "ios-flame-outline", "accent": "calories",
        "showUnit": true, "target": "detail", "detail": "calories-detail"
    },
    "distance": {
        "title": "Distance", "layout": "value-pair",
        "icon": "ios-navigate-outline", "accent": "distance"
    },
    "endurance": {
        "title": "Endurance", "layout": "value-pair",
        "icon": "ios-ribbon-outline", "accent": "endurance",
        "target": "detail", "detail": "endurance-detail",
        "noDataText": "No hikes yet"
    },
    "recovery-time": {
        "title": "Recovery Time", "layout": "value-pair",
        "icon": "ios-timer", "accent": "recovery"
    }
}

// System-backed glances. Their data comes from the lazy sources in
// qml/glances/, loaded only while the glance is in the list and visible.
var system = {
    // No data: a tap opens the workout types, then the chosen Start page.
    "start-workout": {
        "title": "Start Workout", "layout": "name-only",
        "icon": "ios-run", "accent": "workouts", "source": "none",
        "target": "workouts"
    },
    "calendar": {
        "title": "Calendar", "layout": "timeline",
        "icon": "ios-calendar-outline", "accent": "calendar",
        "source": "calendar", "target": calendarAppId
    },
    "notifications": {
        "title": "Notifications", "layout": "counts",
        "icon": "ios-notifications-outline", "accent": "notifications",
        "source": "notifications", "target": "notifications",
        "noDataText": "No notifications today"
    },
    "app:asteroid-alarmclock.desktop": {
        "title": "Alarm", "layout": "alarm", "icon": "ios-alarm-outline",
        "accent": "alarm", "source": "alarm", "target": alarmAppId,
        "noDataText": "No alarms"
    },
    // The card shows the loaded song; a tap opens Songs.
    "app:bolide-music.desktop": {
        "title": "Songs", "layout": "music",
        "icon": "ios-musical-notes-outline", "accent": "music",
        "source": "music", "target": "music", "appId": musicAppId,
        "noDataText": "Nothing playing"
    },
    "sun": {
        "title": "Sun", "layout": "sun", "icon": "ios-sunny-outline",
        "accent": "sun", "source": "sun", "target": "detail",
        "detail": "sun-detail", "noDataText": "No town set"
    },
    "weather": {
        "title": "Weather", "layout": "value-pair",
        "icon": "ios-partly-sunny-outline", "accent": "weather",
        "source": "weather", "target": "detail",
        "detail": "weather-detail", "appId": weatherAppId
    }
}

// The order of the "Add" section of Settings -> Glances.
var ids = [
    "start-workout", "steps", "heart-rate", "calories", "calendar",
    "notifications",
    "weather", "sun", "app:asteroid-alarmclock.desktop",
    "app:bolide-music.desktop", "workouts",
    "vo2max", "readiness", "training-status", "training-effect", "sleep",
    "hrv-status",
    "stress", "respiration", "wellness", "sensors-lab", "distance",
    "endurance", "recovery-time"
]

// The permanent last row; it opens Settings -> Glances.
var editEntry = {
    "id": "edit", "title": "Edit", "layout": "name-only",
    "icon": "ios-create-outline", "accent": "edit", "source": "none",
    "target": "settings"
}

function toArray(value) {
    if (!value || typeof value === "string" || value.length === undefined)
        return []
    return Array.prototype.slice.call(value)
}

function isArrayLike(value) {
    return !!value && typeof value !== "string"
        && value.length !== undefined
}

function copyOf(source, id) {
    var copy = {}
    for (var key in source)
        copy[key] = source[key]
    copy.id = id
    if (copy.source === undefined)
        copy.source = "fitness"
    if (copy.fitnessId === undefined)
        copy.fitnessId = id
    if (copy.target === undefined)
        copy.target = "glance"
    if (copy.layout === "quality" && copy.grades === undefined)
        copy.grades = qualityGrades
    return copy
}

// The id a published record is filed under: Fitness's older spelling of an
// id maps to the id it publishes under now.
function publishedId(recordId) {
    var id = String(recordId || "")
    for (var key in fitness) {
        var aliases = fitness[key].fitnessAliases || []
        if (aliases.indexOf(id) >= 0)
            return fitness[key].fitnessId !== undefined
                    ? fitness[key].fitnessId : key
    }
    return id
}

function baseName(path) {
    var text = String(path || "")
    var slash = text.lastIndexOf("/")
    return slash >= 0 ? text.substring(slash + 1) : text
}

function appId(filePath) {
    return appPrefix + baseName(filePath)
}

// The launcher item (itemCount + get(i)) whose desktop file is the app id.
function launcherItem(model, id) {
    if (!model || !model.itemCount)
        return null
    for (var i = 0; i < model.itemCount; i++) {
        var item = model.get(i)
        if (item && appId(item.filePath) === id)
            return item
    }
    return null
}

function isApp(id) {
    return typeof id === "string" && id.indexOf(appPrefix) === 0
}

function isExcludedApp(app) {
    if (!app)
        return true
    var file = baseName(app.filePath)
    if (excludedApps.indexOf(file) >= 0)
        return true
    return String(app.title || "").toLowerCase().indexOf("workout") >= 0
        || String(app.icon || "").indexOf("fitness") >= 0
}

// The addable apps of a launcher model (itemCount + get(i)), as
// {id, title, icon, filePath}. The model is read once per call.
function installedApps(model) {
    var result = []
    var seen = {}
    if (!model || !model.itemCount)
        return result
    for (var i = 0; i < model.itemCount; i++) {
        var item = model.get(i)
        if (!item)
            continue
        var app = {
            "id": appId(item.filePath),
            "title": String(item.title || ""),
            "icon": String(item.iconId || ""),
            "filePath": String(item.filePath || "")
        }
        if (app.id !== appPrefix && !seen[app.id] && !isExcludedApp(app)) {
            seen[app.id] = true
            result.push(app)
        }
    }
    return result
}

function findApp(id, apps) {
    var list = toArray(apps)
    for (var i = 0; i < list.length; i++) {
        if (list[i] && list[i].id === id)
            return list[i]
    }
    return null
}

// The catalogue entry for an id, or null for an unknown glance or an app
// that is not installed.
function entry(id, apps) {
    if (id === editId)
        return editEntry
    if (fitness[id])
        return copyOf(fitness[id], id)
    if (system[id])
        return copyOf(system[id], id)
    if (isApp(id)) {
        var app = findApp(id, apps)
        if (!app)
            return null
        return {
            "id": id, "title": app.title, "layout": "name-only",
            "icon": app.icon, "accent": "app", "source": "app",
            "target": "app", "filePath": app.filePath
        }
    }
    return null
}

// `apps` undefined or null means the launcher has not been read yet: app ids
// are then kept, so saving the list cannot drop apps that are installed.
function isKnown(id, apps) {
    if (id === editId)
        return false
    if (isApp(id) && (apps === undefined || apps === null))
        return id !== appPrefix
    return entry(id, apps) !== null
}

// The display title of an id; an app that is not read yet shows its file name.
function title(id, apps) {
    var e = entry(id, apps)
    if (e)
        return e.title
    return isApp(id)
        ? String(id).substring(appPrefix.length).replace(/\.desktop$/, "")
        : id
}

// The stored list with unknown, duplicate and uninstalled ids dropped. An
// empty list is valid (only the Edit row shows); anything that is not a
// list falls back to the default.
function normalizedList(stored, apps) {
    var source = isArrayLike(stored) ? toArray(stored) : defaultList
    var result = []
    for (var i = 0; i < source.length; i++) {
        if (isKnown(source[i], apps) && result.indexOf(source[i]) < 0)
            result.push(source[i])
    }
    return result
}

// Every glance and app that is not in the list yet, glances first.
function availableIds(stored, apps) {
    var current = normalizedList(stored, apps)
    var result = []
    for (var i = 0; i < ids.length; i++) {
        if (current.indexOf(ids[i]) < 0)
            result.push(ids[i])
    }
    var list = toArray(apps)
    for (var j = 0; j < list.length; j++) {
        if (current.indexOf(list[j].id) < 0)
            result.push(list[j].id)
    }
    return result
}

// The list with `id` appended, or null if it is unknown or already there.
function withAdded(stored, apps, id) {
    if (!isKnown(id, apps))
        return null
    var list = normalizedList(stored, apps)
    if (list.indexOf(id) >= 0)
        return null
    list.push(id)
    return list
}

// The list without `id`, or null if it was not in it.
function withRemoved(stored, apps, id) {
    var list = normalizedList(stored, apps)
    var index = list.indexOf(id)
    if (index < 0)
        return null
    list.splice(index, 1)
    return list
}

// The list after moving `id` to position `to`, or null if nothing changes.
function reorderedList(stored, apps, id, to) {
    var list = normalizedList(stored, apps)
    var from = list.indexOf(id)
    if (from < 0)
        return null
    var target = Math.max(0, Math.min(list.length - 1, Math.round(to)))
    if (target === from)
        return null
    list.splice(from, 1)
    list.splice(target, 0, id)
    return list
}

// The list after moving `id` by `delta` places, or null if nothing changes.
function movedList(stored, apps, id, delta) {
    var from = normalizedList(stored, apps).indexOf(id)
    if (from < 0)
        return null
    return reorderedList(stored, apps, id, from + delta)
}

// The rows of the glance list: the stored ids in order, then the Edit row.
function rows(stored, apps) {
    var list = normalizedList(stored, apps)
    list.push(editId)
    return list
}
