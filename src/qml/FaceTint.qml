import QtQuick 2.9

// Draws a watchface in the chosen colours: white and grey take the tint, black
// stays black and colours the face picked itself stay as they are.
ShaderEffect {
    property variant source
    property color tint: "#FFFFFF"
    property color tintTo: tint
    property string direction: "s"
    // The part of the item the gradient runs over. Faces keep the time in the
    // middle, where a gradient over the whole screen would hardly show.
    property real reach: 0.55

    readonly property bool radial: direction === "radial"
    readonly property real across: /e/.test(direction) ? 1 : /w/.test(direction) ? -1 : 0
    readonly property real down: /s/.test(direction) ? 1 : /n/.test(direction) ? -1 : 0
    // Dividing by the span makes a diagonal end in the corners.
    readonly property var axis: radial
        ? Qt.vector2d(0, 0)
        : Qt.vector2d(across, down).times(
            1 / Math.max(1, Math.abs(across) + Math.abs(down)))
    readonly property real spread: radial ? 1 : 0

    fragmentShader: "
        #ifdef GL_ES
            precision mediump float;
        #endif
        varying highp vec2 qt_TexCoord0;
        uniform sampler2D source;
        uniform lowp vec4 tint;
        uniform lowp vec4 tintTo;
        uniform vec2 axis;
        uniform float spread;
        uniform float reach;
        uniform lowp float qt_Opacity;

        void main(void) {
            vec4 pixel = texture2D(source, qt_TexCoord0);
            float high = max(pixel.r, max(pixel.g, pixel.b));
            float low = min(pixel.r, min(pixel.g, pixel.b));
            float saturation = (high - low) / max(high, 0.004);
            float neutral = 1.0 - smoothstep(0.15, 0.40, saturation);
            vec2 place = (qt_TexCoord0 - 0.5) / reach;
            float along = mix(dot(place, axis) + 0.5, length(place) * 2.0, spread);
            vec3 color = mix(tint.rgb, tintTo.rgb, clamp(along, 0.0, 1.0));
            gl_FragColor = vec4(mix(pixel.rgb, high * color, neutral),
                                pixel.a) * qt_Opacity;
        }"
}
