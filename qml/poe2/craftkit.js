.pragma library

// The PoE 2 crafting helper's rules (MN, 2026-12-12; plan
// poe2-craft-plan.md in the project folder): an item copied in the game
// with Ctrl+Alt+C (the advanced copy, nothing is sent to the game), the
// pool of mods that can roll on its base at its item level (Path of
// Building's data, data/poe2/craft.json, tools/poe2-craft/build.py), the
// mods the person wants (a group and the worst tier still good enough),
// and the way there in plain steps (MN, 2026-12-12: "it must help and make
// crafting easier"): a verdict on the start, what to use now and why,
// essences, omens and desecration (with the Abyssal Lords' mods), and what
// changed since the last copy. No Qt here: tested by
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

// Where a pool row's mod comes from (MN, 2026-12-27, the MOD POOL's "COMES
// BY" row): "des" desecration (the Abyssal Lords' or a desecrated one on
// the item), "blood" a Bloodmark, "ess" an essence (also or only), "roll".
var SOURCES = [
    { key: "roll", label: "ROLLS", color: "#8a8794" },
    { key: "ess", label: "ESSENCE", color: "#4fa8ff" },
    { key: "des", label: "DESECRATION", color: "#7fdc9a" },
    { key: "blood", label: "BLOODMARK", color: "#e0524a" },
    // MN, 2026-12-27: the alloys (Verisium), a crafted mod per item class.
    { key: "alloy", label: "ALLOY", color: "#c9d3e3" }
]
function sourceOf(row) {
    if (row.lord || row.hasDesecrated) return "des"
    if (row.blood) return "blood"
    if (row.alloy) return "alloy"
    if (row.ess) return "ess"
    return "roll"
}
function sourceColor(key) { for (var i = 0; i < SOURCES.length; i++) if (SOURCES[i].key === key) return SOURCES[i].color; return "" }
/// The implicits a Vaal Orb may give this base (it corrupts the item).
function corruptionsOf(data, baseName) {
    var b = data && data.bases ? data.bases[baseName] : null
    if (!b || !data.corrupted) return []
    var out = [], seen = {}
    for (var i = 0; i < data.corrupted.length; i++) {
        var m = data.corrupted[i]
        if (!rollsOn(m, b[2]) || seen[m.g]) continue
        seen[m.g] = true
        out.push({ group: m.g, lines: m.x, level: m.l })
    }
    return out
}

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
    // The game in another language ("Gegenstandsklasse: …"): the mod data is English only.
    if (lines.length >= 3 && lines[0].indexOf("Item Class: ") !== 0 && /^[^\s:][^:]{2,40}: \S/.test(lines[0]) && t.indexOf("--------") > 0) return { error: "other_language" }
    if (lines.length < 3 || lines[0].indexOf("Item Class: ") !== 0) return { error: "not_an_item" }
    var item = {
        cls: lines[0].slice("Item Class: ".length).trim(),
        rarity: "", name: "", base: "", ilvl: 0,
        corrupted: false, unidentified: false, advanced: false, sanctified: false, locked: "", unrevealed: false, mods: [], runes: []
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
        // The item's states, each a section of its own in the game's copy
        // (MN, 2026-12-30: a state the helper does not read gives a route
        // the game refuses).
        if (l === "Corrupted" || l === "Twice Corrupted") { item.corrupted = true; continue }
        if (l === "Mirrored") { item.locked = "Mirrored"; continue }
        if (l === "Unmodifiable") { item.locked = "Unmodifiable"; continue }
        if (/^Unidentified(?: *\(Tier *\d+\))?$/.test(l)) { item.unidentified = true; continue }
        // Sanctified (Omen of Sanctification with a Divine Orb): its own
        // section at the end of the copy (MN's Wrath Mast, 2026-12-30).
        if (l === "Sanctified" || l === "Geheiligt") { item.sanctified = true; continue }
        // A catalyst's quality on jewellery: "Quality (Caster Modifiers): +35% (augmented)".
        var ql = /^Quality \((.+?) Modifiers\): \+(\d+)%/.exec(l)
        if (ql) { item.quality = { kind: ql[1], pct: Number(ql[2]) }; continue }
        // What the runes in its sockets give ("(rune)" lines).
        if (/ \(rune\)$/.test(l)) { item.runes.push(l.replace(/ \(rune\)$/, "")); continue }
        var h = /^\{ *(.*?)(Prefix|Suffix) Modifier(?: "([^"]*)")?(?: \((?:Tier|Rank): *(\d+)\))?/.exec(l)
        if (h) {
            item.advanced = true
            row = { t: h[2] === "Prefix" ? "p" : "s", affix: h[3] || "", tier: h[4] ? Number(h[4]) : null,
                    fractured: /fractured/i.test(h[1]), desecrated: /desecrated/i.test(h[1]), crafted: /crafted/i.test(h[1]), lines: [],
                    tags: / [\u2014-] ([^}]*?) *\}$/.test(l) ? / [\u2014-] ([^}]*?) *\}$/.exec(l)[1].split(/, */) : [], fixedValue: false }
            item.mods.push(row)
            continue
        }
        if (/^\{/.test(l)) { item.advanced = true; row = null; continue }
        // A desecrated mod not yet revealed at the Well of Souls: it holds
        // a slot of its side.
        var un = /^Desecrated (Prefix|Suffix)$/.exec(l)
        if (un) {
            if (!row || row.lines.length) { row = { t: un[1] === "Prefix" ? "p" : "s", affix: "", tier: null, fractured: false, desecrated: true, crafted: false, lines: [] }; item.mods.push(row) }
            row.desecrated = true
            row.unrevealed = true
            row.lines.push("Unrevealed desecrated " + un[1].toLowerCase())
            item.unrevealed = true
            continue
        }
        // "+20% to Maximum Quality — Unscalable Value" (MN's amulet).
        if (row && / [\u2014-] Unscalable Value$/.test(l)) row.fixedValue = true
        l = l.replace(/ [\u2014-] Unscalable Value$/, "")
        if (row) {
            if (/ \(desecrated\)$/i.test(l)) row.desecrated = true
            if (/ \(crafted\)$/i.test(l)) row.crafted = true
            if (/ \(fractured\)$/i.test(l)) row.fractured = true
            row.lines.push(l.replace(/ \((?:fractured|desecrated|crafted)\)$/i, ""))
        }
    }
    if (!item.base) return { error: "not_an_item" }
    // One more prefix or suffix by a rune or a jewel's crafted mod.
    var plus = /\+1 (Prefix|Suffix) Modifier allowed/.exec(t)
    item.plus = plus ? (plus[1] === "Prefix" ? "p" : "s") : ""
    // An item holds one crafted mod (essences and alloys give crafted
    // mods); Astrid's Creativity in a socket allows one more (MN's staff,
    // 2026-12-27).
    var more = /Can have (\d+) additional Crafted Modifiers?/.exec(t)
    item.craftedMax = 1 + (more ? Number(more[1]) : 0)
    return item
}

// ---------------------------------------------------------------- the pool

// The item class as the essences name it (Path of Building's Essence.lua).
function essenceClass(cls, sub, tags) {
    if (cls === "Shield") {
        if (tags.indexOf("buckler") >= 0) return "Buckler"
        if (tags.indexOf("str_dex_shield") >= 0) return "Targe"
        if (tags.indexOf("str_int_shield") >= 0) return "CrestShield"
        return "TowerShield"
    }
    if (cls === "Staff" && sub === "Warstaff") return "Warstaff"
    return cls
}

// Whether a mod can roll on a base with these tags: the first of its
// weight keys the base has decides (as the game does).
function rollsOn(mod, tags) {
    for (var i = 0; i < mod.w.length; i++) if (tags.indexOf(mod.w[i][0]) >= 0) return mod.w[i][1] > 0
    return false
}

/// The mods that can roll on a base, in groups with their tiers (T1 the
/// best), and which tiers its item level reaches. null if the base is not
/// known.
function pool(data, baseName, ilvl, opts) {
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
        g.tiers.push({ id: m.id, affix: m.a, level: m.l, lines: m.x, h: m.h || [] })
        for (var k = 0; k < m.k.length; k++) if (g.tags.indexOf(m.k[k]) < 0) g.tags.push(m.k[k])
    }
    // The essences' mods for this item class: a mark on the pool's group, or
    // a group of its own if only an essence gives it.
    var eclass = essenceClass(b[0], b[1], tags)
    var all = data.essences || []
    for (var e = 0; e < all.length; e++) {
        var id = all[e].m[eclass]
        if (!id) continue
        var em = null
        for (var q = 0; q < data.mods.length && !em; q++) if (data.mods[q].id === id) em = { t: data.mods[q].t, g: data.mods[q].g, l: data.mods[q].l, x: data.mods[q].x, k: data.mods[q].k, h: data.mods[q].h }
        if (!em && data.essenceMods) em = data.essenceMods[id] || null
        if (!em) continue
        var ekey = em.t + ":" + em.g
        var eg = byKey[ekey]
        if (!eg) {
            eg = { key: ekey, t: em.t, group: em.g, tags: em.k.slice(), tiers: [], only: true, ess: [] }
            byKey[ekey] = eg
            order.push(ekey)
        }
        if (!eg.ess) eg.ess = []
        var listed = false
        for (var w = 0; w < eg.tiers.length; w++) if (eg.tiers[w].id === id) listed = true
        if (eg.only && !listed) eg.tiers.push({ id: id, affix: "", level: em.l, lines: em.x, h: em.h || [] })
        eg.ess.push({ name: all[e].n, rare: !!all[e].r, id: id, level: em.l, lines: em.x, tier: null })
    }
    // The alloys' mods for this item class (MN, 2026-12-27): rows of their
    // own, crafted, never rolled by an orb. An alloy removes a random mod
    // and adds its mod. The key carries "alloy".
    var alloys = data.alloys || []
    for (var al = 0; al < alloys.length; al++) {
        var aid = alloys[al].m[eclass]
        var am = aid && data.alloyMods ? data.alloyMods[aid] : null
        if (!am) continue
        var akey = am.t + ":" + am.g + "@alloy"
        var ag = byKey[akey]
        if (!ag) {
            ag = { key: akey, t: am.t, group: am.g, tags: am.k.slice(), tiers: [{ id: aid, affix: "", level: am.l, lines: am.x, h: am.h || [] }], only: true, alloy: [] }
            byKey[akey] = ag
            order.push(akey)
        }
        ag.alloy.push({ name: alloys[al].n, id: aid, level: am.l, lines: am.x })
    }
    // The Abyssal Lords' mods (only desecration gives them): rows of their
    // own, never rolled by an orb. The key carries the lord, as a lord's
    // mod can share its group with a mod of the pool.
    var lords = data.desecrated || []
    for (var d = 0; d < lords.length; d++) {
        var lm = lords[d]
        if (!rollsOn(lm, tags)) continue
        var lkey = lm.t + ":" + lm.g + "@" + lm.d
        var lg = byKey[lkey]
        if (!lg) {
            lg = { key: lkey, t: lm.t, group: lm.g, tags: [], tiers: [], only: true, lord: lm.d }
            byKey[lkey] = lg
            order.push(lkey)
        }
        lg.tiers.push({ id: lm.id, affix: lm.a, level: lm.l, lines: lm.x, h: lm.h || [] })
        for (var lk = 0; lk < lm.k.length; lk++) if (lg.tags.indexOf(lm.k[lk]) < 0) lg.tags.push(lm.k[lk])
    }
    // The Bloodmarks (league Conquerors of Wraeclast: a Bloodvial puts one
    // in place of a suffix): rows of their own, only for the search so far
    // (`opts.blood`); the key carries "blood".
    var blood = opts && opts.blood ? (data.blood || []) : []
    for (var bi = 0; bi < blood.length; bi++) {
        var bm = blood[bi]
        if (!rollsOn(bm, tags)) continue
        var bkey = bm.t + ":" + bm.g + "@blood"
        var bg = byKey[bkey]
        if (!bg) {
            bg = { key: bkey, t: bm.t, group: bm.g, tags: [], tiers: [], only: true, blood: bm.f }
            byKey[bkey] = bg
            order.push(bkey)
        }
        bg.tiers.push({ id: bm.id, affix: bm.a, level: bm.l, lines: bm.x, h: bm.h || [] })
        for (var bk = 0; bk < bm.k.length; bk++) if (bg.tags.indexOf(bm.k[bk]) < 0) bg.tags.push(bm.k[bk])
    }
    var out = { base: baseName, cls: b[0], sub: b[1], eclass: eclass, ilvl: ilvl, groups: [] }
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
        if (gr.only && !gr.lord && !gr.blood) { gr.reach = gr.tiers.length; gr.top = 1 }
        // An essence's tier in this group (null: a mod of its own, better than any pool tier or beside them).
        if (gr.ess) for (var z = 0; z < gr.ess.length; z++) for (var y = 0; y < gr.tiers.length; y++) if (gr.tiers[y].id === gr.ess[z].id) gr.ess[z].tier = gr.tiers[y].tier
        out.groups.push(gr)
    }
    // Prefixes first, each side in the data's order (the pool's mods, then
    // what only an essence gives, then the lords' mods). Not by sort():
    // Qt's is not stable and mixed them.
    var first = [], then = []
    for (var o = 0; o < out.groups.length; o++) (out.groups[o].t === "p" ? first : then).push(out.groups[o])
    out.groups = first.concat(then)
    return out
}

