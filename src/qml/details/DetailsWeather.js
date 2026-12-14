/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailsWeather.js: the pages of the Weather detail (GLANCE_DETAILS.md):
 * hourly for the next five hours, the next four days, and the air and
 * comfort page. Pure data in, pages out; no QML, no clock, no settings.
 *
 * Where the data comes from (and what is missing today):
 *   - The AsteroidOS weather protocol stores only day0..day4 {id, min, max}
 *     under /org/asteroidos/weather/. That feeds the 4-day page.
 *   - Hourly weather, dew point, humidity, air quality and UV index have no
 *     key on the watch yet. They are read from one versioned JSON string,
 *     /org/bolideos/weather/forecast (contract "weather forecast v1" below),
 *     which the phone companion (MicroCore) is meant to write. Until it is
 *     there the pages say so; nothing is guessed or fetched.
 *
 * Weather forecast v1 (JSON, units SI as the existing keys, additive only):
 *   { "v": 1, "updated": <epoch s>, "source": "microcore",
 *     "hourly": [{ "t": <epoch s of the hour>, "id": <OWM condition id>,
 *                  "tempK": <K>, "windMs": <m/s>, "windDeg": <deg> }],
 *     "daily":  [{ "t": <epoch s, any moment of the day>, "id": <OWM id>,
 *                  "minK": <K>, "maxK": <K> }],
 *     "air":    { "dewPointK": <K>, "humidityPct": <0-100>,
 *                 "aqi": <US EPA AQI 0-500>, "uvIndex": <0-15> } }
 * A reader accepts any "v" 1 document and ignores fields it does not know.
 *
 * Sources of the scales and formulas:
 *   - Dew point comfort words: the common NWS-style comfort bands for dew
 *     point (dry below 10 C, pleasant 10-16 C, humid 16-21 C, oppressive
 *     above).
 *   - Dew point from temperature and relative humidity when only those are
 *     known: August-Roche-Magnus approximation (Alduchov and Eskridge,
 *     1996, J. Appl. Meteor. 35, 601-609; a = 17.625, b = 243.04 C).
 *   - Air quality: US EPA Air Quality Index categories (EPA-454/B-18-007).
 *   - UV index: WHO Global Solar UV Index practical guide (2002) categories.
 *
 * BSD License — see project root for full text.
 */

.pragma library
.import "../GlanceData.js" as GlanceData
.import "DetailModel.js" as M
.import "../today/weathericons.js" as Icons

var hourlyCount = 5
var dayCount = 4
var contractVersion = 1
var maxLegacyDays = 5
var hourMs = 3600000
var dayMs = 86400000

// Scale bands in the GlanceData format; the dew point one is in Celsius.
var dewPointBands = [
    { "w": 1, "lo": -20, "hi": 10, "color": "blue", "label": "Dry" },
    { "w": 1, "lo": 10, "hi": 16, "color": "green", "label": "Pleasant" },
    { "w": 1, "lo": 16, "hi": 21, "color": "yellow", "label": "Humid" },
    { "w": 1, "lo": 21, "hi": 30, "color": "red", "label": "Oppressive" }
]
var humidityBands = [
    { "w": 1, "lo": 0, "hi": 30, "color": "yellow", "label": "Dry" },
    { "w": 1, "lo": 30, "hi": 60, "color": "green", "label": "Comfortable" },
    { "w": 1, "lo": 60, "hi": 100.01, "color": "blue", "label": "Humid" }
]
var aqiBands = [
    { "w": 1, "lo": 0, "hi": 51, "color": "green", "label": "Good" },
    { "w": 1, "lo": 51, "hi": 101, "color": "yellow", "label": "Moderate" },
    { "w": 1, "lo": 101, "hi": 151, "color": "orange",
      "label": "Sensitive" },
    { "w": 1, "lo": 151, "hi": 201, "color": "red", "label": "Unhealthy" },
    { "w": 1, "lo": 201, "hi": 301, "color": "purple",
      "label": "Very unhealthy" },
    { "w": 1, "lo": 301, "hi": 501, "color": "purple",
      "label": "Hazardous" }
]
var uvBands = [
    { "w": 1, "lo": 0, "hi": 3, "color": "green", "label": "Low" },
    { "w": 1, "lo": 3, "hi": 6, "color": "yellow", "label": "Moderate" },
    { "w": 1, "lo": 6, "hi": 8, "color": "orange", "label": "High" },
    { "w": 1, "lo": 8, "hi": 11, "color": "red", "label": "Very high" },
    { "w": 1, "lo": 11, "hi": 16, "color": "purple", "label": "Extreme" }
]

