/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * SunDetail.qml: controller of the Sun detail (GLANCE_DETAILS.md). Created
 * by GlanceDetailPage only when the page is opened. It reads the location
 * keys (see SunGlance.js) and builds one page per day on demand, so opening
 * the screen costs one day's sun maths (a fraction of a millisecond). A
 * tap on a page steps the skyline angle (the mountain model) and writes it
 * back to its key. No timer, no network.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import Nemo.Configuration 1.0
import "DetailsSun.js" as Sun
import "../glances/SunGlance.js" as SunGlance

Item {
    id: root

    // The pager contract (see GlanceDetailPage.qml): one page per day, built
    // when it is first shown. Reading the keys inside pageAt() makes the
    // pages follow a change of location or clock.
    readonly property var pages: []
    readonly property var pageAt: function(index) {
        return Sun.pageAt(index, {
            "nowMs": root.nowMs,
            "use12h": !!use12h.value,
            "lat": Number(latitude.value),
            "lon": Number(longitude.value),
            "elevationM": Number(elevation.value),
            "horizonDeg": Number(horizon.value),
            "town": townName.value
        })
    }
    readonly property int pageCount: Sun.pageCount
    readonly property int revision: 0
    readonly property bool horizontal: false
    readonly property bool showArrows: true
    readonly property int initialIndex: Sun.initialIndex

    property real nowMs: Date.now()

    function refresh() {
        nowMs = Date.now()
    }

    // A tap on a page: the next skyline preset (0 is the open horizon), or
    // the choice of a town while there is none.
    function perform(action) {
        if (action === "town")
            return { "page": "timezone" }
        if (action === "horizon")
            horizon.value = Sun.nextHorizon(Number(horizon.value))
    }

    ConfigurationValue {
        id: use12h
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
        id: townName
        key: "/org/bolideos/location/name"
        defaultValue: ""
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
}
