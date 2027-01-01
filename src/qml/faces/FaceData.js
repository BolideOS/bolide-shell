.pragma library

// Pure data helpers of the watchfaces from 025 on (used by FaceModel.qml and
// the faces). Covered by tests/tst_faces.qml.

var HOUR_MS = 3600000
// Used until Fitness has published the adaptive goal; its own default.
var DEFAULT_STEP_GOAL = 7500
// An hour counts as active from this many steps on.
var ACTIVE_HOUR_STEPS = 250
var ACTIVE_HOURS_GOAL = 10
// A heart rate older than this is shown dimmed, and later not at all.
var HEART_STALE_MS = 10 * 60000
var HEART_EXPIRED_MS = 12 * HOUR_MS
// Heart rate chart: the last twelve hours in half-hour slots.
var HEART_SLOT_MS = HOUR_MS / 2
var HEART_SLOTS = 24

function isCount(value) {
    return typeof value === "number" && isFinite(value) && value >= 0
        && value <= 9007199254740991 && Math.floor(value) === value
}

function clamp01(value) {
    return isFinite(value) ? Math.max(0, Math.min(1, value)) : 0
}

function pad2(value) {
    return (value < 10 ? "0" : "") + value
}

// Reply of GetHealthSummary for `day` (yyyy-MM-dd) -> today's steps and the
// last heart rate, -1 where unknown. A reachable store with no step rows is
// a real 0, unless powerd was off for part of the day.
function parseSummary(reply, day) {
    var summary = JSON.parse(reply)
    if (!summary || summary.version !== 1 || summary.day !== day)
        throw new Error("No health summary for " + day)
    var steps = summary.steps || {}
    var noRows = steps.available === false && steps.sample_count === 0
        && steps.total === 0 && !(steps.gap_seconds > 0)
        && !(steps.gap_windows > 0)
    var valid = noRows
        || (summary.available === true && steps.available === true)
    var heart = summary.heart_rate || {}
    var read = heart.available === true && heart.bpm > 0
        && isFinite(heart.bpm) && heart.ts_ms > 0 && isFinite(heart.ts_ms)
    return {
        "steps": valid && isCount(steps.total) ? steps.total : -1,
        "heartBpm": read ? Math.round(heart.bpm) : -1,
        "heartMs": read ? heart.ts_ms : 0
    }
}

function parseRows(reply) {
    var rows = JSON.parse(reply)
    if (!Array.isArray(rows))
        throw new Error("The history reply is not a list")
    return rows.filter(function(row) {
        return row && isFinite(row.ts) && row.count > 0 && row.avg >= 0
    })
}

// Hourly step buckets of today -> how many hours were active. The store
// reports the average and the count of a bucket; their product is the sum.
function activeHours(reply) {
    return parseRows(reply).filter(function(row) {
        return Math.round(row.avg * row.count) >= ACTIVE_HOUR_STEPS
    }).length
}

// Start of the oldest heart rate slot; the newest slot holds `nowMs`.
function heartFromMs(nowMs) {
    return (Math.floor(nowMs / HEART_SLOT_MS) - HEART_SLOTS + 1) * HEART_SLOT_MS
}

// Half-hour heart rate buckets -> one {lo, hi} per slot, null without data.
function heartSlots(reply, fromMs) {
    var slots = []
    for (var i = 0; i < HEART_SLOTS; ++i)
        slots.push(null)
    parseRows(reply).forEach(function(row) {
        var index = Math.floor((row.ts - fromMs) / HEART_SLOT_MS)
        if (index < 0 || index >= HEART_SLOTS || !(row.min > 0)
                || !(row.max >= row.min))
            return
        slots[index] = { "lo": row.min, "hi": row.max }
    })
    return slots
}

// Lowest and highest reading of the slots, null when there is none.
function heartRange(slots) {
    var lo = Infinity
    var hi = 0
    for (var i = 0; slots && i < slots.length; ++i) {
        if (slots[i]) {
            lo = Math.min(lo, slots[i].lo)
            hi = Math.max(hi, slots[i].hi)
        }
    }
    return hi > 0 ? { "lo": Math.round(lo), "hi": Math.round(hi) } : null
}

// Kelvin as the weather app stores it -> whole degrees.
function degrees(kelvin, fahrenheit) {
    var celsius = kelvin - 273
    return Math.round(fahrenheit ? celsius * 9 / 5 + 32 : celsius) + "\u00b0"
}

// OpenWeatherMap condition code -> icon of the segment fonts.
function weatherGlyph(code) {
    return String.fromCharCode(code < 300 ? 0xE90E : code < 600 ? 0xE90C
        : code < 700 ? 0xE90D : code < 800 ? 0xE90F : code === 800 ? 0xE909
        : code < 803 ? 0xE90A : 0xE90B)
}

// ---- the moon ----

var SYNODIC_DAYS = 29.530588853
// A new moon to count from: 6 January 2000, 18:14 UTC.
var NEW_MOON_MS = 947182440000

// How far the lunation is at `ms`: 0 new, 0.5 full, towards 1 new again.
function moonPhase(ms) {
    var age = (ms - NEW_MOON_MS) / (SYNODIC_DAYS * 24 * HOUR_MS)
    return age - Math.floor(age)
}

