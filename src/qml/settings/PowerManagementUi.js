.pragma library
.import "SyncSchedule.js" as SyncSchedule

// Shared helpers for the Power management page. Pure, side-effect free,
// so they can be covered directly with qmltestrunner (see
// tests/tst_powermanagementui.qml) without needing the full settings UI
// or a live powerd D-Bus connection.

// Format a screen-timeout value (milliseconds) the way the Power
// management page's timeout cycler displays it: sub-second values in ms,
// sub-minute values rounded to whole seconds, everything else in minutes.
function timeoutLabel(ms) {
    if (ms < 1000)
        return ms + " ms"
    if (ms < 60000)
        return Math.round(ms / 1000) + " s"
    return Math.round(ms / 60000) + " min"
}

function timeoutLabels(choicesMs) {
    var labels = []
    for (var i = 0; i < choicesMs.length; i++)
        labels.push(timeoutLabel(choicesMs[i]))
    return labels
}

// powerd's GetDisplayTimeoutChoicesMs answers {"choices":[5000,...]}.
// Returns the positive whole-millisecond values, or null when the reply
// has none, so the caller keeps its defaults.
function timeoutChoicesFromJson(json) {
    var parsed
    try {
        parsed = JSON.parse(json)
    } catch (error) {
        return null
    }
    if (!parsed || !Array.isArray(parsed.choices))
        return null
    var choices = parsed.choices.filter(function(ms) {
        return typeof ms === "number" && isFinite(ms)
            && Math.floor(ms) === ms && ms > 0
    })
    return choices.length > 0 ? choices : null
}

// ─── BAND mode schedule ───────────────────────────────────────────────
// The page talks to powerd's GetBandSchedule/SetBandSchedule. These helpers
// normalise the JSON reply, decide what the status line should say and
// build the partial-update payload. They return plain ids and values, never
// display text, so every user-visible string stays in QML where qsTr()
// can translate it.

var bandDefaultBedtimeMinute = 22 * 60
var bandDefaultWakeMinute = 8 * 60

// Reasons that make an "armed" schedule unable to work at all (as opposed
// to a condition that may well be gone by bedtime, such as the charger).
var bandBlockingVetoes = [
    "helper_missing", "exit_hook_missing", "rtc_invalid", "window_too_short"
]

// Order in which several simultaneous vetoes are reported.
var bandVetoPriority = [
    "helper_missing", "exit_hook_missing", "rtc_invalid", "window_too_short",
    "charger", "battery_low", "alarm_soon", "suppressed"
]

function validMinute(value, fallback) {
    return (typeof value === "number" && isFinite(value)
            && Math.floor(value) === value && value >= 0 && value < 1440)
        ? value : fallback
}

function validEpoch(value) {
    return (typeof value === "number" && isFinite(value) && value > 0)
        ? Math.floor(value) : 0
}

function validText(value) {
    return typeof value === "string" ? value : ""
}

