import QtQuick 2.9
import Nemo.Configuration 1.0

// The colours the user picked for the white parts of the watchfaces.
Item {
    id: root

    readonly property color first: firstColor.value
    // The colour the gradient runs to; the first one when there is no gradient.
    readonly property color last: gradient ? secondColor.value : first
    readonly property bool gradient:
        /^#[0-9a-f]{6}$/i.test(secondColor.value)
        && !Qt.colorEqual(secondColor.value, first)
    // Where the gradient runs: a compass point, or "radial" for outwards.
    readonly property string direction: gradientDirection.value
    // White is what the faces draw anyway.
    readonly property bool plain: !gradient && Qt.colorEqual(first, "#FFFFFF")

    function setFirst(color) {
        // A gradient to the same colour is no gradient.
        if (gradient && Qt.colorEqual(color, last))
            secondColor.value = ""
        firstColor.value = color
    }
    // "" takes the second colour away.
    function setSecond(color) {
        secondColor.value =
            color && !Qt.colorEqual(color, first) ? color : ""
    }
    function setDirection(direction) { gradientDirection.value = direction }

    ConfigurationValue {
        id: firstColor
        key: "/desktop/bolide/watchface/foreground-color"
        defaultValue: "#FFFFFF"
    }
    ConfigurationValue {
        id: secondColor
        key: "/desktop/bolide/watchface/foreground-gradient-color"
        defaultValue: ""
    }
    ConfigurationValue {
        id: gradientDirection
        key: "/desktop/bolide/watchface/foreground-gradient-direction"
        defaultValue: "s"
    }
}
