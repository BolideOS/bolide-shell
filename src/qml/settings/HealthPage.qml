import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import Nemo.DBus 2.0
import "BatteryUi.js" as BatteryUi

Item {
    id: root

    property var appliedSettings: BatteryUi.defaultHealthSettings()
    property var draftSettings: BatteryUi.defaultHealthSettings()
    property var currentState: ({})
    property var sensorDiagnostics: ({})
    property bool settingsLoaded: false
    property bool serviceAvailable: false
    property bool saving: false
    property bool confirmationPending: false
    property var retryHealthSettings: null
    property string statusMessage: qsTr("Loading health settings")
    property string saveFault: ""
    property int snapshotTimeMs: 0
    property int customRetentionDays: 30
    readonly property bool controlsEnabled: settingsLoaded && serviceAvailable
        && !saving && !confirmationPending
    readonly property var hrModeLabels: [
        qsTr("Off"),
        qsTr("10-minute burst"),
        qsTr("Low (30 minutes)"),
        qsTr("Medium (5 minutes)"),
        qsTr("High (1 minute)")
    ]
    readonly property var hrModeValues: [
        "off", "ten_minute_burst", "low", "medium", "high"
    ]
    function retentionValueList() {
        return BatteryUi.retentionValues(draftSettings.retention_days)
    }

    function retentionLabel(days) {
        return Number(days) === 1
            ? qsTr("1 day") : qsTr("%1 days").arg(days)
    }

    function retentionLabelList() {
        var values = retentionValueList()
        var labels = []
        for (var i = 0; i < values.length; ++i)
            labels.push(retentionLabel(values[i]))
        return labels
    }

    function handleServiceError(error) {
        serviceAvailable = false
        if (confirmationPending) {
            saveFault = qsTr("Applied state remains unconfirmed: %1").arg(error)
            statusMessage = qsTr("Unconfirmed")
        } else {
            saveFault = qsTr("bolide-powerd unavailable: %1").arg(error)
            statusMessage = qsTr("Not available")
        }
    }

    function refreshDiagnostics() {
        powerd.typedCall("GetCurrentState", [], function(result) {
            try {
                currentState = JSON.parse(result)
                serviceAvailable = true
                snapshotTimeMs = Date.now()
            } catch (error) {
                saveFault = qsTr("Invalid GetCurrentState reply: %1").arg(error)
            }
        }, function(error) {
            saveFault = qsTr("Could not read current state: %1").arg(error)
        })

        powerd.typedCall("GetSensorDiagnostics", [], function(result) {
            try {
                sensorDiagnostics = JSON.parse(result)
                serviceAvailable = true
                snapshotTimeMs = Date.now()
            } catch (error) {
                saveFault = qsTr("Invalid GetSensorDiagnostics reply: %1").arg(error)
            }
        }, function(error) {
            saveFault = qsTr("Could not read sensor diagnostics: %1").arg(error)
        })
    }

    function refresh() {
        var wasSettingsLoaded = settingsLoaded
        var intended = confirmationPending
            ? BatteryUi.clone(draftSettings)
            : (retryHealthSettings ? BatteryUi.clone(retryHealthSettings) : null)
        settingsLoaded = false
        if (intended) {
            statusMessage = qsTr("Verifying pending settings")
        } else {
            saveFault = ""
            statusMessage = qsTr("Loading health settings")
        }
        powerd.typedCall("GetHealthSettings", [], function(result) {
            try {
                var settings = BatteryUi.settingsFromJson(result)
                appliedSettings = settings
                settingsLoaded = true
                serviceAvailable = true
                if (intended) {
                    var pending = BatteryUi.healthReadbackResult(
                        intended, settings,
                        qsTr("The verified daemon snapshot still differs"))
                    draftSettings = pending.settings
                    confirmationPending = pending.pending
                    retryHealthSettings = pending.retrySettings
                    saveFault = pending.fault
                    statusMessage = pending.message
                } else {
                    draftSettings = BatteryUi.clone(settings)
                    statusMessage = qsTr("Applied by bolide-powerd")
                }
                refreshDiagnostics()
            } catch (error) {
                if (confirmationPending) {
                    draftSettings = intended
                    saveFault = qsTr("Applied state is still unconfirmed: %1").arg(error)
                    statusMessage = qsTr("Unconfirmed")
                } else {
                    settingsLoaded = wasSettingsLoaded
                    saveFault = qsTr("Invalid health settings reply: %1").arg(error)
                    statusMessage = qsTr("Not available")
                }
            }
        }, handleServiceError)
    }

    function saveHealthSettings(nextSettings) {
        if (!controlsEnabled)
            return

        var requested = BatteryUi.normalizeHealthSettings(nextSettings)
        draftSettings = BatteryUi.clone(requested)
        retryHealthSettings = null
        saving = true
        saveFault = ""
        statusMessage = qsTr("Applying")

        powerd.typedCall("SetHealthSettings",
            [{"type": "s", "value": BatteryUi.serializeHealthSettings(requested)}],
            function(success) {
                if (success !== true) {
                    var failure = BatteryUi.healthSaveResult(
                        appliedSettings, requested, false)
                    draftSettings = failure.settings
                    saveFault = failure.fault
                    statusMessage = failure.message
                    confirmationPending = false
                    retryHealthSettings = requested
                    saving = false
                    return
                }

                confirmationPending = true
                powerd.typedCall("GetHealthSettings", [], function(result) {
                    try {
                        var confirmed = BatteryUi.settingsFromJson(result)
                        appliedSettings = confirmed
                        var readback = BatteryUi.healthReadbackResult(
                            requested, confirmed,
                            qsTr("Write succeeded, but the verified daemon snapshot differs"))
                        draftSettings = readback.settings
                        confirmationPending = readback.pending
                        retryHealthSettings = readback.retrySettings
                        saveFault = readback.fault
                        statusMessage = readback.message
                        refreshDiagnostics()
                    } catch (error) {
                        var unconfirmed = BatteryUi.healthUnconfirmedResult(
                            requested,
                            qsTr("Write succeeded, but the applied state could not be parsed: %1").arg(error))
                        draftSettings = unconfirmed.settings
                        confirmationPending = unconfirmed.pending
                        retryHealthSettings = unconfirmed.retrySettings
                        saveFault = unconfirmed.fault
                        statusMessage = unconfirmed.message
                    }
                    saving = false
                }, function(error) {
                    var unconfirmed = BatteryUi.healthUnconfirmedResult(
                        requested,
                        qsTr("Write succeeded, but applied state could not be confirmed: %1").arg(error))
                    draftSettings = unconfirmed.settings
                    confirmationPending = unconfirmed.pending
                    retryHealthSettings = unconfirmed.retrySettings
                    saveFault = unconfirmed.fault
                    statusMessage = unconfirmed.message
                    saving = false
                })
            }, function(error) {
                var unconfirmed = BatteryUi.healthUnconfirmedResult(
                    requested,
                    qsTr("SetHealthSettings outcome is unconfirmed: %1").arg(error))
                draftSettings = unconfirmed.settings
                confirmationPending = unconfirmed.pending
                retryHealthSettings = unconfirmed.retrySettings
                saveFault = unconfirmed.fault
                statusMessage = unconfirmed.message
                saving = false
            })
    }

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: true

        function healthSettingsChanged() {
            if (root.visible && !saving)
                root.refresh()
        }

        function workoutStarted() {
            root.refreshDiagnostics()
        }

        function workoutStopped() {
            root.refreshDiagnostics()
        }
    }

    Flickable {
        id: contentFlickable
        anchors {
            fill: parent
            topMargin: Dims.h(15)
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            bottomMargin: Dims.h(3)
        }
        contentHeight: contentColumn.implicitHeight
        contentWidth: width
        flickableDirection: Flickable.VerticalFlick
        clip: true

        Column {
            id: contentColumn
            width: parent.width
            bottomPadding: DeviceSpecs.hasRoundScreen ? Dims.h(14) : Dims.h(8)
            spacing: Dims.h(1)

            AdaptiveLabel {
                width: parent.width * 0.9
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: statusMessage
                color: saveFault ? Theme.healthBad : Theme.healthGood
                font.pixelSize: UiScale.textPx(Dims.l(5))
                font.family: UiScale.fontFamily || Theme.fontFamily
            }

            AdaptiveLabel {
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: saveFault !== ""
                text: saveFault
                color: Theme.healthBad
                font.pixelSize: UiScale.textPx(Dims.l(4))
                font.family: UiScale.fontFamily || Theme.fontFamily
            }

            RowSeparator {}

            AdaptiveLabeledSwitch {
                width: parent.width
                height: Math.max(
                    UiScale.controlPx(Dims.h(16)), implicitHeight)
                enabled: controlsEnabled
                text: qsTr("Health tracking")
                checked: draftSettings.enabled
                onToggled: {
                    if (controlsEnabled
                            && nextChecked !== draftSettings.enabled)
                        saveHealthSettings(BatteryUi.withMasterEnabled(
                            draftSettings, nextChecked))
                }
            }

            RowSeparator {}

            AdaptiveLabeledSwitch {
                width: parent.width
                height: Math.max(
                    UiScale.controlPx(Dims.h(16)), implicitHeight)
                enabled: controlsEnabled && draftSettings.enabled
                text: qsTr("Hardware step counter")
                checked: draftSettings.steps.enabled
                onToggled: {
                    if (controlsEnabled
                            && nextChecked !== draftSettings.steps.enabled)
                        saveHealthSettings(BatteryUi.withHardwareSteps(
                            draftSettings, nextChecked))
                }
            }

            RowSeparator {}

            AdaptiveOptionCycler {
                width: parent.width
                height: Math.max(
                    UiScale.controlPx(Dims.h(16)), implicitHeight)
                enabled: controlsEnabled && draftSettings.enabled
                text: qsTr("Heart-rate mode")
                valueArray: hrModeLabels
                currentValue: {
                    var mode = BatteryUi.heartRateMode(draftSettings)
                    return hrModeLabels[hrModeValues.indexOf(mode)]
                }
                onValueChanged: {
                    var index = hrModeLabels.indexOf(value)
                    if (index >= 0 && controlsEnabled
                            && hrModeValues[index] !== BatteryUi.heartRateMode(draftSettings))
                        saveHealthSettings(BatteryUi.withHeartRateMode(
                            draftSettings, hrModeValues[index]))
                }
            }

            RowSeparator {}

            AdaptiveOptionCycler {
                width: parent.width
                height: Math.max(
                    UiScale.controlPx(Dims.h(16)), implicitHeight)
                enabled: controlsEnabled
                text: qsTr("Retention")
                valueArray: retentionLabelList()
                currentValue: retentionLabel(draftSettings.retention_days)
                onValueChanged: {
                    var labels = retentionLabelList()
                    var values = retentionValueList()
                    var index = labels.indexOf(value)
                    if (index >= 0 && controlsEnabled
                            && values[index] !== draftSettings.retention_days)
                        saveHealthSettings(BatteryUi.withRetentionDays(
                            draftSettings, values[index]))
                }
            }

            RowSeparator {}

            AdaptiveLabel {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: qsTr("Custom retention")
                font.pixelSize: UiScale.textPx(Dims.l(5))
                font.family: UiScale.fontFamily || Theme.fontFamily
            }

            ThemedSlider {
                width: parent.width
                height: Math.max(
                    UiScale.controlPx(Dims.h(16)), implicitHeight)
                enabled: controlsEnabled
                min: 1
                max: 365
                stepSize: 1
                unitMarker: qsTr("d")
                value: customRetentionDays
                onValueEdited: customRetentionDays = value
            }

            AdaptiveLabel {
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: qsTr("Editor: %1 valid days (saved value: %2)")
                    .arg(customRetentionDays)
                    .arg(draftSettings.retention_days)
                font.pixelSize: UiScale.textPx(Dims.l(4))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.75
            }

            AdaptiveActionButton {
                width: parent.width
                height: Math.max(
                    UiScale.controlPx(Dims.h(14)), implicitHeight)
                enabled: controlsEnabled
                    && customRetentionDays !== draftSettings.retention_days
                text: qsTr("Apply custom retention")
                icon: "ios-checkmark"
                onClicked: saveHealthSettings(BatteryUi.withRetentionDays(
                    draftSettings, customRetentionDays))
            }

            RowSeparator {}

            AdaptiveLabel {
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: qsTr("HRV: unsupported on Beluga")
                font.pixelSize: UiScale.textPx(Dims.l(5))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.65
            }

            AdaptiveLabel {
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: qsTr("SpO2: unsupported on Beluga")
                font.pixelSize: UiScale.textPx(Dims.l(5))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.65
            }

            RowSeparator {}

            AdaptiveLabel {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: qsTr("Applied diagnostics")
                font.pixelSize: UiScale.textPx(Dims.l(7))
                font.family: UiScale.fontFamily || Theme.fontFamily
                font.weight: Font.DemiBold
            }

            AdaptiveLabel {
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: BatteryUi.workoutSummary(currentState)
                color: currentState.workout_active === true
                    ? Theme.healthGood : Theme.textSecondary
                font.pixelSize: UiScale.textPx(Dims.l(4.5))
                font.family: UiScale.fontFamily || Theme.fontFamily
            }

            AdaptiveLabel {
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: BatteryUi.batteryProvenance(currentState)
                font.pixelSize: UiScale.textPx(Dims.l(4.5))
                font.family: UiScale.fontFamily || Theme.fontFamily
            }

            AdaptiveLabel {
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: BatteryUi.backendSummary(sensorDiagnostics)
                font.pixelSize: UiScale.textPx(Dims.l(4.5))
                font.family: UiScale.fontFamily || Theme.fontFamily
            }

            AdaptiveLabel {
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: qsTr("HR lease: %1").arg(
                    BatteryUi.leaseSummary(sensorDiagnostics, "heart_rate"))
                font.pixelSize: UiScale.textPx(Dims.l(4.5))
                font.family: UiScale.fontFamily || Theme.fontFamily
            }

            AdaptiveLabel {
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: qsTr("HR: %1; last miss: %2").arg(
                    BatteryUi.sampleAgeLabel(
                        sensorDiagnostics.health
                            ? sensorDiagnostics.health.last_hr_source_ts_ms : 0,
                        snapshotTimeMs)).arg(BatteryUi.hrMissReason(sensorDiagnostics))
                font.pixelSize: UiScale.textPx(Dims.l(4.5))
                font.family: UiScale.fontFamily || Theme.fontFamily
            }

            AdaptiveLabel {
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: qsTr("Step lease: %1").arg(
                    BatteryUi.leaseSummary(sensorDiagnostics, "step_count"))
                font.pixelSize: UiScale.textPx(Dims.l(4.5))
                font.family: UiScale.fontFamily || Theme.fontFamily
            }

            AdaptiveLabel {
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: qsTr("Steps: %1; last miss: %2").arg(
                    BatteryUi.sampleAgeLabel(
                        sensorDiagnostics.health
                            ? sensorDiagnostics.health.last_step_source_ts_ms : 0,
                        snapshotTimeMs)).arg(BatteryUi.stepMissReason(sensorDiagnostics))
                font.pixelSize: UiScale.textPx(Dims.l(4.5))
                font.family: UiScale.fontFamily || Theme.fontFamily
            }

            AdaptiveLabel {
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: qsTr("Diagnostic snapshot only; no background polling")
                font.pixelSize: UiScale.textPx(Dims.l(4))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.6
            }

            AdaptiveActionButton {
                width: parent.width
                height: Math.max(
                    UiScale.controlPx(Dims.h(14)), implicitHeight)
                enabled: !saving
                text: confirmationPending
                    ? qsTr("Verify pending settings")
                    : qsTr("Refresh diagnostics")
                icon: "ios-refresh"
                onClicked: root.refresh()
            }

            AdaptiveActionButton {
                width: parent.width
                height: Math.max(
                    UiScale.controlPx(Dims.h(14)), implicitHeight)
                visible: retryHealthSettings !== null && !confirmationPending
                enabled: controlsEnabled
                text: qsTr("Retry intended settings")
                icon: "ios-refresh"
                onClicked: saveHealthSettings(retryHealthSettings)
            }
        }
    }

    PageTitle {
        text: qsTr("Health")
    }

    Component.onCompleted: refresh()

    onDraftSettingsChanged: {
        customRetentionDays = draftSettings.retention_days
    }
}
