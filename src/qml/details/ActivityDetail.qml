/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * ActivityDetail.qml: controller of one activity's detail (GLANCE_DETAILS.md),
 * stacked on the Last Activity detail. It shows what the glance record says
 * at once and asks powerd for the workout summary, asynchronously and once.
 * Nothing runs after that, and the summary is released with the page.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import Nemo.Configuration 1.0
import Nemo.DBus 2.0
import "DetailsActivity.js" as Activity

Item {
    id: root

    // The pager contract (see GlanceDetailPage.qml).
    readonly property var pages: Activity.build({
        "nowMs": nowMs,
        "use12h": !!use12h.value,
        "miles": !!useFahrenheit.value,
        "record": record,
        "summary": summary,
        "loading": loading
    })
    readonly property int revision: 0
    readonly property bool horizontal: false
    readonly property bool showArrows: false
    readonly property int initialIndex: 0
    readonly property var pageAt: null
    readonly property int pageCount: 0

    // The list entry of the activity: {sessionId, startMs, type, ...}.
    property var record: null
    property var summary: null
    property bool loading: false
    property string requestedId: ""
    property real nowMs: Date.now()

    function refresh() {
        nowMs = Date.now()
    }

    function load() {
        var id = record && record.sessionId ? String(record.sessionId) : ""
        requestedId = id
        summary = id ? Activity.cached(id) : null
        loading = !!id && !summary
        if (!loading)
            return
        powerd.typedCall("GetWorkoutSummary", [{ "type": "s", "value": id }],
                         function(reply) { if (root) root.receive(id, reply) },
                         function() { if (root) root.receive(id, "") })
    }

    // A late reply for another activity is ignored.
    function receive(id, reply) {
        if (id !== requestedId)
            return
        var parsed = Activity.parseSummary(reply, id)
        Activity.remember(parsed)
        summary = parsed
        loading = false
    }

    onRecordChanged: load()

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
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
}
