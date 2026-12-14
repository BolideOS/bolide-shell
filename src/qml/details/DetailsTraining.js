/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsTraining.js: the pages of the Training Status detail
 * (GLANCE_DETAILS.md), which pages vertically like the Garmin reference:
 *
 *   1  Load focus    the next workout to do (big minutes), and how the last
 *                    28 days of load split into low aerobic / high aerobic /
 *                    anaerobic against the 60 / 30 / 10 % target
 *   2  VO2 max       the VO2 max of the week: big value, rating, the trend
 *                    of the daily best of the last seven days
 *   3  7 day load    the load of the last seven days against the optimal
 *                    range (0.8-1.3 x the chronic weekly load)
 *   4  Recovery      the hours left until recovered, as elapsed against
 *                    remaining, with the last session
 *
 * Fitness computes everything (GlanceInsights::trainingDetail: Banister
 * TRIMP, Gabbett acute:chronic ratio, Seiler load focus; formulas and
 * sources in GLANCE_DETAILS.md) and publishes it as `record.detail` of the
 * "training-status" glance ("training detail v1"); this file only lays it
 * out:
 *   { v: 1, available, reason?,
 *     status: { id, label, reason },
 *     load: { acute7, chronic28, acwr, total7, optimalLo, optimalHi,
 *             daysWithLoad, daysSinceLast, last7: [{ t, load }] },
 *     focus: { lowAerobic, highAerobic, anaerobic (shares 0..1),
 *              targets: { lowAerobic, highAerobic, anaerobic },
 *              suggestionId, suggestionLabel },
 *     next: { source: "watch" | "microcore", id, label, detail,
 *             durationMin },
 *     recovery: { hoursRemaining, totalHours, lastSessionStartMs,
 *                 lastSessionTrimp, stateId, label },
 *     vo2: { value, ratingId, ratingLabel },
 *     week: [{ t, value? }] }
 * Additive: unknown fields are ignored and a missing field empties its page.
 * `next.source` "microcore" is a suggestion the phone pushed (Fitness
 * accepts it for 36 hours), "watch" is the local fallback.
 *
 * Pure data in, pages out; no QML, no clock (nowMs is passed in).
 *
 * BSD License — see project root for full text.
 */

.pragma library
.import "../GlanceData.js" as GlanceData
.import "DetailModel.js" as M

var contractVersion = 1
var accent = "training-status"

// A share within this of its target counts as on target (the same 0.05
// GlanceMetrics::loadFocus calls balanced).
var focusTolerance = 0.05

var buckets = [
    { "key": "lowAerobic", "label": "Low aerobic" },
    { "key": "highAerobic", "label": "High aerobic" },
    { "key": "anaerobic", "label": "Anaerobic" }
]

// The colour of a status word.
var statusColors = {
    "productive": "green",
    "maintaining": "blue",
    "recovery": "blue",
    "peaking": "purple",
    "detraining": "orange",
    "unproductive": "orange",
    "overreaching": "red"
}

function isNumber(value) {
    return M.isNumber(value)
}

function round(value) {
    return Math.round(value)
}

function clamp01(value) {
    return Math.max(0, Math.min(1, value))
}

function detailOf(ctx) {
    var d = ctx && ctx.detail && typeof ctx.detail === "object"
        ? ctx.detail : null
    return d && d.v === contractVersion && d.available !== false ? d : null
}

function statusColor(d) {
    var id = d && d.status ? d.status.id : ""
    return statusColors[id] || accent
}

function percentText(share) {
    return round(clamp01(share) * 100) + "%"
}

// ---- 1: load focus -------------------------------------------------------

// Below / on / above target as three equal thirds of the bar, the marker
// inside the third the share is in.
function focusBands(target) {
    var lo = Math.max(0, target - focusTolerance)
    var hi = Math.min(1, target + focusTolerance)
    return [
        { "w": 1, "lo": 0, "hi": lo, "color": "orange" },
        { "w": 1, "lo": lo, "hi": hi, "color": "green" },
        { "w": 1, "lo": hi, "hi": 1, "color": "purple" }
    ]
}

function focusRows(d) {
    var focus = d.focus || {}
    var targets = focus.targets || {}
    var rows = []
    for (var i = 0; i < buckets.length; i++) {
        var share = focus[buckets[i].key]
        var target = targets[buckets[i].key]
        if (!isNumber(share) || !isNumber(target) || target <= 0
                || target >= 1)
            continue
        var bands = focusBands(target)
        rows.push({
            "label": buckets[i].label,
            "value": percentText(share),
            "sub": "Target " + percentText(target),
            "color": bands[GlanceData.bandIndex(bands, share)].color,
            "bar": M.bandBar(bands, clamp01(share))
        })
    }
    return rows
}

function sourceText(next) {
    return next.source === "microcore" ? "Suggested by MicroCore"
                                       : "Based on your load focus"
}

function focusPage(d) {
    var next = d.next && typeof d.next === "object" ? d.next : null
    var focus = d.focus || {}
    var minutes = next && isNumber(next.durationMin) && next.durationMin > 0
        ? String(round(next.durationMin)) : ""
    var label = next && next.label ? next.label : (focus.suggestionLabel || "")
    var head = M.header(minutes, minutes ? "min" : "", label,
                        next ? sourceText(next) : "")
    var rows = focusRows(d)
    var body = rows.length > 0
        ? M.rows(rows)
        : M.textBody("No load focus yet",
                     "Record workouts with heart rate for four weeks")
    // No footer: on the round panel it would crowd the workout name out of
    // the header, and the name is what this page is for.
    return M.page("focus", accent, "LOAD FOCUS", head, body, "")
}

// ---- 2: VO2 max of the week ---------------------------------------------

