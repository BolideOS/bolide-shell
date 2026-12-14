/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsVo2.js: the pages of the VO2 Max detail (GLANCE_DETAILS.md), which
 * pages sideways like the Garmin reference: swipe left for the next page.
 *
 *   1  VO2 max          big value, fitness rating, when it was last updated,
 *                       the six rating bands for the person's age and sex
 *   2-5 5K, 10K, Half, Marathon   the synthetic race prediction (big time)
 *                       with its trend over the last four weeks
 *   6  Last hikes       the previous five hikes against what the VO2 max
 *                       predicted for them (DetailsHikes.js)
 *
 * Fitness computes everything and publishes it as `record.detail` of the
 * "vo2max" glance ("VO2 detail v1", GlanceInsights::vo2Detail); this file
 * only lays it out:
 *   { v: 1, available, reason?,
 *     vo2: { value, updatedMs, basisType, basisStartMs, stale, ratingId,
 *            ratingLabel, bands: [{id, label, lo, hi}] },
 *     week: [{ t, value? }],
 *     predictions: { vdot, races: [{id, label, meters, sec}],
 *                    trend: { "<race id>": [{ t, sec }] } },
 *     hikes: [{ t, name, distanceM, ascentM, durationSec, predictedSec,
 *               deltaSec }] }
 * Additive: unknown fields are ignored, a missing field empties its page.
 *
 * Pure data in, pages out; no QML, no clock (nowMs is passed in).
 *
 * BSD License — see project root for full text.
 */

.pragma library
.import "../GlanceData.js" as GlanceData
.import "../GlanceCatalog.js" as Catalog
.import "DetailModel.js" as M
.import "DetailsHikes.js" as Hikes

var contractVersion = 1
var weekMs = 7 * 86400000
var trendWeeks = 4
var accent = "vo2max"

function isNumber(value) {
    return M.isNumber(value)
}

function detailOf(ctx) {
    var d = ctx && ctx.detail && typeof ctx.detail === "object"
        ? ctx.detail : null
    return d && d.v === contractVersion && d.available !== false ? d : null
}

function vo2Of(d) {
    var v = d && d.vo2 ? d.vo2 : null
    return v && isNumber(v.value) && v.value > 0 ? v : null
}

// The six bands in the GlanceData format: the person's ranges from the
// record, the colours of the catalogue. Falls back to the catalogue's own
// ranges when the record has none (or a different count).
function bandsOf(vo2) {
    var base = Catalog.vo2maxBands
    var own = vo2 && vo2.bands ? vo2.bands : []
    if (own.length !== base.length)
        return base
    var out = []
    for (var i = 0; i < base.length; i++) {
        if (!isNumber(own[i].lo) || !isNumber(own[i].hi)
                || own[i].hi <= own[i].lo)
            return base
        out.push({ "w": base[i].w, "lo": own[i].lo, "hi": own[i].hi,
                   "color": base[i].color,
                   "label": own[i].label ? String(own[i].label)
                                         : base[i].label })
    }
    return out
}

function rangeText(bands, i) {
    var lo = Math.round(bands[i].lo)
    var hi = Math.round(bands[i].hi)
    if (i === 0)
        return "<" + hi
    if (i === bands.length - 1)
        return lo + "+"
    return lo + "\u2013" + hi
}

function basisText(vo2) {
    if (!vo2.basisType || !isNumber(vo2.basisStartMs))
        return ""
    var kind = String(vo2.basisType)
    var text = "From " + (/^[aeiou]/i.test(kind) ? "an " : "a ") + kind
        + " on " + M.dateText(vo2.basisStartMs)
    return vo2.stale ? text + " (older than 4 weeks)" : text
}

// ---- pages ---------------------------------------------------------------

function vo2Page(d, ctx) {
    var vo2 = vo2Of(d)
    var bands = bandsOf(vo2)
    var legend = []
    for (var i = 0; i < bands.length; i++)
        legend.push({ "label": bands[i].label,
                      "value": rangeText(bands, i),
                      "color": bands[i].color })
    // The band table is reference material: on a short page it shrinks
    // around the band the runner is in, and the number stays.
    var strip = M.strip(M.bandBar(bands, vo2.value), legend,
                        { "minRows": 3,
                          "focus": isNumber(vo2.value)
                                   ? GlanceData.bandIndex(bands, vo2.value)
                                   : 0 })
    return M.page("vo2", accent, "VO2 MAX",
                  M.header(Math.round(vo2.value), "ml/kg/min",
                           vo2.ratingLabel || "",
                           M.updatedText(vo2.updatedMs, ctx.nowMs,
                                         ctx.use12h)),
                  strip, basisText(vo2))
}

function slotOf(nowMs, t) {
    var weeksAgo = Math.round((nowMs - t) / weekMs)
    return weeksAgo >= 0 && weeksAgo < trendWeeks
        ? trendWeeks - 1 - weeksAgo : -1
}

// Four weekly slots, oldest first. A faster time is drawn higher, so an
// improving runner sees the line rise; the labels carry the real times.
function raceTrend(entries, nowMs) {
    var points = []
    var values = []
    var labels = []
    var best = 0
    var i
    for (i = 0; i < trendWeeks; i++) {
        points.push(null)
        values.push("")
        labels.push(M.dateText(nowMs - (trendWeeks - 1 - i) * weekMs))
    }
    // One point per week: the newest prediction of that week.
    var newest = [0, 0, 0, 0]
    var list = entries || []
    for (i = 0; i < list.length; i++) {
        var slot = list[i] && isNumber(list[i].t) ? slotOf(nowMs, list[i].t)
                                                  : -1
        if (slot >= 0 && isNumber(list[i].sec) && list[i].sec > 0
                && list[i].t >= newest[slot]) {
            if (points[slot] === null)
                best++
            newest[slot] = list[i].t
            points[slot] = -list[i].sec
            values[slot] = M.clockText(list[i].sec)
        }
    }
    return { "points": points, "values": values, "labels": labels,
             "count": best }
}

function racePage(race, d, ctx) {
    var vo2 = vo2Of(d)
    var trend = d.predictions && d.predictions.trend
        ? d.predictions.trend[race.id] : null
    var t = raceTrend(trend, ctx.nowMs)
    var head = M.header(M.clockText(race.sec), "", race.label + " prediction",
                        "From VO2 max " + Math.round(vo2.value))
    var body = t.count >= 2
        ? M.trend(t.points, { "labels": t.labels, "values": t.values,
                              "color": accent, "showValues": true })
        : M.textBody("No trend yet",
                     "It needs workouts from at least two different weeks")
    return M.page("race-" + race.id, accent, "RACE PREDICTOR", head, body, "")
}

function validRace(race) {
    return !!race && !!race.id && isNumber(race.sec) && race.sec > 0
}

// All pages of the detail. Without a VO2 max there is one page that says so.
function build(ctx) {
    var d = detailOf(ctx)
    if (!d || !vo2Of(d)) {
        var raw = ctx && ctx.detail ? ctx.detail : null
        var reason = raw && raw.reason === "no-hr" ? "Wear the watch on a run"
            : "Record a run or hike with heart rate"
        return [M.emptyPage("vo2", accent, "VO2 MAX",
                            "No VO2 max yet", reason)]
    }
    var pages = [vo2Page(d, ctx)]
    var races = d.predictions && d.predictions.races
        ? d.predictions.races : []
    for (var i = 0; i < races.length; i++) {
        if (validRace(races[i]))
            pages.push(racePage(races[i], d, ctx))
    }
    pages.push(Hikes.page(d.hikes, ctx, "hikes", accent))
    return pages
}
