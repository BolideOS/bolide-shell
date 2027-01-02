/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * GlanceData.js: turns a catalogue entry (GlanceCatalog.js), the record
 * Fitness publishes for it and, for the system glances, the patch a lazy
 * source built, into the plain model GlanceCard.qml draws:
 *
 *   { id, title, icon, accent, layout, noData, bar, spark, textLeft,
 *     textRight, items: [{icon, text}] }
 *
 *   spark = { values: [number], min, max } or null: the history graph of the
 *         heart-rate glance, drawn by GlanceSpark.qml (0 = no reading)
 *
 *   bar = { track, gaps, marker, segments: [{from, to, color, thick}] }
 *         from/to/marker are 0..1 along the bar; colours are keys that
 *         GlanceStyle.resolve() turns into opaque colours.
 *
 * Pure functions only: no timers, no I/O, no sizes or colours (those are in
 * GlanceStyle.qml). The wall-clock time arrives in `ctx.now` (ms), so the
 * result depends on nothing else; the lists re-evaluate it when a glance
 * becomes visible or its data changes, never on a clock.
 *
 * Source patches:
 *   calendar       { state, events: [{start, end, title}] }       (ms)
 *   notifications  { state, times: [ms or null, one per notification] }
 *   weather        { state, id, minK, maxK }
 *   sun            { state, kind, untilMs, sunriseMs, sunsetMs, progress }
 *   alarm          { state, alarms: [{nextMs}], nextDayOffset, use12h }
 *   music          { state, hasTrack, playing, title }
 * `state` is "pending" until the source has loaded, "ready" with data and
 * "failed" when the source could not load; a failed source degrades the card
 * to its name (it still opens its app).
 *
 * BSD License — see project root for full text.
 */

.pragma library

var noDataText = "No data"
var baselineText = "Building baseline"
var noEventsText = "No more events today"
var noValueText = "--"
var maxCountShown = 99
var todayText = " today"
var maxAlarmTimes = 3
var maxAlarmTimes12h = 2
var noAlarmsText = "No alarms"
var noMusicText = "Nothing playing"
var shortWeekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

var stageNames = ["deep", "light", "rem", "awake"]

// OpenWeatherMap condition ids (what weatherfetch stores) to a short word.
var conditions = [
    { "lo": 200, "hi": 232, "text": "Thunderstorm" },
    { "lo": 300, "hi": 321, "text": "Drizzle" },
    { "lo": 500, "hi": 504, "text": "Rain" },
    { "lo": 511, "hi": 511, "text": "Freezing rain" },
    { "lo": 520, "hi": 531, "text": "Showers" },
    { "lo": 600, "hi": 622, "text": "Snow" },
    { "lo": 701, "hi": 701, "text": "Mist" },
    { "lo": 711, "hi": 711, "text": "Smoke" },
    { "lo": 721, "hi": 721, "text": "Haze" },
    { "lo": 731, "hi": 731, "text": "Dust" },
    { "lo": 741, "hi": 741, "text": "Fog" },
    { "lo": 751, "hi": 751, "text": "Sand" },
    { "lo": 761, "hi": 761, "text": "Dust" },
    { "lo": 762, "hi": 762, "text": "Ash" },
    { "lo": 771, "hi": 771, "text": "Squalls" },
    { "lo": 781, "hi": 781, "text": "Tornado" },
    { "lo": 800, "hi": 800, "text": "Clear" },
    { "lo": 801, "hi": 802, "text": "Partly cloudy" },
    { "lo": 803, "hi": 803, "text": "Cloudy" },
    { "lo": 804, "hi": 804, "text": "Overcast" }
]

// ---- small helpers -------------------------------------------------------

function isNumber(value) {
    return typeof value === "number" && isFinite(value)
}

function numberOf(value, fallback) {
    var n = Number(value)
    return value !== undefined && value !== null && value !== ""
        && isFinite(n) ? n : fallback
}

function clamp01(value) {
    return Math.max(0, Math.min(1, value))
}

function pad2(value) {
    return (value < 10 ? "0" : "") + value
}

