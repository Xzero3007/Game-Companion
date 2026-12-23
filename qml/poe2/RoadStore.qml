import QtQuick
import GameCompanion
import "roadkit.js" as RD

// The PoE 2 campaign roadmap's memory (MN, 2026-12-23): where the
// character is (the game's own log, read by the session tracker's watcher:
// areas and level-ups only, never chat) and what was ticked off. Kept in
// ~/.local/share/game-companion/poe2/session/roadmap.json.
QtObject {
    id: store
    property bool on: false
    property string demo: ""
    readonly property bool demoOn: demo.indexOf("roadmap") >= 0
    property bool shown: false
    /// The planner's store: the build's resistances and the next step.
    property var planner: null

    property var data: null
    property string error: ""
    property var state: RD.empty()
    /// The small strip over the game (its × or Settings hide it).
    property bool strip: true
    /// The act the window shows; follows the character until one is picked.
    property int pickedAct: 0
    readonly property int hereAct: data ? RD.actOf(data, state) : 1
    readonly property int act: pickedAct > 0 ? pickedAct : hereAct

    readonly property var now: data ? RD.now(data, state) : null
    readonly property var zones: data ? RD.zones(data, state, act) : []
    readonly property var here: data ? RD.zoneOf(data, state.zone) : null
    readonly property var tasks: {
        if (!data) return []
        const s = state
        const a = act
        const ids = {}
        for (let i = 0; i < data.zones.length; i++) if (data.zones[i].a === a) ids[data.zones[i].id] = data.zones[i].n
        return data.tasks.filter(function (t) { return ids[t.z] }).map(function (t) { return { id: t.id, what: t["do"], gives: t.gives, zone: ids[t.z], done: !!s.done[t.id] } })
    }
    readonly property string pace: here && !here.town ? RD.pace(state.level, here.l) : ""
    /// The build's resistances in the shown act: [{ name, value, fine }].
    readonly property var brief: demoOn ? ({ stats: { FireResist: 71, ColdResist: 54, LightningResist: 86 }, penalty: 60 }) : planner && planner.prefs ? planner.prefs.plannerBrief || null : null
    readonly property var resistances: brief ? RD.resistances(brief.stats, brief.penalty === undefined ? 60 : brief.penalty, act) : []

    /// The strip shows in the campaign only: an area of the road was the
    /// last one entered.
    readonly property bool stripWanted: strip && !!now && ((on && !!here) || demoOn)

    function load() {
        if (data) return true
        const text = Poe2.dataFile("reference.json")
        if (!text) { error = "The roadmap's data is missing (reference.json)."; return false }
        try { data = JSON.parse(text) } catch (e) { error = "The roadmap's data could not be read."; return false }
        return true
    }
    function keep() { if (!demoOn) Poe2Log.keep("roadmap", JSON.stringify({ state: state, strip: strip })) }
    function change(fn) {
        const s = JSON.parse(JSON.stringify(state))
        const r = fn(s) || s
        state = r
        keep()
    }
    /// "Done, next": the task is ticked, or an area without one counts as seen.
    function next() {
        const n = now
        if (n && n.task) change(function (s) { s.done[n.task] = true })
    }
    function tick(id, on) { change(function (s) { if (on) s.done[id] = true; else delete s.done[id] }) }
    function startOver() { change(function (s) { return RD.empty() }); pickedAct = 0 }
    function setStrip(on) { strip = on; keep() }

    onOnChanged: if (on) load()
    onShownChanged: if (shown) { load(); pickedAct = 0 }
    property Connections log: Connections {
        target: Poe2Log
        function onHeard(text) {
            if (!store.on || store.demoOn || !store.load()) return
            let list
            try { list = JSON.parse(text) } catch (e) { return }
            if (!Array.isArray(list)) return
            const wanted = list.filter(function (e) { return e && ((e.k === "area" && e.id) || e.k === "level") })
            if (!wanted.length) return
            store.change(function (s) { for (let i = 0; i < wanted.length; i++) s = RD.apply(store.data, s, wanted[i]); return s })
        }
    }
    Component.onCompleted: {
        if (demoOn) {
            load()
            state = { v: 1, char: "Demo", level: 22, zone: "G2_4_1", far: { 1: "G1_15", 2: "G2_4_1" }, done: { "G1_2:1": true, "G1_11:1": true, "G1_12:1": true, "G1_13_1:1": true, "G1_15:1": true } }
            if (demo.indexOf("roadmap-strip") < 0) Qt.callLater(function () { store.shown = true })
            return
        }
        try {
            const k = JSON.parse(Poe2Log.load("roadmap") || "null")
            if (k && k.state && k.state.done && k.state.far) state = k.state
            if (k && k.strip === false) strip = false
        } catch (e) { }
        if (on) load()
    }
}
