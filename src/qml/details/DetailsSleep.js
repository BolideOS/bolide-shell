/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsSleep.js: the pages of the Sleep detail (GLANCE_DETAILS.md), which
 * pages vertically like the Garmin reference:
 *
 *   1  Night      the time asleep, the score and its quality word, the
 *                 phases of the night as one bar and what each lasted
 *   2  Phases     the night as a chart of its phases against the clock
 *   3  Average    the average time asleep and the average of each phase
 *                 over the recent nights
 *   4  Score      what the score is made of (six components, 0 to 100)
 *
 * Fitness computes everything (GlanceDaily::sleepDetail; the score is the
 * documented "Bolide Sleep Score v1", GlanceMetrics::sleepScore, with its
 * sources in GLANCE_DETAILS.md) and publishes it as `record.detail` of the
 * "sleep" glance ("sleep detail v1"); this file only lays it out:
 *   { v: 1, available, reason?,
 *     night: { startMs, endMs, totalMin, inBedMin, deepMin, lightMin,
 *              remMin, awakeMin, score, scoreId, scoreLabel,
 *              restfulness, restfulnessLabel },
 *     components: [{ id, weight, value (0..1), available }],
 *     timeline: [{ startMs, endMs, stage }],  stage 0 awake, 1 light,
 *                                             2 deep, 3 rem (or its name)
 *     hasTimeline,
 *     averages: { nights, totalMin, deepMin, lightMin, remMin, awakeMin } }
 * Additive: unknown fields are ignored and a missing field empties its page.
 *
 * Pure data in, pages out; no QML, no clock (nowMs is passed in).
 *
 * BSD License — see project root for full text.
 */

.pragma library
.import "../GlanceData.js" as GlanceData
.import "DetailModel.js" as M
.import "DetailsDaily.js" as Daily

var contractVersion = 1
var accent = "sleep"
// The phases chart and the bar are drawn from at most this many columns, so
// a night of 30-second epochs stays a few dozen rectangles.
var columns = 72
// A column is "awake" when at least this share of it was spent awake, so a
// short waking is not lost among the sleep around it.
var awakeShare = 0.25
// The most clock labels under the phases chart.
var maxClockLabels = 4

var stageNames = ["awake", "light", "deep", "rem"]
// The phases as rows of the chart, from the top to the bottom.
var rowOrder = ["awake", "rem", "light", "deep"]
var stageLabels = { "awake": "Awake", "rem": "REM", "light": "Light",
                    "deep": "Deep" }
var componentLabels = {
    "duration": "Dur", "efficiency": "Eff", "deep": "Deep", "rem": "REM",
    "waso": "Wake", "consistency": "Regular"
}

function detailOf(ctx) {
    var d = ctx && ctx.detail && typeof ctx.detail === "object"
        ? ctx.detail : null
    return d && d.v === contractVersion && d.available !== false
           && d.night && Daily.isNumber(d.night.totalMin)
           && d.night.totalMin > 0 ? d : null
}

function stageKey(stage) {
    if (Daily.isNumber(stage))
        return stageNames[Math.round(stage)] || ""
    return stageNames.indexOf(stage) >= 0 ? stage : ""
}

function minutes(value) {
    return GlanceData.durationText(Daily.number(value, 0))
}

function timeSpan(startMs, endMs, use12h) {
    if (!Daily.isNumber(startMs) || !Daily.isNumber(endMs) || endMs <= startMs)
        return ""
    return GlanceData.formatTime(startMs, use12h) + " \u2013 "
           + GlanceData.formatTime(endMs, use12h)
}

// ---- the phases of one night --------------------------------------------

// The timeline as `count` equal columns, each the phase it mostly was
// (awake when a quarter of it was); [{from, to, stage}] with from/to in
// 0..1, neighbouring columns of one phase merged, uncovered time left out.
function phaseColumns(timeline, startMs, endMs, count) {
    var runs = []
    if (!timeline || !timeline.length || !(endMs > startMs) || !(count > 0))
        return runs
    var width = (endMs - startMs) / count
    var current = null
    for (var c = 0; c < count; c++) {
        var from = startMs + c * width
        var to = from + width
        var time = { "awake": 0, "light": 0, "deep": 0, "rem": 0 }
        var covered = 0
        for (var i = 0; i < timeline.length; i++) {
            var s = timeline[i]
            if (!s || !Daily.isNumber(s.startMs) || !Daily.isNumber(s.endMs))
                continue
            var key = stageKey(s.stage)
            var overlap = Math.min(to, s.endMs) - Math.max(from, s.startMs)
            if (key === "" || overlap <= 0)
                continue
            time[key] += overlap
            covered += overlap
        }
        var best = ""
        if (covered > 0) {
            if (time.awake >= awakeShare * width) {
                best = "awake"
            } else {
                var most = -1
                var order = ["light", "deep", "rem"]
                for (var k = 0; k < order.length; k++) {
                    if (time[order[k]] > most) {
                        most = time[order[k]]
                        best = order[k]
                    }
                }
            }
        }
        if (best === "") {
            current = null
            continue
        }
        if (current && current.stage === best
                && Math.abs(current.to - c / count) < 1e-9) {
            current.to = (c + 1) / count
        } else {
            current = { "from": c / count, "to": (c + 1) / count,
                        "stage": best }
            runs.push(current)
        }
    }
    return runs
}

