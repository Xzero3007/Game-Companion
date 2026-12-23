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
    { id: "none", name: "Nothing" },
    { id: "radio", name: "Radio" },
    { id: "streams", name: "TV" },
    { id: "sound", name: "Sound" },
    { id: "games", name: "Games" }
]
var ACTIONS = {
    poe2: [
        { id: "poe2.ring", name: "Ring round the mouse" },
        { id: "poe2.take", name: "Copied item into Craft", plugin: "poe2.craft" },
        { id: "poe2.sheets", name: "Sheets", plugin: "poe2.sheets" },
        { id: "poe2.price", name: "Price Check", plugin: "poe2.price" },
        { id: "poe2.craft", name: "Craft", plugin: "poe2.craft" },
        { id: "poe2.planner", name: "Planner", plugin: "poe2.planner" },
        { id: "poe2.waystones", name: "Waystones", plugin: "poe2.waystones" },
        { id: "poe2.session", name: "Session", plugin: "poe2.session" },
        { id: "poe2.reference", name: "Reference", plugin: "poe2.reference" },
        { id: "poe2.roadmap", name: "Roadmap", plugin: "poe2.roadmap" },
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

// Key 4 opens the ring too: KDE may still hold the person's Alt+X for what
// used to be the AION 2 map's shortcut. The same the other way round.
var DEFAULTS = {
    poe2: { "poe2-ring": "poe2.ring", "poe2-craft": "poe2.take", "poe2-sheets": "poe2.sheets", "map-overlay": "poe2.ring" },
    aion2: { "poe2-ring": "aion2.overlay", "map-overlay": "aion2.overlay" }
}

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
function actionsFor(game) { return (ACTIONS[game] || []).concat(COMMON) }

/// What a key does in a game: the choice, else (for a game without a module)
/// that for every other game, else the default.
function actionOf(kept, game, key) {
    var own = kept && kept[game] ? kept[game][key] : ""
    if (!own && !ACTIONS[game] && kept && kept.other) own = kept.other[key]
    if (own) {
        var list = actionsFor(game)
        for (var i = 0; i < list.length; i++) if (list[i].id === own) return own
    }
    return DEFAULTS[game] && DEFAULTS[game][key] ? DEFAULTS[game][key] : "none"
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

// The ring's parts (Settings → Shortcuts): all there are, and those that
// show until the person chooses.
var RING = [
    { id: "poe2.price", label: "Price", icon: "price" },
    { id: "poe2.craft", label: "Craft", icon: "craft" },
    { id: "poe2.planner", label: "Planner", icon: "tree" },
    { id: "poe2.waystones", label: "Waystones", icon: "waystone" },
    { id: "poe2.session", label: "Session", icon: "history" },
    { id: "poe2.roadmap", label: "Roadmap", icon: "map" },
    { id: "poe2.sheets", label: "Sheets", icon: "bookmark" },
    { id: "poe2.reference", label: "Refs", icon: "book" },
    { id: "poe2.filter", label: "Filter", icon: "eye" },
    { id: "radio", label: "Radio", icon: "radio" }
]
var RING_FIRST = ["poe2.price", "poe2.craft", "poe2.planner", "poe2.waystones", "poe2.session", "poe2.roadmap", "poe2.sheets", "radio"]
/// Fewer parts would not be a ring.
var RING_LEAST = 3

function ringChosen(ring) {
    if (!ring || ring.length === undefined) return RING_FIRST
    var out = []
    for (var i = 0; i < RING.length; i++) if (ring.indexOf(RING[i].id) >= 0) out.push(RING[i].id)
    return out.length >= RING_LEAST ? out : RING_FIRST
}
/// The choice with one part put in or taken out (kept as it is at the least).
function ringWith(ring, id) {
    var now = ringChosen(ring).slice()
    var at = now.indexOf(id)
    if (at < 0) now.push(id)
    else if (now.length > RING_LEAST) now.splice(at, 1)
    return now
}
