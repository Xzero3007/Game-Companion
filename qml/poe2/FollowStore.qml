import QtQuick
import GameCompanion

// Builds found on the sites and the one followed (MN, 2026-12-23): what the
// person copied there (a Path of Building code or a link to one) or saved
// as a file is looked at by the planner's engine; followed, its points,
// skills and gear are kept here, and the planner's open build (the
// person's own character) is measured against it. Nothing is fetched by
// itself: a link is loaded once, when it is taken over. Kept in
// ~/.local/share/game-companion/poe2/session/follow.json.
QtObject {
    id: store
    property string demo: ""
    readonly property bool demoOn: demo.indexOf("planner-find") >= 0 || demo.indexOf("planner-follow") >= 0
    property var planner: null
    /// The roadmap's store: the character's level from the game's log.
    property var road: null

    readonly property var sites: [
        { id: "ninja", name: "poe.ninja", what: "What the players at the top really wear and use.", how: "Open a character there and copy its Path of Building code.", url: "https://poe.ninja/poe2/builds", host: "poe.ninja" },
        { id: "mobalytics", name: "Mobalytics", what: "Written guides, step by step, from level 1 to maps.", how: "In a guide: download its build file, then \"Build file\" below.", url: "https://mobalytics.gg/poe-2/builds", host: "mobalytics.gg" },
        { id: "maxroll", name: "Maxroll", what: "Guides for levelling and for maps.", how: "In a guide: copy its Path of Building link or code.", url: "https://maxroll.gg/poe2/build-guides", host: "maxroll.gg" }
    ]
    /// "find", "follow" or "mine": the BUILDS tab's page.
    property string page: "mine"

    /// What was just taken over: the engine's `look` with `from`, or null.
    property var found: null
    property bool busy: false
    property string error: ""
    property string from: ""

    /// The followed build: { name, from, file, plan } or null.
    property var follow: null
    /// The engine's `ahead` for the open build, or null.
    property var ahead: null
    readonly property string ascendancy: follow ? follow.plan.ascendancy : ""
    readonly property int percent: ahead && ahead.total > 0 ? Math.floor(100 * ahead.done / ahead.total) : 0
    /// The open build is the followed one itself: there is no own character yet.
    readonly property bool needsOwn: !!follow && !!planner && (!planner.build || (planner.source !== "" && planner.source === follow.file))
    readonly property int level: road && road.state.level > 0 ? road.state.level : planner && planner.build ? planner.build.level : 1

    /// What the next step is, in a few words (the roadmap shows it): "".
    readonly property string hint: {
        const a = ahead
        if (!a || !a.build || a.other) return ""
        if (a.free > 0 && a.next.length) return a.free + (a.free === 1 ? " point" : " points") + " free: take " + names(a.next, 2)
        for (let i = 0; i < a.skills.length; i++) if (a.skills[i].now) return a.skills[i].support ? a.skills[i].skill + " needs " + a.skills[i].name : "Get the skill " + a.skills[i].name
        return ""
    }
    /// The notable points of a list, else what kind they are.
    function names(list, most) {
        const out = []
        for (let i = 0; i < list.length && out.length < most; i++) if (list[i].kind === "Notable" || list[i].kind === "Keystone") out.push(list[i].name)
        return out.length ? out.join(", ") : list.length ? list[Math.min(list.length, 3) - 1].name : ""
    }
    /// What the followed build wears in a slot, or null.
    function gearFor(slot) {
        const g = follow ? follow.plan.gear : []
        for (let i = 0; i < g.length; i++) if (g[i].slot === slot) return g[i]
        return null
    }

    // ------------------------------------------------------- taking over

    /// The text just copied in the browser (read only on this click).
    function takeCopied(win) {
        error = ""
        const text = win.clipboardText()
        const kind = Poe2Files.kindOf(text)
        if (kind === "code") look(text, "a copied code")
        else if (kind === "link") {
            busy = true
            const m = /^\s*https:\/\/([^/]+)/.exec(text)
            from = m ? m[1] : "a link"
            Poe2Files.loadLink(text)
        } else error = text ? "What you copied is no Path of Building code and no link to one." : "Nothing copied. Unlock the overlay (its key or the lock in the bar), then press this again."
    }
    /// One click (MN, 2026-12-24): what was just copied on a site becomes the
    /// newer state of the person's own build `file`.
    property string updating: ""
    function updateCopied(win, file) {
        if (!planner || planner.busy || updating) return
        const text = win.clipboardText()
        const kind = Poe2Files.kindOf(text)
        planner.error = ""
        if (kind === "code") planner.renew(text, file)
        else if (kind === "link") { updating = file; Poe2Files.loadLink(text) }
        else planner.error = text ? "What you copied is no Path of Building code and no link to one. On poe.ninja, open your character and copy its Path of Building code." : "Nothing copied yet. Copy your character's Path of Building code on poe.ninja, then press this again."
    }
    function look(text, where) {
        if (!planner) return
        busy = true
        error = ""
        found = null
        planner.engine("look", { text: text }).then(function (r) {
            store.busy = false
            r.from = where
            store.found = r
            // The engine put the open build back: its undo starts anew.
            if (store.planner.build) store.planner.engine("summary").then(function (b) { store.planner.build = b }, function () { })
        }, function (e) { store.busy = false; store.error = String(e.message || e) })
    }
    function nameOf(f) { return !f ? "" : f.name || (f.plan.skills.length ? f.plan.skills[0].name + " " : "") + (f.plan.ascendancy || f.plan.class) }
    readonly property string foundName: nameOf(found)
    function onlyLook() {
        if (!found || !planner) return
        planner.load(found.code, foundName)
        found = null
    }
    /// The person's own builds of that class, the one marked as theirs
    /// first: what was copied can be the newer state of one of them, also
    /// when another build is open.
    readonly property var renewable: {
        if (!found || !planner) return []
        let mine = ""
        try { mine = JSON.parse(Poe2.prefs).plannerMine || "" } catch (e) { }
        return planner.ofClass(found.plan.class, mine || planner.source, follow ? follow.file : "")
    }
    function renew(file) {
        if (!found || !planner || !file) return
        planner.renew(found.code, file)
        found = null
    }
    property Connections names: Connections {
        target: store.planner
        function onRenamed(from, to) { if (store.follow && store.follow.file === from) store.setFollow(Object.assign({}, store.follow, { file: to })) }
    }
    function startFollowing() {
        if (!found || !planner) return
        const f = found, name = foundName
        busy = true
        planner.engine("keep", { code: f.code, name: name }).then(function (k) {
            store.busy = false
            store.setFollow({ name: name, from: f.from, file: k.file, plan: f.plan })
            store.found = null
            store.page = "follow"
            store.planner.listBuilds(null)
        }, function (e) { store.busy = false; store.error = String(e.message || e) })
    }
    function setFollow(f) {
        follow = f
        ahead = null
        if (!demoOn) Poe2Log.keep("follow", JSON.stringify(f))
        measure()
    }

    // --------------------------------------------------------- following

    function measure() {
        if (!follow || !planner || !planner.build || needsOwn || planner.engineState !== "ready") { if (!follow || needsOwn) ahead = null; return }
        const f = follow
        planner.engine("ahead", { plan: f.plan }).then(function (r) { if (store.follow === f) store.ahead = r }, function () { })
    }
    property Timer soon: Timer { interval: 300; onTriggered: store.measure() }
    /// The person's own character starts as the followed one's class.
    function startOwn() { if (follow && planner) { planner.create("My " + (follow.plan.ascendancy || follow.plan.class), follow.plan.class, follow.plan.ascendancy, level) } }
    /// The next points are taken in the planner's build too.
    function tookPoints() {
        if (!ahead || !planner || planner.busy || !ahead.next.length) return
        const a = ahead
        planner.busy = true
        planner.engine("takeall", { nodes: a.free > 0 ? a.next.slice(0, a.free) : a.next, attribute: planner.attribute }).then(planner.edited, planner.fail)
    }
    function gotGem(g) {
        if (!planner || planner.busy) return
        planner.busy = true
        planner.engine("addgem", { group: g.group, gem: g.id }).then(planner.edited, planner.fail)
    }

    property Connections files: Connections {
        target: Poe2Files
        function onLinked(code, why) {
            if (store.updating) {
                const file = store.updating
                store.updating = ""
                if (why) store.planner.error = why; else store.planner.renew(code, file)
                return
            }
            store.busy = false
            if (why) { store.error = why; return }
            store.look(code, store.from)
        }
        function onPicked(kind, value, why) {
            if (kind !== "build") return
            if (why) store.error = why
            if (value) store.look(value, "a build file")
        }
    }
    property Connections builds: Connections {
        target: store.planner
        function onBuildChanged() { store.soon.restart() }
    }
    Component.onCompleted: {
        if (demoOn) { page = demo.indexOf("planner-follow") >= 0 ? "follow" : "find"; return }
        try {
            const f = JSON.parse(Poe2Log.load("follow") || "null")
            if (f && f.plan && f.plan.nodes) { follow = f; page = "follow" }
        } catch (e) { }
    }
    // GC_DEMO=planner-find: the test character as just copied;
    // planner-follow: followed by a fresh character of level 22.
    property bool demoDone: false
    property Connections demoRun: Connections {
        target: store.demoOn ? store.planner : null
        function onBuildChanged() {
            if (store.demoDone || !store.planner.build) return
            store.demoDone = true
            store.planner.engine("code").then(function (r) { store.look(r.code, "poe.ninja") }, function () { })
        }
    }
    onFoundChanged: if (demoOn && found && demo.indexOf("planner-follow") >= 0) {
        const f = found
        follow = { name: nameOf(f), from: f.from, file: "", plan: f.plan }
        planner.engine("new", { "class": f.plan.class, ascendancy: f.plan.ascendancy, level: 22 }).then(function (b) { store.planner.loaded(b, "") }, function () { })
    }
}
