/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsSteps.js: the pages of the Steps detail (GLANCE_DETAILS.md), which
 * pages vertically like the Garmin reference:
 *
 *   1  Today      the steps so far against the goal, big, and the running
 *                 total over the last 12 hours
 *   2  Week       the average of the week, and the steps of each day as a
 *                 bar (green when the goal was met), with the goal line
 *   3  Distance   the average distance of the week and each day's distance
 *                 (estimated from the stride length, or the GPS distance of
 *                 a recorded walk, run or hike)
 *
 * Fitness computes everything (GlanceDaily::stepsDetail: the adaptive goal,
 * the stride length from height, 0.413 x height, Hatano 1993; formulas and
 * sources in GLANCE_DETAILS.md) and publishes it as `record.detail` of the
 * "steps" glance ("steps detail v1"); this file only lays it out:
 *   { v: 1, available, reason?,
 *     today: { steps, goal, goalSource, progress, updatedMs? },
 *     last12h: [{ t, steps?, total? }],            oldest first, 12 hours
 *     week: [{ t, steps, goal, goalMet }],         oldest first, 7 days
 *     weekAvgSteps,
 *     distanceWeek: [{ t, meters, source }],       source gps|mixed|stride
 *     weekAvgDistanceM, strideM, strideSource }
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
var accent = "steps"
var chartHours = 12
var labelEvery = 3

function detailOf(ctx) {
    var d = ctx && ctx.detail && typeof ctx.detail === "object"
        ? ctx.detail : null
    return d && d.v === contractVersion && d.available !== false
           && d.today && Daily.isNumber(d.today.steps) ? d : null
}

function goalNote(source) {
    if (source === "user")
        return "Your daily goal"
    if (source === "adaptive")
        return "Goal follows your week"
    return "Recommended daily steps"
}

// ---- 1: today ------------------------------------------------------------

function todayPage(d, ctx) {
    var t = d.today
    var hours = Daily.validDays(d.last12h, chartHours)
    var points = Daily.cumulativePoints(hours)
    var drawn = 0
    for (var i = 0; i < points.length; i++) {
        if (points[i] !== null)
            drawn++
    }
    var body = drawn >= 2
        ? M.trend(points, { "labels": Daily.hourLabels(hours, labelEvery,
                                                       !!ctx.use12h),
                            "color": accent, "min": 0 })
        : M.textBody("No steps counted in the last 12 hours",
                     "Wear the watch to count your steps")
    var head = M.header(Daily.count(t.steps), "",
                        Daily.isNumber(t.goal) && t.goal > 0
                            ? "/ " + Daily.count(t.goal) : "",
                        goalNote(t.goalSource))
    return M.page("today", accent, "STEPS", head, body, "Last 12 hours")
}

// ---- 2: week -------------------------------------------------------------

function weekPage(d, ctx) {
    var days = Daily.validDays(d.week, 7)
    if (days.length === 0)
        return null
    var met = Daily.daysWith(days, function(day) {
        return day.goalMet === true
    })
    var goal = d.today.goal
    var head = M.header(Daily.count(d.weekAvgSteps), "avg", "Steps",
                        met + (met === 1 ? " day" : " days") + " at goal")
    return M.page("week", accent, "THIS WEEK", head,
                  Daily.weekBars(days,
                      function(day) { return day.steps },
                      function(day) { return day.goalMet === true
                                             ? "green" : accent },
                      goal),
                  "Goal " + Daily.count(goal))
}

// ---- 3: distance ---------------------------------------------------------

function distanceFooter(d, miles) {
    var stride = ""
    if (Daily.isNumber(d.strideM) && d.strideM > 0) {
        stride = "Stride " + (miles ? (d.strideM * Daily.feetPerMetre).toFixed(1)
                                      + " ft"
                                    : d.strideM.toFixed(2) + " m")
    }
    var gps = false
    var list = d.distanceWeek || []
    for (var i = 0; i < list.length; i++) {
        if (list[i] && (list[i].source === "gps" || list[i].source === "mixed"))
            gps = true
    }
    return (stride ? stride + " from your height" : "Estimated from steps")
           + (gps ? ", GPS where recorded" : "")
}

function distancePage(d, ctx) {
    var days = Daily.validDays(d.distanceWeek, 7)
    if (days.length === 0)
        return null
    var miles = !!ctx.miles
    var head = M.header(Daily.distanceValue(Daily.number(d.weekAvgDistanceM, 0),
                                            miles, 1),
                        Daily.distanceUnit(miles) + " avg", "Distance",
                        "Estimated, last 7 days")
    var distanceColor = "distance"
    return M.page("distance", "distance", "THIS WEEK", head,
                  Daily.weekBars(days,
                      function(day) { return day.meters },
                      function(day) { return distanceColor }, 0),
                  distanceFooter(d, miles))
}

// All pages of the detail. Without steps there is one page that says so.
function build(ctx) {
    var d = detailOf(ctx)
    if (!d)
        return [M.emptyPage("steps", accent, "STEPS", "No steps yet",
                            "Wear the watch to count your steps")]
    var pages = [todayPage(d, ctx)]
    var week = weekPage(d, ctx)
    if (week)
        pages.push(week)
    var distance = distancePage(d, ctx)
    if (distance)
        pages.push(distance)
    return pages
}