// Parse a GetBandSchedule reply. Returns null for anything that is not a
// JSON object, so a garbled or empty reply is treated as "not available"
// rather than as a schedule full of defaults.
function bandInfoFromJson(text) {
    var raw
    try {
        raw = JSON.parse(text)
    } catch (error) {
        return null
    }
    if (!raw || typeof raw !== "object" || Array.isArray(raw))
        return null

    var vetoes = []
    if (Array.isArray(raw.vetoes)) {
        for (var i = 0; i < raw.vetoes.length; i++) {
            if (typeof raw.vetoes[i] === "string")
                vetoes.push(raw.vetoes[i])
        }
    }
    var last = raw.last && typeof raw.last === "object" ? raw.last : {}
    var minBattery = raw.min_battery_percent
    var estimateMin = Number(raw.estimated_percent_per_hour_min)
    var estimateMax = Number(raw.estimated_percent_per_hour_max)

    return {
        available: raw.available === true,
        enabled: raw.enabled === true,
        bedtimeMinute: validMinute(raw.bedtime_minute, bandDefaultBedtimeMinute),
        wakeMinute: validMinute(raw.wake_minute, bandDefaultWakeMinute),
        minBatteryPercent: (typeof minBattery === "number"
                            && isFinite(minBattery) && minBattery >= 0
                            && minBattery <= 100)
            ? Math.round(minBattery) : 0,
        heartRate: raw.heart_rate === true,
        heartRateSupported: raw.heart_rate_supported === true,
        tiltToWake: raw.tilt_to_wake === true,
        tiltToWakeSupported: typeof raw.tilt_to_wake === "boolean",
        state: validText(raw.state) || "disabled",
        nextEntryEpoch: validEpoch(raw.next_entry_epoch),
        nextWakeEpoch: validEpoch(raw.next_wake_epoch),
        vetoes: vetoes,
        last: {
            entryEpoch: validEpoch(last.entry_epoch),
            wakeEpoch: validEpoch(last.wake_epoch),
            reason: validText(last.reason) || "unknown",
            exitCause: validText(last.exit_cause) || "unknown",
            hook: validText(last.hook) || "unknown",
            detail: validText(last.detail)
        },
        estimateMin: isFinite(estimateMin) ? estimateMin : 0,
        estimateMax: isFinite(estimateMax) ? estimateMax : 0
    }
}

// Build the SetBandSchedule payload. Only the five writable keys with valid
// values are passed on, so a typo or an out-of-range minute can never reach
// powerd. Returns "" when nothing valid is left to send.
function bandUpdateJson(update) {
    var out = {}
    if (!update || typeof update !== "object")
        return ""
    if (typeof update.enabled === "boolean")
        out.enabled = update.enabled
    if (typeof update.heart_rate === "boolean")
        out.heart_rate = update.heart_rate
    if (typeof update.tilt_to_wake === "boolean")
        out.tilt_to_wake = update.tilt_to_wake
    if (validMinute(update.bedtime_minute, -1) >= 0)
        out.bedtime_minute = update.bedtime_minute
    if (validMinute(update.wake_minute, -1) >= 0)
        out.wake_minute = update.wake_minute
    var battery = update.min_battery_percent
    if (typeof battery === "number" && isFinite(battery)
            && Math.floor(battery) === battery && battery >= 0
            && battery <= 100)
        out.min_battery_percent = battery
    return Object.keys(out).length > 0 ? JSON.stringify(out) : ""
}

// "HH:MM" of a unix epoch (seconds) in the watch's local time.
function clockFromEpoch(epoch) {
    var date = new Date(epoch * 1000)
    return SyncSchedule.clockText(date.getHours() * 60 + date.getMinutes())
}

function startOfDay(date) {
    return new Date(date.getFullYear(), date.getMonth(), date.getDate())
}

// How to describe the day of the next power-off: "tonight", "today",
// "tomorrow", or "" when it is more than a day away (or unknown).
function bandDayWord(entryEpoch, nowEpoch) {
    if (!(entryEpoch > 0) || !(nowEpoch > 0))
        return ""
    var entry = new Date(entryEpoch * 1000)
    var now = new Date(nowEpoch * 1000)
    var days = Math.round(
        (startOfDay(entry) - startOfDay(now)) / 86400000)
    if (days === 0)
        return entry.getHours() >= 17 ? "tonight" : "today"
    // 00:30 seen from the evening before is still "tonight".
    if (days === 1)
        return entry.getHours() < 5 && now.getHours() >= 17
            ? "tonight" : "tomorrow"
    return ""
}

function firstBandVeto(vetoes, candidates) {
    for (var i = 0; i < candidates.length; i++) {
        if (vetoes.indexOf(candidates[i]) >= 0)
            return candidates[i]
    }
    return ""
}

