.pragma library

function clone(value) {
    return JSON.parse(JSON.stringify(value))
}

function metricDefaults(enabled) {
    return {
        "enabled": enabled === true,
        "minimum_mode": "low",
        "sampling_mode": "profile"
    }
}

function defaultHealthSettings() {
    return {
        "enabled": false,
        "heart_rate": metricDefaults(false),
        "steps": metricDefaults(false),
        "hrv": metricDefaults(false),
        "spo2": metricDefaults(false),
        "retention_days": 30
    }
}

function validMinimumMode(value) {
    var modes = ["low", "medium", "high"]
    return modes.indexOf(value) >= 0 ? value : "low"
}

function normalizeMetric(value) {
    var metric = value || {}
    var normalized = metricDefaults(metric.enabled === true)
    normalized.minimum_mode = validMinimumMode(metric.minimum_mode)

    var samplingMode = metric.sampling_mode || "profile"
    if (samplingMode === "10m_burst")
        samplingMode = "ten_minute_burst"
    if (samplingMode !== "profile" && samplingMode !== "ten_minute_burst")
        samplingMode = "profile"
    normalized.sampling_mode = samplingMode
    if (samplingMode === "ten_minute_burst") {
        normalized.minimum_mode = "low"
        normalized.cadence_seconds = 600
    }
    return normalized
}

function normalizeHealthSettings(value) {
    var source = value || {}
    var settings = defaultHealthSettings()
    settings.enabled = source.enabled === true
    settings.heart_rate = normalizeMetric(source.heart_rate)
    settings.steps = normalizeMetric(source.steps)

    // These capabilities are not available on Beluga and must not appear
    // enabled in shell-managed settings.
    settings.hrv = metricDefaults(false)
    settings.spo2 = metricDefaults(false)

    var retention = Number(source.retention_days)
    settings.retention_days = retention >= 1 && retention <= 365
        ? Math.round(retention) : 30
    return settings
}

function settingsFromJson(json) {
    var parsed = typeof json === "string" ? JSON.parse(json) : json
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed))
        throw new Error("Health settings reply was not an object")
    if (typeof parsed.enabled !== "boolean"
            || !parsed.heart_rate || !parsed.steps
            || typeof parsed.retention_days !== "number") {
        throw new Error("Health settings reply omitted required fields")
    }
    return normalizeHealthSettings(parsed)
}

function serializeHealthSettings(settings) {
    return JSON.stringify(normalizeHealthSettings(settings))
}

function healthSettingsEqual(left, right) {
    return serializeHealthSettings(left) === serializeHealthSettings(right)
}

function withMasterEnabled(settings, enabled) {
    var next = normalizeHealthSettings(settings)
    next.enabled = enabled === true
    return next
}

function withHardwareSteps(settings, enabled) {
    var next = normalizeHealthSettings(settings)
    next.steps.enabled = enabled === true
    next.steps.minimum_mode = "low"
    next.steps.sampling_mode = "profile"
    delete next.steps.cadence_seconds
    return next
}

function withHeartRateMode(settings, mode) {
    var next = normalizeHealthSettings(settings)
    if (mode === "off") {
        next.heart_rate.enabled = false
        delete next.heart_rate.cadence_seconds
        return next
    }

    next.heart_rate.enabled = true
    if (mode === "ten_minute_burst") {
        next.heart_rate.minimum_mode = "low"
        next.heart_rate.sampling_mode = "ten_minute_burst"
        next.heart_rate.cadence_seconds = 600
        return next
    }

    next.heart_rate.minimum_mode = validMinimumMode(mode)
    next.heart_rate.sampling_mode = "profile"
    delete next.heart_rate.cadence_seconds
    return next
}

function heartRateMode(settings) {
    var normalized = normalizeHealthSettings(settings)
    if (!normalized.heart_rate.enabled)
        return "off"
    if (normalized.heart_rate.sampling_mode === "ten_minute_burst")
        return "ten_minute_burst"
    return normalized.heart_rate.minimum_mode
}

function withRetentionDays(settings, days) {
    var next = normalizeHealthSettings(settings)
    var retention = Number(days)
    next.retention_days = retention >= 1 && retention <= 365
        ? Math.round(retention) : next.retention_days
    return next
}

function healthSaveResult(appliedSettings, requestedSettings, success, detail) {
    if (success === true) {
        var confirmed = normalizeHealthSettings(requestedSettings)
        return {
            "settings": confirmed,
            "message": "Applied by bolide-powerd",
            "fault": ""
        }
    }

    var rolledBack = normalizeHealthSettings(appliedSettings)
    return {
        "settings": rolledBack,
        "message": "Not applied",
        "fault": detail || "bolide-powerd rejected the health settings"
    }
}

