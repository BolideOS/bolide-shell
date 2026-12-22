pragma Singleton
import QtQuick 2.9

// QML property names cannot start with a capital letter, so the bus ids are
// an enum, which still reads DBus.SystemBus like the real Nemo.DBus.
QtObject {
    enum Bus { SystemBus, SessionBus }
}
