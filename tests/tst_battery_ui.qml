import QtQuick 2.9
import QtTest 1.1
import "../src/qml/settings/BatteryUi.js" as BatteryUi

TestCase {
    name: "BatteryUi"

    function test_ten_minute_heart_rate_serialization() {
        var settings = BatteryUi.defaultHealthSettings()
        settings = BatteryUi.withMasterEnabled(settings, true)
        settings = BatteryUi.withHeartRateMode(settings, "ten_minute_burst")

        var serialized = JSON.parse(BatteryUi.serializeHealthSettings(settings))
        compare(serialized.heart_rate.enabled, true)
        compare(serialized.heart_rate.sampling_mode, "ten_minute_burst")
        compare(serialized.heart_rate.cadence_seconds, 600)
        compare(serialized.heart_rate.minimum_mode, "low")
    }

    function test_unsupported_metrics_stay_disabled() {
        var settings = BatteryUi.defaultHealthSettings()
        settings.hrv.enabled = true
        settings.spo2.enabled = true

        var serialized = JSON.parse(BatteryUi.serializeHealthSettings(settings))
        compare(serialized.hrv.enabled, false)
        compare(serialized.spo2.enabled, false)
    }

    function test_missing_health_reply_does_not_become_defaults() {
        var failed = false
        try {
            BatteryUi.settingsFromJson("{}")
        } catch (error) {
            failed = true
        }
        verify(failed)
    }

    function test_failed_health_write_rolls_back_and_reports_fault() {
        var applied = BatteryUi.withHeartRateMode(
            BatteryUi.defaultHealthSettings(), "ten_minute_burst")
        var requested = BatteryUi.withHeartRateMode(applied, "high")
        var result = BatteryUi.healthSaveResult(applied, requested, false)

        compare(BatteryUi.heartRateMode(result.settings), "ten_minute_burst")
        compare(result.message, "Not applied")
        verify(result.fault.length > 0)
    }

    function test_successful_health_write_with_failed_readback_stays_pending() {
        var intended = BatteryUi.withRetentionDays(
            BatteryUi.defaultHealthSettings(), 14)
        intended = BatteryUi.withHeartRateMode(intended, "high")
        var result = BatteryUi.healthUnconfirmedResult(
            intended, "read-back unavailable")

        compare(BatteryUi.heartRateMode(result.settings), "high")
        compare(result.settings.retention_days, 14)
        compare(result.pending, true)
        compare(result.message, "Unconfirmed")
    }

    function test_health_readback_mismatch_displays_authoritative_snapshot() {
        var intended = BatteryUi.withHeartRateMode(
            BatteryUi.defaultHealthSettings(), "high")
        var confirmed = BatteryUi.withHeartRateMode(
            BatteryUi.defaultHealthSettings(), "ten_minute_burst")
        var result = BatteryUi.healthReadbackResult(intended, confirmed)

        compare(BatteryUi.heartRateMode(result.settings), "ten_minute_burst")
        compare(result.pending, false)
        compare(BatteryUi.heartRateMode(result.retrySettings), "high")
        verify(result.fault.length > 0)
    }

    function test_valid_old_health_snapshot_after_timeout_unlocks_controls() {
        var intended = BatteryUi.withHeartRateMode(
            BatteryUi.defaultHealthSettings(), "high")
        var oldSnapshot = BatteryUi.withHeartRateMode(
            BatteryUi.defaultHealthSettings(), "ten_minute_burst")
        var pending = BatteryUi.healthUnconfirmedResult(
            intended, "write timed out")
        var verified = BatteryUi.healthReadbackResult(
            pending.retrySettings, oldSnapshot)

        compare(BatteryUi.heartRateMode(verified.settings), "ten_minute_burst")
        compare(BatteryUi.heartRateMode(verified.retrySettings), "high")
        compare(verified.pending, false)
    }

    function test_repeated_health_verify_keeps_authoritative_snapshot() {
        var intended = BatteryUi.withRetentionDays(
            BatteryUi.defaultHealthSettings(), 90)
        var oldSnapshot = BatteryUi.withRetentionDays(
            BatteryUi.defaultHealthSettings(), 14)
        var first = BatteryUi.healthReadbackResult(intended, oldSnapshot)
        var second = BatteryUi.healthReadbackResult(
            first.retrySettings, oldSnapshot)

        compare(first.settings.retention_days, 14)
        compare(second.settings.retention_days, 14)
        compare(second.pending, false)
        compare(second.retrySettings.retention_days, 90)
    }

    function test_profile_list_is_dynamic_and_includes_week() {
        var profiles = [
            {"id": "max_battery", "name": "Maximum Battery"},
            {"id": "week", "name": "Week"},
            {"id": "custom_profile", "name": "Custom"}
        ]
        var parsed = BatteryUi.profilesFromJson(JSON.stringify(profiles))

        compare(parsed.length, 3)
        compare(parsed[1].id, "week")
        compare(parsed[2].id, "custom_profile")
    }

    function test_battery_history_accepts_live_and_legacy_entries() {
        var history = BatteryUi.batteryHistoryFromJson(JSON.stringify([
            {
                "timestamp": 1748671633,
                "level": 100,
                "charging": true,
                "charger_connected": true,
                "profile": "week",
                "screen_on": true,
                "workout_active": false
            },
            {
                "timestamp": 1748671200,
                "level": 99,
                "charging": false,
                "profile": "week"
            }
        ]))

        compare(history.length, 2)
        compare(history[0].timestamp, 1748671200)
        verify(history[0].charger_connected === undefined)
        compare(history[1].level, 100)
        compare(history[1].charging, true)
        compare(history[1].charger_connected, true)
        compare(history[1].screen_on, true)
        compare(history[1].workout_active, false)
    }

    function test_battery_history_rejects_invalid_reply() {
        var failed = false
        try {
            BatteryUi.batteryHistoryFromJson(JSON.stringify({
                "timestamp": 1748671357,
                "level": 100
            }))
        } catch (error) {
            failed = true
        }
        verify(failed)
    }

    function test_charging_prediction_preserves_unavailable_time() {
        var prediction = BatteryUi.batteryPredictionFromJson(
            '{"charging":true,"hours_to_full":-1}')

        compare(prediction.charging, true)
        compare(prediction.hoursToFull, -1)
        compare(prediction.hoursRemaining, -1)
        compare(prediction.drainRatePerHour, 0)
        compare(prediction.confidence, "unavailable")
    }

    function test_discharge_prediction_uses_daemon_values() {
        var prediction = BatteryUi.batteryPredictionFromJson(JSON.stringify({
            "hours_remaining": 24.5,
            "drain_rate_per_hour": 2.0,
            "confidence": "medium"
        }))

        compare(prediction.charging, null)
        compare(prediction.hoursRemaining, 24.5)
        compare(prediction.drainRatePerHour, 2.0)
        compare(prediction.confidence, "medium")
    }

    function test_charge_limit_and_health_telemetry() {
        var telemetry = BatteryUi.batteryTelemetry({
            "battery": {
                "level": 90,
                "health_percent": 102,
                "charge_limit_enabled": true,
                "charge_limit_percent": 90,
                "charging_paused": true
            }
        })
        compare(telemetry.healthPercentKnown, true)
        compare(telemetry.healthPercent, 100)
        compare(telemetry.chargeLimitKnown, true)
        compare(telemetry.chargeLimit, 90)
        compare(telemetry.chargingPaused, true)

        var disabled = BatteryUi.batteryTelemetry({
            "battery": {
                "charge_limit_enabled": false,
                "charge_limit_percent": 90
            }
        })
        compare(disabled.chargeLimit, 100)
        compare(disabled.chargingPaused, false)

        var legacy = BatteryUi.batteryTelemetry({"battery": {"level": 50}})
        compare(legacy.chargeLimitKnown, false)
        compare(legacy.chargingPaused, false)
    }

    function test_current_state_keeps_charger_connection_independent() {
        var state = BatteryUi.currentStateFromJson(JSON.stringify({
            "active_profile": "week",
            "battery": {
                "level": 72,
                "charging": false,
                "charger_connected": true,
                "hardware_revision": "B",
                "capacity_source": "beluga_hardware_revision"
            }
        }))
        var telemetry = BatteryUi.batteryTelemetry(state)

        compare(telemetry.level, 72)
        compare(telemetry.levelKnown, true)
        compare(telemetry.charging, false)
        compare(telemetry.chargingKnown, true)
        compare(telemetry.chargerConnected, true)
        compare(telemetry.chargerConnectedKnown, true)

        var legacy = BatteryUi.batteryTelemetry({
            "battery": {
                "level": 71,
                "charging": false
            }
        })
        compare(legacy.chargerConnectedKnown, false)
        compare(legacy.chargingKnown, true)
    }

    function test_profile_activation_failure_keeps_visual_state() {
        var result = BatteryUi.profileActivationResult(
            "max_battery", "week", false)

        compare(result.activeProfileId, "max_battery")
        compare(result.pendingProfileId, "")
        compare(result.confirmed, false)
        verify(result.fault.length > 0)
    }

    function test_successful_profile_write_with_failed_readback_is_unconfirmed() {
        var result = BatteryUi.profileUnconfirmedResult(
            "week", false, "read-back failed")

        compare(result.activeProfileId, "")
        compare(result.pendingProfileId, "week")
        compare(result.confirmed, false)
        compare(result.unconfirmed, true)
    }

    function test_matching_profile_signal_resolves_failed_readback() {
        var result = BatteryUi.profileUnconfirmedResult(
            "week", true, "read-back failed")

        compare(result.activeProfileId, "week")
        compare(result.pendingProfileId, "")
        compare(result.confirmed, true)
        compare(result.unconfirmed, false)
    }

    function test_different_readback_profile_is_displayed() {
        var result = BatteryUi.profileReadbackResult(
            "week", "max_battery")

        compare(result.activeProfileId, "max_battery")
        compare(result.pendingProfileId, "")
        compare(result.confirmed, false)
        compare(result.unconfirmed, false)
        verify(result.fault.indexOf("max_battery is active") >= 0)
    }

    function test_unknown_profile_timeout_has_no_old_highlight() {
        var result = BatteryUi.profileUnconfirmedResult(
            "week", false, "SetActiveProfile timed out")

        compare(result.activeProfileId, "")
        compare(result.pendingProfileId, "week")
        compare(result.unconfirmed, true)
    }

    function test_late_different_profile_clears_pending_selection() {
        var late = BatteryUi.profileReadbackResult(
            "week", "max_battery")

        compare(late.activeProfileId, "max_battery")
        compare(late.pendingProfileId, "")
        compare(late.unconfirmed, false)
        compare(late.confirmed, false)
    }

    function test_nonpreset_retention_remains_visible() {
        var settings = BatteryUi.withRetentionDays(
            BatteryUi.defaultHealthSettings(), 14)
        var values = BatteryUi.retentionValues(settings.retention_days)

        compare(settings.retention_days, 14)
        verify(values.indexOf(14) >= 0)
        compare(values.indexOf(30) >= 0, true)
    }

    function test_nightstand_aod_override_is_reversible() {
        var original = {
            "id": "week",
            "system": {
                "always_on_display": false,
                "tilt_to_wake": false
            }
        }
        var overridden = BatteryUi.profileWithAod(original, true)

        compare(BatteryUi.profileAodEnabled(original), false)
        compare(BatteryUi.profileAodEnabled(overridden), true)
        compare(BatteryUi.profileAodEnabled(
            BatteryUi.profileWithAod(overridden, false)), false)
    }

    function test_nightstand_false_apply_preserves_request_without_marker() {
        var state = BatteryUi.nightstandApplyFailure(
            true, false, "apply returned false")

        compare(state.requested, true)
        compare(state.overrideActive, false)
        compare(state.applied, false)
    }

    function test_nightstand_timeout_apply_preserves_recovery_marker() {
        var state = BatteryUi.nightstandApplyFailure(
            true, true, "apply timed out")

        compare(state.requested, true)
        compare(state.overrideActive, true)
        compare(state.applied, false)
    }

    function test_nightstand_false_restore_keeps_marker() {
        var state = BatteryUi.nightstandRestoreFailure(
            true, "restore returned false")

        compare(state.requested, true)
        compare(state.overrideActive, true)
        compare(state.applied, false)
    }

    function test_nightstand_timeout_restore_keeps_marker() {
        var state = BatteryUi.nightstandRestoreFailure(
            true, "restore timed out")

        compare(state.requested, true)
        compare(state.overrideActive, true)
        compare(state.applied, false)
    }

    function test_nightstand_apply_profiles_changed_does_not_write_twice() {
        var updateCount = 1
        var applying = BatteryUi.nightstandProfileChangeAction({
            "busy": true,
            "docked": true,
            "requested": true,
            "overrideActive": true,
            "overrideApplied": false,
            "baseProfileId": "week",
            "activeProfileId": "week",
            "actualAod": true,
            "previousAod": false
        })
        compare(applying, "defer")

        var selfChange = BatteryUi.nightstandProfileChangeAction({
            "busy": false,
            "docked": true,
            "requested": true,
            "overrideActive": true,
            "overrideApplied": true,
            "baseProfileId": "week",
            "activeProfileId": "week",
            "actualAod": true,
            "previousAod": false
        })
        compare(selfChange, "none")
        compare(updateCount, 1)
    }

    function test_nightstand_restore_profiles_changed_completes_without_write() {
        var restoring = BatteryUi.nightstandProfileChangeAction({
            "busy": true,
            "docked": false,
            "requested": true,
            "overrideActive": true,
            "overrideApplied": false,
            "baseProfileId": "week",
            "activeProfileId": "week",
            "actualAod": false,
            "previousAod": false
        })
        compare(restoring, "defer")

        var completed = BatteryUi.nightstandProfileChangeAction({
            "busy": false,
            "docked": false,
            "requested": true,
            "overrideActive": true,
            "overrideApplied": false,
            "baseProfileId": "week",
            "activeProfileId": "week",
            "actualAod": false,
            "previousAod": false
        })
        compare(completed, "confirm_restore")
    }

    function test_nightstand_active_profile_change_restores_then_applies_once() {
        var updateCount = 0
        var switchAction = BatteryUi.nightstandProfileChangeAction({
            "busy": false,
            "docked": true,
            "requested": true,
            "overrideActive": true,
            "overrideApplied": true,
            "baseProfileId": "week",
            "activeProfileId": "performance",
            "actualAod": true,
            "previousAod": false
        })
        compare(switchAction, "restore_then_apply")
        if (switchAction === "restore_then_apply")
            ++updateCount

        var afterRestore = BatteryUi.nightstandProfileChangeAction({
            "busy": false,
            "docked": true,
            "requested": true,
            "overrideActive": false,
            "overrideApplied": false,
            "baseProfileId": "",
            "activeProfileId": "performance",
            "actualAod": false,
            "previousAod": false
        })
        compare(afterRestore, "apply")
        if (afterRestore === "apply")
            ++updateCount

        var afterApply = BatteryUi.nightstandProfileChangeAction({
            "busy": false,
            "docked": true,
            "requested": true,
            "overrideActive": true,
            "overrideApplied": true,
            "baseProfileId": "performance",
            "activeProfileId": "performance",
            "actualAod": true,
            "previousAod": false
        })
        compare(afterApply, "none")
        compare(updateCount, 2)
    }

    function test_nightstand_undocked_changed_profile_equal_aod_restores_base() {
        var action = BatteryUi.nightstandProfileChangeAction({
            "busy": false,
            "docked": false,
            "requested": true,
            "overrideActive": true,
            "overrideApplied": true,
            "baseProfileId": "week",
            "activeProfileId": "performance",
            "actualAod": false,
            "previousAod": false
        })
        compare(action, "restore")
    }

    function test_nightstand_startup_recovery_different_active_id_restores_base() {
        var action = BatteryUi.nightstandProfileChangeAction({
            "busy": false,
            "docked": false,
            "requested": false,
            "overrideActive": true,
            "overrideApplied": false,
            "baseProfileId": "week",
            "activeProfileId": "performance",
            "actualAod": false,
            "previousAod": false
        })
        compare(action, "restore")
    }

    function test_nightstand_docked_changed_profile_equal_aod_reapplies_once() {
        var action = BatteryUi.nightstandProfileChangeAction({
            "busy": false,
            "docked": true,
            "requested": true,
            "overrideActive": true,
            "overrideApplied": true,
            "baseProfileId": "week",
            "activeProfileId": "performance",
            "actualAod": false,
            "previousAod": false
        })
        compare(action, "restore_then_apply")
    }

    function test_nightstand_marker_clears_only_after_base_restore_verified() {
        var state = {
            "overrideActive": true,
            "baseProfileId": "week",
            "previousAod": false
        }
        var wrongProfile = BatteryUi.nightstandRestoreVerification(
            state, "performance", false)
        var verifiedBase = BatteryUi.nightstandRestoreVerification(
            state, "week", false)

        compare(BatteryUi.nightstandRestoreTarget(state), "week")
        compare(wrongProfile.restored, false)
        compare(wrongProfile.overrideActive, true)
        compare(verifiedBase.restored, true)
        compare(verifiedBase.overrideActive, false)
    }

    function test_nightstand_empty_base_id_cannot_confirm_restore() {
        var action = BatteryUi.nightstandProfileChangeAction({
            "busy": false,
            "docked": false,
            "requested": false,
            "overrideActive": true,
            "overrideApplied": false,
            "baseProfileId": "",
            "activeProfileId": "week",
            "actualAod": false,
            "previousAod": false
        })
        compare(action, "restore")
    }

    function test_nightstand_missing_active_id_cannot_confirm_restore() {
        var action = BatteryUi.nightstandProfileChangeAction({
            "busy": false,
            "docked": false,
            "requested": false,
            "overrideActive": true,
            "overrideApplied": false,
            "baseProfileId": "week",
            "activeProfileId": "",
            "actualAod": false,
            "previousAod": false
        })
        compare(action, "restore")
    }

    function test_nightstand_same_base_and_aod_confirms_restore() {
        var action = BatteryUi.nightstandProfileChangeAction({
            "busy": false,
            "docked": false,
            "requested": false,
            "overrideActive": true,
            "overrideApplied": false,
            "baseProfileId": "week",
            "activeProfileId": "week",
            "actualAod": false,
            "previousAod": false
        })
        compare(action, "confirm_restore")
    }

    function test_nightstand_empty_active_id_with_override_faults_and_retries() {
        var result = BatteryUi.nightstandEmptyActiveProfileAction(
            true, true)

        compare(result.action, "fault")
        compare(result.markerRetained, true)
        compare(result.retry, true)
    }

    function test_nightstand_empty_active_id_without_marker_is_safe_none() {
        var result = BatteryUi.nightstandEmptyActiveProfileAction(
            false, false)

        compare(result.action, "none")
        compare(result.markerRetained, false)
        compare(result.retry, false)
    }

    function test_nightstand_timeout_requires_bounded_reconciliation() {
        var applyTimeout = BatteryUi.nightstandApplyFailure(
            true, true, "apply timeout")
        var restoreTimeout = BatteryUi.nightstandRestoreFailure(
            true, "restore timeout")

        var applyAction = BatteryUi.nightstandProfileChangeAction({
            "busy": false,
            "docked": true,
            "requested": applyTimeout.requested,
            "overrideActive": applyTimeout.overrideActive,
            "overrideApplied": applyTimeout.applied,
            "baseProfileId": "week",
            "activeProfileId": "week",
            "actualAod": true,
            "previousAod": false
        })
        compare(applyAction, "confirm_apply")

        var restoreAction = BatteryUi.nightstandProfileChangeAction({
            "busy": false,
            "docked": false,
            "requested": restoreTimeout.requested,
            "overrideActive": restoreTimeout.overrideActive,
            "overrideApplied": restoreTimeout.applied,
            "baseProfileId": "week",
            "activeProfileId": "week",
            "actualAod": false,
            "previousAod": false
        })
        compare(restoreAction, "confirm_restore")
    }

    function test_workout_and_battery_diagnostics_remain_daemon_sourced() {
        var state = {
            "workout_active": true,
            "workout_type": "hiking",
            "battery": {
                "hardware_revision": "B",
                "capacity_source": "beluga_hardware_revision",
                "design_capacity_mah": 300
            }
        }

        verify(BatteryUi.workoutSummary(state).indexOf("Hike active") >= 0)
        verify(BatteryUi.workoutSummary(state).indexOf("bolide-powerd") >= 0)
        verify(BatteryUi.batteryProvenance(state).indexOf("Beluga HW B") >= 0)
        verify(BatteryUi.batteryProvenance(state).indexOf(
            "Beluga hardware-revision table") >= 0)
    }

    function test_week_policy_summary_uses_reported_inputs() {
        var profile = {
            "system": {
                "always_on_display": false
            },
            "radios": {
                "ble": {"state": "off"},
                "wifi": {"state": "off"}
            },
            "sensors": {
                "accelerometer": "off",
                "gyroscope": "off",
                "gps": "off"
            },
            "processes": {
                "audio_enabled": false,
                "pulseaudio": "stopped"
            },
            "sampling": {
                "heart_rate": {
                    "mode": "ten_minute_burst",
                    "interval_minutes": 10
                },
                "step_counter": {
                    "mode": "profile",
                    "interval_minutes": 5
                }
            },
            "features": {
                "dedicated_step_counter": true
            }
        }
        var settings = BatteryUi.defaultHealthSettings()
        var summary = BatteryUi.profilePolicySummary(profile, settings)

        verify(summary.indexOf("AOD off") >= 0)
        verify(summary.indexOf("GNSS off") >= 0)
        verify(summary.indexOf("raw motion off") >= 0)
        verify(summary.indexOf("hardware steps on") >= 0)
        verify(summary.indexOf("10-minute HR bursts") >= 0)
        verify(BatteryUi.profileUsesTenMinuteHr({
            "sampling": {
                "heart_rate": {"mode": "ten_minute_burst"}
            }
        }))
    }
}
