/*
 * Amber duo: the panel of Amber in two colours, orange for the time, date and
 * needles and white for the rest. The two face colours replace them.
 */

import QtQuick 2.12
import org.asteroid.utils 1.0
import "qrc:/qml" as Shell
import "qrc:/qml/faces" as Faces

Item {
    id: face

    property bool round: DeviceSpecs.hasRoundScreen
    // It places both face colours itself; the shell must not tint it again.
    readonly property bool ownColours: true

    Shell.FaceColors { id: colors }

    Faces.FaceModel {
        id: info
        history: "steps"
    }

    Faces.AmberLayout {
        anchors.fill: parent
        model: info
        round: face.round
        accent: colors.plain ? "#FF8A00" : colors.first
        ink: colors.plain ? "#FFFFFF" : colors.last
    }
}
