import QtQuick
import GameCompanion
import "craftkit.js" as CK

// The PoE 2 crafting helper's brain (MN, 2026-12-12; plan
// poe2-craft-plan.md in the project folder). An item copied in the game
// (Ctrl+Alt+C, the person's own key; nothing is sent to the game) opens
// the price check as ever; the Craft key (Alt+C, KDE's shortcuts) or the
// bar button brings the last copy here. Its base's mod pool comes from
// Path of Building's data (data/poe2/craft.json, read when first needed),
// the mods the person clicks are kept per base, and the route's steps are
// priced from poe.ninja's exchange overviews (the session tracker's
// currency rates, and essences, omens and bones asked here; the price
// check's "poe.ninja prices" switch). The rules are in craftkit.js.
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
    property var demoWants: ({ "Spiked Bracers": { "p:IncreasedLife": 3, "p:PhysicalDamage": 0, "s:IncreasedAttackSpeed": 2, "s:FireResistance": 0, "s:LightningResistance": 0 },
                               "Gold Amulet": { "p:IncreasedLife": 0, "s:IncreasedSkillSpeed@Ulaman": 0 },
                               "Solar Amulet": { "p:BaseSpirit": 1, "s:GlobalIncreaseSpellSkillGemLevel": 1 },
                               // MN's Wrath Mast (2026-12-27): GC_DEMO=craft,staff (,last ,done ,again).
                               "Gelid Staff": { "p:GlobalIncreaseSpellSkillGemLevelWeapon": 1, "p:StaffMoreSpellDamage": 0, "p:DamageGainedAsLightning": 0, "s:CastSpeedDamageAsExtraColdHybrid@alloy": 0, "s:ManaRegeneration": 0, "s:ManaGainedFromEnemyDeath": 0 } })
    readonly property var wants: item && allWants[item.base] ? allWants[item.base] : ({})
    /// The choice group per base (MN, 2026-12-20: "2 von diesen 5 Mods
    /// reichen mir"): { base: { keys: { key: true }, min: N } }; the wanted
    /// mods in `keys` are "one of", N of them are enough.
    readonly property var allAny: demoOn ? demoAny : (prefs.craftAny || {})
    property var demoAny: demo.indexOf("group") >= 0 ? ({ "Spiked Bracers": { keys: { "s:IncreasedAttackSpeed": true, "s:FireResistance": true, "s:LightningResistance": true }, min: 2 } }) : ({})
    readonly property var any: item && allAny[item.base] ? allAny[item.base] : null

    /// What fits the build (the build planner, later): { group key: { score 0..1, why } } or null.
    property var fits: null
    readonly property var st: item && pool ? CK.state(pool, item, wants, fits, any) : null
    /// The way to the target (craftkit's `route`): verdict, steps, cost.
    readonly property var route: {
        if (!item || !pool || !st) return null
        const r = rates ? rates.rates : null
        const more = extra
        return CK.route(pool, item, st, function (name) { return store.priceOf(name, r, more) }, choice)
    }
    /// What the person does instead of the route's own way (MN,
    /// 2026-12-20: no dead end when a step is too dear): steps left out
    /// and other ways taken, for the item in the window. A new base or
    /// "Clear" starts afresh; a copy of the same item keeps it.
    property var choice: demo.indexOf("skip") >= 0 ? ({ skip: { "remove-p": true }, way: {}, route: "orbs", finish: "" }) : demo.indexOf("chaos") >= 0 ? ({ skip: {}, way: { "remove-p": "chaos" }, route: "orbs", finish: "" })
        : demo.indexOf("staff,last") >= 0 ? ({ skip: {}, way: { alloy: "last" }, route: "orbs", finish: "" })
        : demo.indexOf("sword,plan") >= 0 ? ({ skip: {}, way: {}, route: "", finish: "", change: { lines: "Adds 12(9-13) to 16(14-22) Cold Damage", way: "light", keep: {} } })
        : demo.indexOf("amulet") >= 0 ? ({ skip: {}, way: {}, route: demo.indexOf("cards") >= 0 ? "lock" : "", finish: demo.indexOf("breach") >= 0 ? "breach" : "" })
        : demo.indexOf("cards") >= 0 ? ({ skip: {}, way: {}, route: "orbs", finish: "" }) : ({ skip: {}, way: {}, route: "", finish: "" })
    /// The ways side by side again (after one was picked).
    property bool comparing: false
    /// Tries of each loop on the item in the window ({ "way:loop": n }), counted per copy.
    property var tries: ({})
    /// The way to show (craftkit's way ids); the cards follow it.
    function setRoute(id) {
        const c = JSON.parse(JSON.stringify(choice))
        c.route = id
        choice = c
        comparing = false
    }
    /// Aim one level higher with Essence of the Breach (jewellery).
    function setFinish(on) {
        const c = JSON.parse(JSON.stringify(choice))
        c.finish = on ? "breach" : ""
        choice = c
    }
    property string choiceBase: ""
    function skipStep(id, on) {
        const c = JSON.parse(JSON.stringify(choice))
        if (on) c.skip[id] = true
        else delete c.skip[id]
        choice = c
    }
    function setWay(id, way) {
        const c = JSON.parse(JSON.stringify(choice))
        c.way[id] = way
        choice = c
    }
    // CHANGE A MOD (MN, 2026-12-27): the mod tapped and the ones to keep,
    // by their text, so that a copy of the same item keeps them.
    property string modLines: demo.indexOf("sword") >= 0 ? "Adds 12(9-13) to 16(14-22) Cold Damage" : ""
    property var modKeep: ({})
    /// "remove", "swap" or "better".
    property string modMode: "remove"
    /// The way whose cards show (its id; "" the first one).
    property string modWay: ""
    function linesOf(m) { return m.lines.join("\n") }
    readonly property int modAt: {
        if (!item || !modLines) return -1
        for (let i = 0; i < item.mods.length; i++) if (linesOf(item.mods[i]) === modLines) return i
        return -1
    }
    readonly property var modKeepAt: {
        const out = {}
        if (item) for (let i = 0; i < item.mods.length; i++) if (modKeep[linesOf(item.mods[i])]) out[i] = true
        return out
    }
    /// A price in exalted orbs by name, with the rates and overviews now.
    function exOf(name) { return priceOf(name, rates ? rates.rates : null, extra) }
    function modPrice() { const r = rates ? rates.rates : null; const more = extra; return function (name) { return store.priceOf(name, r, more) } }
    readonly property var modWays: item && pool && modAt >= 0 ? CK.modWays(pool, item, modAt, modKeepAt, modPrice()) : null
    readonly property var modLevels: item && pool ? CK.levelsOf(pool, item) : []
    readonly property var modShown: {
        if (!modWays) return null
        const list = modWays[modMode] || []
        for (let i = 0; i < list.length; i++) if (list[i].id === modWay) return list[i]
        for (let k = 0; k < list.length; k++) if (list[k].chance !== null) return list[k]
        return null
    }
    readonly property var modCards: modShown && st ? CK.modPreview(pool, item, st, { lines: modLines, way: modShown.id, keep: modKeepAt }, modPrice()) : null
    function tapMod(i) {
        if (!item || !item.mods[i]) return
        const l = linesOf(item.mods[i])
        if (modKeep[l]) { const k = JSON.parse(JSON.stringify(modKeep)); delete k[l]; modKeep = k }
        modLines = l
        modWay = ""
    }
    function keepMod(i) {
        if (!item || !item.mods[i]) return
        const l = linesOf(item.mods[i])
        const k = JSON.parse(JSON.stringify(modKeep))
        if (k[l]) delete k[l]
        else { k[l] = true; if (modLines === l) modLines = "" }
        modKeep = k
    }
    /// The way becomes the route's first step.
    function planChange(way) {
        const c = JSON.parse(JSON.stringify(choice))
        c.change = { lines: modLines, way: way, keep: modKeepAt }
        if (c.skip) delete c.skip.change
        choice = c
    }
    function dropChange() {
        const c = JSON.parse(JSON.stringify(choice))
        delete c.change
        choice = c
    }
    /// What the last copy changed on the same item (craftkit's `changes`), or null.
    property var lastChange: null
    /// The last item copied in the game (memory only), for the Craft key.
    property string lastCopy: ""
    /// Whether prices are known.
    readonly property bool priced: demoOn || !!(rates && rates.rates)

    /// A price in exalted orbs by name: poe.ninja's currency overview, then
    /// its essences, omens and abyssal bones; null if not listed.
    function priceOf(name, r, more) {
        if (demoOn) return demoPrices[name] !== undefined ? demoPrices[name] : null
        if (r && r.list && r.exalted) for (let i = 0; i < r.list.length; i++) if (r.list[i].name === name) return r.list[i].div * r.exalted
        if (more && more.byName[name] !== undefined) return more.byName[name]
        return null
    }
    readonly property var demoPrices: ({ "Exalted Orb": 1, "Greater Exalted Orb": 6, "Perfect Exalted Orb": 48, "Orb of Annulment": 14, "Chaos Orb": 2.5, "Regal Orb": 0.3, "Greater Regal Orb": 1.3, "Orb of Augmentation": 0.1, "Orb of Transmutation": 0.05, "Divine Orb": 420,
        "Omen of Sinistral Exaltation": 3, "Omen of Dextral Exaltation": 3, "Omen of Sinistral Annulment": 9, "Omen of Dextral Annulment": 9, "Omen of Sinistral Necromancy": 2, "Omen of Dextral Necromancy": 2,
        "Preserved Rib": 4, "Ancient Rib": 11, "Gnawed Rib": 1, "Preserved Collarbone": 6, "Omen of the Sovereign": 35, "Omen of Light": 60, "Greater Essence of the Body": 2, "Greater Essence of Haste": 5,
        "Omen of Greater Exaltation": 40, "Ancient Collarbone": 60, "Perfect Essence of the Infinite": 3, "Fracturing Orb": 80, "Omen of Dextral Erasure": 20, "Omen of Dextral Crystallisation": 40, "Essence of the Breach": 50, "Omen of Whittling": 8, "Omen of Sinistral Erasure": 20, "Omen of Sinistral Crystallisation": 40, "Perfect Essence of Abrasion": 30, "Greater Chaos Orb": 9,
        "Transcendent Alloy": 30, "Astrid's Creativity": 540, "Artificer's Orb": 5, "Greater Essence of Sorcery": 2, "Omen of Abyssal Echoes": 25 })

    // poe.ninja's other exchange overviews (MN, 2026-12-12: prices for
    // essences, omens and bones): asked only while the window shows an item
    // and the currency rates are known (their league), kept 30 minutes.
    // Poe2.request lets only poe.ninja's PoE 2 economy through.
    // Runes for Serle's Triumph and Astrid's Creativity, Verisium for the
    // alloys (MN, 2026-12-27).
    readonly property var extraTypes: ["Essences", "Ritual", "Abyss", "Runes", "Verisium"]
    /// { league, at, byName: { name: ex } } or null.
    property var extra: null
    property bool extraAsking: false
    property real extraFailedAt: 0
    readonly property int requestBase: 78000
    property var waiting: ({})
    function needExtra() {
        const r = rates ? rates.rates : null
        if (demoOn || !shown || !item || !r || extraAsking || rates.ninjaOn === false) return
        const now = Date.now()
        if (extra && extra.league === r.league && now - extra.at < 30 * 60000) return
        if (now - extraFailedAt < 4 * 60000) return
        extraAsking = true
        const got = { league: r.league, at: now, byName: {} }
        let left = extraTypes.length
        let failed = 0
        const done = function () {
            if (--left > 0) return
            extraAsking = false
            if (failed === extraTypes.length) { extraFailedAt = Date.now(); return }
            // A list that failed is asked again in 4 minutes, not in 30.
            if (failed > 0) got.at = now - 26 * 60000
            extra = got
        }
        for (let i = 0; i < extraTypes.length; i++) {
            const id = requestBase + i
            const type = extraTypes[i]
            waiting[id] = function (status, body) {
                try {
                    if (status !== 200) throw new Error(status ? "answered " + status : body)
                    const n = store.readPrices(body, r.exalted, got.byName)
                    if (n === 0) throw new Error("no prices")
                } catch (e) {
                    failed++
                    Companion.log("poe2", "craft: poe.ninja " + type + ": " + (e && e.message || e))
                }
                done()
            }
            Poe2.request(id, "GET", "https://poe.ninja/poe2/api/economy/exchange/current/overview?league=" + encodeURIComponent(r.league) + "&type=" + type, "")
        }
    }
    /// Reads an exchange overview into `into` (name → ex); how many it held.
    function readPrices(text, exalted, into) {
        const d = JSON.parse(text)
        const perDiv = Number(((d && d.core) || {}).rates ? d.core.rates.exalted : 0) || exalted
        const names = {}
        const items = (d && d.items) || []
        for (let i = 0; i < items.length; i++) if (items[i] && items[i].id) names[items[i].id] = String(items[i].name || "")
        const lines = (d && d.lines) || []
        let n = 0
        for (let i = 0; i < lines.length; i++) {
            const l = lines[i]
            if (!l || !names[l.id] || typeof l.primaryValue !== "number") continue
            into[names[l.id]] = l.primaryValue * perDiv
            n++
        }
        return n
    }
    property Connections answers: Connections {
        target: Poe2
        function onAnswered(id, status, headers, body) {
            const w = store.waiting[id]
            if (!w) return
            delete store.waiting[id]
            w(status, body)
        }
    }
    property Connections ratesCame: Connections {
        target: store.rates
        ignoreUnknownSignals: true
        function onRatesChanged() { store.needExtra() }
    }

    function load() {
        if (data) return true
        const text = Poe2.dataFile("craft.json")
        if (!text) { error = "The crafting data is missing (craft.json)."; return false }
        try { data = JSON.parse(text) } catch (e) { error = "The crafting data could not be read."; return false }
        Companion.log("poe2", "craft: data loaded, " + data.mods.length + " mods")
        return true
    }

    /// Starts on a chosen base without a copied item (MN, 2026-12-20: "wie
    /// kann ich beim Craft eine Base suchen, auf der ich craften will"): a
    /// Normal item of that base, as the game would copy it.
    function startOn(base, kind, itemLevel) {
        shown = true
        read("Item Class: " + kind + "\nRarity: Normal\n" + String(base).replace(/[\r\n]/g, " ") + "\n--------\nItem Level: " + Math.max(1, Math.min(100, itemLevel || 82)) + "\n")
    }

    /// "Craft it again" (MN, 2026-12-30: his staff must be craftable in
    /// the helper): every mod of the item read, at its tier or better, is
    /// wanted, and the helper starts on a fresh base of the same kind.
    function rebuild() {
        if (!item || !pool) return
        const got = CK.matchMods(pool, item)
        const mine = {}
        for (let i = 0; i < got.length; i++) if (got[i].key) mine[got[i].key] = got[i].tier || 0
        if (!Object.keys(mine).length) return
        const all = JSON.parse(JSON.stringify(allWants))
        all[item.base] = mine
        if (demoOn) demoWants = all
        else Poe2.setPref("craft", JSON.stringify(all))
        const base = item.base, cls = item.cls, ilvl = item.ilvl || 82
        // What the original has beyond its mods, for the last step.
        const like = { runes: CK.runeNames(data, item.runes || []), sanctified: !!item.sanctified }
        // A new start, not a change of the item read before.
        item = null
        itemText = ""
        lastChange = null
        startOn(base, cls, ilvl)
        choice = { skip: {}, way: {}, route: "", finish: "", like: like }
        comparing = false
    }

    /// Reads a copied item.
    function read(text) {
        if (!load()) return
        // The same copy again (the key pressed twice, the window opened
        // again): nothing happened to the item, so what the last step did
        // stays on show.
        if (item && pool && !error && String(text).slice(0, 8000) === itemText) {
            if (rates && !demoOn) { rates.needRates(); needExtra() }
            return
        }
        const it = CK.parseItem(text, data.bases)
        if (it.error) {
            error = it.error === "other_language" ? "This copy is not in English. The crafting helper reads the game's English item texts only: its mod data is English." : "That copy is not an item."
            return
        }
        if (!demoOn && it.base !== choiceBase) { choice = { skip: {}, way: {}, route: "", finish: "" }; tries = {}; comparing = false; modLines = ""; modKeep = {}; modWay = "" }
        // The loop the last copy was in: a copy that changed the item is one more try.
        let loopKey = ""
        if (route && it.base === choiceBase) for (let i = 0; i < route.steps.length; i++) if (route.steps[i].state === "now" && route.steps[i].loop) loopKey = route.way + ":" + route.steps[i].loop
        choiceBase = it.base
        const p = CK.pool(data, it.base, it.ilvl || 1, { blood: true })
        if (!p) { error = it.base + ": this base is not in the crafting data."; item = null; pool = null; return }
        error = ""
        // The same item copied again: what the last step did to it.
        lastChange = item && pool ? CK.changes(p, item, it, allWants[it.base] || {}) : null
        if (lastChange && loopKey) { const t = JSON.parse(JSON.stringify(tries)); t[loopKey] = (t[loopKey] || 0) + 1; tries = t }
        pool = p
        item = it
        itemText = String(text).slice(0, 8000)
        copiedAt = Date.now()
        Companion.log("poe2", "craft: item read, " + p.groups.length + " groups")
        if (rates && !demoOn) { rates.needRates(); needExtra() }
    }
    /// The Craft key (or the bar button with nothing read yet): the last
    /// item copied in the game goes into the window.
    function take() {
        if (lastCopy) read(lastCopy)
        shown = true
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
        if (tier < 0) dropAny(key)
        if (demoOn) { demoWants = all; return }
        Poe2.setPref("craft", JSON.stringify(all))
    }
    function saveAny(all) {
        if (demoOn) { demoAny = all; return }
        Poe2.setPref("craftAny", JSON.stringify(all))
    }
    function dropAny(key) {
        if (!item || !any || !any.keys[key]) return
        setAny(key, false)
    }
    /// A wanted mod is a must (false) or one of the choice (true).
    function setAny(key, on) {
        if (!item) return
        const all = JSON.parse(JSON.stringify(allAny))
        const mine = all[item.base] || { keys: {}, min: 1 }
        if (on) mine.keys[key] = true
        else delete mine.keys[key]
        const n = Object.keys(mine.keys).length
        mine.min = Math.max(1, Math.min(n, mine.min || 1))
        if (n) all[item.base] = mine
        else delete all[item.base]
        const bases = Object.keys(all)
        if (bases.length > 40) delete all[bases[0] === item.base ? bases[1] : bases[0]]
        saveAny(all)
    }
    /// How many of the choice are enough.
    function setAnyMin(n) {
        if (!item || !any) return
        const all = JSON.parse(JSON.stringify(allAny))
        const count = Object.keys(all[item.base].keys).length
        all[item.base].min = Math.max(1, Math.min(count, Math.round(n)))
        saveAny(all)
    }
    function toggle(row) {
        if (!row || row.status === "has" || row.status === "out") return
        setWant(row.key, row.status === "want" ? -1 : 0)
    }
    function clearWants() {
        if (!item) return
        const all = JSON.parse(JSON.stringify(allWants))
        delete all[item.base]
        choice = { skip: {}, way: {}, route: "", finish: "" }
        tries = {}
        comparing = false
        if (allAny[item.base]) { const a = JSON.parse(JSON.stringify(allAny)); delete a[item.base]; saveAny(a) }
        if (demoOn) { demoWants = all; return }
        Poe2.setPref("craft", JSON.stringify(all))
    }

    property Connections copies: Connections {
        target: Poe2
        // A copy only opens the price check (MN, 2026-12-12: the same key
        // for both was wrong); it is kept for the Craft key.
        function onCopied(text) { if (store.on) store.lastCopy = String(text).slice(0, 8000) }
    }
    onShownChanged: {
        if (shown && !item && lastCopy) read(lastCopy)
        if (shown && rates && item && !demoOn) { rates.needRates(); needExtra() }
    }

    // GC_DEMO=craft: the price check's demo gloves, with wanted mods
    // (craft,step: copied again after an exalted orb added life; craft,lord:
    // an amulet that wants a mod of the Abyssal Lords).
    readonly property string demoItem: "Item Class: Gloves\nRarity: Rare\nGrim Grip\nSpiked Bracers\n--------\nEvasion Rating: 631 (augmented)\n--------\nRequires: Level 78, 111 Dex\n--------\nItem Level: 82\n--------\n{ Prefix Modifier \"Agile\" (Tier: 2) — Defences }\n+120(111-130) to Evasion Rating\n{ Prefix Modifier \"Smouldering\" (Tier: 4) — Damage, Elemental, Fire, Attack }\nAdds 12(10-14) to 17(15-22) Fire damage to Attacks\n{ Suffix Modifier \"of the Ice\" (Tier: 3) — Elemental, Cold, Resistance }\n+33(31-35)% to Cold Resistance\n{ Suffix Modifier \"of Order\" (Tier: 4) — Chaos, Resistance }\n+11(9-12)% to Chaos Resistance\n{ Suffix Modifier \"of Plunder\" (Tier: 2) }\n17(15-18)% increased Rarity of Items found\n"
    Component.onCompleted: if (demoOn) Qt.callLater(function () { 
        store.shown = true
        // craft,rosary: an amulet with 35% caster quality (the pool shows
        // its values as the game does, the rolls beside them).
        if (demo.indexOf("rosary") >= 0) {
            store.read("Item Class: Amulets\nRarity: Rare\nWrath Rosary\nGold Amulet\n--------\nQuality (Caster Modifiers): +35% (augmented)\n--------\nRequires: Level 52\n--------\nItem Level: 80\n--------\n{ Implicit Modifier }\n12(12-20)% increased Rarity of Items found (implicit)\n--------\n{ Crafted Prefix Modifier \"Breachlord's\" (Tier: 1) }\n+20% to Maximum Quality \u2014 Unscalable Value\n{ Prefix Modifier \"Countess'\" (Tier: 2) \u2014 Defences }\n+44(43-46) to Spirit\n{ Prefix Modifier \"Unassailable\" (Tier: 2) \u2014 Defences, Energy Shield }\n41(39-44)% increased maximum Energy Shield\n{ Suffix Modifier \"of the Sorcerer\" (Tier: 1) \u2014 Caster, Gem }\n+3 to Level of all Spell Skills\n{ Suffix Modifier \"of Legerdemain\" (Tier: 1) \u2014 Caster, Speed }\n24(21-24)% increased Cast Speed\n{ Suffix Modifier \"of the Prodigy\" (Tier: 3) \u2014 Attribute }\n+25(25-27) to Intelligence\n")
            return
        }
        if (demo.indexOf("amulet") >= 0) {
            store.read("Item Class: Amulets\nRarity: Rare\nHate Charm\nSolar Amulet\n--------\nItem Level: 80\n--------\n{ Implicit Modifier }\n+14(10-15) to Spirit (implicit)\n--------\n{ Prefix Modifier \"Djinn's\" (Tier: 1) \u2014 Spirit }\n+47(47-50) to Spirit\n{ Suffix Modifier \"of the Lost\" (Tier: 2) \u2014 Chaos, Resistance }\n+20(20-23)% to Chaos Resistance\n{ Suffix Modifier \"of Excitement\" (Tier: 2) \u2014 Mana }\n52(50-59)% increased Mana Regeneration Rate\n{ Suffix Modifier \"of Plunder\" (Tier: 1) }\n17(15-18)% increased Rarity of Items found (crafted)\n")
            return
        }
        if (demo.indexOf("craft,cap") >= 0) {
            store.read("Item Class: Helmets\nRarity: Rare\nBlight Dome\nPlumed Cap\n--------\nItem Level: 81\n--------\n{ Prefix Modifier \"Prior's\" (Tier: 1) \u2014 Mana }\n+127(125-149) to maximum Mana\n{ Prefix Modifier \"Shadowed\" (Tier: 3) \u2014 Defences }\n75(68-79)% increased Evasion Rating\n{ Prefix Modifier \"Phantasm's\" (Tier: 1) \u2014 Life, Defences }\n41(39-42)% increased Evasion Rating\n+49(42-49) to maximum Life\n{ Suffix Modifier \"of Ulaman\" \u2014 Attribute }\n+12(9-15) to Strength and Dexterity (desecrated)\n")
            return
        }
        if (demo.indexOf("staff,done") >= 0 || demo.indexOf("staff,again") >= 0) {
            store.read("Item Class: Staves\nRarity: Rare\nWrath Mast\nGelid Staff\n--------\nRequires: Level 63\n--------\nSockets: S S S\n--------\nItem Level: 82\n--------\nCan have 1 additional Crafted Modifier (rune)\nGain 18% of Damage as Extra Cold Damage (rune)\n+1 to Level of all Spell Skills (rune)\n--------\nGrants Skill: Level 18 Freezing Shards\n--------\n{ Prefix Modifier \"Sorceror's\" (Tier: 1) \u2014 Caster, Gem }\n+5(4) to Level of all Spell Skills\n{ Prefix Modifier \"Tempest's\" (Tier: 2) \u2014 Damage, Elemental, Lightning }\nGain 66(49-54)% of Damage as Extra Lightning Damage\n{ Crafted Prefix Modifier \"Incanter's\" (Tier: 3) \u2014 Caster, Damage }\n74(67-76)% more Spell Damage\n{ Suffix Modifier \"of Excitement\" (Tier: 1) \u2014 Mana }\n96(90-104)% increased Mana Regeneration Rate\n{ Suffix Modifier \"of Absorption\" (Tier: 1) \u2014 Mana }\nGain 33(36-45) Mana per enemy killed\n{ Crafted Suffix Modifier \"of the Stars\" \u2014 Caster, Speed }\nGain 13(11-16)% of Elemental Damage as Extra Cold Damage\n57(39-47)% increased Cast Speed\n--------\nSanctified\n")
            if (demo.indexOf("staff,again") >= 0) store.rebuild()
            return
        }
        if (demo.indexOf("staff") >= 0) {
            store.read("Item Class: Staves\nRarity: Magic\nSorceror's Gelid Staff of the Prodigy\n--------\nItem Level: 82\n--------\nGrants Skill: Level 18 Freezing Shards\n--------\n{ Prefix Modifier \"Sorceror's\" (Tier: 1) \u2014 Caster, Gem }\n+4 to Level of all Spell Skills\n{ Suffix Modifier \"of the Prodigy\" (Tier: 3) \u2014 Attribute }\n+25(25-27) to Intelligence\n")
            return
        }
        if (demo.indexOf("sword") >= 0) {
            store.read("Item Class: Two Hand Swords\nRarity: Rare\nGale Gutter\nTyrant Blade\n--------\nItem Level: 79\n--------\n{ Implicit Modifier }\nIntimidate enemies in your Presence on kill (implicit)\n--------\n{ Prefix Modifier \"Frosted\" (Tier: 8) \u2014 Damage, Elemental, Cold, Attack }\nAdds 12(9-13) to 16(14-22) Cold Damage (desecrated)\n{ Prefix Modifier \"Dictator's\" (Tier: 5) \u2014 Damage, Physical, Attack }\n39(35-44)% increased Physical Damage\n+73(73-97) to Accuracy Rating\n{ Prefix Modifier \"Tyrannical\" (Tier: 1) \u2014 Damage, Physical }\nGain 31(25-33)% of Damage as Extra Physical Damage\n{ Suffix Modifier \"of the Worthy\" (Tier: 2) }\n30% reduced Attribute Requirements\n{ Suffix Modifier \"of Unmaking\" (Tier: 2) \u2014 Attack, Critical }\n49(47-56)% increased Critical Hit Chance\n{ Suffix Modifier \"of Battle\" (Tier: 3) \u2014 Attack }\n+3 to Level of all Melee Skills\n")
            return
        }
        if (demo.indexOf("lord") >= 0) {
            store.read("Item Class: Amulets\nRarity: Rare\nDoom Charm\nGold Amulet\n--------\nItem Level: 80\n--------\n{ Prefix Modifier \"Robust\" (Tier: 3) \u2014 Life }\n+112(100-119) to maximum Life\n{ Suffix Modifier \"of the Ice\" (Tier: 3) \u2014 Elemental, Cold, Resistance }\n+33(31-35)% to Cold Resistance\n")
            return
        }
        // GC_DEMO=craft,base: the list of bases; craft,onbase: a chosen base.
        if (demo.indexOf("craft,base") >= 0) return
        if (demo.indexOf("onbase") >= 0) { store.startOn("Vile Robe", "Body Armour", 82); return }
        store.read(store.demoItem)
        if (demo.indexOf("step") >= 0) store.read(store.demoItem.replace("{ Suffix Modifier \"of the Ice\"", "{ Prefix Modifier \"Robust\" (Tier: 3) \u2014 Life }\n+112(100-119) to maximum Life\n{ Suffix Modifier \"of the Ice\""))
    })
}
