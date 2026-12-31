.pragma library

// The pull-down's tiles, shared by the panel and its Settings page. Six tiles
// fit on a page. Raise `version` when the default order changes on purpose:
// watches that stored an older order then take the new one once. Which tiles
// are switched on is never touched.
var version = 2

var defaultOrder = [
    "soundToggle", "airplaneModeToggle", "settingsButton",
    "bluetoothToggle", "wifiToggle", "hapticsToggle",

    "brightnessToggle", "lockButton", "flashlightButton",
    "powerOffToggle", "rebootToggle", "musicButton"
]

var defaultEnabled = {
    "soundToggle": true,
    "airplaneModeToggle": true,
    "settingsButton": true,
    "bluetoothToggle": true,
    "wifiToggle": true,
    "hapticsToggle": true,
    "brightnessToggle": true,
    "lockButton": true,
    "flashlightButton": false,
    "powerOffToggle": true,
    "rebootToggle": true,
    "musicButton": false
}

// Settings is the only way back to these choices, so it cannot be hidden.
function isFixed(toggleId) {
    return toggleId === "settingsButton"
}

function isEnabled(stored, toggleId) {
    if (isFixed(toggleId))
        return true
    if (stored && stored[toggleId] !== undefined)
        return stored[toggleId] === true
    return defaultEnabled[toggleId] === true
}

function migratedOrder(storedOrder, storedVersion) {
    return (Number(storedVersion) || 0) < version ? defaultOrder.slice()
                                                  : storedOrder
}

// The tiles to show. A loaded track puts the music control third, so sound and
// airplane mode never move.
function visibleToggles(order, stored, hasTrack) {
    var ids = []
    var source = order || []
    for (var i = 0; i < source.length; i++) {
        var id = source[i]
        if (!id || ids.indexOf(id) !== -1 || !isEnabled(stored, id))
            continue
        if (id === "musicButton" && hasTrack)
            continue
        ids.push(id)
    }
    if (ids.indexOf("settingsButton") === -1)
        ids.push("settingsButton")
    if (hasTrack)
        ids.splice(Math.min(2, ids.length), 0, "musicButton")
    return ids
}
