// The game keys (qml/gamekeys.js) without Qt: node tools/gamekeys-test.js
const fs = require('fs')
const path = require('path')
const assert = require('assert')
const src = fs.readFileSync(path.join(__dirname, '..', 'qml', 'gamekeys.js'), 'utf8').replace(/^\.pragma library/, '')
const G = new Function(src + '\nreturn { KEYS, ACTIONS, DEFAULTS, INSIDE, OUTSIDE, isGameKey, gameOf, actionsFor, actionOf, keyFor, ringChosen, ringWith, pluginOf }')()
// Whose keys count.
assert.equal(G.gameOf('poe2', 'steam:1'), 'poe2')
assert.equal(G.gameOf('', 'steam:1'), 'steam:1')
assert.equal(G.gameOf('', ''), 'other')
// The same key does what belongs to the running game.
assert.equal(G.actionOf({}, 'poe2', 'poe2-ring'), 'ring')
assert.equal(G.actionOf({}, 'aion2', 'poe2-sheets'), 'none')
assert.equal(G.actionOf({}, 'poe2', 'poe2-sheets'), 'poe2.sheets')
// The ring's key opens it everywhere, on the desktop too.
for (const g of ['poe2', 'aion2', 'other', 'steam:1']) assert.equal(G.actionOf({}, g, 'poe2-ring'), 'ring')
assert.equal(G.actionOf({}, 'aion2', 'map-overlay'), 'aion2.overlay')
// KDE still holding the key for the map's old shortcut opens the ring too.
assert.equal(G.actionOf({}, 'poe2', 'map-overlay'), 'ring')
// Choices, also "nothing", and one that is no longer there.
const kept = { poe2: { 'poe2-ring': 'poe2.planner', 'poe2-craft': 'none', 'poe2-sheets': 'gone' }, other: { 'poe2-ring': 'radio' }, 'steam:1': { 'poe2-craft': 'sound' } }
assert.equal(G.actionOf(kept, 'poe2', 'poe2-ring'), 'poe2.planner')
assert.equal(G.actionOf(kept, 'poe2', 'poe2-craft'), 'none')
assert.equal(G.actionOf(kept, 'poe2', 'poe2-sheets'), 'poe2.sheets')
assert.equal(G.actionOf(kept, 'steam:1', 'poe2-ring'), 'radio')
assert.equal(G.actionOf(kept, 'steam:1', 'poe2-craft'), 'sound')
assert.equal(G.actionOf(kept, 'aion2', 'poe2-ring'), 'ring')
// The key shown for an action.
const keys = [{ id: 'poe2-ring', key: '' }, { id: 'map-overlay', key: 'Alt+X' }, { id: 'poe2-craft', key: 'Alt+C' }]
assert.equal(G.keyFor(keys, {}, 'poe2', 'ring'), 'Alt+X')
assert.equal(G.keyFor(keys, {}, 'poe2', 'poe2.take'), 'Alt+C')
assert.equal(G.keyFor(keys, kept, 'poe2', 'poe2.take'), '')
// Every default is an action of its game, every key id a key.
for (const game of Object.keys(G.DEFAULTS)) for (const key of Object.keys(G.DEFAULTS[game])) {
  assert.ok(G.isGameKey(key))
  assert.ok(G.actionsFor(game).some((a) => a.id === G.DEFAULTS[game][key]))
}
assert.ok(!G.isGameKey('lock'))
// The two rings: a game's own parts inside, Game Companion's outside, each
// chosen per game; three parts stay.
assert.equal(G.ringChosen({}, 'poe2', 'inside').length, 10)
assert.ok(!G.ringChosen({}, 'aion2', 'inside').includes('aion2.overlay'))
assert.deepEqual(G.ringChosen({}, 'other', 'inside'), [])
assert.equal(G.ringChosen({}, 'other', 'outside').length, 9)
const rings = { poe2: { 'ring-inside': 'poe2.filter,poe2.price,poe2.craft' }, other: { 'ring-outside': 'radio,sound,lock,gone' } }
assert.deepEqual(G.ringChosen(rings, 'poe2', 'inside'), ['poe2.price', 'poe2.craft', 'poe2.filter'])
assert.equal(G.ringChosen(rings, 'poe2', 'outside').length, 9)
assert.deepEqual(G.ringChosen(rings, 'steam:1', 'outside'), ['radio', 'sound', 'lock'])
assert.equal(G.ringWith(rings, 'other', 'outside', 'lock'), 'radio,sound,lock')
assert.equal(G.ringWith(rings, 'other', 'outside', 'games'), 'radio,sound,lock,games')
assert.ok(!G.ringWith({}, 'poe2', 'inside', 'poe2.price').includes('poe2.price'))
assert.equal(G.ringChosen({ poe2: { 'ring-inside': 'x' } }, 'poe2', 'inside').length, 10)
assert.equal(G.pluginOf('aion2.loot'), 'aion2.inventory')
assert.equal(G.pluginOf('radio'), '')
console.log('gamekeys: ok')