// 4210 -> "4,210"; leaves anything that is not a plain number alone.
function formatNumber(value) {
    var text = String(value)
    var parts = /^(-?)(\d+)(\.\d+)?$/.exec(text)
    if (!parts)
        return text
    // Grouped by hand: Qt's JS engine mishandles the empty-match regex
    // replace this would otherwise be.
    var digits = parts[2]
    var grouped = ""
    for (var i = 0; i < digits.length; i++) {
        if (i > 0 && (digits.length - i) % 3 === 0)
            grouped += ","
        grouped += digits.charAt(i)
    }
    return parts[1] + grouped + (parts[3] || "")
}

// 390 -> "6h 30m", 45 -> "45m", 360 -> "6h".
function durationText(minutes) {
    var total = Math.round(numberOf(minutes, 0))
    if (total <= 0)
        return noValueText
    var hours = Math.floor(total / 60)
    var rest = total % 60
    if (hours === 0)
        return rest + "m"
    return hours + "h" + (rest > 0 ? " " + rest + "m" : "")
}

// "12 min ago", "2 h ago", "3 d ago"; `sinceSeconds` is an epoch time.
function ageText(nowMs, sinceSeconds) {
    var seconds = nowMs / 1000 - sinceSeconds
    if (!(seconds >= 60))
        return "now"
    var minutes = Math.floor(seconds / 60)
    if (minutes < 60)
        return minutes + " min ago"
    var hours = Math.floor(minutes / 60)
    if (hours < 24)
        return hours + " h ago"
    return Math.floor(hours / 24) + " d ago"
}

function formatTime(ms, use12h) {
    var date = new Date(ms)
    var hours = date.getHours()
    var minutes = pad2(date.getMinutes())
    if (!use12h)
        return pad2(hours) + ":" + minutes
    var hours12 = hours % 12
    return pad2(hours12 === 0 ? 12 : hours12) + ":" + minutes
        + (hours < 12 ? " AM" : " PM")
}

function conditionText(id) {
    var n = numberOf(id, -1)
    for (var i = 0; i < conditions.length; i++) {
        if (n >= conditions[i].lo && n <= conditions[i].hi)
            return conditions[i].text
    }
    return noValueText
}

// Kelvin as the weather app stores it (it subtracts 273) -> whole degrees.
function degrees(kelvin, fahrenheit) {
    var celsius = kelvin - 273
    return Math.round(fahrenheit ? celsius * 9 / 5 + 32 : celsius)
}

function temperatureText(minK, maxK, fahrenheit) {
    var low = degrees(minK, fahrenheit)
    var high = degrees(maxK, fahrenheit)
    return (low === high ? String(low) : low + "\u2013" + high)
        + "\u00B0" + (fahrenheit ? "F" : "C")
}

function usable(text) {
    return text !== undefined && text !== null
        && String(text) !== "" && String(text) !== noValueText
}

// A record with a real value (not missing, unavailable or "--").
function hasValue(record) {
    return !!record && record.available !== false && usable(record.value)
}

function valueText(record, withUnit) {
    if (!hasValue(record))
        return ""
    var text = formatNumber(record.value)
    if (withUnit && record.unit)
        text += " " + record.unit
    return text
}

// ---- bars ----------------------------------------------------------------

function emptyBar(gaps) {
    // Segments that touch (progress, timeline) sit on a track; segments
    // with gaps between them (scale, sleep stages) cover the bar themselves.
    return { "track": !gaps, "gaps": !!gaps, "marker": -1, "segments": [] }
}

// The segments of a scale: `w` weights normalised to the whole bar.
function bandSegments(bands, active, valid) {
    var total = 0
    for (var i = 0; i < bands.length; i++)
        total += bands[i].w
    var segments = []
    var at = 0
    for (var j = 0; j < bands.length; j++) {
        var from = at / total
        at += bands[j].w
        segments.push({
            "from": from,
            "to": at / total,
            "color": valid ? bands[j].color : "grey",
            "thick": valid && j === active
        })
    }
    return segments
}

// The band a reading falls in (the last band includes its upper end).
function bandIndex(bands, reading) {
    for (var i = 0; i < bands.length; i++) {
        if (reading < bands[i].hi)
            return i
    }
    return bands.length - 1
}

