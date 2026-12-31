/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailTrack.js: the geometry of the breadcrumb map (DetailTrack.qml).
 * Points are [latitude, longitude]; north is up and longitude is scaled by
 * cos(latitude), which is exact enough for the few kilometres of a workout.
 *
 * BSD License — see project root for full text.
 */

.pragma library

var metresPerDegree = 111195
var feetPerMetre = 3.280839895
var metresPerMile = 1609.344
// A track that hardly moves is GPS noise: never zoom in further than this.
var minSpanM = 100

function valid(p) {
    return !!p && isFinite(p[0]) && isFinite(p[1])
        && Math.abs(p[0]) <= 90 && Math.abs(p[1]) <= 180
}

// Min/max over the valid points, longitudes kept on one side of the date
// line. Null without a point.
function extent(points) {
    var e = null
    for (var i = 0; i < (points ? points.length : 0); i++) {
        if (!valid(points[i]))
            continue
        var lat = Number(points[i][0])
        var lon = Number(points[i][1])
        if (!e)
            e = { "ref": lon, "s": lat, "n": lat, "w": lon, "e": lon,
                  "points": [] }
        if (lon - e.ref > 180)
            lon -= 360
        else if (e.ref - lon > 180)
            lon += 360
        e.s = Math.min(e.s, lat)
        e.n = Math.max(e.n, lat)
        e.w = Math.min(e.w, lon)
        e.e = Math.max(e.e, lon)
        e.points.push([lat, lon])
    }
    if (e)
        e.k = Math.cos((e.s + e.n) / 2 * Math.PI / 180)
    return e
}

// True when the track goes somewhere (more than 10 m).
function moved(points) {
    var e = extent(points)
    return !!e && Math.max((e.n - e.s) * metresPerDegree,
                           (e.e - e.w) * e.k * metresPerDegree) > 10
}

// The points in pixels of a width x height box with `inset` kept free all
// round, centred, both axes at the same scale.
function project(points, width, height, inset) {
    var e = extent(points)
    var usableW = width - 2 * inset
    var usableH = height - 2 * inset
    if (!e || !(usableW > 0) || !(usableH > 0))
        return { "xy": [], "metresPerPx": 0 }
    var spanX = (e.e - e.w) * e.k * metresPerDegree
    var spanY = (e.n - e.s) * metresPerDegree
    var mpp = Math.max(spanX / usableW, spanY / usableH,
                       minSpanM / Math.min(usableW, usableH))
    var midLat = (e.s + e.n) / 2
    var midLon = (e.w + e.e) / 2
    var xy = e.points.map(function(p) {
        return [width / 2 + (p[1] - midLon) * e.k * metresPerDegree / mpp,
                height / 2 - (p[0] - midLat) * metresPerDegree / mpp]
    })
    return { "xy": xy, "metresPerPx": mpp }
}

// The largest 1, 2 or 5 x 10^n that is not above `max`.
function niceLength(max) {
    var base = Math.pow(10, Math.floor(Math.log(max) / Math.LN10))
    return (max >= 5 * base ? 5 : max >= 2 * base ? 2 : 1) * base
}

// {px, text} of a scale bar no longer than maxPx, such as "500 m".
function scaleBar(metresPerPx, maxPx, miles) {
    if (!(metresPerPx > 0) || !(maxPx > 0))
        return null
    var metres = metresPerPx * maxPx
    var unit = 1
    var name = "m"
    if (miles) {
        unit = metres * feetPerMetre < 1000 ? 1 / feetPerMetre : metresPerMile
        name = unit === metresPerMile ? "mi" : "ft"
    } else if (metres >= 1000) {
        unit = 1000
        name = "km"
    }
    var n = niceLength(metres / unit)
    return { "px": n * unit / metresPerPx, "text": n + " " + name }
}