function isNumber(value) {
    return M.isNumber(value)
}

// ---- data ----------------------------------------------------------------

// The forecast document, or null when it is missing, not JSON, or not v1.
function parseForecast(text) {
    if (typeof text !== "string" || text === "")
        return null
    var doc
    try {
        doc = JSON.parse(text)
    } catch (e) {
        return null
    }
    if (!doc || typeof doc !== "object" || doc.v !== contractVersion)
        return null
    return doc
}

// Dew point in Kelvin from temperature (K) and relative humidity (%), by
// the August-Roche-Magnus approximation. NaN when either is unknown.
function dewPointK(tempK, humidityPct) {
    if (!isNumber(tempK) || !isNumber(humidityPct) || humidityPct <= 0
            || humidityPct > 100)
        return NaN
    var a = 17.625
    var b = 243.04
    var tc = tempK - 273.15
    var gamma = Math.log(humidityPct / 100) + a * tc / (b + tc)
    return b * gamma / (a - gamma) + 273.15
}

function windText(ms, fahrenheit) {
    if (!isNumber(ms) || ms < 0)
        return GlanceData.noValueText
    return String(Math.round(ms * (fahrenheit ? 2.23694 : 3.6)))
}

function windUnit(fahrenheit) {
    return fahrenheit ? "mph" : "km/h"
}

function tempText(kelvin, fahrenheit) {
    if (!isNumber(kelvin))
        return GlanceData.noValueText
    return GlanceData.degrees(kelvin, fahrenheit) + "\u00B0"
}

function iconFor(id) {
    return id !== undefined && id !== null && id !== "" && isFinite(Number(id))
        ? Icons.getIconName(String(id)) : ""
}

// The next `hourlyCount` hourly entries, starting with the hour that is
// running now. Entries in the past are skipped, so an old document gives an
// empty list rather than old weather.
function upcomingHours(forecast, nowMs) {
    var list = forecast && forecast.hourly ? forecast.hourly : []
    var out = []
    for (var i = 0; i < list.length && out.length < hourlyCount; i++) {
        var t = list[i] && isNumber(list[i].t) ? list[i].t * 1000 : NaN
        if (isFinite(t) && t + hourMs > nowMs)
            out.push(list[i])
    }
    return out
}

// The next days after today as [{t (ms), id, minK, maxK}]: the forecast
// document when it has any, else the five days the AsteroidOS protocol
// stored. `legacy` = { day0Ms, days: [{id, minK, maxK}] }.
function upcomingDays(forecast, legacy, nowMs) {
    var out = []
    var i
    var list = forecast && forecast.daily ? forecast.daily : []
    for (i = 0; i < list.length; i++) {
        var t = list[i] && isNumber(list[i].t) ? list[i].t * 1000 : NaN
        if (!isFinite(t))
            continue
        var n = M.daysBetween(nowMs, t)
        if (n >= 1 && n <= dayCount && isNumber(list[i].minK)
                && isNumber(list[i].maxK))
            out.push({ "t": t, "id": list[i].id, "minK": list[i].minK,
                       "maxK": list[i].maxK })
    }
    if (out.length > 0)
        return out.slice(0, dayCount)
    if (!legacy || !isNumber(legacy.day0Ms) || legacy.day0Ms <= 0)
        return out
    var days = legacy.days || []
    for (i = 0; i < days.length && i < maxLegacyDays; i++) {
        var when = legacy.day0Ms + i * dayMs
        var offset = M.daysBetween(nowMs, when)
        var day = days[i]
        if (offset >= 1 && offset <= dayCount && day
                && day.id !== "" && day.id !== undefined
                && isNumber(day.minK) && isNumber(day.maxK))
            out.push({ "t": when, "id": day.id, "minK": day.minK,
                       "maxK": day.maxK })
    }
    return out
}

