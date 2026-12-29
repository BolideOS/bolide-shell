import QtQuick 2.12
import Nemo.Configuration 1.0
import Nemo.DBus 2.0
import org.asteroid.utils 1.0
import org.asteroid.controls 1.0
import org.bolide.ui 1.0
import "qrc:/qml/GShockLcd.js" as Gs

// G-Shock style face. The 3D look (bezel, recessed LCD windows, gauge
// housings, hands and their shadows) is pre-rendered by
// artwork/gshock-lcd/generate_gshock_lcd.py; the watch only composites those
// textures. Everything dynamic is drawn on top: a Pathfinder style dot matrix
// (weekday name + step bars of the last 12 hours), two seven segment LCDs
// (steps today, last heart rate), the battery needle and the weather icon.
// There are no seconds, no timers and no animation: everything follows the
// once-a-minute wall clock tick.
Item {
    id: face
    objectName: "gshockLcdWatchface"

    // Placement of the dynamic parts, in face-diameter units. Mirrors LAYOUT
    // in artwork/gshock-lcd/generate_gshock_lcd.py; change both together.
    readonly property var matrixRect: [0.21, 0.20, 0.58, 0.175]
    readonly property var stepsRect: [0.585, 0.445, 0.28, 0.11]
    readonly property var hrRect: [0.655, 0.625, 0.15, 0.13]
    readonly property var batteryCenter: [0.285, 0.49]
    readonly property var boltCenter: [0.2868, 0.55]
    readonly property var weatherCenter: [0.5, 0.745]
    readonly property real needleSpan: 135
    readonly property var handShadowOffset: [0.010, 0.014]

    // Faces are loaded from /usr/share/bolide-launcher, which has no
    // watchfaces-img directory; the textures are then read from the install
    // directory (see the face texture below).
    property string artRoot: "../watchfaces-img/"
    readonly property string installedArtRoot:
        "file:///usr/share/bolide-shell/watchfaces-img/"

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
    readonly property int hours: currentTime.getHours()
    readonly property int minutes: currentTime.getMinutes()
    readonly property int weekday: currentTime.getDay()
    readonly property real hourAngle: ((hours % 12) + minutes / 60) * 30
    readonly property real minuteAngle: minutes * 6

    readonly property bool batteryKnown: previewMode
        || (typeof powerdDisplay !== "undefined" && powerdDisplay.batteryKnown
            && powerdDisplay.batteryLevel >= 0)
    readonly property int batteryLevel: previewMode ? 72
        : (batteryKnown ? Math.min(100, powerdDisplay.batteryLevel) : 0)
    readonly property bool charging: !previewMode
        && typeof powerdDisplay !== "undefined" && powerdDisplay.chargingVisualActive

    // What the preview (watchface picker) shows: sample data, no D-Bus.
    readonly property var previewLevels: Gs.barLevels(
        [120, 40, 0, 0, 0, 80, 650, 1100, 480, 900, 1500, 700])
    readonly property real shownSteps: previewMode ? 8342 : todaySteps
    readonly property int shownHr: previewMode ? 72 : hrBpm
    readonly property var shownLevels: previewMode ? previewLevels : chartLevels
    readonly property string hrLabel: Gs.heartRateLabel(
        shownHr > 0, previewMode ? 0 : currentTime.getTime() - hrTimestampMs)

    readonly property int weatherKeyDay:
        Gs.weatherIconState(weatherStamp.value, 0, currentTime.getTime()).keyDay
    readonly property real weatherCode: previewMode ? 800 : Number(weatherId.value)
    readonly property var weatherState:
        Gs.weatherIconState(weatherStamp.value, weatherCode, currentTime.getTime())
    readonly property bool weatherReady: previewMode || weatherState.ready

    property real todaySteps: -1
    property string stepsDay: ""
    property int hrBpm: -1
    property real hrTimestampMs: 0
    property var chartLevels: null
    property real chartHour: 0
    property real chartSteps: -1
    property bool ready: false
    property bool summaryPending: false
    property int summaryGeneration: 0
    property bool chartPending: false
    property int chartGeneration: 0

    function sameLevels(a, b) {
        return a !== null && b !== null && a.join(",") === b.join(",")
    }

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
                console.warn("[GShockLcd] GetHealthSummary: " + String(error))
                todaySteps = -1
                hrBpm = -1
                return
            }
            refreshChart()
        }, function(error) {
            summaryPending = false
            if (!healthActive)
                return
            if (generation !== summaryGeneration) {
                refreshSummary()
                return
            }
            console.warn("[GShockLcd] GetHealthSummary: " + String(error))
            todaySteps = -1
            hrBpm = -1
        })
    }

    // The hourly history only changes when a new hour starts or new steps
    // arrive, so it is fetched then and not on every minute tick.
    function refreshChart() {
        if (!healthActive || chartPending)
            return
        var nowMs = currentTime.getTime()
        var hour = Gs.hourStartMs(nowMs)
        if (chartLevels !== null && hour === chartHour && todaySteps === chartSteps)
            return
        var generation = chartGeneration
        var steps = todaySteps
        chartPending = true
        health.typedCall("GetHealthDataAggregated", [
            {"type": "s", "value": "steps"},
            {"type": "x", "value": Gs.chartFromMs(nowMs)},
            {"type": "x", "value": nowMs},
            {"type": "i", "value": 60}
        ], function(reply) {
            chartPending = false
            if (!healthActive)
                return
            if (generation !== chartGeneration) {
                refreshChart()
                return
            }
            try {
                var levels = Gs.barLevels(Gs.parseStepBuckets(reply, nowMs))
                if (!sameLevels(levels, chartLevels))
                    chartLevels = levels
                chartHour = hour
                chartSteps = steps
            } catch (error) {
                console.warn("[GShockLcd] GetHealthDataAggregated: " + String(error))
                chartLevels = null
            }
        }, function(error) {
            chartPending = false
            if (!healthActive)
                return
            if (generation !== chartGeneration) {
                refreshChart()
                return
            }
            console.warn("[GShockLcd] GetHealthDataAggregated: " + String(error))
            chartLevels = null
        })
    }

    function repaintLcds() {
        matrixCanvas.requestPaint()
        stepsCanvas.requestPaint()
        hrCanvas.requestPaint()
    }

    onHealthActiveChanged: {
        ++summaryGeneration
        ++chartGeneration
        if (stepsDay !== currentDay)
            todaySteps = -1
        if (chartHour !== Gs.hourStartMs(currentTime.getTime()))
            chartLevels = null
        refreshSummary()
    }
    onCurrentMinuteChanged: {
        if (stepsDay !== currentDay)
            todaySteps = -1
        ++summaryGeneration
        ++chartGeneration
        refreshSummary()
    }
    onAmbientChanged: if (!ambient) repaintLcds()
    onShownLevelsChanged: matrixCanvas.requestPaint()
    onWeekdayChanged: matrixCanvas.requestPaint()
    onShownStepsChanged: stepsCanvas.requestPaint()
    onShownHrChanged: hrCanvas.requestPaint()
    Component.onCompleted: {
        ready = true
        if (!previewMode && typeof burnInProtectionManager !== "undefined") {
            burnInProtectionManager.widthOffset = Qt.binding(function() { return face.width * 0.04 })
            burnInProtectionManager.heightOffset = Qt.binding(function() { return face.height * 0.04 })
        }
    }

    ConfigurationValue {
        id: weatherStamp
        objectName: "gshockWeatherStamp"
        key: "/org/asteroidos/weather/timestamp-day0"
        defaultValue: 0
    }

    ConfigurationValue {
        id: weatherId
        objectName: "gshockWeatherId"
        key: "/org/asteroidos/weather/day" + face.weatherKeyDay + "/id"
        defaultValue: ""
    }

    DBusInterface {
        id: health
        objectName: "gshockLcdHealth"
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: false
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
    }

    // The square the whole face is laid out in.
    Item {
        id: box
        objectName: "gshockLcdBox"
        width: Math.min(face.width, face.height)
        height: width
        anchors.centerIn: parent

        // The face art stays loaded in ambient mode so waking is never
        // delayed by decoding it; only its visibility changes.
        Image {
            objectName: "gshockLcdFace"
            anchors.fill: parent
            source: face.artRoot + "gshock-lcd-face.jpg"
            smooth: true
            onStatusChanged: {
                if (status === Image.Error && face.artRoot !== face.installedArtRoot)
                    face.artRoot = face.installedArtRoot
            }
            visible: !face.ambient
        }

        Canvas {
            id: matrixCanvas
            objectName: "gshockLcdMatrix"
            x: box.width * face.matrixRect[0]
            y: box.width * face.matrixRect[1]
            width: box.width * face.matrixRect[2]
            height: box.width * face.matrixRect[3]
            renderTarget: Canvas.Image
            visible: !face.ambient
            onPaint: {
                if (width > 0 && height > 0)
                    Gs.paintMatrix(getContext("2d"), width, height,
                                   Gs.matrixFrame(face.weekday, face.shownLevels))
            }
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
        }

        Canvas {
            id: stepsCanvas
            objectName: "gshockLcdSteps"
            x: box.width * face.stepsRect[0]
            y: box.width * face.stepsRect[1]
            width: box.width * face.stepsRect[2]
            height: box.width * face.stepsRect[3]
            renderTarget: Canvas.Image
            visible: !face.ambient
            onPaint: {
                if (width > 0 && height > 0)
                    Gs.paintDigits(getContext("2d"), width, height,
                                   Gs.cellText(face.shownSteps, Gs.MAX_STEPS_DIGITS),
                                   Gs.MAX_STEPS_DIGITS, 0.14, 0.72)
            }
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
        }

        Canvas {
            id: hrCanvas
            objectName: "gshockLcdHeartRate"
            x: box.width * face.hrRect[0]
            y: box.width * face.hrRect[1]
            width: box.width * face.hrRect[2]
            height: box.width * face.hrRect[3]
            renderTarget: Canvas.Image
            visible: !face.ambient
            onPaint: {
                if (width > 0 && height > 0)
                    Gs.paintDigits(getContext("2d"), width, height,
                                   Gs.cellText(face.shownHr, 3), 3, 0.08, 0.60)
            }
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
        }

        Text {
            objectName: "gshockLcdHeartRateLabel"
            x: hrCanvas.x
            y: hrCanvas.y + hrCanvas.height * 0.70
            width: hrCanvas.width
            height: hrCanvas.height * 0.24
            visible: !face.ambient
            text: face.hrLabel
            color: Gs.INK
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.family: UiScale.fontFamily
            font.bold: true
            font.pixelSize: Math.max(1, UiScale.textPx(box.width * 0.045))
            fontSizeMode: Text.Fit
            minimumPixelSize: Math.min(8, font.pixelSize)
        }

        // Weather in the lower gauge: the current icon, or a crossed-out
        // cloud while the phone has not pushed a forecast covering today.
        Icon {
            objectName: "gshockLcdWeatherIcon"
            width: box.width * 0.13
            height: width
            x: box.width * face.weatherCenter[0] - width / 2
            y: box.width * face.weatherCenter[1] - height / 2
            visible: face.weatherReady && !face.ambient
            name: face.previewMode ? "ios-sunny" : face.weatherState.name
        }

        Image {
            objectName: "gshockLcdCloudOff"
            width: box.width * 0.14
            height: width
            x: box.width * face.weatherCenter[0] - width / 2
            y: box.width * face.weatherCenter[1] - height / 2
            source: face.artRoot + "gshock-cloud-off.png"
            smooth: true
            visible: !face.weatherReady && !face.ambient
        }

        Image {
            objectName: "gshockLcdBolt"
            width: box.width * 64 / 512
            height: width
            x: box.width * face.boltCenter[0] - width / 2
            y: box.width * face.boltCenter[1] - height / 2
            source: face.artRoot + "gshock-bolt.png"
            smooth: true
            visible: face.charging && !face.ambient
        }

        // Battery needle, 0 % at -135 degrees to 100 % at +135, hidden
        // while the level is unknown.
        Item {
            objectName: "gshockLcdNeedle"
            width: box.width
            height: box.width
            visible: face.batteryKnown && !face.ambient
            Image {
                x: box.width * face.batteryCenter[0] - width / 2 + box.width * 0.006
                y: box.width * face.batteryCenter[1] - height / 2 + box.width * 0.009
                width: box.width * 32 / 512
                height: box.width * 160 / 512
                source: face.artRoot + "gshock-needle-shadow.png"
                smooth: true
                rotation: -face.needleSpan + 2 * face.needleSpan * face.batteryLevel / 100
            }
            Image {
                x: box.width * face.batteryCenter[0] - width / 2
                y: box.width * face.batteryCenter[1] - height / 2
                width: box.width * 32 / 512
                height: box.width * 160 / 512
                source: face.artRoot + "gshock-needle.png"
                smooth: true
                rotation: -face.needleSpan + 2 * face.needleSpan * face.batteryLevel / 100
            }
        }

        // Hand shadows: the offset is applied to the container, so it keeps
        // pointing away from the light whatever the hands do.
        Item {
            objectName: "gshockLcdHandShadows"
            x: box.width * face.handShadowOffset[0]
            y: box.width * face.handShadowOffset[1]
            width: box.width
            height: box.width
            visible: !face.ambient
            Image {
                anchors.centerIn: parent
                width: box.width * 72 / 512
                height: box.width
                source: face.artRoot + "gshock-hour-shadow.png"
                smooth: true
                rotation: face.hourAngle
            }
            Image {
                anchors.centerIn: parent
                width: box.width * 72 / 512
                height: box.width
                source: face.artRoot + "gshock-minute-shadow.png"
                smooth: true
                rotation: face.minuteAngle
            }
        }

        Image {
            objectName: "gshockLcdHourHand"
            anchors.centerIn: parent
            width: box.width * 72 / 512
            height: box.width
            source: face.artRoot + "gshock-hour.png"
            smooth: true
            opacity: face.ambient ? 0.55 : 1
            rotation: face.hourAngle
        }

        Image {
            objectName: "gshockLcdMinuteHand"
            anchors.centerIn: parent
            width: box.width * 72 / 512
            height: box.width
            source: face.artRoot + "gshock-minute.png"
            smooth: true
            opacity: face.ambient ? 0.55 : 1
            rotation: face.minuteAngle
        }

        Image {
            objectName: "gshockLcdHubs"
            anchors.fill: parent
            source: face.artRoot + "gshock-overlay.png"
            smooth: true
            visible: !face.ambient
        }

        // Ambient mode: black, twelve hour marks and the dimmed hands only.
        Repeater {
            model: face.ambient ? 12 : 0
            Rectangle {
                objectName: "gshockLcdAmbientMark"
                readonly property real ringRadius: box.width * 0.44
                width: box.width * (index % 3 === 0 ? 0.022 : 0.012)
                height: width
                radius: width / 2
                color: "#ff7a12"
                opacity: 0.7
                x: box.width / 2 - width / 2 + Math.sin(index * Math.PI / 6) * ringRadius
                y: box.width / 2 - height / 2 - Math.cos(index * Math.PI / 6) * ringRadius
            }
        }
    }
}