/// A pool line as the trade site words it ("+(10-19) to maximum Life" ->
/// "+# to maximum Life") and the lowest value it rolls (null: no number).
function searchLine(line) {
    var low = null
    // Where a line has a range, only ranges are its values ("Inflict
    // Haunted for 6 seconds" beside "(30-40)%" keeps its 6).
    var ranged = /\(-?[\d.]+-(-?[\d.]+)\)/.test(String(line))
    var text = String(line).replace(ranged ? /\((-?[\d.]+)-(-?[\d.]+)\)/g : /-?\d+(?:\.\d+)?/, function (all, a) {
        if (low === null) low = a !== undefined ? Number(a) : Number(all)
        return "#"
    })
    return { text: text, low: low }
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
        // A crafted mod with an alloy's lines and numbers is that alloy's
        // (Swift Alloy's Cast Speed on gloves reads like the pool's).
        for (var ag = 0; ag < p.groups.length && m.crafted && !found; ag++) {
            var agr = p.groups[ag]
            if (!agr.alloy || agr.t !== m.t || agr.tiers[0].lines.length !== shapes.length) continue
            var apr = []
            for (var aq = 0; aq < agr.tiers[0].lines.length; aq++) apr = apr.concat(poolRanges(agr.tiers[0].lines[aq]))
            var asame = true
            for (var ax = 0; ax < shapes.length; ax++) if (shape(agr.tiers[0].lines[ax]) !== shapes[ax]) asame = false
            if (asame && (!ranges.length || apr.join("|") === ranges.join("|"))) found = { key: agr.key, tier: 1, mod: m }
        }
        // A desecrated mod is looked up among the lords' mods first, then
        // in the pool (desecration gives those too); any other mod never
        // among the lords'.
        for (var g = 0; g < p.groups.length * 2 && !found; g++) {
            var gr = p.groups[g % p.groups.length]
            var second = g >= p.groups.length
            if (second && !m.desecrated) break
            if (gr.t !== m.t) continue
            if (!!gr.lord !== (!!m.desecrated && !second)) continue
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
        // Essence-only and alloy mods are crafted, also where the copy
        // does not say so (MN's real staff, 2026-12-30): the crafted-mod
        // limit counts them.
        if (found) {
            var fg = null
            for (var fi = 0; fi < p.groups.length && !fg; fi++) if (p.groups[fi].key === found.key) fg = p.groups[fi]
            if (fg && (fg.alloy || (fg.only && fg.ess && !fg.lord && !fg.blood))) m.crafted = true
            if (fg && fg.lord) m.desecrated = true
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
/// `any` (optional; MN, 2026-12-20: "2 von diesen 5 Mods reichen mir") is
/// { keys: { key: true }, min: N }: the wanted groups in `keys` are a
/// choice, N of them are enough; the other wanted groups are musts.
function state(p, item, wants, fits, any) {
    wants = wants || {}
    fits = fits || {}
    var anyKeys = any && any.keys ? any.keys : {}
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
    var target = { p: { want: 0, done: 0 }, s: { want: 0, done: 0 }, any: { of: 0, want: 0, done: 0 } }
    for (var g = 0; g < p.groups.length; g++) {
        var gr = p.groups[g]
        var has = on[gr.key]
        var w = Object.prototype.hasOwnProperty.call(wants, gr.key) ? Number(wants[gr.key]) || 0 : -1
        var row = {
            key: gr.key, t: gr.t, group: gr.group, tags: gr.tags, tiers: gr.tiers.length,
            top: gr.top, reach: gr.reach, best: gr.reach > 0 ? gr.tiers[gr.top - 1] : gr.tiers[gr.tiers.length - 1],
            status: has ? "has" : w >= 0 ? "want" : gr.reach > 0 ? "open" : "out",
            hasTier: has ? has.tier : null, hasLines: has ? has.mod.lines : null,
            hasShown: has ? shownLines(item, has.mod).lines : null, hasNote: has ? shownLines(item, has.mod).note : "",
            min: w >= 0 ? w : null, minTier: w > 0 ? gr.tiers[Math.min(w, gr.tiers.length) - 1] : null,
            fit: Object.prototype.hasOwnProperty.call(fits, gr.key) ? fits[gr.key] : null,
            any: w >= 0 && !!anyKeys[gr.key],
            only: !!gr.only, ess: gr.ess || null, lord: gr.lord || "", blood: gr.blood || "", alloy: gr.alloy || null, hasDesecrated: has ? !!has.mod.desecrated : false, lowLevel: gr.tiers[gr.tiers.length - 1].level, topLevel: gr.tiers[0].level
        }
        rows.push(row)
        if (w >= 0) {
            var ok = !!has && (w === 0 || (has.tier !== null && has.tier <= w))
            if (row.any) { target.any.of++; if (ok) target.any.done++ }
            else { target[gr.t].want++; if (ok) target[gr.t].done++ }
        }
    }
    target.any.want = Math.max(0, Math.min(target.any.of, any && any.min > 0 ? Math.floor(any.min) : 1))
    if (target.any.of === 0) target.any.want = 0
    return {
        rows: rows, unknown: unknown, max: max, used: used,
        free: { p: Math.max(0, max - used.p), s: Math.max(0, max - used.s) },
        target: target,
        reached: target.p.want + target.s.want + target.any.want > 0 && target.p.done === target.p.want && target.s.done === target.s.want && target.any.done >= target.any.want
    }
}

// ---------------------------------------------------------------- the route

// The omens that choose the side (sinistral: prefix, dextral: suffix).
var OMENS = {
    exalt: { p: "Omen of Sinistral Exaltation", s: "Omen of Dextral Exaltation" },
    annul: { p: "Omen of Sinistral Annulment", s: "Omen of Dextral Annulment" },
    bone: { p: "Omen of Sinistral Necromancy", s: "Omen of Dextral Necromancy" },
    erase: { p: "Omen of Sinistral Erasure", s: "Omen of Dextral Erasure" },
    crystal: { p: "Omen of Sinistral Crystallisation", s: "Omen of Dextral Crystallisation" }
}

// The omens that make a desecration offer a lord's mod (weapons and
// jewellery only), and the one that makes an annulment take the
// desecrated mod.
var LORD_OMENS = { Ulaman: "Omen of the Sovereign", Amanamu: "Omen of the Liege", Kurgal: "Omen of the Blackblooded" }
var OMEN_OF_LIGHT = "Omen of Light"
// The Bloodvial of each of the league's peoples (Conquerors of Wraeclast).
var VIALS = { Karui: "Bloodvial of Komaki", Ezomyte: "Bloodvial of Eldra", Maraketh: "Bloodvial of Rithva", Sanguar: "Bloodvial of Sevira" }

// The abyssal bone that desecrates this item class ("" if none): jawbones
// for weapons and quivers, ribs for armour, collarbones for jewellery.
function boneFor(cls) {
    if (/^(Amulet|Ring|Belt)$/.test(cls)) return "Collarbone"
    if (/^(Body Armour|Helmet|Gloves|Boots|Shield|Focus)$/.test(cls)) return "Rib"
    if (/Axe|Mace|Sword|Bow|Crossbow|Claw|Dagger|Flail|Spear|Staff|Sceptre|Wand|Talisman|Quiver/.test(cls)) return "Jawbone"
    return ""
}

// The tiers one roll may give on the sides in `sides`, with the currency's
// minimum level (a group whose reachable tiers are all below it keeps its
// best one), and how many of them are wanted and still missing.
// `opts.skip` { key: true } leaves out mods the plan has already put on
// the item (their group cannot roll a second time); `opts.good` counts
// only the wanted ones of these sides as hits.
function rollShare(p, st, sides, minLevel, opts) {
    var all = 0, good = 0
    var skip = opts && opts.skip ? opts.skip : null
    var goodOn = opts && opts.good ? opts.good : sides
    for (var r = 0; r < st.rows.length; r++) {
        var row = st.rows[r]
        if (sides.indexOf(row.t) < 0 || row.status === "has" || row.reach === 0 || row.only) continue
        if (skip && skip[row.key]) continue
        var gr = null
        for (var g = 0; g < p.groups.length; g++) if (p.groups[g].key === row.key) gr = p.groups[g]
        var tiers = []
        for (var t = gr.top - 1; t < gr.tiers.length; t++) if (gr.tiers[t].level >= minLevel) tiers.push(gr.tiers[t])
        if (tiers.length === 0) tiers.push(gr.tiers[gr.top - 1])
        all += tiers.length
        if (row.status !== "want" || goodOn.indexOf(row.t) < 0) continue
        for (var k = 0; k < tiers.length; k++) if (row.min === 0 || tiers[k].tier <= row.min) good++
    }
    return all > 0 ? good / all : 0
}

/// A mod's short name out of its first line ("(45-52)% increased Cast
/// Speed" → "Cast Speed").
function label(lines) {
    var out = []
    for (var i = 0; i < lines.length && i < 2; i++) {
        var s = String(lines[i])
            .replace(/[+-]?\d+(?:\.\d+)?\((?:[^()]*)\)/g, "#")
            .replace(/[+-]?\((?:[^()]*)\)/g, "#")
            .replace(/[+-]?\d+(?:\.\d+)?/g, "#")
            .replace(/^adds # to # /i, "")
            .replace(/^gain #%? of damage as /i, "")
            .replace(/^gain #%? of /i, "")
            .replace(/^leech #%? of /i, "Leech: ")
            .replace(/^#%? (?:to |increased |reduced |more |less |of )?/i, "")
            .replace(/#%? ?/g, "")
            .replace(/\s+/g, " ").trim()
        if (s) out.push(s.charAt(0).toUpperCase() + s.slice(1))
    }
    return out.join(" + ")
}

// Where each side stands: the wanted mods still missing, the mods on the
// item to keep (wanted, tier good enough) and those in the way, and how
// many must go before the missing ones fit. `cap` is the slots of a side,
// or { p, s } where the sides differ (one more suffix by a rune).
// Of a choice group ("at least N of these") the ones on the item are
// kept; for each one still owed, one of the open ones stands in `missing`
// with the others of its side as `alts` (any of them will do). `short`
// counts the owed ones no side has room for.
function sidesOf(st, cap) {
    var caps = typeof cap === "number" ? { p: cap, s: cap } : cap
    var out = { p: { missing: [], keep: [], junk: 0, wrong: 0 }, s: { missing: [], keep: [], junk: 0, wrong: 0 }, short: 0 }
    var open = { p: [], s: [] }
    var anyKept = 0
    for (var r = 0; r < st.rows.length; r++) {
        var row = st.rows[r]
        var side = out[row.t]
        if (row.status === "has") {
            if (row.min === null) side.junk++
            else if (row.min === 0 || (row.hasTier !== null && row.hasTier <= row.min)) { side.keep.push(row); if (row.any) anyKept++ }
            else if (row.any) { side.junk++; open[row.t].push(row) }
            else { side.junk++; side.wrong++; side.missing.push(row) }
        } else if (row.status === "want") {
            if (row.any) open[row.t].push(row)
            else side.missing.push(row)
        }
    }
    // The stand-ins: an essence's mod first (it comes for sure), then the
    // one with the most tiers in reach.
    var owed = st.target && st.target.any ? Math.max(0, st.target.any.want - anyKept) : 0
    var rank = function (a, b) {
        var ea = a.ess && a.ess.length && !a.lord ? 1 : 0, eb = b.ess && b.ess.length && !b.lord ? 1 : 0
        return eb - ea || b.reach - a.reach
    }
    open.p.sort(rank); open.s.sort(rank)
    var taken = { p: 0, s: 0 }
    while (owed > 0) {
        var room = function (t) { return open[t].length > taken[t] ? caps[t] - out[t].keep.length - out[t].missing.length : -1 }
        var t = room("p") >= room("s") ? "p" : "s"
        if (room(t) <= 0) break
        var pick = open[t][taken[t]++]
        var stand = {}
        for (var k in pick) stand[k] = pick[k]
        stand.alts = []
        out[t].missing.push(stand)
        owed--
    }
    out.short = owed
    var sides = ["p", "s"]
    for (var i = 0; i < 2; i++) {
        var x = out[sides[i]]
        // Any other open one of the side does as well as its stand-in.
        for (var m = 0; m < x.missing.length; m++) {
            if (!x.missing[m].alts) continue
            for (var o = taken[sides[i]]; o < open[sides[i]].length; o++) x.missing[m].alts.push(open[sides[i]][o])
        }
        x.used = st.used[sides[i]]
        x.cap = caps[sides[i]]
        x.free = Math.max(0, x.cap - x.used)
        // The wrong tiers go, and whatever else the missing ones need room for.
        x.remove = Math.max(0, Math.min(x.junk, Math.max(x.wrong, x.used + x.missing.length - x.cap)))
    }
    for (var u = 0; u < st.unknown.length; u++) {
        var us = out[st.unknown[u].t]
        us.junk++
        us.remove = Math.max(0, Math.min(us.junk, Math.max(us.wrong, us.used + us.missing.length - us.cap)))
    }
    return out
}

// The cheapest orb of a kind per hit (the plain one if prices or hits are not known).
function bestOrb(p, st, kind, sides, price, opts) {
    var list = ORBS[kind]
    var best = null
    for (var k = 0; k < list.length; k++) {
        var o = { name: list[k][0], level: list[k][1], share: rollShare(p, st, sides, list[k][1], opts), price: price(list[k][0]) }
        if (k === 0) best = o
        else if (o.share > 0 && o.price !== null && best.price !== null && (best.share === 0 || o.price / o.share < best.price / best.share)) best = o
    }
    return best
}

// The essences that give a missing wanted mod in a tier good enough: for
// a Magic item (`rare` false) or a Rare one.
function essencesFor(p, rows, rare) {
    var out = []
    for (var r = 0; r < rows.length; r++) {
        var row = rows[r]
        var list = row.ess || []
        for (var e = 0; e < list.length; e++) {
            if (!!list[e].rare !== rare) continue
            if (row.min > 0 && list[e].tier !== null && list[e].tier > row.min) continue
            out.push({ row: row, ess: list[e] })
        }
    }
    // The best tier first.
    out.sort(function (a, b) { return b.ess.level - a.ess.level })
    return out
}

function sideName(t, many) { return t === "p" ? (many ? "prefixes" : "prefix") : (many ? "suffixes" : "suffix") }
function names(rows) {
    var out = []
    // The stand-ins of a choice group read as one: "2 of A, B and C".
    var choice = [], count = 0
    for (var i = 0; i < rows.length; i++) {
        if (!rows[i].alts) { out.push(label(rows[i].best.lines)); continue }
        count++
        var all = [rows[i]].concat(rows[i].alts)
        for (var a = 0; a < all.length; a++) { var l = label(all[a].best.lines); if (choice.indexOf(l) < 0) choice.push(l) }
    }
    if (count > 0 && choice.length <= count) out = out.concat(choice)
    else if (count > 0) {
        var shown = choice.slice(0, 4)
        out.push((count === 1 ? "one" : count) + " of " + shown.slice(0, -1).join(", ") + " or " + shown[shown.length - 1] + (choice.length > 4 ? " (or " + (choice.length - 4) + " more)" : ""))
    }
    return out.length > 1 ? out.slice(0, -1).join(", ") + " and " + out[out.length - 1] : out.join("")
}

/// What Sanctification (Omen of Sanctification + Divine Orb) can make of
/// a mod's numbers: each mod is multiplied by its own random 78% to 122%
/// (the game's text, MN 2026-12-27); "79% increased Freeze Buildup" →
/// "Freeze Buildup 79 → about 62–96". How the game rounds is not known.
function sanctifyRange(lines) {
    var out = []
    for (var i = 0; i < lines.length; i++) {
        var m = /(\d+(?:\.\d+)?)(?:\([^)]*\))?/.exec(String(lines[i]))
        if (!m) continue
        var v = Number(m[1])
        var lo = Math.round(v * 0.78 * 10) / 10, hi = Math.round(v * 1.22 * 10) / 10
        if (v >= 10 || v === Math.round(v)) { lo = Math.round(v * 0.78); hi = Math.round(v * 1.22) }
        out.push(v + " → about " + lo + "–" + hi)
    }
    return out.join(", ")
}
/// A Sanctified item's numbers outside their tier (MN's Wrath Mast,
/// 2026-12-30: "Gain 66(49-54)% … Lightning"): each with what it was
/// before, worked back from 78% to 122% ("66, its tier gives 49–54: it was
/// about 54 before"). Empty when every number is inside its tier.
function sanctifiedNote(lines) {
    var out = []
    for (var i = 0; i < lines.length; i++) {
        var m = /(\d+(?:\.\d+)?)\((\d+(?:\.\d+)?)(?:-(\d+(?:\.\d+)?))?\)/.exec(String(lines[i]))
        if (!m) continue
        var v = Number(m[1]), lo = Number(m[2]), hi = m[3] !== undefined ? Number(m[3]) : lo
        if (v >= lo && v <= hi) continue
        // The game rounds the result: 54 × 122% = 65.9 shows as 66.
        var a = Math.max(lo, Math.ceil((v - 0.5) / 1.22)), b = Math.min(hi, Math.floor((v + 0.5) / 0.78))
        out.push(v + ", its tier gives " + (lo === hi ? lo : lo + "–" + hi) + (a <= b ? ": it was " + (lo === hi ? "" : "about ") + (a === b ? a : a + "–" + b) + " before" : ""))
    }
    return out.join("; ")
}
/// The text for a Sanctified item: what still works, and its numbers
/// outside their tiers.
function sanctifiedText(item) {
    var parts = []
    for (var i = 0; i < item.mods.length; i++) {
        var n = sanctifiedNote(item.mods[i].lines)
        if (n) parts.push(label(item.mods[i].lines) + " " + n)
    }
    return "Sanctified: every mod's numbers were multiplied by their own random 78% to 122%, so some are outside their tier" + (parts.length ? " (" + parts.join("; ") + ")" : "") + ". Most crafting no longer works on it: the mods stay as they are. Runes in its sockets can still be swapped (every rune may go into a sanctified item)" + (item.runes && item.runes.length ? "; yours give " + item.runes.join(", ") : "") + "."
}
/// "Craft it again" (MN, 2026-12-30): what the finished item that is
/// being rebuilt had beyond its mods, for the last step. `like` is
/// { runes: [text], sanctified: bool } or null.
function likeText(like) {
    if (!like) return ""
    var out = ""
    if (like.runes && like.runes.length) out += " The one you are rebuilding has " + like.runes.length + (like.runes.length === 1 ? " rune" : " runes") + ": " + like.runes.join("; ") + ". It needs as many sockets."
    if (like.sanctified) out += " It was Sanctified at the very end (Omen of Sanctification with a Divine Orb): every mod's numbers are multiplied by their own random 78% to 122%, better or worse, and after that most crafting no longer works. Only when everything else is done."
    return out
}
/// The runes behind an item's "(rune)" lines, by the crafting data's
/// socketables: "Perfect Glacial Rune (Gain 18% of Damage as Extra Cold
/// Damage)"; a line no rune of the data gives stays as it is.
function runeNames(data, lines) {
    var out = []
    var list = data && data.sockets ? data.sockets : []
    for (var i = 0; i < lines.length; i++) {
        var found = []
        for (var k = 0; k < list.length; k++) for (var slot in list[k].s) {
            var x = list[k].s[slot].x || []
            if (x.length === 1 && x[0] === lines[i] && found.indexOf(list[k].n) < 0) found.push(list[k].n)
        }
        out.push(found.length === 1 ? found[0] + " (" + lines[i] + ")" : lines[i])
    }
    return out
}
/// The optional last swap (the Mobalytics caster staff guide, step 6; MN
/// 2026-12-27: "soll die app erwähnen"): a Greater Forgemark on a mod you
/// like less, then the Reforging Bench.
function forgeText(cls) {
    var f = forgemarks(cls)
    if (!f) return ""
    return "Optional: a mod you like less (not a bad one, just not the best) can be swapped: " + f[1] + " puts a Greater Forgemark on it, then reforge at the Reforging Bench: a random new mod of level 35 or more takes its place, fractured. It can come out worse."
}
function sanctifyText(item) {
    var parts = []
    for (var i = 0; i < item.mods.length && parts.length < 3; i++) {
        var r = sanctifyRange(item.mods[i].lines)
        if (r) parts.push(label(item.mods[i].lines) + " " + r)
    }
    return "Or Sanctify it (Omen of Sanctification with the Divine Orb): every mod's numbers are multiplied by their own random 78% to 122%, so it can get better or worse" + (parts.length ? " (" + parts.join("; ") + ")" : "") + ". After that most crafting no longer works on it, so only when the item is finished."
}

/// "about 1 in 4", "almost sure".
function oneIn(share) {
    if (share === null || share === undefined) return ""
    if (share <= 0) return "none"
    if (share >= 0.9) return "almost sure"
    if (share > 0.4) return "about " + Math.round(share * 10) * 10 + " %"
    return "about 1 in " + Math.round(1 / share)
}

/// The way from this item to the target, in plain steps: a verdict on the
/// start (`verdict.level` good, ok, poor or bad), the steps (state done,
/// now or later; `use` names what to click with its price), and what the
/// rest costs with average rolls (`total` in ex, null if a price is
/// missing). `priceOf` gives a price in ex by name.
/// `choice` (optional; MN, 2026-12-20: "dein Weg ist ein Weg, aber ich
/// möchte anders weiter machen") is what the person chose instead:
/// `skip` { step id: true } leaves a step out (state "skipped", the next
/// open one leads), `way` { step id: way id } takes another way where a
/// step has several (`ways` on the step, `way` the one taken).
function orbRoute(p, item, st, priceOf, choice) {
    var skip = choice && choice.skip ? choice.skip : {}
    var way = choice && choice.way ? choice.way : {}
    var price = function (name) { var v = priceOf ? priceOf(name) : null; return typeof v === "number" && v > 0 ? v : null }
    var out = { verdict: null, steps: [], total: null, done: false, needLevel: 0 }
    var note = function (text) { out.steps.push({ state: "now", title: text, why: "", brief: "", chanceOf: "", use: [], alt: "", chance: null, cost: null, id: "", ways: [], way: "" }); return out }
    if (item.corrupted) { out.verdict = { level: "bad", text: "Corrupted: currency cannot change this item any more." }; return out }
    if (item.sanctified) {
        var sMissing = []
        for (var sm = 0; sm < st.rows.length; sm++) if (st.rows[sm].status === "want") sMissing.push(st.rows[sm])
        out.verdict = sMissing.length
            ? { level: "bad", text: "Sanctified: crafting no longer works on it, so " + names(sMissing) + " cannot be added. Start on another base." }
            : { level: "good", text: "Finished and Sanctified: every wanted mod is on it." }
        out.done = !sMissing.length
        out.steps.push({ state: "now", title: sMissing.length ? "Sanctified: it stays as it is" : "Finished: the item is Sanctified", why: sanctifiedText(item), brief: "Sanctified: only runes can still change.", chanceOf: "", use: [], alt: "", chance: null, cost: null, id: "sanctified", ways: [], way: "" })
        return out
    }
    if (item.locked) { out.verdict = { level: "bad", text: item.locked + ": currency cannot change this item any more." }; return out }
    if (item.unidentified) return note("Identify the item first")
    if (!item.advanced && item.rarity !== "Normal") return note("Copy the item with Ctrl+Alt+C, so its mods can be read")
    if (item.unrevealed) {
        out.steps.push({ state: "now", title: "Reveal the desecrated mod first", why: "The item carries a desecrated mod that is not revealed yet: it already holds a slot. Reveal it at the Well of Souls (you choose one of three), then copy the item again: the route goes on from what you chose.", brief: "Reveal the desecrated mod at the Well of Souls.", chanceOf: "", use: [], alt: "", chance: null, cost: null, id: "reveal", ways: [], way: "" })
        return out
    }
    var cap = slotsOf({ rarity: "Rare" }, p.cls)
    var caps = { p: cap, s: cap }
    var sd = sidesOf(st, caps)
    // One more slot on a side (MN's staff, 2026-12-20): the rune Serle's
    // Triumph in a socket of a weapon or armour allows one more suffix; on
    // a jewel Potent Liquid Contempt crafts "+1 Suffix Modifier allowed"
    // as a prefix (or the other way round), fractured.
    var extra = null
    var needOn = function (t) { return sd[t].missing.length + sd[t].keep.length }
    var jewel = /jewel/i.test(p.cls)
    var socketed = !jewel && p.cls !== "Quiver" && (boneFor(p.cls) === "Rib" || boneFor(p.cls) === "Jawbone")
    if (socketed && needOn("s") === cap + 1) { caps.s = cap + 1; extra = { t: "s", name: "Serle's Triumph", kind: "rune" } }
    else if (jewel && needOn("s") === cap + 1 && needOn("p") <= cap - 1) { caps.s = cap + 1; caps.p = cap - 1; extra = { t: "s", name: "Potent Liquid Contempt", kind: "emotion" } }
    else if (jewel && needOn("p") === cap + 1 && needOn("s") <= cap - 1) { caps.p = cap + 1; caps.s = cap - 1; extra = { t: "p", name: "Potent Liquid Contempt", kind: "emotion" } }
    if (extra) { extra.on = item.plus === extra.t; sd = sidesOf(st, caps) }
    var wanted = sd.p.missing.length + sd.s.missing.length + sd.p.keep.length + sd.s.keep.length
    if (wanted === 0) {
        out.steps.push({ state: "now", title: "Choose your target", why: "Click the mods you want in the pool on the left. A click on a mod's tier bars sets the lowest tier you accept.", brief: "", chanceOf: "", use: [], alt: "", chance: null, cost: null, id: "", ways: [], way: "" })
        return out
    }

    // ---- the verdict on the start
    var bad = []
    var levelBad = false
    var bone = boneFor(p.cls)
    var sides = ["p", "s"]
    for (var i = 0; i < 2; i++) {
        var x = sd[sides[i]]
        if (x.missing.length + x.keep.length > x.cap) bad.push("You want " + (x.missing.length + x.keep.length) + " " + sideName(sides[i], true) + ": an item holds " + x.cap + ".")
        for (var m = 0; m < x.missing.length; m++) {
            var row = x.missing[m]
            if (row.only && !row.lord) continue
            var need = row.min > 0 ? row.minTier.level : row.lowLevel
            if (need > out.needLevel) out.needLevel = need
            if (need > p.ilvl) levelBad = true
            if (need > p.ilvl) bad.push(label(row.best.lines) + (row.min > 0 ? " T" + row.min : "") + " needs item level " + need + ": this one is " + p.ilvl + ".")
        }
    }
    if (sd.short > 0) bad.push("Your choice asks for " + st.target.any.want + " of " + st.target.any.of + " mods, but beside the mods you must have only " + (st.target.any.want - sd.short) + " fit" + (st.target.any.want - sd.short === 1 ? "s" : "") + ". Lower the number or drop a must-have.")
    // The league's Bloodmarks: only a Bloodvial and the Reforging Bench
    // give them, in place of a suffix, fractured.
    var bloodMissing = []
    for (var bi = 0; bi < 2; bi++) {
        var bs = sd[sides[bi]], stay = []
        for (var bm = 0; bm < bs.missing.length; bm++) (bs.missing[bm].blood ? bloodMissing : stay).push(bs.missing[bm])
        if (stay.length !== bs.missing.length) {
            bs.missing = stay
            // A Bloodmark takes the place of a suffix that is in the way.
            bs.remove = Math.max(0, Math.min(bs.junk, Math.max(bs.wrong, bs.used + bs.missing.length - bs.cap)))
        }
    }
    // The alloys' mods (MN, 2026-12-27): an alloy removes a random mod and
    // adds its mod for sure, so they come by a step of their own. The mod
    // it removes makes the room, so they need none beside it.
    var rareOnly = function (row) {
        var o = []
        if (row.only && row.ess && !row.lord && !row.blood && !row.alloy && row.status !== "has") for (var q = 0; q < row.ess.length; q++) if (row.ess[q].rare) o.push(row.ess[q])
        return o
    }
    var alloyMissing = []
    for (var ai = 0; ai < 2; ai++) {
        var asd = sd[sides[ai]], keepA = []
        for (var am0 = 0; am0 < asd.missing.length; am0++) {
            var ar0 = asd.missing[am0]
            ar0.eat = null
            if (ar0.alloy && !ar0.alts) { ar0.eat = ar0.alloy; ar0.eatKind = "alloy" }
            // A mod only a Perfect essence (or the Breach's) gives comes the
            // same way: "Removes a random modifier and augments a Rare item
            // with a new guaranteed modifier" (poe2db). QA, 2026-12-31: the
            // route filled +20% Maximum Quality by an Exalted Orb. One that
            // a lesser essence gives too can come with the step to Rare.
            else if (!ar0.alts && rareOnly(ar0).length && (item.rarity === "Rare" || rareOnly(ar0).length === ar0.ess.length)) { ar0.eat = rareOnly(ar0); ar0.eatKind = "essence" }
            ;(ar0.eat ? alloyMissing : keepA).push(ar0)
        }
        if (keepA.length !== asd.missing.length) {
            asd.missing = keepA
            asd.remove = Math.max(0, Math.min(asd.junk, Math.max(asd.wrong, asd.used + asd.missing.length - asd.cap)))
        }
    }
    // What is on the item and not wanted, by what it is (sweep of
    // 2026-12-30): a fractured mod stays for good, so it holds its slot and
    // no removal counts on it; a crafted one counts for the crafted limit.
    var keptLines = function (m) {
        var k = sd[m.t].keep
        for (var q = 0; q < k.length; q++) if (k[q].hasLines === m.lines) return true
        return false
    }
    var craftedJunk = []
    for (var fm = 0; fm < item.mods.length; fm++) {
        var fmod = item.mods[fm]
        if (keptLines(fmod)) continue
        if (fmod.crafted && !fmod.fractured) craftedJunk.push(fmod)
        if (!fmod.fractured) continue
        var fs2 = sd[fmod.t]
        fs2.fixed = (fs2.fixed || 0) + 1
        fs2.junk = Math.max(0, fs2.junk - 1)
        var wrongTier = false
        for (var fw = 0; fw < fs2.missing.length; fw++) if (fs2.missing[fw].status === "has" && fs2.missing[fw].hasLines === fmod.lines) wrongTier = true
        if (wrongTier) { fs2.wrong = Math.max(0, fs2.wrong - 1); bad.push(label(fmod.lines) + " is fractured in a lower tier than you want: it stays as it is for good.") }
        var alsoOn = 0
        for (var fa = 0; fa < alloyMissing.length; fa++) if (alloyMissing[fa].t === fmod.t) alsoOn++
        for (var fb = 0; fb < bloodMissing.length; fb++) if (bloodMissing[fb].t === fmod.t) alsoOn++
        if (wrongTier) {}
        else if (fs2.fixed + fs2.keep.length + fs2.missing.length + alsoOn > fs2.cap) bad.push(label(fmod.lines) + " is fractured: it stays for good and holds a " + sideName(fmod.t) + " slot, so the " + sideName(fmod.t, true) + " you want do not all fit.")
        fs2.remove = Math.max(0, Math.min(fs2.junk, Math.max(fs2.wrong, fs2.used + fs2.missing.length - fs2.cap)))
    }
    // Crafted mods (essences' and alloys'): an item holds one, two with
    // Astrid's Creativity in a socket (weapons and armour; one per item).
    var craftedMax = item.craftedMax || 1
    var canAstrid = socketed
    var maxCrafted = Math.max(craftedMax, canAstrid ? 2 : 1)
    var craftedKept = []
    for (var ck = 0; ck < 2; ck++) for (var ck2 = 0; ck2 < sd[sides[ck]].keep.length; ck2++) {
        var kr = sd[sides[ck]].keep[ck2]
        for (var ck3 = 0; ck3 < item.mods.length; ck3++) if (item.mods[ck3].crafted && item.mods[ck3].lines === kr.hasLines) craftedKept.push(kr)
    }
    var firstEss = item.rarity === "Normal" || item.rarity === "Magic" ? essencesFor(p, sd.p.missing.concat(sd.s.missing), false) : []
    // The other essence-only mods come by their Perfect essence on the Rare item.
    for (var e2 = 0; e2 < 2; e2++) {
        var es2 = sd[sides[e2]], keepE = []
        for (var e3 = 0; e3 < es2.missing.length; e3++) {
            var er = es2.missing[e3]
            if (!er.alts && rareOnly(er).length && !(firstEss.length && firstEss[0].row.key === er.key)) { er.eat = rareOnly(er); er.eatKind = "essence"; alloyMissing.push(er) }
            else keepE.push(er)
        }
        if (keepE.length !== es2.missing.length) {
            es2.missing = keepE
            es2.remove = Math.max(0, Math.min(es2.junk, Math.max(es2.wrong, es2.used + es2.missing.length - es2.cap)))
        }
    }
    // A Magic item's essence gives a crafted mod too: left out when it
    // would take the place an alloy's mod needs.
    var essOk = craftedKept.length + alloyMissing.length < maxCrafted
    var craftedRows = craftedKept.concat(essOk && firstEss.length ? [firstEss[0].row] : []).concat(alloyMissing)
    var astrid = craftedRows.length >= 2 && craftedMax < 2 && canAstrid
    if (craftedKept.length + alloyMissing.length > maxCrafted) bad.push("You want " + (craftedKept.length + alloyMissing.length) + " crafted mods (" + names(craftedKept.concat(alloyMissing)) + "): an item holds one" + (canAstrid ? ", two with Astrid's Creativity in a socket." : "; this item class has no socket for Astrid's Creativity, which allows a second."))
    // Desecration: an item holds one desecrated mod, and only desecration
    // gives a mod of the Abyssal Lords.
    var lordMissing = [], lordKept = 0, desOn = null
    for (var li = 0; li < 2; li++) {
        var ls = sd[sides[li]]
        for (var lm = 0; lm < ls.missing.length; lm++) if (ls.missing[lm].lord) lordMissing.push(ls.missing[lm])
        for (var lk = 0; lk < ls.keep.length; lk++) if (ls.keep[lk].lord) lordKept++
    }
    for (var dr = 0; dr < st.rows.length; dr++) {
        var drow = st.rows[dr]
        if (drow.status !== "has" || !drow.hasDesecrated) continue
        var kept = drow.min !== null && (drow.min === 0 || (drow.hasTier !== null && drow.hasTier <= drow.min))
        desOn = { t: drow.t, keep: kept, wrong: drow.min !== null && !kept, name: label(drow.hasLines) }
    }
    for (var du = 0; du < st.unknown.length; du++) if (st.unknown[du].desecrated) desOn = { t: st.unknown[du].t, keep: false, wrong: false, name: label(st.unknown[du].lines) }
    if (lordMissing.length + lordKept > 1) bad.push("You want " + (lordMissing.length + lordKept) + " mods of the Abyssal Lords: an item holds one desecrated mod.")
    else if (lordMissing.length === 1 && bone === "") bad.push(label(lordMissing[0].best.lines) + " only comes by desecration, and no bone works on this item class.")
    else if (lordMissing.length === 1 && desOn && desOn.keep) bad.push(label(lordMissing[0].best.lines) + " only comes by desecration, and the item's one desecrated mod (" + desOn.name + ") is one you want to keep.")
    // Wanted in any tier, but the item level caps the tiers that can roll.
    var capped = []
    var bestLevel = 0
    for (var ci = 0; ci < 2; ci++) for (var cm = 0; cm < sd[sides[ci]].missing.length; cm++) {
        var cr = sd[sides[ci]].missing[cm]
        if (cr.only || cr.top <= 1 || cr.reach === 0) continue
        capped.push(label(cr.best.lines) + " at T" + cr.top + " of " + cr.tiers)
        if (cr.topLevel > bestLevel) bestLevel = cr.topLevel
    }
    var cappedText = capped.length ? " Item level " + p.ilvl + " caps " + capped.slice(0, 2).join(" and ") + (capped.length > 2 ? " and more" : "") + ": the best tiers need item level " + bestLevel + "." : ""
    var removals = sd.p.remove + sd.s.remove
    var keepers = sd.p.keep.length + sd.s.keep.length
    var fresh = "a Normal or Magic " + p.base + (out.needLevel > 1 ? " of item level " + out.needLevel + " or more" : "")
    if (bad.length) out.verdict = { level: "bad", text: bad.join(" ") + (levelBad ? " Better start: " + fresh + "." : "") }
    else if (removals >= 3 || (removals >= 2 && keepers === 0)) out.verdict = { level: "poor", text: "Weak start: " + removals + " mods are in the way" + (keepers === 0 ? " and none of the wanted ones is on it" : "") + ". Easier: " + fresh + "." }
    else if (removals > 0) out.verdict = { level: "ok", text: "Workable: " + removals + (removals === 1 ? " mod is" : " mods are") + " in the way and must go first." + cappedText }
    else if (capped.length) out.verdict = { level: "ok", text: "Works, but only with low tiers." + cappedText }
    else out.verdict = { level: "good", text: keepers > 0 ? "Good start: " + keepers + " of " + wanted + " wanted mods are on it and nothing is in the way." : "Good start: nothing is in the way." }

    // ---- the steps
    var missing = sd.p.missing.length + sd.s.missing.length + bloodMissing.length + alloyMissing.length
    var push = function (s) {
        s.use = s.use || []
        s.alt = s.alt || ""
        s.why = s.why || ""
        if (s.chance === undefined) s.chance = null
        if (s.cost === undefined) s.cost = null
        // `brief` is what a later step shows; `chanceOf` what its chance means.
        if (s.brief === undefined) s.brief = s.why
        if (s.chanceOf === undefined) s.chanceOf = "Chance for a wanted mod"
        // The step's name for a choice: what it does, by its title.
        if (!s.id) {
            var t = s.title
            s.id = /^Make it Magic/.test(t) ? "magic" : /^Add the second/.test(t) ? "augment" : /^Make it Rare/.test(t) ? "rare"
                : /Serle's Triumph|Liquid Contempt/.test(t) ? "extra" : /^Remove the old desecrated/.test(t) ? "undes" : /^Remove what/.test(t) ? "remove"
                : /^Fill the free|^Add a /.test(t) ? "fill" : /^Last slot/.test(t) ? "bone" : /^Bloodmark/.test(t) ? "blood" : /^Finish/.test(t) ? "finish" : ""
        }
        s.ways = s.ways || []
        s.way = s.way || ""
        out.steps.push(s)
    }
    var used = function (name, kind) { return { name: name, kind: kind || "orb", price: price(name) } }
    var sum = function (list) { var t = 0; for (var k = 0; k < list.length; k++) { if (list[k].price === null) return null; t += list[k].price } return t }
    // A try's price, and with average rolls: 1/chance tries, each miss removed again.
    var average = function (uses, chance, missCost) {
        var one = sum(uses)
        if (one === null || !chance) return null
        var tries = 1 / chance
        return tries * one + (tries - 1) * (missCost || 0)
    }
    var annulCost = function () { var a = price("Orb of Annulment"); return a === null ? 0 : a }
    var state = function (isNow) { return isNow ? "now" : "later" }
    var nowTaken = false
    var take = function () { if (nowTaken) return false; nowTaken = true; return true }

    if (missing === 0) {
        out.done = true
        push({ state: "done", title: "Target reached: every wanted mod is on the item" })
        push({ state: "now", title: "Finish", why: "A Divine Orb rerolls the numbers of the mods inside their tiers. Then quality, sockets and runes. A Vaal Orb only if you accept that it can ruin the item.", use: [used("Divine Orb")], alt: [forgeText(p.cls), item.rarity === "Rare" ? sanctifyText(item) : ""].filter(function (x) { return x }).join(" ") })
        out.steps[out.steps.length - 1].cost = null
        return out
    }

    // The lord's mod comes by the bone at the end, not by an orb.
    var desRow = lordMissing.length > 0 ? lordMissing[0] : null
    if (desRow) {
        var rest = []
        for (var rm = 0; rm < sd[desRow.t].missing.length; rm++) if (sd[desRow.t].missing[rm].key !== desRow.key) rest.push(sd[desRow.t].missing[rm])
        sd[desRow.t].missing = rest
    }
    var lightUses = [used(OMEN_OF_LIGHT, "omen"), used("Orb of Annulment")]
    var swapDesecrated = !!desRow && !!desOn && !desOn.keep

    var magicEss = essencesFor(p, sd.p.missing.concat(sd.s.missing), false)
    var rareEss = essencesFor(p, sd.p.missing.concat(sd.s.missing), true)
    var essAdded = null

    // ---- rolls that add one random mod (transmutation, augmentation, regal)
    // The plan has to stay legal (MN's staff from a white base, 2026-12-30:
    // the cards showed four prefixes, and the alloy had no suffix to take).
    // A side whose slots are all planned takes only a wanted mod: the plan
    // counts on one there and says what a miss means. A side with room, or
    // one an alloy or a Bloodvial takes a mod from, may get any mod.
    var planned = {}
    var eaters = { p: 0, s: bloodMissing.length }
    for (var ea = 0; ea < alloyMissing.length; ea++) eaters[alloyMissing[ea].t]++
    var room = function (t) { return caps[t] - sd[t].keep.length - sd[t].missing.length - (desRow && desRow.t === t ? 1 : 0) - sd[t].junk }
    // An alloy (or a Bloodvial) needs a mod of this side to take, and none is there yet.
    var needsAny = function (t) { return eaters[t] > 0 && sd[t].junk === 0 }
    var eaterName = function (t) { for (var q = 0; q < alloyMissing.length; q++) if (alloyMissing[q].t === t) return alloyMissing[q].eat[0].name; return "the Bloodvial" }
    var essKey = magicEss.length && essOk && item.rarity !== "Rare" ? magicEss[0].row.key : ""
    // The missing mods of a side that a roll can give (not the essence's own).
    var rollable = function (t) {
        var o = []
        for (var q = 0; q < sd[t].missing.length; q++) { var w = sd[t].missing[q]; if (!w.only && w.reach > 0 && w.status === "want" && w.key !== essKey) o.push(w) }
        return o
    }
    var levelOf = function (row) { return row.min > 0 && row.minTier ? row.minTier.level : row.lowLevel }
    var hardest = function (rows) { var b = null; for (var q = 0; q < rows.length; q++) if (!b || levelOf(rows[q]) > levelOf(b)) b = rows[q]; return b }
    var orNames = function (rows) { var o = []; for (var q = 0; q < rows.length; q++) o.push(label(rows[q].best.lines)); return o.length > 1 ? o.slice(0, -1).join(", ") + " or " + o[o.length - 1] : o.join("") }
    var recount = function () {
        for (var q = 0; q < 2; q++) {
            var x3 = sd[sides[q]]
            x3.free = Math.max(0, x3.cap - x3.used)
            // The lord's mod is no longer among the missing ones (the bone
            // brings it), but it needs its slot.
            x3.remove = Math.max(0, Math.min(x3.junk, Math.max(x3.wrong, x3.used + x3.missing.length + (desRow && desRow.t === sides[q] ? 1 : 0) - x3.cap)))
        }
        removals = sd.p.remove + sd.s.remove
    }
    // A wanted mod the plan counts on from here on.
    var landed = function (row) {
        var x3 = sd[row.t], left2 = []
        for (var q = 0; q < x3.missing.length; q++) if (x3.missing[q].key !== row.key) left2.push(x3.missing[q])
        x3.missing = left2
        x3.keep.push(row)
        x3.used++
        planned[row.key] = true
        missing--
        recount()
    }
    // What a roll on these sides is counted as: { t, row } a wanted mod
    // (nothing else fits there), { t, row: null } any mod, and `tight`
    // where it is in the way whatever comes. A transmutation aims at the
    // side that takes only a wanted mod (a miss costs a fresh base, not a
    // removal); a regal orb counts on the side with room.
    var randomMod = function (on, aim) {
        var strict = null, loose = ""
        for (var q = 0; q < on.length; q++) {
            var t3 = on[q]
            if (room(t3) > 0) { if (!loose || (needsAny(t3) && !needsAny(loose)) || (needsAny(t3) === needsAny(loose) && room(t3) > room(loose))) loose = t3 }
            else { var h3 = hardest(rollable(t3)); if (h3 && (!strict || levelOf(h3) > levelOf(strict))) strict = h3 }
        }
        if (strict && (aim || !loose)) return { t: strict.t, row: strict }
        if (loose) return { t: loose, row: null }
        return { t: on.length > 1 && room(on[1]) > room(on[0]) ? on[1] : on[0], row: null, tight: true }
    }
    // Books what the plan counts on, and gives the step's effect on the cards.
    var rolled = function (r) {
        if (r.row) { landed(r.row); return { fill: r.t === "p" ? { p: [r.row], s: [] } : { p: [], s: [r.row] } } }
        sd[r.t].used++
        sd[r.t].junk++
        recount()
        return { add: [{ t: r.t, kind: "new" }] }
    }
    var tightText = function (t) { return "Every " + sideName(t) + " slot is planned, so another " + sideName(t) + " is in the way" }
    var augmentStep = function (t) {
        var r = randomMod([t], true)
        var rl = rollable(t)
        // Nothing to gain: no mod of this side can be a wanted one, none is needed for an alloy.
        if (r.tight || (!r.row && rl.length === 0 && !needsAny(t))) return
        var au = bestOrb(p, st, "augment", [t], price, { skip: planned })
        var sure = !r.row && needsAny(t)
        var whyA = "The item has one mod: an Orb of Augmentation adds the other, a " + sideName(t) + "."
        if (r.row) whyA += " You still need " + names(sd[t].missing) + " there. " + tightText(t) + " and has to be removed again."
        else if (sure) whyA += " Any " + sideName(t) + " will do: " + eaterName(t) + " takes one mod away later, and this is the one it can have." + (rl.length ? " A wanted one (" + orNames(rl) + ") is a bonus." : "")
        else whyA += " You still need " + names(sd[t].missing) + " there; any other one is fine too, a slot stays free."
        push({ state: state(take()), title: "Add the second mod", why: whyA, chanceOf: sure ? "" : undefined, use: [used(au.name)], chance: sure ? 1 : au.share, cost: au.price, fx: rolled(r) })
    }

    // 1 · Magic
    if (item.rarity === "Normal") {
        var r1 = randomMod(["p", "s"], true)
        var o1 = r1.t === "p" ? "s" : "p"
        var tr = bestOrb(p, st, "transmute", ["p", "s"], price, r1.row ? { good: [r1.t] } : null)
        var why1 = "Adds one mod. A wanted one is a good start; any other is fine too, as long as slots stay free."
        if (r1.row) why1 = "Adds one mod. From this roll you need a wanted " + sideName(r1.t) + ": " + orNames(rollable(r1.t)) + ". " + tightText(r1.t) + ": take a fresh base then." + (room(o1) > 0 ? " A " + sideName(o1) + " is fine too: the Orb of Augmentation then has to bring the " + sideName(r1.t) + "." : "")
        push({ state: state(take()), title: "Make it Magic", why: why1, chanceOf: r1.row ? "Chance for a wanted " + sideName(r1.t) : undefined,
               alt: r1.row ? "Or buy a Magic " + p.base + " that already has " + (rollable(r1.t).length > 1 ? "one of them" : "it") + "." : "",
               use: [used(tr.name)], chance: tr.share, cost: tr.price, fx: rolled(r1) })
        augmentStep(o1)
    } else if (item.rarity === "Magic") push({ state: "done", title: "The item is Magic" })

    // 2 · Rare
    if (item.rarity === "Normal" || item.rarity === "Magic") {
        if (item.rarity === "Magic" && st.used.p + st.used.s === 1) augmentStep(st.used.p === 0 ? "p" : "s")
        if (magicEss.length && essOk) {
            var me = magicEss[0]
            essAdded = me.row
            push({ state: state(take()), title: "Make it Rare with a guaranteed mod", why: "This essence makes the item Rare and adds " + label(me.ess.lines) + " for sure: " + me.ess.lines.join(", ") + ".", use: [used(me.ess.name, "essence")], chance: 1, cost: price(me.ess.name),
                   alt: magicEss.length > 1 && magicEss[1].row.key !== me.row.key ? "Or " + magicEss[1].ess.name + " for " + label(magicEss[1].ess.lines) + "." : "",
                   fx: { add: [{ t: me.row.t, kind: "hit", row: me.row, crafted: true }] } })
            // That mod is on the item in the steps after it.
            landed(me.row)
        } else {
            var r4 = randomMod(["p", "s"], false)
            var rg = bestOrb(p, st, "regal", ["p", "s"], price, r4.row ? { good: [r4.t], skip: planned } : { skip: planned })
            push({ state: state(take()), title: "Make it Rare", why: "A regal orb makes the item Rare and adds one mod. No essence gives one of your wanted mods on this item class." + (r4.row ? " Every free slot is planned: a mod you do not want has to be removed again." : r4.tight ? " No slot is free for it: it has to be removed again." : ""),
                   use: [used(rg.name)], chance: rg.share, cost: rg.price, fx: rolled(r4) })
        }
    } else push({ state: "done", title: "The item is Rare" })

    var rare = item.rarity === "Rare"

    // One more slot
    if (extra && extra.on) push({ state: "done", title: "One more " + sideName(extra.t) + " is allowed on this item" })
    else if (extra && extra.kind === "rune") push({ state: state(rare && take()), title: "Socket Serle's Triumph: one more suffix",
        why: "You want " + caps.s + " suffixes, an item holds " + cap + ". The rune Serle's Triumph in a socket allows one more suffix. It needs a free socket (an Artificer's Orb adds one) and stays bound in it; only one fits an item.",
        brief: "Serle's Triumph in a socket allows the " + caps.s + "th suffix.", chanceOf: "", use: [used("Serle's Triumph", "rune")], chance: 1, cost: price("Serle's Triumph"), fx: { cap: { t: "s" } } })
    else if (extra) push({ state: state(rare && take()), title: "Potent Liquid Contempt: one more " + sideName(extra.t),
        why: "You want " + caps[extra.t] + " " + sideName(extra.t, true) + ", a jewel holds " + cap + ". Potent Liquid Contempt replaces one random mod of a Rare jewel with \"+1 " + (extra.t === "s" ? "Suffix" : "Prefix") + " Modifier allowed\" as a " + sideName(extra.t === "s" ? "p" : "s") + ", fractured: it stays for good and takes one " + sideName(extra.t === "s" ? "p" : "s") + " slot. It can also come the other way round, and it can hit a mod you want.",
        brief: "Potent Liquid Contempt gives the jewel one more " + sideName(extra.t) + ".", chanceOf: "", use: [used("Potent Liquid Contempt", "emotion")], chance: null, cost: price("Potent Liquid Contempt"), fx: { cap: { t: extra.t } } })

    // Two crafted mods: Astrid's Creativity (MN's staff, 2026-12-27).
    if (astrid) {
        var asUses = [used("Artificer's Orb"), used("Astrid's Creativity", "rune")]
        push({ id: "astrid", state: state(rare && take()), title: "Socket Astrid's Creativity: two crafted mods",
               why: "An item holds one crafted mod, and essences and alloys give crafted mods: " + names(craftedRows) + " are two. The rune Astrid's Creativity in a socket allows one more. It needs a free socket (an Artificer's Orb adds one" + (extra && extra.kind === "rune" ? "; Serle's Triumph needs a socket of its own" : "") + ") and stays bound in it; only one fits an item.",
               brief: "Astrid's Creativity in a socket: room for a second crafted mod.", chanceOf: "",
               use: asUses, chance: 1, alt: "With a free socket already, no Artificer's Orb is needed.", cost: sum(asUses) })
    }
    // A crafted mod you do not want holds the place of the crafted mod to
    // come: it goes first. (An alloy removes a mod before it adds its own,
    // but whether the game lets it be used on an item that is at its
    // crafted limit could not be checked: so the sure order.)
    var newCrafted = alloyMissing.length + (essOk && firstEss.length ? 1 : 0)
    for (var uc = 0; uc < craftedJunk.length && newCrafted > 0; uc++) {
        if (craftedKept.length + newCrafted + craftedJunk.length - uc <= (astrid || craftedMax >= 2 ? 2 : 1)) break
        var um = craftedJunk[uc], ux = sd[um.t]
        var unUses = [used(OMENS.annul[um.t], "omen"), used("Orb of Annulment")]
        var unHit = 1 / Math.max(1, ux.used - (ux.fixed || 0))
        push({ id: "uncraft" + (uc ? "-" + (uc + 1) : ""), state: state(rare && take()), title: "Remove the crafted " + label(um.lines) + " first",
               why: "An item holds " + (astrid || craftedMax >= 2 ? "two crafted mods" : "one crafted mod") + ", and " + label(um.lines) + " is crafted (an essence's or an alloy's mod) and not one you want: it has to go before " + names(alloyMissing.length ? alloyMissing : [firstEss[0].row]) + " can come. With the omen the orb removes one of the " + sideName(um.t, true) + " only." + (ux.keep.length > 0 ? " Risk: it can also hit " + names(ux.keep) + "." : ""),
               brief: "Orb of Annulment with an omen for the " + sideName(um.t, true) + ".", chanceOf: "Chance that it removes the crafted mod",
               use: unUses, chance: unHit, cost: average(unUses, unHit, 0), fx: { drop: { t: um.t, n: 1, name: label(um.lines) } } })
        ux.used--; ux.junk = Math.max(0, ux.junk - 1); ux.wrong = Math.max(0, ux.wrong - 1)
        recount()
    }
    // The alloys: each removes a random mod (a Crystallisation omen keeps
    // it to one side) and adds its crafted mod. Two ways (MN's staff,
    // 2026-12-27): first, with the omen, while a mod you do not need is
    // there; or last, on a full side, which has to give up one of its own
    // (no omen, but it can take a wanted one: MN lost Mana Regeneration).
    var alloyLater = []
    // A step before the removals took a mod away: which one is still there, only the next copy shows.
    var tookOne = false
    var fills = { p: 0, s: 0 }
    var alloyStep = function (arow, aw, late, onlyFirst) {
        var alloy = arow.eat[0]
        var word = arow.eatKind === "essence" ? "essence" : "alloy"
        var aid = "alloy" + (aw ? "-" + (aw + 1) : "")
        var at = arow.t, ao = at === "p" ? "s" : "p"
        var cnt = function (t) {
            var k = sd[t].keep.slice()
            var u = sd[t].used
            if (late) { for (var lf = 0; lf < fills[t]; lf++) k.push(sd[t].missing[lf]); u = Math.max(u + fills[t], caps[t]) }
            return { used: u, junk: Math.max(0, u - k.length), keep: k }
        }
        var ca = cnt(at), co = cnt(ao)
        // Every mod on the item is a wanted one (or it has none): the alloy
        // would take one of them. So it gets a mod to take first, on a side
        // with a free slot, best one that holds nothing you want (found by
        // the sweep of 2026-12-30: a second alloy took the first one's mod).
        if (!late && ca.junk === 0 && co.junk === 0 && ca.used < caps[at]) {
            var feed = co.keep.length < ca.keep.length && co.used < caps[ao] ? ao : at
            var fUses = [used(OMENS.exalt[feed], "omen"), used(ORBS.exalt[0][0])]
            push({ id: aid + "-any", state: state(rare && take()), title: "Add any " + sideName(feed) + " for the " + word + " to take",
                   why: alloy.name + " removes a random mod before it adds its own, and " + (ca.used + co.used > 0 ? "every mod on the item is one you want" : "the item has no mod yet") + ". Add any " + sideName(feed) + " first: with " + OMENS.crystal[feed] + " the alloy then takes one of the " + sideName(feed, true) + " only.",
                   brief: "Any " + sideName(feed) + " by an Exalted Orb, for the " + word + " to take.", chanceOf: "",
                   use: fUses, chance: 1, cost: sum(fUses), fx: { add: [{ t: feed, kind: "new" }] } })
            sd[feed].used++
            sd[feed].junk++
            recount()
            ca = cnt(at)
            co = cnt(ao)
        }
        // Last, on a side that holds only wanted mods: one more of any kind
        // goes on first, for the alloy to take (the side has a slot left
        // for it: the alloy's own).
        if (late && sd[at].junk === 0) {
            var lUses = [used(OMENS.exalt[at], "omen"), used(ORBS.exalt[0][0])]
            push({ id: aid + "-any", state: state(false), title: "Add any " + sideName(at) + " for the " + word + " to take",
                   why: alloy.name + " removes a random mod before it adds its own. Fill the last " + sideName(at) + " slot with any mod first (an Exalted Orb with " + OMENS.exalt[at] + "): on the full side the " + word + " takes one of the " + sideName(at, true) + ", with luck this one.",
                   brief: "Any " + sideName(at) + " by an Exalted Orb, for the " + word + " to take.", chanceOf: "",
                   use: lUses, chance: 1, cost: sum(lUses), fx: { add: [{ t: at, kind: "new" }] } })
            ca = { used: ca.used, junk: 1, keep: ca.keep }
        }
        // The side it takes from: its own (nothing moves), else the other
        // one if a mod there is not needed and its own side has room.
        var from = late || ca.junk > 0 || ca.used >= caps[at] ? at : co.junk > 0 ? ao : at
        var cf = from === at ? ca : co
        // A full side has to give up one of its own for the new mod: no
        // omen needed then.
        var full = from === at && ca.used >= caps[at]
        var aUses = full ? [used(alloy.name, arow.eatKind)] : [used(OMENS.crystal[from], "omen"), used(alloy.name, arow.eatKind)]
        var aHit = cf.used > 0 ? cf.junk / cf.used : null
        var aRisk = cf.keep.length > 0 && cf.junk < cf.used ? " Risk: it can also take " + names(cf.keep) + "." : ""
        var aWhy = alloy.name + " removes a random mod and adds " + arow.best.lines.join(", ") + " as a crafted " + sideName(at) + ", for sure."
        if (late) aWhy += " Fill the " + sideName(at, true) + " up to " + caps[at] + " first (any last one will do)."
        if (cf.used === 0) aWhy += " It needs a mod to remove: the item has no " + sideName(from) + " yet. Add any " + sideName(from) + " first (an Exalted Orb with " + OMENS.exalt[from] + "): the " + word + " then takes that one."
        else aWhy += (full ? " The " + sideName(at, true) + " are full, so it has to take one of them: the " + sideName(ao, true) + " are safe without an omen. " : " With " + OMENS.crystal[from] + " it takes one of the " + sideName(from, true) + " only: ") + cf.junk + " of the " + cf.used + " " + (cf.junk === 1 ? "is" : "are") + " one you do not need." + aRisk
        push({ id: aid, state: state(rare && !late && take()), title: alloy.name + ": " + label(arow.best.lines),
               ways: onlyFirst ? [] : [{ id: "first", label: "First, with an omen" }, { id: "last", label: "Last, on a full side" }], way: late ? "last" : "first",
               why: aWhy, brief: alloy.name + (full ? " on the full " + sideName(at, true) : " with " + OMENS.crystal[from]) + ": " + label(arow.best.lines) + ", crafted.",
               chanceOf: "Chance that it removes one you do not need",
               use: aUses, chance: cf.used === 0 ? null : aHit,
               alt: arow.eat.length > 1 ? "Or " + arow.eat[1].name + "." : late ? "First, with the omen, it can take the one you do not need for sure." : "The other way" + (word === "alloy" ? " (as in the Mobalytics caster staff guide)" : "") + ": fill the " + sideName(at, true) + " first, then the " + word + " has to take one of them, without an omen.",
               cost: sum(aUses), fx: { drop: { t: from, n: 1 }, add: [{ t: at, kind: "hit", row: arow, crafted: true }] } })
        if (late) return
        // The steps after it count with the swap.
        if (cf.used > 0) { sd[from].used--; if (sd[from].junk > 0) sd[from].junk--; tookOne = true }
        sd[at].used++
        // Its mod is a wanted one in the steps after it.
        sd[at].keep.push(arow)
        recount()
    }
    for (var aw = 0; aw < alloyMissing.length; aw++) {
        // One alloy a side can come last: a second one on the full side
        // would take the first one's mod as likely as any other (sweep of
        // 2026-12-30), so that one comes first, with the omen.
        var lateTaken = false
        for (var lt = 0; lt < alloyLater.length; lt++) if (alloyMissing[alloyLater[lt]].t === alloyMissing[aw].t) lateTaken = true
        if (way["alloy" + (aw ? "-" + (aw + 1) : "")] === "last" && !lateTaken) alloyLater.push(aw)
        else alloyStep(alloyMissing[aw], aw, false, lateTaken)
    }

    // 3 · what is in the way
    if (swapDesecrated) {
        push({ state: state(rare && take()), title: "Remove the old desecrated mod",
               why: "An item holds one desecrated mod: " + desOn.name + " has to go before " + label(desRow.best.lines) + " can come. With the omen the orb removes the desecrated mod for sure.",
               brief: "Orb of Annulment with " + OMEN_OF_LIGHT + ".", chanceOf: "Chance that it removes the desecrated mod",
               use: lightUses, chance: 1, cost: sum(lightUses), fx: { drop: { t: desOn.t, n: 1, des: true } } })
        // The steps after it count without that mod.
        var ds = sd[desOn.t]
        ds.junk--; ds.used--; ds.free++
        if (desOn.wrong) ds.wrong--
        ds.remove = Math.max(0, Math.min(ds.junk, Math.max(ds.wrong, ds.used + ds.missing.length + (desRow.t === desOn.t ? 1 : 0) - cap)))
        removals = sd.p.remove + sd.s.remove
    }
    // A side left as it is: what does not fit beside the mods in the way
    // is given up, the route goes on with the rest.
    for (var sk = 0; sk < 2; sk++) {
        var xs = sd[sides[sk]]
        if (xs.remove === 0 || !skip["remove-" + sides[sk]]) continue
        var dropped = [], fits = []
        for (var sm = 0; sm < xs.missing.length; sm++) (fits.length < xs.free && xs.missing[sm].status !== "has" ? fits : dropped).push(xs.missing[sm])
        xs.missing = fits
        xs.remove = 0
        push({ id: "remove-" + sides[sk], state: "skipped", title: "Remove what is in the way (" + sideName(sides[sk], true) + ")",
               why: "Left out: the " + sideName(sides[sk], true) + " in the way stay on the item." + (dropped.length ? " " + names(dropped) + " will not fit then; the route goes on with the rest." : ""),
               chance: null, cost: null })
        missing = sd.p.missing.length + sd.s.missing.length + bloodMissing.length + alloyMissing.length
        removals = sd.p.remove + sd.s.remove
        magicEss = essencesFor(p, sd.p.missing.concat(sd.s.missing), false)
        rareEss = essencesFor(p, sd.p.missing.concat(sd.s.missing), true)
    }
    // The plan counts with what a removal leaves (found by the sweep of
    // 2026-12-30: the cards kept the mod a Chaos Orb adds and put the wanted
    // ones beside it, more than a side holds). A mod that goes frees its
    // slot; a mod a Chaos Orb adds is counted like any other roll: any mod
    // where there is room, else a wanted one. Where neither fits, the Chaos
    // Orb only brings the next mod in the way: it is not offered there.
    var dropJunk = function (t, n) { var x4 = sd[t]; x4.used -= n; x4.junk -= n; x4.wrong = Math.max(0, x4.wrong - n); recount() }
    // The sides a Chaos Orb's new mod can land on: the one it took from, and the other if a slot is free there.
    var swapOn = function (t) { var o4 = t === "p" ? "s" : "p"; return sd[o4].used < caps[o4] ? [t, o4] : [t] }
    var swapFx = function (fx, t) {
        var got = randomMod(swapOn(t), false)
        // No planned room anywhere: it sits where the removed mod was (the next removal takes it).
        if (got.tight || sd[got.t].used >= caps[got.t]) got = { t: sd[t].used < caps[t] ? t : t === "p" ? "s" : "p", row: null }
        var one = rolled(got)
        if (one.add) fx.add = (fx.add || []).concat(one.add)
        if (one.fill) { fx.fill = fx.fill || { p: [], s: [] }; fx.fill.p = fx.fill.p.concat(one.fill.p); fx.fill.s = fx.fill.s.concat(one.fill.s) }
    }
    var ridsUsed = {}
    for (var round = 0; removals > 0 && round < 6; round++) {
        var side = sd.p.remove > 0 ? "p" : "s"
        var x2 = sd[side]
        // A fractured mod is not among those an orb can take.
        var hit = x2.junk / Math.max(1, x2.used - (x2.fixed || 0))
        var risk = x2.keep.length > 0 ? " Risk: it can also hit " + names(x2.keep) + "." : " Nothing you want is at risk."
        var goal = names(x2.missing.concat(desRow && desRow.t === side ? [desRow] : []))
        var count = x2.remove + (x2.remove === 1 ? " " + sideName(side) + " has" : " " + sideName(side, true) + " have")
        var odds = x2.junk + " of the " + x2.used + " " + sideName(side, true) + " " + (x2.junk === 1 ? "is" : "are") + " in the way."
        // An essence that swaps a mod of this side for a wanted one.
        var swap = null
        for (var e = 0; e < rareEss.length && !swap; e++) if (rareEss[e].row.t === side && !planned[rareEss[e].row.key]) swap = rareEss[e]
        // Its mod is crafted too: not when the crafted mods are already planned full.
        if (swap && craftedRows.length + craftedJunk.length >= (astrid || craftedMax >= 2 ? 2 : 1)) swap = null
        // Does a Chaos Orb's new mod fit anywhere once one mod is gone?
        x2.junk--; x2.used--
        var canSwap = !randomMod(swapOn(side), false).tight
        x2.junk++; x2.used++
        var ways = [{ id: "annul", label: "Annulment" }]
        if (canSwap) ways.push({ id: "chaos", label: "Chaos Orb" })
        // Omen of Whittling: the Chaos Orb takes the mod with the lowest
        // level, when that one is in the way (on this side).
        var low = lowest(p, st, item)
        var whittle = !!low && low.t === side && low.junk && canSwap && round === 0 && !tookOne && !swapDesecrated
        if (whittle) ways.push({ id: "whittle", label: "Chaos + Whittling" })
        if (swap) ways.push({ id: "essence", label: "Essence" })
        var rid = "remove-" + side
        if (ridsUsed[rid]) rid += "-" + (ridsUsed[rid] + 1)
        ridsUsed["remove-" + side] = (ridsUsed["remove-" + side] || 0) + 1
        var taken = (way[rid] === "chaos" && canSwap) || (way[rid] === "whittle" && whittle) || (way[rid] === "essence" && swap) ? way[rid] : "annul"
        // The other side's mods in the way go the same way (the cost counts them).
        var otherSide = side === "p" ? "s" : "p"
        var nSide = x2.remove, nOther = sd[otherSide].remove
        var alsoDrop = nOther > 0 ? [{ t: otherSide, n: nOther }] : []
        // The card shows both sides: say so (the step text named one side only).
        var alsoText = nOther > 0 ? " The same goes for " + nOther + " " + sideName(otherSide, nOther > 1) + " (with the omen for the " + sideName(otherSide, true) + ")." : ""
        if (taken === "whittle") {
            var wu = [used("Omen of Whittling", "omen"), used("Chaos Orb")]
            push({ id: rid, state: state(take()), title: "Swap the weakest mod", ways: ways, way: taken,
                   why: count + " to go, so that " + goal + " fits. With the Omen of Whittling the Chaos Orb removes the mod with the lowest level: here that is " + low.name + ", one you do not need. A new random mod takes its place in the same go." + (x2.remove > 1 ? " Copy the item after each try: the next lowest one may be one you want." : ""),
                   brief: "Chaos Orb with the Omen of Whittling: the lowest mod goes.", chanceOf: "Chance that it removes one in the way",
                   use: wu, chance: 1, alt: "Sure to hit the right mod, but the new one is random and can be in the way again.",
                   cost: sum(wu) === null ? null : sum(wu) * x2.remove, fx: { drop: nSide === 1 ? { t: side, n: 1, name: low.name } : { t: side, n: nSide } } })
            var wfx = out.steps[out.steps.length - 1].fx
            dropJunk(side, nSide)
            for (var wn = 0; wn < nSide; wn++) swapFx(wfx, side)
        } else if (taken === "chaos") {
            var cu = [used(OMENS.erase[side], "omen"), used("Chaos Orb")]
            push({ id: rid, state: state(take()), title: "Swap what is in the way", ways: ways, way: taken,
                   why: count + " to go, so that " + goal + " fits. A Chaos Orb removes one mod and adds a new random one in the same go; with the omen it takes one of the " + sideName(side, true) + " only: " + odds + " The new mod can be a wanted one, or one in the way again." + risk + alsoText,
                   brief: "Chaos Orb with an omen for the " + sideName(side, true) + ".", chanceOf: "Chance that it removes one in the way",
                   use: cu, chance: hit, alt: "No empty slot in between, but less control than removing and adding in two steps.",
                   cost: average(cu, hit, 0) === null ? null : average(cu, hit, 0) * removals, fx: { drop: { t: side, n: nSide }, drops: alsoDrop } })
            var cfx = out.steps[out.steps.length - 1].fx
            dropJunk(side, nSide)
            if (nOther > 0) dropJunk(otherSide, nOther)
            for (var cn = 0; cn < nSide; cn++) swapFx(cfx, side)
            for (var co2 = 0; co2 < nOther; co2++) swapFx(cfx, otherSide)
        } else if (taken === "essence") {
            var eu = [used(OMENS.crystal[side], "omen"), used(swap.ess.name, "essence")]
            push({ id: rid, state: state(take()), title: "Swap what is in the way for " + label(swap.ess.lines), ways: ways, way: taken,
                   why: count + " to go. " + swap.ess.name + " removes one mod and adds " + swap.ess.lines.join(", ") + " for sure; with the omen it takes one of the " + sideName(side, true) + " only: " + odds + risk,
                   brief: swap.ess.name + " with an omen for the " + sideName(side, true) + ".", chanceOf: "Chance that it removes one in the way",
                   use: eu, chance: hit, alt: "A miss costs a wanted mod and the essence's mod takes its place.",
                   cost: sum(eu), fx: { drop: { t: side, n: 1 }, add: [{ t: side, kind: "hit", row: swap.row }] } })
            // That mod is on the item in the steps after it.
            dropJunk(side, 1)
            landed(swap.row)
        } else {
            var uses = [used(OMENS.annul[side], "omen"), used("Orb of Annulment")]
            var alt = swap ? "Or " + swap.ess.name + ": it removes one mod, then adds " + label(swap.ess.lines) + " for sure." : "Without the omen the orb picks from all " + (st.used.p + st.used.s) + " mods."
            push({ id: rid, state: state(take()), title: "Remove what is in the way", ways: ways, way: taken,
                   why: count + " to go, so that " + goal + " fits. With the omen the orb removes one of the " + x2.used + " " + sideName(side, true) + " only: " + odds + risk + alsoText,
                   brief: "Orb of Annulment with an omen for the " + sideName(side, true) + ".", chanceOf: "Chance that it removes one in the way",
                   use: uses, chance: hit, alt: alt, cost: average(uses, hit, 0) === null ? null : average(uses, hit, 0) * removals, fx: { drop: { t: side, n: nSide }, drops: alsoDrop } })
            dropJunk(side, nSide)
            if (nOther > 0) dropJunk(otherSide, nOther)
        }
    }

    // 4 · fill, and 5 · the last slot
    var desecrated = false
    for (var d = 0; d < item.mods.length; d++) if (item.mods[d].desecrated) desecrated = true
    var lastByBone = bone !== "" && (!desecrated || swapDesecrated)
    // The side to fill first: where more is missing and a slot is free.
    var order = sd.s.missing.length > sd.p.missing.length ? ["s", "p"] : ["p", "s"]
    var canFill = function (t) { return sd[t].missing.length > 0 && (sd[t].free > 0 || !rare) && !(rare && sd[t].remove > 0) }
    var fillSide = canFill(order[0]) ? order[0] : canFill(order[1]) ? order[1] : sd[order[0]].missing.length > 0 ? order[0] : order[1]
    var other = fillSide === "p" ? "s" : "p"
    var needOmen = function (t) { return !rare || sd[t === "p" ? "s" : "p"].free > 0 }
    // The last missing mod comes by a bone (the side filled last).
    var lastSide = desRow ? desRow.t : sd[other].missing.length > 0 ? other : fillSide
    fills = { p: sd.p.missing.length, s: sd.s.missing.length }
    if (lastByBone && !desRow) fills[lastSide]--
    var fillCount = fills.p + fills.s
    if (fillCount > 0) {
        if (fills[fillSide] === 0) { fillSide = other; other = fillSide === "p" ? "s" : "p" }
        var ex = bestOrb(p, st, "exalt", [fillSide], price, { skip: planned })
        var exUses = needOmen(fillSide) ? [used(OMENS.exalt[fillSide], "omen"), used(ex.name)] : [used(ex.name)]
        var isNow = rare && canFill(fillSide) && take()
        var plain = ORBS.exalt[0][0]
        // With average rolls: each wanted mod that lands leaves fewer to hit.
        var fillCost = 0
        for (var fs = 0; fs < 2 && fillCost !== null; fs++) {
            var t2 = sides[fs]
            if (fills[t2] === 0) continue
            var o2 = t2 === fillSide ? ex : bestOrb(p, st, "exalt", [t2], price, { skip: planned })
            var u2 = [used(OMENS.exalt[t2], "omen"), used(o2.name)]
            var k2 = sd[t2].missing.length
            for (var j2 = 0; j2 < fills[t2] && fillCost !== null; j2++) {
                var a2 = average(u2, o2.share * (k2 - j2) / k2, annulCost())
                fillCost = a2 === null ? null : fillCost + a2
            }
        }
        var n1 = sd[fillSide].missing.length
        push({ state: state(isNow), title: fillCount > 1 || !isNow ? "Fill the free slots" : "Add a " + sideName(fillSide),
               why: "You still need " + names(sd[fillSide].missing) + (n1 > 2 ? ", all " : n1 === 2 ? ", both " : ", a ") + sideName(fillSide, n1 > 1) + "." + (needOmen(fillSide) ? " The omen makes the orb add a " + sideName(fillSide) + " for sure." : " Only a " + sideName(fillSide) + " fits now, so no omen is needed.") + " A miss fills the slot and has to be removed again." + (sd[other].missing.length > 0 ? " After that: " + names(sd[other].missing) + " (" + sideName(other) + ")." : ""),
               brief: "Exalted orbs" + (needOmen(fillSide) ? " with an omen for the side" : "") + ": " + names(sd[fillSide].missing) + (fills[other] > 0 ? ", then " + names(sd[other].missing) : "") + ".",
               use: exUses, chance: ex.share,
               alt: (fills[fillSide] >= 2 ? "Two at once: with the Omen of Greater Exaltation as well, a Perfect Exalted Orb adds two " + sideName(fillSide, true) + ". " : "") + (needOmen(fillSide) ? "Cheaper, less sure: " + plain + " alone can also add a " + sideName(other) + "." : (ex.name !== plain ? "Cheaper, lower tiers too: " + plain + "." : "")),
               cost: fillCost, fx: { fill: { p: sd.p.missing.slice(0, fills.p), s: sd.s.missing.slice(0, fills.s) } } })
    }
    for (var al2 = 0; al2 < alloyLater.length; al2++) alloyStep(alloyMissing[alloyLater[al2]], alloyLater[al2], true)
    // Omen of Abyssal Echoes (MN's staff, 2026-12-27): the three offers at
    // the Well of Souls can be rolled once more, two looks for one bone.
    // The bone comes after the fills: an omen for its side only if the
    // other side still has a free slot then.
    var lateOn = { p: false, s: false }
    for (var lo2 = 0; lo2 < alloyLater.length; lo2++) lateOn[alloyMissing[alloyLater[lo2]].t] = true
    var boneOmen = function (t) { var o3 = t === "p" ? "s" : "p"; return !lateOn[o3] && sd[o3].free - fills[o3] > 0 }
    var echo = way.bone === "echo"
    var boneWays = [{ id: "plain", label: "Bone" }, { id: "echo", label: "Bone + Abyssal Echoes" }]
    var echoed = function (c) { return echo && c !== null ? 1 - Math.pow(1 - c, 2) : c }
    var echoText = function () { return echo ? " With the Omen of Abyssal Echoes you can roll the three offers once more if none fits: two looks for one bone." : "" }
    if (lastByBone && desRow) {
        // A lord's mod: the lord's omen (weapons and jewellery) puts one of
        // that lord's mods among the three; on armour the three come from
        // the whole pool and all lords.
        var lordOmen = bone !== "Rib" ? LORD_OMENS[desRow.lord] : ""
        var what = label(desRow.best.lines)
        var lordAll = 0, poolAll = 0
        for (var lr = 0; lr < st.rows.length; lr++) {
            var r2 = st.rows[lr]
            if (r2.t !== lastSide || r2.status === "has" || r2.reach === 0) continue
            if (r2.lord) { if (!lordOmen || r2.lord === desRow.lord) lordAll += r2.reach }
            else if (!r2.only) poolAll += r2.reach
        }
        var lordGood = desRow.min > 0 ? Math.max(0, Math.min(desRow.min, desRow.tiers) - desRow.top + 1) : desRow.reach
        var oneLord = lordOmen ? (lordAll > 0 ? lordGood / lordAll : 0) : (lordAll + poolAll > 0 ? lordGood / (lordAll + poolAll) : 0)
        var seen = lordOmen ? oneLord : 1 - Math.pow(1 - oneLord, 3)
        var lordUses = []
        if (boneOmen(lastSide)) lordUses.push(used(OMENS.bone[lastSide], "omen"))
        if (lordOmen) lordUses.push(used(lordOmen, "omen"))
        if (echo) lordUses.push(used("Omen of Abyssal Echoes", "omen"))
        lordUses.push(used("Preserved " + bone, "bone"))
        seen = echoed(seen)
        var lordNow = rare && fillCount === 0 && sd[lastSide].free > 0 && sd[lastSide].remove === 0 && take()
        var again = sum(lightUses)
        push({ state: state(lordNow), title: "Last slot: desecrate for " + what,
               why: "Only desecration gives this mod of " + desRow.lord + ". Use the bone on the item, then reveal it at the Well of Souls: you choose one of three mods." + (lordOmen ? " " + lordOmen + " puts a mod of " + desRow.lord + " among the three." : " The omens that call a lord's mod work on weapons and jewellery only: here the three come from the whole pool.") + (boneOmen(lastSide) ? " The other omen makes it a " + sideName(lastSide) + "." : "") + echoText(), ways: boneWays, way: echo ? "echo" : "plain",
               brief: "Desecrate with a Preserved " + bone + (lordOmen ? " and " + lordOmen : "") + ", then choose " + what + " at the Well of Souls.",
               chanceOf: "Chance that " + what + " is among the three",
               use: lordUses, chance: seen,
               alt: "A miss: take the best of the three, or remove it with " + OMEN_OF_LIGHT + " and an Orb of Annulment and desecrate again." + (lordOmen ? "" : " An Ancient " + bone + " leaves out mods below level 40: better odds, higher price."),
               cost: average(lordUses, seen, again === null ? annulCost() : again), fx: { fill: lastSide === "p" ? { p: [desRow], s: [] } : { p: [], s: [desRow] }, des: true } })
    } else if (lastByBone) {
        var lastRows = sd[lastSide].missing
        var deep = false
        for (var l = 0; l < lastRows.length; l++) if (lastRows[l].min > 0 && lastRows[l].minTier && lastRows[l].minTier.level >= 40) deep = true
        var tier = p.ilvl <= 64 && !deep ? "Gnawed" : deep ? "Ancient" : "Preserved"
        var one = rollShare(p, st, [lastSide], tier === "Ancient" ? 40 : 0, { skip: planned })
        var three = echoed(1 - Math.pow(1 - one, 3))
        var boneUses = boneOmen(lastSide) ? [used(OMENS.bone[lastSide], "omen"), used(tier + " " + bone, "bone")] : [used(tier + " " + bone, "bone")]
        var boneRow = lastRows.slice(fills[lastSide], fills[lastSide] + 1)
        if (echo) boneUses.splice(boneUses.length - 1, 0, used("Omen of Abyssal Echoes", "omen"))
        var lastNow = rare && fillCount === 0 && canFill(lastSide) && take()
        push({ state: state(lastNow), title: "Last slot: pick 1 of 3",
               why: "Desecrate the item with the bone, then reveal it at the Well of Souls: you choose one of three mods. Best odds for " + (boneRow.length ? names(boneRow) : "the last missing mod") + "." + (boneOmen(lastSide) ? " The omen makes it a " + sideName(lastSide) + "." : " The " + sideName(lastSide === "p" ? "s" : "p", true) + " are full by then, so it can only be a " + sideName(lastSide) + ": no omen needed.") + (tier === "Ancient" ? " An Ancient bone gives mods of level 40 or more only." : "") + echoText(), ways: boneWays, way: echo ? "echo" : "plain",
               brief: "Desecrate with a " + tier + " " + bone + " and choose one of three mods at the Well of Souls.", chanceOf: "Chance that one of the three is wanted",
               use: boneUses, chance: three,
               alt: "Mods of the Abyssal Lords can be among the three too: they are in the pool, marked DESECRATED.",
               cost: average(boneUses, three, annulCost()), fx: { fill: lastSide === "p" ? { p: lastRows.slice(fills.p, fills.p + 1), s: [] } : { p: [], s: lastRows.slice(fills.s, fills.s + 1) }, des: true } })
    }
    if (bloodMissing.length > 0) {
        var faction = bloodMissing[0].blood
        var vial = VIALS[faction] || "Bloodvial"
        var bloodAll = 0, bloodGood = 0
        for (var br = 0; br < st.rows.length; br++) {
            var b2 = st.rows[br]
            if (b2.blood !== faction || b2.status === "has" || b2.reach === 0) continue
            bloodAll += b2.reach
            for (var bw = 0; bw < bloodMissing.length; bw++) if (bloodMissing[bw].key === b2.key) bloodGood += b2.reach
        }
        var bloodChance = bloodAll > 0 ? bloodGood / bloodAll : 0
        var bloodNow = rare && fillCount === 0 && !(lastByBone && sd[lastSide].missing.length > 0) && take()
        push({ state: state(bloodNow), title: "Bloodmark: " + names(bloodMissing),
               why: "Only the league's " + vial + " gives this mod. Use it on a suffix you do not need: the suffix gets a Bloodmark. Then reforge the item at the Reforging Bench: the marked suffix becomes a random mod \"of Blood\" of the " + faction + ", fractured, so no orb changes it again. The bench takes an item for this once only, so mark first, then reforge. The item needs a suffix to mark: add any with an Exalted Orb if it has none to spare.",
               brief: vial + " on a spare suffix, then the Reforging Bench: a random mod of Blood, fractured.", chanceOf: "Chance that the mod of Blood is the wanted one",
               use: [used(vial, "vial")], chance: bloodChance,
               alt: bloodMissing.length > 1 ? "You want " + bloodMissing.length + " mods of Blood: each needs its own marked suffix before the one reforge." : "A miss stays on the item for good: a fractured mod cannot be removed.",
               cost: price(vial), fx: { mark: { t: "s", rows: bloodMissing } } })
    }
    push({ state: "later", title: "Finish", why: "Divine Orb for better numbers, then quality, sockets and runes." + likeText(choice && choice.like), cost: 0, alt: forgeText(p.cls) })
    // What the person left out; then the first open step leads (also when
    // nothing fits now: a full side of wanted mods).
    var lead = false
    for (var f = 0; f < out.steps.length; f++) {
        var fs2 = out.steps[f]
        if ((fs2.state === "now" || fs2.state === "later") && skip[fs2.id] && fs2.id !== "finish") fs2.state = "skipped"
        if (fs2.state === "now") lead = true
    }
    if (!lead) for (var f2 = 0; f2 < out.steps.length; f2++) if (out.steps[f2].state === "later") { out.steps[f2].state = "now"; break }

    var totalCost = 0
    for (var c = 0; c < out.steps.length; c++) {
        if (out.steps[c].state !== "now" && out.steps[c].state !== "later") continue
        if (out.steps[c].cost === null) { totalCost = null; break }
        totalCost += out.steps[c].cost
    }
    out.total = totalCost
    return out
}

/// What changed between two copies of the same item (null if it is
/// another item): the mods that came, went or changed their tier, each
/// with whether it is wanted.
function changes(p, before, after, wants) {
    if (!before || !after || before.base !== after.base || before.ilvl !== after.ilvl) return null
    wants = wants || {}
    var a = matchMods(p, before), b = matchMods(p, after)
    var idOf = function (m) { return m.key || m.mod.lines.join("|") }
    var find = function (list, id) { for (var i = 0; i < list.length; i++) if (idOf(list[i]) === id) return list[i]; return null }
    var isWanted = function (m) {
        if (!m.key || !Object.prototype.hasOwnProperty.call(wants, m.key)) return false
        var w = Number(wants[m.key]) || 0
        return w === 0 || (m.tier !== null && m.tier <= w)
    }
    var out = { lines: [], rarity: before.rarity !== after.rarity ? after.rarity : "" }
    var text = function (m) { return label(m.mod.lines) + (m.tier !== null ? " T" + m.tier : "") }
    for (var i = 0; i < b.length; i++) {
        var was = find(a, idOf(b[i]))
        if (!was) out.lines.push({ kind: "add", text: text(b[i]), wanted: isWanted(b[i]) })
        else if (was.tier !== b[i].tier || was.mod.lines.join("|") !== b[i].mod.lines.join("|")) out.lines.push({ kind: "change", text: text(b[i]), wanted: isWanted(b[i]) })
    }
    for (var j = 0; j < a.length; j++) if (!find(b, idOf(a[j]))) out.lines.push({ kind: "gone", text: text(a[j]), wanted: isWanted(a[j]) })
    if (out.lines.length === 0 && !out.rarity) return null
    return out
}

/// "12 %", "< 1 %".
function percent(share) {
    if (share === null || share === undefined) return ""
    var v = share * 100
    if (v > 0 && v < 1) return "< 1 %"
    return Math.round(v) + " %"
}

// ---------------------------------------------------------------- ways and cards
//
// MN, 2026-12-27: "wieso ist mein crafting helfer nicht so aufgebaut wie
// du das oben im visual gezeigt hast?" and "der crafting helfer muss alle
// diese wege kennen und ich muss aussuchen können was ich machen will".
// So the route comes in ways the person picks from (`ways`, `way`), and
// every step carries the item as it looks after it (`slots`, a card per
// step); steps repeated until a hit share a `loop`.

// The mod on the item with the lowest level (what the Omen of Whittling
// makes a Chaos Orb take), or null if levels are not known or two share it.
function lowest(p, st, item) {
    var best = null, tie = false
    for (var r = 0; r < st.rows.length; r++) {
        var row = st.rows[r]
        if (row.status !== "has" || row.hasTier === null) continue
        var gr = null
        for (var g = 0; g < p.groups.length && !gr; g++) if (p.groups[g].key === row.key) gr = p.groups[g]
        if (!gr || row.hasTier < 1 || row.hasTier > gr.tiers.length) continue
        var level = gr.tiers[row.hasTier - 1].level
        var junk = row.min === null || (row.min > 0 && row.hasTier > row.min)
        if (!best || level < best.level) { best = { t: row.t, level: level, junk: junk, name: label(row.hasLines || row.best.lines) }; tie = false }
        else if (level === best.level) tie = true
    }
    // A mod the data does not know may be the lowest one.
    if (st.unknown.length > 0) return null
    for (var f = 0; f < item.mods.length; f++) if (item.mods[f].fractured) return null
    return tie ? null : best
}

// The Forgemarks of an item class: plain, Greater (mods of level 35 or
// more), Perfect (50 or more). The guide's names (Conquerors of Wraeclast).
function forgemarks(cls) {
    if (/^(Amulet|Ring)$/.test(cls)) return ["Vermilion Gold", "Auric Gold", "Eternal Gold"]
    if (/^(Body Armour|Helmet|Gloves|Boots|Shield|Focus|Belt)$/.test(cls)) return ["Scarlet Hide", "Incurable Hide", "Undying Hide"]
    if (boneFor(cls) === "Jawbone") return ["Crimson Iron", "Sanguine Iron", "Sovereign Iron"]
    return null
}

// Perfect essences that the crafting data lacks (Path of Building's
// Essence.lua has no Essence of the Infinite), from poe2db.tw, 2026-12-27.
var MORE_ESSENCES = [
    { name: "Perfect Essence of the Infinite", cls: "Amulet", t: "s", lines: ["(7-10)% increased Strength, Dexterity or Intelligence"] }
]

// The essences that work on a Rare and add a mod on side `t` of this
// class (they reset a slot in a loop), cheapest first; not `notKey`.
function resetEssences(p, t, notKey, price) {
    var out = []
    for (var g = 0; g < p.groups.length; g++) {
        var gr = p.groups[g]
        if (gr.t !== t || !gr.ess || gr.key === notKey || gr.lord || gr.blood) continue
        for (var e = 0; e < gr.ess.length; e++) if (gr.ess[e].rare && !/Breach/.test(gr.ess[e].name)) out.push({ name: gr.ess[e].name, lines: gr.ess[e].lines, price: price(gr.ess[e].name) })
    }
    for (var m = 0; m < MORE_ESSENCES.length; m++) if (MORE_ESSENCES[m].cls === p.cls && MORE_ESSENCES[m].t === t) out.push({ name: MORE_ESSENCES[m].name, lines: MORE_ESSENCES[m].lines, price: price(MORE_ESSENCES[m].name) })
    out.sort(function (a, b) { return (a.price === null ? 1e9 : a.price) - (b.price === null ? 1e9 : b.price) })
    return out
}

function stepOf(s) {
    var d = { state: "later", title: "", why: "", brief: "", chanceOf: "Chance for a wanted mod", use: [], alt: "", chance: null, cost: null, id: "", ways: [], way: "", loop: "", fx: null, warn: "" }
    for (var k in s) d[k] = s[k]
    if (!s.brief) d.brief = d.why
    return d
}

// Where each side stands for the ways below: the one wanted mod still
// missing, and what is on the item.
function wayFacts(p, item, st, sd) {
    var miss = sd.p.missing.concat(sd.s.missing)
    if (item.rarity !== "Rare" || miss.length !== 1) return null
    var row = miss[0]
    if (row.only || row.lord || row.blood || row.alts) return null
    var t = row.t, o = t === "p" ? "s" : "p"
    var f = { row: row, t: t, o: o, fixed: { p: 0, s: 0 }, fixedWanted: 0, fixedJunk: 0, des: null, crafted: null, mods: item.mods.length, keepers: [] }
    var got = matchMods(p, item)
    for (var i = 0; i < got.length; i++) {
        var m = got[i].mod
        var r = null
        for (var k = 0; k < st.rows.length && !r; k++) if (st.rows[k].key === got[i].key) r = st.rows[k]
        var wanted = !!r && r.min !== null && (r.min === 0 || (got[i].tier !== null && got[i].tier <= r.min))
        if (m.fractured) { f.fixed[m.t]++; if (wanted) f.fixedWanted++; else f.fixedJunk++ }
        if (m.desecrated) f.des = { t: m.t, wanted: wanted, name: label(m.lines) }
        if (m.crafted) f.crafted = { t: m.t, name: label(m.lines) }
        if (wanted && !m.fractured) f.keepers.push({ t: m.t, name: label(m.lines) })
    }
    return f
}

// The bone for one slot of side `t` and its chance that one of the three
// is the wanted mod.
function boneTry(p, st, row, t, price) {
    var bone = boneFor(p.cls)
    var deep = row.min > 0 && row.minTier && row.minTier.level >= 40
    var tier = p.ilvl <= 64 && !deep ? "Gnawed" : deep ? "Ancient" : "Preserved"
    var one = rollShare(p, st, [t], tier === "Ancient" ? 40 : 0)
    return { name: tier + " " + bone, tier: tier, chance: 1 - Math.pow(1 - one, 3), price: price(tier + " " + bone) }
}

function used2(name, kind, price) { return { name: name, kind: kind || "orb", price: price(name) } }
// Several of one item ("Eternal Gold ×2"): the price is for all of them.
function manyOf(name, kind, n, price) { var one = price(name); return { name: name, kind: kind, price: one === null ? null : one * n, count: n } }
function sumOf(list) { var t = 0; for (var k = 0; k < list.length; k++) { if (list[k].price === null) return null; t += list[k].price } return t }
// Sums with unknown prices left out, and whether one was.
function knownSum(list) { var t = 0, gap = false; for (var k = 0; k < list.length; k++) { if (list[k].price === null) gap = true; else t += list[k].price } return { v: t, gap: gap } }

/// Fix two mods with Forgemarks at the Reforging Bench, then roll the
/// last slot of that side again and again: a desecration (side's
/// Necromancy omen and a bone, 1 of 3 at the Well of Souls), and after a
/// miss a Perfect Essence of that side, which must take the miss because
/// the side is full. MN's "version 1", 2026-12-27. null where it does not fit.
function lockWay(p, item, st, sd, price) {
    var f = wayFacts(p, item, st, sd)
    if (!f) return null
    var marks = forgemarks(p.cls)
    var bone = boneFor(p.cls)
    if (!marks || !bone) return null
    var t = f.t, o = f.o, row = f.row
    var cap = slotsOf({ rarity: "Rare" }, p.cls)
    // Nothing wanted on the side to fix (a marked mod is rerolled), no
    // desecrated mod on the other side (one per item), no fixed junk
    // beyond the side's own.
    if (sd[t].keep.length > 0 || sd[o].missing.length > 0) return null
    if (f.des && f.des.t !== t) return null
    if (f.fixed[o] > 0 && f.fixedJunk > f.fixed[t]) return null
    // The reset is an essence, and its mod is crafted: not beside a crafted
    // mod that stays on the other side (an item holds one; sweep of 2026-12-30).
    if (f.crafted && f.crafted.t !== t && (item.craftedMax || 1) < 2) return null
    var ess = resetEssences(p, t, row.key, price)
    if (ess.length === 0) return null
    var need = Math.max(0, cap - 1 - f.fixed[t])
    var free = { p: Math.max(0, cap - st.used.p), s: Math.max(0, cap - st.used.s) }
    var steps = []
    // 1 · every slot full (the bench and the loop need a full item).
    if (free.p + free.s > 0) {
        var uses = []
        var sides = []
        if (free[o] > 0) sides.push(o)
        if (free[t] > 0) sides.push(t)
        for (var i = 0; i < sides.length; i++) {
            var x = sides[i], n = free[x]
            // One side open: an Exalted Orb can only land there, no omen
            // (MN, 2026-12-27). Both open: the side's omen.
            if (i === 0 && sides.length > 1) uses.push(used2(OMENS.exalt[x], "omen", price))
            if (n >= 2) uses.push(used2("Omen of Greater Exaltation", "omen", price))
            uses.push(used2("Greater Exalted Orb", "orb", price))
        }
        steps.push(stepOf({ id: "lock-fill", title: "Fill every free slot",
            why: "The bench and the loop work on a full item. Whatever comes stays: it is no part of the target." + (free[o] > 0 && free[t] === 0 ? " Only " + sideName(o, true) + " have room, so the orb can only add " + sideName(o, true) + ": no omen needed." : "") + (free[o] >= 2 || free[t] >= 2 ? " The Omen of Greater Exaltation makes one orb add two mods." : ""),
            brief: "Exalted orbs until every slot is full.", chanceOf: "", use: uses, chance: 1, cost: sumOf(uses),
            fx: { add: (function () { var a = []; for (var q = 0; q < free.p; q++) a.push({ t: "p", kind: "new" }); for (var w = 0; w < free.s; w++) a.push({ t: "s", kind: "new" }); return a })() } }))
    }
    // 2 · fix the others of the side.
    var gr = null
    for (var g = 0; g < p.groups.length && !gr; g++) if (p.groups[g].key === row.key) gr = p.groups[g]
    var badLow = false, badHigh = false
    for (var b = gr.top - 1; b < gr.tiers.length; b++) {
        if (row.min === 0 || gr.tiers[b].tier <= row.min) continue
        if (gr.tiers[b].level >= 35 && gr.tiers[b].level < 50) badLow = true
        if (gr.tiers[b].level >= 50) badHigh = true
    }
    var mark = badLow ? marks[2] : marks[1]
    var markUses = []
    if (need > 0) markUses.push(manyOf(mark, "forgemark", need, price))
    markUses.push({ name: "Reforging Bench", kind: "bench", price: 0 })
    var block = label(row.best.lines)
    if (need > 0) steps.push(stepOf({ id: "lock-mark", title: "Fix " + (need === 1 ? "one " + sideName(t) : need + " " + sideName(t, true)),
        why: "Put " + mark + " on " + (need === 1 ? "one " + sideName(t) : need + " " + sideName(t, true)) + (f.crafted && f.crafted.t === t ? " (not the crafted " + f.crafted.name + ")" : "") + ", then reforge the item at the Reforging Bench once. The marked mods become new random mods, fractured: nothing changes them again. After that only one " + sideName(t) + " can still change: the loop rolls that one." +
             " Mark all of them first: the bench takes an item only once.",
        warn: badLow ? "A fixed lower tier of " + block + " would block the target for good. " + mark + " gives only mods of level 50 or more, which rules that out." : (badHigh ? "If a fixed one is a lower tier of " + block + ", the target is blocked for good." : (row.min === 0 ? "If a fixed one is " + block + " already, you are done." : "")),
        brief: mark + " on " + (need === 1 ? "one " + sideName(t) : need + " " + sideName(t, true)) + ", then the Reforging Bench: fractured.", chanceOf: "",
        use: markUses, chance: 1, cost: sumOf(markUses), alt: mark === marks[2] ? "" : "Or " + marks[2] + ": only mods of level 50 or more, dearer.",
        fx: { fix: { t: t, n: need } } }))
    // 3 and 4 · the loop.
    var bt = boneTry(p, st, row, t, price)
    var rollUses = [used2(OMENS.bone[t], "omen", price), used2(bt.name, "bone", price)]
    var reset = ess[0]
    var resetUses = [{ name: reset.name, kind: "essence", price: reset.price }]
    steps.push(stepOf({ id: "lock-roll", loop: "a", title: "Roll the last " + sideName(t),
        why: "Desecrate with the omen and the bone: the item is full, so the " + sideName(t) + " that is not fixed is replaced by a hidden one. Reveal it at the Well of Souls and choose one of three. " + block + " among them? Take it: done.",
        brief: "Desecrate (omen + " + bt.name + "), choose 1 of 3 at the Well of Souls.", chanceOf: "Chance that " + block + " is among the three",
        use: rollUses, chance: bt.chance, cost: sumOf(rollUses), alt: "Mods of the Abyssal Lords can be among the three too.",
        fx: { swap: { t: t, kind: "want", row: row, des: true } } }))
    steps.push(stepOf({ id: "lock-reset", loop: "a", title: "Missed? Reset the slot",
        why: "Take the best of the three anyway, then use " + reset.name + ". It removes a mod and adds " + label(reset.lines) + ". Your " + sideName(t, true) + " are full, so it has to take a " + sideName(t) + ", and the only one that is not fixed is the miss: no omen needed. Then roll again.",
        warn: "Not tested in the game: community guides say a Perfect Essence must take a mod of its own side when that side is full.",
        brief: reset.name + " takes the miss; then roll again.", chanceOf: "", use: resetUses, chance: 1, cost: sumOf(resetUses),
        alt: ess.length > 1 ? "Or " + ess[1].name + "." : "Or Omen of Light with an Orb of Annulment: it removes the desecrated mod, dearer.",
        fx: { swap: { t: t, kind: "crafted", text: label(reset.lines), miss: true } } }))
    // Where the item stands now.
    var nowId = free.p + free.s > 0 ? "lock-fill" : need > 0 ? "lock-mark" : f.des && f.des.t === t && !f.des.wanted ? "lock-reset" : "lock-roll"
    var past = true
    for (var s2 = 0; s2 < steps.length; s2++) {
        if (steps[s2].id === nowId) { past = false; steps[s2].state = "now" }
        else if (past) steps[s2].state = "done"
    }
    var tries = bt.chance > 0 ? 1 / bt.chance : null
    var perTry = knownSum(rollUses.concat(resetUses))
    var head = knownSum(steps[0].id === "lock-fill" ? steps[0].use : []).v + knownSum(need > 0 ? markUses : []).v
    var loopCost = tries === null ? null : tries * knownSum(rollUses).v + (tries - 1) * knownSum(resetUses).v
    return { id: "lock", label: "Fix " + need + ", then loop", steps: steps, perTry: perTry.v, tries: tries,
             total: loopCost === null ? null : head + loopCost, gap: perTry.gap || knownSum(markUses).gap,
             sub: "fixes " + (need === 1 ? "one " + sideName(t) : need + " " + sideName(t, true)) + " for good" }
}

/// Fix a wanted mod with a Fracturing Orb, then Chaos Orbs until the
/// missing one comes (MN's versions 2 and 3, 2026-12-27). null where it
/// does not fit.
function fractureWay(p, item, st, sd, price) {
    var f = wayFacts(p, item, st, sd)
    if (!f) return null
    if (f.fixedJunk > 0 || f.fixedWanted + f.keepers.length === 0) return null
    // The orb needs 4 mods it can fracture; a desecrated one is not (poe2db:
    // "at least 4 Fracturable modifiers"; coordinator, 2026-12-27).
    var fracturable = f.mods - (f.des ? 1 : 0)
    if (f.fixedWanted === 0 && fracturable < 4) return null
    var t = f.t, o = f.o, row = f.row
    var steps = []
    var keepNames = f.keepers.map(function (k) { return k.name })
    if (f.fixedWanted === 0) {
        var chance = f.keepers.length / Math.max(1, fracturable)
        var fu = [used2("Fracturing Orb", "orb", price)]
        steps.push(stepOf({ id: "frac-fix", title: "Fix " + (keepNames.length === 1 ? keepNames[0] : "a wanted mod"),
            why: "The Fracturing Orb fixes one random mod of a Rare with at least 4 mods: it stays for good. You want it to hit " + keepNames.join(" or ") + ".",
            warn: "A miss fixes a mod you do not want, for good, and this item is done for this way. Then buy a cheap base that has " + keepNames[0] + " and four mods, and try again: that is how the guides do it.",
            brief: "Fracturing Orb: one random mod stays for good.", chanceOf: "Chance that it fixes a wanted mod",
            use: fu, chance: chance, cost: sumOf(fu), fx: { fixKeeper: true } }))
    }
    var other = (sd[t].keep.length > 0 && f.keepers.some(function (k) { return k.t === t })) || false
    var guard = f.keepers.some(function (k) { return k.t === o })
    var ch = bestOrb(p, st, "chaos", [t], price)
    var cu = guard || !other ? [used2(OMENS.erase[t], "omen", price), used2(ch.name, "orb", price)] : [used2(ch.name, "orb", price)]
    var onSide = 0, all = 0
    for (var m = 0; m < item.mods.length; m++) if (!item.mods[m].fractured) { all++; if (item.mods[m].t === t) onSide++ }
    var hit = cu.length > 1 ? ch.share : (all > 0 ? ch.share * onSide / all : 0)
    steps.push(stepOf({ id: "frac-chaos", loop: "c", title: "Chaos until " + label(row.best.lines),
        why: "A Chaos Orb removes one mod that is not fixed and adds a new random one." + (cu.length > 1 ? " With the omen it removes a " + sideName(t) + " only, so the new one is a " + sideName(t) + " too." : "") + " Copy after each try: once " + label(row.best.lines) + " is on, stop.",
        warn: other ? "It can also remove another wanted " + sideName(t) + "." : "",
        brief: (cu.length > 1 ? "Omen + " : "") + ch.name + " until it comes.", chanceOf: "Chance per try",
        use: cu, chance: hit, cost: sumOf(cu), fx: { swap: { t: t, kind: "want", row: row } } }))
    steps[0].state = "now"
    var tries = hit > 0 ? 1 / hit : null
    var per = knownSum(cu)
    var fixPart = f.fixedWanted === 0 ? knownSum([used2("Fracturing Orb", "orb", price)]) : { v: 0, gap: false }
    return { id: "fracture", label: "Fracturing Orb, then Chaos", steps: steps, perTry: per.v, tries: tries,
             total: tries === null ? null : fixPart.v + tries * per.v, gap: per.gap || fixPart.gap,
             sub: f.fixedWanted > 0 ? "the wanted mod is fixed already" : "fixes " + keepNames[0] + " for good" }
}

/// A mod's lines as the game shows them. The advanced copy gives the
/// rolled numbers; a catalyst's quality raises the mods of its kind on
/// top (QA, 2026-12-31: MN's amulet reads +4 Spell Skills and 32% Cast
/// Speed in the game, the copy says +3 and 24 with 35% caster quality).
/// { lines, note }: `note` is "" where nothing changes. The result is
/// worked out (roll × quality, rounded down), not read from the item.
function shownLines(item, mod) {
    var q = item ? item.quality : null
    var hit = false
    if (q && q.pct > 0 && !mod.fixedValue) for (var i = 0; i < (mod.tags || []).length; i++) {
        var tg = String(mod.tags[i]).toLowerCase(), kd = String(q.kind).toLowerCase()
        if (tg === kd || tg.indexOf(kd) === 0 || kd.indexOf(tg) === 0) hit = true
    }
    if (!hit) return { lines: mod.lines, note: "" }
    var was = [], out = []
    var up = function (v) { var n = Number(v) * (100 + q.pct) / 100; return String(v).indexOf(".") >= 0 ? String(Math.floor(n * 100) / 100) : String(Math.floor(n + 1e-9)) }
    for (var l = 0; l < mod.lines.length; l++) {
        var line = mod.lines[l]
        if (/\d\(/.test(line)) out.push(line.replace(/(\d+(?:\.\d+)?)\((-?\d+(?:\.\d+)?-\d+(?:\.\d+)?)\)/g, function (m, v) { if (up(v) !== v) was.push(v); return up(v) }))
        else out.push(line.replace(/\d+(?:\.\d+)?/, function (v) { if (up(v) !== v) was.push(v); return up(v) }))
    }
    if (!was.length) return { lines: mod.lines, note: "" }
    return { lines: out, note: "rolled " + was.join(" and ") + ", worked out with the " + q.pct + "% " + String(q.kind).toLowerCase() + " quality" }
}

/// The +4 finish on jewellery (MN, 2026-12-27): Essence of the Breach
/// raises the quality cap to 40 %, then catalysts of the mod's kind.
function breachStep(p, item, price, crafted) {
    if (!/^(Amulet|Ring)$/.test(p.cls)) return null
    var bu = [used2("Essence of the Breach", "essence", price)]
    return stepOf({ id: "breach", title: "One more level: Essence of the Breach",
        why: "Essence of the Breach adds a crafted prefix: +20% maximum quality. Then catalysts of your mod's kind (Sibilant for spells) up to 34% quality: +3 becomes +4.",
        warn: "It removes a random mod first. With three prefixes that are not fixed, it takes one of them: a wanted prefix 1 time in 3. An item holds one crafted mod: one from an essence has to be gone first." + (crafted ? " Yours has one now." : ""),
        brief: "Essence of the Breach, then catalysts to 34% quality.", chanceOf: "", use: bu, chance: null, cost: sumOf(bu),
        fx: { breach: true } })
}

// The cards: every step's prefixes and suffixes after it. `cur` is the
// item now; each step's `fx` says what it does.
function slotText(m, tier) { return label(m.lines) + (tier !== null && tier !== undefined ? " T" + tier : "") }
function startSlots(p, item, st) {
    var got = matchMods(p, item)
    var out = { p: [], s: [] }
    for (var i = 0; i < got.length; i++) {
        var m = got[i].mod
        var r = null
        for (var k = 0; k < st.rows.length && !r; k++) if (st.rows[k].key === got[i].key) r = st.rows[k]
        var wanted = !!r && r.min !== null && (r.min === 0 || (got[i].tier !== null && got[i].tier <= r.min))
        out[m.t].push({ text: slotText(m, got[i].tier), kind: m.fractured ? "fixed" : wanted ? "hit" : "stay", des: !!m.desecrated, crafted: !!m.crafted, wanted: wanted })
    }
    return out
}
function copySlots(c) { var o = { p: [], s: [] }; for (var t in o) for (var i = 0; i < c[t].length; i++) { var e = {}; for (var k in c[t][i]) e[k] = c[t][i][k]; o[t].push(e) } return o }
function junkOf(list) { var o = []; for (var i = 0; i < list.length; i++) if (list[i].kind === "stay" || list[i].kind === "rnd") o.push(list[i]); return o }
function applyFx(cur, fx, caps) {
    var v = copySlots(cur)
    if (!fx) return v
    if (fx.cap) caps[fx.cap.t]++
    var drops = fx.drop ? [fx.drop].concat(fx.drops || []) : []
    for (var dd = 0; dd < drops.length; dd++) {
        var drop = drops[dd]
        var side = v[drop.t]
        var cand = []
        for (var i = 0; i < side.length; i++) {
            var e = side[i]
            if (drop.des ? e.des : drop.name ? e.text.indexOf(drop.name) === 0 && (e.kind === "stay" || e.kind === "rnd") : (e.kind === "stay" || e.kind === "rnd" || (e.kind === "hit" && !drop.junk))) cand.push(e)
        }
        var n = Math.min(drop.n || 1, cand.length)
        for (var c = 0; c < cand.length; c++) { cand[c].kind = cand.length > n ? "maybe" : "gone"; cand[c].goes = n }
    }
    if (fx.add) for (var a = 0; a < fx.add.length; a++) {
        var ad = fx.add[a]
        var t = ad.t || (v.p.length <= v.s.length ? "p" : "s")
        v[t].push(ad.kind === "hit" ? { text: label(ad.row.best.lines), kind: "hit", wanted: true, crafted: !!ad.crafted } : ad.kind === "breach" ? { text: "+20% max quality", kind: "fixed", crafted: true } : { text: "new, random", kind: "new" })
    }
    if (fx.fill) for (var ft in fx.fill) for (var r = 0; r < fx.fill[ft].length; r++) {
        var row = fx.fill[ft][r]
        v[ft].push({ text: label(row.best.lines), kind: "want", des: !!fx.des, wanted: true })
    }
    if (fx.mark) {
        var js = junkOf(v.s)
        for (var b = 0; b < fx.mark.rows.length; b++) {
            if (b < js.length) js[b].kind = "gone"
            v.s.push({ text: label(fx.mark.rows[b].best.lines), kind: "fixed", wanted: true, target: true })
        }
    }
    if (fx.fix) {
        // The marked ones (not the crafted one if it can stay free) become new, fixed.
        var list = v[fx.fix.t], pick = []
        for (var pr = 0; pr < 2 && pick.length < fx.fix.n; pr++)
            for (var q = 0; q < list.length && pick.length < fx.fix.n; q++) {
                var it = list[q]
                if (it.kind === "fixed" || it.des || pick.indexOf(it) >= 0) continue
                if (pr === 0 && !!it.crafted !== !!fx.fix.crafted) continue
                pick.push(it)
            }
        for (var pk = 0; pk < pick.length; pk++) { pick[pk].kind = "fixed"; pick[pk].text = "new, random"; pick[pk].crafted = false; pick[pk].wanted = false }
        for (var fr = 0; fr < list.length; fr++) if (list[fr].kind !== "fixed") list[fr].last = true
    }
    if (fx.fixKeeper) {
        for (var fs in v) for (var fk = 0; fk < v[fs].length; fk++) if (v[fs][fk].wanted && v[fs][fk].kind === "hit") { v[fs][fk].kind = "fixed"; v[fs][fk].target = true; break }
    }
    if (fx.swap) {
        // The one slot of the side that is not fixed changes.
        var sl = v[fx.swap.t], slot = null
        // One you do not want first: the cards count on the good case, the
        // step's warning names the wanted one it can take instead (sweep
        // of 2026-12-30: the card dropped the wanted mod and kept the other).
        for (var w0 = 0; w0 < sl.length && !slot; w0++) if (sl[w0].kind !== "fixed" && !sl[w0].wanted) slot = sl[w0]
        for (var w = 0; w < sl.length && !slot; w++) if (sl[w].kind !== "fixed") slot = sl[w]
        var gone = slot ? { text: fx.swap.miss ? "the miss" : slot.text, kind: "gone" } : null
        if (slot) sl.splice(sl.indexOf(slot), 1, gone)
        if (fx.swap.kind === "want") sl.push({ text: label(fx.swap.row.best.lines) + "?", kind: "want", des: !!fx.swap.des, wanted: true })
        else if (fx.swap.kind === "new") sl.push({ text: "new, random", kind: "new" })
        else sl.push({ text: fx.swap.text, kind: "stay", crafted: true })
    }
    if (fx.pick) {
        // One mod picked to change (CHANGE A MOD): it goes, or it and the
        // others the currency may take instead may go.
        var pk0 = fx.pick
        if (!pk0.values) {
            var cands = []
            for (var ps in v) for (var pi = 0; pi < v[ps].length; pi++) {
                var en = v[ps][pi]
                if (en.kind === "fixed" || en.kind === "free") continue
                var me = ps === pk0.t && en.text.indexOf(pk0.text) === 0
                if (me || (!pk0.sure && (pk0.any || (pk0.side && ps === pk0.t)))) cands.push(en)
            }
            for (var pc = 0; pc < cands.length; pc++) { cands[pc].kind = cands.length > 1 ? "maybe" : "gone"; cands[pc].goes = 1 }
            if (pk0.add === "new") v[pk0.any ? pk0.t : pk0.t].push({ text: "new, random", kind: "new" })
            if (pk0.add === "ess") v[pk0.t].push({ text: pk0.essText, kind: "new", crafted: true })
        }
    }
    if (fx.breach) {
        var pre = junkOf(v.p).concat(v.p.filter(function (e) { return e.kind === "hit" }))
        if (v.p.length >= caps.p) for (var br = 0; br < pre.length; br++) { pre[br].kind = "maybe"; pre[br].goes = 1 }
        v.p.push({ text: "+20% max quality", kind: "fixed", crafted: true })
    }
    return v
}
// After a step: what went is gone, what may go is counted out, new ones
// are random mods now, a wanted one landed.
function settle(v) {
    var o = { p: [], s: [] }
    for (var t in o) {
        // Of those that may go, the next cards count the ones you do not
        // want out first (which one really goes, the next copy shows).
        var goes = 0, order = []
        for (var g = 0; g < v[t].length; g++) if (v[t][g].kind === "maybe") { goes = v[t][g].goes; order.push(v[t][g]) }
        order.sort(function (a, b) { return (a.wanted ? 1 : 0) - (b.wanted ? 1 : 0) })
        var out = order.slice(0, goes)
        for (var i = 0; i < v[t].length; i++) {
            var e = v[t][i]
            if (e.kind === "gone" || out.indexOf(e) >= 0) continue
            if (e.kind === "maybe") e.kind = e.wanted ? "hit" : "stay"
            if (e.kind === "new") e.kind = "rnd"
            if (e.kind === "want") { e.kind = "hit"; e.text = e.text.replace(/\?$/, "") }
            e.last = false
            o[t].push(e)
        }
    }
    return o
}
function padSlots(v, caps) {
    var o = copySlots(v)
    for (var t in o) {
        var live = 0
        for (var i = 0; i < o[t].length; i++) if (o[t][i].kind !== "gone" && o[t][i].kind !== "maybe") live++
        // What may go keeps its box: the one that goes leaves its slot to what comes.
        var maybe = 0
        for (var m = 0; m < o[t].length; m++) if (o[t][m].kind === "maybe" || o[t][m].kind === "gone") maybe++
        for (var k = live + maybe; k < caps[t]; k++) o[t].push({ text: "free", kind: "free" })
    }
    return o
}
function addCards(out, p, item, st) {
    var cap = slotsOf({ rarity: "Rare" }, p.cls)
    var caps = { p: cap, s: cap }
    if (item.rarity === "Magic") caps = { p: 1, s: 1 }
    if (item.rarity === "Normal") caps = { p: 0, s: 0 }
    if (item.plus) caps[item.plus]++
    var cur = startSlots(p, item, st)
    out.start = padSlots(cur, caps)
    for (var i = 0; i < out.steps.length; i++) {
        var s = out.steps[i]
        if (s.id === "rare" || s.id === "magic" || s.id === "augment") {
            // Rarity changes the slots: Magic one a side, Rare all of them.
            caps = s.id === "magic" ? { p: 1, s: 1 } : s.id === "rare" ? { p: cap, s: cap } : caps
        }
        if (s.state === "done" || s.state === "skipped" || !s.fx) { s.slots = padSlots(cur, caps); continue }
        var v = applyFx(cur, s.fx, caps)
        s.slots = padSlots(v, caps)
        // A loop's reset leaves the item as the roll before found it.
        if (!/-reset$/.test(s.id)) cur = settle(v)
    }
}

// ------------------------------------------------------- change one mod

// Every way to remove, swap or better one mod of the item (MN, 2026-12-27:
// "ein Item scannen, einen Mod antippen, alle Möglichkeiten sehen"). `at`
// is the mod's index in item.mods; `keep` maps other indexes to true (mods
// that must not be hit). Each way: { id, label, use, chance (null: does not
// work), sure, cost (a go), adds ("" | "new" | "ess" | "values"), text,
// warn, risk (names of kept mods it can hit), off (why it does not work) }.
// Chances are shares of equal weight, an estimate (the game's real weights
// are not public). Whittling with a tie is not sure (coordinator,
// 2026-12-27: the sword's Accuracy and +3 Melee are both level 36).
function levelsOf(p, item) {
    var got = matchMods(p, item)
    var out = []
    for (var i = 0; i < got.length; i++) {
        var lv = null
        for (var g = 0; g < p.groups.length && lv === null; g++) {
            var gr = p.groups[g]
            if (gr.key !== got[i].key || got[i].tier === null) continue
            if (got[i].tier >= 1 && got[i].tier <= gr.tiers.length) lv = gr.tiers[got[i].tier - 1].level
        }
        out.push({ key: got[i].key, tier: got[i].tier, level: lv })
    }
    return out
}
function modWays(p, item, at, keep, priceOf) {
    var price = function (name) { var v = priceOf ? priceOf(name) : null; return typeof v === "number" && v > 0 ? v : null }
    keep = keep || {}
    var m = item.mods[at]
    if (!m) return null
    var lv = levelsOf(p, item)
    var t = m.t, o = t === "p" ? "s" : "p"
    var name = label(m.lines)
    var out = { at: at, t: t, name: name, level: lv[at].level, tier: lv[at].tier, fractured: !!m.fractured, desecrated: !!m.desecrated, crafted: !!m.crafted, remove: [], swap: [], better: [], off: [] }
    // An item holds one crafted mod, two with Astrid's Creativity.
    var craftedOthers = 0
    for (var c = 0; c < item.mods.length; c++) if (c !== at && item.mods[c].crafted) craftedOthers++
    var otherCrafted = craftedOthers >= (item.craftedMax || 1)
    var craftedFull = "An item holds " + ((item.craftedMax || 1) > 1 ? "two crafted mods with Astrid's Creativity" : "one crafted mod (two with Astrid's Creativity in a socket)") + ", and yours has " + (craftedOthers > 1 ? "two" : "one") + ": the game refuses it until one is gone."
    var hasDes = false
    for (var d = 0; d < item.mods.length; d++) if (item.mods[d].desecrated) hasDes = true
    var divine = { id: "divine", label: "Divine Orb", use: [used2("Divine Orb", "orb", price)], chance: 1, sure: true, adds: "values", text: "Rolls the numbers of every mod anew inside its tier. The tier stays: it makes " + name + " better or worse within T" + (out.tier === null ? "?" : out.tier) + ".", warn: "The other mods' numbers change too.", risk: [] }
    if (item.corrupted) { out.off.push({ label: "Anything", off: "The item is corrupted: no currency changes it any more." }); return out }
    if (item.sanctified) {
        var sn = sanctifiedNote(m.lines)
        out.off.push({ label: "Anything", off: "The item is Sanctified: most crafting no longer works on it, the mods stay as they are. Runes in its sockets can still be swapped." + (sn ? " Its numbers were multiplied by 78% to 122%: " + sn + "." : "") })
        return out
    }
    if (m.fractured) {
        out.off.push({ label: "Remove or swap it", off: "It is fractured: nothing removes or changes it." })
        divine.text = "The only thing that touches it: rolls the numbers of every mod anew inside its tier."
        out.better.push(divine)
        return out
    }
    // Which mods a random pick can take: all that are not fractured, or one side.
    var pool = function (side) { var l = []; for (var i = 0; i < item.mods.length; i++) if (!item.mods[i].fractured && (!side || item.mods[i].t === side)) l.push(i); return l }
    var riskOf = function (list) { var r = []; for (var i = 0; i < list.length; i++) if (list[i] !== at && keep[list[i]]) r.push(label(item.mods[list[i]].lines)); return r }
    var onSide = pool(t), all = pool("")
    var sideOmen = pool(o).length > 0
    var w = function (x) { x.cost = sumOf(x.use); x.risk = x.risk || []; x.warn = x.warn || ""; x.sure = x.chance === 1; return x }
    var side = sideName(t)
    // Removes it and adds nothing.
    if (m.desecrated) out.remove.push(w({ id: "light", label: "Omen of Light + Orb of Annulment", use: [used2(OMEN_OF_LIGHT, "omen", price), used2("Orb of Annulment", "orb", price)], chance: 1, adds: "",
        text: "The omen makes the Orb of Annulment remove the desecrated mod, and only that one. Nothing else is touched; its slot stays free." }))
    var annulUse = sideOmen ? [used2(OMENS.annul[t], "omen", price), used2("Orb of Annulment", "orb", price)] : [used2("Orb of Annulment", "orb", price)]
    out.remove.push(w({ id: "annul-side", label: (sideOmen ? (t === "p" ? "Sinistral" : "Dextral") + " Annulment + " : "") + "Orb of Annulment", use: annulUse, chance: 1 / onSide.length, adds: "",
        text: "Removes a random " + side + (sideOmen ? " (the omen keeps the other side safe)" : "") + ", adds nothing." + (onSide.length > 1 ? "" : " It is the only " + side + " it can take."),
        warn: onSide.length > 1 ? (onSide.length - 1) + " in " + onSide.length + " it takes another " + side + "." : "", risk: riskOf(onSide) }))
    if (sideOmen) out.remove.push(w({ id: "annul", label: "Orb of Annulment alone", use: [used2("Orb of Annulment", "orb", price)], chance: 1 / all.length, adds: "",
        text: "Removes any one mod that is not fractured.", warn: all.length > 1 ? (all.length - 1) + " in " + all.length + " it takes another mod." : "", risk: riskOf(all) }))
    // Swaps it for a new random mod.
    var low = null, ties = 0, known = true
    for (var k = 0; k < all.length; k++) {
        var l = lv[all[k]].level
        if (l === null) { known = false; break }
        if (low === null || l < low) { low = l; ties = 1 } else if (l === low) ties++
    }
    var whit = [used2("Omen of Whittling", "omen", price), used2("Chaos Orb", "orb", price)]
    if (!known) out.off.push({ label: "Omen of Whittling + Chaos Orb", off: "A mod's level is not known here, so which one is the lowest is not certain." })
    else if (lv[at].level === low) out.swap.push(w({ id: "whittle", label: "Omen of Whittling + Chaos Orb", use: whit, chance: 1 / ties, adds: "new",
        text: "The Chaos Orb takes the mod with the lowest level (its level, not its tier: a tier counts only among mods of one kind): " + name + " (level " + low + ")" + (ties > 1 ? ", together with " + (ties - 1) + " other" + (ties > 2 ? "s" : "") + " of the same level: which one goes is not known" : "") + ". A new random mod comes in its place.",
        warn: "Use it once, then copy again: the next lowest mod may be one you keep.", risk: ties > 1 ? riskOf(all.filter(function (x) { return lv[x].level === low })) : [] }))
    else {
        var lowName = ""
        for (var q = 0; q < all.length && !lowName; q++) if (lv[all[q]].level === low) lowName = label(item.mods[all[q]].lines)
        out.off.push({ label: "Omen of Whittling + Chaos Orb", off: "It takes the lowest mod first: " + lowName + " (level " + low + "); this one is level " + lv[at].level + "." })
    }
    var chaosUse = sideOmen ? [used2(OMENS.erase[t], "omen", price), used2("Chaos Orb", "orb", price)] : [used2("Chaos Orb", "orb", price)]
    out.swap.push(w({ id: "chaos-side", label: (sideOmen ? (t === "p" ? "Sinistral" : "Dextral") + " Erasure + " : "") + "Chaos Orb", use: chaosUse, chance: 1 / onSide.length, adds: "new",
        text: "Swaps a random " + side + " for a new random " + side + ".", warn: onSide.length > 1 ? (onSide.length - 1) + " in " + onSide.length + " it takes another " + side + "." : "", risk: riskOf(onSide) }))
    if (sideOmen) out.swap.push(w({ id: "chaos", label: "Chaos Orb alone", use: [used2("Chaos Orb", "orb", price)], chance: 1 / all.length, adds: "new",
        text: "Swaps any one mod for a new random one.", warn: all.length > 1 ? (all.length - 1) + " in " + all.length + " it takes another mod." : "", risk: riskOf(all) }))
    // Swaps it for an essence's mod.
    var ess = resetEssences(p, t, lv[at].key, price)
    if (ess.length) {
        var e0 = ess[0]
        var eu = sideOmen ? [used2(e0.name, "essence", price), used2(OMENS.crystal[t], "omen", price)] : [used2(e0.name, "essence", price)]
        var ex = w({ id: "essence", label: e0.name + (sideOmen ? " + " + (t === "p" ? "Sinistral" : "Dextral") + " Crystallisation" : ""), use: eu, chance: 1 / onSide.length, adds: "ess", essText: label(e0.lines),
            text: "Removes a random " + side + " and adds the essence's: " + label(e0.lines) + "." + (ess.length > 1 ? " " + (ess.length - 1) + " other essence" + (ess.length > 2 ? "s" : "") + " work the same, with their own mod." : ""),
            warn: (onSide.length > 1 ? (onSide.length - 1) + " in " + onSide.length + " it takes another " + side + ". " : "") + (otherCrafted ? craftedFull : ""), risk: riskOf(onSide) })
        if (otherCrafted) ex.chance = null
        out.swap.push(ex)
    }
    // Swaps it for an alloy's mod (MN, 2026-12-27): a full side has to
    // give up one of its own, no omen needed; else the Crystallisation
    // omen keeps it to this side.
    var sideFull = onSide.length >= (item.rarity === "Rare" ? slotsOf(item, p.cls) + (item.plus === t ? 1 : 0) : 99)
    for (var ag = 0; ag < p.groups.length && item.rarity === "Rare"; ag++) {
        var agr = p.groups[ag]
        if (!agr.alloy || agr.t !== t || agr.key === lv[at].key) continue
        var aon = false
        for (var am = 0; am < lv.length; am++) if (lv[am].key === agr.key) aon = true
        if (aon) continue
        var an = agr.alloy[0].name
        var au = sideFull || !sideOmen ? [used2(an, "alloy", price)] : [used2(OMENS.crystal[t], "omen", price), used2(an, "alloy", price)]
        var ax = w({ id: "alloy:" + an, label: an + (sideFull || !sideOmen ? "" : " + " + (t === "p" ? "Sinistral" : "Dextral") + " Crystallisation"), use: au, chance: 1 / onSide.length, adds: "ess", essText: label(agr.tiers[0].lines),
            text: "Removes a random " + side + " and adds the alloy's crafted " + side + ": " + agr.tiers[0].lines.join(", ") + "." + (sideFull ? " The " + sideName(t, true) + " are full, so it takes one of them: the other side is safe without an omen." : ""),
            warn: (onSide.length > 1 ? (onSide.length - 1) + " in " + onSide.length + " it takes another " + side + ". " : "") + (otherCrafted ? craftedFull : ""), risk: riskOf(onSide) })
        if (otherCrafted) ax.chance = null
        out.swap.push(ax)
    }
    // Better: the numbers inside the tier, or a new roll that starts higher.
    out.better.push(w(divine))
    var sr = sanctifyRange(m.lines)
    if (item.rarity === "Rare" && sr) out.better.push(w({ id: "sanctify", label: "Omen of Sanctification + Divine Orb", use: [used2("Omen of Sanctification", "omen", price), used2("Divine Orb", "orb", price)], chance: 0.5, adds: "values",
        text: "Sanctifies the item: every mod's numbers are multiplied by their own random 78% to 122%. " + name + ": " + sr + " (how the game rounds is not known). It can get better or worse, about half and half.",
        warn: "After it most crafting no longer works on the item: only when everything else is done.", risk: [] }))
    if (out.level !== null) {
        var hi = null
        for (var h = 1; h < ORBS.chaos.length; h++) if (ORBS.chaos[h][1] > out.level) { hi = ORBS.chaos[h]; break }
        if (hi) {
            var hu = sideOmen ? [used2(OMENS.erase[t], "omen", price), used2(hi[0], "orb", price)] : [used2(hi[0], "orb", price)]
            out.better.push(w({ id: "chaos-high", label: (sideOmen ? (t === "p" ? "Sinistral" : "Dextral") + " Erasure + " : "") + hi[0], use: hu, chance: 1 / onSide.length, adds: "new",
                text: "Swaps a random " + side + " for a new one of level " + hi[1] + " or more: whatever comes is a higher tier than this one (level " + out.level + "). Which mod comes is random.",
                warn: onSide.length > 1 ? (onSide.length - 1) + " in " + onSide.length + " it takes another " + side + "." : "", risk: riskOf(onSide) }))
        }
    }
    if (hasDes && !m.desecrated) out.off.push({ label: "Desecrate", off: "An item holds one desecrated mod, and this one has one already." })
    else if (m.desecrated) out.off.push({ label: "Desecrate again", off: "An item holds one desecrated mod: this one has to go first." })
    // Safest first: ways that cannot hit a kept mod, then the surer, then the cheaper.
    var rank = function (a, b) {
        if ((a.chance === null) !== (b.chance === null)) return a.chance === null ? 1 : -1
        if ((a.risk.length > 0) !== (b.risk.length > 0)) return a.risk.length > 0 ? 1 : -1
        if ((b.chance || 0) !== (a.chance || 0)) return (b.chance || 0) - (a.chance || 0)
        var ca = a.cost === null ? 1e12 : a.cost / (a.chance || 1), cb = b.cost === null ? 1e12 : b.cost / (b.chance || 1)
        return ca - cb
    }
    out.remove.sort(rank); out.swap.sort(rank); out.better.sort(rank)
    return out
}

/// The step a planned change of one mod puts first in the route.
function modStep(p, item, plan, priceOf) {
    if (!plan) return null
    var at = -1
    for (var i = 0; i < item.mods.length; i++) if (item.mods[i].lines.join("\n") === plan.lines) at = i
    if (at < 0) return null
    var mw = modWays(p, item, at, plan.keep || {}, priceOf)
    if (!mw) return null
    var list = mw.remove.concat(mw.swap, mw.better), x = null
    for (var k = 0; k < list.length; k++) if (list[k].id === plan.way) x = list[k]
    if (!x || x.chance === null) return null
    return stepOf({ id: "change", title: (x.adds === "values" ? "Better: " : x.adds ? "Swap: " : "Remove: ") + mw.name, why: x.text, warn: x.warn + (x.risk.length ? (x.warn ? " " : "") + "It can hit what you keep: " + x.risk.join(", ") + "." : ""),
        brief: x.label + ".", chanceOf: "Chance that it hits " + mw.name, use: x.use, chance: x.chance, cost: x.cost,
        fx: { pick: { t: mw.t, text: label(item.mods[at].lines), sure: x.chance === 1, side: /-side$|essence|chaos-high|^alloy:/.test(x.id), any: x.id === "annul" || x.id === "chaos", ties: x.id === "whittle" && x.chance < 1, add: x.adds, essText: x.essText || "", values: x.adds === "values" } } })
}

/// The item now and after a way of CHANGE A MOD, as two cards.
function modPreview(p, item, st, plan, priceOf) {
    var s = modStep(p, item, plan, priceOf)
    if (!s) return null
    s.state = "now"
    var tmp = { steps: [s] }
    addCards(tmp, p, item, st)
    return { start: tmp.start, step: s }
}

/// Fix two mods of the side, put Essence of the Breach on while a slot of
/// the other side is free (with the side's Crystallisation omen it takes
/// the one mod of this side that is not fixed, so what is on the other
/// side stays), then roll the last slot: a desecration, and after a miss
/// the side's Erasure omen with a Chaos Orb (an item holds one crafted mod,
/// so the cheap essence reset is shut). MN's "+4 first", 2026-12-27.
function breachFirstWay(p, item, st, sd, price) {
    if (!/^(Amulet|Ring)$/.test(p.cls)) return null
    var f = wayFacts(p, item, st, sd)
    if (!f || f.t !== "s") return null
    var marks = forgemarks(p.cls)
    var cap = slotsOf({ rarity: "Rare" }, p.cls)
    var t = "s", o = "p", row = f.row
    if (sd[t].keep.length > 0 || sd[o].missing.length > 0 || (f.des && f.des.t !== t)) return null
    if (st.used[o] >= cap) return null
    var need = Math.max(0, cap - 1 - f.fixed[t])
    var steps = []
    if (st.used[t] < cap) {
        var n = cap - st.used[t]
        var fu = []
        // The other side has room too: the side's omen.
        fu.push(used2(OMENS.exalt[t], "omen", price))
        if (n >= 2) fu.push(used2("Omen of Greater Exaltation", "omen", price))
        fu.push(used2("Greater Exalted Orb", "orb", price))
        var adds = []
        for (var a = 0; a < n; a++) adds.push({ t: t, kind: "new" })
        steps.push(stepOf({ id: "bf-fill", title: "Fill the " + sideName(t, true), why: "The bench needs " + cap + " " + sideName(t, true) + " to fix " + need + " and keep one to roll. The omen keeps the orb on the " + sideName(t, true) + ": the " + sideName(o, true) + " stay open for the Breach.", chanceOf: "", use: fu, chance: 1, cost: sumOf(fu), fx: { add: adds } }))
    }
    var gr = null
    for (var g = 0; g < p.groups.length && !gr; g++) if (p.groups[g].key === row.key) gr = p.groups[g]
    var badLow = false
    for (var b = gr.top - 1; b < gr.tiers.length; b++) if (row.min > 0 && gr.tiers[b].tier > row.min && gr.tiers[b].level >= 35 && gr.tiers[b].level < 50) badLow = true
    var mark = badLow ? marks[2] : marks[1]
    var mu = []
    if (need > 0) mu.push(manyOf(mark, "forgemark", need, price))
    mu.push({ name: "Reforging Bench", kind: "bench", price: 0 })
    if (need > 0) steps.push(stepOf({ id: "bf-mark", title: "Fix " + need + " " + sideName(t, true),
        why: "Put " + mark + " on " + need + " " + sideName(t, true) + (f.crafted ? ", the crafted " + f.crafted.name + " among them (the Breach is crafted too, and an item holds one crafted mod)" : "") + ", then the Reforging Bench once: they become new random mods, fractured.",
        warn: badLow ? mark + " rules out a fixed lower tier of " + label(row.best.lines) + ", which would block the target." : "",
        brief: mark + ", then the bench.", chanceOf: "", use: mu, chance: 1, cost: sumOf(mu), fx: { fix: { t: t, n: need, crafted: true } } }))
    var bu = [used2(OMENS.crystal[t], "omen", price), used2("Essence of the Breach", "essence", price)]
    steps.push(stepOf({ id: "bf-breach", title: "+1 level first: Essence of the Breach",
        why: "With a " + sideName(o) + " free, the omen makes the essence remove the one " + sideName(t) + " that is not fixed; it adds its own " + sideName(o) + ": +20% maximum quality. What is on the " + sideName(o, true) + " stays safe.",
        warn: "Worked out from guides, not tested in the game.",
        brief: "Omen + Essence of the Breach: your " + sideName(o, true) + " stay.", chanceOf: "", use: bu, chance: 1, cost: sumOf(bu),
        fx: { drop: { t: t, n: 1, junk: true }, add: [{ t: o, kind: "breach" }] } }))
    var bt = boneTry(p, st, row, t, price)
    var ru = [used2(OMENS.bone[t], "omen", price), used2(bt.name, "bone", price)]
    var ch = bestOrb(p, st, "chaos", [t], price)
    var cu = [used2(OMENS.erase[t], "omen", price), used2(ch.name, "orb", price)]
    steps.push(stepOf({ id: "bf-roll", loop: "a", title: "Roll the last " + sideName(t), why: "Desecrate with the omen and the bone into the free " + sideName(t) + ", reveal at the Well of Souls, choose one of three.", brief: "Desecrate, choose 1 of 3.", chanceOf: "Chance that " + label(row.best.lines) + " is among the three", use: ru, chance: bt.chance, cost: sumOf(ru), fx: { swap: { t: t, kind: "want", row: row, des: true } } }))
    steps.push(stepOf({ id: "bf-reset", loop: "a", title: "Missed? Swap the slot", why: "The Breach is the item's one crafted mod, so no essence works now. The Erasure omen makes a Chaos Orb take the " + sideName(t) + " that is not fixed: the miss. It adds a random " + sideName(t) + ", then roll again.", brief: "Erasure omen + " + ch.name + ".", chanceOf: "", use: cu, chance: 1, cost: sumOf(cu), fx: { swap: { t: t, kind: "new", miss: true } } }))
    if (st.used[o] < cap) {
        var pu = [used2("Greater Exalted Orb", "orb", price)]
        steps.push(stepOf({ id: "bf-last", title: "Fill the " + sideName(o, true), why: "Only " + sideName(o, true) + " have room now: the orb can only add " + sideName(o, true) + ", no omen needed.", chanceOf: "", use: pu, chance: 1, cost: sumOf(pu), fx: { add: [{ t: o, kind: "new" }] } }))
    }
    var nowId = steps[0].id
    if (f.fixed[t] >= cap - 1) nowId = "bf-breach"
    var past = true
    for (var k = 0; k < steps.length; k++) { if (steps[k].id === nowId) { past = false; steps[k].state = "now" } else if (past) steps[k].state = "done" }
    var tries = bt.chance > 0 ? 1 / bt.chance : null
    var head = knownSum(steps.length && steps[0].id === "bf-fill" ? steps[0].use : []).v + knownSum(need > 0 ? mu : []).v + knownSum(bu).v
    var per = knownSum(ru.concat(cu))
    return { id: "breach-first", label: "Fix " + need + ", +1 first, loop", steps: steps, perTry: per.v, tries: tries,
             total: tries === null ? null : head + tries * knownSum(ru).v + (tries - 1) * knownSum(cu).v, gap: per.gap || knownSum(mu).gap || knownSum(bu).gap,
             sub: "the +1 level comes before the loop", breach: true }
}

// What a way risks of the wanted mods on the item: the first step whose
// card marks one of them as maybe going. { level: "ok" | "risk", text }.
function riskOf(steps, start) {
    for (var i = 0; i < steps.length; i++) {
        var sl = steps[i].slots
        if (!sl || steps[i].state === "done" || steps[i].state === "skipped") continue
        for (var t in sl) {
            var maybe = 0, wanted = []
            for (var k = 0; k < sl[t].length; k++) if (sl[t][k].kind === "maybe") { maybe++; if (sl[t][k].wanted) wanted.push(sl[t][k].text.replace(/ T\d+$/, "")) }
            if (wanted.length) {
                var goes = 0
                for (var g = 0; g < sl[t].length; g++) if (sl[t][g].kind === "maybe") goes = sl[t][g].goes
                var loop = !!steps[i].loop
                // The cards' number: steps already done have no card.
                var num = 0
                for (var nb = 0; nb <= i; nb++) if (steps[nb].state !== "done") num++
                var at = loop ? " each try" : steps[i].id === "breach" ? " by the Breach" : " at step " + num
                return { level: "risk", text: wanted.join(" or ") + ": lost " + (goes * wanted.length === maybe ? "for sure" : wanted.length * goes + " time" + (wanted.length * goes > 1 ? "s" : "") + " in " + maybe) + at }
            }
        }
    }
    var keep = []
    for (var s in start) for (var j = 0; j < start[s].length; j++) if (start[s][j].wanted) keep.push(start[s][j].text.replace(/ T\d+$/, ""))
    return { level: "ok", text: keep.length ? keep.join(" and ") + ": safe all the way" : "nothing of yours at risk" }
}

/// The way from this item to the target, in the ways the person can pick
/// (`ways`: id, label, sub, total in ex or null, perTry, tries, gap = a
/// price missing, risk, steps with their cards; `way` the one shown,
/// `picked` whether the person chose it), each step with its card
/// (`slots`) and `out.start` the item now. `choice.route` is the way the
/// person picked; without it the cheapest known one leads.
/// `choice.finish` "breach" aims one level higher on jewellery (Essence of
/// the Breach): it ends every way, and the way that puts it first joins.
function route(p, item, st, priceOf, choice) {
    var out = orbRoute(p, item, st, priceOf, choice)
    var price = function (name) { var v = priceOf ? priceOf(name) : null; return typeof v === "number" && v > 0 ? v : null }
    var ok = !item.corrupted && !item.sanctified && !item.unidentified && (item.advanced || item.rarity === "Normal")
    var aimHigh = !!choice && choice.finish === "breach"
    var crafted = false
    for (var cm = 0; cm < item.mods.length; cm++) if (item.mods[cm].crafted) crafted = true
    out.breach = ok && /^(Amulet|Ring)$/.test(p.cls)
    out.ways = []
    out.way = "orbs"
    out.picked = false
    var finishOf = function (steps, done) {
        var list = []
        for (var k = 0; k < steps.length; k++) if (steps[k].id !== "finish" || done) list.push(steps[k])
        if (done) {
            if (aimHigh && out.breach) {
                var br0 = breachStep(p, item, price, crafted)
                br0.state = "now"
                for (var d0 = 0; d0 < list.length; d0++) if (list[d0].state === "now") list[d0].state = "later"
                list.splice(list.length - 1, 0, br0)
            }
            for (var s0 = 0; s0 < list.length; s0++) { if (list[s0].loop === undefined) list[s0].loop = ""; if (list[s0].warn === undefined) list[s0].warn = "" }
            return list
        }
        if (aimHigh && out.breach) {
            var br = breachStep(p, item, price, crafted)
            if (done) { br.state = "now"; for (var d = 0; d < list.length; d++) if (list[d].state === "now") list[d].state = "later" }
            list.push(br)
        }
        list.push(stepOf({ id: "finish", title: "Finish", why: "Divine Orb for better numbers, then quality, sockets and runes." + likeText(choice && choice.like), cost: 0, alt: forgeText(p.cls) }))
        // Any step can be left out (never a dead end): the next one leads.
        var skip = choice && choice.skip ? choice.skip : {}
        var lead = false
        for (var s = 0; s < list.length; s++) {
            if (list[s].loop === undefined) list[s].loop = ""
            if (list[s].warn === undefined) list[s].warn = ""
            if ((list[s].state === "now" || list[s].state === "later") && skip[list[s].id] && list[s].id !== "finish") list[s].state = "skipped"
            if (list[s].state === "now") lead = true
        }
        if (!lead) for (var s2 = 0; s2 < list.length; s2++) if (list[s2].state === "later") { list[s2].state = "now"; break }
        return list
    }
    // A change planned on CHANGE A MOD goes first, in every way.
    var planned = ok && choice && choice.change ? modStep(p, item, choice.change, priceOf) : null
    if (planned) {
        if (choice.skip && choice.skip.change) planned.state = "skipped"
        else { planned.state = "now"; for (var ps0 = 0; ps0 < out.steps.length; ps0++) if (out.steps[ps0].state === "now") out.steps[ps0].state = "later" }
    }
    var lead0 = function (steps) {
        if (!planned) return steps
        // With no target yet, the planned change is the whole route.
        var l = [planned].concat(steps.filter(function (x) { return x.title !== "Choose your target" }))
        if (planned.state === "now") for (var q0 = 1; q0 < l.length; q0++) if (l[q0].state === "now") l[q0].state = "later"
        return l
    }
    out.steps = lead0(out.steps)
    var orbSteps = finishOf(out.steps, out.done)
    if (!ok || out.steps.length < 2 || (out.steps.length && out.steps[0].title === "Choose your target")) {
        if (ok && out.done) out.steps = orbSteps
        addCards(out, p, item, st)
        return out
    }
    var orbsGap = false
    for (var g = 0; g < orbSteps.length; g++) if ((orbSteps[g].state === "now" || orbSteps[g].state === "later") && orbSteps[g].cost === null && orbSteps[g].id !== "finish") orbsGap = true
    var orbs = { id: "orbs", label: out.done ? "Finish" : "Step by step", sub: "orbs, omens, essences, bones", total: out.total, perTry: null, tries: null, gap: orbsGap, steps: orbSteps }
    out.ways.push(orbs)
    if (!out.done) {
        var cap = slotsOf({ rarity: "Rare" }, p.cls)
        var sd = sidesOf(st, { p: cap, s: cap })
        var more = [lockWay(p, item, st, sd, price), aimHigh ? breachFirstWay(p, item, st, sd, price) : null, fractureWay(p, item, st, sd, price)]
        for (var m = 0; m < more.length; m++) if (more[m]) { more[m].steps = more[m].breach ? finishOf(lead0(more[m].steps.concat([])), false).filter(function (x) { return x.id !== "breach" }) : finishOf(lead0(more[m].steps), false); out.ways.push(more[m]) }
    }
    for (var w = 0; w < out.ways.length; w++) {
        var tmp = { steps: out.ways[w].steps }
        addCards(tmp, p, item, st)
        out.start = tmp.start
        out.ways[w].risk = riskOf(out.ways[w].steps, tmp.start)
    }
    var pick = choice && choice.route ? choice.route : ""
    for (var x = 0; x < out.ways.length; x++) if (out.ways[x].id === pick) out.picked = true
    if (!out.picked) {
        // The cheapest one whose prices are all known.
        pick = "orbs"
        var best = out.total === null || orbsGap ? Infinity : out.total
        for (var c = 1; c < out.ways.length; c++) if (out.ways[c].total !== null && !out.ways[c].gap && out.ways[c].total < best) { best = out.ways[c].total; pick = out.ways[c].id }
    }
    out.way = pick
    for (var y = 0; y < out.ways.length; y++) if (out.ways[y].id === pick) { out.steps = out.ways[y].steps; out.total = out.ways[y].total }
    return out
}
