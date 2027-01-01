/*
 * LcdText.qml: text in LCD segments, with the unlit segments showing faintly
 * behind the lit ones. `size` is the height of a digit. Digits and A to Z take
 * one cell each; `cells` reserves room on the left. The fonts are made by
 * artwork/lcd-font. By default it is made to sit on a wallpaper: it has a dark
 * edge and the unlit segments are a dim shade of the ink. On a lit `panel`
 * they are a faint shade of the dark ink. A word the segments cannot spell is
 * printed in a plain font.
 */

import QtQuick 2.12
import org.bolide.ui 1.0

Item {
    id: lcd

    property string text
    property int cells: 0
    property real size: 24
    property color ink: "#FFFFFF"
    property bool panel: false
    property color ghost: panel ? Qt.rgba(ink.r, ink.g, ink.b, 0.12)
        : Qt.rgba(ink.r * 0.3, ink.g * 0.3, ink.b * 0.3, 0.55)
    property color outline: panel ? "transparent" : "#D8000000"
    property bool slant: false
    // Ambient mode: only the lit segments.
    property bool ambient: false

    readonly property string shown:
        text.length < cells ? new Array(cells - text.length + 1).join(" ") + text : text
    readonly property bool printed:
        /[^0-9A-Z \-:.\/%\u00b0\ue900-\ue90f]/.test(shown)

    // The segments that are there but not lit.
    function unlit(value) {
        return value.replace(/[0-9 \-]/g, "8").replace(/[A-Z]/g, "~")
    }

    implicitWidth: !front.visible ? 0
        : back.visible ? Math.max(front.implicitWidth, back.implicitWidth)
        : front.implicitWidth
    implicitHeight: Math.max(1, Math.round(size))
    width: implicitWidth
    height: implicitHeight

    // Small sizes have wider gaps between the segments.
    FontLoader {
        id: segments
        source: "fonts/segment-lcd" + (lcd.slant ? "-slant" : "")
            + (lcd.size < 40 ? "-small" : "") + ".ttf"
    }

    Text {
        id: back
        anchors.right: parent.right
        visible: !lcd.ambient && !lcd.printed && lcd.ghost.a > 0
        text: lcd.unlit(front.text)
        // Fourteen unlit segments are busier than seven.
        color: /[A-Z]/.test(front.text)
            ? Qt.rgba(lcd.ghost.r, lcd.ghost.g, lcd.ghost.b, lcd.ghost.a * 0.6)
            : lcd.ghost
        font: front.font
        renderType: Text.NativeRendering
    }

    Text {
        id: front
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: lcd.shown
        color: lcd.ink
        style: lcd.ambient || lcd.outline.a === 0 ? Text.Normal : Text.Outline
        styleColor: lcd.outline
        font.family: lcd.printed ? UiScale.fontFamily || "Roboto Condensed"
                                 : segments.name
        font.bold: lcd.printed
        // Capitals of a plain font are about 0.7 of its size.
        font.pixelSize: Math.max(1, Math.round(lcd.size * (lcd.printed ? 1.3 : 1)))
        font.hintingPreference: Font.PreferNoHinting
        renderType: Text.NativeRendering
    }
}
