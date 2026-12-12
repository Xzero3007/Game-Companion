// The PoE 2 crafting helper's rules (qml/poe2/craftkit.js) without Qt,
// with the real data (data/poe2/craft.json): node tools/poe2-craft-test.js
const fs = require('fs')
const path = require('path')
const assert = require('assert')
const root = path.join(__dirname, '..')
const src = fs.readFileSync(path.join(root, 'qml', 'poe2', 'craftkit.js'), 'utf8')
    .split('\n').filter((l) => !l.startsWith('.pragma')).join('\n')
// No array iterators in the kit (Qt's JavaScript crashed in them, 0.8.43).
assert.ok(!/\bfor\s*\(\s*(?:const|let|var)\s+\w+\s+of\b/.test(src), 'craftkit.js uses for…of')
assert.ok(!/\.\.\.\w/.test(src), 'craftkit.js spreads an array')
const K = {}
new Function('K', src + '\nfor (const n of ["parseItem","pool","matchMods","state","steps","shape","percent","chipHas","slotsOf","ORBS"]) K[n]=eval(n);')(K)
const data = JSON.parse(fs.readFileSync(path.join(root, 'data', 'poe2', 'craft.json'), 'utf8'))
assert.ok(/Path of Building/.test(data.source) && /MIT/.test(data.source))

// Shapes: the game's rolled value with its range and PoB's range compare.
assert.equal(K.shape('+120(111-130) to Evasion Rating'), K.shape('+(147-176) to Evasion Rating'))
assert.equal(K.shape('Adds 12(10-14) to 17(15-22) Fire damage to Attacks'), K.shape('Adds (25-29) to (37-45) Fire Damage to Attacks'))
assert.notEqual(K.shape('+33% to Cold Resistance'), K.shape('+33% to Fire Resistance'))

// The price check's demo gloves (advanced copy).
const gloves = 'Item Class: Gloves\nRarity: Rare\nGrim Grip\nSpiked Bracers\n--------\nEvasion Rating: 631 (augmented)\n--------\nRequires: Level 78, 111 Dex\n--------\nSockets: S \n--------\nItem Level: 82\n--------\n+14% to Cold and Chaos Resistances (rune)\n--------\n{ Implicit Modifier }\nGain 1 Rage on Melee Hit (implicit)\n--------\n{ Prefix Modifier "Agile" (Tier: 2) — Defences }\n+120(111-130) to Evasion Rating\n{ Prefix Modifier "Smouldering" (Tier: 4) — Damage, Elemental, Fire, Attack }\nAdds 12(10-14) to 17(15-22) Fire damage to Attacks\n{ Suffix Modifier "of the Ice" (Tier: 3) — Elemental, Cold, Resistance }\n+33(31-35)% to Cold Resistance\n{ Suffix Modifier "of Order" (Tier: 4) — Chaos, Resistance }\n+11(9-12)% to Chaos Resistance\n{ Suffix Modifier "of Plunder" (Tier: 2) }\n17(15-18)% increased Rarity of Items found\n'
const it = K.parseItem(gloves, data.bases)
assert.equal(it.base, 'Spiked Bracers')
assert.equal(it.rarity, 'Rare')
assert.equal(it.ilvl, 82)
assert.ok(it.advanced)
assert.deepEqual(it.mods.map((m) => m.t).join(''), 'ppsss')
assert.equal(it.mods[0].affix, 'Agile')
assert.equal(it.mods[0].tier, 2)

const p = K.pool(data, it.base, it.ilvl)
assert.equal(p.cls, 'Gloves')
const keys = p.groups.map((g) => g.key)
assert.ok(keys.indexOf('p:IncreasedLife') >= 0)
assert.ok(keys.indexOf('s:IncreasedAttackSpeed') >= 0)
assert.ok(keys.indexOf('p:LocalEnergyShield') < 0, 'no energy shield on evasion gloves')
assert.ok(keys.indexOf('s:SpellDamage') < 0)
// Prefixes first, tiers best first.
assert.equal(p.groups[0].t, 'p')
const life = p.groups.find((g) => g.key === 'p:IncreasedLife')
assert.ok(life.tiers[0].level >= life.tiers[1].level)
assert.equal(life.tiers[0].tier, 1)

// A low item level reaches fewer tiers.
const low = K.pool(data, it.base, 20)
const lowLife = low.groups.find((g) => g.key === 'p:IncreasedLife')
assert.ok(lowLife.reach < lowLife.tiers.length && lowLife.top > 1)

const got = K.matchMods(p, it)
assert.deepEqual(got.map((g) => g.key), ['p:LocalEvasionRating', 'p:FireDamage', 's:ColdResistance', 's:ChaosResistance', 's:ItemFoundRarityIncrease'])
assert.equal(got[2].tier, 3)

// The state: on the item locked, wanted, open.
const st = K.state(p, it, { 'p:IncreasedLife': 3, 's:IncreasedAttackSpeed': 2, 's:ColdResistance': 0 })
assert.deepEqual(st.used, { p: 2, s: 3 })
assert.deepEqual(st.free, { p: 1, s: 0 })
const row = (k) => st.rows.find((r) => r.key === k)
assert.equal(row('p:LocalEvasionRating').status, 'has')
assert.equal(row('s:ColdResistance').status, 'has')
assert.equal(row('p:IncreasedLife').status, 'want')
assert.equal(row('p:IncreasedLife').min, 3)
assert.equal(row('p:IncreasedMana').status, 'open')
assert.deepEqual(st.target, { p: { want: 1, done: 0 }, s: { want: 2, done: 1 } })
assert.ok(!st.reached)

// The steps: a prefix can come by an exalted orb; suffixes are full, so
// an annulment is named; the cheapest per hit first.
const prices = { 'Exalted Orb': 1, 'Greater Exalted Orb': 6, 'Orb of Annulment': 14, 'Chaos Orb': 2 }
const s = K.steps(p, it, st, (n) => prices[n])
const names = s.map((x) => x.name)
assert.ok(names.indexOf('Exalted Orb') >= 0)
assert.ok(names.indexOf('Orb of Annulment') >= 0)
assert.ok(names.indexOf('Orb of Augmentation') < 0)
assert.ok(s[0].best && s[0].price !== null)
const ann = s.find((x) => x.name === 'Orb of Annulment')
assert.equal(ann.share, 3 / 5)
const ex = s.find((x) => x.name === 'Exalted Orb')
assert.ok(ex.share > 0 && ex.share < 0.5, 'exalt share ' + ex.share)
// A greater orb never hits less often than a plain one for a top-tier target.
const top = K.state(p, it, { 'p:IncreasedLife': 1 })
const s2 = K.steps(p, it, top, () => null)
assert.ok(s2.find((x) => x.name === 'Greater Exalted Orb').share >= s2.find((x) => x.name === 'Exalted Orb').share)

// Target reached once the wanted mods are on the item.
const done = K.state(p, it, { 's:ColdResistance': 3, 'p:FireDamage': 0 })
assert.ok(done.reached)
assert.ok(K.steps(p, it, done, () => null)[0].done)
// A worse tier than wanted does not count.
assert.ok(!K.state(p, it, { 's:ColdResistance': 1 }).reached)

// A magic item: the base out of its name, one prefix and one suffix.
const magic = K.parseItem('Item Class: Gloves\nRarity: Magic\nHale Spiked Bracers of the Ice\n--------\nItem Level: 75\n--------\n{ Prefix Modifier "Hale" (Tier: 9) — Life }\n+12(10-19) to maximum Life\n{ Suffix Modifier "of the Ice" (Tier: 8) — Elemental, Cold, Resistance }\n+8(6-10)% to Cold Resistance\n', data.bases)
assert.equal(magic.base, 'Spiked Bracers')
assert.equal(K.slotsOf(magic), 1)
const mp = K.pool(data, magic.base, magic.ilvl)
const ms = K.state(mp, magic, { 's:FireResistance': 0 })
assert.deepEqual(ms.free, { p: 0, s: 0 })
const msteps = K.steps(mp, magic, ms, () => null).map((x) => x.name)
assert.ok(msteps.indexOf('Regal Orb') >= 0 && msteps.indexOf('Orb of Augmentation') < 0)

// A normal item: transmutation and alchemy.
const normal = K.parseItem('Item Class: Gloves\nRarity: Normal\nSpiked Bracers\n--------\nItem Level: 80\n', data.bases)
const np = K.pool(data, normal.base, normal.ilvl)
const nsteps = K.steps(np, normal, K.state(np, normal, { 'p:IncreasedLife': 0 }), () => null).map((x) => x.name)
assert.ok(nsteps.indexOf('Orb of Transmutation') >= 0 && nsteps.indexOf('Orb of Alchemy') >= 0)

// Without the advanced copy, corrupted, not an item.
const plain = K.parseItem(gloves.replace(/\{[^}]*\}\n/g, ''), data.bases)
assert.ok(!plain.advanced)
assert.ok(/Ctrl\+Alt\+C/.test(K.steps(p, plain, K.state(p, plain, {}), null)[0].note))
const bad = K.parseItem(gloves.replace('Item Level: 82\n', 'Item Level: 82\n--------\nCorrupted\n'), data.bases)
assert.ok(bad.corrupted)
assert.ok(/Corrupted/.test(K.steps(p, bad, K.state(p, bad, {}), null)[0].note))
assert.equal(K.parseItem('hello', data.bases).error, 'not_an_item')
assert.equal(K.pool(data, 'No Such Base', 80), null)

// What fits the build (the planner, later) rides on the rows.
const fit = K.state(p, it, {}, { 'p:IncreasedLife': { score: 0.9, why: 'Life for the build' } })
assert.equal(fit.rows.find((r) => r.key === 'p:IncreasedLife').fit.score, 0.9)
assert.equal(fit.rows.find((r) => r.key === 'p:IncreasedMana').fit, null)

// Chips and percentages.
assert.ok(K.chipHas('life', ['life', 'resource']))
assert.ok(!K.chipHas('resist', ['life']))
assert.equal(K.percent(0.004), '< 1 %')
assert.equal(K.percent(0.25), '25 %')

console.log('poe2 craft: all good')
