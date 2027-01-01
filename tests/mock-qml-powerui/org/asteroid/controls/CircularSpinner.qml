import QtQuick 2.9

Item {
    property var model: 0
    property Component delegate
    property int currentIndex: 0
    property bool showSeparator: false

    function positionViewAtIndex(index, mode) {}
}
