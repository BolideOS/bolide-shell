/*
 * Amber: an instrument panel in LCD segments over the wallpaper, in amber
 * unless a face colour is chosen.
 */

import QtQuick 2.12
import org.asteroid.utils 1.0
import "qrc:/qml" as Shell
import "qrc:/qml/faces" as Faces

Item {
    id: face

    property bool round: DeviceSpecs.hasRoundScreen

    Shell.FaceColors { id: colors }

    Faces.FaceModel {
        id: info
        history: "steps"
    }

    Faces.AmberLayout {
        anchors.fill: parent
        model: info
        round: face.round
        // The shell tints white, so a chosen colour starts from white.
        accent: colors.plain ? "#FFB000" : "#FFFFFF"
    }
}
