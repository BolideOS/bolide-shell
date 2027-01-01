/*
 * Colossus: the hour over the minute in digits that fill the screen, with the
 * wallpaper showing through around and inside them. Nothing else.
 */

import QtQuick 2.12
import org.asteroid.utils 1.0
import "qrc:/qml/faces" as Faces

Item {
    id: face

    property bool round: DeviceSpecs.hasRoundScreen
    readonly property real unit: Math.min(width, height)
    readonly property bool ambient: info.ambient
    readonly property bool oneDigit: info.hourText.length === 1
    // Ambient keeps further from the edges: the picture shifts now and then.
    readonly property real margin: unit * (round ? (ambient ? 0.03 : 0.01)
                                                 : (ambient ? 0.04 : 0.025))
    readonly property real gap: Math.round(unit * 0.03)
    readonly property real cellHeight: Math.floor(round ? heightInCircle()
        : (height - 2 * margin - gap) / 2)
    readonly property real cellWidth: round ? cellHeight * 0.88
        : (width - 2 * margin - gap) / 2

    // The height of digits 0.88 as wide, whose outer corners (radius 0.42 of
    // the height) touch the circle.
    function heightInCircle() {
        var radius = unit / 2 - margin
        var a = 0.88 - 0.42, b = 1 - 0.42, half = gap / 2
        var square = a * a + b * b - 0.42 * 0.42
        var linear = 2 * half * (a + b) + 2 * 0.42 * radius
        var fixed = 2 * half * half - radius * radius
        return (-linear + Math.sqrt(linear * linear - 4 * square * fixed))
            / (2 * square)
    }

    // The code of a digit in the font; cut 0 is solid, 1 hollow, 2 its rim.
    function glyph(value, corner, wide, cut) {
        var base = round ? 0xE100 + corner * 0x30 + cut * 0x10
            : wide ? 0xE020 + cut * 0x10 : cut ? 0xE000 + (cut - 1) * 0x10 : 0x30
        return String.fromCharCode(base + value)
    }

    Faces.FaceModel {
        id: info
    }

    // Made by artwork/colossus-digits.
    FontLoader {
        id: digits
        source: "../watchfaces-img/colossus-digits.ttf"
    }

    Repeater {
        model: 4

        // Hour above, minute below; a one-digit hour takes the whole row.
        Item {
            id: cell
            objectName: "colossusDigit" + index
            readonly property bool upper: index < 2
            readonly property bool wide: face.oneDigit && index === 1
            readonly property string value: index > 1
                ? info.minuteText.charAt(index - 2)
                : face.oneDigit ? info.hourText : info.hourText.charAt(index)
            readonly property int corner: wide ? 4 : index
            visible: !(face.oneDigit && index === 0)
            x: face.width / 2 - face.gap / 2 - face.cellWidth
               + (index % 2 && !wide ? face.cellWidth + face.gap : 0)
            y: face.height / 2 + (upper ? -face.gap / 2 - face.cellHeight
                                        : face.gap / 2)
            width: wide ? 2 * face.cellWidth + face.gap : face.cellWidth
            height: face.cellHeight

            // A dark rim keeps the edge on a bright wallpaper; ambient shows
            // only a hollow digit.
            Repeater {
                model: face.ambient ? [1] : [2, 0]

                Text {
                    text: face.glyph(+cell.value, cell.corner, cell.wide,
                                     modelData)
                    color: modelData === 2 ? "#66000000"
                        : cell.upper ? (face.ambient ? "#918D99" : "#E9E4F3")
                                     : (face.ambient ? "#6E6976" : "#B3A9B9")
                    font.family: digits.name
                    font.pixelSize: Math.max(1, face.cellHeight)
                    font.hintingPreference: Font.PreferNoHinting
                    renderType: Text.NativeRendering
                    transform: Scale {
                        xScale: implicitWidth > 0 ? cell.width / implicitWidth : 1
                    }
                }
            }
        }
    }
}