function healthUnconfirmedResult(requestedSettings, detail) {
    return {
        "settings": normalizeHealthSettings(requestedSettings),
        "retrySettings": normalizeHealthSettings(requestedSettings),
        "pending": true,
        "message": "Unconfirmed",
        "fault": detail || "Write succeeded, but applied state is unconfirmed"
    }
}

function healthReadbackResult(requestedSettings, confirmedSettings, detail) {
    var intended = normalizeHealthSettings(requestedSettings)
    var confirmed = normalizeHealthSettings(confirmedSettings)
    if (healthSettingsEqual(intended, confirmed)) {
        return {
            "settings": confirmed,
            "retrySettings": null,
            "pending": false,
            "message": "Applied by bolide-powerd",
            "fault": ""
        }
    }

    return {
        "settings": confirmed,
        "retrySettings": intended,
        "pending": false,
        "message": "Daemon state verified",
        "fault": detail
            || "Write was not verified; retry the intended settings"
    }
}

function retentionValues(currentDays) {
    var presets = [1, 7, 30, 90, 365]
    var current = Number(currentDays)
    if (current >= 1 && current <= 365
            && presets.indexOf(Math.round(current)) < 0) {
        presets.push(Math.round(current))
    }
    presets.sort(function(left, right) { return left - right })
    return presets
}

function profilesFromJson(json) {
    var profiles = typeof json === "string" ? JSON.parse(json) : json
    if (!Array.isArray(profiles))
        throw new Error("Profile list reply was not an array")
    return profiles
}

function profileFromJson(json) {
    var profile = typeof json === "string" ? JSON.parse(json) : json
    if (!profile || typeof profile !== "object" || Array.isArray(profile))
        throw new Error("Profile reply was not an object")
    if (typeof profile.id !== "string" || profile.id === ""
            || typeof profile.name !== "string" || profile.name === "") {
        throw new Error("Profile reply omitted id or name")
    }
    return profile
}

function batteryHistoryFromJson(json) {
    var history = typeof json === "string" ? JSON.parse(json) : json
    if (!Array.isArray(history))
        throw new Error("Battery history reply was not an array")

    var normalized = []
    for (var i = 0; i < history.length; ++i) {
        var entry = history[i]
        if (!entry || typeof entry !== "object" || Array.isArray(entry))
            throw new Error("Battery history entry " + i + " was not an object")
        if (typeof entry.timestamp !== "number"
                || !isFinite(entry.timestamp)
                || Math.floor(entry.timestamp) !== entry.timestamp
                || entry.timestamp <= 0) {
            throw new Error("Battery history entry " + i
                + " had an invalid timestamp")
        }
        if (typeof entry.level !== "number"
                || !isFinite(entry.level)
                || entry.level < 0 || entry.level > 100) {
            throw new Error("Battery history entry " + i
                + " had an invalid level")
        }
        if (typeof entry.charging !== "boolean")
            throw new Error("Battery history entry " + i
                + " omitted charging state")
        if (entry.charger_connected !== undefined
                && typeof entry.charger_connected !== "boolean") {
            throw new Error("Battery history entry " + i
                + " had an invalid charger connection state")
        }
        if (entry.screen_on !== undefined
                && typeof entry.screen_on !== "boolean") {
            throw new Error("Battery history entry " + i
                + " had an invalid screen-on state")
        }
        if (entry.workout_active !== undefined
                && typeof entry.workout_active !== "boolean") {
            throw new Error("Battery history entry " + i
                + " had an invalid workout state")
        }
        if (typeof entry.profile !== "string")
            throw new Error("Battery history entry " + i
                + " omitted the profile")

        var normalizedEntry = {
            "timestamp": entry.timestamp,
            "level": entry.level,
            "charging": entry.charging,
            "profile": entry.profile
        }
        if (entry.charger_connected !== undefined)
            normalizedEntry.charger_connected = entry.charger_connected
        if (entry.screen_on !== undefined)
            normalizedEntry.screen_on = entry.screen_on
        if (entry.workout_active !== undefined)
            normalizedEntry.workout_active = entry.workout_active
        normalized.push(normalizedEntry)
    }

    normalized.sort(function(left, right) {
        return left.timestamp - right.timestamp
    })
    return normalized
}

