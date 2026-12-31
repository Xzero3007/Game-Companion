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
new Function('K', src + '\nfor (const n of ["parseItem","pool","matchMods","state","route","changes","rollShare","label","oneIn","shape","percent","chipHas","slotsOf","sidesOf","ORBS","levelsOf","modWays","sourceOf","corruptionsOf","SOURCES","sanctifiedNote","sanctifiedText","likeText","runeNames","shownLines"]) K[n]=eval(n);')(K)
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
assert.deepEqual(st.target, { p: { want: 1, done: 0 }, s: { want: 2, done: 1 }, any: { of: 0, want: 0, done: 0 } })
assert.ok(!st.reached)

// The route: suffixes are full of mods in the way, so they go first
// (annulment with the suffix omen); then the prefixes; a bone for the last.
const prices = { 'Exalted Orb': 1, 'Greater Exalted Orb': 6, 'Orb of Annulment': 14, 'Omen of Dextral Annulment': 5, 'Omen of Sinistral Exaltation': 3, 'Preserved Rib': 4, 'Ancient Rib': 9, 'Omen of Sinistral Necromancy': 2, 'Omen of Dextral Necromancy': 2 }
const rt = K.route(p, it, st, (n) => prices[n])
assert.equal(rt.verdict.level, 'ok')
const now = rt.steps.filter((x) => x.state === 'now')
assert.equal(now.length, 1)
assert.equal(now[0].title, 'Remove what is in the way')
assert.deepEqual(now[0].use.map((u) => u.name), ['Omen of Dextral Annulment', 'Orb of Annulment'])
assert.equal(now[0].chance, 2 / 3) // of the three suffixes, cold resistance is wanted
assert.ok(/Cold Resistance/.test(now[0].why), now[0].why)
assert.deepEqual(rt.steps.map((x) => x.state + ':' + x.title), ['done:The item is Rare', 'now:Remove what is in the way', 'later:Fill the free slots', 'later:Last slot: pick 1 of 3', 'later:Finish'])
assert.equal(rt.needLevel, life.tiers[2].level)

// Only prefixes missing and a prefix slot free: an exalted orb, no omen
// needed (the suffixes are full); the last one by a bone.
const st2 = K.state(p, it, { 'p:IncreasedLife': 3, 'p:PhysicalDamage': 0 })
const rt2 = K.route(p, it, st2, (n) => prices[n])
assert.equal(rt2.verdict.level, 'ok') // fire damage has to go for the second prefix
const st3 = K.state(p, it, { 'p:IncreasedLife': 0 })
const rt3 = K.route(p, it, st3, (n) => prices[n])
assert.equal(rt3.verdict.level, 'good')
const now3 = rt3.steps.find((x) => x.state === 'now')
assert.equal(now3.title, 'Last slot: pick 1 of 3')
assert.deepEqual(now3.use.map((u) => u.name), ['Preserved Rib'])
assert.ok(now3.chance > K.rollShare(p, st3, ['p'], 0) && now3.chance < 1)
assert.ok(rt3.total > 0)
// A top tier wanted: an Ancient bone (mods of level 40+).
const rt4 = K.route(p, it, K.state(p, it, { 'p:IncreasedLife': 1 }), () => null)
assert.deepEqual(rt4.steps.find((x) => x.state === 'now').use.map((u) => u.name), ['Ancient Rib'])
assert.equal(rt4.total, null)

// Target reached once the wanted mods are on the item.
const done = K.state(p, it, { 's:ColdResistance': 3, 'p:FireDamage': 0 })
assert.ok(done.reached)
const rd = K.route(p, it, done, () => null)
assert.ok(rd.done)
assert.equal(rd.steps.find((x) => x.state === 'now').title, 'Finish')
// A worse tier than wanted does not count.
assert.ok(!K.state(p, it, { 's:ColdResistance': 1 }).reached)

// A magic item: the base out of its name, one prefix and one suffix.
const magic = K.parseItem('Item Class: Gloves\nRarity: Magic\nHale Spiked Bracers of the Ice\n--------\nItem Level: 75\n--------\n{ Prefix Modifier "Hale" (Tier: 9) — Life }\n+12(10-19) to maximum Life\n{ Suffix Modifier "of the Ice" (Tier: 8) — Elemental, Cold, Resistance }\n+8(6-10)% to Cold Resistance\n', data.bases)
assert.equal(magic.base, 'Spiked Bracers')
assert.equal(K.slotsOf(magic), 1)
const mp = K.pool(data, magic.base, magic.ilvl)
const ms = K.state(mp, magic, { 's:FireResistance': 0 })
assert.deepEqual(ms.free, { p: 0, s: 0 })
// Both of its mods are in the way of nothing (a Rare holds three): a regal orb next.
const mr = K.route(mp, magic, ms, () => null)
// An essence gives fire resistance on gloves for sure.
assert.equal(mr.steps.find((x) => x.state === 'now').title, 'Make it Rare with a guaranteed mod')
assert.ok(/Essence of/.test(mr.steps.find((x) => x.state === 'now').use[0].name))
// No essence for mana leech: a regal orb.
const mr2 = K.route(mp, magic, K.state(mp, magic, { 's:ManaLeechPermyriad': 0 }), () => null)
assert.deepEqual(mr2.steps.find((x) => x.state === 'now').use.map((u) => u.name), ['Regal Orb'])

// A normal item: transmutation first.
const normal = K.parseItem('Item Class: Gloves\nRarity: Normal\nSpiked Bracers\n--------\nItem Level: 80\n', data.bases)
const np = K.pool(data, normal.base, normal.ilvl)
const nr = K.route(np, normal, K.state(np, normal, { 'p:IncreasedLife': 0 }), () => null)
assert.equal(nr.steps[0].state, 'now')
assert.deepEqual(nr.steps[0].use.map((u) => u.name), ['Orb of Transmutation'])
assert.equal(nr.verdict.level, 'good')
// Nothing chosen yet.
assert.equal(K.route(np, normal, K.state(np, normal, {}), () => null).steps[0].title, 'Choose your target')

// Essences: a staff's pool marks the mods an essence gives, and a Magic
// staff that wants cast speed gets the essence as the way to Rare.
const staffText = 'Item Class: Staves\nRarity: Magic\nGelid Staff of the Owl\n--------\nItem Level: 81\n--------\n{ Suffix Modifier "of the Owl" (Tier: 5) \u2014 Mana }\n14(13-17)% increased Mana Regeneration Rate\n'
const staff = K.parseItem(staffText, data.bases)
assert.equal(staff.base, 'Gelid Staff')
const sp = K.pool(data, staff.base, staff.ilvl)
assert.equal(sp.eclass, 'Staff')
const cast = sp.groups.find((g) => g.ess && g.ess.some((e) => e.name === 'Greater Essence of Alacrity'))
assert.ok(cast && !cast.only, 'cast speed is in the pool and an essence gives it')
assert.ok(sp.groups.some((g) => g.only), 'mods only an essence gives are listed')
const sst = K.state(sp, staff, { [cast.key]: 0 })
const sr = K.route(sp, staff, sst, (n) => (n === 'Greater Essence of Alacrity' ? 2 : null))
const snow = sr.steps.find((x) => x.state === 'now')
assert.equal(snow.title, 'Make it Rare with a guaranteed mod')
assert.ok(/Essence of Alacrity/.test(snow.use[0].name))
assert.equal(snow.chance, 1)
// An essence-only mod can be wanted and never counts as a roll.
const only = sp.groups.find((g) => g.only)
const ost = K.state(sp, staff, { [only.key]: 0 })
assert.equal(ost.rows.find((r) => r.key === only.key).status, 'want')
assert.equal(K.rollShare(sp, ost, ['p', 's'], 0), 0)
// A low item level: the verdict says what the wanted tier needs.
const lowStaff = K.parseItem(staffText.replace('Item Level: 81', 'Item Level: 32'), data.bases)
const lp = K.pool(data, lowStaff.base, lowStaff.ilvl)
const lr = K.route(lp, lowStaff, K.state(lp, lowStaff, { [cast.key]: 1 }), () => null)
assert.equal(lr.verdict.level, 'bad')
assert.ok(/needs item level \d+: this one is 32/.test(lr.verdict.text), lr.verdict.text)