// 0..1 along the whole bar: linear inside the band the reading is in.
function bandMarker(bands, reading) {
    var index = bandIndex(bands, reading)
    var segments = bandSegments(bands, index, true)
    var band = bands[index]
    var inside = clamp01((reading - band.lo) / (band.hi - band.lo))
    return segments[index].from
        + (segments[index].to - segments[index].from) * inside
}

// ---- layouts -------------------------------------------------------------

function buildProgress(model, entry, record) {
    var valid = hasValue(record)
    var goal = valid ? numberOf(record.goal, 0) : 0
    var progress = 0
    if (valid) {
        var published = numberOf(record.progress, -1)
        var value = numberOf(record.value, NaN)
        if (published >= 0)
            progress = clamp01(published)
        else if (goal > 0 && isFinite(value))
            progress = clamp01(value / goal)
    }
    model.noData = !valid
    model.bar = emptyBar(false)
    if (!valid) {
        model.textLeft = entry.noDataText || noDataText
        return
    }
    if (progress > 0) {
        model.bar.segments.push({
            "from": 0, "to": progress, "color": entry.accent, "thick": true
        })
    }
    model.textLeft = valueText(record, entry.showUnit)
    if (entry.rightFromUnit && record.unit)
        model.textRight = String(record.unit)
    else if (goal > 0)
        model.textRight = "/ " + formatNumber(goal)
}

function gradeFor(progress, grades) {
    for (var i = 0; i < grades.length; i++) {
        if (progress >= grades[i].min)
            return grades[i]
    }
    return grades[grades.length - 1]
}

function buildQuality(model, entry, record) {
    var valid = hasValue(record) && numberOf(record.progress, -1) >= 0
    model.noData = !valid
    model.bar = emptyBar(false)
    if (!valid) {
        model.textLeft = entry.noDataText || noDataText
        return
    }
    var progress = clamp01(numberOf(record.progress, 0))
    var grade = gradeFor(progress, entry.grades || [])
    if (progress > 0) {
        model.bar.segments.push({
            "from": 0, "to": progress, "color": grade.color, "thick": true
        })
    }
    model.textLeft = grade.label
    model.textRight = valueText(record, entry.showUnit)
}

// The last reading with its recent history to the right (heart rate): the
// record's `sparkline` is a short list of slot values, 0 where nothing was
// measured, between `sparkMin` and `sparkMax`. With no history the value
// alone is shown.
var maxSparkSlots = 48

function buildSpark(model, entry, record) {
    var valid = hasValue(record)
    model.noData = !valid
    if (!valid) {
        model.textLeft = entry.noDataText || noDataText
        return
    }
    model.textLeft = valueText(record, entry.showUnit)
    var line = record.sparkline
    if (!line || !line.length)
        return
    var values = []
    var low = Infinity
    var high = -Infinity
    for (var i = 0; i < line.length && i < maxSparkSlots; i++) {
        var reading = Math.max(0, numberOf(line[i], 0))
        values.push(reading)
        if (reading > 0) {
            low = Math.min(low, reading)
            high = Math.max(high, reading)
        }
    }
    if (!(high > 0))
        return
    // A chart range the caller knows (the day's extremes) wins over the
    // slots', so the shape does not jump when the window slides.
    var min = numberOf(record.sparkMin, low)
    var max = numberOf(record.sparkMax, high)
    model.spark = { "values": values, "min": Math.min(min, low),
                    "max": Math.max(max, high) }
}

// The bands a scale is drawn with. A record may carry its own `bands`
// ([{lo, hi, label}], same count as the entry's) when the ranges depend on
// the person, e.g. the VO2 max bands of a given age and sex; the colours and
// widths stay the catalogue's.
function scaleBands(entry, record) {
    var bands = entry.bands || []
    var own = record ? record.bands : null
    if (!entry.bandsFromRecord || !isArrayLike(own)
            || own.length !== bands.length)
        return bands
    var merged = []
    for (var i = 0; i < bands.length; i++) {
        var lo = numberOf(own[i].lo, NaN)
        var hi = numberOf(own[i].hi, NaN)
        if (!isFinite(lo) || !isFinite(hi) || hi <= lo)
            return bands
        merged.push({
            "w": bands[i].w, "lo": lo, "hi": hi,
            "color": bands[i].color,
            "label": usable(own[i].label) ? String(own[i].label)
                                          : bands[i].label
        })
    }
    return merged
}

