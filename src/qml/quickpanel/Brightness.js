.pragma library

var minimum = 20
var maximum = 100
var stepSize = 10

// Three wakes this close together, on a dim screen, mean the wearer cannot
// read it.
var rescueWakes = 3
var rescueWindowMs = 12000
var rescueBelow = 50

function step(level, direction) {
    var next = Math.round(level / stepSize) * stepSize + direction * stepSize
    if (direction < 0)
        return Math.min(level, Math.max(minimum, next))
    return Math.max(level, Math.min(maximum, Math.max(minimum, next)))
}

function recentWakes(wakes, now) {
    var kept = wakes.filter(function(at) {
        return at <= now && now - at <= rescueWindowMs
    })
    kept.push(now)
    return kept
}

function needsRescue(wakes, level) {
    return wakes.length >= rescueWakes && level < rescueBelow
}
