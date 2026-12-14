/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * WeatherDayKeys.qml: one forecast day of the AsteroidOS weather protocol
 * (/org/asteroidos/weather/day<N>/{id,min-temp,max-temp}, Kelvin).
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import Nemo.Configuration 1.0

Item {
    property int day: 0

    ConfigurationValue {
        id: owmId
        key: "/org/asteroidos/weather/day" + day + "/id"
        defaultValue: ""
    }

    ConfigurationValue {
        id: minTemp
        key: "/org/asteroidos/weather/day" + day + "/min-temp"
        defaultValue: NaN
    }

    ConfigurationValue {
        id: maxTemp
        key: "/org/asteroidos/weather/day" + day + "/max-temp"
        defaultValue: NaN
    }

    readonly property var value: ({
        "id": owmId.value,
        "minK": Number(minTemp.value),
        "maxK": Number(maxTemp.value)
    })
}
