import QtQuick
import GameCompanion
import "waystonekit.js" as WK

// The PoE 2 waystone checker's brain (MN, 2026-12-20; plan
// poe2-waystones/plan.md in the project folder): the waystone mods
// (data/poe2/waystones.json from poe2db.tw, read when first needed), the
// mods the person wants and avoids, the search text for the stash, and a
// waystone copied in the game (Ctrl+C, nothing is sent to the game)
// checked against it. What does not fit the build comes from the build
// planner's brief (kept in settings.poe2 when the planner loads a build)
// or from the traits set by hand. The rules are in waystonekit.js.
QtObject {
    id: store
    /// Whether copies are read (PoE 2 runs, the plugin is on).
    property bool on: false
    property string demo: ""
    readonly property bool demoOn: demo.split(",").indexOf("waystones") >= 0
    property bool shown: false

    property var data: null
    property string error: ""

    // Kept in the PoE 2 choices as "waystones": { sel, presets: [{ name,
    // sel, traits }], traits, fromBuild, limit }.
    readonly property var prefs: { try { return JSON.parse(Poe2.prefs) } catch (e) { return {} } }
    readonly property var kept: demoOn ? demoKept : (prefs.waystones || {})
    property var demoKept: ({})
    readonly property var sel: WK.normal(kept.sel || ({ must: {}, should: {}, avoid: {}, corrupted: "any", min: {}, tierMin: 1, tierMax: 16 }))
    readonly property int limit: kept.limit > 0 ? kept.limit : WK.LIMIT
    readonly property var presets: kept.presets || []

    /// The build planner's brief: { name, cls, ascendancy, stats, gems } or null.
    readonly property var brief: demoOn ? demoBrief : (prefs.plannerBrief || null)
    readonly property var demoBrief: ({ name: "Stormweaver (demo)", cls: "Sorceress", ascendancy: "Stormweaver",
        stats: { Life: 1450, EnergyShield: 5200, Mana: 1900, CritChance: 14, LifeRegenRecovery: 0, FireResist: 75, ColdResist: 75, LightningResist: 75, ChaosResist: -8 },
        gems: ["Spark", "Orb of Storms", "Lightning Conduit", "Conductivity", "Frost Wall"] })
    /// The traits come from the planner's build (unless switched off) or from the person.
    readonly property bool fromBuild: !!brief && kept.fromBuild !== false
    readonly property var traits: fromBuild ? WK.traitsOf(brief) : (kept.traits || {})
    readonly property var advice: data ? WK.advice(data, traits, fromBuild && brief ? brief.stats : {}) : ({})
    readonly property var search: data ? WK.regex(data, sel, limit) : null
    /// What the search asks, in plain words.
    readonly property var said: data ? WK.describe(data, sel) : []

    /// The last waystone copied in the game (memory only) and its check.
    property var item: null
    readonly property var checked: data && item ? WK.check(data, sel, item, advice, limit) : null

    function load() {
        if (data) return true
        const text = Poe2.dataFile("waystones.json")
        if (!text) { error = "The waystone data is missing (waystones.json)."; return false }
        try { data = WK.prepare(JSON.parse(text)) } catch (e) { error = "The waystone data could not be read."; return false }
        Companion.log("poe2", "waystones: data loaded, " + data.mods.length + " mods")
        return true
    }

    function save(k) {
        if (demoOn) { demoKept = k; return }
        Poe2.setPref("waystones", JSON.stringify(k))
    }
    function change(fn) {
        const k = JSON.parse(JSON.stringify(kept))
        k.sel = JSON.parse(JSON.stringify(sel))
        fn(k)
        save(k)
    }

    /// The row's MUST, SHOULD and ✕ (MN, 2026-12-21: "ich muss einstellen
    /// können was must und was should ist"): each switches its own state.
    function setState(id, state) {
        change(function (k) {
            const s = k.sel
            const was = WK.stateOf(s, id)
            const lists = ["must", "should", "avoid"]
            for (let i = 0; i < lists.length; i++) { s[lists[i]] = s[lists[i]] || {}; delete s[lists[i]][id] }
            if (state && state !== was) s[state][id] = true
        })
    }
    function setSel(key, value) { change(function (k) { k.sel[key] = value }) }
    function setMin(key, value) { change(function (k) { k.sel.min = k.sel.min || {}; if (value > 0) k.sel.min[key] = value; else delete k.sel.min[key] }) }
    function setLimit(n) { change(function (k) { k.limit = Math.max(20, Math.min(1000, Math.round(n))) }) }
    function clear() { change(function (k) { k.sel = { must: {}, should: {}, avoid: {}, corrupted: "any", min: {}, tierMin: 1, tierMax: 16 } }) }
    /// Avoids every mod that does not fit the build ("bad"), keeping the rest.
    function avoidBad() {
        const bad = WK.badIds(advice)
        change(function (k) {
            k.sel.avoid = k.sel.avoid || {}
            k.sel.must = k.sel.must || {}
            k.sel.should = k.sel.should || {}
            for (const id in bad) { k.sel.avoid[id] = true; delete k.sel.must[id]; delete k.sel.should[id] }
        })
    }
    function setFromBuild(on) { change(function (k) { k.fromBuild = on }) }
    function setTrait(key, on) {
        change(function (k) {
            k.traits = k.traits || {}
            if (on) k.traits[key] = true
            else delete k.traits[key]
        })
    }

    /// The ready starts and the person's own presets.
    readonly property var starters: data ? WK.starters(data) : []
    function usePreset(p) {
        change(function (k) {
            k.sel = WK.normal(JSON.parse(JSON.stringify(p.sel)))
            if (p.traits && !store.fromBuild) k.traits = JSON.parse(JSON.stringify(p.traits))
        })
    }
    function savePreset(name) {
        name = String(name || "").trim().slice(0, 40)
        if (!name) return
        change(function (k) {
            const list = (k.presets || []).filter(function (p) { return p.name !== name })
            list.push({ name: name, sel: JSON.parse(JSON.stringify(k.sel)), traits: JSON.parse(JSON.stringify(store.traits)) })
            k.presets = list.slice(-12)
        })
    }
    function dropPreset(name) { change(function (k) { k.presets = (k.presets || []).filter(function (p) { return p.name !== name }) }) }

    /// A copy: a waystone goes into the checker.
    function read(text) {
        if (!load()) return false
        const w = WK.parseWaystone(text)
        if (!w) return false
        item = w
        Companion.log("poe2", "waystones: waystone read, " + w.lines.length + " mod lines")
        return true
    }
    /// Whether a copy is the checker's (a waystone while its window shows):
    /// the price check stays shut for it.
    function takes(text) { return on && shown && /^Item Class: Waystones/.test(String(text || "")) }

    property Connections copies: Connections {
        target: Poe2
        function onCopied(text) { if (store.on && store.shown) store.read(text) }
    }
    onShownChanged: if (shown) load()

    // GC_DEMO=waystones: the Stormweaver start and a copied waystone (EE2's sample).
    Component.onCompleted: if (demoOn) Qt.callLater(function () {
        store.shown = true
        if (!store.load()) return
        const p = store.starters[0]
        store.demoKept = { sel: JSON.parse(JSON.stringify(p.sel)) }
        store.setMin("pack", 20)
        store.setState(store.data.mods.filter(function (m) { return /Shocked Ground/.test(m.text) })[0].id, "must")
        store.setState(store.data.mods.filter(function (m) { return /Extra Cold/.test(m.text) })[0].id, "should")
        store.setState(store.data.mods.filter(function (m) { return /Monsters are Armoured/.test(m.text) })[0].id, "should")
        store.read("Item Class: Waystones\nRarity: Rare\nBlasted Control\nWaystone (Tier 16)\n--------\nRevives Available: 0 (augmented)\nPack Size: +20% (augmented)\nMagic Monsters: +30% (augmented)\nRare Monsters: +71% (augmented)\nWaystone Drop Chance: +90% (augmented)\nItem Rarity: +17% (augmented)\nMonster Effectiveness: +45% (augmented)\n--------\nItem Level: 79\n--------\n{ Prefix Modifier \"Painful\" (Tier: 1) }\n30(26-30)% increased Monster Damage\n{ Prefix Modifier \"Enduring\" (Tier: 1) }\nMonsters are Armoured\n{ Prefix Modifier \"Slowing\" (Tier: 1) }\nPlayers are periodically Cursed with Temporal Chains \u2014 Unscalable Value\n{ Suffix Modifier \"of the Unwavering\" (Tier: 1) }\nMonsters have 71(70-79)% increased Ailment Threshold\nMonsters have 72(70-79)% increased Stun Threshold\n{ Suffix Modifier \"of Drought\" (Tier: 1) }\nPlayers gain 33(35-30)% reduced Flask Charges\n--------\nCan be used in a Map Device, allowing you to enter a Map. Waystones can only be used once.\n")
    })
}
