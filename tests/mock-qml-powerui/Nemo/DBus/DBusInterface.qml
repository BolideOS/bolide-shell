import QtQuick 2.9
import "."

// Mirrors the Nemo.DBus 2.0 DBusInterface surface the Power management
// pages use, answering synchronously from MockBus.
Item {
    property int bus: 0
    property string service: ""
    property string path: ""
    property string iface: ""
    property bool signalsEnabled: false

    function typedCall(method, args, successCallback, errorCallback) {
        MockBus.invoke(method, args, successCallback, errorCallback)
    }

    Component.onCompleted: {
        if (signalsEnabled)
            MockBus.register(this)
    }

    Component.onDestruction: MockBus.unregister(this)
}
