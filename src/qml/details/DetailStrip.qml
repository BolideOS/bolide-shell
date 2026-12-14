/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailStrip.qml: body kind "strip"
 *   { bar: {segments, marker, gaps}, legend: [{label, value, color}] }
 * One wide segmented bar (a fitness band scale, the sleep phases of a
 * night) with a legend of its colours underneath. The bar is a GlanceBar,
 * so a detail and its glance draw a scale the same way.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.bolide.glances 1.0
import "../"

Item {
    id: root
    property var spec: ({})
    property color accent: GlanceStyle.textPrimary

    readonly property var legend: spec.legend || []

    Column {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        spacing: GlanceStyle.detailGap

        GlanceBar {
            objectName: "detailStripBar"
            width: parent.width
            spec: root.spec.bar || null
        }

        Repeater {
            model: root.legend

            Item {
                objectName: "detailLegendRow"
                width: parent.width
                height: GlanceStyle.detailRowSize + GlanceStyle.lineSpacing

                Rectangle {
                    id: swatch
                    anchors.verticalCenter: parent.verticalCenter
                    width: GlanceStyle.dotSize
                    height: width
                    radius: width / 2
                    color: GlanceStyle.resolve(modelData.color)
                }

                Label {
                    anchors.left: swatch.right
                    anchors.leftMargin: GlanceStyle.iconMargin
                    anchors.right: legendValue.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.label || ""
                    font: GlanceStyle.detailRowFont
                    color: GlanceStyle.textPrimary
                    elide: Text.ElideRight
                }

                Label {
                    id: legendValue
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.value || "--"
                    font: GlanceStyle.detailRowBoldFont
                    color: GlanceStyle.textPrimary
                }
            }
        }
    }
}