// ---- calendar ----

// Days left until the next 25 December, 0 on the day itself.
function daysUntilChristmas(date) {
    var month = date.getMonth()
    var day = date.getDate()
    var year = date.getFullYear()
    var next = Date.UTC(year + (month === 11 && day > 25 ? 1 : 0), 11, 25)
    return Math.round((next - Date.UTC(year, month, day)) / (24 * HOUR_MS))
}

// ISO 8601 week: it starts on Monday and belongs to the year of its Thursday.
function isoWeek(date) {
    var day = new Date(Date.UTC(date.getFullYear(), date.getMonth(),
                                date.getDate()))
    day.setUTCDate(day.getUTCDate() + 4 - (day.getUTCDay() || 7))
    var newYear = Date.UTC(day.getUTCFullYear(), 0, 1)
    return Math.floor((day.getTime() - newYear) / (7 * 24 * HOUR_MS)) + 1
}

// Day and month as numbers, in the order of the locale's date format.
function dayMonth(date, format) {
    var day = pad2(date.getDate())
    var month = pad2(date.getMonth() + 1)
    return format.indexOf("M") < format.indexOf("d")
        ? month + "-" + day : day + "-" + month
}

// A word of the locale for the segment fonts: capitals without accents, or as
// it is when the segments cannot spell it.
function lcdWord(text) {
    var word = text.normalize("NFD").replace(/[\u0300-\u036f.]/g, "")
        .toUpperCase()
    return /^[A-Z0-9 ]*$/.test(word)
        ? word : text.replace(/\./g, "").toUpperCase()
}

// ---- Aurora: the sky colours through the day ----

// [minute of the day, top, bottom, glow A, glow B]; the last entry closes the
// circle at midnight. Mixing opposite hues gives grey, so sunrise and sunset
// have a step in between.
var SKY = [
    [0,    "#3a2bd6", "#a03cff", "#19c8ff", "#ff4fd8"],
    [300,  "#4a35e8", "#d04bf0", "#26b4ff", "#ff7ab0"],
    [420,  "#ff5f8f", "#ffb347", "#a65bff", "#ffe27a"],
    [510,  "#8f6bff", "#ffcf5a", "#7f7bff", "#ffd86a"],
    [555,  "#5a86ff", "#8df07a", "#7c7bff", "#dcf070"],
    [600,  "#1f9bff", "#2ff0c8", "#7a7bff", "#b8ff7a"],
    [900,  "#1683ff", "#35e6ff", "#5b6bff", "#7affc6"],
    [975,  "#a05bff", "#ff86c8", "#ff6fb0", "#5fb8ff"],
    [1050, "#ff7a3c", "#ff3f93", "#ffc94a", "#b04bff"],
    [1125, "#f0509a", "#ff4a78", "#ff62d8", "#ff7a7a"],
    [1200, "#c637ff", "#ff4d7d", "#4b5bff", "#ffa24a"],
    [1440, "#3a2bd6", "#a03cff", "#19c8ff", "#ff4fd8"]
]

function mixHex(from, to, amount) {
    var out = "#"
    for (var i = 1; i < 7; i += 2) {
        var a = parseInt(from.substr(i, 2), 16)
        var b = parseInt(to.substr(i, 2), 16)
        out += ("0" + Math.round(a + (b - a) * amount).toString(16)).slice(-2)
    }
    return out
}

// The four sky colours at `minutes` past midnight.
function skyAt(minutes) {
    var at = ((minutes % 1440) + 1440) % 1440
    var i = 1
    while (at > SKY[i][0])
        ++i
    var from = SKY[i - 1]
    var to = SKY[i]
    var amount = (at - from[0]) / (to[0] - from[0])
    return {
        "top": mixHex(from[1], to[1], amount),
        "bottom": mixHex(from[2], to[2], amount),
        "glowA": mixHex(from[3], to[3], amount),
        "glowB": mixHex(from[4], to[4], amount)
    }
}

// ---- Meridian: a dial that follows the edge of the screen ----

// Where the ray at `angle` (clockwise from 12 o'clock) leaves a rounded
// rectangle around the origin with these half sizes and corner radius.
function edgePoint(angle, halfWidth, halfHeight, radius) {
    var dx = Math.sin(angle)
    var dy = -Math.cos(angle)
    var ax = Math.abs(dx)
    var ay = Math.abs(dy)
    var r = Math.max(0, Math.min(radius, halfWidth, halfHeight))
    var t = Math.min(ax > 1e-9 ? halfWidth / ax : Infinity,
                     ay > 1e-9 ? halfHeight / ay : Infinity)
    var cx = halfWidth - r
    var cy = halfHeight - r
    if (t * ax > cx && t * ay > cy) {
        // The ray meets the corner arc: solve |t*(ax,ay) - (cx,cy)| = r.
        var along = ax * cx + ay * cy
        t = along + Math.sqrt(Math.max(0,
                along * along - (cx * cx + cy * cy - r * r)))
    }
    return { "x": dx * t, "y": dy * t }
}
