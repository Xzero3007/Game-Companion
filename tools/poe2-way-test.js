// node tools/poe2-way-test.js: the way from one passive tree to another
// (qml/poe2/waykit.js).
const fs = require("fs"), path = require("path"), assert = require("assert")
const src = fs.readFileSync(path.join(__dirname, "../qml/poe2/waykit.js"), "utf8").replace(".pragma library", "")
const kit = new Function(src + "\nreturn { way, planSteps, placeNumbers }")()
// 1 (start) - 2 - 3 - 4(notable) ; 2 - 5 - 6 ; 3 - 7(notable) ; 9 apart
const node = (id, kind) => ({ id, kind: kind || "Normal", x: 0, y: 0 })
const tree = {
    nodes: [node(1, "ClassStart"), node(2), node(3), node(4, "Notable"), node(5), node(6), node(7, "Notable"), node(8), node(9)],
    links: [[1, 2], [2, 3], [3, 4], [2, 5], [5, 6], [3, 7], [2, 8]],
}
const set = (...ids) => Object.fromEntries(ids.map((i) => [i, true]))
let w = kit.way(tree, set(1, 2, 8), set(1, 2, 3, 4, 5, 6, 7), { 6: 2 })
assert.deepStrictEqual(w.steps.map((s) => s.ids), [[3, 4], [7], [5, 6]])
assert.deepStrictEqual(w.steps.map((s) => s.n), [1, 2, 3])
assert.strictEqual(w.steps[2].set, 2)
assert.deepStrictEqual(w.give, [8])
assert.strictEqual(w.far, 0)
// The same tree: nothing to do. A point that hangs on nothing is counted.
w = kit.way(tree, set(1, 2), set(1, 2))
assert.deepStrictEqual(w, { steps: [], give: [], far: 0 })
assert.strictEqual(kit.way(tree, set(1, 2), set(1, 2, 9)).far, 1)
const p = kit.planSteps({ steps: [{ out: [{ id: 5 }], into: [{ id: 3 }, { id: 4 }] }] })
assert.deepStrictEqual(p, [{ n: 1, ids: [3, 4], give: [5], end: 4, set: 0 }])
assert.deepStrictEqual(kit.planSteps(null), [])
// Numbers: straight above a lone point; crowded ones never lie on each other.
const lone = kit.placeNumbers([{ x: 100, y: 100, r: 5 }], 10, [], 400, 400)[0]
assert.ok(Math.abs(lone.x - 100) < 0.01 && lone.y === 82 && !lone.far)
const crowd = []
for (let i = 0; i < 15; i++) crowd.push({ x: 200 + (i % 4) * 7, y: 200 + Math.floor(i / 4) * 7, r: 4 })
const spots = kit.placeNumbers(crowd, 10, crowd, 400, 400)
for (let i = 0; i < spots.length; i++) for (let k = 0; k < i; k++)
    assert.ok(Math.hypot(spots[i].x - spots[k].x, spots[i].y - spots[k].y) >= 20, i + " lies on " + k)
console.log("way ok")
