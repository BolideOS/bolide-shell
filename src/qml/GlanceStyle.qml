/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * GlanceStyle.qml: the one place where the glance cards get their sizes,
 * fonts, spacing and colours. GlanceCard.qml, GlanceBar.qml and the glance
 * list read these values and hard-code nothing, so changing a value here
 * restyles every glance. Registered as `GlanceStyle` in the
 * `org.bolide.glances` module (src/main.cpp).
 *
 * Colours are fixed per metric and always fully opaque: foreground text,
 * icons, bars and notches never use alpha. Only backgrounds may be tinted.
 *
 * Data files (GlanceCatalog.js, GlanceData.js) are plain JS and cannot read
 * this singleton, so they carry colour *keys* ("steps", "green", ...) and
 * the layouts resolve them with resolve().
 *
 * BSD License — see project root for full text.
 */

pragma Singleton

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.bolide.shellui 1.0

QtObject {
    id: style

    // ---- Card ----------------------------------------------------------
    // About this many multi-line cards fit the list viewport; the card
    // height is derived from it and floored by what the text needs.
    readonly property int targetVisibleCards: 3
    // Floor for a card on a very short list.
    readonly property real cardMinHeight: Dims.h(17)
    readonly property real cardPadding: Dims.l(1.8)
    readonly property real lineSpacing: Dims.l(1.0)
    readonly property real cornerRadius: Dims.l(1)
    readonly property real separatorHeight: 1

    // ---- Fonts (all scale with the user's text size) --------------------
    readonly property string fontFamily:
        UiScale.fontFamily || "Roboto Condensed"
    // Slightly larger than the Settings body text (textPx(Dims.l(4.5))). The
    // old glance title was about 51 px, which let only two cards fit.
    readonly property real nameSize:
        Math.round(UiScale.textPx(Dims.l(4.6)))
    // First stab: the value lines are 1 px smaller than the name.
    readonly property real valueSize: nameSize - 1
    readonly property real valueRightSize: valueSize
    readonly property font nameFont: Qt.font({
        "family": fontFamily,
        "pixelSize": nameSize,
        "styleName": "Bold"
    })
    readonly property font valueFont: Qt.font({
        "family": fontFamily,
        "pixelSize": valueSize
    })
    readonly property font valueRightFont: Qt.font({
        "family": fontFamily,
        "pixelSize": valueRightSize,
        "styleName": "Bold"
    })

    // ---- Left edge: accent bar + small icon ------------------------------
    // The bar of the card at the middle of the list is the selected one: it is
    // wider, over a tint of the card's accent colour. Text starts after the
    // wider bar so it does not move when the selection changes.
    readonly property real accentBarWidth: Dims.l(1.6)
    readonly property real accentBarWidthSelected: Dims.l(2.8)
    readonly property real accentBarGap: Dims.l(2.0)
    readonly property real iconSize: Math.round(UiScale.textPx(Dims.l(6.0)))
    readonly property real iconMargin: Dims.l(1.5)
    // Space between the two parts of line 3 and between line-2 items.
    readonly property real itemSpacing: Dims.l(2.5)

    // ---- Spark graph (the heart-rate history at the right of a row) -------
    // Two text lines tall, half the card wide; a column is never shorter than
    // sparkBase so the lowest reading still shows.
    readonly property real sparkHeight: Math.round(2 * valueSize)
    readonly property real sparkWidthShare: 0.5
    readonly property real sparkBase: Dims.l(1.2)
    readonly property real sparkGap: 1

    // ---- Bars -------------------------------------------------------------
    readonly property real lineThin: Dims.l(1.0)
    readonly property real lineThick: Dims.l(2.6)
    readonly property real segmentGap: 2
    readonly property real notchWidth: Dims.l(1.1)
    readonly property real notchHeight: Dims.l(4.4)
    readonly property real barRadius: Dims.l(0.5)

    // ---- Detail screens (qml/details/) -------------------------------------
    // Every size of the multi-page detail framework. Text never goes below
    // the glance value size, so a detail is as readable as its card.
    readonly property real detailSideInset: Dims.w(8)
    // Round panels clip the top and the bottom of a page.
    readonly property real detailTopInset: Dims.h(12)
    readonly property real detailBottomInset: Dims.h(10)
    readonly property real detailGap: Dims.l(2.2)
    readonly property real detailCaptionSize:
        Math.round(UiScale.textPx(Dims.l(4.4)))
    // The one number a page leads with. It follows the text size only up to
    // 1.4x: beyond that it would push the page's content off the screen.
    readonly property real detailBigSize:
        Math.round(Math.min(UiScale.textPx(Dims.l(15)), Dims.l(15) * 1.4))
    readonly property real detailUnitSize: nameSize
    readonly property real detailLabelSize:
        Math.round(UiScale.textPx(Dims.l(5.4)))
    readonly property real detailRowSize: valueSize
    readonly property real detailSmallSize: valueSize
    // The height one line of row text really takes. A pixel size is only the
    // em box: the line is taller, and a block sized by the pixel size makes
    // the text above and below it collide.
    readonly property real detailLine: Math.ceil(rowMetrics.height)
    readonly property FontMetrics rowMetrics: FontMetrics {
        font: Qt.font({ "family": style.fontFamily,
                        "pixelSize": style.detailRowSize })
    }
    readonly property font detailCaptionFont: Qt.font({
        "family": fontFamily,
        "pixelSize": detailCaptionSize,
        "styleName": "Bold"
    })
    readonly property font detailBigFont: Qt.font({
        "family": fontFamily,
        "pixelSize": detailBigSize,
        "styleName": "Bold"
    })
    readonly property font detailUnitFont: Qt.font({
        "family": fontFamily,
        "pixelSize": detailUnitSize
    })
    readonly property font detailLabelFont: Qt.font({
        "family": fontFamily,
        "pixelSize": detailLabelSize,
        "styleName": "Bold"
    })
    readonly property font detailRowFont: Qt.font({
        "family": fontFamily,
        "pixelSize": detailRowSize
    })
    readonly property font detailRowBoldFont: Qt.font({
        "family": fontFamily,
        "pixelSize": detailRowSize,
        "styleName": "Bold"
    })
    // Page dots and the day/page arrows. The arrow hit box is at least twice
    // the drawn glyph, because the watch sleeps before small targets are hit.
    readonly property real dotSize: Dims.l(2.2)
    readonly property real dotGap: Dims.l(1.6)
    readonly property real dotActiveScale: 1.6
    readonly property real arrowSize: Dims.l(6)
    readonly property real arrowHit: Dims.l(22)
    readonly property real arrowHeight: arrowHit * 0.7
    // The arrows sit in the page's top and bottom insets, where nothing else
    // is drawn; only what pokes out past an inset is kept free of content.
    readonly property real arrowTopReserve: Math.max(0, arrowHeight - detailTopInset)
    readonly property real arrowBottomReserve:
        Math.max(0, arrowHeight - detailBottomInset)
    // More pages than this and the dots would not fit; they are left out.
    readonly property int maxDots: 12
    // How far a horizontal detail is dragged past its first page to go back.
    readonly property real backOvershoot: Dims.w(12)
    readonly property real detailIconSize: Dims.l(8)
    readonly property real detailRowMax: Dims.h(22)
    // The one large button of a detail page (Start workout).
    readonly property real buttonHeight: Dims.h(34)
    // The height a row's gauge takes: the bar plus the gap above it.
    readonly property real barBlock:
        Math.max(notchHeight, lineThick) + lineSpacing
    // Charts.
    readonly property real chartBarMin: 2
    readonly property real chartBarGap: Dims.l(0.8)
    readonly property real chartHeight: Dims.h(30)
    // The least a plot is drawn: a page gives up optional header lines
    // before it draws a chart smaller than this.
    readonly property real chartMinHeight: Dims.h(10)
    readonly property real trendDot: Dims.l(2)
    readonly property real trendLine: Dims.l(0.8)
    // One row of a sleep-phase chart: the least it is drawn, and the most.
    readonly property real hypnogramRowMin: Dims.h(5)
    readonly property real hypnogramRowMax: Dims.h(9)
    // The smallest the sun dial is drawn; its legend lines give way first.
    readonly property real dialMinDiameter: Dims.h(30)
    // The ring a dial page asks for before the caption and the footer are
    // given room: they are dropped for it, not the other way round.
    readonly property real dialPreferredDiameter: Dims.h(38)
    readonly property real ringThickness: Dims.l(5)
    readonly property real ringTick: Dims.l(1.1)

    // ---- Colours ----------------------------------------------------------
    readonly property color textPrimary: "#FFFFFF"
    readonly property color textSecondary: "#D2D2D2"
    readonly property color textNoData: "#A8A8A8"
    // Text on an accent-filled button.
    readonly property color textOnAccent: "#000000"
    readonly property color track: "#5A5A5A"
    readonly property color noData: "#6E6E6E"
    readonly property color notch: "#FFFFFF"
    readonly property color pressed: "#262626"
    readonly property color separator: "#2E2E2E"
    // The selected card: the opacity of its accent-colour tint (a background,
    // so it may be translucent) at the bar's side.
    readonly property real selectedTintOpacity: 0.32
    // The small icons are thin outlines, so they are lighter than the accent.
    readonly property real iconLightness: 1.5

    // The scale palette.
    readonly property var palette: ({
        "red": "#F44336",
        "orange": "#FF9800",
        "yellow": "#FFEB3B",
        "green": "#4CAF50",
        "blue": "#2196F3",
        "purple": "#9C27B0",
        "grey": "#6E6E6E",
        // Sun dial: daylight, then the three twilights, then night.
        "daylight": "#FFD54F",
        "civil": "#FF8A65",
        "nautical": "#5C6BC0",
        "astronomical": "#3949AB",
        "night": "#303F9F"
    })

    // One fixed colour per metric: its accent bar, icon and progress fill.
    readonly property var accents: ({
        "steps": "#8BC34A",
        "calories": "#FF9800",
        "heart-rate": "#F44336",
        "workouts": "#4CAF50",
        "readiness": "#2196F3",
        "training-status": "#00BCD4",
        "sleep": "#9C27B0",
        "hrv": "#9C27B0",
        "stress": "#E91E63",
        "respiration": "#00BCD4",
        "wellness": "#26C6DA",
        "sensors-lab": "#FF9800",
        "distance": "#03A9F4",
        "endurance": "#4CAF50",
        "recovery": "#3F51B5",
        "calendar": "#2196F3",
        "notifications": "#FFC107",
        "weather": "#03A9F4",
        "sun": "#FFB300",
        "vo2max": "#26A69A",
        "training-effect": "#FF7043",
        "alarm": "#7E57C2",
        "music": "#EC407A",
        "app": "#9E9E9E",
        "edit": "#9E9E9E"
    })

    // Sleep stage segments.
    readonly property var stageColors: ({
        "deep": "#3F51B5",
        "light": "#7986CB",
        "rem": "#9C27B0",
        "awake": "#F44336"
    })

    // A colour key from the data files: a palette name, a metric accent, a
    // sleep stage ("stage:deep"), or a literal "#RRGGBB" published by an app.
    function resolve(key) {
        if (key === undefined || key === null || key === "")
            return noData
        var text = String(key)
        if (text.charAt(0) === "#")
            return text
        if (text.indexOf("stage:") === 0)
            return stageColors[text.substring(6)] || noData
        return palette[text] || accents[text] || noData
    }

    // The colour of a card's small icons: its accent, lighter.
    function iconColor(accent) {
        return Qt.lighter(accent, iconLightness)
    }

    // A translucent copy of an accent colour for the selected card's
    // background; alpha 0 keeps the colour, so the fade has no grey fringe.
    function selectedTint(accent, alpha) {
        return Qt.rgba(accent.r, accent.g, accent.b,
                       alpha ? selectedTintOpacity : 0)
    }
}
