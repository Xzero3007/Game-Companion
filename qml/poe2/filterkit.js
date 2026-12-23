.pragma library

// The PoE 2 loot filter helper's small rules (MN, 2026-12-23): the copied
// item as the filter sees it, and a rule to start from. The filter itself
// is read and written by src/poe2_filter.rs. Tested by
// tools/poe2-filter-test.js.

function number(text, re) { var m = re.exec(text); return m ? Number(m[1]) : 0 }

/// `parsed` is the crafting helper's reading of the copied text (its base
/// also for magic items), `text` the copy itself.
function item(text, parsed) {
    var t = String(text || "").replace(/\r/g, "")
    var base = String(parsed.base || "").replace(/^Superior /, "")
    var sockets = /^Sockets: (.*)$/m.exec(t)
    return {
        "class": parsed.cls, base: base, rarity: parsed.rarity, name: parsed.name || base,
        level: parsed.ilvl || 0,
        quality: number(t, /^Quality(?: \([^)]*\))?: \+(\d+)%/m),
        sockets: sockets ? sockets[1].split(/\s+/).filter(function (s) { return s }).length : 0,
        stack: Number((/^Stack Size: ([\d.,]+)\//m.exec(t) || ["", "1"])[1].replace(/[.,]/g, "")) || 1,
        tier: number(t, /\(Tier (\d+)\)/) || number(t, /^Waystone Tier: (\d+)/m),
        gem: parsed.cls.indexOf("Gem") >= 0 ? number(t, /^Level: (\d+)/m) : 0,
        corrupted: parsed.corrupted === true
    }
}

/// Whether an item has a rarity a rule can ask for.
function hasRarity(it) { return ["Normal", "Magic", "Rare", "Unique"].indexOf(it.rarity) >= 0 }

var GAME = { Normal: "#c8c8c8", Magic: "#8888ff", Rare: "#ffff77", Unique: "#af6025" }
function ink(it) { return GAME[it.rarity] || "#aa9e82" }

/// The rule the window opens with: big and bright when nothing is said
/// yet, else what the filter does now.
function start(it, now) {
    var look = now && now.own ? JSON.parse(JSON.stringify(now.look)) : { show: true, size: 45, text: "#111111", ground: it.rarity === "Unique" ? "#e08a4a" : it.rarity === "Magic" ? "#a9a9ff" : it.rarity === "Rare" ? "#f5e663" : "#e6e2d4", border: "#ffffff", sound: 0, file: "", icon: "", beam: "" }
    return { whole: false, rarity: it.rarity, look: look }
}
function rule(it, pick) {
    return { base: pick.whole ? "" : it.base, "class": it["class"], rarity: hasRarity(it) ? it.rarity : "", look: pick.look }
}

/// "all rare gloves", "only this base".
function scopeWord(it) { return "All " + (hasRarity(it) ? it.rarity.toLowerCase() + " " : "") + String(it["class"]).toLowerCase() }

/// The colours to pick from (the game's own look first).
var GROUNDS = ["#f5e663", "#e0a526", "#d6453d", "#9b6be8", "#4fa8ff", "#5fbf6a", "#ffffff", "#141414"]
var TEXTS = ["#111111", "#ffffff", "#ffff77", "#8888ff", "#af6025", "#d6453d"]
/// The map icon's words in the filter, and what they are called.
var ICONS = [["", "None"], ["0 Yellow Star", "Star"], ["0 Red Diamond", "Diamond"], ["0 Cyan Circle", "Circle"], ["0 Green Triangle", "Triangle"], ["0 Purple Hexagon", "Hexagon"]]
var BEAMS = [["", "None"], ["Yellow", "Yellow"], ["Red", "Red"], ["Blue", "Blue"], ["Green", "Green"], ["Purple", "Purple"], ["White", "White"]]
function word(list, value) {
    for (var i = 0; i < list.length; i++) if (list[i][0] === value) return list[i][1]
    return value
}
function after(list, value) {
    for (var i = 0; i < list.length; i++) if (list[i][0] === value) return list[(i + 1) % list.length][0]
    return list[0][0]
}

/// Qt's form of the filter's colour ("#rrggbbaa" → "#aarrggbb").
function qt(hex) { return hex && hex.length === 9 ? "#" + hex.slice(7) + hex.slice(1, 7) : hex || "transparent" }

/// "Shown, big", "Hidden".
function sizeWord(look) { return !look.show ? "Hidden" : look.size >= 42 ? "Shown, big" : look.size >= 34 ? "Shown" : "Shown, small" }
