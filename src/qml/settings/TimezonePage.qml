import QtQuick 2.9

Item {
    id: root

    property var pop

    TownPicker {
        anchors.fill: parent
        onChosen: root.pop()
    }
}
