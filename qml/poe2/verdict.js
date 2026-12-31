.pragma library
// "Wear it or sell it?" (MN, 2026-12-23): reads what the planner's engine
// says a copied item would change in each slot it fits ({ slot, label,
// worn, delta }) and picks the best one. Index loops only (no array
// iterators in Qt's JavaScript). Test: node tools/poe2-verdict-test.js

/// The best slot and a word for it, or null without slots. `dps` and `ehp`
/// are the build's own numbers; `needs` the item's level, `level` the
/// character's.
///   wear  clearly better and nothing important lost
///   even  hardly a change
///   mixed one side up, the other down, or nothing sure to go by: the
///         person decides
///   sell  what is worn is better
/// A slot's `skills` ({ name, main, before, after, gone, new, failed })
/// are every skill's own damage with and without the item: one skill
/// losing more than 5% rules "wear" out, one gaining 2% rules "sell" out.
/// "sell" is said only where damage was calculated and changed (MN,
/// 2026-12-30: "SELL IT" stood there without a damage line; cornerstone
/// 28e: nothing guessed gets a sure verdict). `damage` says what was found:
///   "changed"  some skill's damage moves
///   "same"     calculated, no skill's damage moves
///   "none"     no skill of the build has a damage figure
/// An Affinity step lost (`affinities`) rules "wear" out too.
function judge(slots, dps, ehp, needs, level) {
    let best = null
    for (let i = 0; i < slots.length; i++) {
        const d = slots[i].delta || {}
        const off = dps > 0 ? (d.dps || 0) / dps : 0
        const def = ehp > 0 ? (d.TotalEHP || 0) / ehp : 0
        const list = slots[i].skills || []
        const rows = []
        let worst = 0, top = 0, known = dps > 0, moved = Math.abs(off) >= 0.0005, failed = false
        for (let k = 0; k < list.length; k++) {
            const sk = list[k]
            if (sk.failed) { failed = true; continue }
            if (!(sk.before > 0) && !(sk.after > 0)) continue
            known = true
            const rel = sk.before > 0 ? sk.after / sk.before - 1 : 1
            if (Math.abs(rel) >= 0.0005) moved = true
            if (rel < worst) worst = rel
            if (rel > top) top = rel
            rows.push({ name: sk.name, main: !!sk.main, rel: rel, before: sk.before, after: sk.after, gone: !!sk.gone, fresh: !!sk.new })
        }
        // The slot is chosen by the main skill and the defence, as before;
        // among equals by what the other skills gain or lose.
        const sum = off + def
        const rest = worst + top
        if (!best || sum > best.sum + 1e-9 || (Math.abs(sum - best.sum) <= 1e-9 && rest > best.rest)) {
            best = { index: i, off: off, def: def, sum: sum, rest: rest, worst: worst, top: top, rows: rows, damage: !known ? "none" : moved ? "changed" : "same", failed: failed }
        }
    }
    if (!best) return null
    const s = slots[best.index]
    const aff = s.affinities || []
    let lost = false
    for (let i = 0; i < aff.length; i++) if (aff[i].steps < 0) lost = true
    const low = Math.min(best.off, best.def, best.worst), high = Math.max(best.off, best.def, best.top)
    let word = "sell"
    if (high < 0.01 && low > -0.01) word = "even"
    else if (best.sum >= 0.01 && low >= -0.05) word = "wear"
    else if (high >= 0.02) word = "mixed"
    // No sure word on what was not calculated or shows no change.
    if (word === "sell" && best.damage !== "changed") word = "mixed"
    if (word === "wear" && (best.damage === "none" || lost)) word = "mixed"
    if (word === "even" && lost) word = "mixed"
    best.rows.sort(function (x, y) { return (y.main ? 1 : 0) - (x.main ? 1 : 0) || Math.abs(y.rel) - Math.abs(x.rel) })
    return { word: word, slot: s.slot, label: s.label, worn: s.worn || "", delta: s.delta || {}, tooHigh: needs > 0 && level > 0 && needs > level ? needs : 0,
        damage: best.damage, failed: best.failed, skills: best.rows, affinities: aff, lost: lost }
}

