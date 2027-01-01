/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * Settings layer page of every glance detail (GLANCE_DETAILS.md). It is
 * opened like any other settings page ("<glance>-detail" in main.qml, tap on
 * a glance -> Desktop.showSettingsPage), so swiping right from the edge goes
 * back to the Glances list with the same gesture as every other detail.
 *
 * The page only hosts a DetailPager. What the pages say comes from one
 * controller per glance (qml/details/<Glance>Detail.qml), loaded when the
 * page is created, never earlier. A controller is an Item with:
 *
 *   pages, pageAt, pageCount, revision, horizontal, showArrows,
 *   initialIndex      the model of the pager (see DetailPager.qml)
 *   refresh()         optional; re-read data when the page is shown again
 *   perform(action)   optional; a tap on a page, row or button that has an
 *                     `action`. It may return where to go:
 *                       {detailKey, record}  a second detail stacked on this
 *                                            one (back returns here)
 *                       {page: "workouts"}   the Workouts page, or any
 *                                            settings page by its key
 *   record            optional; what a stacked detail is about
 *
 * There is no timer here and nothing runs after the page is closed.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import "../details"

Item {
    id: root
    objectName: "glanceDetailPage"
    property var pop

    // Which glance this page is the detail of.
    property string detailKey: ""
    property var record: null
    property Component stackedDetail: null

    readonly property var controllerFiles: ({
        "weather": "../details/WeatherDetail.qml",
        "sun": "../details/SunDetail.qml",
        "vo2": "../details/Vo2Detail.qml",
        "training": "../details/TrainingDetail.qml",
        "training-effect": "../details/TrainingEffectDetail.qml",
        "endurance": "../details/EnduranceDetail.qml",
        "last-activity": "../details/LastActivityDetail.qml",
        "activity": "../details/ActivityDetail.qml",
        "steps": "../details/StepsDetail.qml",
        "heart-rate": "../details/HeartRateDetail.qml",
        "sleep": "../details/SleepDetail.qml",
        "calories": "../details/CaloriesDetail.qml",
        "readiness": "../details/ReadinessDetail.qml"
    })
    readonly property alias controller: controllerLoader.item

    function perform(action) {
        var next = controller && controller.perform
            ? controller.perform(action) : null
        if (!next)
            return
        if (next.page === "workouts") {
            // The same way in as the Start Workout glance.
            if (typeof fitnessHost !== "undefined" && fitnessHost)
                fitnessHost.requestWorkoutsPage()
        } else if (next.page) {
            app.openPage(next.page)
        } else if (next.detailKey && root.parent && root.parent.push) {
            // The settings layer stack keeps this page (and its position)
            // underneath; the back swipe pops the stacked one.
            if (!stackedDetail)
                stackedDetail = Qt.createComponent("GlanceDetailPage.qml")
            root.parent.push(stackedDetail, { "detailKey": next.detailKey,
                                              "record": next.record })
        }
    }

    Loader {
        id: controllerLoader
        objectName: "detailController"
        source: root.controllerFiles[root.detailKey] || ""
        onLoaded: if (root.record) item.record = root.record
    }

    DetailPager {
        id: pager
        objectName: "detailPager"
        anchors.fill: parent
        pages: root.controller ? root.controller.pages : []
        pageAt: root.controller ? root.controller.pageAt : null
        pageCount: root.controller ? root.controller.pageCount : 0
        revision: root.controller ? root.controller.revision : 0
        horizontal: root.controller ? !!root.controller.horizontal : false
        showArrows: root.controller ? !!root.controller.showArrows : false
        initialIndex: root.controller ? root.controller.initialIndex : 0
        onBackRequested: if (root.pop) root.pop()
        onActionRequested: root.perform(action)
    }
}
