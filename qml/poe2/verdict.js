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
///   mixed one side up, the other down: the person decides
///   sell  what is worn is better
function judge(slots, dps, ehp, needs, level) {
    let best = null
    for (let i = 0; i < slots.length; i++) {
        const d = slots[i].delta || {}
        const off = dps > 0 ? (d.dps || 0) / dps : 0
        const def = ehp > 0 ? (d.TotalEHP || 0) / ehp : 0
        const sum = off + def
        if (!best || sum > best.sum) best = { index: i, off: off, def: def, sum: sum }
    }
    if (!best) return null
    const low = Math.min(best.off, best.def), high = Math.max(best.off, best.def)
    let word = "sell"
    if (high < 0.01 && low > -0.01) word = "even"
    else if (best.sum >= 0.01 && low >= -0.05) word = "wear"
    else if (high >= 0.02) word = "mixed"
    const s = slots[best.index]
    return { word: word, slot: s.slot, label: s.label, worn: s.worn || "", delta: s.delta || {}, tooHigh: needs > 0 && level > 0 && needs > level ? needs : 0 }
}
