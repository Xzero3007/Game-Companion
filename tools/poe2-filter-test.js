// The loot filter helper's rules (qml/poe2/filterkit.js): node tools/poe2-filter-test.js
const fs = require("fs"), path = require("path"), assert = require("assert")
const load = (f) => { const m = {}; const src = fs.readFileSync(path.join(__dirname, "../qml/poe2", f), "utf8").replace(/^\.pragma.*$/m, ""); return new Function(src + "\nreturn { " + [...src.matchAll(/^(?:function|var) (\w+)/gm)].map((x) => x[1]).join(", ") + " }")() }
const FK = load("filterkit.js"), CK = load("craftkit.js")
const bases = JSON.parse(fs.readFileSync(path.join(__dirname, "../data/poe2/craft.json"))).bases
const read = (t) => FK.item(t, CK.parseItem(t, bases))

let it = read("Item Class: Gloves\nRarity: Magic\nAgile Spiked Bracers of Order\n--------\nQuality: +12% (augmented)\n--------\nSockets: S S \n--------\nItem Level: 82\n--------\nCorrupted\n")
assert.deepStrictEqual([it["class"], it.base, it.rarity, it.level, it.quality, it.sockets, it.corrupted], ["Gloves", "Spiked Bracers", "Magic", 82, 12, 2, true])
it = read("Item Class: Gloves\nRarity: Normal\nSuperior Spiked Bracers\n--------\nItem Level: 8\n")
assert.strictEqual(it.base, "Spiked Bracers")
it = read("Item Class: Stackable Currency\nRarity: Currency\nDivine Orb\n--------\nStack Size: 1.250/5000\n--------\n")
assert.deepStrictEqual([it.base, it.stack, FK.hasRarity(it), FK.rule(it, FK.start(it, null)).rarity], ["Divine Orb", 1250, false, ""])
assert.strictEqual(FK.scopeWord(it), "All stackable currency")
it = read("Item Class: Waystones\nRarity: Rare\nDoom\nWaystone (Tier 15)\n--------\nItem Level: 79\n")
assert.strictEqual(it.tier, 15)
const p = FK.start(it, { own: true, look: { show: false, size: 20 } })
assert.deepStrictEqual(p.look, { show: false, size: 20 })
assert.strictEqual(FK.start(it, { own: false, look: { show: false } }).look.show, true)
p.whole = true
assert.strictEqual(FK.rule(it, p).base, "")
assert.strictEqual(FK.qt("#11223344"), "#44112233")
assert.strictEqual(FK.after(FK.ICONS, "0 Purple Hexagon"), "")
assert.strictEqual(FK.sizeWord({ show: true, size: 45 }), "Shown, big")
console.log("filter kit ok")
