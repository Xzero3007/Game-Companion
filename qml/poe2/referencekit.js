.pragma library

// The PoE 2 Reference window's rules (MN, 2026-12-23, after 9SKY Overlay's
// Well of Souls, Instilling and Rune rewards): the abyssal lords' mods per
// item class (data/poe2/craft.json), the passives an amulet can be
// instilled with (data/poe2/reference.json) and the runes and soul cores
// with their worth. No Qt here: tested by tools/poe2-reference-test.js.

var LORDS = [
    { id: "Ulaman", omen: "Omen of the Sovereign" },
    { id: "Amanamu", omen: "Omen of the Liege" },
    { id: "Kurgal", omen: "Omen of the Blackblooded" }
]

// The item classes: the data's name, the chip's, the game's (as a copied
// item says it: the planner finds the slot by it).
var CLASSES = [
    ["Ring", "Ring", "Rings"], ["Amulet", "Amulet", "Amulets"], ["Belt", "Belt", "Belts"],
    ["Helmet", "Helmet", "Helmets"], ["Body Armour", "Body armour", "Body Armours"], ["Gloves", "Gloves", "Gloves"], ["Boots", "Boots", "Boots"],
    ["Shield", "Shield", "Shields"], ["Focus", "Focus", "Foci"], ["Quiver", "Quiver", "Quivers"],
    ["Bow", "Bow", "Bows"], ["Crossbow", "Crossbow", "Crossbows"], ["Spear", "Spear", "Spears"], ["Claw", "Claw", "Claws"], ["Dagger", "Dagger", "Daggers"],
    ["One Hand Mace", "Mace, one hand", "One Hand Maces"], ["Two Hand Mace", "Mace, two hands", "Two Hand Maces"],
    ["One Hand Sword", "Sword, one hand", "One Hand Swords"], ["Two Hand Sword", "Sword, two hands", "Two Hand Swords"],
    ["One Hand Axe", "Axe, one hand", "One Hand Axes"], ["Two Hand Axe", "Axe, two hands", "Two Hand Axes"],
    ["Quarterstaff", "Quarterstaff", "Quarterstaves"], ["Flail", "Flail", "Flails"], ["Trap", "Trap", "Traps"], ["Talisman", "Talisman", "Talismans"],
    ["Wand", "Wand", "Wands"], ["Sceptre", "Sceptre", "Sceptres"], ["Staff", "Staff", "Staves"], ["Jewel", "Jewel", "Jewels"]
]

/// The class a copied item is of ("Item Class: Rings" -> "Ring"), or "".
function classOf(copied) {
    var m = /^Item Class: (.+)$/m.exec(String(copied || ""))
    if (!m) return ""
    var name = m[1].trim()
    if (name === "Bucklers") return "Shield"
    for (var i = 0; i < CLASSES.length; i++) if (CLASSES[i][2] === name) return CLASSES[i][0]
    return ""
}
function gameClass(id) {
    for (var i = 0; i < CLASSES.length; i++) if (CLASSES[i][0] === id) return CLASSES[i][2]
    return id
}
function classLabel(id) {
    for (var i = 0; i < CLASSES.length; i++) if (CLASSES[i][0] === id) return CLASSES[i][1]
    return id
}

function isOf(base, id) {
    if (id === "Quarterstaff") return base[0] === "Staff" && base[1] === "Warstaff"
    if (id === "Staff") return base[0] === "Staff" && base[1] !== "Warstaff"
    return base[0] === id
}
function rolls(mod, tags) {
    for (var i = 0; i < mod.w.length; i++) if (tags.indexOf(mod.w[i][0]) >= 0) return mod.w[i][1] > 0
    return false
}

/// The classes that a lord has mods for.
function classes(craft) {
    var out = []
    for (var i = 0; i < CLASSES.length; i++) {
        var w = wells(craft, CLASSES[i][0])
        var n = 0
        for (var k = 0; k < w.length; k++) n += w[k].mods.length
        if (n > 0) out.push(CLASSES[i][0])
    }
    return out
}

