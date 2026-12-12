import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0

Item {
    id: root

    property alias text: title.text
    property string icon: ""
    property color background: Theme.buttonActiveBackground

    signal clicked()

    implicitHeight: Math.max(
        UiScale.controlPx(44), title.implicitHeight + Dims.h(4))
    LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft

    Rectangle {
        anchors {
            fill: parent
            margins: Dims.w(3)
        }
        radius: height / 4
        color: root.enabled
            ? root.background
            : Theme.buttonInactiveBackground
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.enabled
        onClicked: root.clicked()
    }

    Row {
        anchors.centerIn: parent
        width: Math.min(parent.width - Dims.w(10), implicitWidth)
        spacing: Dims.w(2)

        Icon {
            visible: root.icon.length > 0
            width: UiScale.controlPx(28)
            height: width
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            color: root.enabled
                ? Theme.buttonActiveForeground
                : Theme.buttonInactiveForeground
        }

        Label {
            id: title
            objectName: "adaptiveActionLabel"
            width: Math.min(
                parent.parent.width - Dims.w(10)
                    - (root.icon.length > 0
                       ? UiScale.controlPx(28) + Dims.w(2) : 0),
                implicitWidth)
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.WordWrap
            font.pixelSize: UiScale.textPx(Dims.l(5))
            font.family: Theme.fontFamily
            font.weight: Font.DemiBold
            color: root.enabled
                ? Theme.buttonActiveForeground
                : Theme.buttonInactiveForeground
        }
    }
}
