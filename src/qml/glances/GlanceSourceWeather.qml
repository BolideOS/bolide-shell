/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * GlanceSourceWeather.qml: today's forecast for the Weather glance, read from
 * the same dconf keys the Today page uses. The glance list loads it only
 * once the list has been shown and calls refresh() each time the list becomes
 * visible, so the forecast day rolls over. It reacts to the keys changing;
 * there is no timer and no polling.
 *
 * patch = { state: "ready" | "empty", id, minK, maxK }   (Kelvin)
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import Nemo.Configuration 1.0

Item {
    id: root

    property real nowMs: Date.now()
    // The user's temperature unit, for the range on the card.
    readonly property bool fahrenheit: !!useFahrenheit.value

    function refresh() {
        nowMs = Date.now()
    }

    ConfigurationValue {
        id: useFahrenheit
        key: "/org/bolideos/settings/use-fahrenheit"
        defaultValue: false
    }

    ConfigurationValue {
        id: timestampDay0
        key: "/org/asteroidos/weather/timestamp-day0"
        defaultValue: 0
    }

    // Index of today in the forecast days the watch received (0 to 4).
    readonly property int day:
        Math.round((nowMs - timestampDay0.value * 1000) / 86400000)
    readonly property bool dayValid: day >= 0 && day < 5
    readonly property int keyDay: Math.max(0, Math.min(4, day))

    ConfigurationValue {
        id: owmId
        key: "/org/asteroidos/weather/day" + root.keyDay + "/id"
        defaultValue: ""
    }

    ConfigurationValue {
        id: minTemp
        key: "/org/asteroidos/weather/day" + root.keyDay + "/min-temp"
        defaultValue: 273
    }

    ConfigurationValue {
        id: maxTemp
        key: "/org/asteroidos/weather/day" + root.keyDay + "/max-temp"
        defaultValue: 273
    }

    readonly property var patch: {
        var id = Number(owmId.value)
        var ready = dayValid && owmId.value !== "" && isFinite(id)
        return {
            "state": ready ? "ready" : "empty",
            "id": ready ? id : 0,
            "minK": Number(minTemp.value),
            "maxK": Number(maxTemp.value)
        }
    }
}
