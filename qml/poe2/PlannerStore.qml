import QtQuick
import GameCompanion

// The PoE 2 build planner's brain (MN, 2026-12-12; plan
// poe2-planner/plan.md in the project folder): Path of Building
// Community's own engine runs in a child process (src/pob_engine.rs,
// src/pob_engine.lua) and computes every number; `engine(fn, args)` asks it
// and gives a promise. A build comes in as a PoB code (pasted by hand) and
// is kept in the PoE 2 choices, so the planner and the crafting helper's
// "fits build" find it again. The engine runs only while the planner shows
// or the crafting helper shows with a kept build; nothing opens a
// connection.
QtObject {
    id: store
    property string demo: ""
    readonly property bool demoOn: demo.indexOf("planner") >= 0
    /// The planner's window shows.
    property bool shown: false
    /// The crafting helper (its item and mod pool; "fits build" goes to its `fits`).
    property var craft: null

    /// The engine: "" (not running), "starting", "ready".
    property string engineState: ""
    property bool busy: false
    property string error: ""
    /// The loaded build (the engine's summary), or null.
    property var build: null
    /// The tree's shape (nodes, links, orbit radii), once per tree version.
    property var tree: null
    /// The heatmap: { stat, label, max, nodes: [{ id, v, path, dist, name }] } or null.
    property var power: null
    property string heatStat: "FullDPS"
    property int heatDepth: 10
    property real heatDone: 0
    property bool heatBusy: false
    /// The hovered node's change (the engine's `node`), or null.
    property var nodeInfo: null

    property var calls: ({})
    property int nextCall: 1

    readonly property var prefs: { try { return JSON.parse(Poe2.prefs) } catch (e) { return {} } }
    readonly property string savedCode: demoOn ? demoCode : (prefs.planner && prefs.planner.code ? String(prefs.planner.code) : "")
    property string demoCode: ""
    /// Whether something needs the engine now.
    readonly property bool wanted: shown || (craft !== null && craft.shown && savedCode !== "")

    function engine(fn, args, progress) {
        return new Promise(function (resolve, reject) {
            const id = store.nextCall++
            store.calls[id] = { resolve: resolve, reject: reject, progress: progress || null }
            if (!Poe2.engineCall(JSON.stringify({ id: id, fn: fn, args: args || {} }))) {
                delete store.calls[id]
                reject(new Error("The planner's engine could not start."))
            }
        })
    }
    property Connections answers: Connections {
        target: Poe2
        function onEngineSaid(line) {
            let m
            try { m = JSON.parse(line) } catch (e) { return }
            const c = store.calls[m.id]
            if (!c) return
            if (m.kind === "progress") { if (c.progress) c.progress(m.value); return }
            delete store.calls[m.id]
            if (m.kind === "reply") c.resolve(m.value)
            else c.reject(new Error(m.value))
        }
        function onEngineGone(why) {
            const open = store.calls
            store.calls = ({})
            for (const id in open) open[id].reject(new Error("gone"))
            if (store.engineState !== "") {
                store.engineState = ""
                store.busy = false
                store.heatBusy = false
                store.build = null
                store.power = null
                if (store.wanted) store.error = "Path of Building's engine stopped (" + why + "). Open the planner again to start it."
            }
        }
    }

    function fail(e) {
        busy = false
        const text = String(e && e.message ? e.message : e)
        if (text !== "gone") error = text
    }

    /// Starts the engine and loads the kept build (when there is one).
    function start() {
        if (engineState !== "") return
        engineState = "starting"
        error = ""
        Companion.log("poe2", "planner: engine starting")
        engine("hello").then(function (v) {
            store.engineState = "ready"
            Companion.log("poe2", "planner: engine ready")
            if (store.savedCode) store.load(store.savedCode, false)
        }, function (e) { store.engineState = ""; store.fail(e) })
    }
    function stop() {
        if (engineState === "") return
        engineState = ""
        build = null
        power = null
        nodeInfo = null
        Poe2.engineStop()
    }
    onWantedChanged: if (wanted) start(); else stop()

    /// Loads a PoB code (`keep`: kept in the choices).
    function load(code, keep) {
        code = String(code || "").trim()
        if (!code) return
        busy = true
        error = ""
        engine("load", { code: code }).then(function (b) {
            store.busy = false
            store.build = b
            store.power = null
            store.nodeInfo = null
            Companion.log("poe2", "planner: build loaded, " + b.points + " points")
            if (keep && !store.demoOn) Poe2.setPref("planner", JSON.stringify({ code: code }))
            if (!store.tree || store.tree.version !== b.treeVersion) store.loadTree()
            if (store.shown) store.heat(store.heatStat)
            store.fitCraft()
        }, fail)
    }
    function forget() {
        if (!demoOn) Poe2.setPref("planner", JSON.stringify({}))
        build = null
        power = null
        nodeInfo = null
        if (craft) craft.fits = null
    }
    function loadTree() {
        engine("tree").then(function (t) { store.tree = t }, fail)
    }

    /// The heatmap for one stat (FullDPS, Life, EnergyShield, TotalEHP).
    function heat(stat) {
        if (!build) return
        heatStat = stat
        heatBusy = true
        heatDone = 0
        engine("power", { stat: stat, depth: heatDepth }, function (p) { store.heatDone = p.done || 0 }).then(function (p) {
            store.heatBusy = false
            store.power = p
        }, function (e) { store.heatBusy = false; store.fail(e) })
    }

    property int hoverId: -1
    property Timer hoverTimer: Timer {
        interval: 160
        onTriggered: {
            const id = store.hoverId
            if (id < 0 || !store.build) return
            store.engine("node", { id: id }).then(function (n) { if (store.hoverId === n.id) store.nodeInfo = n }, function () { })
        }
    }
    /// The hovered node (-1: none); its change comes a moment later.
    function hover(id) {
        if (id === hoverId) return
        hoverId = id
        nodeInfo = null
        if (id >= 0) hoverTimer.restart(); else hoverTimer.stop()
    }

    function copyCode(done) {
        engine("code").then(function (c) { done(c.code) }, fail)
    }

    // --------------------------------------------------- fits build (craft)

    /// A stat of the build's summary.
    function stat(key) {
        if (!build) return 0
        for (let i = 0; i < build.stats.length; i++) if (build.stats[i].key === key) return build.stats[i].value
        return 0
    }

    readonly property string craftItem: craft && craft.item ? craft.itemText : ""
    onCraftItemChanged: fitCraft()

    /// What each open mod group of the crafting helper's item would bring:
    /// the engine puts the item with the group's best reachable tier (at the
    /// middle of its range) in its slot; the gains go to the helper's `fits`.
    function fitCraft() {
        if (!craft) return
        if (!build || !craft.item || !craft.pool || !craft.itemText) { craft.fits = null; return }
        const keys = []
        const groupOf = {}
        const groups = craft.pool.groups
        // Groups already on the item cannot roll again.
        const has = {}
        const rows = craft.st ? craft.st.rows : []
        for (let r = 0; r < rows.length; r++) if (rows[r].status === "has") has[rows[r].key] = true
        for (let i = 0; i < groups.length; i++) {
            const g = groups[i]
            if (g.reach === 0 || has[g.key]) continue
            const id = g.tiers[g.top - 1].id
            keys.push(id)
            groupOf[id] = g.key
        }
        if (keys.length === 0) { craft.fits = null; return }
        const asked = craft.itemText
        engine("fit", { cls: craft.item.cls || "", item: asked, mods: keys }).then(function (r) {
            if (!store.craft || store.craft.itemText !== asked) return
            store.craft.fits = r.slot ? store.fits(r.mods, groupOf) : null
        }, function (e) { Companion.log("poe2", "planner: fit failed: " + e.message) })
    }

    function signed(n, digits) {
        const v = digits ? Math.round(n * Math.pow(10, digits)) / Math.pow(10, digits) : Math.round(n)
        return (v > 0 ? "+" : "") + v
    }

    /// The engine's gains per mod as the crafting helper's `fits`: a score
    /// (the gain in DPS and effective HP, relative to the build, against
    /// the best group) and a short text.
    function fits(mods, groupOf) {
        const baseDps = Math.max(1, build.dps)
        const baseEhp = Math.max(1, stat("TotalEHP"))
        const raw = {}
        let best = 0
        for (const id in mods) {
            const d = mods[id]
            const off = (d.dps || 0) / baseDps
            const def = (d.TotalEHP || 0) / baseEhp
            const value = Math.max(0, off) + Math.max(0, def)
            if (value < 0.001) continue
            const parts = []
            if ((d.dps || 0) > 0) parts.push(signed(off * 100, 1) + "% DPS")
            if ((d.Life || 0) > 0) parts.push(signed(d.Life) + " Life")
            if ((d.EnergyShield || 0) > 0) parts.push(signed(d.EnergyShield) + " ES")
            if ((d.TotalEHP || 0) > 0) parts.push(signed(def * 100, 1) + "% EHP")
            const res = [["FireResist", "fire"], ["ColdResist", "cold"], ["LightningResist", "lightning"], ["ChaosResist", "chaos"]]
            for (let r = 0; r < res.length; r++) if ((d[res[r][0]] || 0) > 0) parts.push(signed(d[res[r][0]]) + "% " + res[r][1] + " res")
            raw[groupOf[id]] = { value: value, why: parts.slice(0, 3).join(", ") }
            best = Math.max(best, value)
        }
        const out = {}
        // Only what brings at least a twentieth of the best group.
        for (const key in raw) {
            const score = best > 0 ? raw[key].value / best : 0
            if (score >= 0.05) out[key] = { score: score, why: "Your build: " + raw[key].why }
        }
        return out
    }

    // GC_DEMO=planner: the test build in the planner; plannerfit: the same
    // build kept, the planner shut (with craft: the crafting helper's fits).
    Component.onCompleted: if (demoOn) {
        demoCode = Poe2.engineDemoCode()
        shown = demo.split(",").indexOf("planner") >= 0
    }
}
