.pragma library

// Intervals offered for scheduled radio sync, in minutes. 0 is "off".
// Keep in step with RadioSyncScheduler::intervals() in bolide-powerd.
var intervals = [0, 30, 60, 120, 240, 360, 480, 720, 1440]

function indexOfInterval(minutes) {
    var i = intervals.indexOf(minutes)
    return i < 0 ? 0 : i
}

function intervalText(minutes, offText) {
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
