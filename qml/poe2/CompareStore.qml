import QtQuick
import GameCompanion
import "waykit.js" as Way

// The planner's builds side by side (MN, 2026-12-23): the person's own one
// first, and any of the others laid over the open one, each in a colour of
// its own. What the others hold is read from their files once (the engine's
// `peek`); nothing here changes a build.
QtObject {
    id: store
    property var planner: null
    property var follow: null
    /// Never the tree's own colours: gold is the open build, red and green
    /// are its weapon sets, violet the best next points.
    readonly property var tints: ["#4aa3ff", "#ff5fd2", "#ff9a2e", "#22d8d0"]
    readonly property var prefs: { try { return JSON.parse(Poe2.prefs) } catch (e) { return {} } }
    readonly property var files: planner && planner.builds ? planner.builds.builds : []
    readonly property string open: planner ? planner.source : ""

    /// The person's own build: as they said, else the one that is not
    /// followed and was there first.
    readonly property string mine: {
        const has = function (f) { return files.some(function (b) { return b.file === f }) }
        if (prefs.plannerMine && has(prefs.plannerMine)) return prefs.plannerMine
        const followed = follow && follow.follow ? follow.follow.file : ""
        for (let i = files.length - 1; i >= 0; i--) if (files[i].file !== followed) return files[i].file
        return ""
    }
    // Kept once found: an updated build is the newest of the list, and the
    // mark would go to another one.
    onMineChanged: if (mine !== "" && prefs.plannerMine !== mine && planner && !planner.demoOn) Qt.callLater(function () { if (store.mine !== "") store.setMine(store.mine) })
    function setMine(file) { Poe2.setPref("plannerMine", JSON.stringify(file)) }

    /// file -> its colour's number, for the ones laid over the open build.
    property var on: ({})
    /// "all", "same", "mine" or "theirs": what stands out in the tree.
    property string focus: "all"
    function toggle(file) {
        const o = Object.assign({}, on)
        if (o[file] !== undefined) delete o[file]
        else {
            const used = Object.keys(o).map(function (k) { return o[k] })
            let n = 0
            while (n < tints.length && used.indexOf(n) >= 0) n++
            // Four at once: the first one makes room.
            if (n === tints.length) { const first = Object.keys(o)[0]; n = o[first]; delete o[first] }
            o[file] = n
            read(file)
        }
        on = o
        if (Object.keys(o).length === 0) focus = "all"
        Poe2.setPref("plannerOver", JSON.stringify(o))
    }
    function nameOf(file) { return String(file).replace(/\.xml$/, "").replace(/^.*\//, "") }

    /// The followed build's file ("": none).
    readonly property string followed: follow && follow.follow ? follow.follow.file || "" : ""
    /// The tabs: the person's character first, then the followed build,
    /// then the others by name.
    readonly property var tabs: {
        const list = files.map(function (b) { return { file: b.file, name: store.nameOf(b.file), mine: b.file === store.mine, followed: b.file === store.followed && b.file !== store.mine, open: b.file === store.open, tint: store.on[b.file] !== undefined && b.file !== store.open ? store.tints[store.on[b.file]] : "" } })
        const rank = function (t) { return t.mine ? 0 : t.followed ? 1 : 2 }
        list.sort(function (a, b) { return rank(a) - rank(b) || a.name.localeCompare(b.name) })
        return list
    }

    /// file -> what `peek` read.
    property var plans: ({})
    property var asked: ({})
    function read(file) {
        if (!file || plans[file] || asked[file] || !planner || !planner.build) return
        asked[file] = true
        planner.engine("peek", { file: file }).then(function (p) {
            delete store.asked[file]
            const all = Object.assign({}, store.plans)
            all[file] = p
            store.plans = all
        }, function (e) { delete store.asked[file]; if (planner.build) planner.fail(e) })
    }
    /// A build was written anew or has another name: read again, and what
    /// was laid over stays so.
    function forget(file) {
        const p = Object.assign({}, plans), n = Object.assign({}, numbers)
        delete p[file]; delete n[file]
        plans = p; numbers = n
    }
    property Connections changes: Connections {
        target: store.planner
        function onRenewed(file) { store.forget(file); if (store.on[file] !== undefined) store.read(file) }
        function onRenamed(from, to) {
            store.forget(from)
            if (store.wayFile === from) store.wayFile = ""
            if (store.on[from] === undefined) return
            const o = Object.assign({}, store.on)
            o[to] = o[from]
            delete o[from]
            store.on = o
            store.read(to)
        }
    }
    // -------------------------------------------- the builds' numbers

    /// file -> what the engine worked out for it (`measure`): stats, about.
    property var numbers: ({})
    property var counting: ({})
    /// Whether something shows them (the strip under the tree, COMPARE).
    property bool wantNumbers: false
    onWantNumbersChanged: count()
    onLayersChanged: { count(); if (wayFile && on[wayFile] === undefined) wayFile = "" }
    /// One after the other: each takes the engine a moment.
    function count() {
        if (!wantNumbers || !planner || !planner.build || Object.keys(counting).length > 0) return
        for (let i = 0; i < layers.length; i++) {
            const file = layers[i].file
            if (numbers[file]) continue
            counting = { [file]: true }
            planner.engine("measure", { file: file }).then(function (m) {
                const all = Object.assign({}, store.numbers)
                all[file] = m
                store.counting = ({})
                store.numbers = all
            }, function (e) {
                const all = Object.assign({}, store.numbers)
                all[file] = { error: String(e.message || e) }
                store.counting = ({})
                store.numbers = all
            })
            return
        }
    }

    // ------------------------------------------- the view, the way there

    /// "map": all on one map; "side": the open build and one other beside it.
    property string view: prefs.plannerCompareView === "side" ? "side" : "map"
    function setView(v) { view = v; Poe2.setPref("plannerCompareView", JSON.stringify(v)) }
    readonly property bool commonGrey: prefs.plannerCommonGrey === true
    function setCommonGrey(on) { Poe2.setPref("plannerCommonGrey", JSON.stringify(on)) }
    /// The numbers under the tree are folded away.
    readonly property bool folded: prefs.plannerNumbersFolded === true
    function setFolded(on) { Poe2.setPref("plannerNumbersFolded", JSON.stringify(on)) }
    /// The build whose way is shown in the open tree ("": none), and the way.
    property string wayFile: ""
    readonly property var wayLayer: { for (let i = 0; i < layers.length; i++) if (layers[i].file === wayFile) return layers[i]; return null }
    readonly property var way: {
        if (!wayLayer || !planner.tree || !planner.build) return null
        const mine = {}
        for (let i = 0; i < planner.build.alloc.length; i++) mine[planner.build.alloc[i]] = true
        return Way.way(planner.tree, mine, wayLayer.ids, wayLayer.sets)
    }
    property int wayAt: 0
    onWayFileChanged: wayAt = 0
    /// What the open build would have at the way's end ({ delta }).
    property var wayEnd: null
    onWayChanged: { wayEnd = null; if (way && way.steps.length > 0) wayLater.restart() }
    property Timer wayLater: Timer {
        interval: 400
        onTriggered: {
            const w = store.way
            if (!w || !store.planner.build) return
            const take = []
            for (let i = 0; i < w.steps.length; i++) for (let k = 0; k < w.steps[i].ids.length; k++) take.push({ id: w.steps[i].ids[k], set: store.wayLayer.sets[w.steps[i].ids[k]] || 0 })
            store.planner.engine("asif", { take: take, give: w.give }).then(function (r) { if (store.way === w) store.wayEnd = r }, function () { })
        }
    }

    function readAll() { for (const f in on) if (f !== open) read(f) }
    /// The builds laid over the open one: [{ file, name, tint, plan, ids }].
    readonly property var layers: {
        const out = []
        for (let i = 0; i < tabs.length; i++) {
            const t = tabs[i], p = plans[t.file]
            if (!t.tint || !p) continue
            const ids = {}, sets = {}
            for (let k = 0; k < p.nodes.length; k++) { ids[p.nodes[k].id] = true; if (p.nodes[k].set) sets[p.nodes[k].id] = p.nodes[k].set }
            out.push({ file: t.file, name: t.name, tint: t.tint, plan: p, ids: ids, sets: sets, numbers: store.numbers[t.file] || null })
        }
        return out
    }
    /// The points of the open build against one layer: both, only the open
    /// one's, only the layer's.
    function counts(layer) {
        let alloc = planner && planner.build ? planner.build.alloc : []
        // The campaign's rewards are no points of the tree.
        if (planner && planner.tree) {
            const real = {}
            planner.tree.nodes.forEach(function (n) { if (n.kind !== "ClassStart" && n.kind !== "AscendClassStart") real[n.id] = true })
            alloc = alloc.filter(function (id) { return real[id] })
            let both = 0, all = 0
            for (const id in layer.ids) if (real[id]) all++
            for (let i = 0; i < alloc.length; i++) if (layer.ids[alloc[i]]) both++
            return { both: both, mine: alloc.length - both, theirs: all - both }
        }
        let both = 0
        for (let i = 0; i < alloc.length; i++) if (layer.ids[alloc[i]]) both++
        return { both: both, mine: alloc.length - both, theirs: layer.plan.nodes.length - both }
    }

    property string wasOpen: ""
    onOpenChanged: {
        // The one just left may have been changed while it was open.
        if (wasOpen && plans[wasOpen]) { const all = Object.assign({}, plans); delete all[wasOpen]; plans = all }
        if (wasOpen && numbers[wasOpen]) { const all = Object.assign({}, numbers); delete all[wasOpen]; numbers = all }
        wasOpen = open
        readAll()
    }
    onFilesChanged: {
        const o = {}
        let gone = false
        for (const f in on) if (files.some(function (b) { return b.file === f })) o[f] = on[f]; else gone = true
        if (gone) on = o
        // A file saved anew under its name is read anew.
        plans = ({})
        numbers = ({})
        readAll()
    }
    property Connections builds: Connections {
        target: store.planner
        function onBuildChanged() { store.readAll() }
        function onEngineStateChanged() { if (store.planner.engineState === "ready" && !store.planner.builds) store.planner.listBuilds(null) }
    }
    Component.onCompleted: {
        if (prefs.plannerOver) on = prefs.plannerOver
        // GC_DEMO "over=<file>": that build laid over the open one.
        const parts = planner ? planner.demo.split(",") : []
        for (let i = 0; i < parts.length; i++) if (parts[i].indexOf("over=") === 0) { const o = Object.assign({}, on); o[parts[i].slice(5)] = Object.keys(o).length; on = o }
            else if (parts[i].indexOf("over-focus=") === 0) focus = parts[i].slice(11)
            else if (parts[i] === "over-side") view = "side"
            else if (parts[i].indexOf("over-way=") === 0) wayFile = parts[i].slice(9)
    }
}
