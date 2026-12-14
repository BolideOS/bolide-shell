/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * WeatherDetail.qml: controller of the Weather detail (GLANCE_DETAILS.md).
 * Created by GlanceDetailPage only when the page is opened; it reads the
 * weather keys once and again when one changes. No timer, no network.
 * The pages themselves are built by DetailsWeather.js.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import Nemo.Configuration 1.0
import "DetailsWeather.js" as Weather

Item {
    id: root

    // The pager contract (see GlanceDetailPage.qml).
    readonly property var pages: Weather.build({
        "nowMs": nowMs,
        "use12h": !!use12h.value,
        "fahrenheit": !!useFahrenheit.value,
        "forecastJson": String(forecast.value),
        "legacy": {
            "day0Ms": Number(timestampDay0.value) * 1000,
            "days": [day0.value, day1.value, day2.value, day3.value,
                     day4.value]
        }
    })
    readonly property int revision: 0
    readonly property bool horizontal: false
    readonly property bool showArrows: false
    readonly property int initialIndex: 0
    readonly property var pageAt: null
    readonly property int pageCount: 0

    property real nowMs: Date.now()

    function refresh() {
        nowMs = Date.now()
    }

    ConfigurationValue {
        id: use12h
        key: "/org/bolideos/settings/use-12h-format"
        defaultValue: false
    }

    ConfigurationValue {
        id: useFahrenheit
        key: "/org/bolideos/settings/use-fahrenheit"
        defaultValue: false
    }

    // Hourly weather, air quality, UV and the longer forecast, written by the
    // phone companion; see DetailsWeather.js for the contract.
    ConfigurationValue {
        id: forecast
        key: "/org/bolideos/weather/forecast"
        defaultValue: ""
    }

    ConfigurationValue {
        id: timestampDay0
        key: "/org/asteroidos/weather/timestamp-day0"
        defaultValue: 0
    }

    WeatherDayKeys { id: day0; day: 0 }
    WeatherDayKeys { id: day1; day: 1 }
    WeatherDayKeys { id: day2; day: 2 }
    WeatherDayKeys { id: day3; day: 3 }
    WeatherDayKeys { id: day4; day: 4 }
}