// What the status line should say right now. Returns {id, tone, ...}:
//   unavailable  powerd reports the feature unusable
//   off          the schedule is switched off (nothing to say)
//   next         armed: bedtime / wake clock times and a day word
//   waiting      waiting for idle; reason is "idle", "screen" or "activity"
//   entering     powering off right now
//   failed       the last attempt failed; detail comes from powerd
//   skipped      suppressed; reason is the veto that applies
//   unknown      a state this build does not know (nothing to say)
// tone is "normal", "warn" or "bad".
function bandStatus(info, nowEpoch) {
    if (!info || !info.available)
        return {id: "unavailable", tone: "warn"}
    if (!info.enabled)
        return {id: "off", tone: "normal"}

    var blocking = firstBandVeto(info.vetoes, bandBlockingVetoes)
    switch (info.state) {
    case "armed":
        if (blocking !== "")
            return {id: "skipped", reason: blocking, tone: "warn",
                    minBatteryPercent: info.minBatteryPercent}
        return {
            id: "next",
            tone: "normal",
            bedtime: info.nextEntryEpoch > 0
                ? clockFromEpoch(info.nextEntryEpoch)
                : SyncSchedule.clockText(info.bedtimeMinute),
            wake: info.nextWakeEpoch > 0
                ? clockFromEpoch(info.nextWakeEpoch)
                : SyncSchedule.clockText(info.wakeMinute),
            day: bandDayWord(info.nextEntryEpoch, nowEpoch)
        }
    case "waiting_idle":
        if (blocking !== "")
            return {id: "skipped", reason: blocking, tone: "warn",
                    minBatteryPercent: info.minBatteryPercent}
        return {
            id: "waiting",
            tone: "normal",
            reason: info.vetoes.indexOf("display_on") >= 0 ? "screen"
                : (info.vetoes.indexOf("lease") >= 0 ? "activity" : "idle")
        }
    case "entering":
        return {id: "entering", tone: "normal"}
    case "failed":
        return {id: "failed", tone: "bad", detail: info.last.detail}
    case "suppressed":
        var reason = firstBandVeto(info.vetoes, bandVetoPriority)
        return {
            id: "skipped",
            reason: reason !== "" ? reason : "unknown",
            tone: blocking !== "" ? "warn" : "normal",
            minBatteryPercent: info.minBatteryPercent
        }
    }
    return {id: "unknown", tone: "normal"}
}

// What the previous BAND night did, or null if there was none.
// id is "timer", "key", "charger", "ended" (woke for another or unknown
// reason) or "entered" (powered off but no wake was recorded); time is the
// "HH:MM" the timer woke it (or it started), else "". hook "fail" means
// powerd could not confirm the watch came back cleanly.
function bandLast(info) {
    if (!info || !info.last || info.last.entryEpoch <= 0)
        return null
    var last = info.last
    var id = last.exitCause === "rtc" ? "timer"
        : (last.exitCause === "key" ? "key"
        : (last.exitCause === "charger" ? "charger" : "ended"))
    if (last.wakeEpoch <= 0)
        id = "entered"
    return {
        id: id,
        time: id === "timer" ? clockFromEpoch(last.wakeEpoch)
            : (id === "entered" ? clockFromEpoch(last.entryEpoch) : ""),
        hook: last.hook,
        detail: last.detail,
        tone: last.hook === "fail" ? "bad" : "normal"
    }
}

// ─── Page sections and "Start now" ────────────────────────────────────

// The group of PowerManagementPage a deep link asks for; "" shows all.
function sectionGroup(key) {
    switch (key) {
    case "screen": return "screen"
    case "bluetooth":
    case "wifi":
    case "sync": return "radios"
    case "sleep": return "sleep"
    }
    return ""
}

// powerd's manual-entry limits (seconds).
var bandMinStaySeconds = 240
var bandMaxStaySeconds = 25200

// "Start now" stays off until the next wake-up time, within those limits.
function startNowSeconds(wakeMinute, nowEpoch) {
    var now = new Date(nowEpoch * 1000)
    var wake = new Date(now.getFullYear(), now.getMonth(), now.getDate(),
                        Math.floor(wakeMinute / 60), wakeMinute % 60)
    if (wake <= now)
        wake.setDate(wake.getDate() + 1)
    var seconds = Math.round((wake - now) / 1000)
    return Math.max(bandMinStaySeconds,
                    Math.min(bandMaxStaySeconds, seconds))
}