// What changed since the last copy.
const after = K.parseItem(gloves.replace('{ Suffix Modifier "of Plunder" (Tier: 2) }\n17(15-18)% increased Rarity of Items found\n', '{ Suffix Modifier "of Celebration" (Tier: 3) \u2014 Attack, Speed }\n9(8-10)% increased Attack Speed\n'), data.bases)
const ch = K.changes(p, it, after, { 's:IncreasedAttackSpeed': 0 })
assert.deepEqual(ch.lines.map((l) => l.kind + ':' + l.wanted), ['add:true', 'gone:false'])
assert.ok(/^Attack Speed T\d$/.test(ch.lines[0].text), ch.lines[0].text)
assert.equal(K.changes(p, it, it, {}), null)
assert.equal(K.changes(p, it, magic, {}), null)

// Short names.
assert.equal(K.label(['(45-52)% increased Cast Speed']), 'Cast Speed')
assert.equal(K.label(['+(140-159) to maximum Life']), 'Maximum Life')
assert.equal(K.label(['Adds (12-19) to (22-32) Physical Damage to Attacks']), 'Physical Damage to Attacks')
assert.equal(K.label(['Gain (40-45)% of Damage as Extra Cold Damage']), 'Extra Cold Damage')
assert.equal(K.oneIn(0.25), 'about 1 in 4')
assert.equal(K.oneIn(1), 'almost sure')

// Without the advanced copy, corrupted, not an item.
const plain = K.parseItem(gloves.replace(/\{[^}]*\}\n/g, ''), data.bases)
assert.ok(!plain.advanced)
assert.ok(/Ctrl\+Alt\+C/.test(K.route(p, plain, K.state(p, plain, {}), null).steps[0].title))
const bad = K.parseItem(gloves.replace('Item Level: 82\n', 'Item Level: 82\n--------\nCorrupted\n'), data.bases)
assert.ok(bad.corrupted)
assert.equal(K.route(p, bad, K.state(p, bad, {}), null).verdict.level, 'bad')
assert.equal(K.parseItem('hello', data.bases).error, 'not_an_item')
assert.equal(K.pool(data, 'No Such Base', 80), null)

// What fits the build (the planner, later) rides on the rows.
const fit = K.state(p, it, {}, { 'p:IncreasedLife': { score: 0.9, why: 'Life for the build' } })
assert.equal(fit.rows.find((r) => r.key === 'p:IncreasedLife').fit.score, 0.9)
assert.equal(fit.rows.find((r) => r.key === 'p:IncreasedMana').fit, null)

// The Abyssal Lords' mods (only desecration gives them): rows of their own.
const amuletText = 'Item Class: Amulets\nRarity: Rare\nDoom Charm\nGold Amulet\n--------\nItem Level: 80\n--------\n{ Prefix Modifier "Hale" (Tier: 9) — Life }\n+12(10-19) to maximum Life\n'
const amulet = K.parseItem(amuletText, data.bases)
const ap = K.pool(data, amulet.base, amulet.ilvl)
const lords = ap.groups.filter((g) => g.lord)
assert.ok(lords.length > 10, 'an amulet has lord mods')
assert.ok(lords.every((g) => g.only && /@(Ulaman|Amanamu|Kurgal)$/.test(g.key) && g.reach > 0))
// They are listed after the pool's own mods on each side.
const sideKeys = ap.groups.filter((g) => g.t === 's')
assert.ok(sideKeys.findIndex((g) => g.lord) > sideKeys.findIndex((g) => !g.only))
assert.ok(sideKeys.slice(sideKeys.findIndex((g) => g.lord)).every((g) => g.lord), 'the lords\' mods come last')
const ula = lords.find((g) => g.lord === 'Ulaman' && g.t === 'p')
const ast = K.state(ap, amulet, { [ula.key]: 0 })
assert.equal(ast.rows.find((r) => r.key === ula.key).lord, 'Ulaman')
assert.equal(K.rollShare(ap, ast, ['p', 's'], 0), 0) // no orb rolls it
const ar = K.route(ap, amulet, ast, () => 1)
const anow = ar.steps.find((x) => x.state === 'now')
assert.ok(/^Last slot: desecrate for /.test(anow.title), anow.title)
assert.deepEqual(anow.use.map((u) => u.name), ['Omen of Sinistral Necromancy', 'Omen of the Sovereign', 'Preserved Collarbone'])
const ulaPrefixes = lords.filter((g) => g.lord === 'Ulaman' && g.t === 'p').length
assert.equal(anow.chance, 1 / ulaPrefixes)
assert.ok(ar.total > 0)
assert.ok(!ar.steps.some((x) => /^Fill|^Add a/.test(x.title)), 'no exalted orb for a lord mod')
// Below item level 65 no lord mod comes.
const lowAmulet = K.parseItem(amuletText.replace('Item Level: 80', 'Item Level: 60'), data.bases)
const lap = K.pool(data, lowAmulet.base, lowAmulet.ilvl)
assert.equal(K.state(lap, lowAmulet, {}).rows.find((r) => r.key === ula.key).status, 'out')
const lar = K.route(lap, lowAmulet, K.state(lap, lowAmulet, { [ula.key]: 0 }), () => null)
assert.equal(lar.verdict.level, 'bad')
assert.ok(/needs item level 65: this one is 60/.test(lar.verdict.text), lar.verdict.text)
// Two lord mods wanted: an item holds one desecrated mod.
const kur = lords.find((g) => g.lord === 'Kurgal')
const two = K.route(ap, amulet, K.state(ap, amulet, { [ula.key]: 0, [kur.key]: 0 }), () => null)
assert.equal(two.verdict.level, 'bad')
assert.ok(/one desecrated mod/.test(two.verdict.text) && !/Better start/.test(two.verdict.text), two.verdict.text)
// A lord mod on the item is read as that row; another one wanted: the old one goes first.
const kurLine = kur.tiers[0].lines.map((l) => l.replace(/\((-?[\d.]+)-(-?[\d.]+)\)/g, '$1($1-$2)')).join('\n')
const desText = amuletText + '{ Desecrated ' + (kur.t === 'p' ? 'Prefix' : 'Suffix') + ' Modifier "' + kur.tiers[0].affix + '" (Tier: 1) }\n' + kurLine + ' (desecrated)\n'
const des = K.parseItem(desText, data.bases)
assert.ok(des.mods[1].desecrated)
assert.equal(K.matchMods(ap, des)[1].key, kur.key)
assert.equal(K.state(ap, des, { [kur.key]: 0 }).reached, true)
const swap = K.route(ap, des, K.state(ap, des, { [ula.key]: 0 }), () => 1)
assert.equal(swap.steps.find((x) => x.state === 'now').title, 'Remove the old desecrated mod')
assert.deepEqual(swap.steps.find((x) => x.state === 'now').use.map((u) => u.name), ['Omen of Light', 'Orb of Annulment'])
assert.ok(swap.steps.some((x) => /^Last slot: desecrate for /.test(x.title)))
// The same line without "desecrated" is not a lord's mod.
const notDes = K.parseItem(amuletText + '{ ' + (kur.t === 'p' ? 'Prefix' : 'Suffix') + ' Modifier "X" (Tier: 1) }\n' + kurLine + '\n', data.bases)
assert.notEqual(K.matchMods(ap, notDes)[1].key, kur.key)
// On armour the lords' omens do not work: the bone alone (and the side's omen).
const glord = p.groups.find((g) => g.lord)
const gr = K.route(p, it, K.state(p, it, { [glord.key]: 0 }), () => 1)
const gstep = gr.steps.find((x) => /^Last slot: desecrate for /.test(x.title))
assert.ok(gstep && gstep.use.every((u) => !/Sovereign|Liege|Blackblooded/.test(u.name)) && gstep.use.some((u) => u.name === 'Preserved Rib'), JSON.stringify(gstep && gstep.use))
assert.ok(gstep.chance > 0 && gstep.chance < 0.5)

