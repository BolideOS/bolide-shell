/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsHikes.js: the "last hikes" page shared by the VO2 Max detail and
 * the Endurance detail (GLANCE_DETAILS.md). Each row is one earlier hike:
 * what it took, what the fitness model would have predicted for it from the
 * VO2 max at the time, and the difference. Pure data in, rows out.
 *
 * The prediction is made by Fitness (GlanceMetrics::hikeTimeSec: Naismith
 * with Langmuir's descent correction, scaled by the VO2 max); the shell only
 * shows what it is given:
 *   hikes: [{ t (epoch ms), name, distanceM, ascentM, durationSec,
 *             predictedSec, deltaSec }]   newest first, at most five
 *
 * BSD License — see project root for full text.
 */

.pragma library
.import "DetailModel.js" as M

var maxHikes = 5
// A difference below this is reported as on time.
var onTimeSec = 60

// "+4 min", "-12 min", "+1:05 h", "on time"; unknown -> "--".
function deltaText(sec) {
    if (!M.isNumber(sec))
        return "--"
    var size = Math.abs(sec)
    if (size < onTimeSec)
        return "on time"
    var sign = sec < 0 ? "-" : "+"
    if (size < 3600)
        return sign + Math.round(size / 60) + " min"
    var minutes = Math.round(size / 60)
    var h = Math.floor(minutes / 60)
    var m = minutes % 60
    return sign + h + ":" + (m < 10 ? "0" : "") + m + " h"
}

// "8.2 km" or "5.1 mi" from metres.
function distanceText(metres, miles) {
    if (!M.isNumber(metres) || metres < 0)
        return "--"
    var value = miles ? metres / 1609.344 : metres / 1000
    return (Math.round(value * 10) / 10) + (miles ? " mi" : " km")
}

function usable(hike) {
    return !!hike && M.isNumber(hike.t) && M.isNumber(hike.durationSec)
        && hike.durationSec > 0
}

// The rows of the page. Faster than predicted: a green down arrow, slower:
// an orange up arrow, within a minute or unknown: no arrow.
function rows(hikes, ctx) {
    var out = []
    var list = hikes || []
    for (var i = 0; i < list.length && out.length < maxHikes; i++) {
        var h = list[i]
        if (!usable(h))
            continue
        var known = M.isNumber(h.predictedSec) && h.predictedSec > 0
        var delta = known && M.isNumber(h.deltaSec) ? h.deltaSec : NaN
        out.push({
            "label": M.dateText(h.t) + " \u00b7 "
                     + distanceText(h.distanceM, !!(ctx && ctx.miles)),
            "sub": known ? "Predicted " + M.clockText(h.predictedSec)
                           + " \u00b7 " + deltaText(delta)
                         : "No prediction",
            "value": M.clockText(h.durationSec),
            "icon": !M.isNumber(delta) || Math.abs(delta) < onTimeSec
                    ? "" : (delta < 0 ? "ios-arrow-round-down"
                                      : "ios-arrow-round-up"),
            "color": delta < 0 ? "green" : "orange"
        })
    }
    return out
}

function page(hikes, ctx, id, accent) {
    var items = rows(hikes, ctx)
    if (items.length === 0)
        return M.emptyPage(id, accent, "LAST HIKES", "No hikes yet",
                           "Record a hike to compare it with the prediction")
    return M.page(id, accent, "LAST HIKES", null, M.rows(items), "")
}
