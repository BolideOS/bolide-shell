/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailRecordSource.qml: the published record of one Fitness glance, for a
 * detail that is built from it. The record is read when the detail opens and
 * again when the registry announces that glances changed (the Fitness app
 * only publishes while it is awake and demanded), so there is no timer and
 * no polling. `record.detail` is the additive, versioned map the Fitness
 * side publishes for the detail pages (GLANCE_DETAILS.md, "Data contracts").
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12

Item {
    id: root

    // The registry glance id, e.g. "vo2max".
    property string glanceId: ""
    // The registry object; null where there is none (host tests set it).
    property var registry: typeof glanceRegistry !== "undefined"
                           ? glanceRegistry : null

    // The Fitness host; null where there is none (host tests may set it).
    property var host: typeof fitnessHost !== "undefined" ? fitnessHost : null

    // The published record, {} when the glance is not published.
    property var record: ({})
    readonly property bool available: !!record && record.id !== undefined
    // The versioned detail map of the record, {} when there is none.
    readonly property var detail:
        record && record.detail && typeof record.detail === "object"
        ? record.detail : ({})

    function refresh() {
        var list = registry && registry.allGlances ? registry.allGlances() : []
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === glanceId) {
                record = list[i]
                return
            }
        }
        record = ({})
    }

    Connections {
        target: root.registry
        ignoreUnknownSignals: true
        onGlancesChanged: root.refresh()
    }

    // The Fitness runtime starts lazily and publishes when it does, so right
    // after boot nothing is published yet; opening the detail asks for it
    // once and the registry's change signal then fills the pages in.
    Component.onCompleted: {
        refresh()
        if (!available && host && !host.ready && host.ensureGlancePublisher)
            host.ensureGlancePublisher()
    }
}
