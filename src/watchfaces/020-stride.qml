import QtQuick 2.12
import Nemo.DBus 2.0
import org.asteroid.utils 1.0
import org.bolide.ui 1.0

Item {
    id: face
    objectName: "strideWatchface"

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
    readonly property bool batteryKnown:
        typeof powerdDisplay !== "undefined" && powerdDisplay.batteryKnown
    readonly property int batteryLevel: batteryKnown ? powerdDisplay.batteryLevel : 0
    readonly property int foregroundStyle: ambient ? Text.Normal : Text.Outline
    property real todaySteps: -1
    property string stepsDay: ""
    property string healthFault: ""
    property bool ready: false
    property bool summaryPending: false
    property int summaryGeneration: 0

    function refreshSteps() {
        if (!healthActive || summaryPending)
            return
        var generation = summaryGeneration
        summaryPending = true
        health.typedCall("GetHealthSummary", [], function(reply) {
            summaryPending = false
            if (!healthActive)
                return
            if (generation !== summaryGeneration) {
                refreshSteps()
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
            } catch (error) {
                reportHealthFault(String(error))
            }
        }, function(error) {
            summaryPending = false
            if (!healthActive)
                return
            if (generation !== summaryGeneration) {
                refreshSteps()
                return
            }
            reportHealthFault(String(error))
        })
    }

    function reportHealthFault(error) {
        todaySteps = -1
        healthFault = error
        console.warn("[Stride] GetHealthSummary: " + error)
    }

    onHealthActiveChanged: {
        ++summaryGeneration
        if (stepsDay !== currentDay)
            todaySteps = -1
        healthFault = ""
        refreshSteps()
    }
    onCurrentMinuteChanged: {
        if (stepsDay !== currentDay)
            todaySteps = -1
        ++summaryGeneration
        refreshSteps()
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
        objectName: "strideHealth"
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: false
    }

    Item {
        id: content
        objectName: "strideSafeContent"
        anchors.centerIn: parent
        width: DeviceSpecs.hasRoundScreen
            ? Math.min(parent.width, parent.height) * 0.64 : parent.width * 0.86
        height: (DeviceSpecs.hasRoundScreen
                 ? Math.min(parent.width, parent.height) * 0.64
                 : parent.height * 0.80)
        readonly property real unit: Math.min(width, height)

        Text {
            objectName: "strideDate"
            style: face.foregroundStyle
            styleColor: "#C0000000"
            anchors.top: parent.top
            width: parent.width
            height: parent.height * 0.13
            text: Qt.formatDate(face.currentTime, "ddd, d MMM").toLocaleUpperCase()
            color: face.ambient ? "#AAAAAA" : "#7ED8E3"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.family: UiScale.fontFamily
            font.pixelSize: Math.max(1, UiScale.textPx(content.unit * 0.075))
            font.weight: Font.DemiBold
            fontSizeMode: Text.Fit
            minimumPixelSize: Math.min(10, font.pixelSize)
        }

        Text {
            objectName: "strideTime"
            style: face.foregroundStyle
            styleColor: "#C0000000"
            anchors.top: parent.top
            anchors.topMargin: parent.height * 0.13
            width: parent.width
            height: parent.height * 0.36
            text: Qt.formatTime(face.currentTime, face.twelveHour ? "h:mm ap" : "hh:mm")
            color: "#FFFFFF"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.family: UiScale.fontFamily
            font.pixelSize: Math.max(1, UiScale.textPx(content.unit * 0.30))
            font.weight: Font.Bold
            fontSizeMode: Text.Fit
            minimumPixelSize: Math.max(1, Math.min(20, content.unit * 0.12))
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.51
            width: parent.width * 0.20
            height: Math.max(1, content.unit * 0.008)
            color: face.ambient ? "#555555" : "#7ED8E3"
        }

        Text {
            objectName: "strideSteps"
            style: face.foregroundStyle
            styleColor: "#C0000000"
            y: parent.height * 0.56
            width: parent.width
            height: parent.height * 0.20
            text: face.todaySteps >= 0
                ? Number(face.todaySteps).toLocaleString(Qt.locale(), "f", 0) : "--"
            color: "#FFFFFF"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.family: UiScale.fontFamily
            font.pixelSize: Math.max(1, UiScale.textPx(content.unit * 0.18))
            font.weight: Font.DemiBold
            fontSizeMode: Text.Fit
            minimumPixelSize: Math.max(1, Math.min(14, content.unit * 0.10))
        }

        Text {
            objectName: "strideStepsLabel"
            style: face.foregroundStyle
            styleColor: "#C0000000"
            y: parent.height * 0.76
            width: parent.width
            height: parent.height * 0.10
            text: face.healthFault.length ? qsTr("Steps unavailable") : qsTr("Steps today")
            color: face.ambient ? "#AAAAAA" : "#B9EA83"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.family: UiScale.fontFamily
            font.pixelSize: Math.max(1, UiScale.textPx(content.unit * 0.065))
            fontSizeMode: Text.Fit
            minimumPixelSize: Math.min(10, font.pixelSize)
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            height: parent.height * 0.10
            width: parent.width * 0.44
            spacing: content.unit * 0.035

            Rectangle {
                id: batteryMeter
                anchors.verticalCenter: parent.verticalCenter
                width: content.unit * 0.16
                height: content.unit * 0.012
                color: face.ambient ? "#383838" : "#A0484848"
                Rectangle {
                    height: parent.height
                    width: parent.width * Math.max(0, Math.min(100, face.batteryLevel)) / 100
                    visible: face.batteryKnown
                    color: face.ambient ? "#AAAAAA"
                        : (face.batteryLevel <= 15 ? "#FF977D" : "#B9EA83")
                }
            }

            Text {
                objectName: "strideBattery"
                style: face.foregroundStyle
                styleColor: "#C0000000"
                height: parent.height
                width: parent.width - batteryMeter.width - parent.spacing
                text: face.batteryKnown ? qsTr("%1%").arg(face.batteryLevel) : "--"
                color: "#CCCCCC"
                verticalAlignment: Text.AlignVCenter
                font.family: UiScale.fontFamily
                font.pixelSize: Math.max(1, UiScale.textPx(content.unit * 0.07))
                fontSizeMode: Text.Fit
                minimumPixelSize: Math.min(10, font.pixelSize)
            }
        }
    }
}
