/*
 * ShellUiScale.qml — readable-size scaling for the shell's own surfaces
 * (Settings, Glances, Today, notifications).
 *
 * Registered as `UiScale` in the `org.bolide.shellui` module so those files
 * only change their import line. It wraps the shared org.bolide.ui UiScale:
 * the user's text/control size tiers and font family still apply, on top of
 * a fixed base multiplier that makes the small-screen UI comfortably legible.
 * Watchfaces and the launcher keep using the shared singleton; Fitness has
 * its own wrapper (org.bolide.fitnessui) with the same tiers.
 */

pragma Singleton

import QtQuick 2.12
import org.bolide.ui 1.0 as Base

QtObject {
    id: root

    // Total text multiplier per user size tier. The tiers are gentler than the
    // shared singleton's (x1.25 / x1.5) because they stack on a 2x base.
    readonly property real textScale: {
        var tier = Base.UiScale.textSize
        return tier === "extra-large" ? 2.5 : (tier === "large" ? 2.25 : 2.0)
    }
    // Touch targets grow more gently than text so rows stay compact.
    readonly property real controlScale: 1.5

    readonly property string textSize: Base.UiScale.textSize
    readonly property string controlSize: Base.UiScale.controlSize
    readonly property string fontFamily: Base.UiScale.fontFamily

    function textPx(basePx) {
        var base = Number(basePx)
        return isFinite(base) && base > 0 ? base * textScale : 0
    }

    function controlPx(basePx) {
        return Base.UiScale.controlPx(Number(basePx) * controlScale)
    }

    function setTextSize(value) {
        Base.UiScale.textSize = value
    }

    function setControlSize(value) {
        Base.UiScale.controlSize = value
    }

    function setFontFamily(value) {
        Base.UiScale.fontFamily = value
    }
}
