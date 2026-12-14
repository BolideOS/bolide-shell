/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailArrow.qml: the previous / next arrow of a day-paged detail. The hit
 * box is much larger than the drawn chevron (GlanceStyle.arrowHit), because
 * the watch sleeps before a small target gets hit.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.bolide.glances 1.0

MouseArea {
    id: arrow

    property bool pointsUp: true

    signal triggered()

    width: GlanceStyle.arrowHit
    height: GlanceStyle.arrowHeight
    onClicked: arrow.triggered()

    Icon {
        anchors.centerIn: parent
        width: GlanceStyle.arrowSize
        height: GlanceStyle.arrowSize
        name: arrow.pointsUp ? "ios-arrow-up" : "ios-arrow-down"
        color: GlanceStyle.textPrimary
    }
}
