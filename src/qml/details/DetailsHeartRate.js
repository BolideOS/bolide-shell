/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsHeartRate.js: the pages of the Heart Rate detail
 * (GLANCE_DETAILS.md), which pages vertically like the Garmin reference:
 *
 *   1  Now    the last measured heart rate, big, with the lowest and highest
 *             of the last 12 hours (and 24 hours) and the same 12-hour graph
 *             as the glance, larger
 *   2  Week   the average resting heart rate of the last 7 days at the top
 *             and each day's resting heart rate as a line
 *
 * Fitness computes everything (GlanceDaily::heartRateDetail: the resting
 * heart rate is the lowest 4-hour rolling average of a day, the way Firstbeat
 * describes it for sparse wrist samples; sources in GLANCE_DETAILS.md) and
 * publishes it as `record.detail` of the "heart-rate" glance
 * ("heart rate detail v1"); this file only lays it out:
 *   { v: 1, available, reason?,
 *     last: { bpm, tMs, ageMin },
 *     last12h: [{ t, avg, min, max }],        oldest first, uneven spacing
 *     min12, max12, min24, max24,
 *     week: [{ t, min?, max?, avg?, resting? }],   oldest first, 7 days
 *     restingAvg7? }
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
var accent = "heart-rate"
var slotMs = 30 * 60 * 1000
var chartSlots = 24
// A label under every sixth slot (every three hours).
var labelEvery = 6

function detailOf(ctx) {
    var d = ctx && ctx.detail && typeof ctx.detail === "object"
        ? ctx.detail : null
    return d && d.v === contractVersion && d.available !== false
           && d.last && Daily.isNumber(d.last.bpm) && d.last.bpm > 0 ? d : null
}

function bpm(value) {
    return Daily.isNumber(value) && value > 0 ? String(Math.round(value)) : ""
}

// "12 min ago", "3 h ago": how old the last reading is.
function ageText(minutes) {
    if (!Daily.isNumber(minutes) || minutes < 0)
        return ""
    var total = Math.round(minutes)
    if (total < 2)
        return "Just now"
    if (total < 60)
        return total + " min ago"
    var hours = Math.floor(total / 60)
    if (hours < 24)
        return hours + " h ago"
    return Math.floor(hours / 24) + " d ago"
}

function range(low, high) {
    return bpm(low) !== "" && bpm(high) !== ""
        ? bpm(low) + "\u2013" + bpm(high) : ""
}

// The last 12 hours as `chartSlots` half-hour slots ending with the one `nowMs`
// is in: the mean of the readings in each slot, null where there is none.
function slotPoints(readings, nowMs) {
    var end = new Date(nowMs)
    end.setMinutes(end.getMinutes() < 30 ? 0 : 30, 0, 0)
    var first = end.getTime() - (chartSlots - 1) * slotMs
    var sums = []
    var counts = []
    for (var s = 0; s < chartSlots; s++) {
        sums.push(0)
        counts.push(0)
    }
    for (var i = 0; readings && i < readings.length; i++) {
        var r = readings[i]
        if (!r || !Daily.isNumber(r.t) || !Daily.isNumber(r.avg) || r.avg <= 0)
            continue
        var slot = Math.floor((r.t - first) / slotMs)
        if (slot < 0 || slot >= chartSlots)
            continue
        sums[slot] += r.avg
        counts[slot]++
    }
    var points = []
    for (var k = 0; k < chartSlots; k++)
        points.push(counts[k] > 0 ? Math.round(sums[k] / counts[k]) : null)
    return { "points": points, "first": first }
}

// The hour under every sixth slot, counted back from the newest one.
function slotLabels(first, use12h) {
    var labels = []
    for (var k = 0; k < chartSlots; k++) {
        labels.push((chartSlots - 1 - k) % labelEvery === 0
                    ? M.hourLabel(first + k * slotMs, use12h) : "")
    }
    return labels
}

// ---- 1: now --------------------------------------------------------------

function nowPage(d, ctx) {
    var chart = slotPoints(d.last12h, ctx.nowMs)
    var drawn = 0
    for (var p = 0; p < chart.points.length; p++) {
        if (chart.points[p] !== null)
            drawn++
    }
    var span12 = range(d.min12, d.max12)
    var span24 = range(d.min24, d.max24)
    var head = M.header(bpm(d.last.bpm), "bpm",
                        span12 !== "" ? "Last 12 h " + span12 : "Last reading",
                        [ageText(d.last.ageMin),
                         span24 !== "" ? "24 h " + span24 : ""]
                            .filter(function(part) { return part !== "" })
                            .join(" \u00b7 "))
    var body = drawn >= 2
        ? M.trend(chart.points,
                  { "labels": slotLabels(chart.first, !!ctx.use12h),
                    "color": accent, "dots": false })
        : M.textBody("Too few readings in the last 12 hours",
                     "The watch measures now and then to save battery")
    return M.page("now", accent, "HEART RATE", head, body,
                  "Last 12 hours")
}

// ---- 2: week -------------------------------------------------------------

function weekPage(d, ctx) {
    var days = Daily.validDays(d.week, 7)
    var resting = []
    var values = []
    var labels = []
    var known = 0
    var low = Infinity
    var high = -Infinity
    var sum = 0
    var avgDays = 0
    for (var i = 0; i < days.length; i++) {
        var day = days[i]
        var rest = Daily.isNumber(day.resting) && day.resting > 0
            ? Math.round(day.resting) : null
        resting.push(rest)
        values.push(rest === null ? "" : String(rest))
        labels.push(Daily.dayInitial(day.t))
        if (rest !== null)
            known++
        if (Daily.isNumber(day.min) && day.min > 0)
            low = Math.min(low, day.min)
        if (Daily.isNumber(day.max) && day.max > 0)
            high = Math.max(high, day.max)
        if (Daily.isNumber(day.avg) && day.avg > 0) {
            sum += day.avg
            avgDays++
        }
    }
    if (known === 0 && avgDays === 0)
        return null
    // Without a resting rate (too few readings) the week's average heart rate
    // leads instead, and says so.
    var restingKnown = Daily.isNumber(d.restingAvg7) && d.restingAvg7 > 0
    var lead = restingKnown ? Math.round(d.restingAvg7)
                            : Math.round(sum / Math.max(1, avgDays))
    var head = M.header(String(lead), "bpm",
                        restingKnown ? "7-day avg. resting" : "7-day average",
                        known + (known === 1 ? " day" : " days")
                            + " with a resting rate")
    var body = known >= 2
        ? M.trend(resting, { "labels": labels, "values": values,
                             "color": accent, "showValues": true })
        : M.textBody("Not enough resting readings yet",
                     "A resting rate needs a few readings over a quiet hour")
    var footer = isFinite(low) && isFinite(high) && high >= low
        ? "Daily resting rate. Week " + bpm(low) + "\u2013" + bpm(high)
        : "Daily resting rate"
    return M.page("week", accent, "LAST 7 DAYS", head, body, footer)
}

// All pages of the detail. Without a reading there is one page that says so.
function build(ctx) {
    var d = detailOf(ctx)
    if (!d)
        return [M.emptyPage("now", accent, "HEART RATE", "No heart rate yet",
                            "Wear the watch to measure your heart rate")]
    var pages = [nowPage(d, ctx)]
    var week = weekPage(d, ctx)
    if (week)
        pages.push(week)
    return pages
}
