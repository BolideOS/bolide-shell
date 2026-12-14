/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsCalories.js: the pages of the Calories detail (GLANCE_DETAILS.md),
 * which pages vertically like the Garmin reference:
 *
 *   1  Today   the energy burnt so far, big, split into ACTIVE and REST,
 *              with the PROJECTED TOTAL for the whole day on a bar that
 *              shows how far through it the day's energy is
 *   2  Week    the average ACTIVE energy of the week and each day's active
 *              energy as a bar
 *
 * Fitness computes everything (GlanceDaily::caloriesDetail): rest energy is
 * the basal rate (Mifflin-St Jeor 1990, or Katch-McArdle when a body-fat
 * percentage is known) prorated through the day, active energy comes from
 * the recorded workouts and the steps they do not cover (Keytel 2005 for
 * heart-rate workouts, ACSM walking for steps), and the projection adds the
 * rest of the day's basal energy to the usual active energy; formulas and
 * sources in GLANCE_DETAILS.md. The result is published as `record.detail`
 * of the "calories" glance ("calories detail v1"); this file only lays it
 * out:
 *   { v: 1, available, reason?,
 *     today: { total, rest, active, projectedTotal, projectedActive, bmr,
 *              bmrFormula },
 *     week: [{ t, active }],            oldest first, 7 days, last = today
 *     weekAvgActive, typicalActive?, assumedProfile? }
 * Additive: unknown fields are ignored and a missing field empties its page.
 *
 * Pure data in, pages out; no QML, no clock (nowMs is passed in).
 *
 * BSD License — see project root for full text.
 */

.pragma library
.import "DetailModel.js" as M
.import "DetailsDaily.js" as Daily

var contractVersion = 1
var accent = "calories"
var activeColor = "orange"
var restColor = "blue"

var formulaNames = {
    "mifflin-st-jeor": "Mifflin-St Jeor",
    "katch-mcardle": "Katch-McArdle"
}

function detailOf(ctx) {
    var d = ctx && ctx.detail && typeof ctx.detail === "object"
        ? ctx.detail : null
    return d && d.v === contractVersion && d.available !== false
           && d.today && Daily.isNumber(d.today.total) ? d : null
}

function energy(value) {
    return Daily.isNumber(value) ? Daily.count(value) : "--"
}

// ---- 1: today ------------------------------------------------------------

// The bar fills to the share of the projected day already burnt.
function dayBar(t) {
    var projected = Daily.number(t.projectedTotal, 0)
    var share = projected > 0 ? Math.min(1, Math.max(0, t.total / projected)) : 0
    return { "track": true, "gaps": false, "marker": -1,
             "segments": [{ "from": 0, "to": share, "color": accent,
                            "thick": true }] }
}

function todayPage(d, ctx) {
    var t = d.today
    var formula = formulaNames[t.bmrFormula] || ""
    var head = M.header(Daily.count(t.total), "kcal", "Burnt so far",
                        formula ? "Rest by " + formula : "")
    var legend = [
        { "label": "Active", "value": energy(t.active), "color": activeColor },
        { "label": "Rest", "value": energy(t.rest), "color": restColor },
        { "label": "Projected total", "value": energy(t.projectedTotal),
          "color": accent }
    ]
    return M.page("today", accent, "CALORIES", head,
                  M.strip(dayBar(t), legend),
                  d.assumedProfile === true
                      ? "Average profile used" : "Estimate for today")
}

// ---- 2: week -------------------------------------------------------------

function weekPage(d, ctx) {
    var days = Daily.validDays(d.week, 7)
    if (days.length === 0)
        return null
    var head = M.header(energy(d.weekAvgActive), "avg", "Active calories",
                        "kcal a day, last 7 days")
    return M.page("week", accent, "THIS WEEK", head,
                  Daily.weekBars(days,
                      function(day) { return day.active },
                      function(day) { return activeColor }, 0),
                  "Workouts and walking")
}

// All pages of the detail. Without an estimate there is one page that says
// so.
function build(ctx) {
    var d = detailOf(ctx)
    if (!d)
        return [M.emptyPage("today", accent, "CALORIES",
                            "No calories yet",
                            "Wear the watch to estimate your energy")]
    var pages = [todayPage(d, ctx)]
    var week = weekPage(d, ctx)
    if (week)
        pages.push(week)
    return pages
}
