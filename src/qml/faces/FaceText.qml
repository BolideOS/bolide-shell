/*
 * FaceText.qml: one line of text on a watchface. It follows the user's font
 * and text size and shrinks to fit the box it is given. The watch has Barlow
 * in medium and bold. The faces are transparent, so it carries a dark edge
 * that keeps it readable on any wallpaper; ambient mode is black and has none.
 */

import QtQuick 2.12
import org.bolide.ui 1.0

Text {
    // Size at the default text setting.
    property real px: 12

    font.family: UiScale.fontFamily || "Barlow"
    font.weight: Font.Medium
    font.pixelSize: Math.max(1, Math.round(UiScale.textPx(px)))
    fontSizeMode: Text.Fit
    minimumPixelSize: Math.max(1, Math.min(8, font.pixelSize))
    maximumLineCount: 1
    style: typeof displayAmbient !== "undefined" && displayAmbient
        ? Text.Normal : Text.Outline
    styleColor: "#B0000000"
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
}