function isArrayLike(value) {
    return !!value && typeof value !== "string" && value.length !== undefined
}

// entry options of the scale layout:
//   valueFirst        value on the left, grade on the right
//   bandsFromRecord   see scaleBands()
//   leftFrom          the record field shown on the left (e.g. the 5k
//                     prediction); the value moves to the right
//   rightFrom         with leftFrom: the record field shown on the right
//                     instead of the value (Training Effect: anaerobic)
//   gradeInTitle      "<title> · <grade>" on the first line
function buildScale(model, entry, record) {
    var bands = scaleBands(entry, record)
    var reading = record ? numberOf(record.metric, -1) : -1
    var baselineMissing = !!record && record.hasBaseline === false
    var valid = !!record && record.available !== false
        && reading >= 0 && !baselineMissing && bands.length > 0
    var active = valid ? bandIndex(bands, reading) : -1
    model.noData = !valid
    model.bar = emptyBar(true)
    model.bar.segments = bandSegments(bands, active, valid)
    model.bar.marker = valid ? bandMarker(bands, reading) : -1

    var value = valueText(record, entry.showUnit)
    var grade
    if (valid)
        grade = bands[active].label
    else if (baselineMissing)
        grade = entry.baselineText || baselineText
    else
        grade = noDataText
    if (valid && entry.gradeInTitle)
        model.title = entry.title + " \u00b7 " + grade
    if (!valid && value === "") {
        model.textLeft = grade
        return
    }
    if (valid && entry.leftFrom) {
        var extra = record[entry.leftFrom]
        model.textLeft = usable(extra) ? String(extra) : grade
        var other = entry.rightFrom ? record[entry.rightFrom] : value
        model.textRight = usable(other) ? String(other) : value
        return
    }
    model.textLeft = entry.valueFirst ? value : grade
    model.textRight = entry.valueFirst ? grade : value
}

function stageColor(segment) {
    if (stageNames.indexOf(segment.stage) >= 0)
        return "stage:" + segment.stage
    return segment.color || "grey"
}

var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep",
              "Oct", "Nov", "Dec"]

// "12 Mar"
function dateText(ms) {
    var d = new Date(ms)
    return d.getDate() + " " + months[d.getMonth()]
}

// The date of a night that did not end today, else "": the newest night on
// record need not be the last one.
function olderNightText(endMs, nowMs) {
    return numberOf(endMs, 0) > 0 && numberOf(nowMs, 0) > 0
        && new Date(endMs).toDateString() !== new Date(nowMs).toDateString()
        ? dateText(endMs) : ""
}

function buildSleep(model, entry, record, patch, ctx) {
    var segments = []
    var bars = record && record.barSegments ? record.barSegments : []
    var total = 0
    for (var i = 0; i < bars.length; i++)
        total += Math.max(0, numberOf(bars[i].width, 0))
    var at = 0
    for (var j = 0; total > 0 && j < bars.length; j++) {
        var width = Math.max(0, numberOf(bars[j].width, 0))
        if (width > 0) {
            segments.push({
                "from": at / total,
                "to": (at + width) / total,
                "color": stageColor(bars[j]),
                "thick": true
            })
            at += width
        }
    }
    var score = record ? numberOf(record.score, -1) : -1
    var minutes = record ? numberOf(record.durationMinutes, -1) : -1
    var valid = !!record && record.available !== false
        && (segments.length > 0 || score >= 0 || minutes > 0)
    model.noData = !valid
    model.bar = emptyBar(true)
    if (!valid) {
        model.bar.track = true
        model.textLeft = noDataText
        return
    }
    model.bar.segments = segments
    // The time asleep leads (as on the reference glance), the score follows;
    // an older night says which one it was instead.
    var night = record.detail && record.detail.night
    model.textLeft = durationText(minutes)
    model.textRight = olderNightText(night ? night.endMs : 0, ctx.now)
        || (score >= 0 ? String(Math.round(score)) : "")
}

function buildStatus(model, entry, record) {
    var text = ""
    if (record && record.available !== false) {
        var primary = record[entry.textFrom || "value"]
        text = usable(primary) ? String(primary)
            : usable(record.label) ? String(record.label) : ""
    }
    model.noData = text === ""
    model.textLeft = text !== "" ? text : noDataText
}