function currentStateFromJson(json) {
    var state = typeof json === "string" ? JSON.parse(json) : json
    if (!state || typeof state !== "object" || Array.isArray(state))
        throw new Error("Current state reply was not an object")
    if (state.battery !== undefined
            && (!state.battery || typeof state.battery !== "object"
                || Array.isArray(state.battery))) {
        throw new Error("Current state battery value was not an object")
    }
    return state
}

function batteryTelemetry(currentState) {
    var battery = currentState && currentState.battery
        && typeof currentState.battery === "object"
        && !Array.isArray(currentState.battery)
        ? currentState.battery : {}
    var level = Number(battery.level)
    var healthPercent = Number(battery.health_percent)
    var learnedCapacityMah = Number(battery.learned_capacity_mah)
    var designCapacityMah = Number(battery.design_capacity_mah)
    var cycleCount = Number(battery.cycle_count)
    var chargeLimitPercent = Number(battery.charge_limit_percent)
    var chargeLimitKnown = typeof battery.charge_limit_enabled === "boolean"
        && typeof battery.charge_limit_percent === "number"
        && isFinite(chargeLimitPercent)
        && chargeLimitPercent >= 50 && chargeLimitPercent <= 100
    // The gauge can read a little above the design capacity on a fresh cell;
    // show that as 100% rather than hiding the indicator.
    var healthKnown = typeof battery.health_percent === "number"
        && isFinite(healthPercent) && healthPercent >= 0
        && healthPercent <= 150

    return {
        "levelKnown": typeof battery.level === "number"
            && isFinite(level) && level >= 0 && level <= 100,
        "level": level,
        "chargingKnown": typeof battery.charging === "boolean",
        "charging": battery.charging === true,
        "chargerConnectedKnown":
            typeof battery.charger_connected === "boolean",
        "chargerConnected": battery.charger_connected === true,
        "chargeLimitKnown": chargeLimitKnown,
        "chargeLimit": chargeLimitKnown && battery.charge_limit_enabled
            ? chargeLimitPercent : 100,
        "chargingPaused": battery.charging_paused === true,
        "healthPercentKnown": healthKnown,
        "healthPercent": healthKnown ? Math.min(100, healthPercent) : healthPercent,
        "learnedCapacityKnown":
            typeof battery.learned_capacity_mah === "number"
            && isFinite(learnedCapacityMah) && learnedCapacityMah > 0,
        "learnedCapacityMah": learnedCapacityMah,
        "designCapacityKnown":
            typeof battery.design_capacity_mah === "number"
            && isFinite(designCapacityMah) && designCapacityMah > 0,
        "designCapacityMah": designCapacityMah,
        "cycleCountKnown": typeof battery.cycle_count === "number"
            && isFinite(cycleCount) && cycleCount >= 0,
        "cycleCount": cycleCount,
        "healthConfidence":
            typeof battery.health_confidence === "string"
            ? battery.health_confidence : "unavailable",
        "hardwareRevision":
            typeof battery.hardware_revision === "string"
            ? battery.hardware_revision : "",
        "capacitySource":
            typeof battery.capacity_source === "string"
            ? battery.capacity_source : ""
    }
}

function emptyBatteryPrediction() {
    return {
        "charging": null,
        "hoursToFull": -1,
        "hoursRemaining": -1,
        "drainRatePerHour": 0,
        "confidence": "unavailable"
    }
}

function batteryPredictionFromJson(json) {
    var prediction = typeof json === "string" ? JSON.parse(json) : json
    if (!prediction || typeof prediction !== "object"
            || Array.isArray(prediction)) {
        throw new Error("Battery prediction reply was not an object")
    }

    var normalized = emptyBatteryPrediction()
    if (prediction.charging !== undefined) {
        if (typeof prediction.charging !== "boolean")
            throw new Error("Battery prediction charging value was invalid")
        normalized.charging = prediction.charging
    }

    var numericFields = [
        ["hours_to_full", "hoursToFull"],
        ["hours_remaining", "hoursRemaining"],
        ["drain_rate_per_hour", "drainRatePerHour"]
    ]
    for (var i = 0; i < numericFields.length; ++i) {
        var sourceName = numericFields[i][0]
        var targetName = numericFields[i][1]
        if (prediction[sourceName] === undefined)
            continue
        if (typeof prediction[sourceName] !== "number"
                || !isFinite(prediction[sourceName])) {
            throw new Error("Battery prediction " + sourceName
                + " value was invalid")
        }
        normalized[targetName] = prediction[sourceName]
    }

    if (prediction.confidence !== undefined) {
        if (typeof prediction.confidence !== "string")
            throw new Error("Battery prediction confidence value was invalid")
        normalized.confidence = prediction.confidence
    }
    return normalized
}

