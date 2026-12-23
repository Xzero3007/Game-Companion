import QtQuick
import GameCompanion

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

    /// The tabs: the own build first, then the others by name.
    readonly property var tabs: {
        const list = files.map(function (b) { return { file: b.file, name: store.nameOf(b.file), mine: b.file === store.mine, open: b.file === store.open, tint: store.on[b.file] !== undefined && b.file !== store.open ? store.tints[store.on[b.file]] : "" } })
        list.sort(function (a, b) { return a.mine !== b.mine ? (a.mine ? -1 : 1) : a.name.localeCompare(b.name) })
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
    function readAll() { for (const f in on) if (f !== open) read(f) }
    /// The builds laid over the open one: [{ file, name, tint, plan, ids }].
    readonly property var layers: {
        const out = []
        for (let i = 0; i < tabs.length; i++) {
            const t = tabs[i], p = plans[t.file]
            if (!t.tint || !p) continue
            const ids = {}
            for (let k = 0; k < p.nodes.length; k++) ids[p.nodes[k].id] = true
            out.push({ file: t.file, name: t.name, tint: t.tint, plan: p, ids: ids })
        }
        return out
    }
    /// The points of the open build against one layer: both, only the open
    /// one's, only the layer's.
    function counts(layer) {
        const alloc = planner && planner.build ? planner.build.alloc : []
        let both = 0
        for (let i = 0; i < alloc.length; i++) if (layer.ids[alloc[i]]) both++
        return { both: both, mine: alloc.length - both, theirs: layer.plan.nodes.length - both }
    }

    property string wasOpen: ""
    onOpenChanged: {
        // The one just left may have been changed while it was open.
        if (wasOpen && plans[wasOpen]) { const all = Object.assign({}, plans); delete all[wasOpen]; plans = all }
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
    }
}
