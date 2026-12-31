/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsReadiness.js: the pages of the Readiness detail
 * (GLANCE_DETAILS.md, READINESS_RESEARCH.md), which pages vertically:
 *
 *   1  Readiness   the 5-100 number and its band (Poor ... Prime) on the
 *                  same scale the glance uses, with the morning charge and
 *                  what has been drained since
 *   2  What's in it  the four things the charge is made of (sleep, recovery,
 *                  training load, resting heart rate) and today's drain
 *
 * Fitness computes the number ("Bolide Readiness v1", an open
 * Body-Battery-style estimate: GlanceMetrics::readiness, no HRV because the
 * watches have no beat-to-beat data) and publishes it as `record.detail` of
 * the "readiness" glance ("readiness detail v1"):
 *   { v: 1, available, reason?, score, id, label, charge,
 *     drain: { training, awake },
 *     components: [{ id, weight, value (0..1), available }],
 *     inputs: { sleepScore, recoveryHours?, acwr?, restingDeltaBpm?,
 *               todayTrimp, hoursAwake },
 *     nightEndMs, updatedMs }
 * Additive: unknown fields are ignored. The band names come from the
 * catalogue (the table the glance uses), so glance and detail agree.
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
var accent = "readiness"

function isNumber(value) {
    return M.isNumber(value)
}

function detailOf(ctx) {
    var d = ctx && ctx.detail && typeof ctx.detail === "object"
        ? ctx.detail : null
    return d && d.v === contractVersion && d.available !== false ? d : null
}

function rangeText(bands, i) {
    if (i === bands.length - 1)
        return String(bands[i].lo) + "+"
    return bands[i].lo + "\u2013" + bands[i].hi
}

function points(value) {
    return isNumber(value) ? String(Math.round(value)) : "--"
}

function signed(value) {
    var n = Math.round(value)
    return n > 0 ? "+" + n : (n < 0 ? "\u2212" + (-n) : "0")
}

function componentOf(d, id) {
    var list = d.components instanceof Array ? d.components : []
    for (var i = 0; i < list.length; i++) {
        if (list[i] && list[i].id === id)
            return list[i]
    }
    return null
}

// "85%" of a component that is in the score, "--" for one without data.
function share(c) {
    if (!c || !c.available || !isNumber(c.value))
        return "--"
    return Math.round(Math.max(0, Math.min(1, c.value)) * 100) + "%"
}

function scorePage(d, ctx) {
    var bands = Catalog.readinessBands
    var score = Math.round(d.score)
    var legend = []
    for (var i = 0; i < bands.length; i++)
        legend.push({ "label": bands[i].label, "value": rangeText(bands, i),
                      "color": bands[i].color })
    var label = d.label ? String(d.label)
                        : bands[GlanceData.bandIndex(bands, score)].label
    var drain = d.drain || {}
    var drained = (isNumber(drain.training) ? drain.training : 0)
        + (isNumber(drain.awake) ? drain.awake : 0)
    var sub = isNumber(d.charge)
        ? points(d.charge) + " charge \u2212 " + points(drained) + " used"
        : ""
    return M.page("readiness", accent, "READINESS",
                  M.header(String(score), "", label, sub),
                  M.strip(M.bandBar(bands, score), legend,
                          { "minRows": 3,
                            "focus": GlanceData.bandIndex(bands, score) }),
                  M.updatedText(d.updatedMs, ctx.nowMs, !!ctx.use12h))
}

function driversPage(d, ctx) {
    var inputs = d.inputs || {}
    var drain = d.drain || {}

    var recoverySub = "No workout to recover from"
    if (isNumber(inputs.recoveryHours)) {
        recoverySub = inputs.recoveryHours < 0.5
            ? "Recovered"
            : Math.round(inputs.recoveryHours) + " h to recover"
    }
    var loadSub = isNumber(inputs.acwr)
        ? "Acute : chronic " + (Math.round(inputs.acwr * 100) / 100)
        : "Needs 4 weeks of workouts"
    var restingSub = isNumber(inputs.restingDeltaBpm)
        ? signed(inputs.restingDeltaBpm) + " bpm vs this week"
        : "Needs 3 days of heart rate"
    var drained = (isNumber(drain.training) ? drain.training : 0)
        + (isNumber(drain.awake) ? drain.awake : 0)

    var rows = [
        { "label": "Sleep",
          "sub": isNumber(inputs.sleepScore)
                 ? "Score " + Math.round(inputs.sleepScore) : "",
          "value": share(componentOf(d, "sleep")),
          "icon": "ios-moon-outline", "color": "sleep" },
        { "label": "Recovery", "sub": recoverySub,
          "value": share(componentOf(d, "recovery")),
          "icon": "ios-battery-charging", "color": "green" },
        { "label": "Training load", "sub": loadSub,
          "value": share(componentOf(d, "load")),
          "icon": "ios-pulse-outline", "color": "purple" },
        { "label": "Resting heart rate", "sub": restingSub,
          "value": share(componentOf(d, "resting-hr")),
          "icon": "ios-heart-outline", "color": "red" },
        { "label": "Used today",
          "sub": "Training " + points(drain.training) + " \u00b7 Awake "
                 + points(drain.awake),
          "value": "\u2212" + points(drained),
          "icon": "ios-flash-outline", "color": "orange" }
    ]
    return M.page("drivers", accent, "WHAT'S IN IT", null, M.rows(rows),
                  "")
}

// All pages of the detail. Without a score there is one page that says why.
function build(ctx) {
    var d = detailOf(ctx)
    if (!d || !isNumber(d.score) || d.score <= 0) {
        var raw = ctx && ctx.detail ? ctx.detail : null
        var hint = raw && raw.reason === "stale-sleep"
            ? "Wear the watch overnight to refresh"
            : "Wear the watch while you sleep"
        return [M.emptyPage("readiness", accent, "READINESS",
                            "No readiness yet", hint)]
    }
    return [scorePage(d, ctx), driversPage(d, ctx)]
}
