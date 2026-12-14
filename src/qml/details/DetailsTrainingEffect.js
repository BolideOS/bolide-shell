/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsTrainingEffect.js: the pages of the Training Effect detail
 * (GLANCE_DETAILS.md), which pages vertically:
 *
 *   1  Aerobic     the aerobic score of the last workout, 0-5, on the six
 *                  Training Effect bands (No benefit ... Overreaching)
 *   2  Anaerobic   the same for the anaerobic score
 *   3  Workout     what the scores were computed from: the workout, its
 *                  duration, its Banister load and the time spent at high
 *                  intensity
 *
 * Fitness computes the scores (GlanceInsights::trainingEffectDetail, an open
 * EPOC/TRIMP-based approximation of the Firstbeat scale, not their model; see
 * GLANCE_DETAILS.md) and publishes them as `record.detail` of the
 * "training-effect" glance ("training effect detail v1"):
 *   { v: 1, available, reason?, workoutStartMs, workoutName, workoutType,
 *     durationSec, aerobic, anaerobic, trimp, minutesAbove85,
 *     minutesAbove90, ageHours }
 * Additive: unknown fields are ignored. The band names come from the
 * catalogue (the same table the glance uses), so the glance and the detail
 * always agree.
 *
 * Pure data in, pages out; no QML, no clock (nowMs is passed in).
 *
 * BSD License — see project root for full text.
 */

.pragma library
.import "../GlanceData.js" as GlanceData
.import "../GlanceCatalog.js" as Catalog
.import "DetailModel.js" as M

var contractVersion = 1
var accent = "training-effect"

function isNumber(value) {
    return M.isNumber(value)
}

function detailOf(ctx) {
    var d = ctx && ctx.detail && typeof ctx.detail === "object"
        ? ctx.detail : null
    return d && d.v === contractVersion && d.available !== false ? d : null
}

// One decimal, the way the scale is written ("3.4").
function scoreText(score) {
    return (Math.round(score * 10) / 10).toFixed(1)
}

function rangeText(bands, i) {
    var lo = bands[i].lo
    if (i === bands.length - 1)
        return lo + "+"
    return lo + "\u2013" + bands[i].hi
}

function when(d, ctx) {
    if (!isNumber(d.workoutStartMs) || d.workoutStartMs <= 0)
        return ""
    return M.dayLabel(d.workoutStartMs, ctx.nowMs) + " "
        + GlanceData.formatTime(d.workoutStartMs, !!ctx.use12h)
}

function workoutName(d) {
    return d.workoutName ? String(d.workoutName)
                         : (d.workoutType ? String(d.workoutType) : "Workout")
}

function scorePage(id, caption, score, d, ctx) {
    var bands = Catalog.trainingEffectBands
    var rounded = Math.round(score * 10) / 10
    var legend = []
    for (var i = 0; i < bands.length; i++)
        legend.push({ "label": bands[i].label, "value": rangeText(bands, i),
                      "color": bands[i].color })
    var band = GlanceData.bandIndex(bands, rounded)
    var label = bands[band].label
    return M.page(id, accent, caption,
                  M.header(scoreText(score), "", label,
                           workoutName(d) + " \u00b7 " + when(d, ctx)),
                  M.strip(M.bandBar(bands, rounded), legend,
                          { "minRows": 3, "focus": band }), "")
}

function minutesText(minutes) {
    return isNumber(minutes) ? Math.round(minutes) + " min" : "--"
}

function workoutPage(d, ctx) {
    var rows = [
        { "label": workoutName(d), "sub": when(d, ctx),
          "value": isNumber(d.durationSec) && d.durationSec > 0
                   ? M.clockText(d.durationSec) : "--",
          "icon": "ios-fitness-outline", "color": accent },
        { "label": "Training load",
          "sub": "Banister TRIMP",
          "value": isNumber(d.trimp) ? String(Math.round(d.trimp)) : "--",
          "icon": "ios-pulse-outline", "color": "purple" },
        { "label": "Above 85% max HR",
          "sub": "Aerobic peak",
          "value": minutesText(d.minutesAbove85),
          "icon": "ios-heart-outline", "color": "orange" },
        { "label": "Above 90% max HR",
          "sub": "Anaerobic work",
          "value": minutesText(d.minutesAbove90),
          "icon": "ios-flash-outline", "color": "red" }
    ]
    return M.page("workout", accent, "LAST WORKOUT", null, M.rows(rows),
                  "")
}

// All pages of the detail. Without a scored workout there is one page that
// says so.
function build(ctx) {
    var d = detailOf(ctx)
    if (!d || !isNumber(d.aerobic) || !isNumber(d.anaerobic)) {
        var raw = ctx && ctx.detail ? ctx.detail : null
        var hint = raw && raw.reason === "no-hr"
            ? "Wear the watch during a workout"
            : "Record a workout with heart rate"
        return [M.emptyPage("aerobic", accent, "TRAINING EFFECT",
                            "No training effect yet", hint)]
    }
    return [scorePage("aerobic", "AEROBIC", d.aerobic, d, ctx),
            scorePage("anaerobic", "ANAEROBIC", d.anaerobic, d, ctx),
            workoutPage(d, ctx)]
}
