import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0

Item {
    id: root

    property alias text: title.text
    property bool checked: false
    property int horizontalPadding: Dims.w(6)
    signal toggled(bool nextChecked)

    implicitHeight: Math.max(
        UiScale.controlPx(44), title.implicitHeight + Dims.h(4))
    LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft

    MouseArea {
        objectName: "adaptiveSwitchInput"
        anchors.fill: parent
        enabled: root.enabled
        onClicked: root.toggle()
    }

    function toggle() {
        root.toggled(!root.checked)
    }

    AdaptiveLabel {
        id: title
        objectName: "adaptiveSwitchLabel"
        anchors {
            left: parent.left
            right: switchTrack.left
            verticalCenter: parent.verticalCenter
            leftMargin: root.horizontalPadding
            rightMargin: Dims.w(3)
        }
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignLeft
        color: root.enabled ? Theme.textPrimary : Theme.textDisabled
        font.pixelSize: UiScale.textPx(Dims.l(5.2))
        font.family: Theme.fontFamily
    }

    Rectangle {
        id: switchTrack
        anchors {
            right: parent.right
            rightMargin: root.horizontalPadding
            verticalCenter: parent.verticalCenter
        }
        width: UiScale.controlPx(48)
        height: Math.max(UiScale.controlPx(28), UiScale.controlPx(44) * 0.55)
        radius: height / 2
        color: root.checked
            ? Theme.buttonActiveBackground
            : Theme.buttonInactiveBackground
        border.width: 1
        border.color: root.enabled
            ? Theme.menuBorderColor
            : Theme.textDisabled

        Behavior on color { ColorAnimation { duration: 100 } }

        Rectangle {
            width: parent.height - Dims.l(2)
            height: width
            radius: width / 2
            x: root.checked
                ? parent.width - width - Dims.l(1)
                : Dims.l(1)
            y: Dims.l(1)
            color: root.checked
                ? Theme.buttonActiveForeground
                : Theme.buttonInactiveForeground
            Behavior on x { NumberAnimation { duration: 120 } }
        }
    }
}
