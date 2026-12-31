import QtQuick 2.15
import org.asteroid.utils 1.0

// Lies over a page and turns a swipe to the right anywhere on it into "back".
// A touch that becomes a sideways swipe is taken away from the row or tile
// under the finger, so the swipe never also counts as a tap. Lists that are
// already scrolling, sliders and drag handles keep the touch they hold.
Item {
    id: root

    property alias swipeEnabled: handler.enabled
    readonly property real backDistance: width * 0.15

    signal back()

    Item {
        anchors {
            fill: parent
            // The compositor handles swipes that start at the edge.
            leftMargin: root.width * DeviceSpecs.borderGestureWidth
        }

        DragHandler {
            id: handler

            // Qt reports a normal touch release as a cancelled grab, so the
            // point itself has to tell the two apart.
            function finish(point) {
                var across = point.scenePosition.x - point.scenePressPosition.x
                var down = Math.abs(point.scenePosition.y
                                    - point.scenePressPosition.y)
                if (point.state === EventPoint.Released
                        && across >= root.backDistance && across > down)
                    root.back()
            }

            // With a mouse, Qt 5 keeps the press from the items below.
            acceptedDevices: PointerDevice.TouchScreen
            target: null
            yAxis.enabled: false
            dragThreshold: Math.max(16, root.width * 0.07)
            onGrabChanged: {
                if (transition === EventPoint.UngrabExclusive
                        || transition === EventPoint.CancelGrabExclusive)
                    finish(point)
            }
        }
    }
}