function buildWeather(model, entry, patch, ctx) {
    var ready = !!patch && patch.state === "ready"
    model.noData = !ready
    if (!ready) {
        model.textLeft = noDataText
        return
    }
    model.textLeft = conditionText(patch.id)
    model.textRight = temperatureText(
        numberOf(patch.minK, 273), numberOf(patch.maxK, 273),
        !!ctx.fahrenheit)
}

function buildValuePair(model, entry, record, patch, ctx) {
    if (entry.source === "weather") {
        buildWeather(model, entry, patch, ctx)
        return
    }
    var left = ""
    var right = ""
    if (record && record.available !== false
            && record.valueLeft !== undefined) {
        left = usable(record.valueLeft) ? String(record.valueLeft) : ""
        right = usable(record.valueRight) ? String(record.valueRight) : ""
    } else if (hasValue(record)) {
        left = valueText(record, true)
        right = usable(record.label) ? String(record.label) : ""
    }
    model.noData = left === ""
    if (model.noData) {
        model.textLeft = record && usable(record.label)
            ? String(record.label) : (entry.noDataText || noDataText)
        return
    }
    model.textLeft = left
    model.textRight = right
}

function itemText(item, ctx) {
    if (isNumber(item.since))
        return ageText(ctx.now, item.since)
    return usable(item.value) ? String(item.value) : noValueText
}

function buildDualIcon(model, entry, record, patch, ctx) {
    var published = record && record.available !== false
        && record.items && record.items.length ? record.items : null
    var source = published || entry.items || []
    for (var i = 0; i < source.length; i++) {
        model.items.push({
            "icon": source[i].icon || "",
            "text": published ? itemText(source[i], ctx) : noValueText
        })
    }
}

function countText(count) {
    return count > maxCountShown ? maxCountShown + "+" : String(count)
}

// Notifications received today: the ones still in the list whose time is at
// or after local midnight (a notification without a time counts). The day
// comes from ctx.now, so it rolls over when the list is next shown.
function notificationsToday(times, now) {
    var start = new Date(now)
    start.setHours(0, 0, 0, 0)
    var today = 0
    for (var i = 0; i < times.length; i++) {
        if (!isNumber(times[i]) || times[i] >= start.getTime())
            today++
    }
    return today
}

function buildCounts(model, entry, record, patch, ctx) {
    var times = patch && patch.state === "ready" && patch.times
        ? Array.prototype.slice.call(patch.times) : []
    var today = notificationsToday(
        times, isNumber(ctx.now) ? ctx.now : Date.now())
    if (today > 0) {
        model.textLeft = countText(today) + todayText
    } else {
        model.noData = true
        model.textLeft = entry.noDataText || noDataText
    }
}

function buildTimeline(model, entry, record, patch, ctx) {
    var now = isNumber(ctx.now) ? ctx.now : Date.now()
    var dayStart = new Date(now)
    dayStart.setHours(0, 0, 0, 0)
    var dayEnd = new Date(dayStart.getTime())
    dayEnd.setDate(dayEnd.getDate() + 1)
    var start = dayStart.getTime()
    var span = dayEnd.getTime() - start

    var ready = !!patch && patch.state === "ready"
    model.noData = !ready
    model.bar = emptyBar(false)
    if (!ready) {
        model.textLeft = noDataText
        return
    }
    model.bar.marker = clamp01((now - start) / span)

    var events = Array.prototype.slice.call(patch.events || [])
    events = events.filter(function(e) { return isNumber(e.start) })
    events.sort(function(a, b) { return a.start - b.start })
    var next = null
    for (var i = 0; i < events.length; i++) {
        var from = events[i].start
        var to = Math.max(from, numberOf(events[i].end, from))
        if (from < dayEnd.getTime() && to >= start) {
            model.bar.segments.push({
                "from": clamp01((from - start) / span),
                "to": clamp01((to - start) / span),
                "color": entry.accent,
                "thick": true
            })
        }
        if (next === null && to >= now)
            next = events[i]
    }
    if (next === null) {
        model.textLeft = noEventsText
        return
    }
    model.textLeft = (formatTime(next.start, ctx.use12h) + " "
                      + String(next.title || "")).replace(/\s+$/, "")
}

