.pragma library
// The game keys (MN, 2026-12-23): KDE binds a key to one action only, so
// four of the shortcuts have no action of their own. What each one does is
// chosen per game (Settings → Shortcuts) and looked up when it is pressed.
//
// The ids are those the shortcuts had when each did one thing: KDE keeps the
// person's keys under them. `kept` is Companion.gameKeys as an object:
// { game: { key id: action id } }, where a missing key takes the default.

var KEYS = [
    { id: "poe2-ring", name: "Game key 1" },
    { id: "poe2-craft", name: "Game key 2" },
    { id: "poe2-sheets", name: "Game key 3" },
    { id: "map-overlay", name: "Game key 4" }
]

// `plugin`: the action needs that plugin switched on.
var COMMON = [
    { id: "ring", name: "Ring round the mouse" },
    { id: "none", name: "Nothing" },
    { id: "radio", name: "Radio" },
    { id: "streams", name: "TV" },
    { id: "sound", name: "Sound" },
    { id: "games", name: "Games" }
]
var ACTIONS = {
    poe2: [
        { id: "poe2.take", name: "Copied item into Craft", plugin: "poe2.craft" },
        { id: "poe2.sheets", name: "Sheets", plugin: "poe2.sheets" },
        { id: "poe2.price", name: "Price Check", plugin: "poe2.price" },
        { id: "poe2.craft", name: "Craft", plugin: "poe2.craft" },
        { id: "poe2.planner", name: "Planner", plugin: "poe2.planner" },
        { id: "poe2.waystones", name: "Waystones", plugin: "poe2.waystones" },
        { id: "poe2.session", name: "Session", plugin: "poe2.session" },
        { id: "poe2.reference", name: "Reference", plugin: "poe2.reference" },
        { id: "poe2.roadmap", name: "Roadmap", plugin: "poe2.roadmap" },
        { id: "poe2.guide", name: "Guide", plugin: "poe2.guide" },
        { id: "poe2.filter", name: "Loot Filter", plugin: "poe2.filter" }
    ],
    aion2: [
        { id: "aion2.overlay", name: "Overlay map", plugin: "aion2.map" },
        { id: "aion2.map", name: "Map", plugin: "aion2.map" },
        { id: "aion2.dps", name: "DPS Meter", plugin: "aion2.dps" },
        { id: "aion2.market", name: "Market", plugin: "aion2.market" },
        { id: "aion2.characters", name: "Characters", plugin: "aion2.characters" },
        { id: "aion2.timers", name: "Schedule", plugin: "aion2.timers" },
        { id: "aion2.boss", name: "Boss", plugin: "aion2.boss" },
        { id: "aion2.loot", name: "Loot", plugin: "aion2.inventory" },
        { id: "aion2.armory", name: "Armory", plugin: "aion2.armory" }
    ]
}

// The ring's key is the same everywhere, on the desktop too (MN,
// 2026-12-23). Key 4 opens it as well, except in AION 2: KDE may still hold
// the person's Alt+X for what used to be the AION 2 map's shortcut.
var DEFAULTS = {
    poe2: { "poe2-craft": "poe2.take", "poe2-sheets": "poe2.sheets" },
    aion2: { "map-overlay": "aion2.overlay" }
}
var DEFAULT = { "poe2-ring": "ring", "map-overlay": "ring" }

function isGameKey(id) {
    for (var i = 0; i < KEYS.length; i++) if (KEYS[i].id === id) return true
    return false
}

/// Whose keys count: the module's id, else the running game's own id, else
/// "other" (also while no game runs).
function gameOf(known, running) {
    return ACTIONS[known] ? known : running ? running : "other"
}

/// What can be put on a key in a game.
function actionsFor(game) { return [COMMON[0]].concat(ACTIONS[game] || [], COMMON.slice(1)) }

/// What a key does in a game: the choice, else (for a game without a module)
/// that for every other game, else the default.
function actionOf(kept, game, key) {
    var own = kept && kept[game] ? kept[game][key] : ""
    if (!own && !ACTIONS[game] && kept && kept.other) own = kept.other[key]
    if (own) {
        var list = actionsFor(game)
        for (var i = 0; i < list.length; i++) if (list[i].id === own) return own
    }
    return DEFAULTS[game] && DEFAULTS[game][key] ? DEFAULTS[game][key] : DEFAULT[key] || "none"
}

