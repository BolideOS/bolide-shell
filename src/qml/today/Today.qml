/*
 * Copyright (C) 2017 Florent Revest <revestflo@gmail.com>
 * All rights reserved.
 *
 * You may use this file under the terms of BSD license as follows:
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions are met:
 *     * Redistributions of source code must retain the above copyright
 *       notice, this list of conditions and the following disclaimer.
 *     * Redistributions in binary form must reproduce the above copyright
 *       notice, this list of conditions and the following disclaimer in the
 *       documentation and/or other materials provided with the distribution.
 *     * Neither the name of the author nor the
 *       names of its contributors may be used to endorse or promote products
 *       derived from this software without specific prior written permission.
 *
 * THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
 * WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
 * DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDERS OR CONTRIBUTORS BE LIABLE FOR
 * ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
 * (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
 * LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
 * ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
 * (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
 * SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.shellui 1.0
import org.nemomobile.calendar 1.0
import Nemo.Configuration 1.0
import Nemo.Time 1.0
import 'weathericons.js' as IconTools
// Today.qml is flattened to qrc:/qml/ in resources.qrc, so these are absolute.
import "qrc:/qml/GlanceCatalog.js" as GlanceCatalog
import "qrc:/qml/GlanceData.js" as GlanceData
import "qrc:/qml/desktop.js" as Desktop

ListView {
    id: todayView
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    LayoutMirroring.enabled:
        Qt.application.layoutDirection === Qt.RightToLeft

    readonly property real safeInset:
        DeviceSpecs.hasRoundScreen
        ? Math.max(Dims.w(8), width * 0.1)
        : Dims.w(5)

    // The launcher model (itemCount + get(i)) the Calendar is found in.
    property var launcher: null

    function pad(value) {
        return (value < 10 ? "0" : "") + value
    }

    // Opens the Calendar. With an event, the app is first asked (one-shot
    // dconf key, see bolide-calendar/docs/CALENDAR.md) to show that event on
    // the day this page lists it; without one it opens in the saved mode.
    function openCalendar(uid) {
        if (uid)
            requestInCalendar({ "uid": String(uid) })
        return launchCalendar()
    }

    function addEvent() {
        requestInCalendar({ "action": "add" })
        return launchCalendar()
    }

    function requestInCalendar(request) {
        request.date = year + "-" + pad(month + 1) + "-" + pad(day)
        request.ts = Date.now()
        openRequest.value = JSON.stringify(request)
    }

    function launchCalendar() {
        var item = GlanceCatalog.launcherItem(launcher, GlanceCatalog.calendarAppId)
        return item ? Desktop.launchApplication(item) : false
    }

    WallClock {
        id: todayClock
        enabled: true
        updateFrequency: WallClock.Day
    }

    property int year: todayClock.time.getFullYear()
    property int month: todayClock.time.getMonth()
    property int day: todayClock.time.getDate()

    ConfigurationValue {
        id: timestampDay0
        key: "/org/asteroidos/weather/timestamp-day0"
        defaultValue: 0
    }

    ConfigurationValue {
        id: use12H
        key: "/org/bolideos/settings/use-12h-format"
        defaultValue: false
    }

    ConfigurationValue {
        id: openRequest
        key: "/org/bolideos/calendar/open-request"
        defaultValue: ""
    }

    ConfigurationValue {
        id: useFahrenheit
        key: "/org/bolideos/settings/use-fahrenheit"
        defaultValue: false
    }

    // A plausible air temperature in Kelvin. A missing key defaults to 0,
    // which falls outside it, so an unsynced day is not drawn as 0 °C.
    function validKelvin(val) {
        var kelvin = Number(val)
        return isFinite(kelvin) && kelvin > 150 && kelvin < 350
    }

    // The forecast is shown only when today is one of the five synced days
    // and that day has a weather code and both temperatures.
    property bool weatherAvailable: {
        var day0Date = new Date(timestampDay0.value*1000);
        var daysDiff = Math.round((todayClock.time-day0Date)/(1000*60*60*24));
        return daysDiff < 5 && daysDiff >= 0
            && owmId.value !== "" && isFinite(Number(owmId.value))
            && validKelvin(minTemp.value) && validKelvin(maxTemp.value)
    }

    property int dayNb: {
        var day0Date    = new Date(timestampDay0.value*1000);
        var daysDiff = Math.round((todayClock.time-day0Date)/(1000*60*60*24));
        if(daysDiff > 5) daysDiff = 5;
        return daysDiff;
    }

    // Whole degrees, as the weather glance shows them; the phone sends
    // fractional Kelvin such as 290.15.
    function convertTemp(val) {
        if (!validKelvin(val))
            return ""
        return GlanceData.degrees(Number(val), useFahrenheit.value)
            + (useFahrenheit.value ? "°F" : "°C")
    }

    ConfigurationValue {
        id: owmId
        key: "/org/asteroidos/weather/day" + dayNb + "/id"
        defaultValue: ""
    }
    ConfigurationValue {
        id: minTemp
        key: "/org/asteroidos/weather/day" + dayNb + "/min-temp"
        defaultValue: 0
    }
    ConfigurationValue {
        id: maxTemp
        key: "/org/asteroidos/weather/day" + dayNb + "/max-temp"
        defaultValue: 0
    }

    footer: Item { height: Dims.h(25) }
    header: MouseArea {
        objectName: "todayHeader"
        width: parent.width
        height:
            Math.max(
                Dims.h(35),
                UiScale.textPx(Dims.l(6)) * 2 + Dims.h(22))
        onClicked: todayView.openCalendar("")

        Icon {
            objectName: "todayWeatherIcon"
            name: IconTools.getIconName(owmId.value)
            height: Dims.h(15)
            width: height
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.horizontalCenter
            visible: weatherAvailable
        }

        Label {
            objectName: "todayWeatherTemps"
            height: parent.height
            width:
                parent.width / 2
                - todayView.safeInset
                - Dims.w(2)
            anchors.right: parent.right
            anchors.rightMargin: todayView.safeInset
            anchors.top: parent.top
            text: convertTemp(minTemp.value) + "\n" + convertTemp(maxTemp.value)
            horizontalAlignment: Text.AlignLeft
            verticalAlignment: Text.AlignVCenter
            font {
                pixelSize: UiScale.textPx(Dims.l(5))
                family: UiScale.fontFamily
            }
            visible: weatherAvailable
        }

        Label {
            id: todayLabel
            objectName: "todayLabel"
            //% "Today"
            text: qsTr("Today")
            height:
                Math.max(
                    Dims.h(10),
                    UiScale.textPx(Dims.l(6)) * 2)
            font {
                pixelSize: UiScale.textPx(Dims.l(6))
                family: UiScale.fontFamily
            }
            font.capitalization: Font.SmallCaps
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            width: Math.round(parent.width / 2 + Dims.w(9))
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignRight
            leftPadding: todayView.safeInset
            wrapMode: Text.WordWrap
        }

        // Beside the title and not over the list, where a scroll would hit it.
        // The touch area is larger than the circle and stays in the header.
        MouseArea {
            id: addEventButton
            objectName: "todayAddEvent"
            anchors.left: todayLabel.right
            anchors.bottom: parent.bottom
            width: UiScale.controlPx(56)
            height: width
            onClicked: todayView.addEvent()

            Rectangle {
                x: Dims.w(3)
                y: parent.height - todayLabel.height / 2 - height / 2
                width: Dims.w(14)
                height: width
                radius: width / 2
                color: addEventButton.pressed ? "#5a5a5a" : "#3a3a3a"
                border.width: 2
                border.color: "#f0f0f0"

                Icon {
                    anchors.centerIn: parent
                    width: Dims.w(12)
                    height: width
                    name: "ios-add"
                    color: "#ffffff"
                }
            }
        }
    }

    model: AgendaModel {
        id: agendaModel
        startDate: new Date(year, month, day, 0, 0, 0)
        endDate: new Date(year, month, day, 23, 59, 59)
    }

    delegate: Component {
        MouseArea {
            objectName: "todayEvent"
            onClicked: todayView.openCalendar(model.event.uniqueId)

            // The time sits above the title: beside it, a 12h time at the
            // shell text scale would not fit the old fixed-width column.
            height:
                Math.max(
                    Dims.h(15),
                    UiScale.controlPx(44),
                    hour.implicitHeight + title.implicitHeight + Dims.h(5))
            width: todayView.width

            Label {
                id: hour
                text: model.occurrence.startTime.toLocaleString(Qt.locale(), use12H.value ? "hh:mm AP" : "hh:mm")
                anchors {
                    left: parent.left
                    leftMargin: todayView.safeInset
                    right: parent.right
                    rightMargin: todayView.safeInset
                    top: parent.top
                    topMargin: Dims.h(2)
                }
                elide: Text.ElideRight
                font {
                    pixelSize: UiScale.textPx(Dims.l(5))
                    family: UiScale.fontFamily
                }
            }
            Label {
                id: title
                anchors {
                    left: parent.left
                    leftMargin: todayView.safeInset
                    right: parent.right
                    rightMargin: todayView.safeInset
                    top: hour.bottom
                }
                text: model.event.displayLabel
                font {
                    pixelSize: UiScale.textPx(Dims.l(6.5))
                    family: UiScale.fontFamily
                }
                wrapMode: Text.WordWrap
            }
        }
    }

    property bool modelEmpty: agendaModel.count === 0

    // Below the content, so that the header keeps its own buttons.
    MouseArea {
        objectName: "todayEmptyArea"
        anchors.fill: parent
        z: -1
        enabled: modelEmpty
        onClicked: todayView.openCalendar("")
    }

    Icon {
        id: emptyIndicator
        visible: modelEmpty
        width: Dims.w(27)
        height: width
        name: "ios-calendar-outline"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: headerItem.height + Dims.h(1)
    }

    Label {
        visible: modelEmpty
        anchors.topMargin: Dims.h(4)
        anchors.top: emptyIndicator.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: todayView.safeInset
        anchors.rightMargin: todayView.safeInset
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        //% "No events today"
        text: qsTr("No Events Today") + localeManager.changesObserver
        font {
            pixelSize: UiScale.textPx(Dims.l(6))
            family: UiScale.fontFamily
        }
    }
}
