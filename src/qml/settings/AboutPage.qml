/*
 * Copyright (C) 2022 - Ed Beroset <beroset@ieee.org>
 * Copyright (C) 2015 - Florent Revest <revestflo@gmail.com>
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <http://www.gnu.org/licenses/>.
 */

import QtQuick 2.9
import org.asteroid.utils 1.0
import org.asteroid.controls 1.0
import org.bolide.settings 1.0
import org.bolide.shellui 1.0
import org.bolide.theme 1.0
import org.nemomobile.systemsettings 1.0

Flickable {
    contentHeight: contentcolumn.implicitHeight + Dims.h(5)

    AboutSettings {
        id: about
    }
    DiskUsage {
        id: diskUsage
    }
    SysInfo {
        id: info
    }

    Item {
        id: uptimeCounter
        readonly property int secondsPerDay: 60 * 60 * 24

        Timer {
            interval: 1000
            repeat: true
            triggeredOnStart: true
            running: true
            onTriggered: info.refresh()
        }
        function days() {
            return Math.floor(info.uptime / secondsPerDay)
        }
        function asString() {
            var now = info.uptime
            var days = Math.floor(now / secondsPerDay)
            var date = new Date(1000 * (now - days * secondsPerDay))
            return date.toISOString().substring(11, 19);
        }
    }

    Column {
        id: contentcolumn
        anchors.fill: parent
        Item { //this acts as a spacer to put the logo in the middle of the screen.
            height: parent.width*0.1
            width: height
        }
        Icon {
            name: "logo-asteroidos"  // TODO: replace with BolideOS logo when available
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width*0.4
            height: width
        }
        AdaptiveLabel {
            id: osLabel
            width: parent.width * 0.88
            text: about.operatingSystemName || qsTr("BolideOS")
            anchors.horizontalCenter: parent.horizontalCenter
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            font.pixelSize: UiScale.textPx(Dims.l(6))
            font.family: Theme.fontFamily
        }
        AdaptiveLabel {
            id: releaseLabel
            width: parent.width * 0.88
            text: about.softwareVersion || ""
            opacity: 0.8
            anchors.horizontalCenter: parent.horizontalCenter
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            font.pixelSize: UiScale.textPx(Dims.l(4.5))
            font.family: Theme.fontFamily
        }
        Repeater {
            model: [
                { label: qsTr("Build ID"), text: DeviceSpecs.buildID || "" },
                { label: qsTr("Codename"), text: DeviceSpecs.machineName || "" },
                { label: qsTr("Host name"), text: DeviceSpecs.hostname || "" },
                { label: qsTr("WLAN MAC"), text: about.wlanMacAddress || "" },
                { label: qsTr("IMEI"), text: about.imei || "" },
                { label: qsTr("Serial number"), text: about.serial || "" },
                { label: qsTr("Total disk space"), text: qsTr("%L1 GB").arg(Math.round(about.totalDiskSpace() / 1e7)/100) },
                { label: qsTr("Available disk space"), text: qsTr("%L1 GB (%L2 %)").
                    arg(Math.round(about.availableDiskSpace() / 1e7)/100).
                    arg((100.0 * about.availableDiskSpace() / about.totalDiskSpace()).toFixed(0)) },
                { label: qsTr("Display size"), text: qsTr("%L1W x %L2H").arg(Dims.w(100)).arg(Dims.h(100)) },
                { label: qsTr("Kernel version"), text: kernelVersion },
                { label: qsTr("Qt version"), text: qtVersion },
                { label: qsTr("Uptime"), text: qsTr("%L1 days %L2").
                    arg(uptimeCounter.days()).
                    arg(uptimeCounter.asString())
                },
                { label: qsTr("Threads"), text: qsTr("%L1").arg(info.threads) },
                { label: qsTr("1,5,15 Minute loads"), text: qsTr("%L1, %L2, %L3").
                    arg(info.loads[0].toFixed(2)).
                    arg(info.loads[1].toFixed(2)).
                    arg(info.loads[2].toFixed(2))
                },
                { label: qsTr("Total memory"), text: qsTr("%L1 MB").arg(Math.round(info.totalRam * info.memUnit / 1e6)) },
                { label: qsTr("Free memory"), text: info.totalRam > 0 ? qsTr("%L1 MB (%L2 %)").
                    arg(Math.round(info.freeRam * info.memUnit / 1e6)).
                    arg((100.0 * info.freeRam / info.totalRam).toFixed(0)) : ""
                }
            ]
            delegate: Column {
                width: contentcolumn.width
                anchors.horizontalCenter: contentcolumn.horizontalCenter
                visible: modelData.text
                Item {
                    height: parent.width*0.05
                    width: height
                }
                AdaptiveLabel {
                    width: parent.width * 0.86
                    text: modelData.label
                    font.bold: true
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    font.pixelSize: UiScale.textPx(Dims.l(4.2))
                    font.family: Theme.fontFamily
                }
                AdaptiveLabel {
                    width: parent.width * 0.86
                    text: modelData.text
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: Theme.fontFamily
                }
            }
        }
        Item {
            id: bottomSpacer
            height: parent.width*0.1
            width: height
        }
    }
}
