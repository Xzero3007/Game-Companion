import QtQuick
import GameCompanion
import "craftkit.js" as CK

// The PoE 2 crafting helper's brain (MN, 2026-12-12; plan
// poe2-craft-plan.md in the project folder): while its window is open, an
// item copied in the game with Ctrl+Alt+C is read (nothing is sent to the
// game), its base's mod pool comes from Path of Building's data
// (data/poe2/craft.json, read when first needed), the mods the person
// clicks are kept per base, and the steps are priced from poe.ninja's
// exchange overview (the session tracker's rates; the price check's
// "poe.ninja prices" switch). The rules are in craftkit.js.
QtObject {
    id: store
    /// Whether copies are read (PoE 2 runs, the plugin is on).
    property bool on: false
    property string demo: ""
    readonly property bool demoOn: demo.indexOf("craft") >= 0
    /// The window shows.
    property bool shown: false
    /// The session tracker's store (its poe.ninja rates), or null.
    property var rates: null

    property var data: null
    property string error: ""
    property var item: null
    property var pool: null
    /// The item's text as copied (memory only; the build planner's fit asks with it later).
    property string itemText: ""
    /// When the item was copied (ms).
    property real copiedAt: 0

    // The wanted mods per base, kept in the PoE 2 choices: { base: { key: worst tier, 0 any } }.
    readonly property var prefs: { try { return JSON.parse(Poe2.prefs) } catch (e) { return {} } }
    readonly property var allWants: demoOn ? demoWants : (prefs.craft || {})
    property var demoWants: ({ "Spiked Bracers": { "p:IncreasedLife": 3, "p:PhysicalDamage": 0, "s:IncreasedAttackSpeed": 2 } })
    readonly property var wants: item && allWants[item.base] ? allWants[item.base] : ({})

    /// What fits the build (the build planner, later): { group key: { score 0..1, why } } or null.
    property var fits: null
    readonly property var st: item && pool ? CK.state(pool, item, wants, fits) : null
    readonly property var steps: {
        if (!item || !pool || !st) return []
        const r = rates ? rates.rates : null
        return CK.steps(pool, item, st, function (name) { return store.priceOf(name, r) })
    }
    /// Whether prices are known.
    readonly property bool priced: demoOn || !!(rates && rates.rates)

    /// A currency's price in exalted orbs from poe.ninja's overview, or null.
    function priceOf(name, r) {
        if (demoOn) return demoPrices[name] !== undefined ? demoPrices[name] : null
        if (!r || !r.list || !r.exalted) return null
        for (let i = 0; i < r.list.length; i++) if (r.list[i].name === name) return r.list[i].div * r.exalted
        return null
    }
    readonly property var demoPrices: ({ "Exalted Orb": 1, "Greater Exalted Orb": 6, "Perfect Exalted Orb": 48, "Orb of Annulment": 14, "Chaos Orb": 2.5, "Greater Chaos Orb": 9, "Regal Orb": 0.5, "Orb of Augmentation": 0.1, "Orb of Transmutation": 0.05, "Orb of Alchemy": 0.6 })

    function load() {
        if (data) return true
        const text = Poe2.dataFile("craft.json")
        if (!text) { error = "The crafting data is missing (craft.json)."; return false }
        try { data = JSON.parse(text) } catch (e) { error = "The crafting data could not be read."; return false }
        Companion.log("poe2", "craft: data loaded, " + data.mods.length + " mods")
        return true
    }

    /// Reads a copied item.
    function read(text) {
        if (!load()) return
        const it = CK.parseItem(text, data.bases)
        if (it.error) { error = "That copy is not an item."; return }
        const p = CK.pool(data, it.base, it.ilvl || 1)
        if (!p) { error = it.base + ": this base is not in the crafting data."; item = null; pool = null; return }
        error = ""
        pool = p
        item = it
        itemText = String(text).slice(0, 8000)
        copiedAt = Date.now()
        Companion.log("poe2", "craft: item read, " + p.groups.length + " groups")
        if (rates && !demoOn) rates.needRates()
    }

    /// Wants a group (worst tier still good enough, 0: any) or not (-1).
    function setWant(key, tier) {
        if (!item) return
        const all = JSON.parse(JSON.stringify(allWants))
        const mine = all[item.base] || {}
        if (tier < 0) delete mine[key]
        else mine[key] = tier
        if (Object.keys(mine).length) all[item.base] = mine
        else delete all[item.base]
        // At most 40 bases are kept.
        const bases = Object.keys(all)
        if (bases.length > 40) delete all[bases[0] === item.base ? bases[1] : bases[0]]
        if (demoOn) { demoWants = all; return }
        Poe2.setPref("craft", JSON.stringify(all))
    }
    function toggle(row) {
        if (!row || row.status === "has" || row.status === "out") return
        setWant(row.key, row.status === "want" ? -1 : 0)
    }
    function clearWants() {
        if (!item) return
        const all = JSON.parse(JSON.stringify(allWants))
        delete all[item.base]
        if (demoOn) { demoWants = all; return }
        Poe2.setPref("craft", JSON.stringify(all))
    }

    property Connections copies: Connections {
        target: Poe2
        function onCopied(text) { if (store.on && store.shown) store.read(text) }
    }
    onShownChanged: if (shown && rates && item && !demoOn) rates.needRates()

    // GC_DEMO=craft: the price check's demo gloves, with wanted mods.
    readonly property string demoItem: "Item Class: Gloves\nRarity: Rare\nGrim Grip\nSpiked Bracers\n--------\nEvasion Rating: 631 (augmented)\n--------\nRequires: Level 78, 111 Dex\n--------\nItem Level: 82\n--------\n{ Prefix Modifier \"Agile\" (Tier: 2) — Defences }\n+120(111-130) to Evasion Rating\n{ Prefix Modifier \"Smouldering\" (Tier: 4) — Damage, Elemental, Fire, Attack }\nAdds 12(10-14) to 17(15-22) Fire damage to Attacks\n{ Suffix Modifier \"of the Ice\" (Tier: 3) — Elemental, Cold, Resistance }\n+33(31-35)% to Cold Resistance\n{ Suffix Modifier \"of Order\" (Tier: 4) — Chaos, Resistance }\n+11(9-12)% to Chaos Resistance\n{ Suffix Modifier \"of Plunder\" (Tier: 2) }\n17(15-18)% increased Rarity of Items found\n"
    Component.onCompleted: if (demoOn) Qt.callLater(function () { store.shown = true; store.read(store.demoItem); store.copiedAt = Date.now() - 12000 })
}
