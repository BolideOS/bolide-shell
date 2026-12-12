import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0

Item {
    id: root

    property string text: ""
    property var valueArray: []
    property var currentValue
    property var displayArray: []
    property int currentIndex: Math.max(0, valueArray.indexOf(currentValue))

    signal valueChanged(var value)

    implicitHeight: Math.max(
        UiScale.controlPx(44), textColumn.implicitHeight + Dims.h(3))
    LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft

    function displayValue(index) {
        if (displayArray.length > index)
            return displayArray[index]
        return valueArray[index]
    }

    function choose(index) {
        if (!valueArray.length)
            return
        var next = (index + valueArray.length) % valueArray.length
        valueChanged(valueArray[next])
    }

    MouseArea {
        id: previous
        anchors {
            left: parent.left
            top: parent.top
            bottom: parent.bottom
        }
        width: UiScale.controlPx(44)
        enabled: root.enabled
        onClicked: root.choose(root.currentIndex - 1)
        Icon {
            anchors.centerIn: parent
            width: Math.min(parent.width * 0.5, UiScale.controlPx(30))
            height: width
            name: "ios-arrow-back"
            color: root.enabled ? Theme.iconActive : Theme.iconDisabled
        }
    }

    MouseArea {
        id: next
        anchors {
            right: parent.right
            top: parent.top
            bottom: parent.bottom
        }
        width: UiScale.controlPx(44)
        enabled: root.enabled
        onClicked: root.choose(root.currentIndex + 1)
        Icon {
            anchors.centerIn: parent
            width: Math.min(parent.width * 0.5, UiScale.controlPx(30))
            height: width
            name: "ios-arrow-forward"
            color: root.enabled ? Theme.iconActive : Theme.iconDisabled
        }
    }

    Column {
        id: textColumn
        anchors {
            left: previous.right
            right: next.left
            verticalCenter: parent.verticalCenter
        }
        spacing: Dims.h(1)

        Label {
            objectName: "adaptiveOptionTitle"
            width: parent.width
            visible: root.text.length > 0
            text: root.text
            color: Theme.textSecondary
            font.pixelSize: UiScale.textPx(Dims.l(3.8))
            font.family: Theme.fontFamily
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }

        Label {
            objectName: "adaptiveOptionValue"
            width: parent.width
            text: root.valueArray.length
                ? root.displayValue(root.currentIndex)
                : ""
            color: root.enabled ? Theme.textPrimary : Theme.textDisabled
            font.pixelSize: UiScale.textPx(Dims.l(5.2))
            font.family: Theme.fontFamily
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }
    }
}
