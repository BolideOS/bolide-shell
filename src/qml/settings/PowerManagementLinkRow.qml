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
import org.bolide.theme 1.0
import org.bolide.shellui 1.0

// Deep-link row for the bottom of a related settings page (Bluetooth,
// Wi-Fi, Display, Battery, ...): jumps straight to "Power management",
// scrolled to and blinking (Samsung-style) the matching section, so every
// scheduled/power-saving rule can always be found from one logical place.
//
// A generous hit box (well over double the size of a normal row) avoids
// the "tiny button, many taps" problem on past small controls.
CompactListItem {
    id: root

    // One of PowerManagementPage's section keys: "screen", "bluetooth",
    // "wifi", "sync", "sleep".
    property string section: ""

    objectName: "powerManagementLinkRow_" + section
    iconName: "ios-timer-outline"
    iconColor: Theme.textAccent
    height: Math.max(UiScale.controlPx(64), implicitHeight)
    width: parent ? parent.width : 0

    onClicked: app.openPageWithProperties("powermanagement", {"highlightSection": root.section})
}