/// The key that does `action` in a game, as KDE shows it ("Alt+X"); "" when
/// none does. `keys` is Companion.shortcuts as a list.
function keyFor(keys, kept, game, action) {
    for (var i = 0; i < KEYS.length; i++) {
        if (actionOf(kept, game, KEYS[i].id) !== action) continue
        for (var k = 0; k < keys.length; k++) if (keys[k].id === KEYS[i].id && keys[k].key) return keys[k].key
    }
    return ""
}

// The ring's parts, chosen per game like the keys: the game's own windows
// (the inner ring) and Game Companion's (the outer one, the only one without
// a game's module). `first: false` shows only once chosen.
var INSIDE = {
    poe2: [
        { id: "poe2.price", label: "Price", icon: "price" },
        { id: "poe2.craft", label: "Craft", icon: "craft" },
        { id: "poe2.planner", label: "Planner", icon: "tree" },
        { id: "poe2.waystones", label: "Waystones", icon: "waystone" },
        { id: "poe2.session", label: "Session", icon: "history" },
        { id: "poe2.roadmap", label: "Roadmap", icon: "map" },
        { id: "poe2.sheets", label: "Sheets", icon: "bookmark" },
        { id: "poe2.reference", label: "Refs", icon: "book" },
        { id: "poe2.guide", label: "Guide", icon: "info" },
        { id: "poe2.filter", label: "Filter", icon: "eye" }
    ],
    aion2: [
        { id: "aion2.dps", label: "DPS", icon: "dps" },
        { id: "aion2.map", label: "Map", icon: "map" },
        { id: "aion2.overlay", label: "Overlay", icon: "pin", first: false },
        { id: "aion2.market", label: "Market", icon: "market" },
        { id: "aion2.characters", label: "Chars", icon: "characters" },
        { id: "aion2.timers", label: "Schedule", icon: "schedule" },
        { id: "aion2.boss", label: "Boss", icon: "swords" },
        { id: "aion2.loot", label: "Loot", icon: "loot" },
        { id: "aion2.armory", label: "Armory", icon: "armory" }
    ]
}
var OUTSIDE = [
    { id: "games", label: "Games", icon: "games" },
    { id: "radio", label: "Radio", icon: "radio" },
    { id: "streams", label: "TV", icon: "tv" },
    { id: "sound", label: "Sound", icon: "equalizer" },
    { id: "brave", label: "Brave", icon: "browser" },
    { id: "legcord", label: "Legcord", icon: "headset" },
    { id: "lock", label: "Lock", icon: "lock" },
    { id: "settings", label: "Settings", icon: "settings" },
    { id: "hide", label: "Hub", icon: "hide" }
]
/// Fewer parts would not be a ring.
var RING_LEAST = 3

/// All parts a ring can have in a game: `which` is "inside" or "outside".
function ringAll(game, which) { return which === "inside" ? INSIDE[game] || [] : OUTSIDE }

/// The ids chosen for a ring (`kept[game]["ring-inside"]`: "a,b,c"), a game
/// without a module taking those of "other".
function ringChosen(kept, game, which) {
    var all = ringAll(game, which), key = "ring-" + which, out = [], i
    var own = kept && kept[game] ? kept[game][key] : ""
    if (!own && !ACTIONS[game] && kept && kept.other) own = kept.other[key]
    var ids = own ? own.split(",") : null
    for (i = 0; i < all.length; i++) if (ids ? ids.indexOf(all[i].id) >= 0 : all[i].first !== false) out.push(all[i].id)
    if (ids && out.length < Math.min(RING_LEAST, all.length)) return ringChosen(null, game, which)
    return out
}
/// The choice with one part put in or taken out (kept as it is at the least).
function ringWith(kept, game, which, id) {
    var now = ringChosen(kept, game, which)
    var at = now.indexOf(id)
    if (at < 0) now.push(id)
    else if (now.length > RING_LEAST) now.splice(at, 1)
    return now.join(",")
}
/// The plugin a part or action belongs to ("" for Game Companion's own).
function pluginOf(id) {
    if (id === "aion2.overlay") return "aion2.map"
    if (id === "aion2.loot") return "aion2.inventory"
    return id.indexOf(".") > 0 ? id : ""
}