// ---- pages ---------------------------------------------------------------

function hourlyPage(forecast, ctx) {
    var hours = upcomingHours(forecast, ctx.nowMs)
    if (hours.length === 0)
        return M.emptyPage("weather-hourly", "weather", "HOURLY",
                           "No hourly forecast",
                           "Your phone has to send it")
    var items = []
    for (var i = 0; i < hours.length; i++) {
        var h = hours[i]
        items.push({
            "top": M.hourLabel(h.t * 1000, ctx.use12h),
            "icon": iconFor(h.id),
            "value": tempText(h.tempK, ctx.fahrenheit),
            "bottom": windText(h.windMs, ctx.fahrenheit)
        })
    }
    return M.page("weather-hourly", "weather", "HOURLY", null,
                  M.columns(items), "Wind " + windUnit(ctx.fahrenheit))
}

function daysPage(forecast, legacy, ctx) {
    var days = upcomingDays(forecast, legacy, ctx.nowMs)
    if (days.length === 0)
        return M.emptyPage("weather-days", "weather", "NEXT DAYS",
                           "No forecast for the next days",
                           "Open Weather on your phone")
    var items = []
    for (var i = 0; i < days.length; i++) {
        var d = days[i]
        items.push({
            "icon": iconFor(d.id),
            "label": M.dayLabel(d.t, ctx.nowMs),
            "sub": GlanceData.conditionText(d.id),
            "value": tempText(d.maxK, ctx.fahrenheit) + "/"
                     + tempText(d.minK, ctx.fahrenheit)
        })
    }
    return M.page("weather-days", "weather", "NEXT DAYS", null,
                  M.rows(items), "")
}

function wordFor(bands, reading) {
    return isNumber(reading) ? bands[GlanceData.bandIndex(bands, reading)].label
                             : "Not available"
}

function airRow(label, text, bands, reading) {
    return { "label": label, "value": text,
             "sub": wordFor(bands, reading),
             "bar": M.bandBar(bands, reading) }
}

function airPage(forecast, ctx) {
    var air = forecast && forecast.air ? forecast.air : null
    var hours = upcomingHours(forecast, ctx.nowMs)
    var humidity = air && isNumber(air.humidityPct) ? air.humidityPct : NaN
    var dew = air && isNumber(air.dewPointK) ? air.dewPointK : NaN
    if (!isNumber(dew) && hours.length > 0)
        dew = dewPointK(hours[0].tempK, humidity)
    var aqi = air && isNumber(air.aqi) ? air.aqi : NaN
    var uv = air && isNumber(air.uvIndex) ? air.uvIndex : NaN
    if (!isNumber(dew) && !isNumber(humidity) && !isNumber(aqi)
            && !isNumber(uv))
        return M.emptyPage("weather-air", "weather", "AIR",
                           "No air quality data",
                           "Your phone has to send it")
    var dewC = isNumber(dew) ? dew - 273.15 : NaN
    var dewText = isNumber(dew) ? tempText(dew, ctx.fahrenheit)
                                : GlanceData.noValueText
    var items = [
        airRow("Dew point", dewText, dewPointBands, dewC),
        airRow("Humidity", isNumber(humidity) ? Math.round(humidity) + "%"
                                              : GlanceData.noValueText,
               humidityBands, humidity),
        airRow("Air quality", isNumber(aqi) ? String(Math.round(aqi))
                                            : GlanceData.noValueText,
               aqiBands, aqi),
        airRow("UV index", isNumber(uv) ? String(Math.round(uv))
                                        : GlanceData.noValueText,
               uvBands, uv)
    ]
    return M.page("weather-air", "weather", "AIR", null, M.rows(items),
                  M.updatedText(isNumber(forecast.updated)
                                ? forecast.updated * 1000 : 0,
                                ctx.nowMs, ctx.use12h))
}

// ctx = { nowMs, use12h, fahrenheit, forecastJson, legacy }
function build(ctx) {
    var forecast = parseForecast(ctx.forecastJson)
    return [
        hourlyPage(forecast, ctx),
        daysPage(forecast, ctx.legacy, ctx),
        airPage(forecast, ctx)
    ]
}
