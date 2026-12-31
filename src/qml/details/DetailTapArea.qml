/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailTapArea.qml: a MouseArea that ignores sideways swipes. The pager only
 * takes the drags along its own axis, so the others end here as clicks.
 */

import QtQuick 2.15
import org.asteroid.controls 1.0

MouseArea {
    property real pressX: 0
    property real pressY: 0

    signal tapped()

    onPressed: {
        pressX = mouse.x
        pressY = mouse.y
    }
    onClicked: {
        var slack = Dims.l(12)
        if (Math.abs(mouse.x - pressX) <= slack
                && Math.abs(mouse.y - pressY) <= slack)
            tapped()
    }
}
