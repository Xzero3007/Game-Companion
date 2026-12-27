import QtQuick
import GameCompanion
import "verdict.js" as Verdict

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
    /// GC_DEMO=planner,own-builds: the planner's window as it really runs
    /// (it writes to $GC_POB_BUILDS), for checks of rename and update.
    readonly property bool demoOn: demo.indexOf("planner") >= 0 && demo.indexOf("own-builds") < 0
    /// The planner's window shows.
    property bool shown: false
    /// The crafting helper (its item and mod pool; "fits build" goes to its `fits`).
    property var craft: null

    /// The engine: "" (not running), "starting", "ready".
    property string engineState: ""
    property bool busy: false
    property string error: ""
    /// What the planner shows: "character" (gear and skills), "tree",
    /// "stronger" (what to do next), "builds".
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
    /// "" (as it starts): the tree without it.
    property string heatStat: ""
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
    property bool demoTake: false
    property bool demoNew: false
    property bool demoPick: false
    property bool demoPicked: false
    property bool demoStronger: false
    property bool demoOffers: false
    property bool demoAdviser: false
    property bool demoTies: false
    property bool demoTry: false
    property bool demoConfig: false
    property bool demoSets: false
    property bool demoItemText: false
    property bool demoEdit: false
    /// The planner plugin is switched on.
    property bool enabled: true
    readonly property bool hasKept: !!(kept.file || kept.code)
    /// Whether something needs the engine now.
    readonly property bool wanted: shown || (craft !== null && craft.shown && hasKept) || (hasKept && (judging || warm || asking || reading))
    /// Another PoE 2 window needs the kept build's numbers (the Reference
    /// window, an uncut gem, reading the worn gear).
    property bool asking: false

    // ------------------------------- the price check's "wear it or sell it"

    /// The item the price check shows (`price.wearText`) is compared with
    /// what the kept build wears; the engine stays ten minutes after the
    /// last one, so the next item is answered at once.
    readonly property string judgeText: enabled && price && price.wearText ? price.wearText : ""
    readonly property bool judging: judgeText !== "" || gemAsked !== null
    property bool warm: false
    property Timer cooling: Timer { interval: 600000; onTriggered: store.warm = false }
    onJudgingChanged: if (judging) { cooling.stop(); warm = true } else cooling.restart()
    /// verdict.js's answer with the changes as texts, or null; `judged` once
    /// the engine has answered, `wornNow` after "Wear in planner".
    property var verdict: null
    property bool judged: false
    property bool wornNow: false
    /// An uncut gem in the price check: which skill it raises, and by how
    /// much (verdict.js's `gem`; null until the engine answered).
    readonly property string uncutText: enabled && price && price.shown && price.verdicts && /^Uncut /m.test(price.checkedText) ? price.checkedText : ""
    readonly property var gemAsked: { const g = Verdict.uncutGem(uncutText); return g && g.kind !== "support" ? g : null }
    property var gemVerdict: null
    property bool gemUsed: false
    onGemAskedChanged: { gemVerdict = null; gemUsed = false; judgeGem() }
    function judgeGem() {
        if (!gemAsked || !build || engineState !== "ready" || gemUsed) return
        const asked = uncutText
        engine("uncut", { kind: gemAsked.kind, level: gemAsked.level }).then(function (r) {
            if (store.uncutText !== asked || !store.build) return
            const v = Verdict.gem(r, store.build.dps, store.stat("TotalEHP"))
            if (v && v.best) v.best.changes = store.changes(v.best.delta, 4)
            store.gemVerdict = v
        }, function (e) { Companion.log("poe2", "planner: uncut gem failed: " + e.message) })
    }
    /// The gem raised in the planner's build (undone there).
    function useGem() {
        if (!build || !gemVerdict || !gemVerdict.best || busy || gemUsed) return
        busy = true
        gemUsed = true
        engine("setgem", { group: gemVerdict.best.group, index: gemVerdict.best.index, level: gemVerdict.level }).then(edited, function (e) { store.gemUsed = false; store.fail(e) })
    }

    // --------------------------------------------- reading the worn gear

    /// "Read my gear" (MN, 2026-12-23): each worn item copied in the game
    /// goes into the kept build's slot; nothing is searched meanwhile.
    property bool reading: demo.indexOf("gear") >= 0
    /// slot → the item's name; `gearSkipped` slot → true.
    property var gearRead: ({})
    property var gearSkipped: ({})
    /// The slot clicked in the list: the next item goes there if it fits.
    property string gearWant: ""
    property string gearError: ""
    property var gearQueue: []
    readonly property string gearNext: {
        if (gearWant) return gearWant
        for (let i = 0; i < Verdict.GEAR.length; i++) { const s = Verdict.GEAR[i][0]; if (!gearRead[s] && !gearSkipped[s]) return s }
        return ""
    }
    readonly property var gearSlots: Verdict.GEAR.map(function (g) { return { slot: g[0], label: g[1] } })
    readonly property int gearCount: Object.keys(gearRead).length
    function startReading() {
        gearRead = ({}); gearSkipped = ({}); gearWant = ""; gearError = ""; gearQueue = []
        reading = true
        shown = false
    }
    function stopReading() { reading = false; shown = true }
    function skipGear() { const s = Object.assign({}, gearSkipped); if (gearNext) s[gearNext] = true; gearSkipped = s; gearWant = "" }
    function readGear(text) {
        const slot = Verdict.gearSlot(text, gearRead, gearWant)
        if (!slot) { gearError = "That is not something you wear."; return }
        gearError = ""
        gearWant = ""
        const r = Object.assign({}, gearRead); r[slot] = Verdict.gearName(text) || "read"; gearRead = r
        gearQueue = gearQueue.concat([{ slot: slot, text: String(text).slice(0, 8000) }])
        wearNext()
    }
    /// One after the other: each piece worn before the next is.
    function wearNext() {
        if (!gearQueue.length || !build || busy || engineState !== "ready") return
        const g = gearQueue[0]
        gearQueue = gearQueue.slice(1)
        busy = true
        engine("wear", { slot: g.slot, item: g.text, replace: true }).then(function (b) { store.edited(b); store.wearNext() }, function (e) {
            store.busy = false
            const r = Object.assign({}, store.gearRead); delete r[g.slot]; store.gearRead = r
            store.gearError = String(e.message || e)
            store.wearNext()
        })
    }
    onJudgeTextChanged: { verdict = null; judged = false; wornNow = false; judge() }
    function judge() {
        if (!judging || !build || engineState !== "ready" || wornNow) return
        const asked = judgeText
        engine("compare", { item: asked }).then(function (r) {
            if (store.judgeText !== asked || !store.build) return
            const v = r.build ? Verdict.judge(r.slots, store.build.dps, store.stat("TotalEHP"), store.price.view ? store.price.view.needs : 0, store.build.level) : null
            if (v) v.changes = store.changes(v.delta, 6)
            store.verdict = v
            store.judged = true
        }, function (e) { if (store.judgeText === asked) store.judged = true })
    }
    /// The judged item put on in the planner's build (undone there).
    function wearJudged() {
        if (!build || !verdict || busy || wornNow) return
        busy = true
        wornNow = true
        engine("wear", { slot: verdict.slot, item: judgeText }).then(edited, function (e) { store.wornNow = false; store.fail(e) })
    }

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
                store.configWorthBusy = false
                store.build = null
                store.power = null
                store.gear = null
                store.skills = null
                store.copy = null
                store.plan = null
                store.planBusy = false
                store.offers = ({})
                store.mechanics = null
                store.idea = null
                store.ideaBusy = false
                store.trials = ({})
                store.config = null
                store.about = null
                store.itemEdit = null
                store.judged = true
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
                // A kept build that is gone from the folder (removed by
                // hand) is no error: the builds show, as on a first start.
                // The person's own character opens first (MN, 2026-12-24:
                // "es ist nicht mehr mein eigener als Standard"); another
                // build stays open only until the planner closes.
                const has = function (f) { return !!f && !!store.builds && store.builds.builds.some(function (b) { return b.file === f }) }
                const mine = store.demoOn ? "" : String(store.prefs.plannerMine || "")
                const file = has(mine) ? mine : store.kept.file ? String(store.kept.file) : ""
                const there = has(file)
                if (there) store.loadFile(file, false)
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
    onShownChanged: if (shown) showConfig()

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
        gear = null
        skills = null
        // Attribute points give what most of the build's already give.
        const count = {}
        let most = ""
        for (const id in (b.attrs || {})) {
            const a = b.attrs[id]
            count[a] = (count[a] || 0) + 1
            if (!most || count[a] > count[most]) most = a
        }
        if (most) attribute = most
        picking = null
        gemList = null
        plan = null
        planStale = false
        offers = ({})
        mechanics = null
        idea = null
        ideaStale = false
        trials = ({})
        config = null
        configStale = false
        gearMath = null
        itemEdit = null
        if (!b.sets || treeSet > b.sets.count) treeSet = 0
        about = null
        aboutStale = true
        engine("profile", { profile: profile }).then(function (a) { store.about = a; store.aboutStale = false }, function (e) { Companion.log("poe2", "planner: about failed: " + e.message) })
        Companion.log("poe2", "planner: build loaded, " + b.points + " points" + (file ? ", from the planner's folder" : ", from a code"))
        if (tab === "builds" && !demoBuilds) tab = "character"
        // GC_DEMO=planner-take: Eldritch Battery taken with its way, once.
        if (demoTake) { demoTake = false; take(57513) }
        // GC_DEMO=planner-stronger: worked out at once.
        if (demoStronger) { demoStronger = false; workOut() }
        // GC_DEMO=planner-sets: a point taken for weapon set II, once.
        if (demoSets) { demoSets = false; setTool("spend", 2); take(60230) }
        // GC_DEMO=planner-itemtext: the main hand's text open, once.
        if (demoItemText) { demoItemText = false; editItem("Weapon 1", "Main hand") }
        showAdviser()
        showConfig()
        showGearMath()
        details()
        showTree()
        fitCraft()
        compareCopy()
        judge()
        judgeGem()
        wearNext()
    }
    /// Takes a PoB code in: loaded, then kept in the planner's folder under
    /// `name` (or its class and level) and opened from there.
    function load(code, name, done) {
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
                if (done) done(kept.file)
            }, function (e) { store.loaded(b, ""); store.fail(e) })
        }, fail)
    }
    /// The person's builds of a class, what the list knows of them: `mine`
    /// first, never `not` (the followed one).
    function ofClass(cls, mine, not) {
        const list = (builds ? builds.builds : []).filter(function (b) { return b.class === cls && b.file !== not })
        list.sort(function (a, b) { return (b.file === mine) - (a.file === mine) || (b.file === store.source) - (a.file === store.source) })
        return list
    }
    /// A newer copy of a build kept here (the person's character, copied
    /// again on poe.ninja) takes its place: same name, and what was said
    /// about it, its locks, pins and CONFIG stay (MN, 2026-12-24: an update
    /// made a second build).
    /// An update that looks like another build (MN, 2026-12-24: a code of
    /// another character copied by mistake went over his own): { code,
    /// file, notMine, same (share of points alike, 0 to 100) } until the
    /// person says "Update anyway" or lets it be.
    property var renewDoubt: null
    function renewAnyway() { const d = renewDoubt; renewDoubt = null; if (d) renew(d.code, d.file, d.notMine, true) }
    function renew(code, file, notMine, sure) {
        code = String(code || "").trim()
        file = file || source
        if (!code || !file || demoOn || busy) return
        renewDoubt = null
        if (!sure) {
            // First compared with what the file holds: the points they share.
            busy = true
            error = ""
            Promise.all([engine("look", { text: code }), engine("peek", { file: file })]).then(function (both) {
                store.busy = false
                const ids = function (list) { const out = {}; (list || []).forEach(function (n) { out[n.id] = true }); return out }
                const a = ids(both[0].plan.nodes), b = ids(both[1].nodes)
                const na = Object.keys(a).length, nb = Object.keys(b).length
                let same = 0
                for (const id in a) if (b[id]) same++
                const share = Math.max(na, nb) > 0 ? Math.round(100 * same / Math.max(na, nb)) : 100
                if (share >= 60) { store.renew(code, file, notMine, true); return }
                store.renewDoubt = { code: code, file: file, notMine: !!notMine, same: share, level: both[0].plan.level, was: both[1].level }
            }, function (e) { store.busy = false; store.fail(e) })
            return
        }
        const was = source, known = (builds ? builds.builds : []).filter(function (b) { return b.file === file })[0]
        busy = true
        error = ""
        engine("load", { code: code, keep: file }).then(function (b) {
            if (known && known.class && b.class !== known.class) {
                // Not that character: nothing is written, the open one comes back.
                const say = "That code is a " + b.class + ", \"" + compactName(file) + "\" is a " + known.class + ": nothing was changed. \"Add as a new build\" keeps it beside."
                if (!was) { store.busy = false; store.error = say; return }
                store.engine("load", { file: was }).then(function (o) { store.loaded(o, was); store.error = say }, store.fail)
                return
            }
            store.engine("save", { name: file, replace: true, before: true }).then(function (k) {
                store.lastRenew = k.before ? { file: file, code: k.before, from: known && known.level ? known.level : 0, to: b.level } : null
                Poe2.setPref("planner", JSON.stringify({ file: file }))
                // The person's character is fixed (MN, 2026-12-24: it moved
                // to another build while comparing): an update marks it only
                // when none is marked yet; else only "Make this my
                // character" changes it.
                if (!notMine && !store.prefs.plannerMine) Poe2.setPref("plannerMine", JSON.stringify(file))
                store.loaded(b, file)
                store.listBuilds(null)
                store.renewed(file)
            }, function (e) { store.loaded(b, ""); store.fail(e) })
        }, function (e) {
            store.fail(e)
            if (was) store.engine("load", { file: was }).then(function (o) { store.loaded(o, was); store.fail(e) }, function () { })
        })
    }
    /// The last update: { file, code (what was there before), from, to
    /// (levels) }, until it is put back, dismissed or the app ends.
    property var lastRenew: null
    /// The wrong build was copied: the one before the update comes back.
    function putBack() {
        const l = lastRenew
        if (!l || demoOn || busy) return
        busy = true
        error = ""
        engine("load", { code: l.code }).then(function (b) {
            store.engine("save", { name: l.file, replace: true }).then(function () {
                store.lastRenew = null
                store.loaded(b, l.file)
                store.listBuilds(null)
                store.renewed(l.file)
            }, store.fail)
        }, fail)
    }
    /// A build's file was written anew, or has another name now.
    signal renewed(string file)
    signal renamed(string from, string to)
    function compactName(file) { return String(file).split("/").pop() }
    /// Another name for a build; what is kept with it goes along.
    function rename(file, name) {
        name = String(name || "").trim()
        if (!file || !name || demoOn || name === compactName(file)) return
        error = ""
        engine("rename", { file: file, name: name }).then(function (k) {
            const to = k.file, p = store.prefs
            const keyed = ["plannerProfile", "plannerLocked", "plannerPins", "plannerOver", "plannerPages"]
            for (let i = 0; i < keyed.length; i++) {
                const all = p[keyed[i]]
                if (!all || all[file] === undefined) continue
                const moved = Object.assign({}, all)
                moved[to] = moved[file]
                delete moved[file]
                Poe2.setPref(keyed[i], JSON.stringify(moved))
            }
            if (p.plannerMine === file) Poe2.setPref("plannerMine", JSON.stringify(to))
            if (p.planner && p.planner.file === file) Poe2.setPref("planner", JSON.stringify({ file: to }))
            if (store.source === file) store.source = to
            if (store.lastRenew && store.lastRenew.file === file) store.lastRenew = Object.assign({}, store.lastRenew, { file: to })
            store.renamed(file, to)
            store.listBuilds(null)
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
    /// The gear (with what each piece is worth) and the skill groups: asked
    /// when the character tab shows them (`detailsStale` until then).
    property bool detailsStale: false
    function details() {
        if (!build) return
        if (tab !== "character" && tab !== "compare" && gear && skills) { detailsStale = true; return }
        detailsStale = false
        engine("items").then(function (g) { store.gear = g }, fail)
        engine("skills").then(function (k) {
            store.skills = k
            // GC_DEMO=planner-main: the third group as the main skill, once.
            if (store.demoMain) { store.demoMain = false; store.setMain(3) }
            // GC_DEMO=planner-pick: the supports for the first skill, once.
            if (store.demoPick && !store.demoPicked && k.groups.length > 0) { store.demoPicked = true; store.pick(true, 1, k.groups[0].label) }
        }, fail)
    }
    /// The tree's shape and the heatmap, once their tab shows.
    function showTree() {
        if (!build || !shown || tab !== "tree") return
        if (!tree || tree.version !== build.treeVersion) loadTree()
        askTreeArt()
        if (heatStat && !power && !heatBusy) heat(heatStat)
    }
    /// The gear and skills, for another tab that shows them.
    function needDetails() { if (build && (detailsStale || !gear || !skills)) { detailsStale = false; engine("items").then(function (g) { store.gear = g }, fail); engine("skills").then(function (k) { store.skills = k }, fail) } }
    /// Taken over from another build (COMPARE): a support into a skill, a
    /// skill with its supports, a piece of gear.
    function takeOver(fn, args) { if (!build || busy) return; error = ""; busy = true; engine(fn, args).then(edited, fail) }
    function addSupport(group, gem) { takeOver("addgem", { group: group, gem: gem }) }
    function takeSkill(skill) { takeOver("addskill", { gem: skill.id, level: skill.level, supports: skill.supports.map(function (g) { return g.id }) }) }
    function wearOther(slot, text) { takeOver("wear", { slot: slot, item: text }) }
    /// The tree's shape and pictures, for another tab's pictures of it.
    function needTree() {
        if (!build) return
        if (!tree || tree.version !== build.treeVersion) loadTree()
        askTreeArt()
    }
    onTabChanged: {
        if (tab === "tree") { showTree(); pinLater.restart() }
        else if (tab === "stronger" && plan) needTree()
        else if (tab === "builds" && engineState === "ready") listBuilds(null)
        else if ((tab === "character" || tab === "compare") && detailsStale) { details(); compareCopy() }
        else if (tab === "adviser") showAdviser()
        else if (tab === "config") showConfig()
        else if (tab === "mine") { needTree(); needDetails() }
        else if (tab === "gearmath") showGearMath()
        askAbout()
    }
    /// The build changed here (points, class, level, skills, items, an
    /// undo): kept at once, and every number that shows is asked anew.
    function edited(b) {
        busy = false
        build = b
        nodeInfo = null
        saveNow()
        details()
        fitCraft()
        compareCopy()
        judge()
        gearMathStale = true
        showGearMath()
        heatLater.restart()
        pinLater.restart()
        if (hoverId >= 0) hoverTimer.restart()
        askHeld()
        if (picking) askGems()
        if (plan) planStale = true
        // The adviser's list and map are of the build as it was.
        mechanics = null
        if (idea) ideaStale = true
        showAdviser()
        // The settings that matter follow the build (a new skill has its own).
        if (b.config) { const c = b.config; delete b.config; configStale = false; gotConfig(c) }
        else { configStale = true; showConfig() }
        aboutStale = true
        aboutLater.restart()
        if (!b.sets || treeSet > b.sets.count) treeSet = 0
    }
    // ------------------------------------------------- changing the tree

    /// What the attribute points on the way to a point give.
    property string attribute: "Strength"
    readonly property var attributeNames: ["Strength", "Dexterity", "Intelligence"]
    /// The heatmap follows a change a moment later, so several clicks in a
    /// row are not held up by it.
    property Timer heatLater: Timer {
        interval: 700
        onTriggered: {
            if (!store.build) return
            if (store.shown && store.tab === "tree" && store.heatStat) store.heat(store.heatStat)
            else store.power = null
        }
    }
    /// A click on a point: taken with the way to it, or given back with
    /// what hangs on it.
    function take(id) {
        if (!build || id < 0) return
        error = ""
        engine("take", { id: id, attribute: attribute, set: treeSet }).then(edited, fail)
    }
    /// What a click in the tree does: "look" pins the point (nothing is
    /// spent), "spend" takes it or gives it back, for `treeSet` (MN,
    /// 2026-12-24: first look and pin, spend only after choosing to).
    property string treeTool: demo.indexOf("tree-spend") >= 0 ? "spend" : "look"
    function setTool(tool, set) { treeTool = tool; treeSet = set || 0 }
    /// The points pinned in this build's tree, and what each needs and
    /// brings: id -> the engine's `node`.
    readonly property var pins: demoOn ? demoPins : (prefs.plannerPins || {})[source] || []
    property var demoPins: []
    property var pinInfo: ({})
    property int pinRound: 0
    function togglePin(id) {
        if (!build || id < 0) return
        keepPins(pins.indexOf(id) >= 0 ? pins.filter(function (x) { return x !== id }) : pins.concat([id]).slice(-12))
    }
    function keepPins(list) {
        if (demoOn) { demoPins = list; return }
        const all = Object.assign({}, prefs.plannerPins || {})
        if (list.length > 0) all[source] = list; else delete all[source]
        Poe2.setPref("plannerPins", JSON.stringify(all))
    }
    readonly property string pinKey: pins.join() + "|" + source + "|" + treeSet
    onPinKeyChanged: pinLater.restart()
    property Timer pinLater: Timer { interval: 250; onTriggered: store.askPins() }
    /// One after the other, only while the tree shows.
    function askPins() {
        const round = ++pinRound, list = pins.slice()
        if (!build || !shown || tab !== "tree") return
        const got = {}
        const next = function () {
            if (round !== store.pinRound) return
            const id = list.shift()
            if (id === undefined) { store.pinInfo = got; return }
            store.engine("node", { id: id, set: store.treeSet }).then(function (n) { got[id] = n; next() }, function () { next() })
        }
        next()
    }
    /// What a click in the tree takes: 0 a point for the whole character,
    /// else a point that counts only while that weapon set is held.
    property int treeSet: 0
    onTreeSetChanged: { if (hoverId >= 0) { nodeInfo = null; hoverTimer.restart() } askHeld() }
    /// Another choice for a taken passive that has several.
    function setVariant(id, option) {
        if (!build) return
        error = ""
        engine("variant", { id: id, option: option }).then(edited, fail)
    }
    /// A taken attribute point gives the next attribute.
    function switchAttribute(id) {
        const now = build && build.attrs ? build.attrs[id] : ""
        if (!now) return
        attribute = attributeNames[(attributeNames.indexOf(now) + 1) % attributeNames.length]
        error = ""
        engine("attribute", { id: id, attribute: attribute }).then(edited, fail)
    }
    /// One step back in what was changed here, or forward again.
    function undo(again) {
        if (!build) return
        // Skill groups may move: the picker would point at another one.
        closePick()
        error = ""
        engine("undo", { redo: !!again }).then(edited, fail)
    }
    function setLevel(level) {
        level = Math.max(1, Math.min(100, Math.round(Number(level) || 1)))
        if (!build || level === build.level) return
        error = ""
        engine("level", { level: level }).then(edited, fail)
    }
    /// The classes of the tree with their ascendancies (asked once shown).
    property var classes: null
    function askClasses() {
        engine("classes").then(function (c) { store.classes = c.classes }, fail)
    }
    /// Another class or ascendancy; points the class cannot reach go back.
    function setClass(name, ascendancy) {
        if (!build) return
        error = ""
        engine("class", { class: name, ascendancy: ascendancy || "" }).then(function (b) {
            store.edited(b)
            store.askClasses()
        }, fail)
    }
    /// A new character without points, gear or skills, kept under `name`.
    function create(name, cls, ascendancy, level) {
        busy = true
        error = ""
        engine("new", { class: cls, ascendancy: ascendancy || "", level: level || 1 }).then(function (b) {
            if (store.demoOn) { store.loaded(b, ""); return }
            const as = String(name || "").trim() || ((b.ascendancy || b.class) + " level " + b.level)
            store.engine("save", { name: as, replace: false }).then(function (kept) {
                Poe2.setPref("planner", JSON.stringify({ file: kept.file }))
                store.loaded(b, kept.file)
                store.listBuilds(null)
            }, function (e) { store.loaded(b, ""); store.fail(e) })
        }, fail)
    }
    /// The open build once more under another name, opened: to try
    /// something without losing the build.
    function duplicate() {
        if (!build || !source || demoOn) return
        engine("save", { name: source.split("/").pop() + " copy", replace: false }).then(function (kept) {
            Poe2.setPref("planner", JSON.stringify({ file: kept.file }))
            store.source = kept.file
            store.listBuilds(null)
        }, fail)
    }

    /// Another skill group as the main skill.
    function setMain(group) {
        if (!build || busy) return
        busy = true
        engine("main", { group: group }).then(edited, fail)
    }
    // ----------------------------------------------- changing the skills

    /// The gem picker: { support, group, label } while it is open; `group`
    /// is the skill group a support goes into (0: a new skill).
    property var picking: null
    /// What the picker lists: { gems, total, priced } (the engine's `gems`).
    property var gemList: null
    property bool gemBusy: false
    property string gemText: ""
    /// Typing asks a moment later, not with every letter.
    property Timer gemTimer: Timer { interval: 250; onTriggered: store.askGems() }
    function pick(support, group, label) {
        picking = { support: support, group: group, label: label }
        gemText = ""
        gemList = null
        askGems()
    }
    function closePick() {
        picking = null
        gemList = null
        gemTimer.stop()
    }
    function searchGems(text) {
        gemText = text
        gemTimer.restart()
    }
    function askGems() {
        if (!build || !picking) return
        const asked = picking, text = gemText
        gemBusy = true
        // Supports for a skill come with what each adds, the best first.
        engine("gems", { text: text, support: asked.support, group: asked.group, price: asked.support && asked.group > 0, most: 60 }).then(function (r) {
            if (store.picking !== asked || store.gemText !== text) return
            store.gemBusy = false
            store.gemList = r
        }, function (e) { store.gemBusy = false; store.fail(e) })
    }
    /// The picked gem into the picker's group, or as a new skill.
    function addGem(id) {
        if (!build || !picking) return
        const asked = picking
        error = ""
        engine("addgem", { group: asked.group, gem: id }).then(function (b) {
            // A skill is picked once; supports can follow one another.
            if (!asked.support) store.closePick()
            store.edited(b)
        }, fail)
    }
    function dropGem(group, index) {
        if (!build) return
        // Groups may move up: the picker would point at another one.
        closePick()
        error = ""
        engine("dropgem", { group: group, index: index }).then(edited, fail)
    }
    function setGemLevel(group, index, level) {
        if (!build || level < 1 || level > 40) return
        error = ""
        engine("setgem", { group: group, index: index, level: level }).then(edited, fail)
    }
    function setGemQuality(group, index, quality) {
        if (!build || quality < 0 || quality > 23) return
        error = ""
        engine("setgem", { group: group, index: index, quality: quality }).then(edited, fail)
    }
    /// The weapon set a skill is used in (0: every set).
    function setGroupSet(group, set) {
        if (!build) return
        error = ""
        engine("setgroup", { group: group, set: set }).then(edited, fail)
    }
    function dropGroup(group) {
        if (!build) return
        closePick()
        error = ""
        engine("dropgroup", { group: group }).then(edited, fail)
    }

    /// Takes off what a slot holds (the item stays in no list: copy it in
    /// the game again to put it back).
    function takeOff(slot) {
        if (!build) return
        error = ""
        engine("unwear", { slot: slot }).then(edited, fail)
    }
    /// Puts the copied item on, in one of the slots it was compared in.
    function wear(slot) {
        if (!build || !lastCopy || busy) return
        busy = true
        engine("wear", { slot: slot, item: lastCopy }).then(function (b) {
            store.dropCopy()
            store.edited(b)
        }, fail)
    }

    /// The weapon set that is held: its weapons show and count.
    function holdSet(set) {
        if (!build || !build.sets || set === build.sets.active) return
        error = ""
        engine("weaponset", { set: set }).then(edited, fail)
    }
    /// An item's text open for changing (or an empty slot's, for pasting
    /// one in): { slot, label, text }.
    property var itemEdit: null
    function editItem(slot, label) {
        if (!build) return
        closePick()
        error = ""
        engine("itemtext", { slot: slot }).then(function (r) { store.itemEdit = { slot: slot, label: label, text: r.text } }, fail)
    }
    function closeItemEdit() {
        itemEdit = null
    }
    /// The changed (or pasted) text worn in the open slot, in place of
    /// what was there.
    function wearText(text) {
        if (!build || !itemEdit || busy) return
        error = ""
        busy = true
        engine("wear", { slot: itemEdit.slot, item: String(text).slice(0, 8000), replace: true }).then(function (b) {
            store.itemEdit = null
            store.edited(b)
        }, fail)
    }

    // ---------------------------------------------------------- the config

    /// Path of Building's settings that matter for this build (the
    /// engine's `config`), asked when the CONFIG tab shows; `configStale`
    /// once the build changed while another tab showed.
    property var config: null
    property bool configStale: false
    property string configSection: ""
    function gotConfig(c) {
        config = c
        const names = c.sections.map(function (x) { return x.name })
        if (names.indexOf(configSection) < 0) configSection = names.indexOf("When In Combat") >= 0 ? "When In Combat" : names.length > 0 ? names[0] : ""
        priceConfig()
    }
    /// What each switch of the open section brings: var -> delta (`config-
    /// worth`), null while it is worked out.
    property var configWorth: null
    property bool configWorthBusy: false
    property bool configWorthAgain: false
    onConfigSectionChanged: priceConfig()
    function priceConfig() {
        configWorth = null
        if (!build || !config || tab !== "config" || !configSection) return
        if (configWorthBusy) { configWorthAgain = true; return }
        configWorthBusy = true
        const asked = configSection
        const done = function () {
            store.configWorthBusy = false
            const again = store.configWorthAgain
            store.configWorthAgain = false
            if (again) store.priceConfig()
            return !again
        }
        engine("configworth", { section: asked }).then(function (w) { if (done() && w.section === store.configSection) store.configWorth = w.worth }, function () { done() })
    }
    function showConfig() {
        if (!build || !shown || tab !== "config") return
        if (config && !configStale) return
        configStale = false
        engine("config").then(function (c) {
            store.gotConfig(c)
            // GC_DEMO=planner-config: the enemy is shocked, once.
            if (store.demoConfig) { store.demoConfig = false; store.setConfig("conditionEnemyShocked", true) }
        }, fail)
    }
    // ------------------------------------------------------- GEAR MATH

    /// What the game counts on the gear but does not show (the engine's
    /// `gearmath`, src/pob_gear.lua): each mod's tags, a jewel's Affinities,
    /// other counts of items, what each catalyst does; with the last copied
    /// item. Asked when the tab shows; `gearMathStale` once the build changed.
    property var gearMath: null
    property bool gearMathStale: false
    property bool gearMathBusy: false
    /// The catalysts (the engine's `catalysts`): [{ name, jewel, kind, tags }].
    property var catalystList: null
    function showGearMath() {
        if (!build || !shown || tab !== "gearmath") return
        if (!catalystList) engine("catalysts").then(function (c) { store.catalystList = c.catalysts }, fail)
        needCatalystPrices()
        if (gearMath && !gearMathStale && gearMath.copiedText === lastCopy) return
        gearMathStale = false
        gearMathBusy = true
        const asked = lastCopy
        const got = function (g, why) {
            if (store.lastCopy !== asked) return
            store.gearMathBusy = false
            g.copiedText = asked
            g.copiedError = why || ""
            store.gearMath = g
        }
        engine("gearmath", { item: asked }).then(function (g) { got(g, "") }, function (e) {
            // A copy that is no item (a currency, a gem): the gear without it.
            if (!asked) { store.gearMathBusy = false; store.fail(e); return }
            store.engine("gearmath", {}).then(function (g) { got(g, String(e && e.message || e)) }, function (e2) { store.gearMathBusy = false; store.fail(e2) })
        })
    }
    /// The session store (poe.ninja's currency rates: their league and
    /// divine-to-exalted).
    property var rates: null
    /// poe.ninja's prices of the catalysts (its exchange overview "Breach"),
    /// asked while GEAR MATH shows, kept 30 minutes: { league, at, byName: { name: ex } }.
    property var catalystPrices: null
    property bool catalystAsking: false
    property real catalystFailedAt: 0
    readonly property int catalystRequest: 79000
    function needCatalystPrices() {
        if (demoOn || !rates || rates.ninjaOn === false || catalystAsking) return
        const r = rates.rates
        if (!r) { rates.needRates(); return }
        const now = Date.now()
        if (catalystPrices && catalystPrices.league === r.league && now - catalystPrices.at < 30 * 60000) return
        if (now - catalystFailedAt < 4 * 60000) return
        catalystAsking = true
        Poe2.request(catalystRequest, "GET", "https://poe.ninja/poe2/api/economy/exchange/current/overview?league=" + encodeURIComponent(r.league) + "&type=Breach", "")
    }
    property Connections catalystAnswers: Connections {
        target: Poe2
        function onAnswered(id, status, headers, body) {
            if (id !== store.catalystRequest) return
            store.catalystAsking = false
            try {
                if (status !== 200) throw new Error(status ? "answered " + status : body)
                const d = JSON.parse(body)
                const r = store.rates.rates
                const perDiv = Number(((d && d.core) || {}).rates ? d.core.rates.exalted : 0) || r.exalted
                const names = {}
                const items = (d && d.items) || []
                for (let i = 0; i < items.length; i++) if (items[i] && items[i].id) names[items[i].id] = String(items[i].name || "")
                const byName = {}
                let n = 0
                const lines = (d && d.lines) || []
                for (let i = 0; i < lines.length; i++) {
                    const l = lines[i]
                    if (!l || !names[l.id] || typeof l.primaryValue !== "number") continue
                    byName[names[l.id]] = l.primaryValue * perDiv
                    n++
                }
                if (n === 0) throw new Error("no prices")
                store.catalystPrices = { league: r.league, at: Date.now(), byName: byName }
            } catch (e) {
                store.catalystFailedAt = Date.now()
                Companion.log("poe2", "planner: poe.ninja catalysts: " + (e && e.message || e))
            }
        }
    }
    property Connections ratesCame: Connections {
        target: store.rates
        ignoreUnknownSignals: true
        function onRatesChanged() { if (store.tab === "gearmath" && store.shown) store.needCatalystPrices() }
    }
    /// A catalyst's price in exalted orbs (the demo's made-up ones), or -1.
    function catalystPrice(name) {
        if (demoOn) return ({ "Tul's Catalyst": 1.2, "Esh's Catalyst": 1.1, "Xoph's Catalyst": 0.9, "Sibilant Catalyst": 2.4, "Carapace Catalyst": 1.6, "Adaptive Catalyst": 0.8, "Reaver Catalyst": 0.7 })[name] || 0.5
        const p = catalystPrices && catalystPrices.byName[name]
        return typeof p === "number" ? p : -1
    }

    // -------------------------------------------- MY BUILD: what it is

    /// What the engine read out of the build (its skill, damage, crits,
    /// flasks, ailments, points that do nothing: src/pob_judge.lua), or null.
    property var about: null
    /// What the person said about the open build, kept with it: { fight,
    /// moves, hit, crit, mana, life, damage, ailments, infusions, curses }.
    readonly property var profile: demoOn ? demoProfile : (prefs.plannerProfile || {})[source] || {}
    property var demoProfile: ({})
    /// One answer (nothing: as the planner found it). Tooltips, CONFIG and
    /// the marked points follow at once.
    function say(key, value) {
        const p = Object.assign({}, profile)
        if (value === undefined) delete p[key]; else p[key] = value
        if (demoOn) demoProfile = p
        else {
            const all = Object.assign({}, prefs.plannerProfile || {})
            if (Object.keys(p).length > 0) all[source] = p; else delete all[source]
            Poe2.setPref("plannerProfile", JSON.stringify(all))
        }
        tellProfile(p)
    }
    function tellProfile(p) {
        if (!build) return
        engine("profile", { profile: p }).then(function (a) { store.about = a }, fail)
        nodeInfo = null
        configStale = true
        showConfig()
    }
    /// Read anew a moment after a change, while a tab shows it.
    property Timer aboutLater: Timer { interval: 500; onTriggered: store.askAbout() }
    property bool aboutStale: true
    function askAbout() {
        if (!build || !aboutStale || ["mine", "tree", "compare"].indexOf(tab) < 0) return
        aboutStale = false
        engine("about").then(function (a) { store.about = a }, function (e) { Companion.log("poe2", "planner: about failed: " + e.message) })
    }
    /// The open section's switches the planner would turn on, not on yet.
    readonly property var advised: {
        const out = []
        const sections = config ? config.sections : []
        for (let i = 0; i < sections.length; i++) if (sections[i].name === configSection) sections[i].options.forEach(function (o) { if (o.advice && o.advice.says === "on" && o.value !== true) out.push(o["var"]) })
        return out
    }
    function followAdvice() {
        if (!build || advised.length === 0) return
        error = ""
        engine("setconfig", { on: advised }).then(edited, fail)
    }

    /// One setting: true or false, a number (nothing: Path of Building's
    /// usual value), or a choice by its place in the list.
    function setConfig(name, value) {
        if (!build) return
        error = ""
        engine("setconfig", { "var": name, value: value }).then(edited, fail)
    }
    /// A section back to how Path of Building starts it.
    function resetConfig(section) {
        if (!build) return
        error = ""
        engine("setconfig", { reset: true, section: section }).then(edited, fail)
    }

    // --------------------------------------------------- getting stronger

    /// The price check's store: its kit sends the trade search (one set of
    /// rate limits for both) and knows the league.
    property var price: null
    /// What stronger means: "damage", "defence" (PoB's effective hit pool)
    /// or "both".
    property string goal: "both"
    /// How many passive points a rebuild of the tree may give back.
    property int respec: 10
    /// What it may change, and what must stay as it is.
    property bool mayTree: true
    property bool mayGems: true
    property bool mayGear: true
    property bool keepNotables: false
    property bool keepResists: true
    /// Points of the tree the person locked for this build (a right click).
    readonly property var lockedPoints: demoOn ? demoLocked : (prefs.plannerLocked || {})[source] || []
    property var demoLocked: []
    function toggleLock(id) {
        if (!build || build.alloc.indexOf(id) < 0) return
        const list = lockedPoints.indexOf(id) >= 0 ? lockedPoints.filter(function (x) { return x !== id }) : lockedPoints.concat([id])
        if (demoOn) { demoLocked = list; return }
        const all = Object.assign({}, prefs.plannerLocked || {})
        if (list.length > 0) all[source] = list; else delete all[source]
        Poe2.setPref("plannerLocked", JSON.stringify(all))
    }
    /// What was worked out: { goal, tree (the engine's `retree`), skills
    /// (`resupport`), slots: [`slotmods`] }; `planStale` once the build
    /// changed after it.
    property var plan: null
    property bool planStale: false
    property bool planBusy: false
    property string planStep: ""
    property real planDone: 0
    /// The trade site's offers per slot, asked only on a click:
    /// { [slot]: { busy, error, total, link, offers } }.
    property var offers: ({})
    readonly property var wornSlots: ["Weapon 1", "Weapon 2", "Helmet", "Body Armour", "Gloves", "Boots", "Amulet", "Ring 1", "Ring 2", "Belt"]

    /// Works out what would make the build stronger: a better tree with the
    /// same points, the best support for each skill, and the mods that
    /// would bring most in each slot. Every number is PoB's; nothing is
    /// changed and nothing is sent.
    function workOut() {
        if (!build || planBusy) return
        const asked = goal
        const out = { goal: asked, respec: respec, tree: null, skills: null, slots: [] }
        planBusy = true
        planStale = false
        planDone = 0
        planStep = "The tree"
        error = ""
        offers = ({})
        function stop(e) { store.planBusy = false; store.fail(e) }
        const tree = mayTree ? engine("retree", { goal: asked, points: respec, attribute: attribute, keep: lockedPoints, notables: keepNotables, resists: keepResists }, function (p) { store.planDone = p.done || 0 }) : Promise.resolve(null)
        const gems = mayGems, gear = mayGear
        tree.then(function (t) {
            out.tree = t
            store.plan = Object.assign({}, out)
            store.planStep = "The skills"
            store.planDone = 0
            return gems ? store.engine("resupport", {}, function (p) { store.planDone = p.done || 0 }) : null
        }).then(function (k) {
            out.skills = k
            store.plan = Object.assign({}, out)
            const slots = gear ? store.wornSlots.slice() : []
            const status = store.price && store.price.prefs.listingType ? store.price.prefs.listingType : "securable"
            function next() {
                if (slots.length === 0) {
                    store.planBusy = false
                    store.planStep = ""
                    // GC_DEMO=planner-offers: the helmet's offers, once.
                    if (store.demoOffers) { store.demoOffers = false; store.findOffers("Helmet") }
                    return
                }
                const slot = slots.shift()
                store.planStep = "The gear"
                store.planDone = (store.wornSlots.length - slots.length - 1) / store.wornSlots.length * 100
                store.engine("slotmods", { slot: slot, goal: asked, status: status }).then(function (m) {
                    if (m.worn) { out.slots = out.slots.concat([m]); store.plan = Object.assign({}, out) }
                    next()
                }, function () { next() })
            }
            next()
        }).then(null, stop)
    }
    /// Makes the worked-out tree the build's tree (one step to undo).
    function applyTree() {
        if (!build || !plan || !plan.tree) return
        error = ""
        engine("applytree").then(function (b) {
            const p = Object.assign({}, store.plan)
            p.tree = null
            store.plan = p
            store.edited(b)
        }, fail)
    }
    /// A proposed support into its skill: in a free socket, or in place of
    /// the support at `index`.
    function applySupport(group, gem, index) {
        if (!build || !plan) return
        closePick()
        error = ""
        engine("swapgem", { group: group, gem: gem, index: index || 0 }).then(function (b) {
            const p = Object.assign({}, store.plan)
            if (p.skills) p.skills = { groups: p.skills.groups.map(function (g) { return g.group === group ? Object.assign({}, g, { idea: null }) : g }) }
            store.plan = p
            store.edited(b)
        }, fail)
    }
    function slotPlan(slot) {
        const list = plan ? plan.slots : []
        for (let i = 0; i < list.length; i++) if (list[i].slot === slot) return list[i]
        return null
    }
    function setOffers(slot, value) {
        const all = Object.assign({}, offers)
        all[slot] = value
        offers = all
    }
    /// Asks the trade site for pieces with the slot's best mods (PoB's
    /// weighted search) and tries each in the build. Only on a click: this
    /// is the one thing here that is sent (MN, 2026-12-13).
    function findOffers(slot) {
        const m = slotPlan(slot)
        if (!build || !m || !m.query || !price) return
        if (offers[slot] && offers[slot].busy) return
        const asked = goal
        setOffers(slot, { busy: true, error: "", total: 0, link: "", offers: [] })
        function failed(text) { store.setOffers(slot, { busy: false, error: text, total: 0, link: "", offers: [] }) }
        function search(league) {
            store.price.kit("plannerOffers", [m.query, league, 20]).then(function (r) {
                if (!r || r.error) { failed(r && r.error ? r.error : "The trade site gave no answer"); return }
                store.engine("offers", { slot: slot, goal: asked, bodies: r.bodies }).then(function (o) {
                    const priceOf = {}
                    for (let i = 0; i < r.prices.length; i++) priceOf[r.prices[i].id] = r.prices[i]
                    const list = o.offers.map(function (x) {
                        const p = priceOf[x.id] || {}
                        return Object.assign({}, x, { div: typeof p.div === "number" ? p.div : -1, online: p.online === true })
                    })
                    store.setOffers(slot, { busy: false, error: "", total: r.total, link: r.link, read: o.read, offers: list })
                }, function (e) { failed(String(e.message || e)) })
            }, function (e) { failed(e.message === "gone" ? "The price check stopped: try again" : String(e.message || e)) })
        }
        if (price.league) search(price.league)
        else price.kit("leagues", [""]).then(function (l) {
            if (l && l.selected) { Poe2.setPref("league", JSON.stringify(l.selected)); search(l.selected) }
            else failed("The trade site gave no leagues")
        }, function (e) { failed(String(e.message || e)) })
    }
    /// The trade site's page of a slot's search, in the person's browser
    /// (only on a click).
    function openOffers(slot) {
        const o = offers[slot]
        if (!o || !o.link) return
        if (!Poe2.openTrade(o.link)) error = "The trade site could not be opened"
    }
    /// Puts an offered piece on in the planner, to see the build with it
    /// (nothing is bought; undo takes it off again).
    function wearOffer(slot, text) {
        if (!build || busy) return
        busy = true
        engine("wear", { slot: slot, item: text }).then(edited, fail)
    }

    /// The heatmap for one stat (FullDPS, Life, EnergyShield, TotalEHP).
    // --------------------------------------------------------- the adviser

    /// The game's mechanics by name with what of the build touches each
    /// (the engine's `mechanics`), asked when the ADVISER tab shows.
    property var mechanics: null
    /// The open map (the engine's `idea`); `ideaStale` once the build
    /// changed after it while another tab showed.
    property var idea: null
    property bool ideaBusy: false
    property real ideaDone: 0
    property bool ideaStale: false
    /// Passives of other ascendancies in the map too.
    property bool ideaOthers: false
    /// The skills tried in the build, by gem: { busy, done, error, result
    /// (the engine's `tryskill`) }.
    property var trials: ({})

    /// The ADVISER tab shows: its list, and the open map anew if the build
    /// changed since.
    function showAdviser() {
        if (!build || !shown || tab !== "adviser") return
        if (!mechanics) engine("mechanics").then(function (m) { store.mechanics = m }, fail)
        if (idea && ideaStale && !ideaBusy) askIdea(idea.id, idea.id ? "" : idea.name)
        // GC_DEMO=planner-adviser: the map of Shades; planner-ties: of
        // Stealth; planner-try: of Elemental Infusions, with Snap tried.
        else if (!idea && demoAdviser) { demoAdviser = false; askIdea(demoTry ? "infusion" : demoTies ? "stealth" : "shade", "") }
    }
    /// A mechanic's map by its id, or any word's.
    function askIdea(id, word) {
        if (!build || ideaBusy) return
        ideaBusy = true
        ideaDone = 0
        error = ""
        engine("idea", { id: id, word: word, others: ideaOthers }, function (p) { store.ideaDone = p.done || 0 }).then(function (r) {
            store.ideaBusy = false
            store.ideaStale = false
            store.trials = ({})
            store.idea = r
            if (store.demoTry) { store.demoTry = false; store.trySkill("Metadata/Items/Gems/SkillGemSnap") }
        }, function (e) { store.ideaBusy = false; store.fail(e) })
    }
    function showOthers(on) {
        ideaOthers = on
        if (idea) askIdea(idea.id, idea.id ? "" : idea.name)
    }
    function setTrial(gem, value) {
        const t = Object.assign({}, trials)
        t[gem] = value
        trials = t
    }
    /// A skill of the map tried in the build: nothing of the build changes.
    function trySkill(gem) {
        if (!build || !idea) return
        const asked = idea
        setTrial(gem, { busy: true, done: 0, error: "", result: trials[gem] ? trials[gem].result : null })
        engine("tryskill", { gem: gem, id: asked.id, word: asked.id ? "" : asked.name }, function (p) {
            const now = store.trials[gem]
            if (store.idea === asked && now && now.busy) store.setTrial(gem, { busy: true, done: p.done || 0, error: "", result: now.result })
        }).then(function (r) {
            if (store.idea === asked) store.setTrial(gem, { busy: false, done: 100, error: "", result: r })
        }, function (e) {
            const text = String(e && e.message ? e.message : e)
            if (store.idea === asked) store.setTrial(gem, { busy: false, done: 0, error: text === "gone" ? "" : text, result: null })
        })
    }
    /// A tried skill into the build with the supports found for it (one
    /// step to undo).
    function putIn(tried) {
        if (!build) return
        error = ""
        engine("addskill", { gem: tried.gem, level: tried.level, supports: tried.supports.map(function (s) { return s.gem }) }).then(function (b) { store.edited(b) }, fail)
    }
    /// The character and the open map as plain text, then `done(text)`.
    function copyBrief(done) {
        if (!build) return
        engine("brief", idea ? { id: idea.id, word: idea.id ? "" : idea.name } : {}).then(function (r) { done(r.text) }, fail)
    }

    /// What each free point would bring in `stat`, shown in the tree ("" or
    /// the shown one again: off). The answer before goes at once; while one
    /// is worked out only the last wish is kept.
    property bool heatAgain: false
    function heat(stat) {
        if (!build) return
        heatStat = stat
        power = null
        if (!stat) return
        if (heatBusy) { heatAgain = true; return }
        heatBusy = true
        heatDone = 0
        const depth = heatDepth
        const ready = function () {
            store.heatBusy = false
            if (!store.heatAgain) return true
            store.heatAgain = false
            store.heat(store.heatStat)
            return false
        }
        engine("power", { stat: stat, depth: depth }, function (p) { if (!store.heatAgain) store.heatDone = p.done || 0 }).then(function (p) {
            if (ready() && store.heatStat === stat && store.heatDepth === depth) store.power = p
        }, function (e) { if (ready()) store.fail(e) })
    }

    // ------------------------------------------------ searching the tree

    /// Every word must be in the point's name or lines; "quoted words" stay
    /// together. Keystones and notables first, each from the tree's middle outwards.
    property string treeSearch: ""
    property int treeFoundAt: -1
    readonly property var treeFound: {
        const text = treeSearch.trim().toLowerCase()
        if (text.length < 2 || !tree || !build) return []
        const words = (text.match(/"[^"]+"|[^\s"]+/g) || []).map(function (w) { return w.replace(/"/g, "") })
        const taken = {}
        for (let i = 0; i < build.alloc.length; i++) taken[build.alloc[i]] = true
        const list = []
        for (let i = 0; i < tree.nodes.length; i++) {
            const n = tree.nodes[i]
            if (n.kind === "ClassStart" || n.kind === "AscendClassStart" || (n.asc !== "" && n.asc !== build.ascendancy)) continue
            const all = (n.name + "\n" + n.sd.join("\n")).toLowerCase()
            if (words.every(function (w) { return all.indexOf(w) >= 0 })) list.push({ id: n.id, name: n.name, sd: n.sd, kind: n.kind, taken: taken[n.id] === true, far: Math.hypot(n.x, n.y) })
        }
        const rank = { Keystone: 0, Notable: 1 }
        const of = function (n) { return rank[n.kind] === undefined ? 2 : rank[n.kind] }
        list.sort(function (a, b) { return of(a) - of(b) || a.far - b.far })
        return list
    }

    // ------------------------------------------------- the tree's pictures

    /// The game's icons and frames: [{ url, w, h }], null until they are kept.
    property var treeArt: null
    property bool treeArtAsked: false
    function gotTreeArt(text) { try { treeArt = text ? JSON.parse(text) : null } catch (e) { treeArt = null } }
    function askTreeArt() {
        if (treeArt || treeArtAsked) return
        treeArtAsked = true
        gotTreeArt(Poe2Files.treeArt())
    }
    property Connections treeArtAnswers: Connections {
        target: Poe2Files
        function onTreeArtReady(sheets) { store.gotTreeArt(sheets); store.treeArtAsked = !!sheets }
    }

    /// GC_DEMO: the point the tree starts hovered and centred on.
    property int demoHover: -1
    property int hoverId: -1
    property Timer hoverTimer: Timer {
        interval: 160
        onTriggered: {
            const id = store.hoverId
            if (id < 0 || !store.build) return
            store.engine("node", { id: id, set: store.treeSet }).then(function (n) { if (store.hoverId === n.id) store.nodeInfo = n }, function () { })
        }
    }
    /// The point whose window is pinned, and what the engine says of it:
    /// asked anew when the build or the weapon set changes.
    property int heldId: -1
    property var heldInfo: null
    function holdPoint(id) {
        heldId = id
        heldInfo = id >= 0 && nodeInfo && nodeInfo.id === id ? nodeInfo : null
        if (id >= 0 && !heldInfo) askHeld()
    }
    function askHeld() {
        const id = heldId
        if (id < 0 || !build) return
        engine("node", { id: id, set: treeSet }).then(function (n) { if (store.heldId === n.id) store.heldInfo = n }, function () { })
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
            if (store.reading) { store.readGear(text); return }
            if (!store.shown) return
            store.lastCopy = String(text).slice(0, 8000)
            store.compareCopy()
            store.showGearMath()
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

    /// A short brief of the build for the waystone checker (its "does not
    /// fit"): the stats it weighs and the gems' names, kept in the PoE 2
    /// choices when the build or its skills change. Not in the demos.
    function keepBrief() {
        if (demoOn || !build) return
        const stats = {}
        const list = build.stats || []
        for (let i = 0; i < list.length; i++) stats[list[i].key] = list[i].value
        const gems = []
        const groups = skills && skills.groups ? skills.groups : []
        for (let g = 0; g < groups.length; g++) {
            if (!groups[g].on) continue
            for (let k = 0; k < groups[g].gems.length; k++) if (groups[g].gems[k].on && gems.indexOf(groups[g].gems[k].name) < 0) gems.push(groups[g].gems[k].name)
        }
        const brief = { name: source.split("/").pop(), cls: build.class || "", ascendancy: build.ascendancy || "", stats: stats, gems: gems.slice(0, 60), penalty: build.penalty === undefined ? 60 : build.penalty }
        const text = JSON.stringify(brief)
        if (prefs.plannerBrief && JSON.stringify(prefs.plannerBrief) === text) return
        Poe2.setPref("plannerBrief", text)
    }
    onBuildChanged: Qt.callLater(keepBrief)
    onSkillsChanged: Qt.callLater(keepBrief)

    /// 1234567 as "1.23M".
    function brief_(v) {
        if (Math.abs(v) >= 1000000) return (Math.round(v / 10000) / 100) + "M"
        if (Math.abs(v) >= 10000) return (Math.round(v / 100) / 10) + "k"
        return String(Math.round(v))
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
    // Ring 2, planner-main makes the third skill the main one, planner-take
    // takes a keystone in the tree, planner-new opens "New character",
    // planner-mine opens MY BUILD, "over=<build>" lays one over the open
    // one (CompareStore; over-side beside it, "over-way=<build>" the way),
    // planner-pick the supports for the first skill, planner-stronger
    // works out what to do next, planner-offers also asks the helmet's
    // offers (the kit answers with made-up listings, no network),
    // planner-adviser opens the adviser's map of Shades, planner-ties that
    // of Stealth (with what ties in with the build), planner-try the map
    // of Elemental Infusions with Snap tried in the build, planner-config
    // the settings with the enemy shocked, planner-sets a point taken for
    // weapon set II in the tree, planner-itemtext the main hand's text
    // open for changing, planner-edit the gear and skills with their edit
    // buttons; plannerfit:
    // the test code kept as 0.8.101 did, the planner shut (with craft: the
    // crafting helper's fits).
    readonly property string demoGoldRing: "Item Class: Rings\nRarity: Rare\nSorrow Knuckle\nGold Ring\n--------\nQuality (Attack Modifiers): +20% (augmented)\n--------\nRequires: Level 60\n--------\nItem Level: 80\n--------\n15% increased Rarity of Items found (implicit)\n--------\n39% increased Lightning Damage (desecrated)\n39% increased Cold Damage\n18% increased Rarity of Items found\n+15% to all Elemental Resistances\nRecover 3% of maximum Mana on Kill\n16% increased Rarity of Items found\n"
    readonly property string demoRing: "Item Class: Rings\nRarity: Rare\nSkull Turn\nTopaz Ring\n--------\nRequires: Level 40\n--------\nItem Level: 75\n--------\n+30% to Lightning Resistance (implicit)\n--------\n+88 to maximum Life\n+31% to Fire Resistance\n30% increased Lightning Damage\n"
    Component.onCompleted: if (demo.indexOf("own-builds") >= 0) shown = true
    else if (demoOn) {
        const parts = demo.split(",")
        const open = parts.some(function (p) { return p === "planner" || (p.indexOf("planner-") === 0 && p !== "planner-verdict") })
        // price,gloves,planner-verdict: the price check beside the test character.
        demoKept = parts.indexOf("planner-math") >= 0 ? { file: "Gear math test" } : open || parts.indexOf("planner-verdict") >= 0 ? { file: "Stormweaver test" } : { code: Poe2.engineDemoCode() }
        if (parts.indexOf("planner-tree") >= 0) tab = "tree"
        if (parts.indexOf("planner-compare") >= 0) tab = "compare"
        if (parts.indexOf("planner-mine") >= 0) tab = "mine"
        // planner-math: GEAR MATH on MN's gear (tests/pob2-gear) with his
        // Gold Ring copied.
        // math-character: the same gear on CHARACTER (tiers, ranges, tags).
        if (parts.indexOf("planner-math") >= 0) { tab = parts.indexOf("math-character") >= 0 ? "character" : "gearmath"; lastCopy = demoGoldRing }
        demoWear = parts.indexOf("planner-wear") >= 0
        if (parts.indexOf("planner-copy") >= 0 || demoWear) lastCopy = demoRing
        demoMain = parts.indexOf("planner-main") >= 0
        demoTake = parts.indexOf("planner-take") >= 0
        if (demoTake) tab = "tree"
        demoPick = parts.indexOf("planner-pick") >= 0
        demoOffers = parts.indexOf("planner-offers") >= 0
        demoStronger = demoOffers || parts.indexOf("planner-stronger") >= 0
        if (demoStronger) tab = "stronger"
        demoTry = parts.indexOf("planner-try") >= 0
        demoTies = parts.indexOf("planner-ties") >= 0
        demoAdviser = demoTry || demoTies || parts.indexOf("planner-adviser") >= 0
        if (demoAdviser) tab = "adviser"
        demoConfig = parts.indexOf("planner-config") >= 0
        if (demoConfig) tab = "config"
        // "config-section=Enemy Stats" opens that section.
        for (let i = 0; i < parts.length; i++) if (parts[i].indexOf("config-section=") === 0) configSection = parts[i].slice(15)
        demoSets = parts.indexOf("planner-sets") >= 0
        if (demoSets) tab = "tree"
        // "tree-find=cold damage" searches the tree, "tree-best=EnergyShield"
        // shows its best next points, "tree-on=4295" hovers a point.
        for (let i = 0; i < parts.length; i++) {
            if (parts[i].indexOf("tree-find=") === 0) treeSearch = parts[i].slice(10)
            if (parts[i].indexOf("tree-best=") === 0) heatStat = parts[i].slice(10)
            if (parts[i].indexOf("tree-on=") === 0) demoHover = Number(parts[i].slice(8))
        }
        demoItemText = parts.indexOf("planner-itemtext") >= 0
        demoEdit = parts.indexOf("planner-edit") >= 0
        demoNew = parts.indexOf("planner-new") >= 0
        if (demoNew) { demoBuilds = true; tab = "builds" }
        if (parts.indexOf("planner-builds") >= 0 || parts.indexOf("planner-find") >= 0 || parts.indexOf("planner-follow") >= 0) { demoBuilds = true; tab = "builds" }
        shown = open
    }
}
