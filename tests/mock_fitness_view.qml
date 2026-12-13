import QtQuick 2.9

Item {
    objectName: "mockFitnessView"
    readonly property var knownPages:
        ["readiness", "sleep-overview", "heart-rate-history", "steps-history"]
    // Mirrors the real FitnessView: a host that knows the target at creation
    // passes it as initial properties and the view starts on that page.
    property string initialPageId: ""
    property bool initialReturnToHost: false
    readonly property bool startsOnTarget:
        knownPages.indexOf(initialPageId) >= 0
    property string pageId: startsOnTarget ? initialPageId : ""
    property bool returnToHost: startsOnTarget ? initialReturnToHost : false
    property string navState: startsOnTarget ? "l2" : "l1"
    // Every navState the view has shown, starting with the one it was created
    // in, and how often the host had to route it afterwards.
    property var navStates: []
    property int openGlanceCalls: 0
    signal glanceBackRequested()

    Component.onCompleted: navStates = [navState]
    onNavStateChanged: navStates = navStates.concat([navState])

    function openGlance(key, hosted) {
        openGlanceCalls++
        if (knownPages.indexOf(key) < 0)
            return false
        pageId = key
        returnToHost = hosted
        navState = "l2"
        return true
    }

    function backToL1() {
        navState = "l1"
        pageId = ""
        returnToHost = false
    }
}
