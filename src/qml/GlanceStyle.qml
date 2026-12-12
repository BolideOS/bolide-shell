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
    // Floor for single-line rows (name-only apps and the Edit row).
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
    readonly property real accentBarWidth: Dims.l(0.9)
    readonly property real accentBarGap: Dims.l(2.2)
    readonly property real iconSize: Math.round(UiScale.textPx(Dims.l(4.6)))
    readonly property real iconMargin: Dims.l(1.5)
    // Space between the two parts of line 3 and between line-2 items.
    readonly property real itemSpacing: Dims.l(2.5)

    // ---- Bars -------------------------------------------------------------
    readonly property real lineThin: Dims.l(1.0)
    readonly property real lineThick: Dims.l(2.6)
    readonly property real segmentGap: 2
    readonly property real notchWidth: Dims.l(1.1)
    readonly property real notchHeight: Dims.l(4.4)
    readonly property real barRadius: Dims.l(0.5)

    // ---- Colours ----------------------------------------------------------
    readonly property color textPrimary: "#FFFFFF"
    readonly property color textSecondary: "#D2D2D2"
    readonly property color textNoData: "#A8A8A8"
    readonly property color track: "#5A5A5A"
    readonly property color noData: "#6E6E6E"
    readonly property color notch: "#FFFFFF"
    readonly property color pressed: "#262626"
    readonly property color separator: "#2E2E2E"

    // The scale palette.
    readonly property var palette: ({
        "red": "#F44336",
        "orange": "#FF9800",
        "yellow": "#FFEB3B",
        "green": "#4CAF50",
        "blue": "#2196F3",
        "purple": "#9C27B0",
        "grey": "#6E6E6E"
    })

    // One fixed colour per metric: its accent bar, icon and progress fill.
    readonly property var accents: ({
        "steps": "#8BC34A",
        "calories": "#FF9800",
        "floors": "#2196F3",
        "heart-rate": "#F44336",
        "workouts": "#4CAF50",
        "readiness": "#2196F3",
        "training-status": "#00BCD4",
        "sleep": "#9C27B0",
        "hrv": "#9C27B0",
        "stress": "#E91E63",
        "pulse-ox": "#2196F3",
        "respiration": "#00BCD4",
        "temperature": "#FF9800",
        "sensors-lab": "#FF9800",
        "distance": "#03A9F4",
        "endurance": "#4CAF50",
        "altitude": "#607D8B",
        "body-battery": "#8BC34A",
        "recovery": "#3F51B5",
        "health": "#4CAF50",
        "calendar": "#2196F3",
        "notifications": "#FFC107",
        "weather": "#03A9F4",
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
}
