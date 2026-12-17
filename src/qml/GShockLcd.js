// Pure helpers for watchface 022-gshock-lcd: hourly step buckets, seven
// segment text and the Canvas painters for its LCD windows: a Casio
// Pathfinder style dot matrix (weekday letters + 12 hour step bars) and two
// seven segment readouts. No timers, no QML state; everything is a function
// of its arguments.
.pragma library

var HOUR_MS = 3600000
var BAR_COUNT = 12
var BAR_ROWS = 8
// A quiet hour of 30 steps must not fill the whole column.
var MIN_SCALE = 100
var MAX_STEPS_DIGITS = 5

// Dot matrix of the top window. Bars use every second column of the right
// part, the weekday name uses the left part.
var MATRIX_COLS = 43
var MATRIX_ROWS = 12
var BAR_FIRST_COL = 19
var BAR_BASE_ROW = 10
var TEXT_FIRST_COL = 1
var TEXT_FIRST_ROW = 1
var WEEK_FIRST_COL = 3
var WEEKDAYS = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
// 5x7 dot font, one string of five dots per row, only the letters used by
// WEEKDAYS.
var FONT = {
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
    "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    "I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
    "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    "N": ["10001", "10001", "11001", "10101", "10011", "10001", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    "W": ["10001", "10001", "10001", "10101", "10101", "10101", "01010"]
}

var GLYPHS = {
    "0": "abcdef", "1": "bc", "2": "abdeg", "3": "abcdg", "4": "bcfg",
    "5": "acdfg", "6": "acdefg", "7": "abc", "8": "abcdefg", "9": "abcdfg",
    "-": "g", " ": ""
}
var SEGMENT_NAMES = ["a", "b", "c", "d", "e", "f", "g"]

var INK = "#0b3a45"
var GHOST = "rgba(6, 70, 82, 0.11)"
var SHADOW_NEAR = "rgba(0, 28, 38, 0.34)"
var SHADOW_FAR = "rgba(0, 28, 38, 0.15)"

// ---------------------------------------------------------------- data

function hourStartMs(nowMs) {
    return Math.floor(nowMs / HOUR_MS) * HOUR_MS
}

// First of the twelve hour buckets, the oldest bar on the chart.
function chartFromMs(nowMs) {
    return hourStartMs(nowMs) - (BAR_COUNT - 1) * HOUR_MS
}

// Reply of GetHealthDataAggregated("steps", ...) -> twelve step counts,
// oldest first. The store reports AVG and COUNT per bucket, so the sum is
// their product; hours without samples stay 0.
function parseStepBuckets(reply, nowMs) {
    var rows = JSON.parse(reply)
    if (!Array.isArray(rows))
        throw new Error("Hourly steps reply is not a list")
    var from = chartFromMs(nowMs)
    var values = []
    for (var i = 0; i < BAR_COUNT; ++i)
        values.push(0)
    for (var r = 0; r < rows.length; ++r) {
        var row = rows[r]
        if (!row || !isFinite(row.ts) || !isFinite(row.avg)
                || !isFinite(row.count) || row.count < 0 || row.avg < 0)
            throw new Error("Malformed hourly steps row")
        var index = Math.round((row.ts - from) / HOUR_MS)
        if (index < 0 || index >= BAR_COUNT || row.ts !== from + index * HOUR_MS)
            continue
        values[index] += Math.round(row.avg * row.count)
    }
    return values
}

function peakOf(values) {
    var peak = 0
    for (var i = 0; values && i < values.length; ++i)
        peak = Math.max(peak, values[i])
    return peak
}

// Lit segments per column, 0..BAR_ROWS; any steps light at least one.
function barLevels(values) {
    var levels = []
    var scale = Math.max(peakOf(values), MIN_SCALE)
    for (var i = 0; i < BAR_COUNT; ++i) {
        var v = values && values[i] > 0 ? values[i] : 0
        levels.push(v === 0 ? 0
            : Math.max(1, Math.min(BAR_ROWS, Math.ceil(v / scale * BAR_ROWS))))
    }
    return levels
}

// Right-aligned LCD text of `cells` characters. Unknown shows dashes.
function cellText(value, cells) {
    var text
    if (typeof value !== "number" || !isFinite(value) || value < 0)
        text = "--"
    else
        text = String(Math.min(Math.floor(value), Math.pow(10, cells) - 1))
    while (text.length < cells)
        text = " " + text
    return text
}

function heartRateLabel(known, ageMs) {
    if (!known || !isFinite(ageMs) || ageMs < 10 * 60000)
        return "HR"
    var minutes = Math.floor(ageMs / 60000)
    if (minutes < 60)
        return "HR " + minutes + "M"
    var hours = Math.floor(minutes / 60)
    if (hours < 24)
        return "HR " + hours + "H"
    return "HR " + Math.min(99, Math.floor(hours / 24)) + "D"
}

