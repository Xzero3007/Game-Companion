import QtQuick
import GameCompanion

// The PoE 2 build planner's brain (MN, 2026-12-12; plan
// poe2-planner/plan.md in the project folder): Path of Building
// Community's own engine runs in a child process (src/pob_engine.rs,
// src/pob_engine.lua) and computes every number; `engine(fn, args)` asks it
// and gives a promise. The planner stands alone (MN, 2026-12-12: Path of
// Building is to go, and no other program's folder is read): a build comes
// in once as a PoB code pasted by hand and is kept from then on in the
// planner's own folder (~/.local/share/game-companion/poe2/builds), where
// every change made here is saved. Which build is open is kept in the PoE 2
// choices, so the planner and the crafting helper's "fits build" find it
// again. The engine runs only while the planner shows or the crafting
// helper shows with a kept build; nothing opens a connection.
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
    /// What the planner shows: "character" (gear and skills), "tree", "builds".
    property string tab: "character"
    /// The loaded build (the engine's summary), or null.
    property var build: null
    /// The loaded build's name in the planner's folder ("": not kept).
    property string source: ""
    /// The planner's own builds: { dir, found, builds: [...] } or null.
    property var builds: null
    /// The gear ({ slots: [{ slot, label, item, without }] }) and the skill
    /// groups ({ main, groups }) of the build, or null.
    property var gear: null
    property var skills: null
    /// The last item copied in the game while the planner showed, and how
    /// it does against what is worn ({ item, slots: [{ label, worn, delta }] }).
    property string lastCopy: ""
    property var copy: null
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
    /// The open build: { file } (its name in the planner's folder); { code }
    /// is what 0.8.101 kept, taken into the folder when it is next loaded.
    readonly property var kept: demoOn ? demoKept : (prefs.planner || {})
    property var demoKept: ({})
    property bool demoBuilds: false
    property bool demoMain: false
    property bool demoWear: false
    readonly property bool hasKept: !!(kept.file || kept.code)
    /// Whether something needs the engine now.
    readonly property bool wanted: shown || (craft !== null && craft.shown && hasKept)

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
                store.gear = null
                store.skills = null
                store.copy = null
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
            store.listBuilds(function () {
                if (store.kept.file) store.loadFile(String(store.kept.file), false)
                else if (store.kept.code) store.load(String(store.kept.code), "")
                else store.tab = "builds"
            })
        }, function (e) { store.engineState = ""; store.fail(e) })
    }
    function stop() {
        if (engineState === "") return
        engineState = ""
        build = null
        power = null
        nodeInfo = null
        gear = null
        skills = null
        copy = null
        Poe2.engineStop()
    }
    onWantedChanged: if (wanted) start(); else stop()

    /// The planner's builds, read anew; then `done()`.
    function listBuilds(done) {
        engine("builds").then(function (list) {
            store.builds = list
            if (done) done()
        }, function (e) { store.fail(e); if (done) done() })
    }

    /// A build is in: its gear and skills are asked, the tree and heatmap
    /// when their tab shows.
    function loaded(b, file) {
        busy = false
        build = b
        source = file
        power = null
        nodeInfo = null
        Companion.log("poe2", "planner: build loaded, " + b.points + " points" + (file ? ", from the planner's folder" : ", from a code"))
        if (tab === "builds" && !demoBuilds) tab = "character"
        details()
        showTree()
        fitCraft()
        compareCopy()
    }
    /// Takes a PoB code in: loaded, then kept in the planner's folder under
    /// `name` (or its class and level) and opened from there.
    function load(code, name) {
        code = String(code || "").trim()
        if (!code) return
        busy = true
        error = ""
        engine("load", { code: code }).then(function (b) {
            if (store.demoOn) { store.loaded(b, ""); return }
            const as = String(name || "").trim() || ((b.ascendancy || b.class || "Build") + " level " + b.level)
            store.engine("save", { name: as, replace: false }).then(function (kept) {
                Poe2.setPref("planner", JSON.stringify({ file: kept.file }))
                store.loaded(b, kept.file)
                store.listBuilds(null)
            }, function (e) { store.loaded(b, ""); store.fail(e) })
        }, fail)
    }
    /// Saves the open build over itself (after a change made here).
    function saveNow() {
        if (!build || !source || demoOn) return
        engine("save", { name: source, replace: true }).then(function () { }, fail)
    }
    /// Loads a build from the planner's folder (its name in `builds`).
    function loadFile(file, keep) {
        if (!file) return
        busy = true
        error = ""
        engine("load", { file: file }).then(function (b) {
            if (keep && !store.demoOn) Poe2.setPref("planner", JSON.stringify({ file: file }))
            store.loaded(b, file)
        }, function (e) {
            store.fail(e)
            if (!store.build) store.tab = "builds"
        })
    }
    /// Removes a build from the planner's folder; the open one closes.
    function remove(file) {
        if (!file || demoOn) return
        engine("delete", { file: file }).then(function () {
            if (file === store.source) {
                Poe2.setPref("planner", JSON.stringify({}))
                store.build = null
                store.source = ""
                store.power = null
                store.nodeInfo = null
                store.gear = null
                store.skills = null
                store.copy = null
                if (store.craft) store.craft.fits = null
            }
            store.listBuilds(null)
        }, fail)
    }
    function loadTree() {
        engine("tree").then(function (t) { store.tree = t }, fail)
    }
    /// The gear (with what each piece is worth) and the skill groups.
    function details() {
        if (!build) return
        engine("items").then(function (g) { store.gear = g }, fail)
        engine("skills").then(function (k) {
            store.skills = k
            // GC_DEMO=planner-main: the third group as the main skill, once.
            if (store.demoMain) { store.demoMain = false; store.setMain(3) }
        }, fail)
    }
    /// The tree's shape and the heatmap, once their tab shows.
    function showTree() {
        if (!build || !shown || tab !== "tree") return
        if (!tree || tree.version !== build.treeVersion) loadTree()
        if (!power && !heatBusy) heat(heatStat)
    }
    onTabChanged: {
        if (tab === "tree") showTree()
        else if (tab === "builds" && engineState === "ready") listBuilds(null)
    }
    /// The build changed here: its numbers anew, and kept.
    function changed(b) {
        busy = false
        build = b
        power = null
        nodeInfo = null
        saveNow()
        details()
        showTree()
        fitCraft()
    }
    /// Another skill group as the main skill.
    function setMain(group) {
        if (!build || busy) return
        busy = true
        engine("main", { group: group }).then(function (b) {
            store.changed(b)
            store.compareCopy()
        }, fail)
    }
    /// Puts the copied item on, in one of the slots it was compared in.
    function wear(slot) {
        if (!build || !lastCopy || busy) return
        busy = true
        engine("wear", { slot: slot, item: lastCopy }).then(function (b) {
            store.dropCopy()
            store.changed(b)
        }, fail)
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

    // ------------------------------------------- a copied item against the worn

    property Connections copies: Connections {
        target: Poe2
        function onCopied(text) {
            if (!store.shown) return
            store.lastCopy = String(text).slice(0, 8000)
            store.compareCopy()
        }
    }
    function compareCopy() {
        if (!build || !lastCopy) { copy = null; return }
        const asked = lastCopy
        engine("compare", { item: asked }).then(function (r) {
            if (store.lastCopy !== asked) return
            store.copy = r.build && r.slots.length > 0 ? r : null
            // GC_DEMO=planner-wear: the copied ring put on as Ring 2, once.
            if (store.demoWear && store.copy) { store.demoWear = false; store.wear("Ring 2") }
        }, function (e) {
            // Not gear (a currency, a gem): nothing to compare.
            if (store.lastCopy === asked) store.copy = null
        })
    }
    function dropCopy() {
        lastCopy = ""
        copy = null
    }

    /// A change of the build's numbers (the engine's deltas) as short
    /// texts, the weightiest first: [{ text, up }].
    function changes(d, most) {
        if (!d || !build) return []
        const out = []
        function add(v, text) { out.push({ text: text, up: v > 0 }) }
        const baseDps = Math.max(1, build.dps)
        const baseEhp = Math.max(1, stat("TotalEHP"))
        const dps = d.dps || 0
        if (Math.abs(dps / baseDps) >= 0.0005) add(dps, signed(dps / baseDps * 100, 1) + "% DPS")
        const ehp = d.TotalEHP || 0
        if (Math.abs(ehp / baseEhp) >= 0.0005) add(ehp, signed(ehp / baseEhp * 100, 1) + "% EHP")
        const flat = [["Life", "Life"], ["EnergyShield", "ES"], ["Mana", "Mana"], ["Spirit", "Spirit"], ["Armour", "Armour"], ["Evasion", "Evasion"]]
        for (let i = 0; i < flat.length; i++) {
            const v = d[flat[i][0]] || 0
            if (Math.abs(v) >= 0.5) add(v, signed(v) + " " + flat[i][1])
        }
        const res = [["FireResist", "fire"], ["ColdResist", "cold"], ["LightningResist", "lightning"], ["ChaosResist", "chaos"]]
        for (let r = 0; r < res.length; r++) {
            const v = d[res[r][0]] || 0
            if (Math.abs(v) >= 0.5) add(v, signed(v) + "% " + res[r][1] + " res")
        }
        const attr = [["Str", "Str"], ["Dex", "Dex"], ["Int", "Int"]]
        for (let a = 0; a < attr.length; a++) {
            const v = d[attr[a][0]] || 0
            if (Math.abs(v) >= 0.5) add(v, signed(v) + " " + attr[a][1])
        }
        return most ? out.slice(0, most) : out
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

    // GC_DEMO=planner: the test character (tests/pob2-builds, the folder
    // the demo's engine uses as the planner's own; nothing is saved in a
    // demo) in the planner; planner-tree and planner-builds open those
    // tabs, planner-copy adds a copied ring, planner-wear puts it on as
    // Ring 2, planner-main makes the third skill the main one; plannerfit:
    // the test code kept as 0.8.101 did, the planner shut (with craft: the
    // crafting helper's fits).
    readonly property string demoRing: "Item Class: Rings\nRarity: Rare\nSkull Turn\nTopaz Ring\n--------\nRequires: Level 40\n--------\nItem Level: 75\n--------\n+30% to Lightning Resistance (implicit)\n--------\n+88 to maximum Life\n+31% to Fire Resistance\n30% increased Lightning Damage\n"
    Component.onCompleted: if (demoOn) {
        const parts = demo.split(",")
        const open = parts.some(function (p) { return p === "planner" || p.indexOf("planner-") === 0 })
        demoKept = open ? { file: "Stormweaver test" } : { code: Poe2.engineDemoCode() }
        if (parts.indexOf("planner-tree") >= 0) tab = "tree"
        demoWear = parts.indexOf("planner-wear") >= 0
        if (parts.indexOf("planner-copy") >= 0 || demoWear) lastCopy = demoRing
        demoMain = parts.indexOf("planner-main") >= 0
        if (parts.indexOf("planner-builds") >= 0) { demoBuilds = true; tab = "builds" }
        shown = open
    }
}
