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
        if (row) {
            if (/ \(desecrated\)$/i.test(l)) row.desecrated = true
            row.lines.push(l.replace(/ \((?:fractured|desecrated|crafted)\)$/i, ""))
        }
    }
    if (!item.base) return { error: "not_an_item" }
    // One more prefix or suffix by a rune or a jewel's crafted mod.
    var plus = /\+1 (Prefix|Suffix) Modifier allowed/.exec(t)
    item.plus = plus ? (plus[1] === "Prefix" ? "p" : "s") : ""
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
            min: w >= 0 ? w : null, minTier: w > 0 ? gr.tiers[Math.min(w, gr.tiers.length) - 1] : null,
            fit: Object.prototype.hasOwnProperty.call(fits, gr.key) ? fits[gr.key] : null,
            any: w >= 0 && !!anyKeys[gr.key],
            only: !!gr.only, ess: gr.ess || null, lord: gr.lord || "", blood: gr.blood || "", hasDesecrated: has ? !!has.mod.desecrated : false, lowLevel: gr.tiers[gr.tiers.length - 1].level, topLevel: gr.tiers[0].level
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
function rollShare(p, st, sides, minLevel) {
    var all = 0, good = 0
    for (var r = 0; r < st.rows.length; r++) {
        var row = st.rows[r]
        if (sides.indexOf(row.t) < 0 || row.status === "has" || row.reach === 0 || row.only) continue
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
function bestOrb(p, st, kind, sides, price) {
    var list = ORBS[kind]
    var best = null
    for (var k = 0; k < list.length; k++) {
        var o = { name: list[k][0], level: list[k][1], share: rollShare(p, st, sides, list[k][1]), price: price(list[k][0]) }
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
function route(p, item, st, priceOf, choice) {
    var skip = choice && choice.skip ? choice.skip : {}
    var way = choice && choice.way ? choice.way : {}
    var price = function (name) { var v = priceOf ? priceOf(name) : null; return typeof v === "number" && v > 0 ? v : null }
    var out = { verdict: null, steps: [], total: null, done: false, needLevel: 0 }
    var note = function (text) { out.steps.push({ state: "now", title: text, why: "", brief: "", chanceOf: "", use: [], alt: "", chance: null, cost: null, id: "", ways: [], way: "" }); return out }
    if (item.corrupted) { out.verdict = { level: "bad", text: "Corrupted: currency cannot change this item any more." }; return out }
    if (item.unidentified) return note("Identify the item first")
    if (!item.advanced && item.rarity !== "Normal") return note("Copy the item with Ctrl+Alt+C, so its mods can be read")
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
    var missing = sd.p.missing.length + sd.s.missing.length + bloodMissing.length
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
        push({ state: "now", title: "Finish", why: "A Divine Orb rerolls the numbers of the mods inside their tiers. Then quality, sockets and runes. A Vaal Orb only if you accept that it can ruin the item.", use: [used("Divine Orb")] })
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

    // 1 · Magic
    if (item.rarity === "Normal") {
        var tr = bestOrb(p, st, "transmute", ["p", "s"], price)
        push({ state: state(take()), title: "Make it Magic", why: "Adds one mod. A wanted one is a good start; any other is fine too, as long as slots stay free.", use: [used(tr.name)], chance: tr.share, cost: tr.price })
    } else if (item.rarity === "Magic") push({ state: "done", title: "The item is Magic" })

    // 2 · Rare
    if (item.rarity === "Normal" || item.rarity === "Magic") {
        var magicFree = []
        if (item.rarity === "Magic") { if (st.used.p === 0) magicFree.push("p"); if (st.used.s === 0) magicFree.push("s") }
        var augSide = magicFree.length === 1 && sd[magicFree[0]].missing.length > 0 ? magicFree[0] : ""
        if (augSide) {
            var au = bestOrb(p, st, "augment", [augSide], price)
            push({ state: state(take()), title: "Add the second mod", why: "The item has one mod: an augmentation adds a " + sideName(augSide) + ". You still need " + names(sd[augSide].missing) + " there.", use: [used(au.name)], chance: au.share, cost: au.price })
        }
        if (magicEss.length) {
            var me = magicEss[0]
            push({ state: state(take()), title: "Make it Rare with a guaranteed mod", why: "This essence makes the item Rare and adds " + label(me.ess.lines) + " for sure: " + me.ess.lines.join(", ") + ".", use: [used(me.ess.name, "essence")], chance: 1, cost: price(me.ess.name),
                   alt: magicEss.length > 1 && magicEss[1].row.key !== me.row.key ? "Or " + magicEss[1].ess.name + " for " + label(magicEss[1].ess.lines) + "." : "" })
            // That mod is no longer missing in the steps after it.
            var left = []
            for (var ml = 0; ml < sd[me.row.t].missing.length; ml++) if (sd[me.row.t].missing[ml].key !== me.row.key) left.push(sd[me.row.t].missing[ml])
            sd[me.row.t].missing = left
            missing--
        } else {
            var rg = bestOrb(p, st, "regal", ["p", "s"], price)
            push({ state: state(take()), title: "Make it Rare", why: "A regal orb makes the item Rare and adds one mod. No essence gives one of your wanted mods on this item class.", use: [used(rg.name)], chance: rg.share, cost: rg.price })
        }
    } else push({ state: "done", title: "The item is Rare" })

    var rare = item.rarity === "Rare"

    // One more slot
    if (extra && extra.on) push({ state: "done", title: "One more " + sideName(extra.t) + " is allowed on this item" })
    else if (extra && extra.kind === "rune") push({ state: state(rare && take()), title: "Socket Serle's Triumph: one more suffix",
        why: "You want " + caps.s + " suffixes, an item holds " + cap + ". The rune Serle's Triumph in a socket allows one more suffix. It needs a free socket (an Artificer's Orb adds one) and stays bound in it; only one fits an item.",
        brief: "Serle's Triumph in a socket allows the " + caps.s + "th suffix.", chanceOf: "", use: [used("Serle's Triumph", "rune")], chance: 1, cost: price("Serle's Triumph") })
    else if (extra) push({ state: state(rare && take()), title: "Potent Liquid Contempt: one more " + sideName(extra.t),
        why: "You want " + caps[extra.t] + " " + sideName(extra.t, true) + ", a jewel holds " + cap + ". Potent Liquid Contempt replaces one random mod of a Rare jewel with \"+1 " + (extra.t === "s" ? "Suffix" : "Prefix") + " Modifier allowed\" as a " + sideName(extra.t === "s" ? "p" : "s") + ", fractured: it stays for good and takes one " + sideName(extra.t === "s" ? "p" : "s") + " slot. It can also come the other way round, and it can hit a mod you want.",
        brief: "Potent Liquid Contempt gives the jewel one more " + sideName(extra.t) + ".", chanceOf: "", use: [used("Potent Liquid Contempt", "emotion")], chance: null, cost: price("Potent Liquid Contempt") })

    // 3 · what is in the way
    if (swapDesecrated) {
        push({ state: state(rare && take()), title: "Remove the old desecrated mod",
               why: "An item holds one desecrated mod: " + desOn.name + " has to go before " + label(desRow.best.lines) + " can come. With the omen the orb removes the desecrated mod for sure.",
               brief: "Orb of Annulment with " + OMEN_OF_LIGHT + ".", chanceOf: "Chance that it removes the desecrated mod",
               use: lightUses, chance: 1, cost: sum(lightUses) })
        // The steps after it count without that mod.
        var ds = sd[desOn.t]
        ds.junk--; ds.used--; ds.free++
        if (desOn.wrong) ds.wrong--
        ds.remove = Math.max(0, Math.min(ds.junk, Math.max(ds.wrong, ds.used + ds.missing.length + (desRow.t === desOn.t ? 1 : 0) - cap)))
        removals = sd.p.remove + sd.s.remove
    }
    // A side left as it is: what does not fit beside the mods in the way
    // is given up, the route goes on with the rest.
    for (var sk = 0; rare && sk < 2; sk++) {
        var xs = sd[sides[sk]]
        if (xs.remove === 0 || !skip["remove-" + sides[sk]]) continue
        var dropped = [], fits = []
        for (var sm = 0; sm < xs.missing.length; sm++) (fits.length < xs.free && xs.missing[sm].status !== "has" ? fits : dropped).push(xs.missing[sm])
        xs.missing = fits
        xs.remove = 0
        push({ id: "remove-" + sides[sk], state: "skipped", title: "Remove what is in the way (" + sideName(sides[sk], true) + ")",
               why: "Left out: the " + sideName(sides[sk], true) + " in the way stay on the item." + (dropped.length ? " " + names(dropped) + " will not fit then; the route goes on with the rest." : ""),
               chance: null, cost: null })
        missing = sd.p.missing.length + sd.s.missing.length + bloodMissing.length
        removals = sd.p.remove + sd.s.remove
        magicEss = essencesFor(p, sd.p.missing.concat(sd.s.missing), false)
        rareEss = essencesFor(p, sd.p.missing.concat(sd.s.missing), true)
    }
    if (rare && removals > 0) {
        var side = sd.p.remove > 0 ? "p" : "s"
        var x2 = sd[side]
        var hit = x2.junk / x2.used
        var risk = x2.keep.length > 0 ? " Risk: it can also hit " + names(x2.keep) + "." : " Nothing you want is at risk."
        var goal = names(x2.missing.concat(desRow && desRow.t === side ? [desRow] : []))
        var count = x2.remove + (x2.remove === 1 ? " " + sideName(side) + " has" : " " + sideName(side, true) + " have")
        var odds = x2.junk + " of the " + x2.used + " " + sideName(side, true) + " " + (x2.junk === 1 ? "is" : "are") + " in the way."
        // An essence that swaps a mod of this side for a wanted one.
        var swap = null
        for (var e = 0; e < rareEss.length && !swap; e++) if (rareEss[e].row.t === side) swap = rareEss[e]
        var ways = [{ id: "annul", label: "Annulment" }, { id: "chaos", label: "Chaos Orb" }]
        if (swap) ways.push({ id: "essence", label: "Essence" })
        var rid = "remove-" + side
        var taken = way[rid] === "chaos" || (way[rid] === "essence" && swap) ? way[rid] : "annul"
        if (taken === "chaos") {
            var cu = [used(OMENS.erase[side], "omen"), used("Chaos Orb")]
            push({ id: rid, state: state(take()), title: "Swap what is in the way", ways: ways, way: taken,
                   why: count + " to go, so that " + goal + " fits. A Chaos Orb removes one mod and adds a new random one in the same go; with the omen it takes one of the " + sideName(side, true) + " only: " + odds + " The new mod can be a wanted one, or one in the way again." + risk,
                   brief: "Chaos Orb with an omen for the " + sideName(side, true) + ".", chanceOf: "Chance that it removes one in the way",
                   use: cu, chance: hit, alt: "No empty slot in between, but less control than removing and adding in two steps.",
                   cost: average(cu, hit, 0) === null ? null : average(cu, hit, 0) * removals })
        } else if (taken === "essence") {
            var eu = [used(OMENS.crystal[side], "omen"), used(swap.ess.name, "essence")]
            push({ id: rid, state: state(take()), title: "Swap what is in the way for " + label(swap.ess.lines), ways: ways, way: taken,
                   why: count + " to go. " + swap.ess.name + " removes one mod and adds " + swap.ess.lines.join(", ") + " for sure; with the omen it takes one of the " + sideName(side, true) + " only: " + odds + risk,
                   brief: swap.ess.name + " with an omen for the " + sideName(side, true) + ".", chanceOf: "Chance that it removes one in the way",
                   use: eu, chance: hit, alt: "A miss costs a wanted mod and the essence's mod takes its place.",
                   cost: sum(eu) })
            // That mod is no longer missing in the steps after it.
            var after = []
            for (var am = 0; am < x2.missing.length; am++) if (x2.missing[am].key !== swap.row.key) after.push(x2.missing[am])
            x2.missing = after
        } else {
            var uses = [used(OMENS.annul[side], "omen"), used("Orb of Annulment")]
            var alt = swap ? "Or " + swap.ess.name + ": it removes one mod, then adds " + label(swap.ess.lines) + " for sure." : "Without the omen the orb picks from all " + (st.used.p + st.used.s) + " mods."
            push({ id: rid, state: state(take()), title: "Remove what is in the way", ways: ways, way: taken,
                   why: count + " to go, so that " + goal + " fits. With the omen the orb removes one of the " + x2.used + " " + sideName(side, true) + " only: " + odds + risk,
                   brief: "Orb of Annulment with an omen for the " + sideName(side, true) + ".", chanceOf: "Chance that it removes one in the way",
                   use: uses, chance: hit, alt: alt, cost: average(uses, hit, 0) === null ? null : average(uses, hit, 0) * removals })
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
    var fills = { p: sd.p.missing.length, s: sd.s.missing.length }
    if (lastByBone && !desRow) fills[lastSide]--
    var fillCount = fills.p + fills.s
    if (fillCount > 0) {
        if (fills[fillSide] === 0) { fillSide = other; other = fillSide === "p" ? "s" : "p" }
        var ex = bestOrb(p, st, "exalt", [fillSide], price)
        var exUses = needOmen(fillSide) ? [used(OMENS.exalt[fillSide], "omen"), used(ex.name)] : [used(ex.name)]
        var isNow = rare && canFill(fillSide) && take()
        var plain = ORBS.exalt[0][0]
        // With average rolls: each wanted mod that lands leaves fewer to hit.
        var fillCost = 0
        for (var fs = 0; fs < 2 && fillCost !== null; fs++) {
            var t2 = sides[fs]
            if (fills[t2] === 0) continue
            var o2 = t2 === fillSide ? ex : bestOrb(p, st, "exalt", [t2], price)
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
               alt: needOmen(fillSide) ? "Cheaper, less sure: " + plain + " alone can also add a " + sideName(other) + "." : (ex.name !== plain ? "Cheaper, lower tiers too: " + plain + "." : ""),
               cost: fillCost })
    }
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
        if (needOmen(lastSide)) lordUses.push(used(OMENS.bone[lastSide], "omen"))
        if (lordOmen) lordUses.push(used(lordOmen, "omen"))
        lordUses.push(used("Preserved " + bone, "bone"))
        var lordNow = rare && fillCount === 0 && sd[lastSide].free > 0 && sd[lastSide].remove === 0 && take()
        var again = sum(lightUses)
        push({ state: state(lordNow), title: "Last slot: desecrate for " + what,
               why: "Only desecration gives this mod of " + desRow.lord + ". Use the bone on the item, then reveal it at the Well of Souls: you choose one of three mods." + (lordOmen ? " " + lordOmen + " puts a mod of " + desRow.lord + " among the three." : " The omens that call a lord's mod work on weapons and jewellery only: here the three come from the whole pool.") + (needOmen(lastSide) ? " The other omen makes it a " + sideName(lastSide) + "." : ""),
               brief: "Desecrate with a Preserved " + bone + (lordOmen ? " and " + lordOmen : "") + ", then choose " + what + " at the Well of Souls.",
               chanceOf: "Chance that " + what + " is among the three",
               use: lordUses, chance: seen,
               alt: "A miss: take the best of the three, or remove it with " + OMEN_OF_LIGHT + " and an Orb of Annulment and desecrate again." + (lordOmen ? "" : " An Ancient " + bone + " leaves out mods below level 40: better odds, higher price."),
               cost: average(lordUses, seen, again === null ? annulCost() : again) })
    } else if (lastByBone) {
        var lastRows = sd[lastSide].missing
        var deep = false
        for (var l = 0; l < lastRows.length; l++) if (lastRows[l].min > 0 && lastRows[l].minTier && lastRows[l].minTier.level >= 40) deep = true
        var tier = p.ilvl <= 64 && !deep ? "Gnawed" : deep ? "Ancient" : "Preserved"
        var one = rollShare(p, st, [lastSide], tier === "Ancient" ? 40 : 0)
        var three = 1 - Math.pow(1 - one, 3)
        var boneUses = needOmen(lastSide) ? [used(OMENS.bone[lastSide], "omen"), used(tier + " " + bone, "bone")] : [used(tier + " " + bone, "bone")]
        var lastNow = rare && fillCount === 0 && canFill(lastSide) && take()
        push({ state: state(lastNow), title: "Last slot: pick 1 of 3",
               why: "Desecrate the item with the bone, then reveal it at the Well of Souls: you choose one of three mods. Best odds for " + (lastNow ? names(lastRows) : "the last missing mod") + "." + (needOmen(lastSide) ? " The omen makes it a " + sideName(lastSide) + "." : "") + (tier === "Ancient" ? " An Ancient bone gives mods of level 40 or more only." : ""),
               brief: "Desecrate with a " + tier + " " + bone + " and choose one of three mods at the Well of Souls.", chanceOf: "Chance that one of the three is wanted",
               use: boneUses, chance: three,
               alt: "Mods of the Abyssal Lords can be among the three too: they are in the pool, marked DESECRATED.",
               cost: average(boneUses, three, annulCost()) })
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
               cost: price(vial) })
    }
    push({ state: "later", title: "Finish", why: "Divine Orb for better numbers, then quality, sockets and runes.", cost: 0 })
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
