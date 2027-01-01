/*
 * FaceModel.qml: everything the watchfaces from 025 on show, so a face only
 * draws. The clock ticks once a minute. Health data is read when the face
 * wakes and at minute changes; never in ambient mode, off screen or in a
 * picker preview (that shows sample data). There are no timers.
 *
 * Put it directly in the face; it reads the context of the shell.
 */

import QtQuick 2.12
import Nemo.DBus 2.0
import "FaceData.js" as FaceData

Item {
    id: model

    // The powerd metric whose history the face draws: "" (none), "steps"
    // (hours of today) or "hr" (heart rate of the last twelve hours).
    property string history: ""

    readonly property bool previewMode:
        typeof watchfacePreview !== "undefined" && watchfacePreview
    readonly property bool ambient:
        typeof displayAmbient !== "undefined" && displayAmbient
    readonly property bool awake: ready && visible && !previewMode && !ambient
        && (typeof watchfaceVisible === "undefined" || watchfaceVisible)
        && typeof wallClock !== "undefined" && wallClock.enabled

    // ---- clock ----
    readonly property date now: wallClock.time
    readonly property int hours: now.getHours()
    readonly property int minutes: now.getMinutes()
    readonly property string dayKey: Qt.formatDate(now, "yyyy-MM-dd")
    readonly property string minuteKey: dayKey + Qt.formatTime(now, " hh:mm")
    readonly property bool twelveHour:
        typeof use12H !== "undefined" && use12H.value
    readonly property string hourText: twelveHour
        ? String(hours % 12 === 0 ? 12 : hours % 12) : FaceData.pad2(hours)
    readonly property string minuteText: FaceData.pad2(minutes)
    readonly property string amPmText:
        twelveHour ? Qt.formatTime(now, "AP") : ""

    // ---- battery ----
    readonly property bool batteryKnown: previewMode
        || (typeof powerdDisplay !== "undefined" && powerdDisplay.batteryKnown)
    readonly property int batteryLevel: previewMode ? 78
        : batteryKnown ? powerdDisplay.batteryLevel : 0
    readonly property bool charging: !previewMode
        && typeof powerdDisplay !== "undefined"
        && powerdDisplay.chargingVisualActive
    readonly property string batteryText:
        batteryKnown ? batteryLevel + "%" : "--"

    // ---- health ----
    property int steps: previewMode ? 5480 : -1
    property int stepGoal: FaceData.DEFAULT_STEP_GOAL
    property int heartBpm: previewMode ? 72 : -1
    property real heartMs: 0
    // Active hours of today, -1 while unknown.
    property int activeHours: previewMode ? 6 : -1
    // {lo, hi} or null per half hour.
    property var heartSlots: []

    readonly property bool stepsKnown: steps >= 0
    readonly property string stepsText:
        stepsKnown ? steps.toLocaleString(Qt.locale(), "f", 0) : "--"
    readonly property real heartAgeMs: now.getTime() - heartMs
    readonly property bool heartKnown: heartBpm > 0
        && (previewMode || heartAgeMs < FaceData.HEART_EXPIRED_MS)
    readonly property bool heartStale:
        !previewMode && heartAgeMs >= FaceData.HEART_STALE_MS
    readonly property string heartText: heartKnown ? String(heartBpm) : "--"

    property bool ready: false
    property bool summaryPending: false
    property bool historyPending: false
    // Replies of an earlier activation or minute are asked for again.
    property int generation: 0
    property string shownDay: ""
    // What the loaded history was read for.
    property string historyKey: ""

    function call(method, args, pendingFlag, retry, done, failed) {
        var asked = generation
        model[pendingFlag] = true
        function finish(handler, value) {
            model[pendingFlag] = false
            if (!awake)
                return
            if (asked !== generation) {
                retry()
                return
            }
            try {
                handler(value)
            } catch (error) {
                console.warn("[Face] " + method + ": " + error)
                failed()
            }
        }
        health.typedCall(method, args,
            function(reply) { finish(done, reply) },
            function(error) { finish(function() { throw error }, "") })
    }

    function refresh() {
        if (!awake || summaryPending)
            return
        call("GetHealthSummary", [], "summaryPending", refresh,
            function(reply) {
                var summary = FaceData.parseSummary(reply, dayKey)
                shownDay = dayKey
                steps = summary.steps
                heartBpm = summary.heartBpm
                heartMs = summary.heartMs
                refreshHistory()
            }, function() {
                steps = -1
                heartBpm = -1
            })
    }

    // The history only changes with a new slot or a new reading.
    function refreshHistory() {
        if (!awake || historyPending || history === "")
            return
        var nowMs = now.getTime()
        var stepHistory = history === "steps"
        var from = stepHistory
            ? new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
            : FaceData.heartFromMs(nowMs)
        var key = from + "/" + (stepHistory ? steps : heartMs)
        if (key === historyKey)
            return
        call("GetHealthDataAggregated", [
                { "type": "s", "value": history },
                { "type": "x", "value": from },
                { "type": "x", "value": nowMs },
                { "type": "i", "value": stepHistory ? 60 : 30 }
            ], "historyPending", refreshHistory,
            function(reply) {
                if (stepHistory)
                    activeHours = FaceData.activeHours(reply)
                else
                    heartSlots = FaceData.heartSlots(reply, from)
                historyKey = key
            }, clearHistory)
    }

    function clearHistory() {
        activeHours = -1
        heartSlots = []
        historyKey = ""
    }

    // Fitness adapts the step goal; the ring uses the one of the Steps glance.
    function refreshGoal() {
        var goal = typeof glanceRegistry !== "undefined" && glanceRegistry
            && glanceRegistry.glanceValue
            ? Number(glanceRegistry.glanceValue(
                  "org.bolide.fitness", "steps", "goal")) : 0
        if (goal > 0 && isFinite(goal))
            stepGoal = Math.round(goal)
    }

    function wake() {
        ++generation
        if (!awake)
            return
        if (shownDay !== dayKey) {
            steps = -1
            clearHistory()
        }
        refresh()
    }

    onAwakeChanged: {
        if (awake)
            refreshGoal()
        wake()
    }
    onMinuteKeyChanged: wake()

    Component.onCompleted: {
        ready = true
        if (previewMode) {
            heartSlots = [
                {lo: 54, hi: 60}, {lo: 53, hi: 58}, {lo: 52, hi: 57},
                {lo: 54, hi: 61}, {lo: 58, hi: 74}, {lo: 64, hi: 88},
                {lo: 70, hi: 104}, {lo: 66, hi: 92}, {lo: 62, hi: 78},
                {lo: 60, hi: 73}, {lo: 61, hi: 76}, {lo: 64, hi: 84},
                {lo: 78, hi: 118}, {lo: 96, hi: 142}, {lo: 88, hi: 136},
                {lo: 70, hi: 101}, {lo: 64, hi: 82}, {lo: 62, hi: 77},
                {lo: 61, hi: 75}, {lo: 60, hi: 79}, {lo: 66, hi: 90},
                {lo: 64, hi: 83}, {lo: 62, hi: 78}, {lo: 65, hi: 76}
            ]
        } else if (typeof burnInProtectionManager !== "undefined") {
            burnInProtectionManager.widthOffset =
                Qt.binding(function() { return model.parent.width * 0.03 })
            burnInProtectionManager.heightOffset =
                Qt.binding(function() { return model.parent.height * 0.03 })
        }
    }

    DBusInterface {
        id: health
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: false
    }
}
