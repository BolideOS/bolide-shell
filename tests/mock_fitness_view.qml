import QtQuick 2.9

Item {
    objectName: "mockFitnessView"
    property string pageId: ""
    property bool returnToHost: false
    property string navState: "l1"
    signal glanceBackRequested()

    function openGlance(key, hosted) {
        if (["readiness", "sleep-overview", "heart-rate-history", "steps-history"].indexOf(key) < 0)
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
