// Shell-only compact summary row; Fitness owns the full detail card.
import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.ui 1.0

MouseArea {
    id: root
    LayoutMirroring.enabled:
        Qt.application.layoutDirection === Qt.RightToLeft

    property var cardData: ({})
    property bool editMode: false
    property bool pinned: true
    property bool mandatory: false
    property bool isWorkouts: cardData.id === "workouts"
    property real pressX: 0
    property real pressY: 0
    property bool moved: false
    readonly property color accent:
        cardData.color !== undefined ? cardData.color : "#4CAF50"
    readonly property real progress:
        cardData.progress !== undefined ? cardData.progress : -1
    readonly property var segments:
        cardData.barSegments !== undefined ? cardData.barSegments : []
    readonly property bool stackSummary: score.visible
        && scoreMetrics.advanceWidth + Dims.l(2) > content.width * 0.42
    readonly property real preferredHeight:
        root.editMode
        ? Math.max(
            Dims.h(30),
            title.implicitHeight
            + editControls.height
            + Dims.l(8))
        : Math.max(
            Dims.h(30),
            title.implicitHeight
            + Dims.l(2.5)
            + scale.height
            + (stackSummary
               ? status.implicitHeight + Dims.l(1.3) + score.implicitHeight
               : Math.max(status.implicitHeight, score.visible ? score.implicitHeight : 0))
            + Dims.l(8))

    signal activate()
    signal editRequested()
    signal moveUpRequested()
    signal moveDownRequested()
    signal togglePinRequested()

    width: parent ? parent.width : 0
    height: parent ? parent.height : Dims.h(30)

    Rectangle {
        anchors.fill: parent
        color: root.pressed ? "#18FFFFFF" : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }
    }

    Rectangle {
        id: accentBar
        anchors {
            left: parent.left
            leftMargin:
                DeviceSpecs.hasRoundScreen
                ? Math.max(Dims.l(5), parent.width * 0.07)
                : Dims.l(5)
            top: parent.top
            topMargin: Dims.l(2.5)
            bottom: parent.bottom
            bottomMargin: Dims.l(2.5)
        }
        width: Dims.l(0.9)
        radius: width / 2
        color: root.pinned ? root.accent : "#66FFFFFF"
    }

    Item {
        id: content
        anchors {
            left: accentBar.right
            leftMargin: Dims.l(4)
            right: parent.right
            rightMargin:
                DeviceSpecs.hasRoundScreen
                ? Math.max(Dims.l(5), parent.width * 0.07)
                : Dims.l(5)
            top: parent.top
            topMargin: Dims.l(2.2)
            bottom: parent.bottom
            bottomMargin: Dims.l(2.2)
        }

        Icon {
            id: titleIcon
            visible: cardData.icon !== undefined && cardData.icon !== ""
            anchors {
                left: parent.left
                top: parent.top
            }
            width: visible ? Dims.l(5.5) : 0
            height: width
            name: visible ? cardData.icon : ""
            color: root.accent
        }

        Label {
            id: title
            anchors {
                left: titleIcon.visible ? titleIcon.right : parent.left
                leftMargin: titleIcon.visible ? Dims.l(1.5) : 0
                right: parent.right
                top: parent.top
            }
            text: cardData.title || ""
            font {
                pixelSize: UiScale.textPx(Dims.l(7.2))
                family: UiScale.fontFamily || "Roboto Condensed"
                styleName: "Bold"
            }
            color: root.pinned ? "white" : "#90FFFFFF"
            wrapMode: Text.Wrap
            elide: Text.ElideNone
        }

        Item {
            id: scale
            visible: !root.editMode
            anchors {
                left: parent.left
                right: parent.right
                top: title.bottom
                topMargin: Dims.l(1.2)
            }
            height: Dims.l(1.4)

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: "#30FFFFFF"
                visible: root.segments.length === 0

                Rectangle {
                    anchors {
                        left: parent.left
                        top: parent.top
                        bottom: parent.bottom
                    }
                    width: root.progress > 0
                        ? parent.width * Math.min(1, root.progress)
                        : 0
                    radius: parent.radius
                    color: root.accent
                }
            }

            Row {
                anchors.fill: parent
                spacing: 1
                visible: root.segments.length > 0

                Repeater {
                    model: root.segments
                    Rectangle {
                        width: Math.max(
                            1,
                            (scale.width - (root.segments.length - 1))
                                * (modelData.width !== undefined
                                    ? modelData.width
                                    : 1 / root.segments.length))
                        height: scale.height
                        radius: height / 2
                        color: modelData.color || "#666666"
                    }
                }
            }

            Rectangle {
                visible: root.progress >= 0
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(
                    -width / 2,
                    Math.min(
                        parent.width - width / 2,
                        parent.width * root.progress - width / 2))
                width: Dims.l(1.8)
                height: Dims.l(3.2)
                radius: width / 2
                color: "white"
            }
        }

        Label {
            id: status
            visible: !root.editMode
            anchors {
                left: parent.left
                right: score.visible && !root.stackSummary ? score.left : parent.right
                rightMargin: score.visible && !root.stackSummary ? Dims.l(2) : 0
                top: scale.visible ? scale.bottom : title.bottom
                topMargin: Dims.l(1.3)
            }
            text: cardData.label || ""
            font {
                pixelSize: UiScale.textPx(Dims.l(6.3))
                family: UiScale.fontFamily || "Roboto Condensed"
                styleName: "Normal"
            }
            color: root.pinned ? "#B0FFFFFF" : "#60FFFFFF"
            wrapMode: Text.Wrap
            elide: Text.ElideNone
        }

        TextMetrics {
            id: scoreMetrics
            font: score.font
            text: score.text
        }

        Label {
            id: score
            objectName: "glanceSummaryValue"
            visible: !root.editMode && text.length > 0
            anchors {
                right: parent.right
                top: root.stackSummary ? status.bottom : status.top
                topMargin: root.stackSummary ? Dims.l(1.3) : 0
            }
            width:
                text.length > 0
                ? (root.stackSummary ? parent.width
                   : Math.ceil(scoreMetrics.advanceWidth + Dims.l(2)))
                : 0
            text: cardData.valueRight !== undefined
                ? cardData.valueRight : ""
            font {
                pixelSize: UiScale.textPx(Dims.l(7.4))
                family: UiScale.fontFamily || "Roboto Condensed"
                styleName: "Bold"
            }
            color: "white"
            horizontalAlignment: Text.AlignRight
            wrapMode: Text.Wrap
            elide: Text.ElideNone
        }

        Row {
            id: editControls
            visible: root.editMode
            anchors {
                top: title.bottom
                topMargin: Dims.l(1.5)
                horizontalCenter: parent.horizontalCenter
            }
            spacing: Dims.l(1.2)

            Item {
                width: UiScale.controlPx(44)
                height: width

                Icon {
                    width: Math.max(Dims.l(5), UiScale.textPx(Dims.l(5)))
                    height: width
                    anchors.centerIn: parent
                    name: "ios-arrow-up"
                    color: "#A0FFFFFF"
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.moveUpRequested()
                }
            }

            Item {
                width: UiScale.controlPx(44)
                height: width

                Icon {
                    width: Math.max(Dims.l(5), UiScale.textPx(Dims.l(5)))
                    height: width
                    anchors.centerIn: parent
                    name: "ios-arrow-down"
                    color: "#A0FFFFFF"
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.moveDownRequested()
                }
            }

            Item {
                visible: !root.mandatory
                width: visible ? UiScale.controlPx(44) : 0
                height: width

                Icon {
                    width: Math.max(Dims.l(5), UiScale.textPx(Dims.l(5)))
                    height: width
                    anchors.centerIn: parent
                    name: root.pinned ? "ios-star" : "ios-star-outline"
                    color: root.pinned ? root.accent : "#70FFFFFF"
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.togglePinRequested()
                }
            }
        }
    }

    Rectangle {
        anchors {
            left: parent.left
            leftMargin:
                DeviceSpecs.hasRoundScreen
                ? Math.max(Dims.l(5), parent.width * 0.07)
                : Dims.l(5)
            right: parent.right
            rightMargin:
                DeviceSpecs.hasRoundScreen
                ? Math.max(Dims.l(5), parent.width * 0.07)
                : Dims.l(5)
            bottom: parent.bottom
        }
        height: 1
        color: "#18FFFFFF"
    }

    onPressed: {
        pressX = mouse.x
        pressY = mouse.y
        moved = false
    }
    onPositionChanged: {
        if (Math.abs(mouse.x - pressX) > 8
                || Math.abs(mouse.y - pressY) > 8) {
            moved = true
        }
    }
    onReleased: {
        if (!editMode && !moved)
            activate()
    }
    onCanceled: {
        moved = true
    }
    onPressAndHold: editRequested()
}