// The span of the night: the timeline when there is one, else night.
function nightSpan(d) {
    var start = Infinity
    var end = -Infinity
    var list = d.timeline || []
    for (var i = 0; i < list.length; i++) {
        var s = list[i]
        if (s && Daily.isNumber(s.startMs) && Daily.isNumber(s.endMs)
                && s.endMs > s.startMs && stageKey(s.stage) !== "") {
            start = Math.min(start, s.startMs)
            end = Math.max(end, s.endMs)
        }
    }
    if (isFinite(start) && end > start)
        return { "startMs": start, "endMs": end }
    return { "startMs": Daily.number(d.night.startMs, 0),
             "endMs": Daily.number(d.night.endMs, 0) }
}

// The phase bar of a strip: in time order when the night has a timeline,
// else the phases side by side by how long each lasted.
function proportionalRuns(deep, light, rem, awake) {
    var parts = [["light", light], ["deep", deep], ["rem", rem],
                 ["awake", awake]]
    var total = 0
    for (var i = 0; i < parts.length; i++)
        total += Math.max(0, Daily.number(parts[i][1], 0))
    var runs = []
    var at = 0
    for (var j = 0; total > 0 && j < parts.length; j++) {
        var share = Math.max(0, Daily.number(parts[j][1], 0)) / total
        if (share > 0) {
            runs.push({ "from": at, "to": at + share, "stage": parts[j][0] })
            at += share
        }
    }
    return runs
}

function stripBar(runs) {
    var segments = []
    for (var i = 0; i < runs.length; i++)
        segments.push({ "from": runs[i].from, "to": runs[i].to,
                        "color": "stage:" + runs[i].stage, "thick": true })
    return { "track": false, "gaps": true, "marker": -1,
             "segments": segments }
}

// A sensor that does not tell REM from light sleep reports none at all; then
// the phase is left out instead of shown as 0 minutes.
function phaseLegend(deep, light, rem, awake) {
    var list = [
        { "label": stageLabels.deep, "value": minutes(deep),
          "color": "stage:deep" },
        { "label": stageLabels.light, "value": minutes(light),
          "color": "stage:light" }
    ]
    if (Daily.number(rem, 0) > 0)
        list.push({ "label": stageLabels.rem, "value": minutes(rem),
                    "color": "stage:rem" })
    list.push({ "label": stageLabels.awake, "value": minutes(awake),
                "color": "stage:awake" })
    return list
}

// ---- 1: the night ---------------------------------------------------------

function nightPage(d, ctx) {
    var n = d.night
    var runs = d.hasTimeline
        ? phaseColumns(d.timeline, nightSpan(d).startMs, nightSpan(d).endMs,
                       columns)
        : []
    if (runs.length === 0)
        runs = proportionalRuns(n.deepMin, n.lightMin, n.remMin, n.awakeMin)
    var scored = Daily.isNumber(n.score) && n.score >= 0
    var label = scored
        ? "Score " + Math.round(n.score)
          + (n.scoreLabel ? " \u00b7 " + n.scoreLabel : "")
        : ""
    var span = nightSpan(d)
    var older = GlanceData.olderNightText(span.endMs, ctx.nowMs)
    return M.page("night", accent,
                  older ? "SLEEP \u00b7 " + older.toUpperCase() : "SLEEP",
                  M.header(minutes(n.totalMin), "", label,
                           n.restfulnessLabel || ""),
                  M.strip(stripBar(runs),
                          phaseLegend(n.deepMin, n.lightMin, n.remMin,
                                      n.awakeMin),
                          { "minRows": 3 }),
                  timeSpan(span.startMs, span.endMs, !!ctx.use12h))
}

// ---- 2: the phases against the clock -------------------------------------

