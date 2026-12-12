.pragma library
var panelsGrid
var appLauncher
var desktop
var launchTimestamp = 0
var launchAppName = ""
var requestInteractionBoost = null

function launchApplication(app) {
    if (!app)
        return false

    launchTimestamp = Date.now()
    launchAppName = app.title || app.filePath || ""
    if (requestInteractionBoost)
        requestInteractionBoost()
    var result = app.launchApplication()
    if (result === false)
        launchTimestamp = 0
    return result !== false
}

// Cached app windows by title (hidden but alive)
var cachedWindows = {}
var cachedTimestamps = {}
var raiseAppFunc = null

// bolide-shell: inline settings panel function (set by compositor.qml)
var showSettings = null
var showSettingsPage = null
var showWorkouts = null
var showFitnessGlance = null
