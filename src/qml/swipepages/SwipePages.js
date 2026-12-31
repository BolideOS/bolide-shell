.pragma library

// The pages beside the watchface. The stored text names the page a swipe to
// the left opens, then the one a swipe to the right opens. When Start workout
// takes a side, the page it replaced stays one swipe further that way.
var key = "/desktop/bolide/swipe-pages"
var defaultText = "events,notifications"
var pages = ["events", "notifications", "workout"]

function parsed(text) {
    var words = String(text === undefined || text === null ? "" : text)
        .split(",")
    var valid = words.length === 2 && words[0] !== words[1]
        && pages.indexOf(words[0]) !== -1 && pages.indexOf(words[1]) !== -1
    if (!valid)
        words = defaultText.split(",")
    return { "left": words[0], "right": words[1] }
}

// `swipe` is "left" or "right". Choosing the page the other swipe opens
// swaps the two.
function chosen(text, swipe, page) {
    var next = parsed(text)
    var other = swipe === "left" ? "right" : "left"
    if (next[other] === page)
        next[other] = next[swipe]
    next[swipe] = page
    return next.left + "," + next.right
}

// Where each page goes in the grid: a swipe to the left opens column 1, a
// swipe to the right column -1.
function columns(text) {
    var set = parsed(text)
    var placed = {}
    placed[set.left] = 1
    placed[set.right] = -1
    if (placed.workout !== undefined) {
        var replaced = placed.events === undefined ? "events" : "notifications"
        placed[replaced] = placed.workout * 2
    }
    return placed
}
