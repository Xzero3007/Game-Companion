import QtQuick
import GameCompanion
import "filterkit.js" as FK
import "craftkit.js" as CK

// The PoE 2 loot filter helper's brain (MN, 2026-12-23): the person's
// filter file, the item copied while the window shows, what the filter
// does with it, and a rule of their own on top. The file is read and
// written by src/poe2_filter.rs (a copy is kept first, only the part
// between Game Companion's marks changes).
QtObject {
    id: store
    property bool on: false
    property string demo: ""
    readonly property bool demoOn: demo.split(",").indexOf("filter") >= 0
    property bool shown: false
    /// The crafting helper (its bases name a magic item's base).
    property var craft: null

    readonly property var prefs: { try { return JSON.parse(Poe2.prefs) } catch (e) { return {} } }
    /// The filters found: [{ path, name, online, active }]; the chosen one.
    property var filters: []
    property bool looked: false
    property string path: ""
    readonly property var file: { for (let i = 0; i < filters.length; i++) if (filters[i].path === path) return filters[i]; return path ? { path: path, name: path.split("/").pop().replace(/\.filter$/, ""), online: false, active: false } : null }

    /// The copied item, the rule being made ({ whole, rarity, look }).
    property var item: null
    property var pick: null
    /// src/poe2_filter.rs's answer: { now, after, own, undo, online }.
    property var view: null
    property int run: 0
    property string error: ""
    property string note: ""
    property bool busy: false

    function find() { looked = false; Poe2Files.findFilters() }
    function choose(p) {
        path = p
        if (!demoOn) Poe2.setPref("filter", JSON.stringify({ path: p }))
        note = ""
        pick = null
        ask()
    }
    /// Another of the filters, one after the other.
    function nextFilter() {
        if (filters.length < 2) return
        let i = 0
        while (i < filters.length && filters[i].path !== path) i++
        choose(filters[(i + 1) % filters.length].path)
    }

    function read(text) {
        if (craft && !craft.load()) return
        const it = CK.parseItem(String(text), craft && craft.data ? craft.data.bases : {})
        if (it.error) { error = it.error === "other_language" ? "This copy is not in English: a filter names items in English." : "That copy is not an item."; return }
        error = ""
        note = ""
        item = FK.item(text, it)
        pick = null
        ask()
    }
    function ask() {
        if (!path || !item) { view = null; if (path) { run++; Poe2Files.viewFilter(run, path, "null", "null") } return }
        run++
        Poe2Files.viewFilter(run, path, JSON.stringify(item), JSON.stringify(pick ? FK.rule(item, pick) : null))
    }
    property Timer soon: Timer { interval: 60; onTriggered: store.ask() }
    /// A change of the rule: `fn` gets a copy of it.
    function set(fn) {
        if (!pick) return
        const p = JSON.parse(JSON.stringify(pick))
        fn(p)
        pick = p
        soon.restart()
    }
    function save() {
        if (!item || !pick || busy) return
        busy = true
        Poe2Files.changeFilter(path, JSON.stringify(FK.rule(item, pick)), false)
    }
    function undo() { if (!busy) { busy = true; undoing = true; Poe2Files.changeFilter(path, "", false) } }
    function drop(rule) { if (!busy) { busy = true; Poe2Files.changeFilter(path, JSON.stringify(rule), true) } }
    property bool undoing: false
    /// The chat command that makes the game read the filter again.
    signal reloadWanted

    property Connections files: Connections {
        target: Poe2Files
        function onFiltersFound(text) {
            store.looked = true
            try { store.filters = JSON.parse(text) } catch (e) { store.filters = [] }
            const kept = store.prefs.filter ? store.prefs.filter.path : ""
            const active = store.filters.length && store.filters[0].active ? store.filters[0].path : ""
            if (!store.path) store.path = active || kept || (store.filters.length ? store.filters[0].path : "")
            store.ask()
        }
        function onFilterViewed(id, text) {
            if (id !== store.run) return
            const v = JSON.parse(text)
            store.error = v.error || ""
            if (v.error) { store.view = null; return }
            store.view = v
            if (store.item && !store.pick) { store.pick = FK.start(store.item, v.now); store.ask() }
        }
        function onFilterChanged(p, why) {
            store.busy = false
            if (why) { store.error = why; store.undoing = false; return }
            store.error = ""
            const moved = p !== store.path
            store.note = store.undoing ? "Undone." : moved ? "The website's filter would be written anew by the game, so your rule is in a copy: choose \"" + p.split("/").pop().replace(/\.filter$/, "") + "\" once in the game under Options → Game → Item Filter." : "Saved."
            store.undoing = false
            store.reloadWanted()
            if (moved) { store.path = p; Poe2.setPref("filter", JSON.stringify({ path: p })); Poe2Files.findFilters() }
            store.ask()
        }
        function onPicked(kind, value, why) {
            if (kind !== "filter") return
            if (why) store.error = why
            if (value) store.choose(value)
        }
    }
    property Connections copies: Connections {
        target: Poe2
        function onCopied(text) { if (store.on && store.shown) store.read(text) }
    }
    onOnChanged: if (!on && !demoOn) shown = false
    onShownChanged: if (shown) { note = ""; error = ""; if (!demoOn) find() }
    // GC_DEMO=filter: made-up gloves and a small filter's answer (nothing
    // is read or written).
    Component.onCompleted: if (demoOn) Qt.callLater(function () {
        store.shown = true
        store.looked = true
        store.filters = [{ path: "/demo/Endgame.filter", name: "Endgame", online: false, active: true }]
        store.path = "/demo/Endgame.filter"
        store.item = { "class": "Gloves", base: "Spiked Bracers", rarity: "Rare", name: "Grim Grip", level: 82, quality: 0, sockets: 1, stack: 1, tier: 0, gem: 0, corrupted: false }
        store.pick = FK.start(store.item, null)
        store.run++
        store.view = { now: { look: { show: true, size: 28, text: "#ffff77", ground: "#1c1b10", border: "#6b6a35", sound: 0, icon: "", beam: "" }, line: 412, why: "Rare gear, low value", own: false, unsure: "" }, after: { look: store.pick.look, own: true }, own: [{ base: "Sapphire Ring", "class": "Rings", rarity: "Rare", look: { show: true, size: 45 } }], undo: true, online: false }
    })
}
