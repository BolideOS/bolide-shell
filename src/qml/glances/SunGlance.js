/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * SunGlance.js: what the Sun glance shows: the time to the next sunrise or
 * sunset, today's sunrise and sunset and how far through the daylight it is.
 * Pure data in, data out; the clock and the location are arguments. The sun
 * comes from Solar.js (NOAA / Meeus), so no network and no sensor is used.
 *
 * Location contract (dconf, read by GlanceSourceSun.qml and SunDetail.qml,
 * written by TownPicker.qml, which also keeps the town's name and region):
 *   /org/bolideos/location/latitude      degrees north, 1000 = not set
 *   /org/bolideos/location/longitude     degrees east,  1000 = not set
 *   /org/bolideos/location/elevation-m   observer height above the horizon
 *   /org/bolideos/location/horizon-deg   skyline angle of the surrounding
 *                                        terrain, 0 = open horizon
 * When horizon-deg is set the glance shows the sun going behind the terrain,
 * which is what matters in the mountains (see Solar.mountainDarkness).
 *
 * summary = { state: "ready" | "nolocation" | "noevent",
 *             kind: "sunrise" | "sunset", nextMs, untilMs,
 *             sunriseMs, sunsetMs, progress (0 to 1), skyline }
 * "noevent" means no sunrise or sunset to show (polar day or night, or the
 * Sun never clears the skyline); `up` then says whether it is up all day.
 *
 * BSD License - see project root for full text.
 */

.pragma library
.import "Solar.js" as Solar

var notSet = 1000

function validLocation(lat, lon) {
    return typeof lat === "number" && typeof lon === "number"
        && isFinite(lat) && isFinite(lon)
        && Math.abs(lat) <= 90 && Math.abs(lon) <= 180
}

// The sunrise and sunset of the local day starting at `dayStartMs`: the Sun
// crossing the effective horizon, which is the open horizon (lowered a
// little by the observer's height) or, with a skyline angle set, the terrain
// (null when the Sun does not cross it).
function dayTimes(dayStartMs, loc) {
    var sky = Solar.mountainDarkness(dayStartMs, loc.lat, loc.lon, {
        "observerElevationM": loc.elevationM,
        "skylineDeg": loc.horizonDeg
    })
    return {
        "sunrise": sky.terrainSunrise,
        "sunset": sky.terrainSunset,
        "state": sky.state
    }
}

// loc = { lat, lon, elevationM, horizonDeg }
function summary(nowMs, loc) {
    if (!loc || !validLocation(loc.lat, loc.lon))
        return { "state": "nolocation" }
    var dayStart = Solar.localDayStartMs(nowMs)
    var today = dayTimes(dayStart, loc)
    var skyline = loc.horizonDeg > 0
    if (today.sunrise === null || today.sunset === null
            || today.sunset <= today.sunrise)
        return { "state": "noevent", "skyline": skyline,
                 "up": today.state === "alwaysAbove" }

    var kind
    var nextMs
    var times = today
    if (nowMs < today.sunrise) {
        kind = "sunrise"
        nextMs = today.sunrise
    } else if (nowMs < today.sunset) {
        kind = "sunset"
        nextMs = today.sunset
    } else {
        // After sunset: the next sunrise, and the day it begins, is tomorrow.
        var tomorrow = dayTimes(Solar.addDays(dayStart, 1), loc)
        if (tomorrow.sunrise === null || tomorrow.sunset === null
                || tomorrow.sunset <= tomorrow.sunrise)
            return { "state": "noevent", "skyline": skyline,
                     "up": tomorrow.state === "alwaysAbove" }
        kind = "sunrise"
        nextMs = tomorrow.sunrise
        times = tomorrow
    }
    var span = today.sunset - today.sunrise
    var progress = Math.max(0, Math.min(1, (nowMs - today.sunrise) / span))
    return {
        "state": "ready", "kind": kind, "nextMs": nextMs,
        "untilMs": nextMs - nowMs,
        "sunriseMs": times.sunrise, "sunsetMs": times.sunset,
        "progress": progress, "skyline": skyline
    }
}