function profileActivationResult(activeProfileId, requestedProfileId, success,
                                 detail) {
    if (success === true) {
        return {
            "activeProfileId": requestedProfileId,
            "pendingProfileId": "",
            "fault": "",
            "confirmed": true
        }
    }

    return {
        "activeProfileId": activeProfileId,
        "pendingProfileId": "",
        "fault": detail || "Profile activation failed; the previous profile remains active",
        "confirmed": false
    }
}

function profileReadbackResult(requestedProfileId, appliedProfileId) {
    var requested = String(requestedProfileId || "")
    var applied = String(appliedProfileId || "")
    if (!applied) {
        return profileUnconfirmedResult(requested, false,
            "Profile activation read-back did not return an active ID")
    }

    var confirmed = applied === requested
    return {
        "activeProfileId": applied,
        "pendingProfileId": "",
        "fault": confirmed
            ? ""
            : "Requested profile " + requested
                + " was not applied; " + applied + " is active",
        "confirmed": confirmed,
        "unconfirmed": false
    }
}

function profileUnconfirmedResult(requestedProfileId, matchingSignalSeen, detail) {
    var requested = String(requestedProfileId || "")
    if (matchingSignalSeen === true) {
        return {
            "activeProfileId": requested,
            "pendingProfileId": "",
            "fault": "",
            "confirmed": true,
            "unconfirmed": false
        }
    }

    return {
        "activeProfileId": "",
        "pendingProfileId": requested,
        "fault": detail || "Profile activation is unconfirmed; intended profile "
            + requested,
        "confirmed": false,
        "unconfirmed": true
    }
}

function latestAuditReason(sensorDiagnostics, sensorName, eventNames) {
    var audit = sensorDiagnostics && sensorDiagnostics.audit
        ? sensorDiagnostics.audit : []
    for (var i = audit.length - 1; i >= 0; --i) {
        var event = audit[i] || {}
        if (event.sensor !== sensorName)
            continue
        if (eventNames.indexOf(event.event) < 0)
            continue
        var reason = event.details && event.details.reason
            ? event.details.reason : event.details && event.details.fault
        if (reason)
            return String(reason).replace(/_/g, " ")
    }
    return ""
}

function sampleAgeLabel(sourceTimestampMs, nowMs) {
    var timestamp = Number(sourceTimestampMs)
    if (!(timestamp > 0))
        return "No accepted sample reported"
    var ageSeconds = Math.max(0, Math.floor((Number(nowMs) - timestamp) / 1000))
    if (ageSeconds < 60)
        return "Last accepted " + ageSeconds + " s ago"
    if (ageSeconds < 3600)
        return "Last accepted " + Math.floor(ageSeconds / 60) + " min ago"
    if (ageSeconds < 86400)
        return "Last accepted " + Math.floor(ageSeconds / 3600) + " h ago"
    return "Last accepted " + Math.floor(ageSeconds / 86400) + " d ago"
}

function diagnosticsAvailable(diagnostics) {
    return diagnostics && (typeof diagnostics.backend === "string"
        || diagnostics.health !== undefined
        || diagnostics.leases !== undefined)
}

function leaseSummary(diagnostics, sensorName) {
    if (!diagnosticsAvailable(diagnostics))
        return "Diagnostics unavailable"

    var leases = diagnostics && diagnostics.leases ? diagnostics.leases : []
    var count = 0
    for (var i = 0; i < leases.length; ++i) {
        if (leases[i].sensor === sensorName)
            ++count
    }

    var applied = diagnostics && diagnostics.applied
        ? diagnostics.applied[sensorName] : null
    var pending = diagnostics && diagnostics.pending_sensor_states
        ? diagnostics.pending_sensor_states.indexOf(sensorName) >= 0 : false

    if (!applied && count === 0 && !pending)
        return "No active lease reported"

    var interval = applied && Number(applied.applied_interval_ms) > 0
        ? Math.round(Number(applied.applied_interval_ms) / 1000) + " s interval"
        : "inactive interval"
    var verification = applied && applied.state_verified === true
        ? "verified" : "not verified"
    return count + " lease(s), " + interval + ", " + verification
}