// The game in another language: said so (the mod data is English).
assert.equal(K.parseItem('Gegenstandsklasse: Handschuhe\nSeltenheit: Selten\nGrim Grip\nStachelarmschienen\n--------\nGegenstandsstufe: 82\n', data.bases).error, 'other_language')

// Chips and percentages.
assert.ok(K.chipHas('life', ['life', 'resource']))
assert.ok(!K.chipHas('resist', ['life']))
assert.equal(K.percent(0.004), '< 1 %')
assert.equal(K.percent(0.25), '25 %')


// "At least N of these" (MN, 2026-12-20): a choice group beside the musts.
{
    const wants = { 'p:IncreasedLife': 0, 's:IncreasedAttackSpeed': 0, 's:ColdResistance': 0, 's:FireResistance': 0 }
    const any = { keys: { 's:IncreasedAttackSpeed': true, 's:ColdResistance': true, 's:FireResistance': true }, min: 2 }
    const sa = K.state(p, it, wants, null, any)
    assert.deepEqual(sa.target.any, { of: 3, want: 2, done: 1 })
    assert.equal(sa.target.s.want, 0)
    assert.equal(sa.target.p.want, 1)
    assert.equal(sa.rows.find((r) => r.key === 's:FireResistance').any, true)
    assert.equal(sa.reached, false)
    // Cold resistance is on the item: one more of the two others is owed.
    const sides = K.sidesOf(sa, 3)
    assert.equal(sides.s.missing.length, 1)
    assert.equal(sides.s.missing[0].alts.length, 1)
    assert.equal(sides.short, 0)
    const ra = K.route(p, it, sa, (n) => prices[n])
    assert.ok(ra.steps.some((x) => /one of /.test(x.why + x.brief)), 'the route names the choice')
    // One is enough: only the must is missing.
    const s1 = K.state(p, it, wants, null, { keys: any.keys, min: 1 })
    assert.equal(s1.target.any.done >= s1.target.any.want, true)
    assert.equal(K.sidesOf(s1, 3).s.missing.length, 0)
    // More asked than fits beside three must-have suffixes.
    const full = K.state(p, it, { 's:ColdResistance': 0, 's:ChaosResistance': 0, 's:ItemFoundRarityIncrease': 0, 's:IncreasedAttackSpeed': 0, 's:FireResistance': 0 }, null, { keys: { 's:IncreasedAttackSpeed': true, 's:FireResistance': true }, min: 1 })
    const rf = K.route(p, it, full, () => null)
    assert.equal(rf.verdict.level, 'bad')
    assert.ok(/choice asks for/.test(rf.verdict.text))
}

