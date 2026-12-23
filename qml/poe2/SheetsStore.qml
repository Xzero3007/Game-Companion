import QtQuick
import GameCompanion
import "roadkit.js" as RD

// The PoE 2 cheat sheets' memory (MN, 2026-12-23): which sheet shows and
// the person's own notes and pictures. Kept in
// ~/.local/share/game-companion/poe2/session/sheets.json, the pictures in
// ~/.local/share/game-companion/poe2/sheets.
QtObject {
    id: store
    property bool on: false
    property string demo: ""
    readonly property bool demoOn: demo.indexOf("sheets") >= 0
    property bool shown: false
    /// The roadmap's store (the act you are in, what is done) and the
    /// waystone checker's (what your build should avoid).
    property var road: null
    property var waystones: null

    /// "resistances", "rewards", "waystones" or "notes".
    property string tab: "resistances"
    /// [{ text }] and [{ pic }] in order.
    property var notes: []
    property string error: ""
    property bool read: false

    readonly property var table: RD.PENALTY
    /// The row of the act you are in (after the campaign: maps).
    readonly property int hereRow: !road || (!road.here && !road.demoOn && road.state.level < 60) ? -1 : road.here ? road.here.a - 1 : road.state.level >= 60 ? 6 : 1
    /// What the campaign gives for good: [{ act, list: [{ what, gives, zone, done }] }].
    readonly property var rewards: {
        const d = road ? road.data : null
        if (!d) return []
        const where = {}
        for (let i = 0; i < d.zones.length; i++) where[d.zones[i].id] = d.zones[i]
        const out = []
        for (let k = 0; k < d.tasks.length; k++) {
            const t = d.tasks[k], z = where[t.z]
            if (!z || !t.gives) continue
            if (!out.length || out[out.length - 1].act !== z.a) out.push({ act: z.a, list: [] })
            out[out.length - 1].list.push({ id: t.id, what: t["do"], gives: t.gives, zone: z.n, done: !!road.state.done[t.id] })
        }
        return out
    }
    /// The waystone mods that do not fit the build: [{ text, why }].
    readonly property var avoid: {
        const w = waystones
        if (!w || !w.data) return []
        const out = []
        for (let i = 0; i < w.data.mods.length; i++) {
            const m = w.data.mods[i], a = w.advice[m.id]
            if (a && a.level === "bad") out.push({ text: m.text, why: a.why || "" })
        }
        return out
    }

    function load() {
        if (road) road.load()
        if (waystones) waystones.load()
        if (read) return
        read = true
        if (demoOn) return
        try {
            const k = JSON.parse(Poe2Log.load("sheets") || "null")
            if (k && Array.isArray(k.notes)) notes = k.notes.filter(function (n) { return n && (typeof n.text === "string" || typeof n.pic === "string") })
            if (k && k.tab) tab = String(k.tab)
        } catch (e) { }
    }
    function keep() { if (!demoOn && read) Poe2Log.keep("sheets", JSON.stringify({ tab: tab, notes: notes })) }
    function pickTab(id) { tab = id; error = ""; keep() }

    function add(note) { notes = notes.concat([note]); keep() }
    function setText(index, text) {
        if (!notes[index] || notes[index].text === text) return
        const list = notes.slice()
        list[index] = { text: String(text).slice(0, 20000) }
        // Kept without a new model: the text being written keeps the cursor.
        notes = list
        keep()
    }
    function drop(index) {
        const n = notes[index]
        if (!n) return
        if (n.pic) Poe2Files.dropSheet(n.pic)
        notes = notes.filter(function (x, i) { return i !== index })
        keep()
    }
    function move(index) {
        if (index < 1) return
        const list = notes.slice()
        const n = list.splice(index, 1)[0]
        list.splice(index - 1, 0, n)
        notes = list
        keep()
    }
    /// A picture just copied (a screenshot), else one picked as a file.
    function pastePicture(win) {
        error = ""
        const at = Poe2Files.newSheet().split("\n")
        if (at.length === 2 && win.saveClipboardPicture(at[1])) add({ pic: at[0] })
        else error = "No picture was copied. Take a screenshot and copy it first, with the overlay unlocked."
    }
    property Connections files: Connections {
        target: Poe2Files
        function onPicked(kind, value, why) {
            if (kind !== "picture") return
            store.error = why
            if (value) store.add({ pic: value })
        }
    }
    onOnChanged: if (!on && !demoOn) shown = false
    onShownChanged: if (shown) load()
    // GC_DEMO=sheets, sheets-rewards, sheets-waystones, sheets-notes.
    Component.onCompleted: if (demoOn) Qt.callLater(function () {
        const m = /sheets-(\w+)/.exec(store.demo)
        if (m) store.tab = m[1]
        store.notes = [{ text: "Trial of the Sekhemas: the last boss leaves traps on the floor. Keep moving left.\nAlways keep 2 Exalted Orbs back." }, { text: "Uncut gems to keep: level 19 and up." }]
        store.shown = true
    })
}
