.pragma library

// The PoE 2 crafting helper's rules (MN, 2026-12-12; plan
// poe2-craft-plan.md in the project folder): an item copied in the game
// with Ctrl+Alt+C (the advanced copy, nothing is sent to the game), the
// pool of mods that can roll on its base at its item level (Path of
// Building's data, data/poe2/craft.json, tools/poe2-craft/build.py), the
// mods the person wants (a group and the worst tier still good enough),
// and which currency fits next. No Qt here: tested by
// tools/poe2-craft-test.js. Index loops only (Qt's JavaScript crashed in
// array iterators, 0.8.43).
//
// Odds: PoE 2's real spawn weights are not public (PoB's are 0 or 1), so
// every mod tier that can roll counts the same. The shares are estimates
// and the window says so.

// The currencies the steps name: their minimum modifier level (the PoE 2
// wiki, 2026-12: Greater/Perfect Transmutation and Augmentation 44/70,
// Regal, Exalted and Chaos 35/50).
var ORBS = {
    transmute: [["Orb of Transmutation", 0], ["Greater Orb of Transmutation", 44], ["Perfect Orb of Transmutation", 70]],
    augment: [["Orb of Augmentation", 0], ["Greater Orb of Augmentation", 44], ["Perfect Orb of Augmentation", 70]],
    regal: [["Regal Orb", 0], ["Greater Regal Orb", 35], ["Perfect Regal Orb", 50]],
    exalt: [["Exalted Orb", 0], ["Greater Exalted Orb", 35], ["Perfect Exalted Orb", 50]],
    chaos: [["Chaos Orb", 0], ["Greater Chaos Orb", 35], ["Perfect Chaos Orb", 50]]
}

// The filter chips: the mods' tags that each one shows.
var CHIPS = [
    { key: "life", label: "LIFE", tags: ["life"] },
    { key: "defences", label: "DEFENCE", tags: ["defences", "armour", "evasion", "energy_shield"] },
    { key: "attack", label: "ATTACK", tags: ["attack", "damage", "speed", "critical", "physical"] },
    { key: "resist", label: "RESIST", tags: ["resistance"] },
    { key: "attribute", label: "ATTRIBUTE", tags: ["attribute"] },
    { key: "caster", label: "CASTER", tags: ["caster", "mana", "gem"] }
]

function chipHas(chip, tags) {
    var c = null
    for (var i = 0; i < CHIPS.length; i++) if (CHIPS[i].key === chip) c = CHIPS[i]
    if (!c) return true
    for (var j = 0; j < tags.length; j++) if (c.tags.indexOf(tags[j]) >= 0) return true
    return false
}

// ---------------------------------------------------------------- the item

// A line as a shape: numbers and the game's "12(10-14)" or PoB's "(10-14)"
// become "#", so the item's line and the pool's line can be compared.
function shape(line) {
    return String(line)
        .replace(/[+-]?\d+(?:\.\d+)?\((?:[+-]?\d+(?:\.\d+)?)(?:[-–](?:[+-]?\d+(?:\.\d+)?))?\)/g, "#")
        .replace(/[+-]?\((?:[+-]?\d+(?:\.\d+)?)[-–](?:[+-]?\d+(?:\.\d+)?)\)/g, "#")
        .replace(/[+-]?\d+(?:\.\d+)?/g, "#")
        .replace(/\s+/g, " ")
        .trim()
        .toLowerCase()
}

// The ranges written in brackets on an item's line ("12(10-14)" → "10-14").
function rangesOf(line) {
    var out = []
    var re = /\d\((-?\d+(?:\.\d+)?)(?:[-–](-?\d+(?:\.\d+)?))?\)/g
    var m
    while ((m = re.exec(String(line))) !== null) out.push(m[1] + "-" + (m[2] === undefined ? m[1] : m[2]))
    return out
}

