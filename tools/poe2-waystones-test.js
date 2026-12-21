// The PoE 2 waystone checker's rules (qml/poe2/waystonekit.js) without Qt,
// with the real data (data/poe2/waystones.json): node tools/poe2-waystones-test.js
const fs = require('fs')
const path = require('path')
const assert = require('assert')
const root = path.join(__dirname, '..')
const src = fs.readFileSync(path.join(root, 'qml', 'poe2', 'waystonekit.js'), 'utf8')
    .split('\n').filter((l) => !l.startsWith('.pragma')).join('\n')
// No array iterators in the kit (Qt's JavaScript crashed in them, 0.8.43).
assert.ok(!/\bfor\s*\(\s*(?:const|let|var)\s+\w+\s+of\b/.test(src), 'waystonekit.js uses for…of')
assert.ok(!/\.\.\.\w/.test(src), 'waystonekit.js spreads an array')
const K = {}
new Function('K', src + '\nfor (const n of ["prepare","atLeast","valuePiece","regex","shownText","termMatches","parseWaystone","check","advice","badIds","traitsOf","starters","modOf","describe","normal","stateOf","FIXED","VALUES","LIMIT"]) K[n]=eval(n);')(K)
const data = K.prepare(JSON.parse(fs.readFileSync(path.join(root, 'data', 'poe2', 'waystones.json'), 'utf8')))
assert.ok(data.mods.length >= 40, 'mods: ' + data.mods.length)

// Every mod has a piece, found in its own text and in no other line.
const all = []
for (const f of K.FIXED) all.push({ id: '', t: f.toLowerCase() })
for (const m of data.mods) for (const l of m.lines) all.push({ id: m.id, t: l.toLowerCase() })
for (const m of data.mods) {
    assert.ok(m.piece && m.piece.length >= 4, m.text + ': no piece')
    assert.ok(/^[a-z][a-z ',]*[a-z]$/.test(m.piece) && !/(^|[^a-z])[a-z] | [a-z]($|[^a-z])/.test(m.piece), m.piece)
    assert.ok(m.lines.some((l) => l.toLowerCase().includes(m.piece)), m.piece)
    for (const a of all) if (a.id !== m.id && !m.alsoIn.includes(a.id)) assert.ok(!a.t.includes(m.piece), m.piece + ' also in ' + a.t)
    if (m.alsoIn.length) console.log('shared: ' + m.text + ' -> ' + m.piece + ' also ' + m.alsoIn)
}

// The samples' random names hold no piece.
for (const name of ['Desolate Route', 'Blasted Control', 'Hydra Fang', 'Torture Song', 'Grim Grip']) {
    for (const m of data.mods) assert.ok(!name.toLowerCase().includes(m.piece), m.piece + ' in ' + name)
}

// Numbers of at least n.
const geq = (n) => new RegExp('^' + K.atLeast(n) + '$')
for (const n of [1, 5, 9, 10, 34, 80, 99, 100, 125, 250, 999]) {
    for (let v = 0; v < 1000; v++) assert.equal(geq(n).test(String(v)), v >= n, n + ' vs ' + v)
}

// The real waystones (EE2's samples, advanced copies).
const one = 'Item Class: Waystones\nRarity: Rare\nDesolate Route\nWaystone (Tier 14)\n--------\nRevives Available: 2 (augmented)\nPack Size: +34% (augmented)\nRare Monsters: +28% (augmented)\nWaystone Drop Chance: +75% (augmented)\n--------\nItem Level: 80\n--------\n{ Prefix Modifier "Shocking" (Tier: 1) }\nArea has patches of Shocked Ground — Unscalable Value\n{ Prefix Modifier "Painful" (Tier: 1) }\n28(26-30)% increased Monster Damage\n{ Suffix Modifier "of Splitting" (Tier: 2) }\nMonsters fire 2 additional Projectiles\n{ Suffix Modifier "of Destruction" (Tier: 1) }\nMonsters have 293(260-300)% increased Critical Hit Chance\n+26(26-30)% to Monster Critical Damage Bonus\n--------\nCan be used in a Map Device, allowing you to enter a Map. Waystones can only be used once.\n'
const two = 'Item Class: Waystones\nRarity: Rare\nBlasted Control\nWaystone (Tier 16)\n--------\nRevives Available: 0 (augmented)\nPack Size: +20% (augmented)\nMagic Monsters: +30% (augmented)\nRare Monsters: +71% (augmented)\nWaystone Drop Chance: +90% (augmented)\nItem Rarity: +17% (augmented)\nMonster Effectiveness: +45% (augmented)\n--------\nItem Level: 79\n--------\n{ Prefix Modifier "Painful" (Tier: 1) }\n30(26-30)% increased Monster Damage\n{ Prefix Modifier "Enduring" (Tier: 1) }\nMonsters are Armoured\n{ Prefix Modifier "Slowing" (Tier: 1) }\nPlayers are periodically Cursed with Temporal Chains — Unscalable Value\n{ Suffix Modifier "of the Unwavering" (Tier: 1) }\nMonsters have 71(70-79)% increased Ailment Threshold\nMonsters have 72(70-79)% increased Stun Threshold\n{ Suffix Modifier "of Drought" (Tier: 1) }\nPlayers gain 33(35-30)% reduced Flask Charges\n{ Suffix Modifier "of Shattering" (Tier: 1) }\nMonsters Break Armour equal to 36(30-45)% of Physical Damage dealt\n--------\nCan be used in a Map Device, allowing you to enter a Map. Waystones can only be used once.\n--------\nCorrupted\n'
const w1 = K.parseWaystone(one)
const w2 = K.parseWaystone(two)
assert.equal(K.parseWaystone('Item Class: Gloves\nRarity: Rare\n'), null)
assert.equal(w1.tier, 14)
assert.equal(w2.tier, 16)
assert.equal(w1.values.pack, 34)
assert.equal(w2.values.rarity, 17)
assert.ok(!w1.corrupted && w2.corrupted)
assert.equal(w1.lines.length, 5)
assert.equal(w2.lines.length, 7)
assert.ok(!/\{|\(26-30\)|Unscalable/.test(w1.text))
assert.ok(w1.text.includes('Monsters have 293% increased Critical Hit Chance'))
const idOf = (re) => data.mods.find((m) => re.test(m.text)).id
const shock = idOf(/Shocked Ground/), dmg = idOf(/increased Monster Damage/), crit = idOf(/Critical Hit Chance/)
const temporal = idOf(/Temporal Chains/), ailment = idOf(/Ailment Threshold/), flask = idOf(/Flask Charges/)
const armoured = idOf(/Monsters are Armoured/), proj = idOf(/additional Projectiles/), recovery = idOf(/less Recovery Rate/)
// Every line of the samples is known.
for (const l of w1.lines.concat(w2.lines)) {
    if (/Critical Damage Bonus|Stun Threshold/.test(l)) continue // second lines
    assert.ok(K.modOf(data, l), 'unknown line: ' + l)
}
assert.equal(K.modOf(data, 'Monsters have 71% increased Ailment Threshold').id, ailment)

// The search text and what it finds, run as the stash runs it.
const finds = (sel, item) => K.regex(data, sel).terms.every((t) => K.termMatches(t.text, item.text))
let sel = { avoid: { [temporal]: true } }
assert.ok(finds(sel, w1) && !finds(sel, w2))
assert.ok(/^"!/.test(K.regex(data, sel).text))
sel = { must: { [shock]: true, [crit]: true } }
assert.ok(finds(sel, w1) && !finds(sel, w2))
sel = { should: { [shock]: true, [armoured]: true } }
assert.ok(finds(sel, w1) && finds(sel, w2))
sel = { must: { [dmg]: true, [proj]: true } }
assert.ok(finds(sel, w1) && !finds(sel, w2))
sel = { corrupted: 'no' }
assert.ok(finds(sel, w1) && !finds(sel, w2))
sel = { corrupted: 'yes' }
assert.ok(!finds(sel, w1) && finds(sel, w2))
sel = { tierMin: 15, tierMax: 16 }
assert.ok(!finds(sel, w1) && finds(sel, w2))
assert.ok(K.regex(data, sel).text.includes('tier (15|16)\\)'))
sel = { min: { pack: 30 } }
assert.ok(finds(sel, w1) && !finds(sel, w2))
sel = { min: { rare: 50, drop: 80 } }
assert.ok(!finds(sel, w1) && finds(sel, w2))
sel = { min: { rarity: 10 } }
assert.ok(!finds(sel, w1) && finds(sel, w2))
// Value labels stay apart: "Rare Monsters:" is not "Item Rarity:".
assert.notEqual(K.valuePiece('Rare Monsters'), K.valuePiece('Magic Monsters'))
// Avoiding every mod still fits the box.
const every = {}
for (const m of data.mods) every[m.id] = true
const big = K.regex(data, { avoid: every })
assert.ok(big.length > 0)
console.log('avoid all: ' + big.length + ' characters')
const r = K.regex(data, { avoid: { [temporal]: true, [recovery]: true, [flask]: true } })
assert.ok(!r.over && r.length < 40, r.text)

// Plain words for what the search asks (MN, 2026-12-21: wanted mods with
// "all of them" hid a waystone and he could not see why).
const chaos = idOf(/Extra Chaos/)
const said = K.describe(data, { must: { [chaos]: true, [shock]: true }, should: { [crit]: true, [proj]: true }, avoid: { [temporal]: true }, min: { pack: 20 } })
assert.equal(said.length, 4)
assert.ok(said[0].kind === 'avoid' && said[0].text.includes('Temporal Chains'))
assert.ok(said[1].kind === 'must' && said[1].text.includes('all of') && said[1].text.includes('Extra Chaos') && said[1].text.includes('Shocked Ground'))
assert.ok(said[2].kind === 'should' && said[2].text.includes('At least one of') && said[2].text.includes('Projectiles'))
assert.ok(said[3].text.includes('Pack size at least 20%'))
// The old choice (one switch for every wanted mod) comes over.
assert.deepEqual(K.normal({ want: { a: true, b: true }, wantAll: true, avoid: { c: true } }), { must: { a: true, b: true }, should: {}, avoid: { c: true } })
assert.deepEqual(K.normal({ want: { a: true }, wantAll: false }), { must: {}, should: { a: true } })
assert.ok(K.describe(data, { want: { [chaos]: true, [shock]: true } })[0].text.includes('At least one of'))
assert.equal(K.stateOf({ should: { x: true } }, 'x'), 'should')
assert.equal(K.describe(data, {}).length, 0)
// MN's waystone of 2026-12-21 (as the game showed it): no avoided mod, so
// with only the avoid list it shows; with chaos and shock wanted it hides.
const bleak = K.parseWaystone('Item Class: Waystones\nRarity: Rare\nBleak Compass\nWaystone (Tier 15)\n--------\nRevives Available: 2 (augmented)\nItem Rarity: +23% (augmented)\nMonster Rarity: +18% (augmented)\nMonster Effectiveness: +13% (augmented)\nWaystone Drop Chance: +55% (augmented)\n--------\nItem Level: 79\n--------\nArea has patches of Chilled Ground\nMonsters take 27% reduced Extra Damage from Critical Hits\nMonster have 103% increased Elemental Ailment Application\nMonsters have 90% increased Stun Buildup\n--------\nCan be used in a Map Device, allowing you to enter a Map. Waystones can only be used once.\n')
const avoidMN = { [crit]: true, [idOf(/Enfeeble/)]: true, [temporal]: true, [idOf(/Elemental Weakness/)]: true }
assert.ok(finds({ avoid: avoidMN }, bleak))
assert.ok(!finds({ avoid: avoidMN, must: { [chaos]: true, [shock]: true } }, bleak))
// Must and should together: MN's Bleak Compass has Chilled Ground and the stun buildup.
const chill = idOf(/Chilled Ground/), stun = idOf(/Stun Buildup/)
assert.ok(finds({ avoid: avoidMN, must: { [chill]: true }, should: { [chaos]: true, [stun]: true } }, bleak))
assert.ok(!finds({ avoid: avoidMN, must: { [chill]: true }, should: { [chaos]: true, [shock]: true } }, bleak))
assert.equal(K.regex(data, { must: { [chill]: true }, should: { [chaos]: true, [stun]: true } }).text, '"chil" "chao|buil"')
assert.equal(K.regex(data, { avoid: avoidMN, want: { [chaos]: true, [shock]: true }, wantAll: true }).text, '"!ed cr|enfe|temp|weak" "chao" "shoc"') // the old shape still reads

// A should mod is missing only when none of them is there.
assert.deepEqual(K.check(data, { should: { [crit]: true, [ailment]: true } }, w2, null).missing, [])
assert.equal(K.check(data, { should: { [crit]: true, [proj]: true } }, w2, null).missing.length, 2)

// Check a copied waystone.
const c = K.check(data, { must: { [crit]: true, [ailment]: true }, avoid: { [temporal]: true } }, w2, null)
assert.ok(!c.fits)
assert.deepEqual(c.missing, [crit])
assert.ok(c.rows.some((x) => x.id === temporal && x.state === 'avoid'))
assert.ok(c.rows.some((x) => x.id === ailment && x.state === 'must'))
assert.equal(c.failed.length, 2, JSON.stringify(c.failed))

// The build's advice.
const storm = K.traitsOf({ stats: { Life: 1200, EnergyShield: 4500, Mana: 1500, CritChance: 12, LifeRegenRecovery: 0, FireResist: 75, ColdResist: 75, LightningResist: 75, ChaosResist: -10 },
    gems: ['Spark', 'Orb of Storms', 'Lightning Conduit', 'Conductivity'], ascendancy: 'Stormweaver', cls: 'Sorceress' })
assert.ok(storm.es && storm.elemental && storm.mana && storm.curses && !storm.crit && !storm.regen)
const adv = K.advice(data, storm, { FireResist: 75, ColdResist: 75, LightningResist: 75, ChaosResist: -10 })
assert.equal(adv[recovery].level, 'bad')
assert.equal(adv[ailment].level, 'bad')
assert.equal(adv[idOf(/Monster Elemental Resistances/)].level, 'bad')
assert.equal(adv[idOf(/Curses on Monsters/)].level, 'bad')
assert.equal(adv[idOf(/Extra Chaos/)].level, 'bad')
assert.ok(adv[idOf(/maximum Player Resistances/)].why.includes('fire 75'))
assert.ok(!adv[crit])
const plainAdv = K.advice(data, {}, {})
assert.equal(plainAdv[recovery].level, 'warn')
assert.ok(!plainAdv[ailment])
assert.ok(Object.keys(K.badIds(adv)).length >= 6)
// The starters are valid choices whose text fits the box.
for (const s of K.starters(data)) {
    const t = K.regex(data, s.sel)
    assert.ok(!t.over && t.length > 0, s.name + ': ' + t.text)
    console.log(s.name + ': ' + t.text)
}
console.log('waystones: ok')
