/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * AlarmGlance.js: what the Alarm glance shows: the times of the alarms that
 * are switched on, soonest first, and the day of the soonest one. Pure data
 * in, data out; the clock is an argument, so nothing here reads the time or
 * the alarm storage.
 *
 * The alarms come from nemo-qml-plugin-alarms (the AlarmsModel the Alarm app
 * itself uses, backed by timed). Its `daysOfWeek` is the string libtimed's
 * recurrence uses, one letter per day the alarm repeats on:
 *   S Sunday, m Monday, t Tuesday, w Wednesday, T Thursday, f Friday, s Saturday
 * (the letters are case sensitive: "mtwTf" is the weekdays, "sS" the
 * weekend). An empty string is a one-shot alarm: it rings at the next
 * hour:minute and then switches itself off.
 *
 * summary = { state: "ready", alarms: [{ hour, minute, nextMs, dayOffset }],
 *             nextMs, nextDayOffset }
 * `alarms` holds the enabled alarms, one per distinct time, soonest first;
 * `dayOffset` is the number of calendar days from today to the ring.
 *
 * BSD License - see project root for full text.
 */

.pragma library

var weekdayLetters = "SmtwTfs"
var dayMs = 86400000

function isNumber(value) {
    return typeof value === "number" && isFinite(value)
}

function runsOn(days, weekday) {
    var letters = String(days || "")
    return letters === "" || letters.indexOf(weekdayLetters.charAt(weekday)) >= 0
}

// True if `days` names at least one weekday (or is empty, a one-shot alarm).
function hasDays(days) {
    var letters = String(days || "")
    if (letters === "")
        return true
    for (var i = 0; i < letters.length; i++) {
        if (weekdayLetters.indexOf(letters.charAt(i)) >= 0)
            return true
    }
    return false
}

// The next time (ms) the alarm rings strictly after `nowMs`, or -1 if it
// never will. Looks at today and the following seven days, so a weekly alarm
// that has just gone off is found a week on.
function nextRing(nowMs, hour, minute, days) {
    if (!isNumber(nowMs) || !isNumber(hour) || !isNumber(minute)
            || hour < 0 || hour > 23 || minute < 0 || minute > 59
            || !hasDays(days))
        return -1
    var day = new Date(nowMs)
    day.setHours(0, 0, 0, 0)
    for (var offset = 0; offset <= 7; offset++) {
        var candidate = new Date(day.getFullYear(), day.getMonth(),
                                 day.getDate() + offset, hour, minute, 0, 0)
        if (candidate.getTime() > nowMs
                && runsOn(days, candidate.getDay()))
            return candidate.getTime()
    }
    return -1
}

// Whole calendar days from the day of `fromMs` to the day of `toMs`.
function dayOffset(fromMs, toMs) {
    var a = new Date(fromMs)
    var b = new Date(toMs)
    var from = new Date(a.getFullYear(), a.getMonth(), a.getDate())
    var to = new Date(b.getFullYear(), b.getMonth(), b.getDate())
    return Math.round((to.getTime() - from.getTime()) / dayMs)
}

// alarms = [{ hour, minute, enabled, days }]
function summary(nowMs, alarms) {
    var rings = []
    var seen = {}
    var list = alarms ? Array.prototype.slice.call(alarms) : []
    for (var i = 0; i < list.length; i++) {
        var alarm = list[i]
        if (!alarm || !alarm.enabled)
            continue
        var next = nextRing(nowMs, alarm.hour, alarm.minute, alarm.days)
        if (next < 0 || seen[next])
            continue
        seen[next] = true
        rings.push({
            "hour": alarm.hour,
            "minute": alarm.minute,
            "nextMs": next,
            "dayOffset": dayOffset(nowMs, next)
        })
    }
    rings.sort(function(a, b) { return a.nextMs - b.nextMs })
    return {
        "state": "ready",
        "alarms": rings,
        "nextMs": rings.length > 0 ? rings[0].nextMs : -1,
        "nextDayOffset": rings.length > 0 ? rings[0].dayOffset : -1
    }
}
