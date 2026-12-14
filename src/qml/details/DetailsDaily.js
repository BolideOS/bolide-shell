/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsDaily.js: what the day-by-day details (steps, heart rate, sleep,
 * calories; GLANCE_DETAILS.md) share: a week of day bars with a goal line,
 * a cumulative line that carries over quiet hours, the distance units and a
 * short number text. Pure data in, page parts out; no QML, no clock.
 *
 * BSD License — see project root for full text.
 */

.pragma library
.import "../GlanceData.js" as GlanceData
.import "DetailModel.js" as M

var kmPerMile = 1.609344
var feetPerMetre = 3.280839895

function isNumber(value) {
    return M.isNumber(value)
}

function number(value, fallback) {
    return isNumber(value) ? value : fallback
}

// 10054 -> "10,054".
function count(value) {
    return GlanceData.formatNumber(Math.round(number(value, 0)))
}

// One letter for the day, like the reference's M T W T F S S.
function dayInitial(ms) {
    return M.weekdayName(ms).charAt(0)
}

// A week (or fewer days) as the "bars" body: `days` are the published
// entries ({t, ...}), `valueOf(day)` the number drawn, `colorOf(day)` the
// colour key. A day without a number draws no bar value (a hairline).
function weekBars(days, valueOf, colorOf, goal) {
    var items = []
    for (var i = 0; i < days.length; i++) {
        var v = valueOf(days[i])
        items.push({ "label": dayInitial(days[i].t),
                     "value": isNumber(v) && v > 0 ? v : 0,
                     "color": colorOf(days[i]) })
    }
    return M.bars(items, { "goal": number(goal, 0) })
}

function validDays(list, size) {
    var out = []
    if (!list || !list.length)
        return out
    for (var i = 0; i < list.length && out.length < size; i++) {
        if (list[i] && isNumber(list[i].t) && list[i].t > 0)
            out.push(list[i])
    }
    return out
}

// The cumulative total per hour for a line: an hour with no data carries the
// total before it (a quiet hour adds nothing), or starts again from zero on
// a new local day; hours before the first reading stay empty (null).
function cumulativePoints(hours) {
    var points = []
    var last = null
    var lastDay = -1
    for (var i = 0; i < hours.length; i++) {
        var day = new Date(hours[i].t).getDate()
        if (isNumber(hours[i].total)) {
            last = hours[i].total
        } else if (last !== null && day !== lastDay) {
            last = 0
        }
        lastDay = day
        points.push(last)
    }
    return points
}

// Hour labels for a line chart, one in `every` so they do not collide.
function hourLabels(hours, every, use12h) {
    var labels = []
    for (var i = 0; i < hours.length; i++) {
        labels.push(i % every === (hours.length - 1) % every
                    ? M.hourLabel(hours[i].t, use12h) : "")
    }
    return labels
}

function distanceValue(metres, miles, decimals) {
    var v = miles ? metres / (kmPerMile * 1000) : metres / 1000
    return v.toFixed(decimals)
}

function distanceUnit(miles) {
    return miles ? "mi" : "km"
}

function daysWith(list, test) {
    var n = 0
    for (var i = 0; i < list.length; i++) {
        if (test(list[i]))
            n++
    }
    return n
}