// Whole hours inside the night, thinned to at most maxClockLabels, as
// [{at (0..1), text}].
function clockLabels(startMs, endMs, use12h) {
    var marks = []
    var first = new Date(startMs)
    first.setMinutes(0, 0, 0)
    for (var t = first.getTime() + 3600000; t < endMs; t += 3600000)
        marks.push(t)
    var step = Math.max(1, Math.ceil(marks.length / maxClockLabels))
    var labels = []
    for (var i = 0; i < marks.length; i += step) {
        labels.push({ "at": (marks[i] - startMs) / (endMs - startMs),
                      "text": M.hourLabel(marks[i], use12h) })
    }
    return labels
}

function phasesPage(d, ctx) {
    var span = nightSpan(d)
    var runs = d.hasTimeline
        ? phaseColumns(d.timeline, span.startMs, span.endMs, columns)
        : []
    if (runs.length < 2)
        return M.emptyPage("phases", accent, "SLEEP PHASES",
                           "No phase chart for this night",
                           "The watch recorded the totals only")
    var hasRem = runs.some(function (r) { return r.stage === "rem" })
    var rows = rowOrder.filter(function (stage) {
        return stage !== "rem" || hasRem
    })
    var segments = []
    for (var i = 0; i < runs.length; i++) {
        segments.push({ "from": runs[i].from, "to": runs[i].to,
                        "color": "stage:" + runs[i].stage,
                        "row": rows.indexOf(runs[i].stage) })
    }
    var body = {
        "kind": "hypnogram",
        "rows": rows.length,
        "segments": segments,
        "legend": rows.map(function (stage) {
            return { "label": stageLabels[stage], "color": "stage:" + stage }
        }),
        "labels": clockLabels(span.startMs, span.endMs, !!ctx.use12h)
    }
    return M.page("phases", accent, "SLEEP PHASES", null, body,
                  timeSpan(span.startMs, span.endMs, !!ctx.use12h))
}

// ---- 3: the average of each phase ------------------------------------------

function averagePage(d, ctx) {
    var a = d.averages
    if (!a || !Daily.isNumber(a.totalMin) || a.totalMin <= 0
            || !Daily.isNumber(a.nights) || a.nights < 1)
        return null
    var runs = proportionalRuns(a.deepMin, a.lightMin, a.remMin, a.awakeMin)
    var nights = Math.round(a.nights)
    return M.page("average", accent, "AVERAGE SLEEP",
                  M.header(minutes(a.totalMin), "",
                           nights === 1 ? "This night only"
                                        : "Average of " + nights + " nights",
                           ""),
                  M.strip(stripBar(runs),
                          phaseLegend(a.deepMin, a.lightMin, a.remMin,
                                      a.awakeMin),
                          { "minRows": 3 }),
                  nights === 1 ? "" : "Last " + nights + " nights")
}

// ---- 4: what the score is made of ----------------------------------------

function componentColor(value) {
    if (value >= 0.8)
        return "green"
    if (value >= 0.5)
        return "orange"
    return "red"
}

function scorePage(d, ctx) {
    var n = d.night
    var list = d.components
    if (!Daily.isNumber(n.score) || n.score < 0 || !list || !list.length)
        return null
    var items = []
    for (var i = 0; i < list.length && items.length < 6; i++) {
        var c = list[i]
        if (!c || !componentLabels[c.id])
            continue
        var known = c.available !== false && Daily.isNumber(c.value)
        if (c.id === "rem" && !known)
            continue
        var percent = known ? Math.round(Math.max(0, Math.min(1, c.value))
                                         * 100) : 0
        items.push({ "label": componentLabels[c.id], "value": percent,
                     "text": known ? String(percent) : "--",
                     "color": known ? componentColor(c.value) : "grey" })
    }
    if (items.length === 0)
        return null
    return M.page("score", accent, "SLEEP SCORE",
                  M.header(String(Math.round(n.score)), "/ 100",
                           n.scoreLabel || "", ""),
                  M.bars(items, { "max": 100, "showValues": true }),
                  "Bolide Sleep Score v1")
}

// All pages of the detail. Without a night there is one page that says so.
function build(ctx) {
    var d = detailOf(ctx)
    if (!d)
        return [M.emptyPage("night", accent, "SLEEP", "No sleep yet",
                            "Wear the watch to bed to record your sleep")]
    var pages = [nightPage(d, ctx), phasesPage(d, ctx)]
    var average = averagePage(d, ctx)
    if (average)
        pages.push(average)
    var score = scorePage(d, ctx)
    if (score)
        pages.push(score)
    return pages
}
