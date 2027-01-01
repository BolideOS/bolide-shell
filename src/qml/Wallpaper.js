.pragma library

var shellRoot = "file:///usr/share/bolide-shell/wallpapers/"
var launcherRoot = "file:///usr/share/bolide-launcher/wallpapers/"
var asteroidRoot = "file:///usr/share/asteroid-launcher/wallpapers/"
var solidPrefix = "solid:"
var pureBlack = solidPrefix + "#000000"

// Bundled wallpapers that were renamed. A saved selection under the old name
// is migrated to the new one instead of falling back to the default.
var renamedImages = {
    "full/009-xu-xin-celestial-promise.jpg": "full/009-celestial-promise.jpg"
}
// Pure black was a picture once; as a colour it needs no texture.
var blackImages = ["full/001-pure-black.jpg", "full/001-pure-black.qml"]

function renamedSource(value) {
    var roots = [shellRoot, launcherRoot, asteroidRoot]
    for (var i = 0; i < roots.length; ++i) {
        if (value.indexOf(roots[i]) === 0) {
            var name = value.substring(roots[i].length)
            if (blackImages.indexOf(name) !== -1)
                return pureBlack
            var renamed = renamedImages[name]
            return renamed ? roots[i] + renamed : value
        }
    }
    return value
}

// Drawn by the QML wallpapers, on the home screen and in the preview alike.
var sceneCenterColor = "#888888"
var sceneOuterColor = "#000000"

function defaultSource(root) {
    return (root || shellRoot) + "full/000-flatmesh.jpg"
}

function isSolid(source) {
    return /^solid:#[0-9a-fA-F]{6}$/.test(String(source || ""))
}

function isBundledImage(source, root) {
    var value = canonicalSource(source, root)
    return /\/full\/00[02]-(flatmesh|pulse-gradient)\.(jpg|qml)$/
        .test(value)
        || /\/full\/(003-prism-tide|004-solar-ember|005-polar-night|006-obsidian)\.jpg$/
            .test(value)
        || /\/full\/(007-astral-vanguard|008-celestial-ascension)\.jpg$/
            .test(value)
        || /\/full\/009-celestial-promise\.jpg$/.test(value)
        || /\/full\/(010-sword-mist|011-star-gate|012-lotus-tide|013-azure-serpent)\.jpg$/
            .test(value)
        || /\/full\/(014-summit-dawn|015-violet-storm|016-crimson-pagoda)\.jpg$/
            .test(value)
        || /\/full\/(017-ember-rings|018-frost-phoenix|019-spirit-sea)\.jpg$/
            .test(value)
        || /\/full\/(020-neon-dusk|021-graphite-waves|022-aurora)\.jpg$/.test(value)
}

function solidColor(source) {
    return isSolid(source) ? String(source).substring(solidPrefix.length) : "#000000"
}

function solidSource(color) {
    return /^#[0-9a-fA-F]{6}$/.test(String(color || ""))
        ? solidPrefix + String(color).toUpperCase()
        : pureBlack
}

function canonicalSource(source, root) {
    var value = renamedSource(String(source || ""))
    if (isSolid(value))
        return value
    if (value.length === 0)
        return defaultSource(root)

    var sourceRoots = [shellRoot, launcherRoot, asteroidRoot]
    var prefix = root || shellRoot
    for (var i = 0; i < sourceRoots.length; ++i) {
        if (value.indexOf(sourceRoots[i]) === 0)
            return prefix + value.substring(sourceRoots[i].length)
    }
    return value
}

function previewSource(source, root, size) {
    var value = canonicalSource(source, root)
    if (isSolid(value))
        return ""
    var marker = "full/"
    var sourceRoot = value.indexOf(shellRoot) === 0 ? shellRoot
        : value.indexOf(launcherRoot) === 0 ? launcherRoot
        : value.indexOf(asteroidRoot) === 0 ? asteroidRoot : ""
    var markerIndex = sourceRoot.length
    if (markerIndex < 0)
        return ""
    if (sourceRoot.length === 0)
        return value
    var name = value.substring(markerIndex + marker.length)
        .replace(/\.qml$|\.png$|\.jpe?g$|\.svg$/, "")
    return (root || shellRoot) + size + "/" + name + ".jpg"
}