// OpenWeatherMap condition code -> installed icon name. Same mapping as the
// stock weather faces, kept here so the face needs no sibling script: faces
// are loaded from a directory that only holds .qml files.
var WEATHER_ICONS = (function () {
    var table = {}
    var groups = [
        ["ios-thunderstorm", [200, 201, 202, 210, 211, 212, 221, 230, 231, 232]],
        ["ios-rainy", [300, 301, 302, 310, 311, 312, 313, 314, 321,
                       500, 501, 502, 503, 504, 520, 521, 522, 531]],
        ["ios-snow", [511, 600, 601, 602, 611, 612, 615, 616, 620, 621, 622, 903, 906]],
        ["ios-cloudy", [701, 711, 721, 731, 741, 751, 761, 802, 803, 804]],
        ["ios-sunny", [800, 905, 950, 951, 952, 953, 954, 955, 956]],
        ["ios-partly-sunny", [801]],
        ["ios-flame", [904]]
    ]
    for (var g = 0; g < groups.length; ++g)
        for (var i = 0; i < groups[g][1].length; ++i)
            table[groups[g][1][i]] = groups[g][0]
    return table
})()

// Icon for a condition code, or "" when the code is unknown.
function weatherIconName(owmId) {
    return WEATHER_ICONS[Math.round(Number(owmId))] || ""
}

// Weather is usable while the forecast the phone pushed still covers today
// and its condition code has an icon.
function weatherIconState(timestampSeconds, owmId, nowMs) {
    var stamp = Number(timestampSeconds)
    var id = Number(owmId)
    var day = Math.round((nowMs - stamp * 1000) / 86400000)
    var name = weatherIconName(id)
    var ready = stamp > 0 && isFinite(stamp) && day >= 0 && day < 5
        && isFinite(id) && name !== ""
    return { ready: ready, keyDay: Math.max(0, Math.min(4, isFinite(day) ? day : 0)),
             name: ready ? name : "" }
}

// ------------------------------------------------------------ painters

function glyphPolygons(x, y, w, h, t, slant) {
    var g = t * 0.14
    var half = t / 2
    var xl = x + half, xr = x + w - half
    var yt = y + half, ym = y + h / 2, yb = y + h - half
    var bottom = y + h

    function horizontal(yc) {
        return [[xl + g, yc], [xl + g + half, yc - half], [xr - g - half, yc - half],
                [xr - g, yc], [xr - g - half, yc + half], [xl + g + half, yc + half]]
    }
    function vertical(xc, y1, y2) {
        y1 += g
        y2 -= g
        return [[xc, y1], [xc + half, y1 + half], [xc + half, y2 - half],
                [xc, y2], [xc - half, y2 - half], [xc - half, y1 + half]]
    }
    var raw = {
        a: horizontal(yt), b: vertical(xr, yt, ym), c: vertical(xr, ym, yb),
        d: horizontal(yb), e: vertical(xl, ym, yb), f: vertical(xl, yt, ym),
        g: horizontal(ym)
    }
    var out = {}
    for (var name in raw) {
        out[name] = raw[name].map(function(p) {
            return [p[0] + (bottom - p[1]) * slant, p[1]]
        })
    }
    return out
}

function fillPolygon(ctx, points, dx, dy) {
    ctx.beginPath()
    ctx.moveTo(points[0][0] + dx, points[0][1] + dy)
    for (var i = 1; i < points.length; ++i)
        ctx.lineTo(points[i][0] + dx, points[i][1] + dy)
    ctx.closePath()
    ctx.fill()
}

// Shadow, then ink, so the lit shapes look raised off the glass. The
// offset points away from the upper-left light, matching the baked art.
function fillShapes(ctx, shapes, shadowPx) {
    ctx.fillStyle = SHADOW_FAR
    for (var i = 0; i < shapes.length; ++i)
        fillPolygon(ctx, shapes[i], shadowPx * 1.9, shadowPx * 2.4)
    ctx.fillStyle = SHADOW_NEAR
    for (i = 0; i < shapes.length; ++i)
        fillPolygon(ctx, shapes[i], shadowPx, shadowPx * 1.3)
    ctx.fillStyle = INK
    for (i = 0; i < shapes.length; ++i)
        fillPolygon(ctx, shapes[i], 0, 0)
}

// A row of seven segment cells in the top `heightFraction` of the canvas.
function paintDigits(ctx, width, height, text, cells, top, heightFraction) {
    ctx.clearRect(0, 0, width, height)
    var padX = width * 0.07
    var pitch = (width - 2 * padX) / cells
    var cellH = height * heightFraction
    var cellW = Math.min(pitch * 0.72, cellH * 0.62)
    var t = cellW * 0.22
    var slant = 0.11
    var lean = cellH * slant
    var ghosts = []
    var lit = []
    for (var i = 0; i < cells; ++i) {
        var x = padX + i * pitch + (pitch - cellW - lean) / 2
        var polys = glyphPolygons(x, height * top, cellW, cellH, t, slant)
        var on = GLYPHS[text.charAt(i)] || ""
        for (var s = 0; s < SEGMENT_NAMES.length; ++s) {
            var name = SEGMENT_NAMES[s]
            ghosts.push(polys[name])
            if (on.indexOf(name) >= 0)
                lit.push(polys[name])
        }
    }
    ctx.fillStyle = GHOST
    for (i = 0; i < ghosts.length; ++i)
        fillPolygon(ctx, ghosts[i], 0, 0)
    fillShapes(ctx, lit, Math.max(1, cellW * 0.045))
}

