// The way from one passive tree to another, in steps (MN, 2026-12-23: "ein
// anderer Knopf blendet in meinem Baum ein, was ich nachfahren müsste").
// Plain data in and out; tools/poe2-way-test.js runs it with node.
.pragma library

// Which points are next to which: id -> [ids].
function neighbours(links) {
    const next = {}
    for (let i = 0; i < links.length; i++) {
        const a = links[i][0], b = links[i][1]
        if (!next[a]) next[a] = []
        if (!next[b]) next[b] = []
        next[a].push(b)
        next[b].push(a)
    }
    return next
}

const GOALS = { Notable: true, Keystone: true, Socket: true }

// From the points `mine` ({ id: true }) to `theirs`: `steps`, each a short
// way that ends at a notable, keystone or socket (or at a branch's end),
// the nearest first: [{ n, ids, end, set }]; `give`, the points only `mine`
// has; `far`, how many of theirs hang on nothing of mine.
function way(tree, mine, theirs, sets) {
    const byId = {}
    for (let i = 0; i < tree.nodes.length; i++) byId[tree.nodes[i].id] = tree.nodes[i]
    const next = neighbours(tree.links)
    const isStart = function (id) { return byId[id].kind === "ClassStart" || byId[id].kind === "AscendClassStart" }
    const have = {}, missing = {}
    let open = 0
    for (const id in mine) if (byId[id]) have[id] = true
    for (const id in theirs) if (byId[id] && !have[id] && !isStart(id)) { missing[id] = true; open++ }
    const give = []
    for (const id in mine) if (byId[id] && !theirs[id] && !isStart(id)) give.push(Number(id))
    const steps = []
    while (open > 0) {
        // Outwards from all that is held, through the missing points only.
        const from = {}, order = []
        let ring = []
        for (const id in have) for (let k = 0; k < (next[id] || []).length; k++) {
            const to = next[id][k]
            if (missing[to] && from[to] === undefined) { from[to] = 0; ring.push(to) }
        }
        ring.sort(function (a, b) { return a - b })
        let end = 0
        while (ring.length > 0 && !end) {
            const outer = []
            for (let i = 0; i < ring.length; i++) {
                const id = ring[i]
                order.push(id)
                if (!end && GOALS[byId[id].kind]) end = id
                for (let k = 0; k < (next[id] || []).length; k++) {
                    const to = next[id][k]
                    if (missing[to] && from[to] === undefined) { from[to] = id; outer.push(to) }
                }
            }
            ring = outer
        }
        if (order.length === 0) break
        // No goal left: the farthest point of a branch ends the step.
        if (!end) end = order[order.length - 1]
        const ids = []
        for (let id = end; id; id = from[id]) ids.unshift(Number(id))
        for (let i = 0; i < ids.length; i++) { have[ids[i]] = true; delete missing[ids[i]]; open-- }
        steps.push({ n: steps.length + 1, ids: ids, end: Number(end), set: sets && sets[end] ? sets[end] : 0 })
    }
    return { steps: steps, give: give, far: open }
}

// A better tree's steps (the engine's `retree`) in the same shape.
function planSteps(plan) {
    return (plan ? plan.steps : []).map(function (s, i) {
        const into = s.into.map(function (p) { return p.id })
        return { n: i + 1, ids: into, give: s.out.map(function (p) { return p.id }), end: into[into.length - 1], set: 0 }
    })
}
