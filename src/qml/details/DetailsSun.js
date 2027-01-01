/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsSun.js: the pages of the Sun detail (GLANCE_DETAILS.md): one page
 * per day, a 24-hour dial with the day, the twilights and the night, and the
 * sunrise, sunset and twilight times. Up and down move between days (the
 * pager's day mode), swiping right goes back like every detail.
 *
 * Pure data in, pages out. The Sun comes from Solar.js (NOAA / Meeus
 * algorithms), so no network or sensor is used. The location comes from the
 * keys described in SunGlance.js; without one the page says so.
 *
 * Mountain darkness: with a skyline angle (the elevation of the ridge that
 * blocks the Sun, one angle for all directions) the dial and the times
 * follow the Sun crossing that ridge instead of the flat horizon, and the
 * footer says how much sooner dusk comes. The model and its limits are
 * documented in Solar.mountainDarkness(); the horizon angle is chosen by
 * tapping the page, which steps through the presets below.
 *
 * BSD License — see project root for full text.
 */

.pragma library
.import "../glances/Solar.js" as Solar
.import "../glances/SunGlance.js" as SunGlance
.import "../GlanceData.js" as GlanceData
.import "DetailModel.js" as M

var pastDays = 7
var futureDays = 22
var pageCount = pastDays + futureDays + 1
var initialIndex = pastDays
var tickCount = 96
// Skyline angles (degrees) a tap steps through; 0 is the open horizon.
var horizonPresets = [0, 5, 10, 15, 20, 30]
// Light classes of Solar.lightClass() as GlanceStyle palette keys.
var classColors = ["daylight", "civil", "nautical", "astronomical", "night"]

// The preset after `current` (the first one above it, then back to 0).
function nextHorizon(current) {
    var value = typeof current === "number" && isFinite(current) ? current : 0
    for (var i = 0; i < horizonPresets.length; i++) {
        if (horizonPresets[i] > value)
            return horizonPresets[i]
    }
    return horizonPresets[0]
}

// The ring: one colour per quarter hour, equal neighbours merged. Built from
// the Sun's elevation at the middle of each tick against the thresholds, so
// the ring shows exactly what the times say.
function dialSegments(dayStartMs, dayLengthMs, loc, thresholds) {
    var segments = []
    var last = -1
    for (var k = 0; k < tickCount; k++) {
        var mid = dayStartMs + (k + 0.5) / tickCount * dayLengthMs
        var light = Solar.lightClass(
            Solar.elevationDeg(mid, loc.lat, loc.lon), thresholds)
        if (light === last) {
            segments[segments.length - 1].to = (k + 1) / tickCount
        } else {
            segments.push({ "from": k / tickCount, "to": (k + 1) / tickCount,
                            "color": classColors[light] })
            last = light
        }
    }
    return segments
}

function clock(ms, use12h) {
    return ms === null || ms === undefined
        ? GlanceData.noValueText : GlanceData.formatTime(ms, !!use12h)
}

function emptyPage() {
    return M.withAction(
        M.emptyPage("sun", "sun", "SUN", "No town set", "Tap to choose yours"),
        "town")
}

// Three lines, each with two times side by side: rise and set, then the
// ridge or the twilight. The ring centre says which day it is; the ridge angle
// is in the label of its line because the caption is the first thing a short
// page drops.
function legendRows(sky, th, use12h) {
    var flat = sky.flat
    var rows = []
    // With no ridge the first line is what the glance shows: the sun at the
    // observer's own horizon. With a ridge it is the open horizon.
    var ridge = th.skylineDeg > 0
    rows.push({ "label": "Rise/Set",
                "value": clock(ridge ? flat.sunrise : sky.terrainSunrise, use12h),
                "value2": clock(ridge ? flat.sunset : sky.terrainSunset, use12h),
                "color": "daylight" })
    if (ridge) {
        rows.push({ "label": "Ridge " + Math.round(th.skylineDeg) + "\u00B0",
                    "value": clock(sky.terrainSunrise, use12h),
                    "value2": clock(sky.terrainSunset, use12h),
                    "color": "daylight" })
        rows.push({ "label": "Dawn/Dusk",
                    "value": clock(sky.terrainDawn, use12h),
                    "value2": clock(sky.terrainDusk, use12h),
                    "color": "civil" })
        return rows
    }
    var length = sky.terrainSunrise !== null && sky.terrainSunset !== null
        ? (sky.terrainSunset - sky.terrainSunrise) / 60000
        : (sky.state === "alwaysAbove" ? 24 * 60 : 0)
    rows.push({ "label": "Dawn/Dusk", "value": clock(sky.terrainDawn, use12h),
                "value2": clock(sky.terrainDusk, use12h), "color": "civil" })
    rows.push({ "label": "Day/Noon", "value": GlanceData.durationText(length),
                "value2": clock(flat.solarNoon, use12h), "color": "sun" })
    return rows
}

function footerText(sky, th) {
    if (!(th.skylineDeg > 0))
        return "Open horizon. Tap to add a ridge."
    var head = "Ridge " + Math.round(th.skylineDeg) + "\u00B0"
    var flatDusk = sky.flatDusk
    if (flatDusk === null || sky.terrainDusk === null
            || flatDusk <= sky.terrainDusk)
        return head + ". Tap to change."
    return head + ": dusk " + GlanceData.durationText(
        Math.round((flatDusk - sky.terrainDusk) / 60000)) + " sooner. Tap to change."
}

// ctx: { nowMs, use12h, lat, lon, elevationM, horizonDeg, town }
function dayPage(offset, ctx) {
    if (!SunGlance.validLocation(ctx.lat, ctx.lon))
        return emptyPage()
    var today = Solar.localDayStartMs(ctx.nowMs)
    var dayStart = Solar.addDays(today, offset)
    var nextStart = Solar.addDays(dayStart, 1)
    var dayLengthMs = nextStart - dayStart
    var opts = { "observerElevationM": ctx.elevationM,
                 "skylineDeg": ctx.horizonDeg }
    var th = Solar.horizonThresholds(opts)
    var sky = Solar.mountainDarkness(dayStart, ctx.lat, ctx.lon, opts)
    var loc = { "lat": ctx.lat, "lon": ctx.lon }

    var body = M.dial({
        "segments": dialSegments(dayStart, dayLengthMs, loc, th),
        "marker": offset === 0 ? (ctx.nowMs - dayStart) / dayLengthMs : -1,
        "centre": { "value": M.dayLabel(dayStart, ctx.nowMs),
                    "label": M.dateText(dayStart) },
        "legend": legendRows(sky, th, ctx.use12h),
        "fitLegend": true
    })
    // The ridge is named on the caption: the footer is the first line to go
    // when the page is short of room.
    var caption = ctx.town ? ctx.town.toUpperCase() : "SUN"
    if (th.skylineDeg > 0)
        caption += " \u00B7 RIDGE " + Math.round(th.skylineDeg) + "\u00B0"
    return M.withAction(
        M.page("sun-" + offset, "sun", caption, null, body,
               footerText(sky, th)),
        "horizon")
}

function pageAt(index, ctx) {
    return dayPage(index - pastDays, ctx)
}
