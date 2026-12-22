pragma Singleton
import QtQuick 2.9

QtObject {
    property string textSize: "standard"
    property string controlSize: "standard"
    property string fontFamily: ""

    function textPx(basePx) { return basePx }
    function controlPx(basePx) { return Math.max(basePx, 44) }
}
