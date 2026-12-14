/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsEndurance.js: the pages of the Endurance detail
 * (GLANCE_DETAILS.md). Endurance is the predicted time of the user's
 * latest hike course, compared with the time that hike actually took:
 *
 *   1  Predicted   the time the fitness model gives for the last hike's
 *                  course today, the difference to the previous time, and
 *                  the course and fitness behind it
 *   2  Last hikes  the shared "last hikes" page (DetailsHikes.js): each
 *                  earlier hike, what the model predicted for it, and the
 *                  difference
 *
 * Fitness computes the numbers (GlanceInsights::enduranceDetail: Naismith's
 * rule with Langmuir's descent correction, scaled by the current VO2 max;
 * see GLANCE_DETAILS.md) and publishes them as `record.detail` of the
 * "endurance" glance ("endurance detail v1"):
 *   { v: 1, available, reason?, course: { t, name, distanceM, ascentM },
 *     predictedSec, previousSec, deltaSec (negative = faster), vo2,
 *     hikes: [ ...DetailsHikes rows ] }
 * Additive: unknown fields are ignored.
 *
 * Pure data in, pages out; no QML, no clock (nowMs is passed in).
 *
 * BSD License — see project root for full text.
 */

.pragma library
.import "DetailModel.js" as M
.import "DetailsHikes.js" as Hikes

var contractVersion = 1
var accent = "endurance"

function isNumber(value) {
    return M.isNumber(value)
}

function detailOf(ctx) {
    var d = ctx && ctx.detail && typeof ctx.detail === "object"
        ? ctx.detail : null
    return d && d.v === contractVersion && d.available !== false ? d : null
}

function courseText(course, ctx) {
    if (!course)
        return "--"
    var text = Hikes.distanceText(course.distanceM, !!ctx.miles)
    if (isNumber(course.ascentM) && course.ascentM > 0) {
        var up = ctx.miles ? course.ascentM * 3.28084 : course.ascentM
        text += " \u00b7 +" + Math.round(up) + (ctx.miles ? " ft" : " m")
    }
    return text
}

function predictedPage(d, ctx) {
    var course = d.course || null
    // The difference is the point of the page, so it is the label (the
    // header drops its sub line when the three rows need the room).
    var label = isNumber(d.deltaSec)
        ? Hikes.deltaText(d.deltaSec) + " vs last" : "Predicted"
    var rows = [
        { "label": "Course", "sub": course && course.t
                  ? M.dateText(course.t) : "",
          "value": courseText(course, ctx),
          "icon": "ios-trail-sign-outline", "color": accent },
        { "label": "Last time", "sub": "On that hike",
          "value": isNumber(d.previousSec) ? M.clockText(d.previousSec) : "--",
          "icon": "ios-time-outline", "color": "blue" },
        { "label": "Fitness", "sub": "VO2 max",
          "value": isNumber(d.vo2) && d.vo2 > 0
                   ? String(Math.round(d.vo2 * 10) / 10) : "--",
          "icon": "ios-pulse-outline", "color": "purple" }
    ]
    return M.page("predicted", accent, "PREDICTED TIME",
                  M.header(M.clockText(d.predictedSec), "", label, ""),
                  M.rows(rows), "")
}

// All pages of the detail. Without a hike (or a fitness estimate) there is
// one page that says so.
function build(ctx) {
    var d = detailOf(ctx)
    if (!d || !isNumber(d.predictedSec) || d.predictedSec <= 0) {
        var raw = ctx && ctx.detail ? ctx.detail : null
        var noVo2 = raw && raw.reason === "no-vo2"
        return [M.emptyPage("predicted", accent, "ENDURANCE",
                            noVo2 ? "No fitness estimate yet"
                                  : "No hikes yet",
                            noVo2 ? "Record a run or hike with heart rate"
                                  : "Record a hike to get a prediction")]
    }
    var context = ctx || {}
    return [predictedPage(d, context),
            Hikes.page(d.hikes, context, "hikes", accent)]
}
