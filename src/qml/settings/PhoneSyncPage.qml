/*
 * Copyright (C) 2026 - BolideOS Contributors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0

Item {
    id: root
    objectName: "phoneSyncPage"

    Flickable {
        objectName: "phoneSyncFlickable"
        anchors {
            left: parent.left
            right: parent.right
            top: pageTitle.bottom
            bottom: parent.bottom
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            bottomMargin: Dims.h(3)
        }
        contentWidth: width
        contentHeight: section.height + Dims.h(DeviceSpecs.hasRoundScreen ? 14 : 8)
        flickableDirection: Flickable.VerticalFlick
        clip: true

        PhoneSyncSection {
            id: section
            width: parent.width
        }
    }

    PageTitle {
        id: pageTitle
        text: qsTr("Phone sync")
    }
}
