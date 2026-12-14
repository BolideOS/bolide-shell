/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailText.qml: body kind "text" {text, hint}. A plain message; also the
 * unavailable state of every other kind, so no page is ever an empty chart.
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

    // The hint is the optional part: at a very large text size it is left out
    // before the message would have to be cut.
    readonly property bool hintFits: !!spec.hint
        && messageLabel.implicitHeight + GlanceStyle.detailGap
           + hintLabel.implicitHeight <= height
    implicitHeight: messageLabel.implicitHeight

    Column {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        spacing: GlanceStyle.detailGap

        Label {
            id: messageLabel
            objectName: "detailText"
            width: parent.width
            text: root.spec.text || ""
            font: GlanceStyle.detailLabelFont
            color: GlanceStyle.textPrimary
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }

        Label {
            id: hintLabel
            objectName: "detailTextHint"
            visible: root.hintFits
            width: parent.width
            text: root.spec.hint || ""
            font: GlanceStyle.detailRowFont
            color: GlanceStyle.textSecondary
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
    }
}
