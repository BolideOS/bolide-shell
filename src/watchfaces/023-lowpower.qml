import QtQuick 2.12
import Nemo.DBus 2.0
import org.asteroid.utils 1.0
import org.asteroid.controls 1.0
import org.bolide.ui 1.0

// Low Power face: a minimal ambient-friendly face with pure-white time on
// pure black (no OLED pixels lit outside the glyphs), meant to double as the
// chosen ambient/"sleeping" watchface. It shows only what is cheaply
// available while the AP is awake: the date, AM/PM (honouring the 12/24h
// setting), today's steps, the last heart-rate reading (dimmed once stale)
// and battery. There is no timer, canvas or animation; everything follows
// the once-a-minute wall clock tick like the other faces.
Item {
    id: face
    objectName: "lowPowerWatchface"

    readonly property bool previewMode:
        typeof watchfacePreview !== "undefined" && watchfacePreview
    readonly property bool renderingActive: visible
        && (typeof watchfaceVisible === "undefined" || watchfaceVisible)
        && typeof wallClock !== "undefined" && wallClock.enabled
    readonly property bool ambient:
        typeof displayAmbient !== "undefined" && displayAmbient
    readonly property bool healthActive: ready && renderingActive
        && !previewMode && !ambient
    readonly property date currentTime: wallClock.time
    readonly property string currentDay: Qt.formatDate(currentTime, "yyyy-MM-dd")
    readonly property string currentMinute:
        Qt.formatDateTime(currentTime, "yyyy-MM-dd hh:mm")
    readonly property bool twelveHour:
        typeof use12H !== "undefined" && use12H.value
    // "h:mm" without an AP token is still a 24-hour clock in Qt, so the
    // 12-hour hour is worked out here; the AM/PM label is its own text.
    readonly property string timeText: {
        var hours = currentTime.getHours()
        if (!twelveHour)
            return Qt.formatTime(currentTime, "hh:mm")
        return (hours % 12 === 0 ? 12 : hours % 12)
            + Qt.formatTime(currentTime, ":mm")
    }
    readonly property bool batteryKnown:
        typeof powerdDisplay !== "undefined" && powerdDisplay.batteryKnown
    readonly property int batteryLevel: batteryKnown ? powerdDisplay.batteryLevel : 0
    readonly property bool charging: !previewMode
        && typeof powerdDisplay !== "undefined" && powerdDisplay.chargingVisualActive
    readonly property real unit: Math.min(width, height)
    // Ten minutes, matching the G-Shock LCD face's staleness threshold.
    readonly property int hrStaleAfterMs: 10 * 60000
    readonly property bool hrKnown: hrBpm > 0
    readonly property bool hrStale: hrKnown
        && (currentTime.getTime() - hrTimestampMs) >= hrStaleAfterMs
    readonly property int textStyle: ambient ? Text.Normal : Text.Outline
    readonly property color statColor: ambient ? "#777777" : "#F09AA3"
    readonly property color staleStatColor: ambient ? "#555555" : "#B07A81"

    property real todaySteps: -1
    property string stepsDay: ""
    property int hrBpm: -1
    property real hrTimestampMs: 0
    property string healthFault: ""
    property bool ready: false
    property bool summaryPending: false
    property int summaryGeneration: 0

    function refreshSummary() {
        if (!healthActive || summaryPending)
            return
        var generation = summaryGeneration
        summaryPending = true
        health.typedCall("GetHealthSummary", [], function(reply) {
            summaryPending = false
            if (!healthActive)
                return
            if (generation !== summaryGeneration) {
                refreshSummary()
                return
            }
            try {
                var summary = JSON.parse(reply)
                var steps = summary.steps
                // A reachable store with no step rows today is a real 0,
                // unless powerd was off for part of it: then it is unknown.
                var noRows = !!steps && steps.available === false
                        && steps.sample_count === 0 && steps.total === 0
                        && !(steps.gap_seconds > 0) && !(steps.gap_windows > 0)
                if (summary.version !== 1 || summary.day !== currentDay
                        || !steps
                        || (!noRows && (summary.available !== true
                                        || steps.available !== true))
                        || typeof steps.total !== "number"
                        || !isFinite(steps.total) || steps.total < 0
                        || steps.total > 9007199254740991
                        || Math.floor(steps.total) !== steps.total)
                    throw new Error("No valid daily step total for " + currentDay)
                stepsDay = summary.day
                todaySteps = steps.total
                healthFault = ""
                var hr = summary.heart_rate
                if (hr && hr.available === true && isFinite(hr.bpm) && hr.bpm > 0
                        && isFinite(hr.ts_ms) && hr.ts_ms > 0) {
                    hrBpm = Math.round(hr.bpm)
                    hrTimestampMs = hr.ts_ms
                } else {
                    hrBpm = -1
                    hrTimestampMs = 0
                }
            } catch (error) {
                reportHealthFault(String(error))
            }
        }, function(error) {
            summaryPending = false
            if (!healthActive)
                return
            if (generation !== summaryGeneration) {
                refreshSummary()
                return
            }
            reportHealthFault(String(error))
        })
    }

    function reportHealthFault(error) {
        todaySteps = -1
        hrBpm = -1
        hrTimestampMs = 0
        healthFault = error
        console.warn("[LowPower] GetHealthSummary: " + error)
    }

    onHealthActiveChanged: {
        ++summaryGeneration
        if (stepsDay !== currentDay)
            todaySteps = -1
        healthFault = ""
        refreshSummary()
    }
    onCurrentMinuteChanged: {
        if (stepsDay !== currentDay)
            todaySteps = -1
        ++summaryGeneration
        refreshSummary()
    }
    Component.onCompleted: {
        ready = true
        if (!previewMode && typeof burnInProtectionManager !== "undefined") {
            burnInProtectionManager.widthOffset = Qt.binding(function() { return face.width * 0.04 })
            burnInProtectionManager.heightOffset = Qt.binding(function() { return face.height * 0.04 })
        }
    }

    DBusInterface {
        id: health
        objectName: "lowPowerHealth"
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: false
    }

    Item {
        id: content
        objectName: "lowPowerSafeContent"
        anchors.centerIn: parent
        width: face.unit
        height: face.unit
        readonly property real unit: face.unit

        Text {
            objectName: "lowPowerDate"
            style: face.textStyle
            styleColor: "#C0000000"
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.10
            width: parent.width * 0.9
            height: parent.height * 0.08
            text: Qt.formatDate(face.currentTime, "ddd d")
            color: face.ambient ? "#555555" : "#D0D0D0"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.family: UiScale.fontFamily
            font.pixelSize: Math.max(1, UiScale.textPx(content.unit * 0.055))
            fontSizeMode: Text.Fit
            minimumPixelSize: Math.min(9, font.pixelSize)
        }

        Text {
            objectName: "lowPowerAmPm"
            style: face.textStyle
            styleColor: "#C0000000"
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.21
            width: parent.width * 0.9
            height: parent.height * 0.06
            visible: face.twelveHour
            text: Qt.formatTime(face.currentTime, "AP")
            color: face.ambient ? "#AAAAAA" : "#FFFFFF"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.family: UiScale.fontFamily
            font.pixelSize: Math.max(1, UiScale.textPx(content.unit * 0.05))
            font.weight: Font.DemiBold
            fontSizeMode: Text.Fit
            minimumPixelSize: Math.min(9, font.pixelSize)
        }

        Text {
            objectName: "lowPowerTime"
            style: face.textStyle
            styleColor: "#C0000000"
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * (face.twelveHour ? 0.28 : 0.30)
            width: parent.width
            height: parent.height * 0.32
            text: face.timeText
            color: "#FFFFFF"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.family: UiScale.fontFamily
            font.pixelSize: Math.max(1, UiScale.textPx(content.unit * 0.30))
            font.weight: Font.Bold
            fontSizeMode: Text.Fit
            minimumPixelSize: Math.max(1, Math.min(20, content.unit * 0.12))
        }

        Row {
            id: statsRow
            objectName: "lowPowerStatsRow"
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.72
            height: parent.height * 0.22
            spacing: content.unit * 0.09

            Column {
                width: content.unit * 0.20
                height: statsRow.height
                spacing: content.unit * 0.015

                Icon {
                    objectName: "lowPowerStepsIcon"
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "ios-walk"
                    color: face.statColor
                    width: content.unit * 0.08
                    height: width
                }
                Text {
                    objectName: "lowPowerSteps"
                    style: face.textStyle
                    styleColor: "#C0000000"
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    text: face.todaySteps >= 0
                        ? Number(face.todaySteps).toLocaleString(Qt.locale(), "f", 0) : "--"
                    color: face.statColor
                    horizontalAlignment: Text.AlignHCenter
                    font.family: UiScale.fontFamily
                    font.pixelSize: Math.max(1, UiScale.textPx(content.unit * 0.055))
                    font.weight: Font.DemiBold
                    fontSizeMode: Text.Fit
                    minimumPixelSize: Math.min(9, font.pixelSize)
                }
            }

            Column {
                width: content.unit * 0.20
                height: statsRow.height
                spacing: content.unit * 0.015

                Icon {
                    objectName: "lowPowerHrIcon"
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "ios-heart-outline"
                    color: face.hrStale ? face.staleStatColor : face.statColor
                    width: content.unit * 0.08
                    height: width
                }
                Text {
                    objectName: "lowPowerHr"
                    style: face.textStyle
                    styleColor: "#C0000000"
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    text: face.hrKnown ? qsTr("%1").arg(face.hrBpm) : "--"
                    color: face.hrStale ? face.staleStatColor : face.statColor
                    horizontalAlignment: Text.AlignHCenter
                    font.family: UiScale.fontFamily
                    font.pixelSize: Math.max(1, UiScale.textPx(content.unit * 0.055))
                    font.weight: Font.DemiBold
                    fontSizeMode: Text.Fit
                    minimumPixelSize: Math.min(9, font.pixelSize)
                }
            }

            Column {
                width: content.unit * 0.20
                height: statsRow.height
                spacing: content.unit * 0.015

                Icon {
                    objectName: "lowPowerBatteryIcon"
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: face.charging ? "ios-battery-charging" : "ios-battery-full"
                    color: face.statColor
                    width: content.unit * 0.08
                    height: width
                }
                Text {
                    objectName: "lowPowerBattery"
                    style: face.textStyle
                    styleColor: "#C0000000"
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    text: face.batteryKnown ? qsTr("%1%").arg(face.batteryLevel) : "--"
                    color: face.statColor
                    horizontalAlignment: Text.AlignHCenter
                    font.family: UiScale.fontFamily
                    font.pixelSize: Math.max(1, UiScale.textPx(content.unit * 0.055))
                    font.weight: Font.DemiBold
                    fontSizeMode: Text.Fit
                    minimumPixelSize: Math.min(9, font.pixelSize)
                }
            }
        }
    }
}
