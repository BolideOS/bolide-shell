/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsLastActivity.js: the pages of the Last Activity detail
 * (GLANCE_DETAILS.md), which pages vertically:
 *
 *   1  Activity   the day, the distance big, then time, pace and this
 *                 week's distance for the same kind of activity
 *   2  Details    average and maximum heart rate, calories and ascent
 *                 (left out when none of them was recorded)
 *
 * A tap on the first page opens the full workout list (action "workouts"),
 * so the list the glance used to open stays one tap away.
 *
 * Fitness computes everything (GlanceDaily::lastActivityDetail) and publishes
 * it as `record.detail` of the "recent-activity" glance ("last activity
 * detail v1"); this file only lays it out:
 *   { v: 1, available, reason?,
 *     workout: { startMs, type, name, durationSec, distanceM, paceSecPerKm,
 *                avgHr, maxHr, calories, ascentM },       0 = unknown
 *     weekly:  { distanceM, count } }
 * Additive: unknown fields are ignored.
 *
 * Pure data in, pages out; no QML, no clock (nowMs is passed in).
 *
 * BSD License — see project root for full text.
 */

.pragma library
.import "../GlanceData.js" as GlanceData
.import "DetailModel.js" as M

var contractVersion = 1
var accent = "workouts"
var kmPerMile = 1.609344
var feetPerMetre = 3.280839895

function isNumber(value) {
    return M.isNumber(value)
}

function detailOf(ctx) {
    var d = ctx && ctx.detail && typeof ctx.detail === "object"
        ? ctx.detail : null
    return d && d.v === contractVersion && d.available !== false
           && d.workout && isNumber(d.workout.startMs)
           && d.workout.startMs > 0 ? d : null
}

function positive(value) {
    return isNumber(value) && value > 0
}

// Two decimals below 100 ("15.01"), one above, like the glance row.
function distanceValue(metres, miles) {
    var v = miles ? metres / (kmPerMile * 1000) : metres / 1000
    return v >= 100 ? v.toFixed(1) : v.toFixed(2)
}

function distanceUnit(miles) {
    return miles ? "mi" : "km"
}

// "4:41 /km" or "7:33 /mi" from seconds per kilometre.
function paceText(secPerKm, miles) {
    if (!positive(secPerKm))
        return GlanceData.noValueText
    return M.clockText(miles ? secPerKm * kmPerMile : secPerKm)
        + " /" + distanceUnit(miles)
}

function typeName(workout) {
    var type = workout.type ? String(workout.type) : ""
    return type ? type.charAt(0).toUpperCase() + type.slice(1) : "Workout"
}

function nameOf(workout) {
    return workout.name ? String(workout.name) : typeName(workout)
}

function when(workout, ctx) {
    return GlanceData.formatTime(workout.startMs, !!ctx.use12h)
}

function weeklyRow(d, ctx) {
    var weekly = d.weekly || {}
    var metres = positive(weekly.distanceM) ? weekly.distanceM : 0
    var count = isNumber(weekly.count) ? Math.max(0, Math.round(weekly.count))
                                       : 0
    return { "label": "Weekly",
             "sub": count + (count === 1 ? " activity" : " activities")
                    + " this week",
             "value": distanceValue(metres, !!ctx.miles) + " "
                      + distanceUnit(!!ctx.miles),
             "icon": "ios-calendar-outline", "color": accent }
}

function summaryPage(d, ctx) {
    var w = d.workout
    var miles = !!ctx.miles
    var hasDistance = positive(w.distanceM)
    var head = hasDistance
        ? M.header(distanceValue(w.distanceM, miles), distanceUnit(miles),
                   M.dayLabel(w.startMs, ctx.nowMs),
                   nameOf(w) + " \u00b7 " + when(w, ctx))
        : M.header(positive(w.durationSec) ? M.clockText(w.durationSec) : "--",
                   "", M.dayLabel(w.startMs, ctx.nowMs),
                   nameOf(w) + " \u00b7 " + when(w, ctx))
    var rows = []
    if (hasDistance && positive(w.durationSec))
        rows.push({ "label": "Time", "sub": "",
                    "value": M.clockText(w.durationSec),
                    "icon": "ios-timer-outline", "color": accent })
    if (positive(w.paceSecPerKm))
        rows.push({ "label": "Pace", "sub": "",
                    "value": paceText(w.paceSecPerKm, miles),
                    "icon": "ios-speedometer-outline", "color": "orange" })
    rows.push(weeklyRow(d, ctx))
    return M.withAction(
        M.page("activity", accent, "LAST ACTIVITY", head, M.rows(rows),
               ""), "workouts")
}

function heightText(metres, miles) {
    return miles ? "+" + Math.round(metres * feetPerMetre) + " ft"
                 : "+" + Math.round(metres) + " m"
}

function detailsPage(d, ctx) {
    var w = d.workout
    var rows = []
    if (positive(w.avgHr))
        rows.push({ "label": "Average heart rate", "sub": "",
                    "value": Math.round(w.avgHr) + " bpm",
                    "icon": "ios-heart-outline", "color": "red" })
    if (positive(w.maxHr))
        rows.push({ "label": "Maximum heart rate", "sub": "",
                    "value": Math.round(w.maxHr) + " bpm",
                    "icon": "ios-pulse-outline", "color": "purple" })
    if (positive(w.calories))
        rows.push({ "label": "Calories", "sub": "",
                    "value": Math.round(w.calories) + " kcal",
                    "icon": "ios-flame-outline", "color": "orange" })
    if (positive(w.ascentM))
        rows.push({ "label": "Ascent", "sub": "",
                    "value": heightText(w.ascentM, !!ctx.miles),
                    "icon": "ios-trending-up", "color": "green" })
    if (rows.length === 0)
        return null
    return M.page("details", accent, "ACTIVITY DETAILS",
                  M.header("", "", nameOf(w), M.dayLabel(w.startMs, ctx.nowMs)
                                              + " \u00b7 " + when(w, ctx)),
                  M.rows(rows), "")
}

// All pages of the detail. Without an activity there is one page that says
// so.
function build(ctx) {
    var d = detailOf(ctx)
    if (!d)
        return [M.emptyPage("activity", accent, "LAST ACTIVITY",
                            "No activity yet",
                            "Record a workout to see it here")]
    var pages = [summaryPage(d, ctx)]
    var more = detailsPage(d, ctx)
    if (more)
        pages.push(more)
    return pages
}