function hrMissReason(diagnostics) {
    if (!diagnosticsAvailable(diagnostics))
        return "Unavailable"
    var health = diagnostics && diagnostics.health ? diagnostics.health : {}
    var reason = latestAuditReason(
        diagnostics, "heart_rate", ["hr_burst_missed", "lease_rejected"])
    if (reason)
        return reason
    return Number(health.hr_misses) > 0
        ? "No reason in the retained diagnostic audit" : "None reported"
}

function stepMissReason(diagnostics) {
    if (!diagnosticsAvailable(diagnostics))
        return "Unavailable"
    var health = diagnostics && diagnostics.health ? diagnostics.health : {}
    var reason = latestAuditReason(
        diagnostics, "step_count",
        ["step_sample_fault", "step_counter_unavailable", "lease_rejected"])
    if (reason)
        return reason
    if (health.step_fault)
        return String(health.step_fault).replace(/_/g, " ")
    return "None reported"
}

function backendSummary(diagnostics) {
    var backend = diagnostics && diagnostics.backend
        ? diagnostics.backend : "unavailable"
    var ready = diagnostics && diagnostics.backend_ready === true
    return "SensorFW: " + (backend === "sensorfw"
        ? (ready ? "ready (SensorFW backend)" : "not ready")
        : "not active; backend " + backend + (ready ? ", ready" : ", not ready"))
}

function workoutSummary(currentState) {
    if (!currentState || currentState.workout_active === undefined)
        return "Workout state unavailable from bolide-powerd"
    if (currentState.workout_active !== true)
        return "No active workout reported by bolide-powerd"

    var type = currentState.workout_type || "unknown"
    if (type === "hike" || type === "hiking" || type === "ultra_hike")
        return "Hike active in bolide-powerd (" + type + "); closing the shell does not stop it"
    return "Workout active in bolide-powerd (" + type + "); closing the shell does not stop it"
}

function batteryProvenance(currentState) {
    if (!currentState || !currentState.battery)
        return "Battery provenance unavailable from bolide-powerd"
    var battery = currentState.battery
    var revision = battery.hardware_revision
        ? String(battery.hardware_revision) : "unknown"
    var source = battery.capacity_source || "unavailable"
    var sourceLabel = {
        "fuel_gauge_design": "fuel-gauge design capacity",
        "beluga_hardware_revision": "Beluga hardware-revision table",
        "unavailable": "capacity source unavailable"
    }[source] || source
    var capacity = Number(battery.design_capacity_mah) > 0
        ? " | " + battery.design_capacity_mah + " mAh" : ""
    return "Beluga HW " + revision + " | " + sourceLabel + capacity
}

function profileUsesTenMinuteHr(profile) {
    var sensors = profile && profile.sensors ? profile.sensors : {}
    var heartRate = sensors.heart_rate
    if (heartRate === "ten_minute" || heartRate === "ten_minutes")
        return true
    if (typeof heartRate === "object" && heartRate) {
        if (heartRate.interval_minutes === 10
                || heartRate.interval_ms === 600000
                || heartRate.mode === "ten_minute_burst"
                || heartRate.sampling_mode === "ten_minute_burst") {
            return true
        }
    }
    var sampling = profile && profile.sampling
        ? profile.sampling.heart_rate : null
    return sampling && (sampling.mode === "ten_minute_burst"
        || sampling.sampling_mode === "ten_minute_burst"
        || sampling.interval_minutes === 10
        || sampling.interval_ms === 600000)
}

function profileUsesHardwareSteps(profile) {
    var sensors = profile && profile.sensors ? profile.sensors : {}
    var features = profile && profile.features ? profile.features : {}
    return sensors.step_counter === "hardware"
        || sensors.steps === "hardware"
        || features.dedicated_step_counter === true
}

