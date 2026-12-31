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
    // What the body needs at least, and what is left for the header and
    // footer. When the text size leaves too little room, lines go in this
    // order: the header sub line, the footer, the label, the caption, the
    // big value. Dropping a line is better than printing it over its
    // neighbour; the body always stays.
    readonly property real avail:
        height - GlanceStyle.detailTopInset - topReserve
        - GlanceStyle.detailBottomInset - bottomReserve - GlanceStyle.detailGap
    readonly property real bodyWants:
        bodyLoader.item ? bodyLoader.item.implicitHeight : 0
    readonly property real bodyLeast: {
        var least = bodyLoader.item ? Number(bodyLoader.item.minimumHeight)
                                    : NaN
        return isNaN(least) ? bodyWants : Math.min(least, bodyWants)
    }
    // A body that can do with less (a long legend cut down to a few rows)
    // gives way before the caption, the value and the label do.
    // A body that asks to come first (`bodyFirst`) is kept whole before any
    // header line is: the sun dial and its three legend lines.
    readonly property bool bodyFirst:
        !!(bodyLoader.item && bodyLoader.item.bodyFirst === true)
    readonly property real bodyNeed:
        bodyFirst ? Math.min(bodyWants, avail)
        : bodyLeast < bodyWants
        ? Math.max(bodyLeast, Math.min(
              bodyWants, avail - captionNeed - bigNeed
              - (header && header.label ? labelMetrics.height
                                          + GlanceStyle.lineSpacing : 0)))
        : bodyWants
    readonly property real headRoom: avail - bodyNeed
    readonly property real captionNeed:
        spec.caption ? captionLabel.implicitHeight + GlanceStyle.lineSpacing : 0
    readonly property real bigNeed:
        header && header.value ? bigValue.implicitHeight
                                 + GlanceStyle.lineSpacing : 0
    readonly property bool showBig: bigNeed > 0 && bigNeed <= headRoom
    readonly property bool showCaption:
        captionNeed > 0 && (showBig ? bigNeed : 0) + captionNeed <= headRoom
    readonly property real fixedHead:
        (showCaption ? captionNeed : 0) + (showBig ? bigNeed : 0)
    // The label wraps to a second line only when the room is there; a long
    // workout name is shortened with an ellipsis rather than dropped.
    readonly property int labelLines:
        headRoom - fixedHead >= 2 * labelMetrics.height ? 2 : 1
    readonly property bool showLabel:
        !!(header && header.label)
        && fixedHead + headerLabel.implicitHeight <= headRoom
    readonly property real labelUsed:
        fixedHead + (showLabel ? headerLabel.implicitHeight
                                 + GlanceStyle.lineSpacing : 0)
    readonly property bool showFooter:
        !!spec.footer
        && labelUsed + footer.implicitHeight + GlanceStyle.detailGap
           <= headRoom
    readonly property bool showSub:
        !!(header && header.sub)
        && labelUsed + (showFooter ? footer.implicitHeight
                                     + GlanceStyle.detailGap : 0)
           + headerSub.implicitHeight <= headRoom
    readonly property var kindFiles: ({
        "columns": "DetailColumns.qml",
        "rows": "DetailRows.qml",
        "bars": "DetailBars.qml",
        "trend": "DetailTrend.qml",
        "dial": "DetailDial.qml",
        "strip": "DetailStrip.qml",
        "hypnogram": "DetailHypnogram.qml",
        "track": "DetailTrack.qml",
        "button": "DetailButton.qml",
        "text": "DetailText.qml"
    })

    FontMetrics { id: labelMetrics; font: GlanceStyle.detailLabelFont }

    DetailTapArea {
        objectName: "detailAction"
        anchors.fill: parent
        enabled: !!(page.spec && page.spec.action)
        onTapped: page.actionTriggered(String(page.spec.action))
    }

    // The header lines are placed by plain bindings, not by a Column: a
    // Column re-lays out on a deferred polish, and a line that went out of
    // sight while the page was being made could leave it holding the room of
    // a line no longer shown (the Sun page, once, with a gap above its ring).
    Item {
        id: top
        objectName: "detailHeader"
        x: GlanceStyle.detailSideInset
        y: GlanceStyle.detailTopInset + page.topReserve
        width: page.contentWidth

        readonly property real gap: GlanceStyle.lineSpacing
        readonly property real captionH:
            page.showCaption ? captionLabel.implicitHeight : 0
        readonly property real bigY: captionH + (page.showCaption ? gap : 0)
        readonly property real bigH: page.showBig ? bigValue.implicitHeight : 0
        readonly property real labelY: bigY + bigH + (page.showBig ? gap : 0)
        readonly property real labelH:
            page.showLabel ? headerLabel.implicitHeight : 0
        readonly property real subY:
            labelY + labelH + (page.showLabel ? gap : 0)
        readonly property real subH:
            page.showSub ? headerSub.implicitHeight : 0
        height: subY + subH

        Label {
            id: captionLabel
            visible: page.showCaption
            width: parent.width
            text: page.spec.caption || ""
            font: GlanceStyle.detailCaptionFont
            color: page.accentColor
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        Item {
            visible: page.showBig
            y: top.bigY
            width: parent.width
            height: top.bigH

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
            y: top.labelY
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
            y: top.subY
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
        visible: page.showFooter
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
            // Tappable rows and buttons report through the page.
            if (item.actionTriggered)
                item.actionTriggered.connect(page.actionTriggered)
        }
    }
}