// ------------------------------------------------------------ dot matrix

function newFrame() {
    var frame = []
    for (var r = 0; r < MATRIX_ROWS; ++r) {
        var row = []
        for (var c = 0; c < MATRIX_COLS; ++c)
            row.push(0)
        frame.push(row)
    }
    return frame
}

function plot(frame, col, row) {
    if (row >= 0 && row < MATRIX_ROWS && col >= 0 && col < MATRIX_COLS)
        frame[row][col] = 1
}

function putGlyph(frame, ch, col, row) {
    var rows = FONT[ch]
    if (!rows)
        return
    for (var r = 0; r < rows.length; ++r)
        for (var c = 0; c < rows[r].length; ++c)
            if (rows[r].charAt(c) === "1")
                plot(frame, col + c, row + r)
}

function weekdayName(day) {
    return WEEKDAYS[((Math.floor(day) % 7) + 7) % 7] || WEEKDAYS[0]
}

// What the matrix shows: the weekday name, a week strip with today raised,
// and 12 hourly step bars on a baseline that ticks every three hours.
// `levels` is null while the step history is unknown: the baseline is then
// dashed and no bar lights, so "no data" never looks like "no steps".
function matrixFrame(day, levels) {
    var frame = newFrame()
    var name = weekdayName(day)
    for (var i = 0; i < name.length; ++i)
        putGlyph(frame, name.charAt(i), TEXT_FIRST_COL + i * 6, TEXT_FIRST_ROW)
    var today = ((Math.floor(day) % 7) + 7) % 7
    for (var d = 0; d < 7; ++d) {
        var col = WEEK_FIRST_COL + d * 2
        plot(frame, col, BAR_BASE_ROW + 1)
        if (d === today) {
            plot(frame, col, BAR_BASE_ROW)
            plot(frame, col, BAR_BASE_ROW - 1)
        }
    }
    for (var b = 0; b < BAR_COUNT; ++b) {
        var x = BAR_FIRST_COL + b * 2
        if (levels) {
            plot(frame, x, BAR_BASE_ROW)
            plot(frame, x + 1, BAR_BASE_ROW)
        } else if (b % 2 === 0) {
            plot(frame, x, BAR_BASE_ROW)
        }
        var count = levels ? levels[b] : 0
        for (var r = 1; r <= count && r <= BAR_ROWS; ++r)
            plot(frame, x, BAR_BASE_ROW - r)
        if ((BAR_COUNT - 1 - b) % 3 === 0)
            plot(frame, x, BAR_BASE_ROW + 1)
    }
    return frame
}

// The glass is a hexagon: its two top corners are cut. Cells whose centre
// falls in a cut (plus a margin) are neither drawn nor ghosted.
function matrixCellVisible(xn, yn, marginN) {
    var cutX = 0.1207
    var cutY = 0.3143
    if (yn < cutY) {
        var edge = cutX * (1 - yn / cutY) + marginN
        if (xn < edge || xn > 1 - edge)
            return false
    }
    return true
}

// Ghost dots everywhere, then lit dots over a two step shadow so they
// look raised off the glass (light from the upper left, like the baked art).
function paintMatrix(ctx, width, height, frame) {
    ctx.clearRect(0, 0, width, height)
    var pitch = Math.min(width * 0.90 / MATRIX_COLS, height * 0.90 / MATRIX_ROWS)
    var originX = (width - pitch * MATRIX_COLS) / 2
    var originY = (height - pitch * MATRIX_ROWS) / 2
    var dot = pitch * 0.78
    var inset = (pitch - dot) / 2
    var marginN = pitch * 0.7 / width
    var shadow = Math.max(0.6, pitch * 0.14)
    var ghosts = []
    var lit = []
    for (var r = 0; r < MATRIX_ROWS; ++r) {
        var y = originY + r * pitch + inset
        for (var c = 0; c < MATRIX_COLS; ++c) {
            var x = originX + c * pitch + inset
            if (!matrixCellVisible((x + dot / 2) / width, (y + dot / 2) / height, marginN))
                continue
            ghosts.push([x, y])
            if (frame && frame[r] && frame[r][c])
                lit.push([x, y])
        }
    }
    function fillDots(points, dx, dy) {
        ctx.beginPath()
        for (var i = 0; i < points.length; ++i)
            ctx.rect(points[i][0] + dx, points[i][1] + dy, dot, dot)
        ctx.fill()
    }
    ctx.fillStyle = GHOST
    fillDots(ghosts, 0, 0)
    ctx.fillStyle = SHADOW_FAR
    fillDots(lit, shadow * 1.9, shadow * 2.4)
    ctx.fillStyle = SHADOW_NEAR
    fillDots(lit, shadow, shadow * 1.3)
    ctx.fillStyle = INK
    fillDots(lit, 0, 0)
}
