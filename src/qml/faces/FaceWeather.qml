/*
 * FaceWeather.qml: today's forecast on a watchface, from the same keys and
 * with the same expiry as the Weather glance. "--" when there is none.
 */

import QtQuick 2.12
import "../glances"
import "FaceData.js" as FaceData

GlanceSourceWeather {
    id: weather

    property QtObject model

    readonly property bool known: model.previewMode || patch.state === "ready"
    readonly property int code: model.previewMode ? 801 : patch.id
    readonly property string glyph: known ? FaceData.weatherGlyph(code) : ""
    readonly property string high: temperature(model.previewMode ? 294 : patch.maxK)
    readonly property string low: temperature(model.previewMode ? 285 : patch.minK)

    // The face's clock moves the forecast on to the next day.
    nowMs: model.now.getTime()

    function temperature(kelvin) {
        return known ? FaceData.degrees(kelvin, fahrenheit) : "--"
    }
}
