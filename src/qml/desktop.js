.pragma library
var panelsGrid
var appLauncher
var desktop
var launchTimestamp = 0
var launchAppName = ""
var launchAppFile = ""
var requestInteractionBoost = null

function launchApplication(app) {
    if (!app)
        return false

    launchTimestamp = Date.now()
    launchAppName = app.title || app.filePath || ""
    launchAppFile = app.filePath || ""
    if (requestInteractionBoost)
        requestInteractionBoost()
    var result = app.launchApplication()
    if (result === false)
        launchTimestamp = 0
    return result !== false
}

// Finger-down anywhere on the panels: bring the cores up now, so they are
// online (hotplug takes ~70 ms) by the time the tap that launches an app lands.
var lastTouchBoostMs = 0
function touchBoost() {
    var now = Date.now()
    if (!requestInteractionBoost || now - lastTouchBoostMs < 2000)
        return
    lastTouchBoostMs = now
    requestInteractionBoost(4000)
}

// Cached app windows by title (hidden but alive)
var cachedWindows = {}
var cachedTimestamps = {}
var raiseAppFunc = null

// bolide-shell: inline settings panel function (set by compositor.qml)
var showSettings = null
var showSettingsPage = null
var showWatchfacePage = null
var showWorkouts = null
var showFitnessGlance = null

// Set by MainScreen.qml
var showBrightness = null
var coverScreen = null
var showNotifications = null
var panelPosition = null
var openPanel = null
var launchApp = null
