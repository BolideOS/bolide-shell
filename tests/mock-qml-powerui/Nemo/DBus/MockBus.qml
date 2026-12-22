pragma Singleton
import QtQuick 2.9

// Fake powerd for qmltestrunner. Every mock DBusInterface forwards its
// typedCall() here. A method with no handler fails with UnknownMethod,
// exactly what an older powerd that lacks the method answers over D-Bus.
//
//   MockBus.handle("GetBandSchedule", function(args) { return "{...}" })
//   MockBus.fail("GetBandSchedule", "org.freedesktop.DBus.Error.UnknownMethod")
//   MockBus.callsTo("SetBandSchedule")      // [{method, args}, ...]
//   MockBus.emitSignal("BandScheduleChanged")
QtObject {
    property var calls: []
    property var handlers: ({})
    property var interfaces: []

    function reset() {
        calls = []
        handlers = ({})
    }

    function handle(method, fn) {
        handlers[method] = {fn: fn}
    }

    function fail(method, error) {
        handlers[method] = {error: error}
    }

    function callsTo(method) {
        return calls.filter(function(call) { return call.method === method })
    }

    // The JSON string argument of a recorded SetBandSchedule-style call.
    function payloadOf(call) {
        return call.args.length > 0 ? call.args[0].value : undefined
    }

    function invoke(method, args, success, failure) {
        calls.push({method: method, args: args})
        var entry = handlers[method]
        if (!entry) {
            if (failure)
                failure("org.freedesktop.DBus.Error.UnknownMethod: " + method)
            return
        }
        if (entry.error !== undefined) {
            if (failure)
                failure(entry.error)
            return
        }
        var result = entry.fn(args)
        if (success)
            success(result)
    }

    function register(item) {
        interfaces.push(item)
    }

    function unregister(item) {
        interfaces = interfaces.filter(function(other) { return other !== item })
    }

    // Real Nemo.DBus calls the function named like the signal, with a
    // lower-case first letter, on every interface that enabled signals.
    function emitSignal(name) {
        var handlerName = name.charAt(0).toLowerCase() + name.slice(1)
        var args = Array.prototype.slice.call(arguments, 1)
        var targets = interfaces.slice()
        for (var i = 0; i < targets.length; i++) {
            if (typeof targets[i][handlerName] === "function")
                targets[i][handlerName].apply(targets[i], args)
        }
    }
}
