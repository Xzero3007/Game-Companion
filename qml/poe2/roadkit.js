.pragma library

// The PoE 2 campaign roadmap's rules (MN, 2026-12-23, after 9SKY Overlay):
// where you are (the game's log names the area), what there is to do for
// good there, and what comes next. The areas and tasks are
// data/poe2/reference.json's. No Qt here: tested by
// tools/poe2-roadmap-test.js.

/// What the campaign takes off fire, cold and lightning resistance, and
/// what to aim for (Path of Building's own list; the last one is maps).
var PENALTY = [
    { where: "Act 1", off: 0, want: "not needed yet", min: 0 },
    { where: "Act 2", off: 10, want: "all above zero", min: 0 },
    { where: "Act 3", off: 20, want: "all 30% or more", min: 30 },
    { where: "Act 4", off: 30, want: "all 50% or more", min: 50 },
    { where: "Act 5", off: 40, want: "close to 75%", min: 60 },
    { where: "Act 6", off: 50, want: "all 75%", min: 75 },
    { where: "Maps", off: 60, want: "75% before maps", min: 75 }
]

function empty() { return { v: 1, char: "", level: 0, zone: "", far: {}, done: {} } }

/// The area an id of the log means ("G2_3a" is the Halani Gates too).
function zoneOf(data, id) {
    var z = (data && data.zones) || []
    var plain = String(id || "").replace(/^C_/, "")
    var plainer = plain.replace(/^(G\d+_.*\d)[a-z]$/, "$1")
    for (var i = 0; i < z.length; i++) if (z[i].id === plain) return z[i]
    for (var k = 0; k < z.length; k++) if (z[k].id === plainer || z[k].id.replace(/[a-z]$/, "") === plainer) return z[k]
    return null
}
function indexOf(data, id) {
    for (var i = 0; i < data.zones.length; i++) if (data.zones[i].id === id) return i
    return -1
}
/// The act shown: the current area's, else 1.
function actOf(data, state) {
    var z = zoneOf(data, state.zone)
    return z ? z.a : 1
}

/// One event of the log (src/poe2_log.rs): the area entered, a level-up.
/// Another character's level-up below the kept level starts a new road.
function apply(data, state, ev) {
    if (ev.k === "area" && ev.id) {
        var z = zoneOf(data, ev.id)
        if (!z) { state.zone = ""; return state }
        // Somebody new on the first beach: the road starts again.
        if (z.id === "G1_1" && state.level > 5) state = empty()
        state.zone = z.id
        if (!z.town) {
            var at = indexOf(data, z.id)
            var before = state.far[z.a]
            if (before === undefined || indexOf(data, before) < at) state.far[z.a] = z.id
        }
    } else if (ev.k === "level") {
        if (state.char && ev.char && state.char !== ev.char) { var zone = state.zone; state = empty(); state.zone = zone }
        state.char = ev.char || state.char
        state.level = Number(ev.level) || state.level
    }
    return state
}

function tasksIn(data, id) { return data.tasks.filter(function (t) { return t.z === id }) }

/// An act's areas in order: { id, n, l, side, state: "done"|"here"|"ahead",
/// word (what there is for good), open (still to do there) }.
function zones(data, state, act) {
    var here = zoneOf(data, state.zone)
    var far = state.far[act] ? indexOf(data, state.far[act]) : -1
    var later = false
    for (var a in state.far) if (Number(a) > act) later = true
    var out = []
    for (var i = 0; i < data.zones.length; i++) {
        var z = data.zones[i]
        if (z.a !== act || z.town) continue
        var t = tasksIn(data, z.id)
        var words = [], open = 0
        for (var k = 0; k < t.length; k++) { if (!state.done[t[k].id]) { open++; words.push(t[k].word) } }
        out.push({ id: z.id, n: z.n, l: z.l, side: !!z.side, state: here && here.id === z.id ? "here" : later || i < far || (i === far && !(here && here.a === act)) ? "done" : i === far ? "here" : "ahead",
                   word: words.length ? words.join(", ") : t.length ? t[0].word : "", open: open, all: t.length })
    }
    // Only one area is "here".
    if (here && here.a === act && !here.town) for (var o = 0; o < out.length; o++) if (out[o].state === "here" && out[o].id !== here.id) out[o].state = "done"
    return out
}

/// What to do now: { title, sub, task (its id, or ""), passed } for the
/// current area, else for one passed by in this act, else the way on.
function now(data, state) {
    if (!data) return null
    var here = zoneOf(data, state.zone)
    var act = here ? here.a : 1
    var list = zones(data, state, act)
    function of(z, passed) {
        var t = tasksIn(data, z.id).filter(function (x) { return !state.done[x.id] })[0]
        if (!t) return null
        return { act: act, task: t.id, zone: z.n, title: t["do"], gives: t.gives, passed: passed }
    }
    var i, got
    for (i = 0; i < list.length; i++) if (here && list[i].id === here.id && list[i].open) return of(list[i], false)
    var at = -1
    for (i = 0; i < list.length; i++) if (list[i].state !== "ahead") at = i
    for (i = 0; i <= at; i++) if (list[i].open) { got = of(list[i], list[i].state === "done"); if (got) return got }
    // Nothing left behind: the next thing worth a stop, and the way there.
    var next = null, goal = null
    for (i = at + 1; i < list.length; i++) { if (!next && !list[i].side) next = list[i]; if (!goal && list[i].open) goal = of(list[i], false) }
    if (goal && next && goal.zone !== next.n && !side(list, goal.zone)) return { act: act, task: "", zone: next.n, title: "Go on to " + next.n, gives: "", then: goal, passed: false }
    if (goal) return goal
    if (next) return { act: act, task: "", zone: next.n, title: "Go on to " + next.n, gives: "", passed: false }
    return { act: act, task: "", zone: "", title: act < 6 ? "Finish Act " + act : "Finish the campaign: maps come next", gives: "", passed: false }
}
function side(list, name) { for (var i = 0; i < list.length; i++) if (list[i].n === name) return list[i].side; return false }

/// How the character's level stands against the area's.
function pace(level, zoneLevel) {
    if (!(level > 0) || !(zoneLevel > 0)) return ""
    // The game's own safe range: three levels and one more every sixteen.
    var room = 3 + Math.floor(level / 16)
    if (level < zoneLevel - room) return "far below the area: play an earlier one again"
    if (level < zoneLevel - 2) return "a little low: kill more on the way"
    if (level > zoneLevel + room) return "above the area: hurry on, it gives less now"
    return "right on time"
}

/// The three resistances at an act, from the planner's build. PoB counts
/// them with the penalty set there (`penalty`, 60 for maps).
function resistances(stats, penalty, act) {
    if (!stats) return []
    var p = PENALTY[Math.max(0, Math.min(PENALTY.length - 1, act - 1))]
    var names = [["FireResist", "Fire"], ["ColdResist", "Cold"], ["LightningResist", "Lightning"]]
    var out = []
    for (var i = 0; i < names.length; i++) {
        if (stats[names[i][0]] === undefined) continue
        var v = Math.round(Math.min(75, stats[names[i][0]] + (penalty - p.off)))
        out.push({ name: names[i][1], value: v, fine: v >= p.min })
    }
    return out
}
