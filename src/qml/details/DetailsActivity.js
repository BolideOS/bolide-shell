/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsActivity.js: the pages of one activity, opened from the Last
 * Activity detail (GLANCE_DETAILS.md):
 *
 *   Overview      name, day and time, duration big; distance, steps,
 *                 heart rate, calories
 *   Heart rate    average, maximum and a line chart
 *   Effort        effort word and time in the five heart-rate zones
 *   Pace & speed  moving and total time, pace, average and top speed
 *   Climb         ascent, descent and an elevation chart
 *   Route         breadcrumb map (DetailTrack.qml)
 *
 * The last three only for activities with a distance or GPS; a page without
 * data is left out.
 *
 * The figures come from the glance record the list was built from, completed
 * by powerd's GetWorkoutSummary reply when it arrives. The last replies are
 * kept here (the library is shared), so an activity reopens at once.
 *
 * Pure data in, pages out; no QML, no clock (nowMs is passed in).
 *
 * BSD License — see project root for full text.
 */

.pragma library
.import "DetailModel.js" as M
.import "DetailsLastActivity.js" as LastActivity
.import "DetailTrack.js" as Track

var contractVersion = 1
var accent = "workouts"
var cacheSize = 3
// Zones split at 100/120/140/160 bpm, as everywhere in the app.
var zoneLabels = ["low", "100", "120", "140", "160"]
var zoneColors = ["grey", "blue", "green", "orange", "red"]
// A smaller elevation range than this is noise, not a profile.
var flatRangeM = 5
var chartRangeM = 20

var cache = []

function positive(value) {
    return M.isNumber(value) && value > 0
}

function first(a, b) {
    return positive(a) ? a : positive(b) ? b : 0
}

function list(value) {
    return Array.isArray(value) ? value : []
}

// The parsed reply when it is a summary of this activity, else null.
function parseSummary(reply, sessionId) {
    var s = null
    try {
        s = JSON.parse(reply)
    } catch (e) {
        return null
    }
    return s && s.v === contractVersion && s.found === true
        && s.session_id === sessionId ? s : null
}

function cached(sessionId) {
    for (var i = 0; i < cache.length; i++) {
        if (cache[i].session_id === sessionId)
            return cache[i]
    }
    return null
}

// Only finished workouts are kept: a running one still changes.
function remember(summary) {
    if (!summary || !positive(summary.end_ms) || cached(summary.session_id))
        return
    cache.push(summary)
    while (cache.length > cacheSize)
        cache.shift()
}

function figures(record, summary) {
    var r = record || {}
    var s = summary || {}
    var f = {
        "type": r.type || s.type || "",
        "name": r.name || s.name || "",
        "startMs": first(r.startMs, s.start_ms),
        "durationSec": first(s.elapsed_s, r.durationSec),
        "distanceM": first(s.distance_m, r.distanceM),
        "steps": first(s.steps),
        "avgHr": first(s.avg_hr, r.avgHr),
        "maxHr": first(s.max_hr, r.maxHr),
        "minHr": first(s.min_hr),
        "calories": first(s.calories, r.calories),
        "movingSec": first(s.moving_s),
        "avgSpeed": first(s.avg_speed_mps),
        "maxSpeed": first(s.max_speed_mps),
        "paceSec": first(s.avg_pace_s_per_km, r.paceSecPerKm),
        "ascentM": first(s.ascent_m, r.ascentM),
        "descentM": first(s.descent_m),
        "hr": list(s.hr),
        "elevation": list(s.elevation),
        "zones": list(s.hr_zone_s),
        "effort": s.effort && s.effort.label ? String(s.effort.label) : "",
        "track": list(s.track)
    }
    var time = first(f.movingSec, f.durationSec)
    if (!f.avgSpeed && f.distanceM && time)
        f.avgSpeed = f.distanceM / time
    if (!f.paceSec && f.avgSpeed)
        f.paceSec = 1000 / f.avgSpeed
    return f
}

// A chart series: numbers (times `factor`) and nulls for gaps.
function series(values, factor) {
    var out = []
    var known = 0
    var low = Infinity
    var high = -Infinity
    for (var i = 0; i < values.length; i++) {
        var v = M.isNumber(values[i]) ? values[i] * (factor || 1) : null
        if (v !== null) {
            known++
            low = Math.min(low, v)
            high = Math.max(high, v)
        }
        out.push(v)
    }
    return { "points": out, "known": known, "low": low, "high": high }
}

function row(label, value, icon, color) {
    return { "label": label, "sub": "", "value": value, "icon": icon,
             "color": color || accent }
}

function bpm(value) {
    return Math.round(value) + " bpm"
}

function overviewPage(f, ctx) {
    var miles = !!ctx.miles
    var head = M.header(
        positive(f.durationSec) ? M.clockText(f.durationSec) : "--", "",
        LastActivity.nameOf(f),
        positive(f.startMs) ? LastActivity.historyWhen(f, ctx) : "")
    var rows = []
    if (f.distanceM)
        rows.push(row("Distance", LastActivity.distanceValue(f.distanceM, miles)
                      + " " + LastActivity.distanceUnit(miles),
                      "ios-navigate-outline"))
    if (f.steps)
        rows.push(row("Steps", String(Math.round(f.steps)), "ios-walk",
                      "blue"))
    if (f.avgHr)
        rows.push(row("Heart rate", bpm(f.avgHr), "ios-heart-outline",
                      "red"))
    if (f.calories)
        rows.push(row("Calories", Math.round(f.calories) + " kcal",
                      "ios-flame-outline", "orange"))
    var loading = ctx.loading ? "Loading details" : ""
    return M.page("overview", accent, "ACTIVITY", head,
                  rows.length ? M.rows(rows)
                              : M.textBody(loading
                                           || "No other data recorded", ""),
                  rows.length ? loading : "")
}

