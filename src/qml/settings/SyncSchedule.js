.pragma library

// Intervals powerd takes for the radio schedules, in minutes. 0 is "off".
// Keep in step with RadioSyncScheduler::intervals() in bolide-powerd.
var intervals = [0, 30, 60, 120, 240, 360, 480, 720, 1440]

// Bluetooth only: the phone stays connected.
var instant = -1

// What is offered for a radio's sync. 8 h is not, unless it is set already.
function syncChoices(radio, minutes) {
    var choices = intervals.filter(function(interval) {
        return interval !== 480 || minutes === 480
    })
    return radio === "bluetooth" ? choices.concat(instant) : choices
}

function indexOfInterval(minutes) {
    var i = intervals.indexOf(minutes)
    return i < 0 ? 0 : i
}

function intervalText(minutes, offText, instantText) {
    if (minutes === instant && instantText)
        return instantText
    if (minutes <= 0)
        return offText
    if (minutes < 60)
        return minutes + " min"
    return (minutes / 60) + " h"
}

function clockText(startMinute) {
    var h = Math.floor(startMinute / 60)
    var m = startMinute % 60
    return ("0" + h).slice(-2) + ":" + ("0" + m).slice(-2)
}