// Sunrise and sunset with how far the daylight has got (Garmin's sun
// glance): the title carries the time to the next one, the bar the day.
function buildSun(model, entry, record, patch) {
    var state = patch ? patch.state : ""
    model.noData = state !== "ready"
    model.bar = emptyBar(false)
    if (state === "nolocation") {
        model.textLeft = entry.noDataText || noDataText
        return
    }
    if (state === "noevent") {
        model.textLeft = patch.up ? "Sun up all day" : "No sunrise today"
        return
    }
    if (state !== "ready") {
        model.textLeft = noDataText
        return
    }
    var minutes = Math.max(0, Math.round(patch.untilMs / 60000))
    model.title = (patch.kind === "sunset" ? "Sunset in " : "Sunrise in ")
        + durationText(minutes)
    model.bar.segments.push(
        { "from": 0, "to": 1, "color": entry.accent, "thick": false })
    model.bar.marker = clamp01(patch.progress)
    model.textLeft = formatTime(patch.sunriseMs, !!patch.use12h)
    model.textRight = formatTime(patch.sunsetMs, !!patch.use12h)
}

// The alarms that are switched on, soonest first, with the day of the
// soonest one on the right; the glance opens the Alarm app.
function buildAlarm(model, entry, record, patch) {
    var ready = !!patch && patch.state === "ready"
    var alarms = ready && patch.alarms
        ? Array.prototype.slice.call(patch.alarms) : []
    if (alarms.length === 0) {
        model.noData = true
        model.textLeft = ready ? (entry.noDataText || noAlarmsText)
                               : noDataText
        return
    }
    var use12h = !!patch.use12h
    var shown = alarms.slice(0, use12h ? maxAlarmTimes12h : maxAlarmTimes)
    var times = []
    for (var i = 0; i < shown.length; i++)
        times.push(formatTime(shown[i].nextMs, use12h))
    model.textLeft = times.join("  ")
    if (alarms.length > shown.length)
        model.textLeft += "  +" + (alarms.length - shown.length)
    var days = numberOf(patch.nextDayOffset, 0)
    model.textRight = days <= 0 ? "Today" : days === 1 ? "Tomorrow"
        : shortWeekdays[new Date(alarms[0].nextMs).getDay()]
}

// The song the Songs service has loaded and whether it is playing. Without a
// song the card says so. A tap opens Songs either way.
function buildMusic(model, entry, record, patch) {
    var ready = !!patch && patch.state === "ready"
    if (!ready || !patch.hasTrack) {
        model.noData = true
        model.textLeft = entry.noDataText || noMusicText
        return
    }
    model.textLeft = String(patch.title || "")
    model.textRight = patch.playing ? "Playing" : "Paused"
}

var builders = {
    "alarm": buildAlarm,
    "music": buildMusic,
    "sun": buildSun,
    "progress": buildProgress,
    "quality": buildQuality,
    "scale": buildScale,
    "spark": buildSpark,
    "sleep-stages": buildSleep,
    "status": buildStatus,
    "value-pair": buildValuePair,
    "dual-icon": buildDualIcon,
    "counts": buildCounts,
    "timeline": buildTimeline
}

// The model GlanceCard draws for one glance. `record` is the Fitness record
// (or null), `patch` the system source's data (or null).
function cardModel(entry, record, patch, ctx) {
    var model = {
        "id": entry.id,
        "title": entry.title,
        "icon": entry.icon,
        "accent": entry.accent,
        "layout": entry.layout,
        "noData": false,
        "bar": null,
        "spark": null,
        "textLeft": "",
        "textRight": "",
        "items": []
    }
    // A source that could not load: keep the card, drop the graph.
    if (patch && patch.state === "failed") {
        model.layout = "name-only"
        return model
    }
    var build = builders[entry.layout]
    if (build)
        build(model, entry, record || null, patch || null, ctx || {})
    return model
}

// True if the layout draws a graph line.
function hasBar(layout) {
    return layout === "progress" || layout === "quality"
        || layout === "scale" || layout === "sleep-stages"
        || layout === "timeline" || layout === "sun"
}
