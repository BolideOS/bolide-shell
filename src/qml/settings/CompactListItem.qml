/*
 * CompactListItem — Garmin-style settings menu item.
 *
 * - Smaller tinted icons with vertical separator line
 * - Gradient highlight on selected item
 * - Font weight shifts: 300 (unselected) → 450 (selected)
 */

import QtQuick 2.12
import QtGraphicalEffects 1.0
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0

Item {
    id: root
    property alias title: label.text
    property alias iconName: icon.name
    property bool highlight: false
    property int iconSize: UiScale.controlPx(34)
    property int labelFontSize: UiScale.textPx(Dims.l(5.5))
    property string subtitle: ""
    property int subtitleFontSize: UiScale.textPx(Dims.l(3.8))
    property int subtitleLines: 2
    property color iconColor: Theme.iconActive
    signal clicked()

    width: parent ? parent.width : 0
    implicitHeight: Math.max(
        UiScale.controlPx(44),
        label.implicitHeight
            + (subtitleLabel.visible ? subtitleLabel.implicitHeight : 0)
            + Dims.h(4))
    height: implicitHeight
    LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft

    // ========= CLASSIC STYLE (flat, no gradients/shaders) =========
    Rectangle {
        id: classicHighlight
        visible: Theme.menuHighlightStyle === "classic"
        anchors.fill: parent
        color: root.highlight || clickArea.containsPress ? Theme.menuHighlightColor : "transparent"
        Behavior on color {
            ColorAnimation { duration: 100 }
        }
    }
    Rectangle {
        visible: Theme.menuHighlightStyle === "classic" && (root.highlight || clickArea.containsPress)
        height: 1
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        color: Theme.menuBorderColor
    }
    Rectangle {
        visible: Theme.menuHighlightStyle === "classic" && (root.highlight || clickArea.containsPress)
        height: 1
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        color: Theme.menuBorderColor
    }

    // ========= SEPARATOR STYLE (deepBlue / ember) =========
    // Gradient radiating from separator line toward left edge (icon area)
    LinearGradient {
        id: highlightLeft
        visible: Theme.menuHighlightStyle === "separator"
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: separator.horizontalCenter
        opacity: root.highlight || clickArea.containsPress ? 1.0 : 0.0
        start: Qt.point(width, 0)
        end: Qt.point(0, 0)
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.menuHighlightColor }
            GradientStop { position: Theme.menuHighlightHold; color: Theme.menuHighlightColor }
            GradientStop { position: 1.0; color: "transparent" }
        }
        Behavior on opacity {
            NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
        }
    }

    // Gradient radiating from separator line toward right edge (text area)
    LinearGradient {
        id: highlightRight
        visible: Theme.menuHighlightStyle === "separator"
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: separator.horizontalCenter
        anchors.right: parent.right
        opacity: root.highlight || clickArea.containsPress ? 1.0 : 0.0
        start: Qt.point(0, 0)
        end: Qt.point(width, 0)
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.menuHighlightColor }
            GradientStop { position: Theme.menuHighlightHold; color: Theme.menuHighlightColor }
            GradientStop { position: 1.0; color: "transparent" }
        }
        Behavior on opacity {
            NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
        }
    }

    // Top border — fades from separator outward
    LinearGradient {
        id: borderTopLeft
        visible: Theme.menuHighlightStyle === "separator"
        height: 1
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: separator.horizontalCenter
        opacity: root.highlight || clickArea.containsPress ? 1.0 : 0.0
        start: Qt.point(width, 0)
        end: Qt.point(0, 0)
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.menuBorderColor }
            GradientStop { position: Theme.menuBorderHold; color: Theme.menuBorderColor }
            GradientStop { position: 1.0; color: Qt.rgba(Theme.menuBorderColor.r, Theme.menuBorderColor.g, Theme.menuBorderColor.b, 0) }
        }
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }
    LinearGradient {
        id: borderTopRight
        visible: Theme.menuHighlightStyle === "separator"
        height: 1
        anchors.top: parent.top
        anchors.left: separator.horizontalCenter
        anchors.right: parent.right
        opacity: root.highlight || clickArea.containsPress ? 1.0 : 0.0
        start: Qt.point(0, 0)
        end: Qt.point(width, 0)
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.menuBorderColor }
            GradientStop { position: Theme.menuBorderHold; color: Theme.menuBorderColor }
            GradientStop { position: 1.0; color: Qt.rgba(Theme.menuBorderColor.r, Theme.menuBorderColor.g, Theme.menuBorderColor.b, 0) }
        }
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }

    // Bottom border — fades from separator outward
    LinearGradient {
        id: borderBottomLeft
        visible: Theme.menuHighlightStyle === "separator"
        height: 1
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: separator.horizontalCenter
        opacity: root.highlight || clickArea.containsPress ? 1.0 : 0.0
        start: Qt.point(width, 0)
        end: Qt.point(0, 0)
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.menuBorderColor }
            GradientStop { position: Theme.menuBorderHold; color: Theme.menuBorderColor }
            GradientStop { position: 1.0; color: Qt.rgba(Theme.menuBorderColor.r, Theme.menuBorderColor.g, Theme.menuBorderColor.b, 0) }
        }
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }
    LinearGradient {
        id: borderBottomRight
        visible: Theme.menuHighlightStyle === "separator"
        height: 1
        anchors.bottom: parent.bottom
        anchors.left: separator.horizontalCenter
        anchors.right: parent.right
        opacity: root.highlight || clickArea.containsPress ? 1.0 : 0.0
        start: Qt.point(0, 0)
        end: Qt.point(width, 0)
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.menuBorderColor }
            GradientStop { position: Theme.menuBorderHold; color: Theme.menuBorderColor }
            GradientStop { position: 1.0; color: Qt.rgba(Theme.menuBorderColor.r, Theme.menuBorderColor.g, Theme.menuBorderColor.b, 0) }
        }
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }

    // ========= ROUNDED STYLE (arctic) =========
    // Without a border: a filled pill, two colours from left to right
    Rectangle {
        visible: Theme.menuHighlightStyle === "rounded" && Theme.menuRoundedBorderWidth === 0
        anchors.fill: parent
        anchors.margins: Dims.w(2)
        radius: Theme.menuRoundedRadius
        opacity: root.highlight || clickArea.containsPress ? 1.0 : 0.0
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Theme.menuHighlightColor }
            GradientStop { position: Theme.menuHighlightHold; color: Theme.menuHighlightColor }
            GradientStop { position: 1.0; color: Theme.buttonActiveBackground }
        }
        Behavior on opacity {
            NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
        }
    }

    // Center-outward radial glow behind the rounded border
    RadialGradient {
        id: roundedGlow
        visible: Theme.menuHighlightStyle === "rounded" && Theme.menuRoundedBorderWidth > 0
        anchors.fill: parent
        anchors.margins: Dims.w(2)
        horizontalOffset: 0
        verticalOffset: 0
        opacity: root.highlight || clickArea.containsPress ? 1.0 : 0.0
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.menuHighlightColor }
            GradientStop { position: 0.35; color: Theme.menuHighlightColor }
            GradientStop { position: 1.0; color: "transparent" }
        }
        Behavior on opacity {
            NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
        }
    }

    // Rounded pill border around the whole item
    Rectangle {
        id: roundedBorder
        visible: Theme.menuHighlightStyle === "rounded"
        anchors.fill: parent
        anchors.margins: Dims.w(2)
        radius: Theme.menuRoundedRadius
        color: "transparent"
        border.color: Theme.menuRoundedBorderColor
        border.width: Theme.menuRoundedBorderWidth
        opacity: root.highlight || clickArea.containsPress ? 1.0 : 0.0
        Behavior on opacity {
            NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
        }
    }

    MouseArea {
        id: clickArea
        anchors.fill: parent
        property real pressX: 0
        property real pressY: 0
        property bool moved: false
        property bool activationSent: false

        Timer {
            id: activationTimer
            interval: 120
            repeat: false
            onTriggered: {
                if (!clickArea.moved
                        && !clickArea.activationSent) {
                    clickArea.activationSent = true
                    root.clicked()
                }
            }
        }

        onPressed: {
            pressX = mouse.x
            pressY = mouse.y
            moved = false
            activationSent = false
            activationTimer.restart()
        }
        onPositionChanged: {
            if (Math.abs(mouse.x - pressX) > 8
                    || Math.abs(mouse.y - pressY) > 8) {
                moved = true
                activationTimer.stop()
            }
        }
        onReleased: {
            activationTimer.stop()
            if (!moved && !activationSent)
                root.clicked()
        }
        onCanceled: {
            moved = true
            activationTimer.stop()
        }
    }

    Icon {
        id: icon
        width: iconSize
        height: width
        visible: false
        anchors {
            verticalCenter: parent.verticalCenter
            left: parent.left
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(8) : Dims.w(5)
        }
    }

    ColorOverlay {
        anchors.fill: icon
        source: icon
        color: root.iconColor
    }

    // Vertical separator between icon and label
    // Anchor point — always at the same x position
    Item {
        id: separatorAnchor
        width: 1
        height: parent.height
        anchors {
            verticalCenter: parent.verticalCenter
            left: icon.right
            leftMargin: Dims.w(2)
        }
    }

    Rectangle {
        id: separator
        width: root.highlight ? 3 : 1
        height: parent.height
        color: root.highlight ? Theme.separatorActive : Theme.separatorInactive
        anchors {
            verticalCenter: parent.verticalCenter
            horizontalCenter: separatorAnchor.horizontalCenter
        }
    }

    AdaptiveLabel {
        id: label
        objectName: "adaptiveMenuLabel"
        renderType: Text.NativeRendering
        color: root.highlight ? Theme.menuSelectedText : Theme.menuUnselectedText
        anchors {
            leftMargin: Dims.w(2)
            left: separatorAnchor.right
            right: parent.right
            rightMargin: Dims.w(6)
            verticalCenter: parent.verticalCenter
            verticalCenterOffset: subtitleLabel.visible
                ? -subtitleLabel.implicitHeight / 2 : 0
        }
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignLeft
        clip: false
        font {
            pixelSize: labelFontSize
            family: Theme.fontFamily
            weight: root.highlight ? Theme.menuSelectedWeight : Theme.menuUnselectedWeight
            letterSpacing: Theme.letterSpacing
        }
    }

    AdaptiveLabel {
        id: subtitleLabel
        objectName: "adaptiveMenuSubtitle"
        visible: root.subtitle !== ""
        text: root.subtitle
        opacity: 0.7
        color: root.highlight ? Theme.menuSelectedText : Theme.menuUnselectedText
        anchors {
            left: label.left
            right: label.right
            top: label.bottom
        }
        wrapMode: Text.WordWrap
        maximumLineCount: root.subtitleLines
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignLeft
        font {
            pixelSize: root.subtitleFontSize
            family: Theme.fontFamily
        }
    }
}
