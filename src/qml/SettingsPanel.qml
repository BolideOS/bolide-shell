/*
 * SettingsPanel.qml — In-process settings panel for bolide-shell.
 * Loads settings/main.qml directly in the compositor process,
 * eliminating the separate process startup + QML compilation overhead.
 */
import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0

Item {
    id: settingsPanel
    anchors.fill: parent
    visible: false
    z: 10  // Above app layer, below gesture area

    property bool active: false

    // Preload settings QML asynchronously at boot so first tap is instant
    Timer {
        interval: 3000  // 3s after compositor is up
        running: true
        repeat: false
        onTriggered: {
            settingsLoader.asynchronous = true
            settingsLoader.source = "qrc:/qml/settings/main.qml"
        }
    }

    function show() {
        if (!settingsLoader.item) {
            // Not yet preloaded — load synchronously now
            settingsLoader.asynchronous = false
            settingsLoader.source = "qrc:/qml/settings/main.qml"
        } else {
            // Reset to root menu so we don't resume on a sub-page
            if (settingsLoader.item.backToMainMenu)
                settingsLoader.item.backToMainMenu()
        }
        visible = true
        active = true
        showAnim.start()
    }

    function hide() {
        hideAnim.start()
    }

    // Returns true if settings has sub-pages that can be popped
    function canGoBack() {
        return settingsLoader.item && settingsLoader.item.canGoBack
               ? settingsLoader.item.canGoBack() : false
    }

    // Pop one layer in settings navigation; returns true if popped
    function goBack() {
        if (settingsLoader.item && settingsLoader.item.goBack)
            return settingsLoader.item.goBack()
        return false
    }

    // Slide in from right (same as app windows)
    NumberAnimation {
        id: showAnim
        target: settingsPanel
        property: "x"
        from: settingsPanel.width
        to: 0
        duration: 200
        easing.type: Easing.OutQuint
        onStarted: settingsPanel.visible = true
    }

    NumberAnimation {
        id: hideAnim
        target: settingsPanel
        property: "x"
        from: 0
        to: settingsPanel.width
        duration: 200
        easing.type: Easing.OutQuint
        onStopped: {
            settingsPanel.visible = false
            settingsPanel.active = false
        }
    }

    // Background
    Rectangle {
        anchors.fill: parent
        color: "black"
    }

    Loader {
        id: settingsLoader
        anchors.fill: parent
        asynchronous: false  // Load synchronously for instant display

        onStatusChanged: {
            if (status === Loader.Error) {
                console.warn("[SHELL] Failed to load settings QML: " + settingsLoader.sourceComponent)
            }
        }
    }

    // Swipe down to close (same gesture as closing apps)
    MouseArea {
        id: closeGesture
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Dims.h(15)  // Top 15% is swipe zone
        z: 100

        property real startY: 0
        property bool swiping: false

        onPressed: {
            startY = mouse.y
            swiping = true
        }
        onPositionChanged: {
            if (swiping) {
                var dy = mouse.y - startY
                if (dy > Dims.h(20)) {
                    swiping = false
                    settingsPanel.hide()
                }
            }
        }
        onReleased: swiping = false
    }
}
