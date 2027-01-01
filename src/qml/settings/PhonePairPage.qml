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

/*
 * Pairs a phone, or sets up another of its apps. powerd lets phones in for
 * five minutes from when this page opens, or until it is left. The code to confirm is shown over it
 * by BluetoothAgent.
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.settings 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0

Item {
    id: root
    objectName: "phonePairPage"

    readonly property bool pairing: sync.phone !== null
        && sync.phone.pairing === true
    readonly property bool airplane: sync.phone !== null
        && sync.phone.airplane === true
    property bool failed: false
    // It was open, so the last result is about it.
    property bool tried: false
    readonly property bool ended: !pairing && !airplane && (tried || failed)

    onPairingChanged: if (pairing) tried = true
    onAirplaneChanged: if (!airplane) open()

    function open() {
        failed = false
        tried = false
        sync.ask("PairPhone", function(result) {
            failed = result === "failed"
        })
    }

    function text() {
        if (airplane)
            return qsTr("Airplane mode is on. Turn it off to pair a phone.")
        if (!ended)
            return qsTr("On your phone, open SilentPulse or Microcore, go to its watch page and choose %1.")
                .arg(sync.phone ? sync.phone.name : "") + "\n\n"
                + qsTr("If you see a code, check that it is the same on both and confirm it on both.")
                + (sync.phone && sync.phone.phone_known ? "\n\n"
                   + qsTr("For another phone, first turn Bluetooth off on the old one.")
                   : "")
        if (failed)
            return qsTr("Bluetooth did not turn on. Try again, or restart the watch.")
        switch (sync.phone.last_result) {
        case "synced":
            return qsTr("Your phone is connected.")
        case "no_phone":
            return qsTr("No phone connected. Keep your phone close and try again.")
                + (sync.phone.phone_known ? "" : "\n\n"
                   + qsTr("If they were paired before, first remove the pairing in Bluetooth on both."))
        case "incomplete":
            return qsTr("Your phone connected but did not finish. Keep its app open and try again.")
        }
        return qsTr("That did not work. Try again, or restart the watch.")
    }

    PhoneSyncState {
        id: sync
        Component.onCompleted: root.open()
    }

    // The page also goes when the screen is off, while the user is busy with the
    // phone. Then the time limit ends it.
    Component.onDestruction: {
        if (powerdDisplay.displayOn)
            sync.ask("CancelPairPhone", function() {})
    }

    AirplaneControl { id: airplaneControl }

    Flickable {
        objectName: "phonePairFlickable"
        anchors {
            left: parent.left
            right: parent.right
            top: pageTitle.bottom
            bottom: parent.bottom
            leftMargin: Dims.w(DeviceSpecs.hasRoundScreen ? 9 : 5)
            rightMargin: Dims.w(DeviceSpecs.hasRoundScreen ? 9 : 5)
            bottomMargin: Dims.h(3)
        }
        contentWidth: width
        contentHeight: column.height + Dims.h(DeviceSpecs.hasRoundScreen ? 14 : 8)
        flickableDirection: Flickable.VerticalFlick
        clip: true

        Column {
            id: column
            width: parent.width
            spacing: Dims.h(3)

            AdaptiveLabel {
                objectName: "phonePairOpen"
                visible: root.pairing
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: root.pairing && sync.phone.starting
                    ? qsTr("Turning Bluetooth on")
                    : qsTr("Waiting for your phone, up to 5 minutes")
                color: Theme.textAccent
                font.pixelSize: UiScale.textPx(Dims.l(4.5))
                font.family: Theme.fontFamily
            }

            AdaptiveLabel {
                objectName: "phonePairText"
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: root.text()
                color: Theme.textPrimary
                font.pixelSize: UiScale.textPx(Dims.l(5))
                font.family: Theme.fontFamily
            }

            AdaptiveLabel {
                objectName: "phonePairApps"
                visible: root.ended && sync.appsText !== ""
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: sync.appsText
                    + (sync.missingApp === "" ? ""
                       //: %1 is an app's name
                       : "\n\n" + qsTr("%1 needs its own setup once, without a new code: choose this watch there too.")
                           .arg(sync.missingApp))
                color: Theme.textSecondary
                font.pixelSize: UiScale.textPx(Dims.l(4.5))
                font.family: Theme.fontFamily
            }

            AdaptiveActionButton {
                objectName: "phonePairAirplaneButton"
                visible: root.airplane
                width: parent.width
                height: Math.max(UiScale.controlPx(Dims.h(19)), implicitHeight)
                text: qsTr("Turn off airplane mode")
                icon: "ios-plane-outline"
                onClicked: airplaneControl.setActive(false)
            }

            AdaptiveActionButton {
                objectName: "phonePairAgainButton"
                visible: root.ended && (root.failed || sync.missingApp !== ""
                    || sync.phone.last_result !== "synced")
                width: parent.width
                height: Math.max(UiScale.controlPx(Dims.h(19)), implicitHeight)
                text: !root.failed && sync.phone !== null
                        && sync.phone.last_result === "synced"
                    //: %1 is an app's name
                    ? qsTr("Set up %1").arg(sync.missingApp) : qsTr("Try again")
                icon: "ios-sync"
                onClicked: root.open()
            }
        }
    }

    PageTitle {
        id: pageTitle
        text: qsTr("Pair a phone")
    }
}