// One more suffix by Serle's Triumph (MN's staff): four wanted suffixes are no dead end.
{
    const four = K.state(p, it, { 's:ColdResistance': 0, 's:ChaosResistance': 0, 's:IncreasedAttackSpeed': 0, 's:FireResistance': 0 })
    const r4 = K.route(p, it, four, () => null)
    assert.notEqual(r4.verdict.level, 'bad', r4.verdict.text)
    assert.ok(r4.steps.some((x) => /Serle's Triumph/.test(x.title)))
    const five = K.state(p, it, { 's:ColdResistance': 0, 's:ChaosResistance': 0, 's:IncreasedAttackSpeed': 0, 's:FireResistance': 0, 's:LightningResistance': 0 })
    assert.equal(K.route(p, it, five, () => null).verdict.level, 'bad')
    const withRune = K.parseItem(gloves.replace('(rune)\n', '(rune)\n+1 Suffix Modifier allowed (rune)\n'), data.bases)
    assert.equal(withRune.plus, 's')
    assert.ok(K.route(p, withRune, K.state(p, withRune, { 's:ColdResistance': 0, 's:ChaosResistance': 0, 's:IncreasedAttackSpeed': 0, 's:FireResistance': 0 }), () => null).steps.some((x) => x.state === 'done' && /One more suffix/.test(x.title)))
}

// The league's Bloodmarks: by the Bloodvial and the bench, in place of a suffix.
{
    const bp = K.pool(data, it.base, it.ilvl, { blood: true })
    const blood = bp.groups.filter((g) => g.blood)
    assert.ok(blood.length > 0, 'gloves have mods of Blood')
    assert.equal(blood[0].blood, 'Ezomyte')
    const w = {}; w[blood[0].key] = 0
    const sb = K.state(bp, it, w)
    const rb = K.route(bp, it, sb, () => null)
    const step = rb.steps.find((x) => /^Bloodmark/.test(x.title))
    assert.ok(step, 'a Bloodmark step')
    assert.equal(step.use[0].name, 'Bloodvial of Eldra')
    assert.ok(step.chance > 0 && step.chance <= 1)
    // It takes the place of a suffix in the way: nothing has to be removed first.
    assert.ok(!rb.steps.some((x) => x.title === 'Remove what is in the way'))
}

// Another way than the route's (MN, 2026-12-20: no dead end when a step is
// too dear): leave a step out, or take another way where there are several.
{
    const w = { 'p:IncreasedLife': 3, 'p:PhysicalDamage': 0, 's:ColdResistance': 0 }
    const s0 = K.state(p, it, w)
    const r0 = K.route(p, it, s0, (n) => prices[n])
    const rem = r0.steps.find((x) => x.id === 'remove-p')
    assert.equal(rem.state, 'now')
    assert.deepEqual(rem.ways.map((x) => x.id).slice(0, 2), ['annul', 'chaos'])
    assert.equal(rem.way, 'annul')
    // The Chaos Orb instead of the Annulment.
    const rc = K.route(p, it, s0, (n) => prices[n], { way: { 'remove-p': 'chaos' } })
    const chaos = rc.steps.find((x) => x.id === 'remove-p')
    assert.equal(chaos.way, 'chaos')
    assert.deepEqual(chaos.use.map((u) => u.name), ['Omen of Sinistral Erasure', 'Chaos Orb'])
    // Left out: the mods in the way stay, the route goes on with what fits.
    const rs = K.route(p, it, s0, (n) => prices[n], { skip: { 'remove-p': true } })
    const skipped = rs.steps.find((x) => x.id === 'remove-p')
    assert.equal(skipped.state, 'skipped')
    assert.ok(/will not fit/.test(skipped.why), skipped.why)
    const lead = rs.steps.filter((x) => x.state === 'now')
    assert.equal(lead.length, 1)
    assert.notEqual(lead[0].id, 'remove-p')
    // Any open step can be left out; the next one leads.
    const st5 = K.state(p, it, { 'p:IncreasedLife': 0 })
    const a = K.route(p, it, st5, () => null)
    const first = a.steps.find((x) => x.state === 'now')
    const skipIt = {}; skipIt[first.id] = true
    const b = K.route(p, it, st5, () => null, { skip: skipIt })
    assert.equal(b.steps.find((x) => x.id === first.id).state, 'skipped')
    assert.equal(b.steps.filter((x) => x.state === 'now').length, 1)
    assert.ok(a.steps.every((x) => x.id || x.state === 'done'), 'every open step has a name')
}

// Ways to pick and a card per step (MN, 2026-12-27): the Solar Amulet with
// T1 Spirit that wants +3 Spell Skills; the Rarity came from an essence.
{
    const amu = K.parseItem('Item Class: Amulets\nRarity: Rare\nHate Charm\nSolar Amulet\n--------\nItem Level: 80\n--------\n{ Implicit Modifier }\n+14(10-15) to Spirit (implicit)\n--------\n{ Prefix Modifier "Djinn\'s" (Tier: 1) — Spirit }\n+47(47-50) to Spirit\n{ Suffix Modifier "of the Lost" (Tier: 2) — Chaos, Resistance }\n+20(20-23)% to Chaos Resistance\n{ Suffix Modifier "of Excitement" (Tier: 2) — Mana }\n52(50-59)% increased Mana Regeneration Rate\n{ Suffix Modifier "of Plunder" (Tier: 1) }\n17(15-18)% increased Rarity of Items found (crafted)\n', data.bases)
    assert.ok(amu.mods[3].crafted && !amu.mods[1].crafted)
    const ap = K.pool(data, amu.base, amu.ilvl, { blood: true })
    const as = K.state(ap, amu, { 'p:BaseSpirit': 1, 's:GlobalIncreaseSpellSkillGemLevel': 1 })
    const pr = { 'Greater Exalted Orb': 6, 'Omen of Greater Exaltation': 40, 'Omen of Dextral Necromancy': 8, 'Ancient Collarbone': 60, 'Perfect Essence of the Infinite': 3, 'Eternal Gold': 30, 'Fracturing Orb': 80, 'Chaos Orb': 2, 'Omen of Dextral Erasure': 20, 'Omen of Dextral Annulment': 20, 'Orb of Annulment': 14, 'Essence of the Breach': 50, 'Omen of Dextral Crystallisation': 40 }
    const ar = K.route(ap, amu, as, (n) => pr[n] || null)
    const ids = ar.ways.map((w) => w.id)
    assert.deepEqual(ids, ['orbs', 'lock', 'fracture'])
    // A desecrated mod is not fracturable: with it, 3 are left and the
    // Fracturing Orb way drops out (coordinator, 2026-12-27).
    const amuD = K.parseItem('Item Class: Amulets\nRarity: Rare\nHate Charm\nSolar Amulet\n--------\nItem Level: 80\n--------\n{ Implicit Modifier }\n+14(10-15) to Spirit (implicit)\n--------\n{ Prefix Modifier "Djinn\'s" (Tier: 1) — Spirit }\n+47(47-50) to Spirit\n{ Suffix Modifier "of the Lost" (Tier: 2) — Chaos, Resistance }\n+20(20-23)% to Chaos Resistance\n{ Suffix Modifier "of Excitement" (Tier: 2) — Mana }\n52(50-59)% increased Mana Regeneration Rate (desecrated)\n{ Suffix Modifier "of Plunder" (Tier: 1) }\n17(15-18)% increased Rarity of Items found (crafted)\n', data.bases)
    assert.ok(amuD.mods[2].desecrated)
    const arD = K.route(ap, amuD, K.state(ap, amuD, { 'p:BaseSpirit': 1, 's:GlobalIncreaseSpellSkillGemLevel': 1 }), (n) => pr[n] || null)
    assert.ok(arD.ways.every((w) => w.id !== 'fracture'))
    assert.ok(!ar.picked)
    const lock = ar.ways.find((w) => w.id === 'lock')
    assert.deepEqual(lock.steps.map((x) => x.id), ['lock-fill', 'lock-mark', 'lock-roll', 'lock-reset', 'finish'])
    // Only prefixes have room: no Sinistral omen (MN, 2026-12-27).
    assert.deepEqual(lock.steps[0].use.map((u) => u.name), ['Omen of Greater Exaltation', 'Greater Exalted Orb'])
    // A fixed +2 would block +3: Eternal Gold (mods of level 50 or more).
    assert.equal(lock.steps[1].use[0].name, 'Eternal Gold')
    assert.equal(lock.steps[2].loop, 'a'); assert.equal(lock.steps[3].loop, 'a')
    assert.equal(lock.steps[3].use[0].name, 'Perfect Essence of the Infinite')
    // The cards: the crafted Rarity stays free, the roll's card wants +3.
    assert.deepEqual(lock.steps[1].slots.s.map((x) => x.kind), ['fixed', 'fixed', 'stay'])
    assert.ok(lock.steps[2].slots.s.some((x) => x.kind === 'want' && /Spell Skills/.test(x.text)))
    assert.equal(ar.start.p[0].kind, 'hit')
    assert.equal(lock.risk.level, 'ok')
    // Aiming one higher: the Breach ends each way and risks Spirit there;
    // the way that puts it first keeps Spirit.
    const ab = K.route(ap, amu, as, (n) => pr[n] || null, { finish: 'breach', route: 'lock' })
    assert.ok(ab.picked)
    assert.equal(ab.way, 'lock')
    assert.deepEqual(ab.ways.map((w) => w.id), ['orbs', 'lock', 'breach-first', 'fracture'])
    assert.ok(/Spirit: lost 1 time in 3 by the Breach/.test(ab.ways[1].risk.text), ab.ways[1].risk.text)
    const bf = ab.ways[2]
    assert.equal(bf.risk.level, 'ok')
    assert.deepEqual(bf.steps.map((x) => x.id), ['bf-mark', 'bf-breach', 'bf-roll', 'bf-reset', 'bf-last', 'finish'])
    // The crafted Rarity is marked away: the Breach is the one crafted mod.
    assert.ok(!bf.steps[0].slots.s.some((x) => x.crafted))
    assert.deepEqual(bf.steps[3].use.map((u) => u.name), ['Omen of Dextral Erasure', 'Chaos Orb'])
    // A step of another way can be left out too.
    const sk = K.route(ap, amu, as, (n) => pr[n] || null, { route: 'lock', skip: { 'lock-fill': true } })
    assert.equal(sk.steps[0].state, 'skipped')
    assert.equal(sk.steps.filter((x) => x.state === 'now').length, 1)
}

// CHANGE A MOD (MN, 2026-12-27): a friend's sword whose desecrated cold
// prefix must go. Whittling goes by the mod's level, not its tier; a tie
// of levels is no sure hit (the sword after its first try: Accuracy T5 and
// +3 Melee T3 are both level 36).
{
    const swText = fs.readFileSync(path.join(root, 'tools', 'poe2-items', 'sword-desecrated-cold.txt'), 'utf8')
    const sw = K.parseItem(swText, data.bases)
    const sp = K.pool(data, sw.base, sw.ilvl, { blood: true })
    assert.deepEqual(K.levelsOf(sp, sw).map((x) => x.level), [16, 38, 72, 52, 59, 36])
    const pr = { 'Chaos Orb': 1, 'Omen of Whittling': 300, 'Omen of Light': 2000, 'Orb of Annulment': 20 }
    const mw = K.modWays(sp, sw, 0, {}, (n) => pr[n] || null)
    assert.equal(mw.remove[0].id, 'light'); assert.ok(mw.remove[0].sure)
    const wh = mw.swap.find((x) => x.id === 'whittle')
    assert.ok(wh.sure)
    assert.equal(mw.swap.find((x) => x.id === 'chaos-side').chance, 1 / 3)
    assert.ok(mw.off.some((x) => /Desecrate again/.test(x.label)))
    // Another mod: Whittling does not take it; keeping Extra Physical puts
    // the side's ways that may hit it last.
    const crit = K.modWays(sp, sw, 4, {}, (n) => pr[n] || null)
    assert.ok(crit.off.some((x) => /Whittling/.test(x.label) && /level 16/.test(x.off)))
    const phys = K.modWays(sp, sw, 1, { 2: true }, (n) => pr[n] || null)
    assert.equal(phys.swap.find((x) => x.id === 'chaos-side').risk.length, 1)
    assert.ok(phys.swap[phys.swap.length - 1].risk.length > 0)
    // After the try: cold gone, Accuracy T5 (level 36) came; it ties +3 Melee.
    const after = swText.replace(/\{ Prefix Modifier "Frosted"[^\n]*\n[^\n]*\n/, '{ Prefix Modifier "of the Ranger" (Tier: 5) — Attack }\n+147(124-167) to Accuracy Rating\n')
    const sw2 = K.parseItem(after, data.bases)
    const lv2 = K.levelsOf(sp, sw2)
    const acc = sw2.mods.findIndex((m) => /Accuracy Rating$/.test(m.lines[0]) && m.lines.length === 1)
    assert.equal(lv2[acc].level, 36)
    const mw2 = K.modWays(sp, sw2, acc, {}, (n) => pr[n] || null)
    const wh2 = mw2.swap.find((x) => x.id === 'whittle')
    assert.equal(wh2.chance, 1 / 2); assert.ok(!wh2.sure)
    assert.ok(/level, not its tier/.test(wh2.text))
    // Planned: the change is the route's first step, and it can be skipped.
    const st2 = K.state(sp, sw2, {})
    const plan = { lines: sw2.mods[acc].lines.join('\n'), way: 'chaos-side', keep: {} }
    const rt = K.route(sp, sw2, st2, (n) => pr[n] || null, { change: plan })
    assert.equal(rt.steps[0].id, 'change'); assert.equal(rt.steps[0].state, 'now')
    assert.ok(rt.steps[0].slots.p.some((x) => x.kind === 'maybe'))
    const rs = K.route(sp, sw2, st2, (n) => pr[n] || null, { change: plan, skip: { change: true } })
    assert.equal(rs.steps[0].state, 'skipped')
}

// The MOD POOL's "COMES BY" row and frames (MN, 2026-12-27, proposal C).
{
    const cap = K.pool(data, 'Plumed Cap', 81, { blood: true })
    const cst = K.state(cap, { mods: [], rarity: 'Rare', base: 'Plumed Cap' }, {})
    const by = {}
    for (const r of cst.rows) by[K.sourceOf(r)] = (by[K.sourceOf(r)] || 0) + 1
    assert.ok(by.roll > 10 && by.ess > 0 && by.des > 0 && by.blood > 0, JSON.stringify(by))
    assert.deepEqual(K.SOURCES.map((x) => x.key), ['roll', 'ess', 'des', 'blood', 'alloy'])
    const lordRow = cst.rows.find((r) => r.lord)
    assert.equal(K.sourceOf(lordRow), 'des')
    const corr = K.corruptionsOf(data, 'Plumed Cap')
    assert.ok(corr.length > 0 && corr.every((c) => c.lines.length > 0))
}

// Alloys, crafted mods and Astrid's Creativity (MN, 2026-12-27: "die app
// kennt noch immer die alloys nicht und auch astrids creativity nicht").
// MN's Wrath Mast (Gelid Staff): magic +4 → Greater Essence of Sorcery →
// Astrid's Creativity → Transcendent Alloy → exalts → Jawbone.
{
    assert.equal(data.alloys.length, 13)
    assert.equal(data.alloys.find((a) => a.n === 'Transcendent Alloy').m.Staff, 'AlloyCastSpeedDamageAsExtraColdHybrid1')
    assert.ok(data.alloys.every((a) => Object.values(a.m).every((id) => data.alloyMods[id])), 'every alloy mod is in the data')
    assert.ok(data.sockets.some((x) => x.n === "Astrid's Creativity"))
    const W = [['p:GlobalIncreaseSpellSkillGemLevelWeapon', 1], ['p:StaffMoreSpellDamage', 0], ['p:DamageGainedAsLightning', 0],
        ['s:CastSpeedDamageAsExtraColdHybrid@alloy', 0], ['s:ManaRegeneration', 0], ['s:ManaGainedFromEnemyDeath', 0]]
    const wants = {}
    for (const [k, v] of W) wants[k] = v
    // The finished staff as MN's picture shows it (2026-12-30): two crafted
    // mods (the rune allows them), three runes, Sanctified, numbers outside
    // their tiers.
    const doneText = fs.readFileSync(path.join(__dirname, 'poe2-items', 'staff-wrath-mast.txt'), 'utf8')
    const sanct = K.parseItem(doneText, data.bases)
    assert.equal(sanct.craftedMax, 2)
    assert.ok(sanct.sanctified)
    assert.deepEqual(sanct.runes, ['Can have 1 additional Crafted Modifier', 'Gain 18% of Damage as Extra Cold Damage', '+1 to Level of all Spell Skills'])
    const done = K.parseItem(doneText.replace(/\nSanctified\n?$/, '\n'), data.bases)
    assert.ok(!done.sanctified)
    const sp = K.pool(data, done.base, done.ilvl)
    const ag = sp.groups.find((g) => g.key === 's:CastSpeedDamageAsExtraColdHybrid@alloy')
    assert.ok(ag && ag.only && ag.alloy[0].name === 'Transcendent Alloy')
    assert.equal(K.sourceOf({ alloy: ag.alloy }), 'alloy')
    assert.deepEqual(K.matchMods(sp, done).map((g) => g.key + ' T' + g.tier), ['p:GlobalIncreaseSpellSkillGemLevelWeapon T1', 'p:DamageGainedAsLightning T2', 'p:StaffMoreSpellDamage T3', 's:ManaRegeneration T1', 's:ManaGainedFromEnemyDeath T1', 's:CastSpeedDamageAsExtraColdHybrid@alloy T1'])
    const dst = K.state(sp, done, wants)
    assert.ok(dst.reached)
    // Sanctified: the route says it is finished, nothing changes its mods,
    // and the numbers outside their tiers are explained.
    const sst = K.state(sp, sanct, wants)
    assert.ok(sst.reached)
    const sr = K.route(sp, sanct, sst, () => 1)
    assert.equal(sr.verdict.level, 'good')
    assert.deepEqual(sr.steps.map((x) => x.id), ['sanctified'])
    assert.ok(/66, its tier gives 49–54: it was about 54 before/.test(sr.steps[0].why), sr.steps[0].why)
    assert.ok(/33, its tier gives 36–45: it was about 36–42 before/.test(sr.steps[0].why))
    assert.ok(/Gain 18% of Damage as Extra Cold Damage/.test(sr.steps[0].why))
    const sw = K.modWays(sp, sanct, 1, {}, () => 1)
    assert.ok(!sw.remove.length && !sw.swap.length && !sw.better.length && /Sanctified/.test(sw.off[0].off))
    // Something wanted that is not on it: Sanctified, so it cannot come.
    const sbad = K.route(sp, sanct, K.state(sp, sanct, Object.assign({}, wants, { 's:FreezeDamageIncrease': 0 })), () => 1)
    assert.equal(sbad.verdict.level, 'bad')
    // A copy that marks no mod crafted: the alloy's mod is crafted anyway.
    const plain = K.parseItem(doneText.replace(/Crafted (Prefix|Suffix)/g, '$1'), data.bases)
    K.matchMods(sp, plain)
    assert.ok(plain.mods[5].crafted && !plain.mods[3].crafted)
    // Tap Mana Regeneration: both crafted slots are taken, so no alloy works.
    const fz = K.modWays(sp, done, 3, {}, () => 1)
    assert.ok(done.mods[2].crafted && done.mods[5].crafted)
    const fzA = fz.swap.filter((x) => /^alloy:/.test(x.id))
    assert.ok(fzA.length > 0 && fzA.every((x) => x.chance === null && /two crafted mods/.test(x.warn)))
    // Tap the alloy's own mod: one crafted slot is free again; the suffixes
    // are full, so another alloy needs no omen and takes 1 of the 3.
    const al = K.modWays(sp, done, 5, {}, () => 1)
    const mys = al.swap.find((x) => x.id === 'alloy:Mystic Alloy')
    assert.ok(mys && Math.abs(mys.chance - 1 / 3) < 1e-9 && mys.use.length === 1)
    // From the magic staff: the route MN took.
    const magic = K.parseItem('Item Class: Staves\nRarity: Magic\nSorceror\'s Gelid Staff of the Prodigy\n--------\nItem Level: 82\n--------\nGrants Skill: Level 18 Freezing Shards\n--------\n{ Prefix Modifier "Sorceror\'s" (Tier: 1) — Caster, Gem }\n+4 to Level of all Spell Skills\n{ Suffix Modifier "of the Prodigy" (Tier: 3) — Attribute }\n+25(25-27) to Intelligence\n', data.bases)
    assert.equal(magic.craftedMax, 1)
    const mp = K.pool(data, magic.base, magic.ilvl)
    const mst = K.state(mp, magic, wants)
    const r1 = K.route(mp, magic, mst, () => 1)
    const ids = r1.steps.map((x) => x.id)
    assert.deepEqual(ids.filter((x) => x), ['rare', 'astrid', 'alloy', 'fill', 'bone', 'finish'])
    const rare = r1.steps.find((x) => x.id === 'rare')
    assert.ok(/Essence of Sorcery/.test(rare.use[0].name))
    const astrid = r1.steps.find((x) => x.id === 'astrid')
    assert.ok(astrid.use.some((u) => u.name === "Astrid's Creativity"))
    const alloy = r1.steps.find((x) => x.id === 'alloy')
    assert.equal(alloy.chance, 1, 'the one suffix it can take is Intelligence')
    assert.deepEqual(alloy.use.map((u) => u.name), ['Omen of Dextral Crystallisation', 'Transcendent Alloy'])
    assert.ok(alloy.slots.s.some((e) => e.crafted && e.kind === 'hit'))
    // Last, on the full suffixes, as MN did it: no omen, 1 in 3.
    const r2 = K.route(mp, magic, mst, () => 1, { way: { alloy: 'last' } })
    const ids2 = r2.steps.map((x) => x.id).filter((x) => x)
    assert.ok(ids2.indexOf('alloy') > ids2.indexOf('fill'))
    const late = r2.steps.find((x) => x.id === 'alloy')
    assert.ok(Math.abs(late.chance - 1 / 3) < 1e-9 && late.use.length === 1 && /prefixes are safe/.test(late.why))
    // Omen of Abyssal Echoes: two looks at the Well of Souls.
    const b1 = r1.steps.find((x) => x.id === 'bone')
    const r3 = K.route(mp, magic, mst, () => 1, { way: { bone: 'echo' } })
    const b3 = r3.steps.find((x) => x.id === 'bone')
    assert.ok(b3.chance > b1.chance && b3.use.some((u) => u.name === 'Omen of Abyssal Echoes'))
    assert.ok(Math.abs(b3.chance - (1 - Math.pow(1 - b1.chance, 2))) < 1e-9)
    // Two alloys fill both crafted slots: the essence is left out then.
    const w2 = Object.assign({}, wants, { 's:MaximumElementalInfusion@alloy': 0 })
    delete w2['s:ManaGainedFromEnemyDeath']
    const r5 = K.route(mp, magic, K.state(mp, magic, w2), () => 1)
    assert.ok(!r5.steps.some((x) => x.use.some((u) => /Essence of Sorcery/.test(u.name))))
    assert.equal(r5.steps.filter((x) => /^alloy/.test(x.id)).length, 2)
    // Three crafted mods do not fit, not even with the rune.
    const w3 = Object.assign({}, w2, { 's:ElementalExposureEffect@alloy': 0 })
    delete w3['s:ManaRegeneration']
    const r4 = K.route(mp, magic, K.state(mp, magic, w3), () => 1)
    assert.equal(r4.verdict.level, 'bad')
    assert.ok(/3 crafted mods/.test(r4.verdict.text))
}

// What the game writes on an item and the helper has to read (the kit of
// Exiled Exchange 2 has the game's words). 2026-12-30: MN's Sanctified
// staff and the amulet's line "— Unscalable Value" were misread.
{
    const head = 'Item Class: Staves\nRarity: Rare\nWrath Mast\nGelid Staff\n--------\nItem Level: 82\n--------\n{ Prefix Modifier "Thaumaturgist\'s" (Tier: 1) — Caster, Gem }\n+5 to Level of all Spell Skills\n'
    const parse = (tail) => K.parseItem(head + tail, data.bases)
    assert.equal(parse('--------\nCorrupted\n').corrupted, true)
    assert.equal(parse('--------\nTwice Corrupted\n').corrupted, true)
    assert.equal(parse('--------\nMirrored\n').locked, 'Mirrored')
    assert.equal(parse('--------\nUnmodifiable\n').locked, 'Unmodifiable')
    assert.equal(parse('--------\nSanctified\n').sanctified, true)
    assert.ok(!parse('').sanctified && !parse('').locked && !parse('').corrupted)
    const hidden = parse('{ Desecrated Suffix Modifier }\nDesecrated Suffix\n')
    assert.equal(hidden.unrevealed, true)
    const sp = K.pool(data, hidden.base, hidden.ilvl, { blood: true })
    const hr = K.route(sp, hidden, K.state(sp, hidden, { 's:ManaRegeneration': 0 }), () => 1)
    assert.equal(hr.steps[0].id, 'reveal')
    for (const state of ['Mirrored', 'Unmodifiable', 'Twice Corrupted']) {
        const it = parse('--------\n' + state + '\n')
        assert.equal(K.route(sp, it, K.state(sp, it, { 's:ManaRegeneration': 0 }), () => 1).verdict.level, 'bad', state)
    }

    // MN's amulet (2026-12-30): every line is matched, the Breach's
    // quality mod too, and it is the item's crafted mod.
    const am = K.parseItem(fs.readFileSync(path.join(root, 'tools', 'poe2-items', 'amulet-wrath-rosary.txt'), 'utf8'), data.bases)
    const ap = K.pool(data, am.base, am.ilvl, { blood: true })
    const got = K.matchMods(ap, am)
    assert.equal(got.length, 6)
    for (const g of got) assert.ok(g.key, 'an amulet line is not matched')
    assert.deepEqual(got.map((g) => g.key + ' T' + g.tier).sort(), ['p:BaseSpirit T2', 'p:LocalMaximumQuality T1', 'p:GlobalEnergyShieldPercent T2', 's:GlobalIncreaseSpellSkillGemLevel T1', 's:IncreasedCastSpeed T1', 's:Intelligence T3'].sort())

    // Its values as the game shows them (QA, 2026-12-31): the copy gives
    // the rolls, the 35% caster quality raises the caster mods: +4 and 32%.
    assert.deepEqual(am.quality, { kind: 'Caster', pct: 35 })
    const shown = {}
    for (const r of K.state(ap, am, {}).rows) if (r.status === 'has') shown[r.key] = [r.hasShown.join(', '), r.hasNote]
    assert.deepEqual(shown['s:GlobalIncreaseSpellSkillGemLevel'], ['+4 to Level of all Spell Skills', 'rolled 3, worked out with the 35% caster quality'])
    assert.deepEqual(shown['s:IncreasedCastSpeed'], ['32% increased Cast Speed', 'rolled 24, worked out with the 35% caster quality'])
    // Not a caster mod, and the line the game marks "Unscalable Value": as copied.
    assert.deepEqual(shown['p:BaseSpirit'], ['+44(43-46) to Spirit', ''])
    assert.deepEqual(shown['p:LocalMaximumQuality'], ['+20% to Maximum Quality', ''])
    // The amulet again from an empty base: the Breach's mod comes by its
    // essence (it removes a random mod first, like an alloy), never by an orb.
    {
        const aw = {}
        for (const g of got) aw[g.key] = g.tier
        const blank = K.parseItem('Item Class: Amulets\nRarity: Normal\nGold Amulet\n--------\nItem Level: 80\n', data.bases)
        const ar = K.route(ap, blank, K.state(ap, blank, aw), () => 1)
        const breach = ar.steps.filter((x) => /Maximum Quality/.test(x.title))
        assert.equal(breach.length, 1)
        assert.equal(breach[0].use[breach[0].use.length - 1].name, 'Essence of the Breach')
        for (const x of ar.steps) if (x.id === 'fill' || x.id === 'bone') assert.ok(!/Maximum Quality/.test(x.why), x.id)
        const last = ar.steps[ar.steps.length - 1].slots
        assert.equal(last.p.filter((x) => x.kind === 'hit').length + last.s.filter((x) => x.kind === 'hit').length, 6)
    }

    // The staff from an empty base, step by step as MN made it: every
    // card within the slots, two crafted mods only after Astrid's.
    const real = K.parseItem(fs.readFileSync(path.join(root, 'tools', 'poe2-items', 'staff-wrath-mast.txt'), 'utf8'), data.bases)
    const want = {}
    for (const g of K.matchMods(sp, real)) want[g.key] = g.tier
    assert.equal(Object.keys(want).length, 6)
    const white = K.parseItem('Item Class: Staves\nRarity: Normal\nGelid Staff\n--------\nItem Level: 82\n', data.bases)
    for (const way of [{}, { alloy: 'last' }]) {
        const r = K.route(sp, white, K.state(sp, white, want), () => 1, { skip: {}, way: way, route: '' })
        const ids = r.steps.map((s) => s.id)
        assert.deepEqual(ids, way.alloy ? ['magic', 'augment', 'rare', 'astrid', 'fill', 'alloy', 'bone', 'finish'] : ['magic', 'augment', 'rare', 'astrid', 'alloy', 'fill', 'bone', 'finish'])
        let astrid = false
        for (const s of r.steps) {
            if (s.id === 'astrid') astrid = true
            const all = s.slots.p.concat(s.slots.s)
            assert.ok(all.filter((x) => x.crafted && x.kind !== 'gone').length <= (astrid ? 2 : 1), s.id)
        }
        const fin = r.steps[r.steps.length - 1].slots
        assert.equal(fin.p.filter((x) => x.kind === 'hit').length, 3)
        assert.equal(fin.s.filter((x) => x.kind === 'hit').length, 3)
        // +4 comes on the Magic item, the essence makes it Rare, the lightning prefix comes by the bone.
        assert.ok(/Level of all Spell Skills/.test(r.steps[0].slots.p[0].text))
        assert.ok(/Essence/.test(r.steps[2].use[0].name))
        assert.ok(/Extra Lightning/.test(r.steps[6].why))
    }
    // The runes and the Sanctification are named again at the end.
    assert.deepEqual(K.runeNames(data, real.runes).sort(), ["Astrid's Creativity (Can have 1 additional Crafted Modifier)", "Hedgewitch Assandra's Rune of Wisdom (+1 to Level of all Spell Skills)", 'Perfect Glacial Rune (Gain 18% of Damage as Extra Cold Damage)'])
    const like = K.likeText({ runes: K.runeNames(data, real.runes), sanctified: true })
    assert.ok(/Astrid's Creativity/.test(like) && /Sanctif/.test(like))
}

// The sweep (2026-12-30, after MN's staff could not be rebuilt from an
// empty base): random bases, targets and starts, every way and every
// choice of a step. Each card of each route has to be possible in the
// game: no side over its slots, no more crafted mods than the item
// holds, one desecrated mod, and the last card shows every wanted mod.
// The code of 0.8.151 failed this about 1,170 times in 2,350 routes.
{
    const bases = Object.keys(data.bases)
    const lineOf=l=>String(l).replace(/\((-?\d+(?:\.\d+)?)[-–](-?\d+(?:\.\d+)?)\)/g,(m,a,b)=>a+'('+a+'-'+b+')')
    const CLS={ 'Body Armour':'Body Armours', Helmet:'Helmets', Gloves:'Gloves', Boots:'Boots', Amulet:'Amulets', Ring:'Rings', Belt:'Belts', Staff:'Staves', Wand:'Wands', Bow:'Bows', Quiver:'Quivers', Focus:'Foci', Shield:'Shields', Jewel:'Jewels' }
    const sweep = (seed0, N, WAY, MARK) => {
        let seed=seed0
        const rnd=()=>{ seed=(seed*1103515245+12345)&0x7fffffff; return seed/0x7fffffff }
        const pick=a=>a[Math.floor(rnd()*a.length)]
        
        
        let bad=0, runs=0, seen={}
        for (let n=0;n<N;n++) {
          const base=pick(bases)
          const p0=K.pool(data,base,82,{blood:true}); if(!p0||!p0.groups.length) continue
          const cap=K.slotsOf({rarity:'Rare'},p0.cls)
          const gp=p0.groups.filter(g=>g.t==='p'&&(g.reach>0||g.only)), gs=p0.groups.filter(g=>g.t==='s'&&(g.reach>0||g.only))
          if(!gp.length||!gs.length) continue
          const want={}
          const np=Math.floor(rnd()*(cap+1)), ns=Math.floor(rnd()*(cap+1))
          for(let i=0;i<np;i++){ const g=pick(gp); want[g.key]=rnd()<0.5?0:(g.top||1) }
          for(let i=0;i<ns;i++){ const g=pick(gs); want[g.key]=rnd()<0.5?0:(g.top||1) }
          if(!Object.keys(want).length) continue
          // the start
          const kind=pick(['Normal','Normal','Magic1','Magic2','Rare'])
          const rollG=p0.groups.filter(g=>!g.only&&g.reach>0)
          const mods=[]
          const add=(t)=>{ const c=rollG.filter(g=>g.t===t&&!mods.some(m=>m.g.key===g.key)); if(!c.length) return; const g=pick(c); const ti=g.top-1+Math.floor(rnd()*(g.tiers.length-g.top+1)); mods.push({g,tier:g.tiers[ti]}) }
          if(kind==='Magic1') add(pick(['p','s']))
          if(kind==='Magic2'){ add('p'); add('s') }
          if(kind==='Rare'){ const a=1+Math.floor(rnd()*cap), b=1+Math.floor(rnd()*cap); for(let i=0;i<a;i++) add('p'); for(let i=0;i<b;i++) add('s') }
          const rarity=kind==='Normal'?'Normal':kind==='Rare'?'Rare':'Magic'
          let text='Item Class: '+(CLS[p0.cls]||p0.cls)+'\nRarity: '+rarity+'\n'+(rarity==='Rare'?'Test Name\n':'')+base+'\n--------\nItem Level: 82\n--------\n'
          const mark=kind==='Rare'&&MARK?Math.floor(rnd()*mods.length*2):-1; const markAs=pick(['Desecrated ','Fractured ','Crafted '])
          for(const m of mods) text+='{ '+(mods.indexOf(m)===mark?markAs:'')+(m.g.t==='p'?'Prefix':'Suffix')+' Modifier "'+m.tier.affix+'" (Tier: '+m.tier.tier+') }\n'+m.tier.lines.map(lineOf).join('\n')+'\n'
          const it=K.parseItem(text,data.bases); if(it.error){ continue }
          const p=K.pool(data,it.base,it.ilvl,{blood:true})
          const st=K.state(p,it,want)
          let r; try { r=K.route(p,it,st,()=>1) } catch(e){ console.log('THROW',base,kind,JSON.stringify(want),e.message); bad++; continue }
          const waysIds=(r.ways||[]).map(w=>w.id); if(!waysIds.length) waysIds.push('')
          for(const wid of waysIds){
            let rr; try { rr=K.route(p,it,st,()=>1,{route:wid,skip:{},way:WAY}) } catch(e){ console.log('THROW',base,kind,wid,e.message); bad++; continue }
            runs++
            if (rr.verdict && rr.verdict.level==='bad') continue
            let caps= rarity==='Normal'?{p:0,s:0}:rarity==='Magic'?{p:1,s:1}:{p:cap,s:cap}
            const fin=rr.steps[rr.steps.length-1]
            if(fin&&fin.id==='finish'&&fin.slots&&!rr.steps.some(q=>q.state==='skipped')){ const w=fin.slots.p.concat(fin.slots.s).filter(x=>x.wanted&&x.kind!=='gone').length; const need=st.target.p.want+st.target.s.want
              if(w<need){ const k='SHORT|'+kind; seen[k]=(seen[k]||0)+1; if(bad<8) console.log('SHORT',w,'<',need,base,'['+p.cls+']',kind,wid||rr.way,JSON.stringify(want),'| mods',mods.map(m=>m.g.key+' T'+m.tier.tier).join(','),'\n   P:',fin.slots.p.map(x=>x.kind+':'+x.text).join(' | '),'\n   S:',fin.slots.s.map(x=>x.kind+':'+x.text).join(' | ')); bad++ } }
            for(const s of rr.steps){
              if(!s.slots) continue
              if(s.id==='magic') caps={p:1,s:1}; if(s.id==='rare') caps={p:cap,s:cap}
              for(const t of ['p','s']){
                const e=s.slots[t]; let live=0,m=0,g=0
                for(const x of e){ if(['hit','stay','rnd','new','want','fixed'].includes(x.kind)) live++; if(x.kind==='maybe'){ m++; g=Math.max(g,x.goes||1) } }
                const eff=live+Math.max(0,m-g)
                const allow=caps[t]+ (rr.steps.some(q=>q.id==='extra'||/Liquid Contempt|Serle/.test(q.title))?1:0)
                const liveE=e.filter(x=>['hit','stay','rnd','new','want','fixed','maybe'].includes(x.kind))
                if(t==='p'){ const all=s.slots.p.concat(s.slots.s).filter(x=>['hit','stay','rnd','new','want','fixed'].includes(x.kind)); const cr=all.filter(x=>x.crafted).length, ds=all.filter(x=>x.des).length
                  const maxC=(it.craftedMax||1)+(rr.steps.some(q=>q.id==='astrid'&&q.state!=='skipped')?1:0)
                  if(cr>maxC){ const k='CRAFTED|'+kind+'|'+s.id; seen[k]=(seen[k]||0)+1; if(bad<8) console.log('CRAFTED',cr,'>',maxC,base,kind,wid,s.id,JSON.stringify(want),'\n   ',all.map(x=>x.kind+':'+x.text+(x.crafted?'(c)':'')).join(' | ')); bad++ }
                  if(ds>1){ const k='DES|'+kind+'|'+s.id; seen[k]=(seen[k]||0)+1; if(bad<8) console.log('DES',ds,base,kind,wid,s.id,JSON.stringify(want),'\n   ',all.map(x=>x.kind+':'+x.text+(x.des?'(d)':'')).join(' | ')); bad++ } }
                if(eff>allow){ const k=kind+'|'+s.id; seen[k]=(seen[k]||0)+1; if(bad<12) console.log('OVER',base,'['+p.cls+']',kind,'way',wid||rr.way,'step',s.id,s.state,t,eff,'>',allow,'| want',JSON.stringify(want),'| mods',mods.map(m=>m.g.key).join(','),'\n   ',e.map(x=>x.kind+':'+x.text).join(' | ')); bad++; break }
              }
            }
          }
        }
        return { runs: runs, bad: bad, seen: seen }
        
    }
    const sets = [{}, { alloy: 'last', 'alloy-2': 'last', bone: 'echo', 'remove-p': 'chaos', 'remove-s': 'chaos', 'remove-p-2': 'chaos', 'remove-s-2': 'chaos' },
        { 'remove-p': 'whittle', 'remove-s': 'essence', 'alloy-2': 'last' }]
    let routes = 0
    for (let s = 0; s < sets.length; s++) for (const seed of [1, 2, 32]) {
        // Once with plain starts, once with Rare starts that carry a
        // fractured, a desecrated or a crafted mod.
        for (const marked of [false, true]) {
            const got = sweep(seed + s * 30, 700, sets[s], marked)
            assert.equal(got.bad, 0, 'sweep seed ' + (seed + s * 30) + ' ' + JSON.stringify(sets[s]) + (marked ? ' marked' : '') + ': ' + JSON.stringify(got.seen))
            routes += got.runs
        }
    }
    assert.ok(routes > 10000, 'the sweep ran ' + routes + ' routes')
}

console.log('poe2 craft: all good')