// The vetoes that also stop a manual entry (the lit screen, the bedtime
// window and an earlier cancel do not).
var bandStartVetoes = [
    "helper_missing", "exit_hook_missing", "rtc_invalid", "charger", "lease",
    "battery_low", "alarm_soon"
]

function startNowVeto(vetoes) {
    return firstBandVeto(vetoes, bandStartVetoes)
}

// EnterBand replies {"ok":bool,"detail":"..."}; a refusal for vetoes lists
// them as detail "vetoes=a,b".
function bandEnterReply(text) {
    var raw
    try {
        raw = JSON.parse(text)
    } catch (error) {
        raw = null
    }
    var detail = validText(raw && raw.detail)
    return {
        ok: !!raw && raw.ok === true,
        detail: detail,
        veto: detail.indexOf("vetoes=") === 0
            ? startNowVeto(detail.slice(7).split(",")) : ""
    }
}

function roundedPercent(value) {
    return Math.round(value * 10) / 10
}

// The "about 0.1-0.3% battery per hour" estimate as ids and numbers:
//   range   {lo, hi}
//   single  {value}      both ends round to the same figure
//   upto    {hi}         the low end rounds to zero
//   tiny                 under 0.1% per hour
//   none                 no usable estimate
function bandEstimate(minPerHour, maxPerHour) {
    var lo = Number(minPerHour)
    var hi = Number(maxPerHour)
    if (!isFinite(lo) || !isFinite(hi) || lo < 0 || hi <= 0 || hi < lo)
        return {kind: "none"}
    var loText = roundedPercent(lo)
    var hiText = roundedPercent(hi)
    if (hiText === 0)
        return {kind: "tiny"}
    if (loText === 0)
        return {kind: "upto", hi: hiText}
    if (loText === hiText)
        return {kind: "single", value: hiText}
    return {kind: "range", lo: loText, hi: hiText}
}

// ─── Workout power profiles ───────────────────────────────────────────

var workoutTypeOrder = [
    "outdoor_run", "outdoor_walk", "hike", "cycling", "ultra_hike",
    "indoor_run", "treadmill", "swimming", "strength", "yoga", "other"
]

function parsedJson(text) {
    try {
        return JSON.parse(text)
    } catch (error) {
        return null
    }
}

// GetWorkoutProfiles answers {"type":"profileId"}. Returns [{type,
// profileId}] with the known types first, or null for a broken reply.
function workoutAssignmentsFromJson(text) {
    var raw = parsedJson(text)
    if (!raw || typeof raw !== "object" || Array.isArray(raw))
        return null
    function rank(type) {
        var index = workoutTypeOrder.indexOf(type)
        return index < 0 ? workoutTypeOrder.length : index
    }
    return Object.keys(raw).sort(function(a, b) {
        return rank(a) - rank(b) || a.localeCompare(b)
    }).map(function(type) {
        return {type: type, profileId: validText(raw[type])}
    })
}

// GetWorkoutProfileChoices answers [{id, name, description, heart_rate_ms,
// gps_ms}], with 0 meaning off. Returns null for a broken reply.
function workoutChoicesFromJson(text) {
    var raw = parsedJson(text)
    if (!Array.isArray(raw))
        return null
    return raw.filter(function(choice) {
        return !!choice && validText(choice.id) !== ""
    }).map(function(choice) {
        return {
            id: choice.id,
            name: validText(choice.name) || readableName(choice.id),
            description: validText(choice.description),
            heartRateMs: Math.max(0, Number(choice.heart_rate_ms) || 0),
            gpsMs: Math.max(0, Number(choice.gps_ms) || 0)
        }
    })
}

// "stand_up_paddle" -> "Stand up paddle", for ids without a proper name.
function readableName(id) {
    var words = String(id).replace(/_/g, " ")
    return words.charAt(0).toUpperCase() + words.slice(1)
}
