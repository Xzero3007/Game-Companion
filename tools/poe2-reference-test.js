// The Reference window's rules (qml/poe2/referencekit.js) with the real
// data: node tools/poe2-reference-test.js
const fs = require('fs')
const path = require('path')
const root = path.join(__dirname, '..')
const kit = fs.readFileSync(path.join(root, 'qml', 'poe2', 'referencekit.js'), 'utf8').replace(/^\.pragma library$/m, '')
const K = new Function(kit + '\nreturn { classOf, classes, wells, notables, emotionCost, runes, score, emotionShort }')()
const craft = JSON.parse(fs.readFileSync(path.join(root, 'data', 'poe2', 'craft.json'), 'utf8'))
const data = JSON.parse(fs.readFileSync(path.join(root, 'data', 'poe2', 'reference.json'), 'utf8'))
let bad = 0
function ok(cond, what) { if (!cond) { bad++; console.log('FAIL ' + what) } }

ok(K.classOf('Item Class: Rings\nRarity: Rare') === 'Ring', 'ring')
ok(K.classOf('Item Class: Quarterstaves\n') === 'Quarterstaff', 'quarterstaff')
ok(K.classOf('hello') === '', 'no item')
const classes = K.classes(craft)
console.log('classes: ' + classes.join(', '))
ok(classes.length > 20 && classes.indexOf('Ring') === 0, 'classes')

const ring = K.wells(craft, 'Ring')
ok(ring.length === 3 && ring[0].lord === 'Ulaman' && ring[0].omen === 'Omen of the Sovereign', 'lords')
const has = (w, re) => w.mods.some((m) => m.lines.some((l) => re.test(l)))
ok(has(ring[0], /Lightning and Chaos Resistances/) && !has(ring[0], /Cold and Chaos Resistances/), "Ulaman's ring")
ok(has(ring[2], /Cold and Chaos Resistances/), "Kurgal's ring")
ok(ring[0].mods.every((m) => m.part === ''), 'a ring has no kinds')
const order = ring[0].mods.map((m) => m.side)
ok(order.lastIndexOf('prefix') < order.indexOf('suffix'), 'prefixes first')
const body = K.wells(craft, 'Body Armour')
console.log('body armour, only on: ' + [].concat(...body.map((l) => l.mods.filter((m) => m.part).map((m) => m.part + ': ' + m.lines[0]))).slice(0, 3).join(' | '))

const speed = K.notables(data, 'movement speed', [], null, 500)
ok(speed.total > 5 && speed.list.every((n) => /movement speed/i.test(n.n + ' ' + n.x.join(' '))), 'search')
const acc = K.notables(data, 'acceleration', [], null).list[0]
ok(acc.n === 'Acceleration' && acc.e.map((e) => K.emotionShort(data.emotions[e])).join() === 'Fear,Envy,Disgust', 'Acceleration: ' + JSON.stringify(acc))
const mine = K.notables(data, '', acc.e, null, 500)
ok(mine.total >= 1 && mine.list.some((n) => n.n === 'Acceleration') && mine.list.every((n) => n.e.slice().sort().join() === acc.e.slice().sort().join()), 'from three owned emotions')
ok(K.notables(data, '', [acc.e[0]], null, 1000).total > mine.total, 'from one owned emotion')
const best = K.notables(data, '', [], { Acceleration: 2, Burnout: 5, Firestarter: -1 })
ok(best.list.map((n) => n.n).join() === 'Burnout,Acceleration', 'best first')
ok(data.notables.every((n) => n.e.length === 3 && n.x.length > 0), 'every recipe has three emotions and lines')
const prices = { 'Concentrated Liquid Fear': { divine: 0.1 }, 'Liquid Envy': { divine: 0.02 }, 'Liquid Disgust': { divine: 0.03 } }
ok(Math.abs(K.emotionCost(data, acc.e, prices) - 0.15) < 1e-9, 'cost')
ok(K.emotionCost(data, acc.e, { 'Liquid Envy': { divine: 1 } }) === null, 'unknown cost')

const r = K.runes(craft, 'seske, vision, founda', { "Countess Seske's Rune of Archery": { divine: 0.06 }, 'Greater Vision Rune': { divine: 0.01 } })
console.log('runes: ' + r.list.map((x) => x.name).join(', '))
ok(r.list[0].name === "Countess Seske's Rune of Archery" && r.list[1].name === 'Greater Vision Rune', 'dearest rune first')
ok(r.list.some((x) => x.name === 'Rune of Foundations' && !x.price), 'a rune without a price is still named')

// The roadmap's data.
const ids = {}
for (const z of data.zones) { ok(!ids[z.id], 'zone twice: ' + z.id); ids[z.id] = z }
ok(data.tasks.every((t) => ids[t.z] && t.do && t.word), 'tasks')
ok(new Set(data.tasks.map((t) => t.id)).size === data.tasks.length, 'task ids')
if (bad) { console.log(bad + ' failed'); process.exit(1) }
console.log('all good')