function heartPage(f) {
    var hr = series(f.hr)
    var chart = hr.known >= 2
    if (!chart && !(f.avgHr && f.maxHr))
        return null
    // In the label: a second header line does not fit above a chart.
    if (chart)
        return M.page("heart", "heart-rate", "HEART RATE",
                      M.header(f.avgHr ? Math.round(f.avgHr) : "", "bpm",
                               "Average" + (f.maxHr ? " \u00b7 max "
                                                      + Math.round(f.maxHr)
                                                    : ""), ""),
                      M.trend(hr.points, { "color": "red", "dots": false }),
                      "")
    var rows = [row("Average", bpm(f.avgHr), "ios-heart-outline", "red"),
                row("Highest", bpm(f.maxHr), "ios-pulse-outline", "purple")]
    if (f.minHr)
        rows.push(row("Lowest", bpm(f.minHr), "ios-heart-outline", "blue"))
    return M.page("heart", "heart-rate", "HEART RATE", null, M.rows(rows), "")
}

function effortPage(f) {
    var total = 0
    var items = []
    for (var i = 0; i < zoneLabels.length; i++) {
        var s = positive(f.zones[i]) ? f.zones[i] : 0
        total += s
        items.push({ "label": zoneLabels[i], "value": s,
                     "color": zoneColors[i],
                     "text": !s ? "" : s < 60 ? "<1"
                                             : String(Math.round(s / 60)) })
    }
    if (!total)
        return null
    var head = M.header(f.effort, "", "Minutes per zone", "")
    return M.page("effort", accent, "EFFORT", head,
                  M.bars(items, { "showValues": true }), "")
}

function isRide(f) {
    return /cycl|bik|ride/i.test(f.type)
}

function speedValue(mps, miles) {
    return (mps * 3.6 / (miles ? LastActivity.kmPerMile : 1)).toFixed(1)
}

function speedUnit(miles) {
    return miles ? "mph" : "km/h"
}

function pacePage(f, ctx) {
    if (!(f.distanceM || f.movingSec || f.maxSpeed))
        return null
    var miles = !!ctx.miles
    var ride = isRide(f)
    var head = null
    if (ride && f.avgSpeed)
        head = M.header(speedValue(f.avgSpeed, miles), speedUnit(miles),
                        "Average speed", "")
    else if (!ride && f.paceSec)
        head = M.header(
            M.clockText(miles ? f.paceSec * LastActivity.kmPerMile
                              : f.paceSec),
            "/" + LastActivity.distanceUnit(miles), "Average pace", "")
    var rows = []
    if (f.movingSec)
        rows.push(row("Moving", M.clockText(f.movingSec),
                      "ios-timer-outline"))
    if (f.durationSec)
        rows.push(row("Total", M.clockText(f.durationSec),
                      "ios-time-outline", "grey"))
    if (!ride && f.avgSpeed)
        rows.push(row("Average", speedValue(f.avgSpeed, miles) + " "
                      + speedUnit(miles), "ios-speedometer-outline", "orange"))
    if (f.maxSpeed)
        rows.push(row("Fastest", speedValue(f.maxSpeed, miles) + " "
                      + speedUnit(miles), "ios-flash-outline", "yellow"))
    return rows.length ? M.page("pace", accent, "PACE & SPEED", head,
                                M.rows(rows), "") : null
}

function climbPage(f, ctx) {
    var factor = ctx.miles ? LastActivity.feetPerMetre : 1
    var unit = ctx.miles ? "ft" : "m"
    var e = series(f.elevation, factor)
    var chart = e.known >= 2 && e.high - e.low >= flatRangeM * factor
    if (!(f.ascentM || f.descentM || chart))
        return null
    var up = Math.round(f.ascentM * factor)
    var down = Math.round(f.descentM * factor)
    var head = M.header(String(up), unit,
                        down > 0 ? "Up \u00b7 down " + down + " " + unit
                                 : "Climbed", "")
    var body
    if (chart) {
        var half = Math.max(e.high - e.low, chartRangeM * factor) / 2
        var mid = (e.high + e.low) / 2
        body = M.trend(e.points, { "color": "green", "dots": false,
                                   "min": mid - half, "max": mid + half })
    } else {
        head = null
        body = M.rows([row("Ascent", up + " " + unit, "ios-trending-up",
                           "green"),
                       row("Descent", down + " " + unit,
                           "ios-arrow-round-down", "blue")])
    }
    return M.page("climb", accent, "CLIMB", head, body, "")
}

function mapPage(f, ctx) {
    return Track.moved(f.track)
        ? M.page("map", accent, "ROUTE", null,
                 M.track(f.track, !!ctx.miles), "")
        : null
}

// All pages of one activity. While the summary is on its way there is only
// the overview, so pages do not appear and vanish under the finger.
function build(ctx) {
    if (!ctx.record)
        return [M.emptyPage("overview", accent, "ACTIVITY", "No activity", "")]
    var f = figures(ctx.record, ctx.summary)
    var pages = [overviewPage(f, ctx)]
    if (ctx.loading)
        return pages
    var more = [heartPage(f), effortPage(f)]
    if (f.distanceM || f.track.length >= 2)
        more.push(pacePage(f, ctx), climbPage(f, ctx), mapPage(f, ctx))
    return pages.concat(more.filter(function(p) { return !!p }))
}