/// What the Well of Souls can offer for a class: per lord his mods,
/// prefixes first ({ id, side, lines, part }); `part` names the kinds of
/// armour a mod is only for ("Armour, Evasion"), "" when any piece has it.
function wells(craft, cls) {
    var kinds = {}   // sub kind -> list of tag lists
    var names = []
    for (var b in (craft && craft.bases) || {}) {
        var base = craft.bases[b]
        if (!isOf(base, cls) || base[2].indexOf("not_for_sale") >= 0 && cls !== "Jewel" && cls !== "Ring") continue
        var sub = cls === "Staff" || cls === "Jewel" ? "" : base[1]
        if (!kinds[sub]) { kinds[sub] = []; names.push(sub) }
        kinds[sub].push(base[2])
    }
    // The plain kinds before the mixed ones.
    names.sort(function (x, y) { return x.split("/").length - y.split("/").length || (x < y ? -1 : x > y ? 1 : 0) })
    var all = (craft && craft.desecrated) || []
    var out = []
    for (var l = 0; l < LORDS.length; l++) {
        var pre = [], suf = []
        for (var i = 0; i < all.length; i++) {
            var m = all[i]
            if (m.d !== LORDS[l].id) continue
            var on = []
            for (var n = 0; n < names.length; n++) {
                var list = kinds[names[n]]
                for (var t = 0; t < list.length; t++) if (rolls(m, list[t])) { on.push(names[n]); break }
            }
            if (on.length === 0) continue
            var part = on.length === names.length ? "" : on.filter(function (x) { return x && x.indexOf("/") < 0 }).join(", ") || on.filter(function (x) { return x }).join(", ")
            ;(m.t === "p" ? pre : suf).push({ id: m.id, side: m.t === "p" ? "prefix" : "suffix", lines: m.x, part: part })
        }
        out.push({ lord: LORDS[l].id, omen: LORDS[l].omen, mods: pre.concat(suf) })
    }
    return out
}

function has(text, words) {
    for (var i = 0; i < words.length; i++) if (text.indexOf(words[i]) < 0) return false
    return true
}
function wordsOf(query) { return String(query || "").toLowerCase().split(/\s+/).filter(function (w) { return w }) }

/// The short word of an emotion ("Concentrated Liquid Fear" -> "Fear").
function emotionShort(name) { return String(name || "").split(" ").pop() }

/// The passives found: by words of their name or lines, and (with `own`,
/// a list of emotion numbers) only those whose three emotions are owned.
/// `gains` ({ name: number }) sorts the best for the build first.
function notables(data, query, own, gains, most) {
    var words = wordsOf(query)
    var found = []
    var list = (data && data.notables) || []
    for (var i = 0; i < list.length; i++) {
        var n = list[i]
        var name = n.n.toLowerCase()
        var where = 0
        if (words.length) {
            var text = (n.n + " " + n.x.join(" ")).toLowerCase()
            if (!has(text, words)) continue
            where = has(name, words) ? 0 : 1
        }
        var missing = 0
        if (own && own.length) {
            var left = own.slice()
            for (var e = 0; e < 3; e++) { var at = left.indexOf(n.e[e]); if (at < 0) missing++; else left.splice(at, 1) }
            // Fewer than three picked: those that use all the picked ones.
            if (own.length < 3 ? left.length > 0 : missing > 0) continue
        }
        var gain = gains ? gains[n.n] : 0
        if (gains && !(gain > 0)) continue
        found.push({ n: n.n, x: n.x, e: n.e, gain: gain || 0, at: i, where: where })
    }
    found.sort(function (a, b) { return b.gain - a.gain || a.where - b.where || (a.n < b.n ? -1 : a.n > b.n ? 1 : a.at - b.at) })
    return { total: found.length, list: found.slice(0, most || 60) }
}

/// What three emotions cost together, in divines (null when one is unknown).
function emotionCost(data, e, prices) {
    if (!prices) return null
    var sum = 0
    for (var i = 0; i < e.length; i++) {
        var p = prices[data.emotions[e[i]]]
        if (!p) return null
        sum += p.divine
    }
    return sum
}

/// One number out of the engine's changes: what counts for "best for my
/// build". Damage and effective HP in percent, both alike.
function score(delta, dps, ehp) {
    if (!delta) return 0
    return (dps > 0 ? (delta.dps || 0) / dps * 100 : 0) + (ehp > 0 ? (delta.TotalEHP || 0) / ehp * 100 : 0)
}

/// The runes, soul cores and idols a few letters name. Words separated by
/// commas are looked for one by one ("seske, vision"): what a remnant
/// offers. Each { name, kind, on: [slot], lines, price }; the dearest first.
function runes(craft, query, prices, most) {
    var parts = String(query || "").split(",").map(function (p) { return wordsOf(p) }).filter(function (p) { return p.length })
    var list = (craft && craft.sockets) || []
    var out = []
    for (var i = 0; i < list.length; i++) {
        var s = list[i]
        var name = s.n.toLowerCase()
        var hit = parts.length === 0
        for (var p = 0; p < parts.length && !hit; p++) hit = has(name, parts[p])
        if (!hit) continue
        var on = [], lines = []
        for (var k in s.s) { on.push(k); for (var x = 0; x < s.s[k].x.length; x++) if (lines.indexOf(k + ": " + s.s[k].x[x]) < 0) lines.push(k + ": " + s.s[k].x[x]) }
        var price = prices ? prices[s.n] || null : null
        out.push({ name: s.n, kind: s.y === "SoulCore" ? "Soul core" : s.y === "Rune" ? "Rune" : s.y === "Idol" ? "Idol" : "Augment", on: on, lines: lines, price: price, div: price ? price.divine : -1 })
    }
    out.sort(function (a, b) { return b.div - a.div || (a.name < b.name ? -1 : 1) })
    return { total: out.length, list: out.slice(0, most || 40) }
}