/// An uncut gem's text: { name, kind: "skill"|"spirit"|"support", level }
/// of what is offered (English client), or null.
function uncutGem(text) {
    const m = /^(Uncut (Skill|Spirit|Support) Gem \(Level (\d+)\))$/m.exec(String(text || "").replace(/\r/g, ""))
    return m ? { name: m[1], kind: m[2].toLowerCase(), level: Number(m[3]) } : null
}

/// The engine's answer about an uncut gem ({ level, character, gems }) read
/// for the price check: { word, title, gem, others }. `dps` and `ehp` are
/// the build's own numbers.
///   use    raises a skill that counts
///   spare  every skill is there already, or nothing gets stronger
function gem(r, dps, ehp) {
    if (!r || !r.build) return null
    const list = []
    for (let i = 0; i < r.gems.length; i++) {
        const g = r.gems[i]
        const d = g.delta || {}
        const whole = (dps > 0 ? (d.dps || 0) / dps : 0) + (ehp > 0 ? (d.TotalEHP || 0) / ehp : 0)
        const own = g.own && g.own.before > 0 ? g.own.after / g.own.before - 1 : 0
        list.push({ group: g.group, index: g.index, name: g.name, level: g.level, there: g.level >= r.level, needs: g.needs > r.character ? g.needs : 0, delta: d, whole: whole, own: own, main: g.main, at: i })
    }
    // The main skill first where it can be raised, then by what it brings.
    list.sort(function (a, b) {
        if (a.there !== b.there) return a.there ? 1 : -1
        return b.whole - a.whole || b.own - a.own || a.at - b.at
    })
    const best = list.length && !list[0].there ? list[0] : null
    return { word: best && (best.whole > 0.0005 || best.own > 0.0005) ? "use" : "spare", level: r.level, best: best, others: best ? list.slice(1) : list }
}

// ------------------------------------------------ reading the worn gear

/// The worn slots in the order they are read: [slot of the engine, label].
var GEAR = [["Weapon 1", "Weapon"], ["Weapon 2", "Off hand"], ["Helmet", "Helmet"], ["Body Armour", "Body armour"], ["Gloves", "Gloves"], ["Boots", "Boots"], ["Amulet", "Amulet"], ["Ring 1", "Ring 1"], ["Ring 2", "Ring 2"], ["Belt", "Belt"]]
var OFF_HAND = ["Shields", "Bucklers", "Foci", "Quivers"]
var ARMOUR = { "Helmets": "Helmet", "Body Armours": "Body Armour", "Gloves": "Gloves", "Boots": "Boots", "Amulets": "Amulet", "Belts": "Belt" }
var WEAPONS = /^(Bows|Crossbows|Wands|Sceptres|Staves|Quarterstaves|Spears|Claws|Daggers|Flails|Traps|Talismans|(One|Two) Hand (Maces|Swords|Axes))$/

/// The slot a copied item goes into, given what was read already
/// ({ slot: name }): "" when it is not worn gear. A second weapon goes to
/// the off hand, a second ring to the other hand; `want` (a slot the
/// person clicked) wins where the item fits it.
function gearSlot(text, read, want) {
    const m = /^Item Class: (.+)$/m.exec(String(text || "").replace(/\r/g, ""))
    if (!m) return ""
    const cls = m[1].trim()
    let fits = []
    if (ARMOUR[cls]) fits = [ARMOUR[cls]]
    else if (cls === "Rings") fits = ["Ring 1", "Ring 2"]
    else if (OFF_HAND.indexOf(cls) >= 0) fits = ["Weapon 2"]
    else if (WEAPONS.test(cls)) fits = ["Weapon 1", "Weapon 2"]
    if (!fits.length) return ""
    if (want && fits.indexOf(want) >= 0) return want
    for (let i = 0; i < fits.length; i++) if (!read[fits[i]]) return fits[i]
    return fits[0]
}
/// The copied item's name for the list ("Storm Call").
function gearName(text) {
    const lines = String(text || "").replace(/\r/g, "").split("\n")
    for (let i = 0; i < lines.length; i++) if (/^Rarity: /.test(lines[i])) return (lines[i + 1] || "").trim()
    return ""
}
