/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailButton.qml: body kind "button" {text, icon, action}. One large
 * rounded button that asks the controller to perform(action).
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.bolide.glances 1.0

Item {
    id: root
    property var spec: ({})
    property color accent: GlanceStyle.textPrimary
    signal actionTriggered(string action)

    implicitHeight: GlanceStyle.buttonHeight

    Rectangle {
        id: face
        objectName: "detailButton"
        readonly property color ink:
            area.pressed ? GlanceStyle.textPrimary : GlanceStyle.textOnAccent
        anchors.centerIn: parent
        width: parent.width
        height: Math.min(parent.height, GlanceStyle.buttonHeight)
        radius: height / 4
        color: area.pressed ? GlanceStyle.pressed : root.accent
        border.width: GlanceStyle.trendLine
        border.color: root.accent

        Column {
            anchors.centerIn: parent
            width: parent.width - 2 * GlanceStyle.cardPadding

            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !!root.spec.icon
                width: GlanceStyle.detailIconSize * 1.5
                height: width
                name: root.spec.icon || ""
                color: face.ink
            }

            Label {
                width: parent.width
                text: root.spec.text || ""
                font: GlanceStyle.detailLabelFont
                color: face.ink
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }
        }

        DetailTapArea {
            id: area
            objectName: "detailButtonArea"
            anchors.fill: parent
            onTapped: root.actionTriggered(String(root.spec.action || ""))
        }
    }
}
