/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailModel.js: the page model of every glance detail screen, and the
 * helpers that build and check it (GLANCE_DETAILS.md). Pure data, no
 * QML: a detail is an array of pages, DetailPager shows them and each
 * glance has one builder file (DetailsWeather.js, ...) that turns its data
 * into pages with these helpers.
 *
 *   page = { id, accent, caption, header, body, footer, action }
 *   header = { value, unit, label, sub }                 (all optional)
 *   action = "<name>"   optional; a tap on the page asks the controller
 *                       to perform(name)
 *   body   = { kind: "columns" | "rows" | "bars" | "trend" | "dial"
 *                    | "strip" | "hypnogram" | "track" | "button"
 *                    | "text", ... }
 *            (see DetailPage.qml; a rows item may carry its own `action`,
 *            which makes the whole row a tap target)
 *
 * A page that has no data is never a chart with nothing in it: builders
 * return emptyPage(), a plain message that says what is missing.
 *
 * BSD License — see project root for full text.
 */

.pragma library
.import "../GlanceData.js" as GlanceData

var kinds = ["columns", "rows", "bars", "trend", "dial", "strip",
             "hypnogram", "track", "button", "text"]
// What fits one 320 x 360 screen under the header at the glance text size.
var maxRows = 5
var maxColumns = 5
var maxLegend = 6

var weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday",
                "Friday", "Saturday"]
var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep",
              "Oct", "Nov", "Dec"]
var dayMs = 86400000

function isNumber(value) {
    return typeof value === "number" && isFinite(value)
}

function text(value, fallback) {
    return value === undefined || value === null || value === ""
        ? (fallback === undefined ? "" : fallback) : String(value)
}

// ---- builders ------------------------------------------------------------

function header(value, unit, label, sub) {
    return { "value": text(value), "unit": text(unit),
             "label": text(label), "sub": text(sub) }
}

function page(id, accent, caption, head, body, footer) {
    return { "id": id, "accent": accent, "caption": text(caption),
             "header": head || null, "body": body,
             "footer": text(footer) }
}

// A page a tap does something on (the sun page changes the horizon): the
// pager reports `action` and the controller's perform(action) does it.
function withAction(pg, action) {
    pg.action = action
    return pg
}

function textBody(message, hint) {
    return { "kind": "text", "text": text(message), "hint": text(hint) }
}

function emptyPage(id, accent, caption, message, hint) {
    return page(id, accent, caption, null, textBody(message, hint), "")
}

function columns(items) {
    return { "kind": "columns", "items": items.slice(0, maxColumns) }
}

function rows(items) {
    return { "kind": "rows", "items": items.slice(0, maxRows) }
}

// opts: {max, goal, showValues}
function bars(items, opts) {
    var o = opts || {}
    return { "kind": "bars", "items": items, "max": o.max || 0,
             "goal": o.goal || 0, "showValues": !!o.showValues }
}

// opts: {labels, values, color, min, max, showValues, dots}. `dots: false`
// leaves the dots out of a dense line (only a lone reading keeps its dot).
function trend(points, opts) {
    var o = opts || {}
    var body = { "kind": "trend", "points": points, "labels": o.labels || [],
                 "values": o.values || [], "color": o.color || "",
                 "min": o.min, "max": o.max, "showValues": !!o.showValues }
    if (o.dots === false)
        body.dots = false
    return body
}

// opts: {segments, marker, centre, legend, originDeg, ticks, fitLegend}.
// A legend row is {label, value, color}; with a `value2` it holds two values
// side by side (sunrise and sunset). `fitLegend` makes the page count on
// every legend row, so the header lines give way before a row is cut.
function dial(opts) {
    var o = opts || {}
    return { "kind": "dial", "segments": o.segments || [],
             "marker": o.marker === undefined ? -1 : o.marker,
             "centre": o.centre || null,
             "legend": (o.legend || []).slice(0, maxLegend),
             "originDeg": o.originDeg === undefined ? 180 : o.originDeg,
             "ticks": o.ticks || 96, "fitLegend": !!o.fitLegend }
}

// opts (optional): {minRows, focus}. A long legend may be cut down to
// `minRows` rows when the page is short of room; the rows kept are the ones
// around `focus`, the row the page is about.
function strip(bar, legend, opts) {
    var o = opts || {}
    var out = { "kind": "strip", "bar": bar,
                "legend": (legend || []).slice(0, maxLegend) }
    if (isNumber(o.minRows))
        out.legendMinRows = o.minRows
    if (isNumber(o.focus))
        out.legendFocus = o.focus
    return out
}

// A breadcrumb map of [lat, lon] points (DetailTrack.qml).
function track(points, miles) {
    return { "kind": "track", "points": points, "miles": !!miles }
}

// One large button; a tap asks the controller to perform(action).
function button(label, icon, action) {
    return { "kind": "button", "text": label, "icon": icon, "action": action }
}

