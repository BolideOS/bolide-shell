import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0

// The whole screen as a field of colours: hues run around a small white spot in
// the middle. Hold, slide and let go to pick one.
Item {
    id: root
    objectName: "colorPicker"

    // The colour the ring starts on.
    property color color: "#FFFFFF"
    // Sliding right must not leave the page.
    readonly property bool handlesBack: true

    signal picked(string color)

    // Distances from the middle, 1 being the edge: white up to the first, full
    // colour from the second on, clear of the system's edge gestures.
    readonly property real whiteUntil: 0.08
    readonly property real fullFrom: 0.8

    // The shader's smoothstep() and its inverse, for values from 0 to 1.
    function smooth(value) {
        const inside = Math.min(1, Math.max(0, value))
        return inside * inside * (3 - 2 * inside)
    }
    function unsmooth(value) {
        return 0.5 - Math.sin(Math.asin(1 - 2 * value) / 3)
    }

    // What the field shader draws at a point.
    function colorAt(x, y) {
        const dx = x / width * 2 - 1
        const dy = y / height * 2 - 1
        const way = Math.min(1, Math.max(0,
            (Math.sqrt(dx * dx + dy * dy) - whiteUntil) / (fullFrom - whiteUntil)))
        // Rises fast at first, so that the white stays small.
        const strength = way * (2 - way)
        const hue = 0.55 - Math.atan2(dy, dx) / (2 * Math.PI)
        const channel = function(offset) {
            const wave = smooth(Math.abs((hue * 6 + offset) % 6 - 3) - 1)
            return 1 + (wave - 1) * strength
        }
        return Qt.rgba(channel(0), channel(4), channel(2), 1)
    }

    // Where the field shows a colour, or its closest relative.
    function placeOf(color) {
        const high = Math.max(color.r, color.g, color.b)
        const low = Math.min(color.r, color.g, color.b)
        if (high - low < 0.02)
            return Qt.point(width / 2, height / 2)
        const wave = function(channel) {
            return unsmooth((channel - low) / (high - low))
        }
        const hue = Qt.rgba(wave(color.r), wave(color.g), wave(color.b), 1).hsvHue
        const angle = (0.55 - hue) * 2 * Math.PI
        const distance = whiteUntil
            + (1 - Math.sqrt(low / high)) * (fullFrom - whiteUntil)
        return Qt.point((1 + distance * Math.cos(angle)) * width / 2,
                        (1 + distance * Math.sin(angle)) * height / 2)
    }

    ShaderEffect {
        objectName: "colorField"
        anchors.fill: parent
        // Drawn once; only the ring and the band move.
        layer.enabled: true

        readonly property real whiteUntil: root.whiteUntil
        readonly property real fullFrom: root.fullFrom

        fragmentShader: "
            #ifdef GL_ES
                precision highp float;
            #endif
            varying highp vec2 qt_TexCoord0;
            uniform float whiteUntil;
            uniform float fullFrom;
            uniform lowp float qt_Opacity;

            void main(void) {
                vec2 place = qt_TexCoord0 * 2.0 - 1.0;
                float way = clamp((length(place) - whiteUntil)
                                  / (fullFrom - whiteUntil), 0.0, 1.0);
                float strength = way * (2.0 - way);
                float hue = 0.55 - atan(place.y, place.x) / 6.2831853;
                vec3 wave = smoothstep(
                    1.0, 2.0,
                    abs(mod(hue * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0));
                gl_FragColor = vec4(1.0 + (wave - 1.0) * strength, 1.0)
                               * qt_Opacity;
            }"
    }

    MouseArea {
        id: touch
        anchors.fill: parent
        preventStealing: true

        property point finger
        property color under: root.color
        property bool inLowerHalf

        function follow(mouse) {
            finger = Qt.point(Math.min(width, Math.max(0, mouse.x)),
                              Math.min(height, Math.max(0, mouse.y)))
            under = root.colorAt(finger.x, finger.y)
            // Some slack, so the band does not flicker around the middle.
            if (finger.y > height * 0.55)
                inLowerHalf = true
            else if (finger.y < height * 0.45)
                inLowerHalf = false
        }

        onPressed: follow(mouse)
        onPositionChanged: follow(mouse)
        onReleased: {
            follow(mouse)
            root.picked(String(under))
        }
    }

    // The colour under the finger, where the finger does not cover it.
    Rectangle {
        objectName: "colorBand"
        width: parent.width
        height: parent.height * 0.3
        y: touch.inLowerHalf ? 0 : parent.height - height
        visible: touch.pressed
        color: touch.under

        Rectangle {
            width: parent.width
            height: Dims.l(1)
            y: touch.inLowerHalf ? parent.height : -height
            color: "#101010"
        }
    }

    Rectangle {
        id: ring
        objectName: "colorRing"

        readonly property point place:
            touch.pressed ? touch.finger : root.placeOf(root.color)

        width: Dims.l(16)
        height: width
        radius: width / 2
        x: place.x - width / 2
        y: place.y - height / 2
        color: "#101010"

        Rectangle {
            anchors.fill: parent
            anchors.margins: Dims.l(0.6)
            radius: width / 2
            color: touch.pressed ? touch.under : root.color
            border.width: Dims.l(1.6)
            border.color: "#FFFFFF"
        }
    }
}