function weekPoints(week) {
    var points = []
    var labels = []
    var values = []
    var known = 0
    var list = week || []
    for (var i = 0; i < list.length; i++) {
        var entry = list[i]
        var ok = !!entry && isNumber(entry.value) && entry.value > 0
        points.push(ok ? entry.value : null)
        values.push(ok ? String(round(entry.value)) : "")
        labels.push(entry && isNumber(entry.t) ? M.shortWeekday(entry.t) : "")
        if (ok)
            known++
    }
    return { "points": points, "labels": labels, "values": values,
             "count": known }
}

function vo2WeekPage(d) {
    var vo2 = d.vo2 && isNumber(d.vo2.value) && d.vo2.value > 0 ? d.vo2 : null
    if (!vo2)
        return M.emptyPage("vo2-week", "vo2max", "VO2 MAX", "No VO2 max yet",
                           "Record a run or hike with heart rate")
    var w = weekPoints(d.week)
    var body = w.count >= 2 && w.points.length >= 2
        ? M.trend(w.points, { "labels": w.labels, "values": w.values,
                              "color": "vo2max", "showValues": true })
        : M.textBody("No trend this week",
                     "It needs VO2 max readings on two days of the week")
    return M.page("vo2-week", "vo2max", "VO2 MAX",
                  M.header(round(vo2.value), "ml/kg/min",
                           vo2.ratingLabel || "", "Last 7 days"),
                  body, "")
}

// ---- 3: seven day load ---------------------------------------------------

function loadColor(load) {
    if (!isNumber(load.optimalLo) || !isNumber(load.optimalHi)
            || load.optimalHi <= 0)
        return accent
    if (load.total7 > load.optimalHi)
        return "orange"
    return load.total7 < load.optimalLo ? "blue" : "green"
}

function loadPage(d) {
    var load = d.load && typeof d.load === "object" ? d.load : null
    var days = load && load.last7 ? load.last7 : []
    if (!load || !isNumber(load.total7) || days.length === 0)
        return M.emptyPage("load", accent, "7D LOAD", "No load yet",
                           "Record workouts with heart rate")
    var color = loadColor(load)
    var items = []
    for (var i = 0; i < days.length; i++) {
        var v = isNumber(days[i].load) && days[i].load > 0 ? days[i].load : 0
        items.push({ "label": isNumber(days[i].t) ? M.shortWeekday(days[i].t)
                                                  : "",
                     "value": v, "color": color,
                     "text": v > 0 ? String(round(v)) : "" })
    }
    var hasRange = isNumber(load.optimalLo) && isNumber(load.optimalHi)
        && load.optimalHi > 0
    var sub = hasRange ? "Optimal " + round(load.optimalLo) + "\u2013"
                         + round(load.optimalHi) : "No baseline yet"
    return M.page("load", statusColor(d), "7D LOAD",
                  M.header(round(load.total7), "",
                           d.status && d.status.label ? d.status.label : "",
                           sub),
                  M.bars(items, { "showValues": true }), "")
}

// ---- 4: recovery time ----------------------------------------------------

function hoursUnit(hours) {
    return hours === 1 ? "hour" : "hours"
}

function readyText(hours, ctx) {
    var at = ctx.nowMs + hours * 3600000
    return M.dayLabel(at, ctx.nowMs) + " "
        + GlanceData.formatTime(at, !!ctx.use12h)
}

function recoveryPage(d, ctx) {
    var r = d.recovery && typeof d.recovery === "object" ? d.recovery : null
    if (!r || !isNumber(r.hoursRemaining))
        return M.emptyPage("recovery", accent, "RECOVERY TIME",
                           "No recovery time yet",
                           "Record a workout with heart rate")
    var remaining = Math.max(0, r.hoursRemaining)
    var elapsed = isNumber(r.totalHours) && r.totalHours > 0
        ? clamp01(1 - remaining / r.totalHours) : 1
    var bands = [
        { "w": elapsed, "lo": 0, "hi": 1, "color": "green" },
        { "w": 1 - elapsed, "lo": 0, "hi": 1, "color": "orange" }
    ]
    var bar = { "track": false, "gaps": true, "marker": elapsed,
                "segments": GlanceData.bandSegments(bands, -1, true) }
    var legend = []
    if (isNumber(r.lastSessionStartMs) && r.lastSessionStartMs > 0) {
        legend.push({ "label": "Last workout",
                      "value": M.dayLabel(r.lastSessionStartMs, ctx.nowMs)
                               + " " + GlanceData.formatTime(
                                   r.lastSessionStartMs, !!ctx.use12h),
                      "color": "green" })
        if (isNumber(r.lastSessionTrimp) && r.lastSessionTrimp > 0)
            legend.push({ "label": "Training load",
                          "value": String(round(r.lastSessionTrimp)),
                          "color": "purple" })
    }
    if (remaining > 0)
        legend.push({ "label": "Ready", "value": readyText(remaining, ctx),
                      "color": "orange" })
    var hours = remaining > 0 ? Math.ceil(remaining) : 0
    return M.page("recovery", accent, "RECOVERY TIME",
                  M.header(hours, hoursUnit(hours), r.label || "", ""),
                  M.strip(bar, legend), "")
}

// ---- the detail ----------------------------------------------------------

// All pages of the detail. Without a record there is one page that says so.
function build(ctx) {
    var d = detailOf(ctx)
    if (!d) {
        var raw = ctx && ctx.detail ? ctx.detail : null
        var hint = raw && raw.reason === "no-workouts"
            ? "Record a workout with heart rate" : "Record a workout"
        return [M.emptyPage("focus", accent, "TRAINING STATUS",
                            "No training data yet", hint)]
    }
    return [focusPage(d), vo2WeekPage(d), loadPage(d), recoveryPage(d, ctx)]
}
