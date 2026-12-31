import QtQuick
import "craftkit.js" as CK
import "tags.js" as Tags
import GameCompanion

// The PoE 2 price check's brain (in Main, lives with the app). Exiled
// Exchange 2's parser, filters and trade requests (ee2kit.js) run in their
// own process with QuickJS (src/poe2_kit.rs; Qt's JavaScript crashed in
// them, MN 0.8.44): `kit(fn, args)` asks it and gives a promise. If that
// process ends, only the price check starts again. While PoE 2 runs and
// the price check is on, an item copied in the game (Ctrl+C over it) is
// read and its window opens; uniques and the like search at once, others
// when SEARCH is pressed, as EE2 does.
QtObject {
    id: store
    /// Whether it may look at copied items (PoE 2 runs, the plugin is on).
    property bool on: false
    /// The crafting helper keeps the last copy too (the watcher runs for it).
    property bool alsoWatch: false
    readonly property bool watching: on || alsoWatch
    property string demo: ""

    /// The window shows.
    property bool shown: false
    /// EE2's view of the checked item (ee2kit's `view()`), or null.
    property var view: null
    /// The last search's result (kind trade/bulk, listed, total, done, error).
    property var result: null
    property bool busy: false
    property string error: ""
    property var leagues: []

    readonly property var prefs: { try { return JSON.parse(Poe2.prefs) } catch (e) { return {} } }
    readonly property string league: prefs.league || ""
    readonly property bool autoOpen: prefs.autoOpen !== false

    /// Pictures of bases the item data has none for (about a third of the
    /// gear bases): learnt from the trade site's listings, which show each
    /// item's picture, and kept (base -> address at web.poecdn.com). No
    /// connection of its own: only what a search brought anyway.
    readonly property var learntIcons: prefs.baseIcons || ({})
    function learnIcons(r) {
        if (!r) return
        const lists = [r.listed || [], r.similar && r.similar.listed ? r.similar.listed : []]
        let out = null
        for (let n = 0; n < lists.length; n++) for (let i = 0; i < lists[n].length; i++) {
            const l = lists[n][i]
            if (!l || !l.base || !l.item || !l.item.icon || l.item.rarity === "Unique") continue
            if (l.item.icon.indexOf("https://web.poecdn.com/gen/image/") !== 0 || l.base.length > 60) continue
            if (learntIcons[l.base] || (out && out[l.base]) || (knownBases && knownBases[l.base])) continue
            if (!out) { out = {}; for (const k in learntIcons) out[k] = learntIcons[k] }
            out[l.base] = l.item.icon
        }
        if (out && Object.keys(out).length <= 2000) setPref("baseIcons", out)
    }

    /// "Wear it or sell it" by the planner's kept build (Settings).
    readonly property bool verdicts: prefs.verdict !== false
    /// The text the planner compares with what is worn: the checked item
    /// while it is gear in an English client's words, else "".
    readonly property string wearText: shown && verdicts && view && view.wearable && /^Item Class: /.test(checkedText) ? checkedText : ""

    readonly property bool showTiers: prefs.tiers !== false
    onWatchingChanged: Poe2.watch(watching)
    onPrefsChanged: kit("setPrefs", [kitPrefs()]).then(function () { }, function () { })
    /// The settings as the kit names them (see PriceSettings.qml).
    function kitPrefs() {
        return {
            searchStatRange: typeof prefs.statRange === "number" ? prefs.statRange : 10,
            fillMax: prefs.fillMax === true,
            defaultAllSelected: prefs.allSelected === true,
            smartInitialSearch: prefs.atOnce !== false,
            listingType: prefs.listingType || "securable",
            currency: prefs.currency || "",
            collapseListings: prefs.collapse === "api" ? "api" : "app",
            showSeller: prefs.seller !== undefined ? prefs.seller : "account",
            accountName: prefs.account || "",
            ninja: prefs.ninja !== false
        }
    }
    function setPref(key, value) { Poe2.setPref(key, JSON.stringify(value)) }
    Component.onCompleted: {
        if (watching) Poe2.watch(true)
        if (demo.indexOf("price") >= 0) Qt.callLater(showDemo)
    }

    // The kit's process: one call per id, answered by kitSaid.
    property var calls: ({})
    property int nextCall: 1
    function kit(fn, args, progress) {
        return new Promise(function (resolve, reject) {
            const id = store.nextCall++
            store.calls[id] = { resolve: resolve, reject: reject, progress: progress || null }
            if (!Poe2.kitCall(JSON.stringify({ id: id, fn: fn, args: args || [] }))) {
                delete store.calls[id]
                reject(new Error("The price check could not start"))
            }
        })
    }
    /// The crafting helper's store: its data knows which mods a base can have.
    property var craft: null
    /// The planner reads the worn gear: nothing is checked meanwhile.
    property bool quiet: false
    /// The waystone checker's store, or null.
    property var waystones: null
    /// The mods the checked item's base can have (craftkit's pool with the
    /// Bloodmarks), or null: not a base with mods, or no data.
    readonly property var possible: {
        if (!view || !view.base || !craft || view.rarity === "Unique") return null
        if (!craft.data) return null
        return CK.pool(craft.data, view.base, view.itemLevel > 0 ? view.itemLevel : 100, { blood: true })
    }
    /// A mod's tags (MN, 2026-12-27: the tags in colours in the item
    /// search, to swap a belt without losing the Cold tag an Affinity
    /// counts). `tagIndex`: the trade site's stat number -> the tags every
    /// mod with that stat shares, from the crafting data (PoB's modTags);
    /// the mods the checked base can have go first (`possible`).
    readonly property var tagIndex: {
        if (!craft || !craft.data) return ({})
        const out = {}
        const lists = [craft.data.mods, craft.data.desecrated, craft.data.blood]
        for (let n = 0; n < lists.length; n++) {
            const list = lists[n] || []
            for (let i = 0; i < list.length; i++) {
                const m = list[i]
                if (!m.h || !m.k || m.k.length === 0) continue
                for (let j = 0; j < m.h.length; j++) {
                    const had = out[m.h[j]]
                    out[m.h[j]] = had ? had.filter(function (t) { return m.k.indexOf(t) >= 0 }) : m.k.filter(Tags.shown)
                }
            }
        }
        return out
    }
    readonly property var poolTags: {
        const out = {}
        const gs = possible ? possible.groups : []
        for (let i = 0; i < gs.length; i++) {
            const tags = gs[i].tags.filter(Tags.shown)
            if (tags.length === 0) continue
            for (let j = 0; j < gs[i].tiers.length; j++) {
                const h = gs[i].tiers[j].h || []
                // A mod of two lines: the tags are the whole mod's.
                for (let k = 0; k < h.length; k++) if (!out[h[k]]) out[h[k]] = tags
            }
        }
        return out
    }
    /// The tags of a row of the checked item: the advanced copy's own
    /// where it names them, else by the line's stat number.
    function tagsOf(st, md) {
        // A mod read from the advanced copy has the tags its header names,
        // and none where it names none: tags are not borrowed from another
        // mod with the same words (Spirit showed "Defences").
        if (md) return (md.tags || []).filter(Tags.shown)
        const h = st && st.hash ? st.hash : 0
        if (!h || (st.tag !== "explicit" && st.tag !== "desecrated" && st.tag !== "fractured" && !st.added)) return []
        return poolTags[h] || tagIndex[h] || []
    }
    /// The one tag the list of possible mods is narrowed to ("" = all).
    property string onlyTag: ""
    /// The one source it is narrowed to ("" = all; craftkit's SOURCES).
    property string onlySource: ""
    // The crafting data is read outside the binding (reading it inside set
    // what the binding reads: a binding loop on every first check).
    onViewChanged: if (view && craft && !craft.data) craft.load()
    /// Adds a wanted mod from `possible` (a group and one of its tiers) to
    /// the search: as a must-have, or into "at least N of these" (`any`).
    function want(group, tier, any) {
        if (!view || !group || !tier) return
        // A Vaal Orb's implicit is an enchant on the trade site, and only
        // corrupted items have one.
        const kind = group.corr ? "enchant" : group.lord ? "desecrated" : "explicit"
        const note = group.corr ? "Corruption" : group.lord ? group.lord : group.blood ? "Bloodmark · " + group.blood : group.alloy ? "Alloy" : group.only ? "Essence" : ""
        if (group.corr && view.blank && view.corrupt === "no") kit("setCorrupt", ["yes"]).then(function () { }, function () { })
        const side = group.t === "p" ? "prefix" : "suffix"
        // A mod of two lines is two stats on the trade site; in the group
        // of choices only its first line counts (the group counts lines).
        const n = any ? 1 : Math.min(tier.lines.length, tier.h.length)
        for (let i = 0; i < n; i++) {
            const line = CK.searchLine(tier.lines[i])
            kit("addStat", [{ hash: tier.h[i], text: line.text, min: line.low, max: null, any: any, side: side, kind: kind, note: note }]).then(function (v) { if (v) view = v }, function () { })
        }
    }
    function unwant(i) { kit("removeStat", [i]).then(function (v) { if (v) view = v }, function () { }) }
    /// A stat line into choice group n (1 to 3; 0 = back to the must-haves).
    function setGroup(i, n) { result = null; kit("setGroup", [i, n]).then(function (v) { if (v) view = v }, function () { }) }
    function setGroupMin(n, min) { result = null; kit("setGroupMin", [n, min]).then(function (v) { if (v) view = v }, function () { }) }
    /// A mod counted in a total or the values, searched as its own line.
    function searchExact(row) { result = null; kit("searchExact", [row]).then(function (v) { if (v) view = v }, function () { }) }
    function setAny(i, any) { kit("setAny", [i, any]).then(function (v) { if (v) view = v }, function () { }) }
    function setAnyMin(n) { kit("setAnyMin", [n]).then(function (v) { if (v) view = v }, function () { }) }

    /// Rises when a picture arrives: `iconUrl` is asked again then.
    property int iconsRevision: 0
    /// An item picture's file URL once it is kept on disk, else "" (it is
    /// fetched once in the background; MN, 2026-12-20: "lokal abgelegt").
    function iconUrl(url) { iconsRevision; return url ? Poe2.icon(url) : "" }
    /// The kept pictures: { count, bytes }.
    function iconsKept() { iconsRevision; try { return JSON.parse(Poe2.iconsKept()) } catch (e) { return { count: 0, bytes: 0 } } }
    function iconsClear() { Poe2.iconsClear(); iconsRevision++ }

    property Connections answers: Connections {
        target: Poe2
        function onIconReady(url) { store.iconsRevision++ }
        function onKitSaid(line) {
            let m
            try { m = JSON.parse(line) } catch (e) { return }
            const c = store.calls[m.id]
            if (!c) return
            if (m.kind === "progress") { if (c.progress) c.progress(m.value); return }
            delete store.calls[m.id]
            if (m.kind === "reply") c.resolve(m.value)
            else c.reject(new Error(m.value))
        }
        function onKitGone(why) {
            const open = store.calls
            store.calls = ({})
            for (const id in open) open[id].reject(new Error("gone"))
            // What the kit knew is gone with it: the next item starts afresh.
            if (store.busy || store.view) {
                store.view = null
                store.result = null
                store.busy = false
                store.error = "The price check stopped (" + why + ") and starts again with the next copy."
            }
        }
        // A waystone while the waystone checker shows is the checker's.
        // While the planner reads the worn gear, every copy is the planner's.
        function onCopied(text) { if (store.on && !store.quiet && !(store.waystones && store.waystones.takes(text))) store.check(text) }
    }

    /// Reads a copied item and opens the window.
    /// The checked item's text (memory only: the session tracker reads its stack size).
    property string checkedText: ""
    function check(text) {
        if (!autoOpen && !shown) return
        checkedText = String(text || "").slice(0, 4000)
        error = ""
        result = null
        busy = true
        shown = true
        Companion.log("poe2", "check: start")
        kit("setPrefs", [kitPrefs()]).then(function () { }, function () { })
        kit("check", [text, league]).then(function (v) {
            busy = false
            if (!v || v.error) { Companion.log("poe2", "check: done, " + (v ? v.error : "no result")); view = null; error = why(v ? v.error : "", v ? v.detail : ""); return }
            Companion.log("poe2", "check: done, item read" + (v.atOnce ? ", searching at once" : ""))
            view = v
            if (v.league && v.league !== league) Poe2.setPref("league", JSON.stringify(v.league))
            if (v.atOnce || demo.indexOf("results") >= 0) search()
            if (demo.indexOf("amulet") >= 0 && demo.indexOf("groups") >= 0) {
                const row = function (re) { const ms = view.mods; for (let i = 0; i < ms.length; i++) if (re.test(ms[i].lines[0].text)) return ms[i]; return null }
                kit("searchExact", [row(/Intelligence/).at]).then(function (v1) { view = v1; return kit("searchExact", [row(/Energy Shield/).at]) }).then(function (v2) {
                    view = v2
                    setGroup(row(/Spell Skills/).filter, 1); setGroup(row(/Cast Speed/).filter, 1); setGroup(row(/Spirit/).filter, 1); setGroupMin(1, 2)
                    setGroup(row(/Intelligence/).filter, 2); setGroup(row(/Energy Shield/).filter, 2)
                }, function () { })
            }
            // GC_DEMO=price,gloves,want: wanted mods added from the base's pool.
            if (demo.indexOf("want") >= 0 && possible) {
                const gs = possible.groups.filter(function (g) { return g.tiers.length > 0 && g.tiers[0].h.length > 0 })
                if (gs.length > 4) { want(gs[0], gs[0].tiers[0], false); want(gs[gs.length - 1], gs[gs.length - 1].tiers[0], true); want(gs[gs.length - 2], gs[gs.length - 2].tiers[0], true) }
            }
            // GC_DEMO=price,unid,chosen: the unidentified unique named.
            if (demo.indexOf("chosen") >= 0 && v.choices && v.choices.length > 1) identify(v.choices[v.choices.length - 1].refName)
        }, function (e) { Companion.log("poe2", "check: failed: " + e); if (e.message === "gone") return; busy = false; view = null; error = String(e.message || e) })
    }

    /// The bases the search knows: name -> its picture's address (asked
    /// once, when the search from nothing first opens).
    property var knownBases: null
    property bool basesAsked: false
    function loadBases() {
        if (basesAsked || !craft || (!craft.data && !craft.load())) return
        basesAsked = true
        kit("bases", [Object.keys(craft.data.bases)]).then(function (v) {
            if (v) knownBases = v; else basesAsked = false
            Companion.log("poe2", "new search: " + (v ? Object.keys(v).length : 0) + " bases known")
        }, function (e) { basesAsked = false; Companion.log("poe2", "new search: no list of bases: " + e) })
    }
    /// Starts a search from nothing: a Rare of the base without mods
    /// ({ base, itemLevel, sockets, corrupt, exact }); nothing is asked of
    /// the trade site until SEARCH is pressed.
    /// Everything else the search knows (uniques, gems, currency, map
    /// items, the rest), by section; asked once, when the search from
    /// nothing first leaves the bases or a name is typed.
    property var catalog: null
    property bool catalogAsked: false
    function loadCatalog() {
        if (catalogAsked) return
        catalogAsked = true
        kit("catalog", []).then(function (v) {
            if (v) catalog = v; else catalogAsked = false
            Companion.log("poe2", "new search: " + (v ? Object.keys(v).reduce(function (n, k) { return n + v[k].length }, 0) : 0) + " uniques, gems and other items known")
        }, function (e) { catalogAsked = false; Companion.log("poe2", "new search: no list of items: " + e) })
    }
    /// Opens one row of `catalog` as if it had been copied in the game.
    function find(row) {
        checkedText = ""
        error = ""
        result = null
        busy = true
        shown = true
        Companion.log("poe2", "new search: start")
        kit("setPrefs", [kitPrefs()]).then(function () { }, function () { })
        kit("find", [{ name: row.name, ns: row.ns, cat: row.cat, base: row.base }, league]).then(function (v) {
            busy = false
            if (!v || v.error) { Companion.log("poe2", "new search: " + (v ? v.error : "no result")); view = null; error = why(v ? v.error : "", v ? v.detail : ""); return }
            view = v
            if (v.league && v.league !== league) Poe2.setPref("league", JSON.stringify(v.league))
            if (v.atOnce || demo.indexOf("results") >= 0) search()
        }, function (e) { Companion.log("poe2", "new search: failed: " + e); if (e.message === "gone") return; busy = false; view = null; error = String(e.message || e) })
    }
    /// A search for any base of a kind leaves Runeforged and Runemastered
    /// bases out of what is shown, unless they were asked for (MN,
    /// 2026-12-28): the trade site has no filter for it, so the offers are
    /// dropped here by the name of their base and counted (`runeforgedHidden`).
    property bool noRuneforged: false
    function withoutRuneforged(r) {
        if (!r || !noRuneforged || !view || !view.blank || view.exact || r.kind !== "trade" || !r.listed) return r
        const keep = r.listed.filter(function (l) { return !/^(Runeforged|Runemastered) /.test(String(l.base || "")) })
        const out = {}
        for (const k in r) out[k] = r[k]
        out.runeforgedHidden = r.listed.length - keep.length
        out.listed = keep
        return out
    }
    function startBlank(spec) {
        noRuneforged = spec.exact === false && spec.runeforged === false
        checkedText = ""
        error = ""
        result = null
        busy = true
        shown = true
        Companion.log("poe2", "new search: start")
        kit("setPrefs", [kitPrefs()]).then(function () { }, function () { })
        kit("blank", [spec, league]).then(function (v) {
            busy = false
            if (!v || v.error) { Companion.log("poe2", "new search: " + (v ? v.error : "no result")); view = null; error = why(v ? v.error : "", v ? v.detail : ""); return }
            view = v
            if (v.league && v.league !== league) Poe2.setPref("league", JSON.stringify(v.league))
            // GC_DEMO=price,blank: two wanted mods from the base's pool.
            if (demo.indexOf("blank") >= 0 && possible) {
                const gs = possible.groups.filter(function (g) { return g.tiers.length > 0 && g.tiers[0].h.length > 0 })
                if (gs.length > 4) { want(gs[0], gs[0].tiers[0], false); want(gs[gs.length - 1], gs[gs.length - 1].tiers[0], true); want(gs[gs.length - 2], gs[gs.length - 2].tiers[0], true) }
            }
        }, function (e) { Companion.log("poe2", "new search: failed: " + e); if (e.message === "gone") return; busy = false; view = null; error = String(e.message || e) })
    }
    function setCorrupt(mode) { result = null; kit("setCorrupt", [mode]).then(function (v) { if (v) view = v }, function () { }) }
    function setExact(on) { result = null; kit("setExact", [on]).then(function (v) { if (v) view = v }, function () { }) }

    /// The pictures of the currencies prices are in: trade id -> address
    /// (asked of the kit's data once, with the first item or rates page).
    property var coins: ({})
    property bool coinsAsked: false
    readonly property var coinNames: ({ chaos: "Chaos Orb", exalted: "Exalted Orb", divine: "Divine Orb", annul: "Orb of Annulment", regal: "Regal Orb", vaal: "Vaal Orb", alch: "Orb of Alchemy", mirror: "Mirror of Kalandra" })
    function coin(id) { return coins[id] || "" }
    function loadCoins() {
        if (coinsAsked) return
        coinsAsked = true
        const ids = Object.keys(coinNames)
        kit("icons", [ids.map(function (i) { return coinNames[i] })]).then(function (m) {
            if (!m) { coinsAsked = false; return }
            const out = {}
            for (let i = 0; i < ids.length; i++) out[ids[i]] = m[coinNames[ids[i]]] || ""
            coins = out
        }, function () { coinsAsked = false })
    }

    /// The currency rates page: poe.ninja's overview ({ league, at, exalted,
    /// chaos, list }), null until it is there; asked when the page opens
    /// (the kit keeps it 30 minutes).
    property var rates: null
    property string ratesError: ""
    property bool ratesOff: false
    function loadRates() {
        ratesError = ""
        kit("setPrefs", [kitPrefs()]).then(function () { }, function () { })
        kit("rates", [league]).then(function (v) {
            ratesOff = !!(v && v.off)
            if (v && v.list) rates = v
            else if (v && v.error) ratesError = v.error
        }, function (e) { if (e.message !== "gone") ratesError = String(e.message || e) })
    }

    /// Other lists of poe.ninja's overview (Runes, Delirium, UncutGems …),
    /// each asked at most every 30 minutes; a promise of the kit's `market`.
    function market(types) {
        kit("setPrefs", [kitPrefs()]).then(function () { }, function () { })
        return kit("market", [league, types])
    }

    /// Says which unique an unidentified one is (several share a base, the
    /// game names only that): its filters are made anew and it is searched.
    function identify(refName) {
        if (!view || view.chosen === refName) return
        result = null
        error = ""
        kit("identify", [refName]).then(function (v) {
            if (!v) return
            Companion.log("poe2", "identify: chosen" + (v.atOnce ? ", searching at once" : ""))
            view = v
            if (v.atOnce) search()
        }, function () { })
    }

    function why(code, detail) {
        if (code === "leagues") return "The trade site gave no leagues" + (detail ? ": " + detail : "")
        if (code === "item.parse_error") return "This item could not be read"
        if (code === "item.unknown") return "Exiled Exchange 2's data does not know this item yet"
        if (code === "not_an_item") return "No item text"
        if (String(code).indexOf("item.wrong_language") === 0) return "Only English and German game texts can be read"
        return code || "Something went wrong"
    }

    function search() {
        if (!view) return
        busy = true
        error = ""
        Companion.log("poe2", "search: start")
        kit("search", [], function (r) { if (r) { Companion.log("poe2", "search: part of the results in"); result = withoutRuneforged(r) } }).then(function (r) {
            busy = false
            Companion.log("poe2", "search: done" + (r && r.error ? ", " + r.error : ""))
            if (r && r.error) error = r.error
            learnIcons(result)
        }, function (e) { Companion.log("poe2", "search: failed: " + e); if (e.message === "gone") return; busy = false; error = String(e.message || e) })
    }

    /// Every ticked line's bound 15% lower, and searched again.
    function searchLower() {
        if (!view || busy) return
        kit("lowerAll").then(function (v) { if (v) { view = v; result = null; search() } }, function () { })
    }

    /// Opens this search on the trade site in the person's browser (only on
    /// a click; MN, 2026-11-15).
    function openTrade() {
        if (!view) return
        kit("tradeLink").then(function (url) {
            if (!url || !Poe2.openTrade(url)) error = "The trade site could not be opened"
        }, function () { error = "The trade site could not be opened" })
    }

    function toggleStat(i) {
        const s = view && view.stats[i]
        if (!s) return
        result = null
        kit("setStat", [i, !s.disabled]).then(function (v) { if (v) view = v }, function () { })
    }
    /// A line's search range: min or max (a number, or null for none;
    /// undefined keeps that bound). Narrowing a line ticks it.
    function setRange(i, min, max) {
        const s = view && view.stats[i]
        if (!s) return
        result = null
        kit("setStat", [i, false, min === undefined ? "keep" : min, max === undefined ? "keep" : max]).then(function (v) { if (v) view = v }, function () { })
    }
    /// Listings (securable, available, any) or currency for this search.
    function setTrade(key, value) {
        if (!view) return
        result = null
        kit("setTrade", [key, value]).then(function (v) { if (v) view = v }, function () { })
    }
    /// The augment sockets asked for: at least `min`, at most `max`
    /// (null = no bound, undefined = as it is).
    function setSockets(min, max) {
        if (!view) return
        result = null
        kit("setSockets", [min === undefined ? "keep" : min, max === undefined ? "keep" : max]).then(function (v) { if (v) view = v }, function () { })
    }
    /// A base value of a search from nothing (Armour, Energy Shield, DPS …).
    function setBaseValue(key, min, max) {
        if (!view) return
        result = null
        kit("setBaseValue", [key, min === undefined ? "keep" : min, max === undefined ? "keep" : max]).then(function (v) { if (v) view = v }, function () { })
    }
    function toggleFilter(key) {
        const f = view && view.filters.find(function (x) { return x.key === key })
        // The rarity walks Not unique, Normal, Magic, Rare.
        if (f && f.cycle) { result = null; kit("setRarity", ["next"]).then(function (v) { if (v) view = v }, function () { }); return }
        if (!f || f.fixed) return
        result = null
        kit("setFilter", [key, !f.disabled]).then(function (v) { if (v) view = v }, function () { })
    }
    function close() {
        shown = false
        kit("clear").then(function () { }, function () { })
        view = null
        result = null
        error = ""
        busy = false
    }
    function chooseLeague(id) {
        Poe2.setPref("league", JSON.stringify(id))
        if (view) { result = null; kit("leagues", [id]).then(function () { search() }, function () { }) }
    }
    function loadLeagues() {
        kit("leagues", [league]).then(function (l) {
            leagues = l.list
            // Also when the saved league has ended: the kit then picked the
            // trade site's current one, and it is kept from now on.
            if (l.selected && l.selected !== league) Poe2.setPref("league", JSON.stringify(l.selected))
        }, function () { })
    }
    onShownChanged: { if (shown) loadCoins(); if (shown && leagues.length === 0) loadLeagues() }

    // GC_DEMO=price: a made-up check; the kit's process answers with
    // made-up listings (src/poe2_kit.rs DEMO, no network).
    // (Exiled Exchange 2's own test item, specs/Parser/items.ts.)
    readonly property string demoItem: "Item Class: Bows\nRarity: Rare\nOblivion Strike\nRider Bow\n--------\nPhysical Damage: 36-61\nElemental Damage: 27-36 (fire), 9-13 (cold), 5-82 (lightning)\nCritical Hit Chance: 5.00%\nAttacks per Second: 1.20\n--------\nRequires: Level 51, 103 (augmented) Dex\n--------\nItem Level: 80\n--------\n{ Prefix Modifier \"Shocking\" (Tier: 4) \u2014 Damage, Elemental, Lightning, Attack }\nAdds 5(1-5) to 82(62-89) Lightning Damage\n{ Prefix Modifier \"Scorching\" (Tier: 5) \u2014 Damage, Elemental, Fire, Attack }\nAdds 27(20-30) to 36(31-46) Fire Damage\n{ Prefix Modifier \"Icy\" (Tier: 8) \u2014 Damage, Elemental, Cold, Attack }\nAdds 9(6-9) to 13(10-15) Cold Damage\n{ Suffix Modifier \"of Radiance\" (Tier: 1) \u2014 Attack }\n+57(41-60) to Accuracy Rating\n15% increased Light Radius\n"
    // GC_DEMO=price,rosary,planner-verdict: the amulet MN bought on 2026-12-30
    // (the game's copy with Alt), judged against the build's amulet.
    readonly property string demoRosary: "Item Class: Amulets\nRarity: Rare\nWrath Rosary\nGold Amulet\n--------\nQuality (Caster Modifiers): +35% (augmented)\n--------\nRequires: Level 52\n--------\nItem Level: 80\n--------\n{ Implicit Modifier }\n12(12-20)% increased Rarity of Items found (implicit)\n--------\n{ Prefix Modifier \"Breach Lord's\" (Tier: 1) }\n+20% to Maximum Quality \u2014 Unscalable Value\n{ Prefix Modifier \"Lunar\" (Tier: 2) \u2014 Defences }\n+44(43-46) to Spirit\n{ Prefix Modifier \"Unassailable\" (Tier: 2) \u2014 Defences, Energy Shield }\n41(39-44)% increased maximum Energy Shield\n{ Suffix Modifier \"of the Sorcerer\" (Tier: 1) \u2014 Caster, Gem \u2014 35% Increased }\n+3 to Level of all Spell Skills\n{ Suffix Modifier \"of Legerdemain\" (Tier: 1) \u2014 Caster, Speed \u2014 35% Increased }\n24(21-24)% increased Cast Speed\n{ Suffix Modifier \"of the Genius\" (Tier: 3) \u2014 Attribute }\n+25(25-27) to Intelligence\n"
    // GC_DEMO=price,gloves: an armour piece with implicit, rune, prefixes and suffixes.
    // GC_DEMO=price,amulet / price,mast: an amulet with catalyst quality and
    // a staff with a mod of two lines (shaped as MN's of 2026-12-30);
    // with ",groups" two choice groups are made of the amulet's lines.
    readonly property string demoAmulet: "Item Class: Amulets\nRarity: Rare\nWrath Rosary\nGold Amulet\n--------\nQuality (Caster Modifiers): +35% (augmented)\n--------\nRequires: Level 52\n--------\nItem Level: 80\n--------\n{ Implicit Modifier }\n12(12-20)% increased Rarity of Items found (implicit)\n--------\n{ Prefix Modifier \"Flawless\" (Tier: 1) }\n+20% to Maximum Quality — Unscalable Value\n{ Prefix Modifier \"Lunar\" (Tier: 2) }\n+44(43-46) to Spirit\n{ Prefix Modifier \"Unassailable\" (Tier: 2) — Energy Shield }\n41(39-44)% increased maximum Energy Shield\n{ Suffix Modifier \"of the Sorcerer\" (Tier: 1) — Caster, Gem — 35% Increased }\n+3 to Level of all Spell Skills\n{ Suffix Modifier \"of Legerdemain\" (Tier: 1) — Caster, Speed — 35% Increased }\n24(21-24)% increased Cast Speed\n{ Suffix Modifier \"of the Genius\" (Tier: 3) — Attribute }\n+25(25-27) to Intelligence\n"
    readonly property string demoMast: "Item Class: Staves\nRarity: Rare\nWrath Mast\nGelid Staff\n--------\nRequires: Level 63\n--------\nSockets: S S S \n--------\nItem Level: 82\n--------\nCan have 1 additional Crafted Modifier (rune)\nGain 18% of Damage as Extra Cold Damage (rune)\n+1 to Level of all Spell Skills (rune)\n--------\nGrants Skill: Level 18 Freezing Shards\n--------\n{ Prefix Modifier \"Magister's\" (Tier: 1) — Caster, Gem }\n+5(4) to Level of all Spell Skills\n{ Prefix Modifier \"Electrocuting\" (Tier: 2) — Damage, Elemental, Lightning }\nGain 66(49-54)% of Damage as Extra Lightning Damage\n{ Crafted Prefix Modifier \"Essence\" (Tier: 3) }\n74(67-76)% more Spell Damage\n{ Suffix Modifier \"of Vigour\" (Tier: 1) — Mana }\n96(90-104)% increased Mana Regeneration Rate\n{ Suffix Modifier \"of Draining\" (Tier: 1) — Mana }\nGain 33(36-45) Mana per enemy killed\n{ Crafted Suffix Modifier \"of the Alloy\" (Tier: 1) }\nGain 13(11-16)% of Elemental Damage as Extra Cold Damage\n57(39-47)% increased Cast Speed\n--------\nSanctified\n"
    readonly property string demoGloves: "Item Class: Gloves\nRarity: Rare\nGrim Grip\nSpiked Bracers\n--------\nEvasion Rating: 631 (augmented)\n--------\nRequires: Level 78, 111 Dex\n--------\nSockets: S \n--------\nItem Level: 82\n--------\n+14% to Cold and Chaos Resistances (rune)\n--------\n{ Implicit Modifier }\nGain 1 Rage on Melee Hit (implicit)\n--------\n{ Prefix Modifier \"Agile\" (Tier: 2) \u2014 Defences }\n+120(111-130) to Evasion Rating\n{ Prefix Modifier \"Smouldering\" (Tier: 4) \u2014 Damage, Elemental, Fire, Attack }\nAdds 12(10-14) to 17(15-22) Fire damage to Attacks\n{ Suffix Modifier \"of the Ice\" (Tier: 3) \u2014 Elemental, Cold, Resistance }\n+33(31-35)% to Cold Resistance\n{ Suffix Modifier \"of Order\" (Tier: 4) \u2014 Chaos, Resistance }\n+11(9-12)% to Chaos Resistance\n{ Suffix Modifier \"of Plunder\" (Tier: 2) }\n17(15-18)% increased Rarity of Items found\n"
    // GC_DEMO=price,currency: a currency item (the exchange and poe.ninja's price).
    readonly property string demoCurrency: "Item Class: Stackable Currency\nRarity: Currency\nOrb of Annulment\n--------\nStack Size: 3/20\n--------\nRemoves a random modifier from an item\n--------\nRight click this item then left click a magic or rare item to apply it.\n"
    // GC_DEMO=price,unid[,chosen]: an unidentified unique whose base several uniques share.
    readonly property string demoUnid: "Item Class: Jewels\nRarity: Unique\nDiamond\n--------\nItem Level: 76\n--------\nUnidentified\n--------\nCorrupted\n--------\nPlace into an allocated Jewel Socket on the Passive Skill Tree. Right click to remove from the Socket.\n"
    // GC_DEMO=price,unique: a unique with its rolls (EE2's own test item).
    readonly property string demoUnique: "Item Class: Foci\nRarity: Unique\nThe Eternal Spark\nCrystal Focus\n--------\nEnergy Shield: 44 (augmented)\n--------\nRequires: Level 26, 43 (augmented) Int\n--------\nItem Level: 81\n--------\n{ Unique Modifier \u2014 Defences }\n66(50-70)% increased Energy Shield\n{ Unique Modifier \u2014 Mana }\n40% increased Mana Regeneration Rate while stationary\n{ Unique Modifier \u2014 Elemental, Lightning, Resistance }\n+26(20-30)% to Lightning Resistance\n{ Unique Modifier \u2014 Elemental, Lightning, Resistance }\n+5% to Maximum Lightning Resistance\n{ Unique Modifier \u2014 Mana }\n40% increased Mana Regeneration Rate\n"
    readonly property var demoRates: ({ league: "Standard", at: Date.now(), exalted: 480, chaos: 36, list: [
        { id: "mirror", name: "Mirror of Kalandra", divine: 620, exalted: 297600, chaos: 22320, change: 4, spark: [0, 1, 1.5, 2.4, 3, 3.6, 4], icon: "" },
        { id: "divine", name: "Divine Orb", divine: 1, exalted: 480, chaos: 36, change: 12, spark: [0, 2, 5, 4, 8, 10, 12], icon: "" },
        { id: "annul", name: "Orb of Annulment", divine: 0.21, exalted: 100.8, chaos: 7.56, change: -9, spark: [0, -2, -1, -5, -6, -8, -9], icon: "" },
        { id: "chaos", name: "Chaos Orb", divine: 0.0278, exalted: 13.3, chaos: 1, change: 30, spark: [0, 6, 9, 15, 22, 26, 30], icon: "" },
        { id: "exalted", name: "Exalted Orb", divine: 0.00208, exalted: 1, chaos: 0.075, change: -3, spark: [0, 1, -1, -2, -2, -3, -3], icon: "" },
        { id: "regal", name: "Regal Orb", divine: 0.0009, exalted: 0.43, chaos: 0.032, change: 0, spark: [0, 0, 1, 0, -1, 0, 0], icon: "" }] })
    function showDemo() {
        // GC_DEMO=price,belt,pick,coldtag: a belt's possible mods narrowed to the Cold tag.
        if (demo.indexOf("coldtag") >= 0) onlyTag = "cold"
        if (demo.indexOf("onlydes") >= 0) onlySource = "des"
        if (demo.indexOf("onlycorr") >= 0) onlySource = "corr"
        if (demo.indexOf("belt") >= 0) { shown = true; startBlank({ base: "Double Belt", itemLevel: 82, sockets: 0, corrupt: "no", exact: true }); return }
        if (demo.indexOf("blank") >= 0) { shown = true; startBlank({ base: "Vile Robe", itemLevel: 80, sockets: 2, corrupt: "no", exact: true }); return }
        // GC_DEMO=price,find: a unique jewel opened from the search from nothing.
        if (demo.indexOf("find") >= 0) { shown = true; find({ name: "Heart of the Well", ns: "UNIQUE", cat: "", base: "Diamond" }); return }
        if (demo.indexOf("new") >= 0) { shown = true; return }
        // GC_DEMO=price,rates: the rates page with made-up numbers.
        if (demo.indexOf("rates") >= 0) { shown = true; rates = demoRates; return }
        check(demo.indexOf("rosary") >= 0 ? demoRosary : demo.indexOf("amulet") >= 0 ? demoAmulet : demo.indexOf("mast") >= 0 ? demoMast : demo.indexOf("unique") >= 0 ? demoUnique : demo.indexOf("unid") >= 0 ? demoUnid : demo.indexOf("gloves") >= 0 ? demoGloves : demo.indexOf("currency") >= 0 ? demoCurrency : demo.indexOf("sanctified") >= 0 ? demoItem + "--------\nSanctified\n" : demoItem)
    }
}
