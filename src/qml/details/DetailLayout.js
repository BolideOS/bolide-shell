/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailLayout.js: which of a chart's texts can be written. A day letter, a
 * value above a bar or a time under a trend point is left out when it would
 * touch the one written before it, so a large text size thins the labels
 * out instead of printing them over each other.
 *
 * BSD License — see project root for full text.
 */

.pragma library

// texts[i] is centred on centres[i]. Returns one boolean per text: true when
// it is written. An empty text is never written and never blocks the next.
// `metrics` is any object with advanceWidth(text), such as a FontMetrics.
function fitting(texts, centres, metrics, gap) {
    var out = []
    var end = -Infinity
    for (var i = 0; i < texts.length; i++) {
        var text = texts[i]
        if (!text) {
            out.push(false)
            continue
        }
        var width = metrics.advanceWidth(String(text))
        var start = centres[i] - width / 2
        var ok = start >= end + gap
        out.push(ok)
        if (ok)
            end = start + width
    }
    return out
}