// The ranges of a pool line ("+(10-14) to …" → ["10-14"], "+5 to …" → ["5-5"]).
function poolRanges(line) {
    var out = []
    var re = /\((-?\d+(?:\.\d+)?)[-–](-?\d+(?:\.\d+)?)\)|(-?\d+(?:\.\d+)?)/g
    var m
    while ((m = re.exec(String(line))) !== null) out.push(m[3] !== undefined ? m[3].replace(/^-/, "") + "-" + m[3].replace(/^-/, "") : m[1] + "-" + m[2])
    return out
}

// The base among the known ones named in a magic item's name: the longest.
function baseIn(name, bases) {
    var best = ""
    for (var b in bases) if (b.length > best.length && name.indexOf(b) >= 0) best = b
    return best
}

/// Reads an item copied in the game (English). With the advanced copy
/// (Ctrl+Alt+C) the mods come with their headers; without it `advanced`
/// is false and no mods are known.
function parseItem(text, bases) {
    var t = String(text || "").replace(/\r/g, "")
    var lines = t.split("\n")
    if (lines.length < 3 || lines[0].indexOf("Item Class: ") !== 0) return { error: "not_an_item" }
    var item = {
        cls: lines[0].slice("Item Class: ".length).trim(),
        rarity: "", name: "", base: "", ilvl: 0,
        corrupted: false, unidentified: false, advanced: false, mods: []
    }
    var i = 1
    if (lines[i].indexOf("Rarity: ") === 0) { item.rarity = lines[i].slice(8).trim(); i++ }
    var names = []
    while (i < lines.length && lines[i] !== "--------") { if (lines[i].trim()) names.push(lines[i].trim()); i++ }
    item.name = names[0] || ""
    if (item.rarity === "Magic") item.base = baseIn(item.name, bases || {}) || item.name
    else item.base = names.length > 1 ? names[names.length - 1] : names[0] || ""
    var row = null
    for (; i < lines.length; i++) {
        var l = lines[i].trim()
        if (!l || l === "--------") { if (l === "--------") row = null; continue }
        var lv = /^Item Level: (\d+)/.exec(l)
        if (lv) { item.ilvl = Number(lv[1]); continue }
        if (l === "Corrupted") { item.corrupted = true; continue }
        if (l === "Unidentified") { item.unidentified = true; continue }
        var h = /^\{ *(.*?)(Prefix|Suffix) Modifier(?: "([^"]*)")?(?: \((?:Tier|Rank): *(\d+)\))?/.exec(l)
        if (h) {
            item.advanced = true
            row = { t: h[2] === "Prefix" ? "p" : "s", affix: h[3] || "", tier: h[4] ? Number(h[4]) : null,
                    fractured: /fractured/i.test(h[1]), desecrated: /desecrated/i.test(h[1]), lines: [] }
            item.mods.push(row)
            continue
        }
        if (/^\{/.test(l)) { item.advanced = true; row = null; continue }
        if (row) row.lines.push(l.replace(/ \((?:fractured|desecrated|crafted)\)$/i, ""))
    }
    if (!item.base) return { error: "not_an_item" }
    return item
}

// ---------------------------------------------------------------- the pool

// Whether a mod can roll on a base with these tags: the first of its
// weight keys the base has decides (as the game does).
function rollsOn(mod, tags) {
    for (var i = 0; i < mod.w.length; i++) if (tags.indexOf(mod.w[i][0]) >= 0) return mod.w[i][1] > 0
    return false
}

/// The mods that can roll on a base, in groups with their tiers (T1 the
/// best), and which tiers its item level reaches. null if the base is not
/// known.
function pool(data, baseName, ilvl) {
    var b = data && data.bases ? data.bases[baseName] : null
    if (!b) return null
    var tags = b[2]
    var byKey = {}
    var order = []
    for (var i = 0; i < data.mods.length; i++) {
        var m = data.mods[i]
        if (!rollsOn(m, tags)) continue
        var key = m.t + ":" + m.g
        var g = byKey[key]
        if (!g) {
            g = { key: key, t: m.t, group: m.g, tags: [], tiers: [] }
            byKey[key] = g
            order.push(key)
        }
        g.tiers.push({ id: m.id, affix: m.a, level: m.l, lines: m.x })
        for (var k = 0; k < m.k.length; k++) if (g.tags.indexOf(m.k[k]) < 0) g.tags.push(m.k[k])
    }
    var out = { base: baseName, cls: b[0], sub: b[1], ilvl: ilvl, groups: [] }
    for (var n = 0; n < order.length; n++) {
        var gr = byKey[order[n]]
        gr.tiers.sort(function (x, y) { return y.level - x.level })
        gr.reach = 0
        for (var j = 0; j < gr.tiers.length; j++) {
            gr.tiers[j].tier = j + 1
            if (gr.tiers[j].level <= ilvl) gr.reach++
        }
        // The best tier this item level reaches (T1 if it reaches all).
        gr.top = gr.tiers.length - gr.reach + 1
        out.groups.push(gr)
    }
    out.groups.sort(function (x, y) { return x.t === y.t ? 0 : x.t === "p" ? -1 : 1 })
    return out
}

/// The pool group and tier of each of the item's mods: by the shape of
/// its lines, then the ranges in brackets, then the tier the game wrote,
/// then the affix name.
function matchMods(p, item) {
    var out = []
    for (var i = 0; i < item.mods.length; i++) {
        var m = item.mods[i]
        var shapes = []
        var ranges = []
        for (var k = 0; k < m.lines.length; k++) { shapes.push(shape(m.lines[k])); ranges = ranges.concat(rangesOf(m.lines[k])) }
        var found = null
        for (var g = 0; g < p.groups.length && !found; g++) {
            var gr = p.groups[g]
            if (gr.t !== m.t) continue
            var same = gr.tiers[0].lines.length === shapes.length
            for (var s = 0; same && s < shapes.length; s++) if (shape(gr.tiers[0].lines[s]) !== shapes[s]) same = false
            if (!same) continue
            var tier = null
            if (ranges.length) {
                for (var t = 0; t < gr.tiers.length && !tier; t++) {
                    var pr = []
                    for (var q = 0; q < gr.tiers[t].lines.length; q++) pr = pr.concat(poolRanges(gr.tiers[t].lines[q]))
                    if (pr.join("|") === ranges.join("|")) tier = gr.tiers[t]
                }
            }
            if (!tier && m.tier !== null && m.tier >= 1 && m.tier <= gr.tiers.length) tier = gr.tiers[m.tier - 1]
            if (!tier) for (var a = 0; a < gr.tiers.length && !tier; a++) if (m.affix && gr.tiers[a].affix === m.affix) tier = gr.tiers[a]
            found = { key: gr.key, tier: tier ? tier.tier : m.tier, mod: m }
        }
        out.push(found || { key: "", tier: m.tier, mod: m })
    }
    return out
}

// ---------------------------------------------------------------- the state

/// How many prefixes and suffixes the item may have.
function slotsOf(item, cls) {
    if (item.rarity === "Magic") return 1
    if (item.rarity === "Rare") return /jewel/i.test(cls || item.cls) ? 2 : 3
    return 0
}

/// What the window shows: each group with its status (has: on the item,
/// locked; want: chosen; open; out: the item level reaches no tier), the
/// sides' slots and the target. `wants` maps a group key to the worst
/// tier still good enough (0: any tier). `fits` (optional, from the build
/// planner later; MN, 2026-12-12) maps a group key ("p:IncreasedLife",
/// PoB's mod group) to { score: 0..1, why: text }: shown on the row.
function state(p, item, wants, fits) {
    wants = wants || {}
    fits = fits || {}
    var got = matchMods(p, item)
    var on = {}
    var unknown = []
    for (var i = 0; i < got.length; i++) {
        if (got[i].key) on[got[i].key] = got[i]
        else unknown.push(got[i].mod)
    }
    var max = slotsOf(item, p.cls)
    var used = { p: 0, s: 0 }
    for (var u = 0; u < item.mods.length; u++) used[item.mods[u].t]++
    var rows = []
    var target = { p: { want: 0, done: 0 }, s: { want: 0, done: 0 } }
    for (var g = 0; g < p.groups.length; g++) {
        var gr = p.groups[g]
        var has = on[gr.key]
        var w = Object.prototype.hasOwnProperty.call(wants, gr.key) ? Number(wants[gr.key]) || 0 : -1
        var row = {
            key: gr.key, t: gr.t, group: gr.group, tags: gr.tags, tiers: gr.tiers.length,
            top: gr.top, reach: gr.reach, best: gr.reach > 0 ? gr.tiers[gr.top - 1] : gr.tiers[gr.tiers.length - 1],
            status: has ? "has" : w >= 0 ? "want" : gr.reach > 0 ? "open" : "out",
            hasTier: has ? has.tier : null, hasLines: has ? has.mod.lines : null,
            min: w >= 0 ? w : null, minTier: w > 0 ? gr.tiers[Math.min(w, gr.tiers.length) - 1] : null,
            fit: Object.prototype.hasOwnProperty.call(fits, gr.key) ? fits[gr.key] : null
        }
        rows.push(row)
        if (w >= 0) {
            target[gr.t].want++
            if (has && (w === 0 || (has.tier !== null && has.tier <= w))) target[gr.t].done++
        }
    }
    return {
        rows: rows, unknown: unknown, max: max, used: used,
        free: { p: Math.max(0, max - used.p), s: Math.max(0, max - used.s) },
        target: target,
        reached: target.p.want + target.s.want > 0 && target.p.done === target.p.want && target.s.done === target.s.want
    }
}

// ---------------------------------------------------------------- the steps

// The tiers one roll may give on the sides in `sides`, with the currency's
// minimum level (a group whose reachable tiers are all below it keeps its
// best one), and how many of them are wanted.
function rollShare(p, st, sides, minLevel) {
    var all = 0, good = 0
    for (var r = 0; r < st.rows.length; r++) {
        var row = st.rows[r]
        if (sides.indexOf(row.t) < 0 || row.status === "has" || row.reach === 0) continue
        var gr = null
        for (var g = 0; g < p.groups.length; g++) if (p.groups[g].key === row.key) gr = p.groups[g]
        var tiers = []
        for (var t = gr.top - 1; t < gr.tiers.length; t++) if (gr.tiers[t].level >= minLevel) tiers.push(gr.tiers[t])
        if (tiers.length === 0) tiers.push(gr.tiers[gr.top - 1])
        all += tiers.length
        if (row.status !== "want") continue
        for (var k = 0; k < tiers.length; k++) if (row.min === 0 || tiers[k].tier <= row.min) good++
    }
    return all > 0 ? good / all : 0
}

// The sides where a roll can land now.
function freeSides(st) {
    var out = []
    if (st.free.p > 0) out.push("p")
    if (st.free.s > 0) out.push("s")
    return out
}

// The sides with a wanted group not yet on the item.
function neededSides(st) {
    var out = []
    for (var r = 0; r < st.rows.length; r++) if (st.rows[r].status === "want" && out.indexOf(st.rows[r].t) < 0) out.push(st.rows[r].t)
    return out
}

/// The currencies that fit now, best first: each with its name, what it
/// does here, the share of rolls that hit the target (null if not
/// counted) and its price in exalted orbs (null if not known). `priceOf`
/// gives a currency's price in ex by its name.
function steps(p, item, st, priceOf) {
    var out = []
    var price = function (name) { var v = priceOf ? priceOf(name) : null; return typeof v === "number" && v > 0 ? v : null }
    if (item.corrupted) return [{ name: "", note: "Corrupted: currency cannot change this item any more.", share: null, price: null }]
    if (item.unidentified) return [{ name: "", note: "Identify the item first (Scroll of Wisdom).", share: null, price: null }]
    if (!item.advanced && item.rarity !== "Normal") return [{ name: "", note: "Copy with Ctrl+Alt+C to see the item's mods.", share: null, price: null }]
    var needed = neededSides(st)
    if (st.reached) return [{ name: "", note: "Target reached: every wanted mod is on the item.", share: null, price: null, done: true }]
    if (needed.length === 0) return [{ name: "", note: "Click the mods you want in the pool.", share: null, price: null }]
    var free = freeSides(st)
    var hit = []
    for (var i = 0; i < free.length; i++) if (needed.indexOf(free[i]) >= 0) hit.push(free[i])
    var family = function (kind, what, sides) {
        var list = ORBS[kind]
        for (var k = 0; k < list.length; k++) {
            var share = rollShare(p, st, sides, list[k][1])
            out.push({ name: list[k][0], note: what + (list[k][1] ? " Mods of level " + list[k][1] + "+ only." : ""), share: share, price: price(list[k][0]) })
        }
    }
    var sideNames = function (sides) { return sides.length === 2 ? "a prefix or a suffix" : sides[0] === "p" ? "a prefix" : "a suffix" }
    if (item.rarity === "Normal") {
        family("transmute", "Makes it Magic with one mod.", ["p", "s"])
        out.push({ name: "Orb of Alchemy", note: "Makes it Rare with four mods at once.", share: null, price: price("Orb of Alchemy") })
    } else if (item.rarity === "Magic") {
        if (free.length) family("augment", "Adds one mod: " + sideNames(free) + " fits.", free)
        var after = []
        if (st.used.p < 3) after.push("p")
        if (st.used.s < 3) after.push("s")
        family("regal", "Makes it Rare and adds one mod: " + sideNames(after) + ".", after)
    } else if (item.rarity === "Rare") {
        if (free.length) family("exalt", "Adds one mod: only " + sideNames(free) + " fits.", free)
        // A side full of mods that the target still needs: one must go.
        var blocked = []
        for (var n = 0; n < needed.length; n++) if (free.indexOf(needed[n]) < 0) blocked.push(needed[n])
        var total = st.used.p + st.used.s
        if (blocked.length && total > 0) {
            var onSide = 0
            for (var b = 0; b < blocked.length; b++) onSide += st.used[blocked[b]]
            out.push({ name: "Orb of Annulment", note: "Removes one of the " + total + " mods at random; " + onSide + " of them free " + sideNames(blocked) + " slot.", share: onSide / total, price: price("Orb of Annulment"), annul: true })
        }
        if (total > 0) {
            var list = ORBS.chaos
            for (var c = 0; c < list.length; c++) {
                // The removed mod's side (by its share of the mods) gets room,
                // then one mod rolls on a side with room.
                var sum = 0
                var sides = ["p", "s"]
                for (var s = 0; s < sides.length; s++) {
                    if (st.used[sides[s]] === 0) continue
                    var room = free.slice()
                    if (room.indexOf(sides[s]) < 0) room.push(sides[s])
                    sum += (st.used[sides[s]] / total) * rollShare(p, st, room, list[c][1])
                }
                out.push({ name: list[c][0], note: "Swaps one random mod for a new one." + (list[c][1] ? " New mods of level " + list[c][1] + "+." : ""), share: Math.min(1, sum), price: price(list[c][0]) })
            }
        }
    }
    // Best first: the lowest cost per hit where prices are known, else the highest share.
    out.sort(function (x, y) {
        var cx = x.share && x.price ? x.price / x.share : null
        var cy = y.share && y.price ? y.price / y.share : null
        if (cx !== null && cy !== null) return cx - cy
        if (cx !== null) return -1
        if (cy !== null) return 1
        return (y.share || 0) - (x.share || 0)
    })
    var kept = []
    for (var o = 0; o < out.length; o++) if (out[o].share === null || out[o].share > 0) kept.push(out[o])
    if (kept.length && kept[0].share) kept[0].best = true
    return kept
}

/// "12 %", "< 1 %".
function percent(share) {
    if (share === null || share === undefined) return ""
    var v = share * 100
    if (v > 0 && v < 1) return "< 1 %"
    return Math.round(v) + " %"
}
