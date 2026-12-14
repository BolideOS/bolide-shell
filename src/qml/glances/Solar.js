/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * Solar.js: sun position, rise/set/twilight crossings and a simple
 * "mountain darkness" model, for watch faces and glances that want to know
 * how much daylight is left without a network connection.
 *
 * The maths is the public-domain NOAA "General Solar Position Calculations"
 * low-precision algorithm (as published by NOAA's Global Monitoring
 * Laboratory Solar Calculator, https://gml.noaa.gov/grad/solcalc/), which is
 * itself the low-precision solar-coordinate method of Jean Meeus,
 * "Astronomical Algorithms" (2nd ed.), chapter 25 (the Sun's apparent
 * position) and chapter 15 (rising, transit and setting via the hour
 * angle). Equations are re-derived from those published formulae below;
 * nothing is copied from NOAA's spreadsheet or any other implementation.
 * Accuracy is about the one arc-minute/one time-minute NOAA quote for dates
 * within a couple of centuries of J2000 - plenty for a watch face.
 *
 * All public functions are pure: epoch milliseconds in, epoch milliseconds
 * or plain data out, nothing read from the system except, where documented,
 * the local calendar via the JS Date object. Angles are degrees; latitude is
 * positive north, longitude positive east.
 *
 * BSD License - see project root for full text.
 */

.pragma library

// ---- generic helpers -------------------------------------------------

var DEG2RAD = Math.PI / 180.0
var RAD2DEG = 180.0 / Math.PI
var MS_PER_DAY = 86400000

// The upper limb of the Sun appears to rise/set when its *centre* is this
// far below the geometric horizon: standard atmospheric refraction at the
// horizon (34') plus the Sun's angular semidiameter (16'), i.e. 50' = 0.833
// degrees. This is the constant the NOAA calculator and almanacs use for
// "sunrise"/"sunset"; civil/nautical/astronomical twilight are simply the
// centre crossing -6/-12/-18 degrees, no refraction correction applied.
var SUNRISE_SUNSET_DEG = -0.8333
var CIVIL_TWILIGHT_DEG = -6
var NAUTICAL_TWILIGHT_DEG = -12
var ASTRONOMICAL_TWILIGHT_DEG = -18

function toRad(deg) { return deg * DEG2RAD }
function toDeg(rad) { return rad * RAD2DEG }

// Wraps an angle in degrees into [0, 360).
function norm360(deg) {
    var r = deg % 360.0
    if (r < 0)
        r += 360.0
    return r
}

function clamp(v, lo, hi) {
    return v < lo ? lo : (v > hi ? hi : v)
}

// ---- Sun position (Meeus ch. 25, low-precision "approximate" method) ----

// Julian Day Number for an epoch-ms instant. JD 2440587.5 = 1970-01-01 00:00 UTC.
function julianDay(ms) {
    return ms / MS_PER_DAY + 2440587.5
}

// Returns the Sun's apparent declination (radians) and the equation of time
// (minutes, "apparent minus mean solar time") for the given instant, i.e.
// everything that does not depend on the observer's location. Meeus 25.1-25.9
// for declination; the equation-of-time series is Meeus ch. 28 eq. 28.3
// truncated to the terms NOAA's low-precision calculator keeps.
function sunEquatorialPosition(ms) {
    var jd = julianDay(ms)
    var T = (jd - 2451545.0) / 36525.0 // Julian centuries since J2000.0

    // Geometric mean longitude and mean anomaly of the Sun (deg), Meeus 25.2/25.3.
    var L0 = norm360(280.46646 + T * (36000.76983 + T * 0.0003032))
    var M = 357.52911 + T * (35999.05029 - 0.0001537 * T)
    var Mr = toRad(M)

    // Eccentricity of Earth's orbit, Meeus 25.4.
    var e = 0.016708634 - T * (0.000042037 + 0.0000001267 * T)

    // Equation of the centre, Meeus 25.4, and the true longitude it corrects.
    var C = Math.sin(Mr) * (1.914602 - T * (0.004817 + 0.000014 * T))
          + Math.sin(2 * Mr) * (0.019993 - 0.000101 * T)
          + Math.sin(3 * Mr) * 0.000289
    var trueLongitude = L0 + C

    // Apparent longitude: true longitude corrected for the longitude of the
    // Moon's ascending node (nutation, approximated) and light-time aberration.
    var omega = 125.04 - 1934.136 * T
    var lambda = trueLongitude - 0.00569 - 0.00478 * Math.sin(toRad(omega))
    var lambdaR = toRad(lambda)

    // Mean obliquity of the ecliptic (Meeus 22.2, truncated to T^3) and its
    // nutation correction (Meeus 25.8, approximated via the same omega).
    var eps0 = 23 + (26 + (21.448 - T * (46.815 + T * (0.00059 - T * 0.001813))) / 60) / 60
    var eps = eps0 + 0.00256 * Math.cos(toRad(omega))
    var epsR = toRad(eps)

    // Declination, Meeus 25.7.
    var decl = Math.asin(Math.sin(epsR) * Math.sin(lambdaR))

    // Equation of time (minutes), Meeus 28.3 (y = tan^2(eps/2)).
    var y = Math.tan(epsR / 2.0)
    y = y * y
    var L0r = toRad(L0)
    var eqTime = 4 * toDeg(
        y * Math.sin(2 * L0r)
        - 2 * e * Math.sin(Mr)
        + 4 * e * y * Math.sin(Mr) * Math.cos(2 * L0r)
        - 0.5 * y * y * Math.sin(4 * L0r)
        - 1.25 * e * e * Math.sin(2 * Mr))

    return { decl: decl, eqTimeMin: eqTime, jd: jd }
}

// Elevation (centre, no refraction) and azimuth (clockwise from north) of
// the Sun for one instant and observer. Hour angle from true solar time per
// Meeus ch. 15; zenith/elevation per Meeus 13.6; azimuth per Meeus 13.5
// (converted from south-origin to the north-origin, 0-360 convention NOAA's
// calculator displays).
function sunElevationAzimuth(ms, latDeg, lonDeg) {
    var pos = sunEquatorialPosition(ms)

    // Minutes since UTC midnight of this Julian day, needed to build "true
    // solar time" without ever going through a civil timezone offset: we
    // work entirely in UTC and let longitude (4 minutes per degree) place
    // the observer's solar time.
    var dayFrac = pos.jd + 0.5 - Math.floor(pos.jd + 0.5)
    var minutesUTC = dayFrac * 1440.0

    var trueSolarTime = (minutesUTC + pos.eqTimeMin + 4 * lonDeg) % 1440.0
    if (trueSolarTime < 0)
        trueSolarTime += 1440.0

    var hourAngleDeg = trueSolarTime / 4.0 - 180.0 // noon = 0 deg, range [-180, 180)
    var haR = toRad(hourAngleDeg)
    var latR = toRad(latDeg)

    var cosZenith = Math.sin(latR) * Math.sin(pos.decl)
                  + Math.cos(latR) * Math.cos(pos.decl) * Math.cos(haR)
    cosZenith = clamp(cosZenith, -1, 1)
    var zenith = Math.acos(cosZenith)
    var elevation = 90.0 - toDeg(zenith)

    var sinZenith = Math.sin(zenith)
    var azDenom = Math.cos(latR) * sinZenith
    var azimuth
    if (Math.abs(azDenom) < 1e-6) {
        // Sun at the zenith/nadir (or observer at a pole): azimuth is not
        // meaningful, pick due south/the hour-angle side as a stable default.
        azimuth = 180.0
    } else {
        var cosAz = (Math.sin(latR) * Math.cos(zenith) - Math.sin(pos.decl)) / azDenom
        cosAz = clamp(cosAz, -1, 1)
        var azBase = toDeg(Math.acos(cosAz))
        azimuth = hourAngleDeg > 0 ? norm360(azBase + 180.0) : norm360(540.0 - azBase)
    }

    return { elevation: elevation, azimuth: azimuth }
}

function elevationDeg(ms, latDeg, lonDeg) {
    return sunElevationAzimuth(ms, latDeg, lonDeg).elevation
}

function azimuthDeg(ms, latDeg, lonDeg) {
    return sunElevationAzimuth(ms, latDeg, lonDeg).azimuth
}

// ---- rise/set/twilight crossings (Meeus ch. 15 idea, done numerically) ----

// Finds the first upward and first downward crossing of `thresholdDeg` by
// the Sun's elevation inside the 24 h window [dayStartMs, dayStartMs +
// 86400000). The elevation curve is sampled every 10 minutes (it moves far
// too slowly for a shorter step to matter) and each bracketed crossing is
// refined by bisection to under a second. If the window starts while the
// Sun is already above threshold, the first *downward* crossing found can
// be earlier than the first *upward* one (the tail of the previous day's
// daylight) - both are returned as found, in whatever order they occur.
function crossings(dayStartMs, latDeg, lonDeg, thresholdDeg) {
    return crossingsIn(sampleElevations(dayStartMs, latDeg, lonDeg),
                       latDeg, lonDeg, thresholdDeg)
}

// The 10-minute elevation samples of one 24 h window, shared by every
// threshold of a day (sunrise, the three twilights, a terrain skyline) so a
// day costs one scan of the curve instead of one per threshold.
function sampleElevations(dayStartMs, latDeg, lonDeg) {
    var stepMs = 10 * 60 * 1000
    var endMs = dayStartMs + MS_PER_DAY
    var samples = []
    for (var t = dayStartMs; t <= endMs; t += stepMs)
        samples.push({ t: t, el: elevationDeg(t, latDeg, lonDeg) })
    return samples
}

function crossingsIn(samples, latDeg, lonDeg, thresholdDeg) {
    var rise = null
    var set = null
    var i

    for (i = 0; i < samples.length - 1; i++) {
        var t0 = samples[i].t, e0 = samples[i].el
        var t1 = samples[i + 1].t, e1 = samples[i + 1].el

        if (rise === null && e0 < thresholdDeg && e1 >= thresholdDeg)
            rise = bisectCrossing(t0, t1, latDeg, lonDeg, thresholdDeg, true)

        if (set === null && e0 >= thresholdDeg && e1 < thresholdDeg)
            set = bisectCrossing(t0, t1, latDeg, lonDeg, thresholdDeg, false)
    }

    var state = "normal"
    if (rise === null && set === null)
        state = samples[0].el >= thresholdDeg ? "alwaysAbove" : "alwaysBelow"

    return { rise: rise, set: set, state: state }
}

// Bisects [lo, hi] (lo below threshold, hi at/above threshold for a rising
// crossing, or the reverse for a falling one) down to < 1 s of accuracy.
function bisectCrossing(lo, hi, latDeg, lonDeg, thresholdDeg, rising) {
    while (hi - lo > 1000) {
        var mid = Math.floor((lo + hi) / 2)
        var above = elevationDeg(mid, latDeg, lonDeg) >= thresholdDeg
        if (above === rising)
            hi = mid
        else
            lo = mid
    }
    return hi
}

// Golden-section search for the time of maximum elevation in [lo, hi],
// refined to < 1 s. The daily elevation curve has a single maximum (solar
// noon), so the search is unimodal and this converges safely.
var INV_PHI = 0.6180339887498949

function goldenMaxTime(lo, hi, latDeg, lonDeg) {
    var f = function (ms) { return elevationDeg(ms, latDeg, lonDeg) }
    var a = lo, b = hi
    var c = b - (b - a) * INV_PHI
    var d = a + (b - a) * INV_PHI
    var fc = f(c), fd = f(d)
    while (b - a > 1000) {
        if (fc > fd) {
            b = d; d = c; fd = fc
            c = b - (b - a) * INV_PHI
            fc = f(c)
        } else {
            a = c; c = d; fc = fd
            d = a + (b - a) * INV_PHI
            fd = f(d)
        }
    }
    return Math.round((a + b) / 2)
}

// Full set of rise/set/twilight events for one 24 h window, built on top of
// crossings(). `state` reflects the standard sunrise/sunset crossing
// ("alwaysAbove"/"alwaysBelow" for polar day/night); dayLengthMs is 0 or a
// full day in those cases since there is no sunrise/sunset to subtract.
function dayEvents(dayStartMs, latDeg, lonDeg) {
    return dayEventsIn(dayStartMs, latDeg, lonDeg,
                       sampleElevations(dayStartMs, latDeg, lonDeg))
}

function dayEventsIn(dayStartMs, latDeg, lonDeg, samples) {
    var std = crossingsIn(samples, latDeg, lonDeg, SUNRISE_SUNSET_DEG)
    var civil = crossingsIn(samples, latDeg, lonDeg, CIVIL_TWILIGHT_DEG)
    var nautical = crossingsIn(samples, latDeg, lonDeg, NAUTICAL_TWILIGHT_DEG)
    var astro = crossingsIn(samples, latDeg, lonDeg, ASTRONOMICAL_TWILIGHT_DEG)

    var noonMs = goldenMaxTime(dayStartMs, dayStartMs + MS_PER_DAY, latDeg, lonDeg)
    var noonElevation = elevationDeg(noonMs, latDeg, lonDeg)

    var dayLengthMs
    if (std.rise !== null && std.set !== null && std.set > std.rise)
        dayLengthMs = std.set - std.rise
    else if (std.state === "alwaysAbove")
        dayLengthMs = MS_PER_DAY
    else if (std.state === "alwaysBelow")
        dayLengthMs = 0
    else
        dayLengthMs = 0 // partial/edge window: no well-defined same-window day length

    return {
        sunrise: std.rise,
        sunset: std.set,
        solarNoon: noonMs,
        solarNoonElevationDeg: noonElevation,
        civilDawn: civil.rise,
        civilDusk: civil.set,
        nauticalDawn: nautical.rise,
        nauticalDusk: nautical.set,
        astronomicalDawn: astro.rise,
        astronomicalDusk: astro.set,
        dayLengthMs: dayLengthMs,
        state: std.state
    }
}

// ---- observer-elevation horizon dip --------------------------------

// Dip of the sea/terrain horizon as seen by an observer `observerElevationM`
// metres above it: the standard nautical-almanac "dip" formula, dip(arcmin)
// = 1.76 * sqrt(height in metres). An elevated observer can see the Sun a
// little past the point it would set for them at ground level, because
// their horizon is geometrically lower.
function horizonDipDeg(observerElevationM) {
    if (observerElevationM <= 0)
        return 0
    return (1.76 / 60.0) * Math.sqrt(observerElevationM)
}

// ---- "mountain darkness": a raised, terrain-blocked horizon ---------

// Models why it gets dark sooner (and light later) in the mountains: real
// terrain to the west/east can sit well above the geometric horizon, so
// direct sunlight is lost before the Sun actually sets, and daylight does
// not return until it climbs back above the same obstruction.
//
// Physical model and its limits:
//  - A single uniform "skyline" elevation angle (skylineDeg, degrees above
//    the observer's horizontal) stands in for the real, direction-dependent
//    terrain silhouette; there is no digital elevation model, so this
//    cannot distinguish "set behind that ridge" from "set behind this one".
//    The caller (settings/UI) supplies skylineDeg; 0 means open/flat.
//  - When there is no terrain in the way (skylineDeg <= 0) the only thing
//    raising or lowering the effective horizon is the observer's own height
//    via horizonDipDeg(); an observer high up with clear surroundings sees
//    the Sun a little *longer*, not less.
//  - Refraction is folded in via the same constant used for the flat-ground
//    sunrise/sunset (0.833 degrees for the upper limb); it is not
//    recomputed for the (generally small) extra air mass at a grazing,
//    terrain-raised horizon.
//  - "Need a headlamp" dusk/dawn use the skyline as the new reference for
//    civil twilight (skyline - 6 degrees) rather than the flat horizon's
//    -6 degrees, since a blocked skyline also blocks the glow of twilight
//    along it; this is an approximation, not a radiative-transfer model.
function mountainDarkness(dayStartMs, latDeg, lonDeg, opts) {
    var t = horizonThresholds(opts)
    var samples = sampleElevations(dayStartMs, latDeg, lonDeg)
    var flat = dayEventsIn(dayStartMs, latDeg, lonDeg, samples)
    var sun = crossingsIn(samples, latDeg, lonDeg, t.sun)
    var dusk = crossingsIn(samples, latDeg, lonDeg, t.civil)

    var lossMs = (flat.sunset !== null && sun.set !== null) ? flat.sunset - sun.set : null
    var gainMs = (flat.sunrise !== null && sun.rise !== null) ? sun.rise - flat.sunrise : null

    return {
        flat: flat,
        flatSunrise: flat.sunrise,
        flatSunset: flat.sunset,
        flatDawn: flat.civilDawn,
        flatDusk: flat.civilDusk,
        terrainSunrise: sun.rise,
        terrainSunset: sun.set,
        terrainDawn: dusk.rise,
        terrainDusk: dusk.set,
        lossMs: lossMs,
        gainMs: gainMs,
        dipDeg: t.dipDeg,
        skylineDeg: t.skylineDeg,
        state: sun.state
    }
}

// The Sun-elevation thresholds (degrees) behind mountainDarkness(): `sun` is
// where direct sunlight is lost or regained, `civil`, `nautical` and
// `astronomical` the twilight limits measured from the same horizon. With
// no skyline and no observer height they are the flat-horizon -0.833, -6,
// -12 and -18 degrees. `opts` is {observerElevationM, skylineDeg}.
function horizonThresholds(opts) {
    opts = opts || {}
    var skylineDeg = opts.skylineDeg > 0 ? opts.skylineDeg : 0
    var dipDeg = horizonDipDeg(opts.observerElevationM || 0)
    var civil = skylineDeg - 6
    return {
        sun: (skylineDeg > 0 ? skylineDeg : -dipDeg) - 0.833,
        civil: civil,
        nautical: civil - 6,
        astronomical: civil - 12,
        dipDeg: dipDeg,
        skylineDeg: skylineDeg
    }
}

// 0 daylight, 1 civil twilight, 2 nautical, 3 astronomical, 4 night for a
// Sun elevation, against horizonThresholds().
function lightClass(elevationDeg, thresholds) {
    if (elevationDeg >= thresholds.sun)
        return 0
    if (elevationDeg >= thresholds.civil)
        return 1
    if (elevationDeg >= thresholds.nautical)
        return 2
    if (elevationDeg >= thresholds.astronomical)
        return 3
    return 4
}

// ---- local calendar helpers ------------------------------------------

// Epoch ms of local midnight (device timezone) for the instant `ms` falls in.
function localDayStartMs(ms) {
    var d = new Date(ms)
    return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
}

// Epoch ms of local midnight `n` days after `dayStartMs` (n may be negative).
// Built from Date's y/m/d constructor so it rolls through month/year ends
// and DST transitions correctly, the way plain arithmetic on milliseconds
// would not.
function addDays(dayStartMs, n) {
    var d = new Date(dayStartMs)
    return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n).getTime()
}

// ---- formatting --------------------------------------------------------

function pad2(n) {
    return (n < 10 ? "0" : "") + n
}

// "HH:mm" (zero-padded 24 h) or "h:mm AM/PM", in local time.
function formatClock(ms, use12h) {
    var d = new Date(ms)
    var h = d.getHours()
    var mm = pad2(d.getMinutes())
    if (use12h) {
        var period = h < 12 ? "AM" : "PM"
        var h12 = h % 12
        if (h12 === 0)
            h12 = 12
        return h12 + ":" + mm + " " + period
    }
    return pad2(h) + ":" + mm
}

// "3H 14M" / "42M": hours omitted entirely when zero.
function formatDuration(ms) {
    var totalMin = Math.round(ms / 60000)
    if (totalMin < 0)
        totalMin = 0
    var h = Math.floor(totalMin / 60)
    var m = totalMin % 60
    if (h > 0)
        return h + "H " + m + "M"
    return m + "M"
}
