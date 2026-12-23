import QtQuick
import GameCompanion
import "referencekit.js" as RK

// The PoE 2 Reference window's brain (MN, 2026-12-23): what each abyssal
// lord can offer at the Well of Souls, how to instil an amulet, and what a
// rune is worth. The data is read when the window first opens
// (data/poe2/reference.json, and the crafting helper's craft.json); prices
// come from the price check's kit (poe.ninja, only while a page needs
// them); the gains for the build from the planner's engine.
QtObject {
    id: store
    property bool on: false
    property string demo: ""
    readonly property bool demoOn: demo.indexOf("reference") >= 0
    property bool shown: false
    /// "wells", "instilling" or "runes".
    property string tab: demo.indexOf("instilling") >= 0 ? "instilling" : demo.indexOf("runes") >= 0 ? "runes" : "wells"
    property var craft: null
    property var price: null
    property var planner: null

    property var data: null
    property string error: ""
    /// The engine may run for the build's gains (the planner's kept build).
    readonly property bool needsEngine: shown && (tab === "wells" || (tab === "instilling" && bestFor))
    readonly property bool hasBuild: !!(planner && planner.enabled && planner.hasKept)

    function load() {
        if (!data) {
            const text = Poe2.dataFile("reference.json")
            if (!text) { error = "The reference data is missing (reference.json)."; return false }
            try { data = JSON.parse(text) } catch (e) { error = "The reference data could not be read."; return false }
        }
        if (craft && !craft.data) craft.load()
        return true
    }
    onShownChanged: if (shown && load()) showTab()
    onTabChanged: if (shown) showTab()
    function showTab() {
        if (tab === "wells") {
            // The item copied last tells which class is meant.
            const c = craft ? RK.classOf(craft.lastCopy) : ""
            if (c && !picked && classes.indexOf(c) >= 0) cls = c
            if (price && !icons[RK.LORDS[0].omen]) addIcons(RK.LORDS.map(function (l) { return l.omen }))
            askWells()
        } else needPrices()
        if (tab === "instilling" && bestFor) askBest()
    }

    // ---------------------------------------------------- the Well of Souls
    property string cls: "Ring"
    /// A class was picked by hand (a copy no longer changes it).
    property bool picked: false
    readonly property var classes: craft && craft.data ? RK.classes(craft.data) : []
    readonly property var lords: craft && craft.data ? RK.wells(craft.data, cls) : []
    /// Each mod's gain on the worn piece: { id: delta }, or null.
    property var gains: null
    /// What is worn there ("" when nothing), for the note.
    property string worn: ""
    property string gainsFor: ""
    function pick(c) { cls = c; picked = true; askWells() }
    readonly property bool engineReady: !!(planner && planner.build && planner.engineState === "ready")
    onEngineReadyChanged: if (engineReady && shown) { askWells(); if (bestFor) askBest() }
    function askWells() {
        gains = null
        worn = ""
        gainsFor = ""
        if (!engineReady || tab !== "wells" || cls === "Jewel") return
        const asked = cls
        const lines = []
        for (let l = 0; l < lords.length; l++) for (let m = 0; m < lords[l].mods.length; m++) lines.push({ id: lords[l].mods[m].id, x: lords[l].mods[m].lines })
        planner.engine("lines", { cls: RK.gameClass(asked), lines: lines }).then(function (r) {
            if (store.cls !== asked) return
            store.gainsFor = asked
            store.worn = r.slot ? (r.worn || "your item") : ""
            store.gains = r.slot ? r.gains : null
        }, function () { })
    }
    /// A mod's gain in a few words, "" when it brings nothing that counts.
    function gainText(id) {
        const d = gains ? gains[id] : null
        if (!d) return ""
        const c = planner.changes(d, 2)
        const up = c.filter(function (x) { return x.up })
        return up.length ? up[0].text : ""
    }
    function gainScore(id) { return gains && gains[id] && planner && planner.build ? RK.score(gains[id], planner.build.dps, planner.stat("TotalEHP")) : 0 }

    // --------------------------------------------------------- instilling
    property string query: demo.indexOf("instilling") >= 0 ? "speed" : ""
    /// The emotions picked as owned (numbers in data.emotions, may repeat).
    property var own: []
    property bool bestFor: false
    /// The gain in percent per passive's name, or null until asked.
    property var best: null
    property var bestDelta: ({})
    property real bestDone: 0
    property bool bestBusy: false
    property string chosen: ""
    function toggleOwn(i) {
        const o = own.slice()
        const at = o.indexOf(i)
        if (at >= 0) o.splice(at, 1); else if (o.length < 3) o.push(i)
        own = o
    }
    // Passives remembered with the star (MN, 2026-12-23), by name, in the
    // order they were marked; kept in the settings.
    readonly property var prefs: { try { return JSON.parse(Poe2.prefs) } catch (e) { return {} } }
    property var kept: demoOn ? ["Patient Barrier", "Overzealous"] : prefs.instills || []
    property bool onlyKept: false
    function keep(name) {
        const k = kept.slice()
        const at = k.indexOf(name)
        if (at >= 0) k.splice(at, 1); else k.push(name)
        kept = k
        if (k.length === 0) onlyKept = false
        if (!demoOn) Poe2.setPref("instills", JSON.stringify(k))
    }
    /// The remembered ones as the data knows them.
    readonly property var keptList: data ? kept.map(function (name) { return data.notables.filter(function (n) { return n.n === name })[0] }).filter(function (n) { return !!n }) : []
    readonly property var found: {
        if (!data) return { total: 0, list: [] }
        const all = RK.notables(data, query, own, bestFor && best ? best : null, onlyKept ? 1000 : 60)
        if (!onlyKept) return all
        const list = all.list.filter(function (n) { return kept.indexOf(n.n) >= 0 })
        return { total: list.length, list: list }
    }
    readonly property var picking: {
        const l = found.list
        for (let i = 0; i < l.length; i++) if (l[i].n === chosen) return l[i]
        // A remembered one the list does not show just now.
        const k = data ? data.notables : []
        if (kept.indexOf(chosen) >= 0) for (let i = 0; i < k.length; i++) if (k[i].n === chosen) return { n: k[i].n, x: k[i].x, e: k[i].e, gain: 0, at: i }
        return l.length ? l[0] : null
    }
    function setBest(on) { bestFor = on; if (on) askBest() }
    /// Each passive tried in the build (a few seconds in the engine).
    function askBest() {
        if (!engineReady || !data || bestBusy) return
        bestBusy = true
        bestDone = 0
        best = null
        const names = data.notables.map(function (n) { return n.n })
        const build = planner.source + "/" + planner.build.dps
        planner.engine("anoint", { names: names }, function (p) { store.bestDone = p.done || 0 }).then(function (r) {
            store.bestBusy = false
            if (!store.planner.build) return
            const out = {}, deltas = {}
            const list = r.list || []
            const ehp = store.planner.stat("TotalEHP")
            for (let i = 0; i < list.length; i++) { out[list[i].n] = RK.score(list[i].delta, store.planner.build.dps, ehp); deltas[list[i].n] = list[i].delta }
            store.bestDelta = deltas
            store.best = out
            Companion.log("poe2", "reference: " + list.length + " passives tried for the build")
        }, function () { store.bestBusy = false })
    }

    // -------------------------------------------------------- the prices
    /// name → { divine, exalted, chaos, icon, … } of poe.ninja, or null.
    property var prices: null
    property string pricesError: ""
    property bool pricesOff: false
    property string pricesFor: ""
    property var icons: ({})
    readonly property var types: tab === "runes" ? ["Runes", "SoulCores", "Idols"] : ["Delirium"]
    function needPrices() {
        if (!price) return
        const asked = tab
        // The pictures of the emotions, also when poe.ninja is switched off.
        if (asked === "instilling" && data && !icons["Liquid Envy"]) addIcons(data.emotions)
        price.market(types).then(function (t) {
            store.pricesOff = !!(t && t.off)
            store.pricesError = t && t.error ? t.error : ""
            if (!t || !t.list) return
            const p = Object.assign({}, store.prices || {})
            for (let i = 0; i < t.list.length; i++) p[t.list[i].name] = t.list[i]
            store.prices = p
        }, function () { })
    }
    function addIcons(names) {
        price.kit("icons", [names]).then(function (m) {
            if (m) store.icons = Object.assign({}, store.icons, m)
        }, function () { })
    }
    function icon(name) { return prices && prices[name] && prices[name].icon ? prices[name].icon : icons[name] || "" }

    // -------------------------------------------------------------- runes
    property string runeQuery: demo.indexOf("runes") >= 0 ? "seske, vision, founda" : ""
    readonly property var offered: craft && craft.data ? RK.runes(craft.data, runeQuery, prices, 40) : ({ total: 0, list: [] })

    /// A price in divines as text parts for Money: { amount, currency }.
    function money(div) {
        const any = prices ? prices[Object.keys(prices)[0]] : null
        const ex = any && any.divine > 0 ? any.exalted / any.divine : 0
        if (div >= 1 || !(ex > 0)) return { amount: div, currency: "divine" }
        return { amount: div * ex, currency: "exalted" }
    }

    Component.onCompleted: if (demoOn) Qt.callLater(function () { store.shown = true })
}
