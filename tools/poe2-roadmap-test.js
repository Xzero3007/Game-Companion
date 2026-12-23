// The roadmap's rules (qml/poe2/roadkit.js) with the real data:
// node tools/poe2-roadmap-test.js
const fs = require('fs')
const path = require('path')
const root = path.join(__dirname, '..')
const kit = fs.readFileSync(path.join(root, 'qml', 'poe2', 'roadkit.js'), 'utf8').replace(/^\.pragma library$/m, '')
const R = new Function(kit + '\nreturn { empty, apply, zones, now, pace, resistances, zoneOf, actOf, PENALTY }')()
const data = JSON.parse(fs.readFileSync(path.join(root, 'data', 'poe2', 'reference.json'), 'utf8'))
let bad = 0
function ok(cond, what) { if (!cond) { bad++; console.log('FAIL ' + what) } }
const enter = (s, id) => R.apply(data, s, { k: 'area', id })
const say = (s) => { const n = R.now(data, s); return n.title + (n.then ? ' (then ' + n.then.title + ')' : '') + (n.passed ? ' [passed]' : '') }

let s = R.empty()
ok(R.now(data, s).title.length > 0, 'something to do before the first area')
s = enter(s, 'G1_1')
console.log('beach: ' + say(s))
s = enter(s, 'G1_2')
ok(/Beira/.test(say(s)) && R.now(data, s).gives === '+10% to Cold Resistance', 'Clearfell: ' + say(s))
s.done['G1_2:1'] = true
console.log('Beira done: ' + say(s))
ok(R.now(data, s).title === 'Go on to The Grelwood', 'then on to the Grelwood')
s = enter(s, 'G1_town')
ok(R.now(data, s).title === 'Go on to The Grelwood', 'the town changes nothing: ' + say(s))
s = enter(s, 'G1_13_1')
ok(/Lute/.test(say(s)), 'the current area first: ' + say(s))
s.done['G1_13_1:1'] = true
ok(/Crowbell/.test(say(s)) && R.now(data, s).passed, 'what was passed comes back: ' + say(s))
let z = R.zones(data, s, 1)
ok(z.filter((x) => x.state === 'here').length === 1 && z.find((x) => x.state === 'here').n === 'Ogham Farmlands', 'one area is here')
ok(z.find((x) => x.n === 'Clearfell').state === 'done' && z.find((x) => x.n === 'Ogham Manor').state === 'ahead', 'before and ahead')
s = enter(s, 'G2_3a')
ok(R.zoneOf(data, 'G2_3a').n === 'The Halani Gates' && R.actOf(data, s) === 2, 'the other Halani Gates')
ok(R.zones(data, s, 1).every((x) => x.state === 'done'), 'act 1 is behind you')
console.log('Halani Gates: ' + say(s))
s = R.apply(data, s, { k: 'level', char: 'Me', level: 22 })
ok(s.level === 22 && s.done['G1_2:1'], 'a level-up keeps the road')
s = R.apply(data, s, { k: 'level', char: 'Other', level: 2 })
ok(!s.done['G1_2:1'], 'another character starts anew')
s = R.empty(); s.level = 40; s.zone = 'G3_1'
s = enter(s, 'G1_1')
ok(s.level === 0, 'the first beach starts anew')
s = enter(R.empty(), 'MapCrypt')
ok(s.zone === '', 'a map is not on the road')
s = enter(R.empty(), 'G6_6_2')
for (const t of data.tasks) if (t.z.startsWith('G6')) s.done[t.id] = true
ok(/maps come next/.test(say(s)), 'the end: ' + say(s))
ok(R.pace(22, 21) === 'right on time' && /low/.test(R.pace(17, 21)) && /above/.test(R.pace(30, 21)) && /far below/.test(R.pace(10, 21)), 'pace')
const res = R.resistances({ FireResist: 11, ColdResist: -54, LightningResist: 75 }, 60, 2)
ok(res[0].value === 61 && res[1].value === -4 && !res[1].fine && res[2].value === 75, 'resistances: ' + JSON.stringify(res))
if (bad) { console.log(bad + ' failed'); process.exit(1) }
console.log('all good')
