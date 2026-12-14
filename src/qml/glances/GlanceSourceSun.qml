/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * GlanceSourceSun.qml: sunrise and sunset for the Sun glance, computed from
 * the location keys (see SunGlance.js for the contract). The glance list
 * loads it only once the list has been shown and calls refresh() each time
 * the list becomes visible, so the time to sunset is current. It reacts to
 * the location keys changing; there is no timer and no polling, and the sun
 * is computed once per refresh (about a tenth of a millisecond).
 *
 * patch = SunGlance.summary() plus { use12h }
 *
 * BSD License - see project root for full text.
 */

import QtQuick 2.12
import Nemo.Configuration 1.0
import "SunGlance.js" as SunGlance

Item {
    id: root

    property real nowMs: Date.now()
    readonly property bool use12h: !!use12hValue.value

    function refresh() {
        nowMs = Date.now()
    }

    ConfigurationValue {
        id: use12hValue
        key: "/org/bolideos/settings/use-12h-format"
        defaultValue: false
    }

    ConfigurationValue {
        id: latitude
        key: "/org/bolideos/location/latitude"
        defaultValue: SunGlance.notSet
    }

    ConfigurationValue {
        id: longitude
        key: "/org/bolideos/location/longitude"
        defaultValue: SunGlance.notSet
    }

    ConfigurationValue {
        id: elevation
        key: "/org/bolideos/location/elevation-m"
        defaultValue: 0
    }

    ConfigurationValue {
        id: horizon
        key: "/org/bolideos/location/horizon-deg"
        defaultValue: 0
    }

    readonly property var patch: {
        var result = SunGlance.summary(nowMs, {
            "lat": Number(latitude.value),
            "lon": Number(longitude.value),
            "elevationM": Number(elevation.value),
            "horizonDeg": Number(horizon.value)
        })
        result.use12h = use12h
        return result
    }
}
