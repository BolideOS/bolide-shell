.pragma library

// What a button beside the power key can do. powerd keeps the choice per
// button and handles "screen" and "none" by itself; the rest is ours. An app
// is stored by its GlanceCatalog app id.
var defaultAction = "today"

function resolved(action) {
    return action ? String(action) : defaultAction
}

// powerd's GetButtons reply as [{code, action}], with the default filled in.
function parsed(json) {
    var list
    try {
        list = JSON.parse(json)
    } catch (error) {
        return []
    }
    return Array.isArray(list) ? list.map(function(button) {
        return { "code": button.code, "action": resolved(button.action) }
    }) : []
}
