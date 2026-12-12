import QtQuick 2.9
import org.asteroid.controls 1.0 as AsteroidControls
import org.asteroid.utils 1.0
import org.bolide.shellui 1.0

AsteroidControls.Label {
    id: root

    // Text wraps at its full size. Only when one word is wider than the
    // label does it shrink (never below half size) instead of being cut off.
    // Qt's HorizontalFit also stops wrapping, so it must stay off otherwise.
    readonly property string longestWord: {
        var words = String(root.text).split(/\s+/)
        var best = ""
        for (var i = 0; i < words.length; ++i) {
            if (words[i].length > best.length)
                best = words[i]
        }
        return best
    }

    font.pixelSize: UiScale.textPx(Dims.l(4.5))
    font.family: UiScale.fontFamily || "Roboto Condensed"
    fontSizeMode: root.width > 0 && wordMetrics.advanceWidth > root.width
        ? Text.HorizontalFit : Text.FixedSize
    // Floor at the size where the longest word just fits, so the rest of the
    // text keeps wrapping at that size rather than collapsing onto one line.
    minimumPixelSize: {
        var word = wordMetrics.advanceWidth
        if (word <= 0 || root.width <= 0 || word <= root.width)
            return font.pixelSize
        return Math.min(font.pixelSize, Math.max(12, Math.floor(
            font.pixelSize * Math.max(0.5, root.width / word))))
    }

    TextMetrics {
        id: wordMetrics
        font: root.font
        text: root.longestWord
    }
}
