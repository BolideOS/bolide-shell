import QtQuick 2.9
import "../src/qml/settings"
import org.bolide.ui 1.0
import "qrc:/qml/Wallpaper.js" as Wallpaper

Rectangle {
    id: harness
    width: 320
    height: 360
    color: "black"
    objectName: "adaptiveHarness"
    property bool switchState: false
    property int sliderValue: 25

    function applyScale(textValue, controlValue, familyValue) {
        UiScale.textSize = textValue
        UiScale.controlSize = controlValue
        UiScale.fontFamily = familyValue
    }

    function textSize() { return UiScale.textSize }
    function controlSize() { return UiScale.controlSize }
    function fontFamily() { return UiScale.fontFamily }
    function currentSwitchState() { return harness.switchState }
    function setSliderValue(value) { harness.sliderValue = value }
    function normalizedWallpaper(value) {
        return Wallpaper.canonicalSource(value, Wallpaper.shellRoot)
    }
    function solidWallpaper(value) { return Wallpaper.solidSource(value) }
    function bundledWallpaper(value) {
        return Wallpaper.isBundledImage(value, Wallpaper.shellRoot)
    }
    function wallpaperPreview(value) {
        return Wallpaper.previewSource(value, Wallpaper.shellRoot, 180)
    }

    DisplayPage {
        id: displayPage
        objectName: "displayPage"
        anchors.fill: parent
    }

    CompactListItem {
        id: compactItem
        objectName: "compactItem"
        width: parent.width - 20
        x: 10
        y: 10
        visible: false
        title: "Battery Profile Manager — long localized label"
        iconName: "ios-battery-full"
        highlight: true
    }

    AdaptiveLabeledSwitch {
        id: switchProbe
        objectName: "switchProbe"
        visible: false
        width: parent.width - 20
        x: 10
        y: 10
        checked: harness.switchState
        text: "Persisted switch"
        onToggled: harness.switchState = nextChecked
    }

    ThemedSlider {
        id: sliderProbe
        objectName: "sliderProbe"
        visible: false
        width: parent.width - 20
        x: 10
        y: 100
        value: harness.sliderValue
        onValueEdited: harness.sliderValue = value
    }
}
