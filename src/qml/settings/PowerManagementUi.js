.pragma library

// Shared helpers for the Power management page. Pure, side-effect free,
// so they can be covered directly with qmltestrunner (see
// tests/tst_powermanagementui.qml) without needing the full settings UI
// or a live powerd D-Bus connection.

// Format a screen-timeout value (milliseconds) the way the Power
// management page's timeout cycler displays it: sub-second values in ms,
// sub-minute values rounded to whole seconds, everything else in minutes.
function timeoutLabel(ms) {
    if (ms < 1000)
        return ms + " ms"
    if (ms < 60000)
        return Math.round(ms / 1000) + " s"
    return Math.round(ms / 60000) + " min"
}

function timeoutLabels(choicesMs) {
    var labels = []
    for (var i = 0; i < choicesMs.length; i++)
        labels.push(timeoutLabel(choicesMs[i]))
    return labels
}
