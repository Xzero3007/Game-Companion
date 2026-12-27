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
        { id: "ninja", name: "poe.ninja", what: "What the players at the top really wear and use.", how: "Open a character there and copy its Path of Building code (\"Copy PoB code\").", url: "https://poe.ninja/poe2/builds", host: "poe.ninja" },
        { id: "mobalytics", name: "Mobalytics", what: "Written guides, step by step, from level 1 to maps.", how: "In a guide: copy its Path of Building code, or download its build file and use \"Build file\" below.", url: "https://mobalytics.gg/poe-2/builds", host: "mobalytics.gg" },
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
    function look(text, where, name, page) {
        if (!planner) return
        busy = true
        error = ""
        found = null
        planner.engine("look", { text: text }).then(function (r) {
            store.busy = false
            r.from = where
            if (name) r.name = name
            r.page = page || ""
            store.found = r
            // The engine put the open build back: its undo starts anew.
            if (store.planner.build) store.planner.engine("summary").then(function (b) { store.planner.build = b }, function () { })
        }, function (e) { store.busy = false; store.error = String(e.message || e) })
    }
    function nameOf(f) { return !f ? "" : f.name || (f.plan.skills.length ? f.plan.skills[0].name + " " : "") + (f.plan.ascendancy || f.plan.class) }
    readonly property string foundName: nameOf(found)
    function onlyLook() {
        if (!found || !planner) return
        const page = found.page
        planner.load(found.code, foundName, function (file) { if (page) store.setPage(file, page) })
        found = null
    }
    /// The person's own builds of that class, the one marked as theirs
    /// first: what was copied can be the newer state of one of them, also
    /// when another build is open.
    readonly property var renewable: {
        if (!found || !planner) return []
        const list = planner.ofClass(found.plan.class, mine || planner.source, follow ? follow.file : "")
        // The build this page was taken for before comes first.
        const page = found.page
        if (page) list.sort(function (a, b) { return (store.pages[b.file] === page) - (store.pages[a.file] === page) })
        return list
    }
    function renew(file) {
        if (!found || !planner || !file) return
        if (found.page) setPage(file, found.page)
        planner.renew(found.code, file, file !== mine)
        found = null
    }
    property Connections names: Connections {
        target: store.planner
        function onRenamed(from, to) { if (store.follow && store.follow.file === from) store.setFollow(Object.assign({}, store.follow, { file: to })) }
    }
    /// What was taken over is the newer state of the followed build.
    readonly property bool followRenewable: !!found && !!follow && !!follow.file && !!follow.plan && found.plan.class === follow.plan.class
    function renewFollow() {
        if (!followRenewable || !planner) return
        const f = found
        found = null
        renewFrom(f.code, { file: follow.file, role: "follow" }, f.from)
        if (f.page) setPage(follow.file, f.page)
    }
    function startFollowing() {
        if (!found || !planner) return
        const f = found, name = foundName
        busy = true
        planner.engine("keep", { code: f.code, name: name }).then(function (k) {
            store.busy = false
            if (f.page) store.setPage(k.file, f.page)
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

    // ------------------------------------- a build's page (MN, 2026-12-24)
    // Each build can keep the page it comes from (a Mobalytics guide, a
    // poe.ninja character). "Open its page" opens it in the browser.
    // "Update" opens it too, and the person copies its Path of Building
    // code there themselves (MN, 2026-12-27: the browser extension presses
    // and reads nothing); back in the planner, one click renews the build
    // in place with what was copied.

    readonly property var prefs: { try { return JSON.parse(Poe2.prefs) } catch (e) { return {} } }
    /// The person's character (never changed here).
    readonly property string mine: String(prefs.plannerMine || "")
    /// file -> its page.
    readonly property var pages: prefs.plannerPages || ({})
    function pageOf(file) { return file && pages[file] ? String(pages[file]) : "" }
    function setPage(file, page) {
        if (!file || demoOn) return
        const all = Object.assign({}, pages)
        if (page) all[file] = page; else delete all[file]
        Poe2.setPref("plannerPages", JSON.stringify(all))
    }
    /// What a build is to the person: "mine", "follow" or "".
    function roleOf(file) { return !file ? "" : file === mine ? "mine" : follow && follow.file === file ? "follow" : "" }
    /// A build's page from a copied link; "" or why not.
    function linkPage(win, file) {
        const text = String(win.clipboardText() || "").trim().replace(/[?#].*$/, "")
        if (!Poe2Files.buildPageOk(text)) return text ? "What you copied is no build page of Mobalytics or poe.ninja. Copy the address of the build's page in Brave, then press this again." : "Nothing copied. Copy the address of the build's page in Brave, then press this again."
        setPage(file, text)
        return ""
    }
    function openPage(file) {
        const page = pageOf(file)
        if (page && !Poe2Files.openBuildPage(page)) say("The page could not be opened.", true)
    }

    /// What the last update did, or why it did not.
    property string updateNote: ""
    property bool updateFailed: false
    function say(text, failed) { updateNote = text; updateFailed = !!failed }
    /// A build whose page was opened for its code: { file, role, where,
    /// before, until, win } or null. While it is set the clipboard is looked
    /// at every 1.5 s (for at most 10 minutes), on this PC only.
    property var awaiting: null
    /// A copied code offered for that build: { file, role, code, where } or null.
    property var offer: null
    function openToUpdate(win, file) {
        const page = pageOf(file)
        if (!page || !planner) return
        if (!Poe2Files.openBuildPage(page)) { say("The page could not be opened.", true); return }
        const host = /^https:\/\/(?:www\.)?([^/]+)/.exec(page)
        offer = null
        awaiting = { file: file, role: roleOf(file), where: host ? host[1] : "its page", before: String(win.clipboardText() || "").trim(), until: Date.now() + 600000, win: win }
        say("Copy the Path of Building code on the page" + (page.indexOf("poe.ninja") >= 0 ? " (\u201cCopy PoB code\u201d)" : "") + ", then click here in the planner: it offers to update \u201c" + nameOfFile(file) + "\u201d.", false)
        watch.restart()
    }
    property Timer watch: Timer { interval: 1500; repeat: true; onTriggered: store.lookCopied() }
    function lookCopied() {
        const a = awaiting
        if (!a) { watch.stop(); return }
        if (Date.now() > a.until) { awaiting = null; watch.stop(); say("", false); return }
        const text = String(a.win.clipboardText() || "").trim()
        if (!text || text === a.before || Poe2Files.kindOf(text) !== "code") return
        awaiting = null
        watch.stop()
        say("", false)
        offer = { file: a.file, role: a.role, code: text, where: a.where }
    }
    function stopWaiting() { awaiting = null; watch.stop(); say("", false) }
    function takeOffer() { const o = offer; offer = null; if (o) renewFrom(o.code, o, o.where) }
    function dropOffer() { offer = null }
    function nameOfFile(file) { return String(file).replace(/^.*\//, "") }

    /// Renews `a.file` with what the page gave (a code, or a build file
    /// turned into one first).
    function renewFrom(text, a, where) {
        const isCode = Poe2Files.kindOf(text) === "code"
        if (a.role !== "follow" && isCode) {
            renewing = { file: a.file, where: where }
            say("", false)
            planner.renew(text, a.file, a.role !== "mine")
            return
        }
        planner.engine("look", { text: text }).then(function (r) {
            if (a.role !== "follow") {
                store.renewing = { file: a.file, where: where }
                store.say("", false)
                store.planner.renew(r.code, a.file, a.role !== "mine")
                return
            }
            if (store.follow && store.follow.plan && r.plan.class !== store.follow.plan.class) {
                store.say("The page now holds a " + r.plan.class + ", the build you follow is a " + store.follow.plan.class + ": nothing was changed.", true)
                return
            }
            store.planner.engine("keep", { code: r.code, name: a.file, replace: true }).then(function (k) {
                const f = store.follow
                store.setFollow({ name: f ? f.name : store.nameOfFile(k.file), from: where, file: k.file, plan: r.plan })
                store.planner.listBuilds(null)
                store.planner.renewed(k.file)
                store.say("Updated the build you follow from " + where + ".", false)
            }, function (e) { store.say(String(e.message || e), true) })
        }, function (e) { store.say(String(e.message || e), true) })
    }
    // GC_DEMO=planner,own-builds,copy-update: the offer after a copied
    // code, for the person's character once the planner's build is in.
    property bool copyDemo: demo.indexOf("copy-update") >= 0
    property Connections copyDemoRun: Connections {
        target: store.copyDemo ? store.planner : null
        function onBuildChanged() {
            if (!store.copyDemo || !store.planner.build) return
            store.copyDemo = false
            store.planner.engine("code").then(function (r) { store.offer = { file: store.mine, role: "mine", code: r.code, where: "poe.ninja" } }, function () { })
        }
    }
    /// An update from a page under way: said once the file is written
    /// (not when it was held back as another build).
    property var renewing: null
    property Connections renewDone: Connections {
        target: store.planner
        function onRenewed(file) {
            const r = store.renewing
            if (r && r.file === file) { store.renewing = null; store.say("Updated \u201c" + store.nameOfFile(file) + "\u201d from " + r.where + ".", false) }
        }
        function onRenewDoubtChanged() { if (store.planner.renewDoubt) store.renewing = null }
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
