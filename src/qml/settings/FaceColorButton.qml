import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import ".."

// A button of the face colour page, filled with a colour or a gradient.
MouseArea {
    id: root

    property color tint: "#FFFFFF"
    property color tintTo: tint
    property string direction: "s"
    property string text
    // An arrow that points the way the gradient runs; "" shows the text.
    property string arrow
    property bool current

    readonly property var turns: ({
        n: 0, ne: 45, e: 90, se: 135, s: 180, sw: 225, w: 270, nw: 315
    })

    // Readable on any colour.
    readonly property color ink:
        0.299 * (tint.r + tintTo.r) + 0.587 * (tint.g + tintTo.g)
        + 0.114 * (tint.b + tintTo.b) > 0.9 ? "#101010" : "#FFFFFF"

    Rectangle {
        anchors.fill: parent
        anchors.margins: Dims.l(1)
        radius: height * 0.3
        opacity: root.pressed ? 0.6 : 1
        color: layer.enabled ? "#FFFFFF" : root.tint
        layer.enabled: !Qt.colorEqual(root.tint, root.tintTo)
        layer.effect: FaceTint {
            tint: root.tint
            tintTo: root.tintTo
            direction: root.direction
            reach: 1
        }
    }
    Rectangle {
        anchors.fill: parent
        radius: height * 0.3
        color: "transparent"
        visible: root.current
        border.width: Dims.l(1)
        border.color: Theme.textPrimary
    }
    AdaptiveLabel {
        anchors.centerIn: parent
        width: parent.width * 0.84
        visible: root.arrow === "" || root.arrow === "radial"
        text: root.text
        color: root.ink
        font.pixelSize: UiScale.textPx(Dims.l(5))
        font.family: Theme.fontFamily
        font.bold: true
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 12
        horizontalAlignment: Text.AlignHCenter
        // A label shrunk to fit keeps the height it had.
        verticalAlignment: Text.AlignVCenter
    }
    Icon {
        anchors.centerIn: parent
        height: parent.height * 0.8
        width: height
        visible: root.turns[root.arrow] !== undefined
        name: visible ? "ios-arrow-round-up" : ""
        color: root.ink
        rotation: root.turns[root.arrow] || 0
    }
}