function profilePolicySummary(profile, healthSettings) {
    if (!profile || typeof profile !== "object")
        return "Active profile details unavailable"

    var parts = []
    var system = profile.system || {}
    var radios = profile.radios || {}
    var sensors = profile.sensors || {}
    var processes = profile.processes || {}

    parts.push(system.always_on_display === false
        ? "AOD off" : system.always_on_display === true
            ? "AOD on" : "AOD unknown")
    parts.push(radios.wifi && radios.wifi.state === "off"
        ? "Wi-Fi off" : radios.wifi ? "Wi-Fi on/limited" : "Wi-Fi unknown")
    parts.push(radios.ble && radios.ble.state === "off"
        ? "BLE off" : radios.ble ? "BLE on/limited" : "BLE unknown")
    parts.push(sensors.gps === "off"
        ? "GNSS off" : sensors.gps ? "GNSS " + sensors.gps : "GNSS unknown")
    parts.push(processes.audio_enabled === false
        && processes.pulseaudio === "stopped"
        ? "audio off" : "audio managed/unknown")
    if (sensors.accelerometer === "off" && sensors.gyroscope === "off") {
        parts.push("raw motion off")
    } else if (sensors.accelerometer !== undefined
            && sensors.gyroscope !== undefined) {
        parts.push("raw motion enabled/mixed")
    } else {
        parts.push("raw motion unknown")
    }

    var settingsAvailable = healthSettings
        && typeof healthSettings.enabled === "boolean"
    var settings = settingsAvailable
        ? normalizeHealthSettings(healthSettings)
        : defaultHealthSettings()
    var stepsEnabled = (settingsAvailable && settings.enabled
            && settings.steps.enabled) || profileUsesHardwareSteps(profile)
    if (settingsAvailable || profileUsesHardwareSteps(profile)) {
        parts.push(stepsEnabled ? "hardware steps on" : "hardware steps off")
    } else {
        parts.push("hardware steps unknown")
    }

    if (settingsAvailable && settings.enabled && settings.heart_rate.enabled
            && settings.heart_rate.sampling_mode === "ten_minute_burst") {
        parts.push("10-minute HR bursts")
    } else if (profileUsesTenMinuteHr(profile)) {
        parts.push("10-minute HR bursts")
    } else if (settingsAvailable && settings.enabled
            && settings.heart_rate.enabled) {
        parts.push(settings.heart_rate.minimum_mode + " HR mode")
    } else if (sensors.heart_rate && typeof sensors.heart_rate === "string") {
        parts.push(sensors.heart_rate === "off"
            ? "HR off" : sensors.heart_rate + " HR mode")
    } else {
        parts.push("HR state unknown")
    }
    return parts.join(" | ")
}

function profileAodEnabled(profile) {
    if (!profile || !profile.system
            || profile.system.always_on_display === undefined) {
        return null
    }
    return profile.system.always_on_display === true
}

function profileWithAod(profile, enabled) {
    if (!profile || typeof profile !== "object" || !profile.id)
        throw new Error("Profile AOD override requires a valid profile")
    var updated = clone(profile)
    if (!updated.system || typeof updated.system !== "object")
        updated.system = {}
    updated.system.always_on_display = enabled === true
    return updated
}

function nightstandApplyFailure(requested, mayHaveMutated, detail) {
    return {
        "requested": requested === true,
        "overrideActive": mayHaveMutated === true,
        "applied": false,
        "fault": detail || "Nightstand AOD apply failed"
    }
}

function nightstandRestoreFailure(requested, detail) {
    return {
        "requested": requested === true,
        "overrideActive": true,
        "applied": false,
        "fault": detail || "Nightstand AOD restore failed"
    }
}

function nightstandProfileChangeAction(state) {
    if (state.busy)
        return "defer"

    if (state.overrideActive) {
        if (!state.activeProfileId || !state.baseProfileId)
            return "restore"
        if (state.activeProfileId !== state.baseProfileId) {
            return state.docked && state.requested
                ? "restore_then_apply" : "restore"
        }
    }

    if (!state.docked || !state.requested) {
        if (!state.overrideActive)
            return "none"
        return state.activeProfileId === state.baseProfileId
                && state.actualAod === state.previousAod
            ? "confirm_restore" : "restore"
    }

    if (state.overrideActive) {
        if (state.activeProfileId === state.baseProfileId
                && state.actualAod === true && !state.overrideApplied)
            return "confirm_apply"
        if (state.activeProfileId === state.baseProfileId
                && state.actualAod === true && state.overrideApplied)
            return "none"
        return "restore_then_apply"
    }

    return state.actualAod === true ? "none" : "apply"
}

function nightstandRestoreTarget(state) {
    return state && state.overrideActive
        ? String(state.baseProfileId || "") : ""
}

function nightstandRestoreVerification(state, restoredProfileId, actualAod) {
    var target = nightstandRestoreTarget(state)
    var restored = target !== ""
        && String(restoredProfileId || "") === target
        && actualAod === state.previousAod
    return {
        "restored": restored,
        "targetProfileId": target,
        "overrideActive": state.overrideActive && !restored
    }
}

function nightstandEmptyActiveProfileAction(overrideActive, overrideApplied) {
    if (overrideActive === true || overrideApplied === true) {
        return {
            "action": "fault",
            "markerRetained": true,
            "retry": true
        }
    }
    return {
        "action": "none",
        "markerRetained": false,
        "retry": false
    }
}
