/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailPage.qml: one screen of a glance detail. It draws the page model
 * (GLANCE_DETAILS.md):
 *
 *   { id, accent, caption, header: {value, unit, label, sub},
 *     body: {kind, ...}, footer }
 *
 * The header (big value on top) and the footer are optional. The body is one
 * of the kinds below, each in its own file and created only when a page that
 * uses it is shown. A page with no data shows the `text` kind: a plain
 * message, never an empty chart. Foreground is fully opaque everywhere.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.bolide.glances 1.0

Item {
    id: page
    objectName: "detailPage"

    property var spec: ({})
    // A page with an `action` reports a tap on it; a swipe still scrolls.
    signal actionTriggered(string action)
    // Room kept free at the top and bottom edge (the day arrows).
    property real topReserve: 0
    property real bottomReserve: 0

    readonly property var header: spec && spec.header ? spec.header : null
    readonly property var body:
        spec && spec.body ? spec.body : ({ "kind": "text", "text": "" })
    readonly property color accentColor: GlanceStyle.resolve(spec.accent)
    readonly property real contentWidth:
        Math.max(0, width - 2 * GlanceStyle.detailSideInset)
    // What the body needs at least, and what is left for the header. When a
    // large text size leaves too little, the optional header lines (label,
    // then sub) are left out rather than cutting the body off.
    readonly property real bodyNeed:
        bodyLoader.item ? bodyLoader.item.implicitHeight : 0
    readonly property real headRoom:
        height - GlanceStyle.detailTopInset - topReserve
        - GlanceStyle.detailBottomInset - bottomReserve
        - (footer.visible ? footer.height + GlanceStyle.detailGap : 0)
        - bodyNeed - GlanceStyle.detailGap
    readonly property real fixedHead:
        (spec.caption ? captionLabel.implicitHeight + GlanceStyle.lineSpacing : 0)
        + (header && header.value ? bigValue.implicitHeight
                                    + GlanceStyle.lineSpacing : 0)
    // The label wraps to a second line only when the room is there; a long
    // workout name is shortened with an ellipsis rather than dropped.
    readonly property int labelLines:
        headRoom - fixedHead >= 2 * labelMetrics.height ? 2 : 1
    readonly property bool showLabel:
        !!(header && header.label)
        && fixedHead + headerLabel.implicitHeight <= headRoom
    readonly property bool showSub:
        !!(header && header.sub)
        && fixedHead + (showLabel ? headerLabel.implicitHeight
                                    + GlanceStyle.lineSpacing : 0)
           + headerSub.implicitHeight <= headRoom
    readonly property var kindFiles: ({
        "columns": "DetailColumns.qml",
        "rows": "DetailRows.qml",
        "bars": "DetailBars.qml",
        "trend": "DetailTrend.qml",
        "dial": "DetailDial.qml",
        "strip": "DetailStrip.qml",
        "hypnogram": "DetailHypnogram.qml",
        "text": "DetailText.qml"
    })

    FontMetrics { id: labelMetrics; font: GlanceStyle.detailLabelFont }

    MouseArea {
        objectName: "detailAction"
        anchors.fill: parent
        enabled: !!(page.spec && page.spec.action)
        onClicked: page.actionTriggered(String(page.spec.action))
    }

    Column {
        id: top
        objectName: "detailHeader"
        x: GlanceStyle.detailSideInset
        y: GlanceStyle.detailTopInset + page.topReserve
        width: page.contentWidth
        spacing: GlanceStyle.lineSpacing

        Label {
            id: captionLabel
            visible: !!page.spec.caption
            width: parent.width
            text: page.spec.caption || ""
            font: GlanceStyle.detailCaptionFont
            color: page.accentColor
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        Item {
            visible: !!(page.header && page.header.value)
            width: parent.width
            height: visible ? bigValue.height : 0

            Label {
                id: bigValue
                objectName: "detailBigValue"
                text: page.header ? (page.header.value || "") : ""
                font: GlanceStyle.detailBigFont
                color: GlanceStyle.textPrimary
            }

            // The unit gives way when a large text size leaves no room for it.
            Label {
                visible: bigValue.width + GlanceStyle.iconMargin
                         + implicitWidth <= page.contentWidth
                anchors.left: bigValue.right
                anchors.leftMargin: GlanceStyle.iconMargin
                anchors.baseline: bigValue.baseline
                text: page.header ? (page.header.unit || "") : ""
                font: GlanceStyle.detailUnitFont
                color: GlanceStyle.textSecondary
            }
        }

        Label {
            id: headerLabel
            objectName: "detailHeaderLabel"
            visible: page.showLabel
            width: parent.width
            text: page.header ? (page.header.label || "") : ""
            font: GlanceStyle.detailLabelFont
            color: page.accentColor
            wrapMode: Text.WordWrap
            maximumLineCount: page.labelLines
            elide: Text.ElideRight
        }

        Label {
            id: headerSub
            objectName: "detailHeaderSub"
            visible: page.showSub
            width: parent.width
            text: page.header ? (page.header.sub || "") : ""
            font: GlanceStyle.detailRowFont
            color: GlanceStyle.textSecondary
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
    }

    Label {
        id: footer
        objectName: "detailFooter"
        visible: !!page.spec.footer
        x: GlanceStyle.detailSideInset
        y: page.height - GlanceStyle.detailBottomInset - page.bottomReserve - height
        width: page.contentWidth
        text: page.spec.footer || ""
        font: GlanceStyle.detailRowFont
        color: GlanceStyle.textSecondary
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    Loader {
        id: bodyLoader
        objectName: "detailBody"
        x: GlanceStyle.detailSideInset
        y: top.y + top.height + GlanceStyle.detailGap
        width: page.contentWidth
        height: Math.max(
            0, (footer.visible ? footer.y - GlanceStyle.detailGap
                               : page.height - GlanceStyle.detailBottomInset
                                 - page.bottomReserve)
               - y)
        source: page.kindFiles[page.body.kind] || page.kindFiles.text
        onLoaded: {
            item.spec = Qt.binding(function() { return page.body })
            item.accent = Qt.binding(function() { return page.accentColor })
        }
    }
}
