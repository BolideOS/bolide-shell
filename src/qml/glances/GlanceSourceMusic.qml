/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * GlanceSourceMusic.qml: the song the Songs service has loaded, for the Songs
 * glance. It follows the headless service (org.bolideos.Music) through
 * MusicControl, which only listens for the service's bus name and Changed
 * signal; it never starts the service. There is no timer and no polling, and
 * the glance list loads this only once the list has been shown and the Songs
 * glance is in it.
 *
 * patch = { state, hasTrack, playing, title }
 *
 * BSD License - see project root for full text.
 */

import QtQuick 2.12
import org.bolide.settings 1.0

Item {
    id: root

    readonly property bool hasTrack: control.hasTrack

    readonly property var patch: ({
        "state": "ready",
        "hasTrack": control.hasTrack,
        "playing": control.playing,
        "title": control.title
    })

    // The state follows the service by itself; nothing to bring up to date.
    function refresh() {
    }

    MusicControl {
        id: control
    }
}