// A gauge for a row: `bands` ([{lo, hi, w, color}], GlanceData bands) with the
// reading marked, or a plain track when the reading is unknown.
function bandBar(bands, reading) {
    if (!isNumber(reading))
        return { "track": false, "gaps": true, "marker": -1,
                 "segments": GlanceData.bandSegments(bands, -1, false) }
    return { "track": false, "gaps": true,
             "marker": GlanceData.bandMarker(bands, reading),
             "segments": GlanceData.bandSegments(
                 bands, GlanceData.bandIndex(bands, reading), true) }
}

// ---- checks (used by the tests and by builders in debug) ----------------

function validate(pg) {
    var errors = []
    if (!pg || typeof pg !== "object")
        return ["page is not an object"]
    if (!pg.id)
        errors.push("page has no id")
    if (!pg.body || kinds.indexOf(pg.body.kind) < 0) {
        errors.push("unknown body kind "
                    + (pg.body ? pg.body.kind : "(none)"))
        return errors
    }
    var body = pg.body
    switch (body.kind) {
    case "columns":
    case "rows":
        if (!body.items || body.items.length === 0)
            errors.push(body.kind + " has no items")
        else if (body.items.length > (body.kind === "rows"
                                      ? maxRows : maxColumns))
            errors.push(body.kind + " has too many items")
        break
    case "bars":
        if (!body.items || body.items.length === 0)
            errors.push("bars has no items")
        break
    case "trend":
        if (!body.points || body.points.length < 2)
            errors.push("trend needs two points")
        break
    case "dial":
        if (!body.segments || body.segments.length === 0)
            errors.push("dial has no segments")
        break
    case "strip":
        if (!body.bar || !body.bar.segments || body.bar.segments.length === 0)
            errors.push("strip has no segments")
        break
    case "hypnogram":
        if (!body.segments || body.segments.length === 0)
            errors.push("hypnogram has no segments")
        break
    case "track":
        if (!body.points || body.points.length < 2)
            errors.push("track needs two points")
        break
    case "button":
        if (!body.text || !body.action)
            errors.push("button needs a text and an action")
        break
    case "text":
        if (!body.text)
            errors.push("text page has no message")
        break
    }
    return errors
}

function validatePages(pages) {
    var errors = []
    for (var i = 0; i < pages.length; i++) {
        var found = validate(pages[i])
        for (var j = 0; j < found.length; j++)
            errors.push(i + ": " + found[j])
    }
    return errors
}

// ---- text helpers --------------------------------------------------------

function startOfDay(ms) {
    var d = new Date(ms)
    return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
}

// Whole calendar days from `fromMs` to `toMs` (local days, DST safe).
function daysBetween(fromMs, toMs) {
    return Math.round((startOfDay(toMs) - startOfDay(fromMs)) / dayMs)
}

function weekdayName(ms) {
    return weekdays[new Date(ms).getDay()]
}

function shortWeekday(ms) {
    return weekdayName(ms).substring(0, 3)
}

function dateText(ms) {
    var d = new Date(ms)
    return d.getDate() + " " + months[d.getMonth()]
}

// "Today", "Tomorrow", "Yesterday", else the weekday.
function dayLabel(ms, nowMs) {
    var n = daysBetween(nowMs, ms)
    if (n === 0)
        return "Today"
    if (n === 1)
        return "Tomorrow"
    if (n === -1)
        return "Yesterday"
    return weekdayName(ms)
}

// "3 PM" or "15": the hour of a timestamp, for the hourly columns.
function hourLabel(ms, use12h) {
    var h = new Date(ms).getHours()
    if (!use12h)
        return GlanceData.pad2(h)
    return (h % 12 === 0 ? 12 : h % 12) + (h < 12 ? "a" : "p")
}

// When a value was last computed, the way the detail screens say it:
// "Updated just now", "Updated 14:05", "Updated yesterday", "Updated Friday",
// "Updated 12 Mar". Unknown time: "Never updated".
function updatedText(ms, nowMs, use12h) {
    if (!isNumber(ms) || ms <= 0)
        return "Never updated"
    var n = daysBetween(ms, nowMs)
    if (n < 0 || nowMs - ms < 60000)
        return "Updated just now"
    if (n === 0)
        return "Updated " + GlanceData.formatTime(ms, !!use12h)
    if (n === 1)
        return "Updated yesterday"
    if (n < 7)
        return "Updated " + weekdayName(ms)
    return "Updated " + dateText(ms)
}

// "3:25" for 205 seconds, "1:02:05" past an hour; no hours -> m:ss.
function clockText(seconds) {
    if (!isNumber(seconds) || seconds < 0)
        return GlanceData.noValueText
    var total = Math.round(seconds)
    var h = Math.floor(total / 3600)
    var m = Math.floor((total % 3600) / 60)
    var s = total % 60
    return h > 0 ? h + ":" + GlanceData.pad2(m) + ":" + GlanceData.pad2(s)
                 : m + ":" + GlanceData.pad2(s)
}
