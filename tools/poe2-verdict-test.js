// The price check's "wear it or sell it" (qml/poe2/verdict.js) without Qt:
// node tools/poe2-verdict-test.js
const fs = require('fs')
const path = require('path')
const assert = require('assert')
const src = fs.readFileSync(path.join(__dirname, '..', 'qml', 'poe2', 'verdict.js'), 'utf8').replace(/^\.pragma library/, '')
assert.ok(!/\bfor\s*\([^)]*\bof\b/.test(src), 'verdict.js uses for…of')
const { judge, gem, uncutGem, gearSlot, gearName, GEAR } = new Function(src + '\nreturn { judge, gem, uncutGem, gearSlot, gearName, GEAR }')()
const slot = (name, dps, ehp, worn) => ({ slot: name, label: name, worn: worn || '', delta: { dps, TotalEHP: ehp } })
const word = (dps, ehp) => judge([slot('Gloves', dps, ehp)], 1000, 10000, 0, 90).word
assert.equal(word(41, 210), 'wear')
assert.equal(word(100, -400), 'wear') // +10% damage for 4% less defence
assert.equal(word(100, -900), 'mixed') // but not for 9%
assert.equal(word(-100, 300), 'mixed')
assert.equal(word(5, 50), 'even')
assert.equal(word(-5, 0), 'even')
assert.equal(word(-50, 50), 'sell')
assert.equal(word(-20, -20), 'sell')
// The better of two ring slots.
const two = judge([slot('Ring 1', -50, 0, 'Good Ring'), slot('Ring 2', 60, 0, 'Bad Ring')], 1000, 10000, 78, 65)
assert.equal(two.slot, 'Ring 2'); assert.equal(two.worn, 'Bad Ring'); assert.equal(two.tooHigh, 78)
// A build without a damage figure gets no sure word (cornerstone 28e).
const none = judge([slot('Boots', 0, 500)], 0, 10000, 0, 0)
assert.equal(none.word, 'mixed'); assert.equal(none.damage, 'none')
assert.equal(judge([slot('Boots', 0, -500)], 0, 10000, 0, 0).word, 'mixed')
// Damage calculated, nothing moves, defence lower: no "sell" (MN, 2026-12-30).
const same = judge([Object.assign(slot('Amulet', 0, -800), { skills: [{ name: 'Firestorm', main: true, before: 500, after: 500 }] })], 500, 10000, 0, 90)
assert.equal(same.word, 'mixed'); assert.equal(same.damage, 'same')
// Every skill takes its turn: the main one stands still, others move.
const sk = (list, dps, ehp, aff) => judge([Object.assign(slot('Amulet', dps, ehp), { skills: list, affinities: aff || [] })], 1000, 10000, 0, 90)
const moved = sk([{ name: 'Firestorm', main: true, before: 1000, after: 1000 }, { name: 'Arc', before: 400, after: 480 }, { name: 'Snap', before: 300, after: 260 }, { name: 'Frost Wall', before: 0, after: 0 }], 0, -800)
assert.equal(moved.word, 'mixed'); assert.equal(moved.damage, 'changed')
assert.deepEqual(moved.skills.map((r) => r.name), ['Firestorm', 'Arc', 'Snap'])
// One skill losing more than 5% rules "wear" out; all losing is "sell".
assert.equal(sk([{ name: 'A', main: true, before: 1000, after: 1100 }, { name: 'B', before: 100, after: 90 }], 100, 0).word, 'mixed')
assert.equal(sk([{ name: 'A', main: true, before: 1000, after: 1100 }, { name: 'B', before: 100, after: 97 }], 100, 0).word, 'wear')
assert.equal(sk([{ name: 'A', main: true, before: 1000, after: 950 }, { name: 'B', before: 100, after: 90 }], -50, 0).word, 'sell')
// A lost Affinity step: never "wear", never "no change".
const step = [{ name: 'Greater Glacial Affinity', tag: 'Cold', before: 7, after: 6, need: 7, steps: -1 }]
assert.equal(sk([{ name: 'A', main: true, before: 1000, after: 1100 }], 100, 0, step).word, 'mixed')
assert.equal(sk([{ name: 'A', main: true, before: 1000, after: 1001 }], 1, 0, step).word, 'mixed')
assert.equal(sk([{ name: 'A', main: true, before: 1000, after: 1100 }], 100, 0, step).lost, true)
assert.equal(judge([], 1000, 1000, 0, 0), null)
// An uncut gem.
assert.deepEqual(uncutGem('Item Class: Uncut Skill Gems\r\nRarity: Currency\r\nUncut Skill Gem (Level 19)\r\n--------'), { name: 'Uncut Skill Gem (Level 19)', kind: 'skill', level: 19 })
assert.equal(uncutGem('Rarity: Gem\nArc'), null)
const g = gem({ build: true, level: 19, character: 72, gems: [
    { group: 1, index: 1, name: 'Arc', level: 18, main: true, needs: 84, delta: { dps: 62 }, own: { before: 1000, after: 1062 } },
    { group: 2, index: 1, name: 'Orb of Storms', level: 18, needs: 84, delta: { dps: 0 }, own: { before: 100, after: 110 } },
    { group: 3, index: 1, name: 'Spark', level: 19, needs: 84 }] }, 1000, 10000)
assert.equal(g.word, 'use'); assert.equal(g.best.name, 'Arc'); assert.equal(g.best.needs, 84)
assert.deepEqual(g.others.map((x) => x.name + x.there), ['Orb of Stormsfalse', 'Sparktrue'])
assert.equal(gem({ build: true, level: 5, character: 72, gems: [{ name: 'Arc', level: 18 }] }, 1, 1).word, 'spare')
assert.equal(gem({ build: false }, 1, 1), null)
// The worn gear.
const copy = (cls) => 'Item Class: ' + cls + '\nRarity: Rare\nStorm Call\nBase\n'
assert.equal(gearSlot(copy('Rings'), {}, ''), 'Ring 1')
assert.equal(gearSlot(copy('Rings'), { 'Ring 1': 'x' }, ''), 'Ring 2')
assert.equal(gearSlot(copy('Rings'), { 'Ring 1': 'x', 'Ring 2': 'y' }, 'Ring 2'), 'Ring 2')
assert.equal(gearSlot(copy('Wands'), {}, ''), 'Weapon 1')
assert.equal(gearSlot(copy('Foci'), {}, ''), 'Weapon 2')
assert.equal(gearSlot(copy('Body Armours'), {}, 'Gloves'), 'Body Armour')
assert.equal(gearSlot(copy('Jewels'), {}, ''), '')
assert.equal(gearSlot('hello', {}, ''), '')
assert.equal(gearName(copy('Rings')), 'Storm Call')
assert.equal(GEAR.length, 10)
console.log('verdict: ok')
