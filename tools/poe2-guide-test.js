// Checks the GUIDE's pages: node tools/poe2-guide-test.js
// Every picture exists, every link leads somewhere, every video is playable
// by its id, and the steps of a drawing fit it.
const fs = require("fs")
const path = require("path")
const assert = require("assert")
const root = path.join(__dirname, "..")
const read = (f) => fs.readFileSync(path.join(root, f), "utf8")

const src = read("qml/poe2/guidekit.js")
const names = [], values = []
for (const m of src.matchAll(/^\.import "(.+)" as (\w+)$/gm)) {
    names.push(m[2])
    values.push(new Function(read("qml/poe2/" + m[1]).replace(/^\.pragma library$/m, "") + "\nreturn { TOPICS: TOPICS }")())
}
const kit = new Function(...names, src.replace(/^\.(pragma|import).*$/gm, "") + "\nreturn { GROUPS, topic, groupOf, beside, walk, names, search, videoLine, wave, board }")(...values)

const pages = kit.GROUPS.flatMap((g) => g.topics)
const wrong = []
const no = (page, what) => wrong.push(page.id + ": " + what)

// Pictures.
const icons = new Set()
for (const line of read("data/poe2/en/items.ndjson").split("\n")) if (line) { const i = JSON.parse(line); if (i.icon) { icons.add(i.name); icons.add(i.refName) } }
const shipped = new Set(fs.readdirSync(path.join(root, "assets/poe2/guide")).map((f) => f.replace(/\.\w+$/, "")))
const used = new Set()
// The renderer's own pictures (the compass's middle, the waves, the shots).
for (const f of fs.readdirSync(path.join(root, "qml/poe2")).filter((f) => /^Guide.*\.qml$/.test(f))) for (const m of read("qml/poe2/" + f).matchAll(/"@(\w+)"/g)) used.add(m[1])
const picture = (page) => (n) => {
    if (!n) return
    if (n[0] === "@") { used.add(n.slice(1)); if (!shipped.has(n.slice(1))) no(page, "no shipped picture " + n) }
    else if (!icons.has(n)) no(page, "no picture of the item " + n)
}
const plugins = read("qml/plugins.js")
const KINDS = ["h", "p", "note", "recipe", "rows", "cards", "steps", "scene", "pick", "grid", "compass", "shot", "waves", "video", "go", "unsure"]
const seen = new Set()
for (const page of pages) {
    if (seen.has(page.id)) no(page, "two pages with this id")
    seen.add(page.id)
    if (!page.title || !page.lead && page.id !== "locking" && page.id !== "more") no(page, "no title or lead")
    picture(page)(page.pic)
    if (!page.pic) no(page, "no picture")
    for (const b of page.blocks) {
        for (const k of Object.keys(b)) if (!KINDS.includes(k)) no(page, "unknown block " + k)
        kit.walk(b, picture(page), (t) => { if (typeof t !== "string" || t.length === 0) no(page, "an empty text in " + JSON.stringify(b).slice(0, 80)) })
        if (b.shot) { used.add(b.shot); if (!shipped.has(b.shot)) no(page, "no picture " + b.shot) }
        if (b.scene) {
            const hit = new Set()
            for (const n of b.scene.nodes) { if (n[0] < 0 || n[0] > 100 || n[1] < 0 || n[1] > 100) no(page, "outside the drawing: " + n[3]); for (const s of n[4]) { hit.add(s); if (!b.steps[s]) no(page, "no step " + s) } }
            for (let s = 0; s < b.steps.length; s++) if (!hit.has(s)) no(page, "step " + (s + 1) + " lights up nothing: " + b.steps[s][0])
            // Nothing may lie on anything else, in the window's own width and
            // at its narrowest.
            for (const width of [676, 556]) {
                const at = kit.board(b.scene, width).at
                const box = (i) => { const w = Math.min(108, b.scene.nodes[i][3].length * 6.9), lines = Math.ceil(b.scene.nodes[i][3].length * 6.9 / 108); return [at[i][0] - Math.max(26, w / 2), at[i][1] - 26, at[i][0] + Math.max(26, w / 2), at[i][1] + 29 + 15 * lines] }
                for (let i = 0; i < at.length; i++) for (let k = i + 1; k < at.length; k++) {
                    const p = box(i), q = box(k)
                    if (p[0] < q[2] && q[0] < p[2] && p[1] < q[3] && q[1] < p[3]) no(page, width + ": " + b.scene.nodes[i][3] + " lies on " + b.scene.nodes[k][3])
                }
            }
            for (const l of b.scene.links) if (!b.scene.nodes[l[0]] || !b.scene.nodes[l[1]]) no(page, "a line to nowhere")
        }
        for (const v of b.video || []) if (!/^[\w-]{11}$/.test(v[0]) || !v[1] || !v[2] || !/^\d+:\d\d$/.test(v[3]) || !v[4]) no(page, "video " + JSON.stringify(v))
        for (const g of b.go || []) if (g[0].startsWith("win:") ? !plugins.includes('id: "' + g[0].slice(4) + '"') : !kit.topic(g[0])) no(page, "leads nowhere: " + g[0])
    }
}
for (const s of shipped) if (!used.has(s)) wrong.push("shipped but not shown: " + s)
assert.deepStrictEqual(wrong, [])

// Finding pages.
assert.strictEqual(kit.topic("simulacrum").id, "simulacrum")
assert.strictEqual(kit.groupOf("bench"), "crafting")
assert.strictEqual(kit.topic("nothing"), null)
assert.strictEqual(kit.beside(pages[0].id, -1), null)
assert.strictEqual(kit.beside(pages[0].id, 1).id, pages[1].id)
assert.strictEqual(kit.search("simulacrum")[0].id, "simulacrum")
assert.ok(kit.search("temporalis").some((r) => r.id === "sekhemas"))
assert.ok(kit.search("castle commander").length > 0)
assert.deepStrictEqual(kit.search("  "), [])
assert.deepStrictEqual(kit.search("qqqq"), [])
assert.deepStrictEqual(kit.wave(["p", "a", "p", "", "", ""], 1), { a: 0, p: 0, e: 0 })
assert.deepStrictEqual(kit.wave(["p", "a", "p", "", "", ""], 7), { a: 1, p: 2, e: 0 })
console.log("guide: " + pages.length + " pages, " + used.size + " shipped pictures, " + kit.names().length + " items, all fine")
