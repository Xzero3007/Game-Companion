// The game keys (qml/gamekeys.js) without Qt: node tools/gamekeys-test.js
const fs = require('fs')
const path = require('path')
const assert = require('assert')
const src = fs.readFileSync(path.join(__dirname, '..', 'qml', 'gamekeys.js'), 'utf8').replace(/^\.pragma library/, '')
const G = new Function(src + '\nreturn { KEYS, ACTIONS, DEFAULTS, RING, isGameKey, gameOf, actionsFor, actionOf, keyFor, ringChosen, ringWith }')()
// Whose keys count.
assert.equal(G.gameOf('poe2', 'steam:1'), 'poe2')
assert.equal(G.gameOf('', 'steam:1'), 'steam:1')
assert.equal(G.gameOf('', ''), 'other')
// The same key does what belongs to the running game.
assert.equal(G.actionOf({}, 'poe2', 'poe2-ring'), 'poe2.ring')
assert.equal(G.actionOf({}, 'aion2', 'poe2-ring'), 'aion2.overlay')
assert.equal(G.actionOf({}, 'other', 'poe2-ring'), 'none')
// KDE still holding the key for the map's old shortcut opens the ring too.
assert.equal(G.actionOf({}, 'poe2', 'map-overlay'), 'poe2.ring')
// Choices, also "nothing", and one that is no longer there.
const kept = { poe2: { 'poe2-ring': 'poe2.planner', 'poe2-craft': 'none', 'poe2-sheets': 'gone' }, other: { 'poe2-ring': 'radio' }, 'steam:1': { 'poe2-craft': 'sound' } }
assert.equal(G.actionOf(kept, 'poe2', 'poe2-ring'), 'poe2.planner')
assert.equal(G.actionOf(kept, 'poe2', 'poe2-craft'), 'none')
assert.equal(G.actionOf(kept, 'poe2', 'poe2-sheets'), 'poe2.sheets')
assert.equal(G.actionOf(kept, 'steam:1', 'poe2-ring'), 'radio')
assert.equal(G.actionOf(kept, 'steam:1', 'poe2-craft'), 'sound')
assert.equal(G.actionOf(kept, 'aion2', 'poe2-ring'), 'aion2.overlay')
// The key shown for an action.
const keys = [{ id: 'poe2-ring', key: '' }, { id: 'map-overlay', key: 'Alt+X' }, { id: 'poe2-craft', key: 'Alt+C' }]
assert.equal(G.keyFor(keys, {}, 'poe2', 'poe2.ring'), 'Alt+X')
assert.equal(G.keyFor(keys, {}, 'poe2', 'poe2.take'), 'Alt+C')
assert.equal(G.keyFor(keys, kept, 'poe2', 'poe2.take'), '')
// Every default is an action of its game, every key id a key.
for (const game of Object.keys(G.DEFAULTS)) for (const key of Object.keys(G.DEFAULTS[game])) {
  assert.ok(G.isGameKey(key))
  assert.ok(G.actionsFor(game).some((a) => a.id === G.DEFAULTS[game][key]))
}
assert.ok(!G.isGameKey('lock'))
// The ring: its parts are put in and taken out, three stay.
assert.equal(G.ringChosen(null).length, 8)
assert.ok(G.ringWith(null, 'poe2.filter').includes('poe2.filter'))
assert.ok(!G.ringWith(null, 'radio').includes('radio'))
assert.deepEqual(G.ringWith(['poe2.price', 'poe2.craft', 'radio'], 'radio'), ['poe2.price', 'poe2.craft', 'radio'])
assert.equal(G.ringChosen(['x']).length, 8)
console.log('gamekeys: ok')
