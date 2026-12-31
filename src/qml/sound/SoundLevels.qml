import QtQuick 2.9
import Nemo.Configuration 1.0

/*
 * The volume and mute state shared by the Sound page and the pull-down.
 *
 * Audio is demand-gated off to save battery, so PulseAudio often has no volume
 * to report. Until it does, the last level that was set is shown.
 */
QtObject {
    id: levels

    property var control: null

    property bool volumeKnown: false
    readonly property int shownVolume: volumeKnown && control
                                       ? control.volume
                                       : (Number(lastVolume.value) || 0)
    readonly property bool muted: preMuteLevel.value > 0
    readonly property bool silent: muted || shownVolume === 0
    // The level a slider shows: while muted, the one unmuting returns to.
    readonly property int level: Math.max(shownVolume, preMuteLevel.value)
    readonly property string icon:
        muted ? "ios-sound-indicator-mute"
              : shownVolume > 70 ? "ios-sound-indicator-high"
              : shownVolume > 30 ? "ios-sound-indicator-mid"
              : shownVolume > 0 ? "ios-sound-indicator-low"
                                : "ios-sound-indicator-off"

    readonly property int unmuteFallback: 60

    property ConfigurationValue preMuteLevel: ConfigurationValue {
        key: "/desktop/bolide/pre-mute-level"
        defaultValue: 0
    }

    property ConfigurationValue lastVolume: ConfigurationValue {
        key: "/desktop/bolide/last-volume"
        defaultValue: 0
    }

    property Connections controlWatcher: Connections {
        target: levels.control

        function onVolumeChanged() {
            levels.adoptVolume()
        }

        function onAvailableChanged() {
            if (levels.control.available)
                levels.adoptVolume()
        }
    }

    Component.onCompleted: {
        if (control && control.available)
            adoptVolume()
    }

    function adoptVolume() {
        volumeKnown = true
        if (Number(lastVolume.value) !== control.volume)
            lastVolume.value = control.volume
    }

    // Only a user action asks for audio; showing the state never does.
    function applyLevels(newVolume, newPreMute) {
        if (!control)
            return
        control.volume = newVolume
        preMuteLevel.value = newPreMute
        adoptVolume()
        control.requestAudio()
    }

    function setVolume(newVolume) {
        applyLevels(newVolume, 0)
    }

    function toggleMute() {
        if (muted)
            applyLevels(preMuteLevel.value, 0)
        else if (shownVolume > 0)
            applyLevels(0, shownVolume)
        else
            applyLevels(unmuteFallback, 0)
    }
}
