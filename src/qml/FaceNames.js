.pragma library

// What the watchface picker calls a face. Other files are named after
// themselves: "026-aurora.qml" is "Aurora".
var names = {
    "000-default-digital": "Digital",
    "001-words-worte-palabras-mots": "Words",
    "002-analog-70s-classic": "70s Classic",
    "003-alternative-digital-2": "Digital 2",
    "004-alternative-scifi": "Sci-Fi",
    "005-analog-circle-shades": "Circle Shades",
    "006-analog-weather-satellite": "Weather Satellite",
    "007-digital-outfit": "Outfit",
    "008-numerals-duo-synth-neon-green": "Neon Green",
    "009-analog-scientific-v2": "Scientific",
    "010-analog-aviator": "Aviator",
    "011-bold-hour-bebas": "Bold Hour",
    "013-analog-nordic": "Nordic",
    "014-analog-50s-americana": "50s Americana",
    "015-funky-town-words": "Funky Town",
    "017-contemporary-digital-rings": "Digital Rings",
    "018-analog-move-to-be-active": "Move",
    "019-digital-msdos": "MS-DOS",
    "022-gshock-lcd": "G-Shock",
    "023-lowpower": "Low Power",
    "033-sunset-lcd": "Sunset LCD",
    "035-winter-lcd": "Winter LCD"
}

function label(fileName) {
    var stem = String(fileName).replace(/^.*\//, "").replace(/\.qml$/, "")
    if (names[stem])
        return names[stem]
    return stem.replace(/^\d+-/, "").split("-").map(function(word) {
        return word.charAt(0).toUpperCase() + word.slice(1)
    }).join(" ")
}
