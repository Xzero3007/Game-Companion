import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme
import "../gamekeys.js" as GameKeys
import "craftkit.js" as CK

// The PoE 2 crafting helper over the game (MN, 2026-12-12; design
// mockups/poe2-craft in the project folder): the copied item with its
// prefix and suffix slots, the whole mod pool of its base at its item
// level (prefixes, suffixes), a click wants a mod (gold), a click on its
// tier bars sets the worst tier still good enough; mods on the item are
// red, with their tier filled, and locked. On the right the target and the
// currencies that fit next, with poe.ninja's prices. Takes clicks also
// while the overlay is locked; × closes it.
Panel {
    id: win
    closesLocked: true
    // Esc closes it once a click into it gave it the keys (unlocked only:
    // locked, the game keeps the keyboard).
    focus: true
    Keys.onEscapePressed: closeClicked()
    panelId: "poe2-craft"
    title: "Craft"
    tag: "PoE 2"
    width: 1240
    minWidth: 900
    maxWidth: 1400
    stretchy: true
    minGrow: -200
    maxGrow: 500
    pinnable: false

    property var store: null
    /// The price store, for the guide's item pictures.
    property var pictures: null
    /// The GUIDE instead of the pool and the route (GC_DEMO=craft,guide).
    property bool guideOpen: !!store && store.demo.indexOf("guide") >= 0
    /// The list of bases is open (GC_DEMO=craft,base).
    property bool choosing: !!store && store.demo.indexOf("craft,base") >= 0
    readonly property bool baseOpen: choosing && !guideOpen
    onBaseOpenChanged: if (baseOpen && pictures) pictures.loadBases()
    Component.onCompleted: if (baseOpen && pictures) pictures.loadBases()
    readonly property var item: store ? store.item : null
    readonly property var st: store ? store.st : null
    property string chip: ""
    /// The mod pool instead of the route (to choose the target).
    property bool poolOpen: !!store && store.demo.indexOf(",alloy") >= 0
    /// CHANGE A MOD (MN, 2026-12-27; GC_DEMO=craft,sword opens it).
    property bool changeOpen: !!store && store.demo.indexOf("sword") >= 0 && store.demo.indexOf("plan") < 0
    /// A change from CHANGE A MOD leads the route (also without a target).
    readonly property bool planned: !!route && route.steps.length > 0 && route.steps[0].id === "change"
    readonly property bool hasTarget: !!st && st.target.p.want + st.target.s.want + st.target.any.want > 0
    // A new item without a target opens on the pool.
    onItemChanged: Qt.callLater(function () { if (win.item && !win.hasTarget && !win.planned) win.poolOpen = true })
    property bool reachableOnly: true
    property string query: ""

    readonly property color red: Theme.red
    readonly property color redSoft: "#e88a84"

    function rarityColour(r) { return r === "Magic" ? "#8888ff" : r === "Rare" ? "#ffff77" : r === "Unique" ? "#af6025" : "#c8c8c8" }
    /// The MOD POOL's source filter ("" all, craftkit's SOURCES keys, "corr").
    property string source: !store ? "" : store.demo.indexOf(",corr") >= 0 ? "corr" : store.demo.indexOf(",des") >= 0 ? "des" : store.demo.indexOf(",alloy") >= 0 ? "alloy" : ""
    readonly property var corruptions: store && item && store.data ? CK.corruptionsOf(store.data, item.base) : []
    function sourceCount(key) {
        if (!st) return 0
        let n = 0
        for (let i = 0; i < st.rows.length; i++) if ((!win.reachableOnly || st.rows[i].status !== "out") && CK.sourceOf(st.rows[i]) === key) n++
        return n
    }
    function shown(row) {
        if (win.source && row.status !== "has" && CK.sourceOf(row) !== win.source) return false
        if (win.reachableOnly && row.status === "out") return false
        if (win.chip && row.status !== "has" && !CK.chipHas(win.chip, row.tags)) return false
        if (win.query) {
            const q = win.query.toLowerCase()
            const text = (row.best.lines.join(" ") + " " + row.group + " " + (row.hasLines || []).join(" ")).toLowerCase()
            if (text.indexOf(q) < 0) return false
        }
        return true
    }
    function rowsOf(t) {
        if (!st) return []
        const out = []
        for (let i = 0; i < st.rows.length; i++) if (st.rows[i].t === t && shown(st.rows[i])) out.push(st.rows[i])
        // On the item first, then wanted, then the rest as the pool lists them.
        const rank = { has: 0, want: 1, open: 2, out: 3 }
        const keyed = out.map(function (r, i) { return { r: r, i: i } })
        keyed.sort(function (a, b) { return rank[a.r.status] - rank[b.r.status] || a.i - b.i })
        return keyed.map(function (k) { return k.r })
    }
    /// The pool in sections (MN, 2026-12-27, proposal C): on the item, then
    /// by source, each with its heading: { head, color } or { row }.
    function entriesOf(t) {
        const rows = rowsOf(t)
        const out = []
        const on = rows.filter(function (r) { return r.status === "has" })
        if (on.length) { out.push({ head: "ON YOUR ITEM", color: Theme.red }); for (let i = 0; i < on.length; i++) out.push({ row: on[i] }) }
        for (let k = 0; k < CK.SOURCES.length; k++) {
            const src = CK.SOURCES[k]
            const list = rows.filter(function (r) { return r.status !== "has" && CK.sourceOf(r) === src.key })
            if (!list.length) continue
            out.push({ head: src.label, color: src.key === "roll" ? Theme.textSoft() : src.color })
            for (let j = 0; j < list.length; j++) out.push({ row: list[j] })
        }
        return out
    }
    function joinLines(lines) { return (lines || []).join(", ").replace(/-/g, "–").replace(/–(?=\d+ to)/g, "-") }
    // A cost in exalted orbs, then in divine and chaos orbs (MN, 2026-12-27:
    // "keine Ahnung was 4000 exalted sind"), by poe.ninja's rates.
    function exText(n) { return n < 10 ? String(Math.round(n * 100) / 100) + " ex" : String(Math.round(n)) + " ex" }
    function amount(n) {
        if (n === null) return "—"
        const div = store ? store.exOf("Divine Orb") : null
        const chaos = store ? store.exOf("Chaos Orb") : null
        let t = exText(n)
        if (div) { const d = n / div; t += " \u00b7 " + (d >= 10 ? String(Math.round(d)) : d >= 1 ? String(Math.round(d * 10) / 10) : String(Number(d.toPrecision(2)))) + " div" }
        if (chaos) { const c = n / chaos; t += " \u00b7 " + (c >= 10 ? String(Math.round(c)) : String(Math.round(c * 10) / 10)) + " c" }
        return t
    }
    readonly property var route: store ? store.route : null
    // The pictures of what the steps use and of the essences in the pool
    // (MN, 2026-12-21: "überall auch die Bilder nutzen"): name -> address,
    // asked of the kit's data by name, each picture kept on disk once.
    property var useIcons: ({})
    property var askedIcons: ({})
    function needIcons(names) {
        if (!pictures) return
        const ask = []
        for (let i = 0; i < names.length; i++) if (names[i] && !askedIcons[names[i]]) { askedIcons[names[i]] = true; ask.push(names[i]) }
        if (ask.length === 0) return
        pictures.kit("icons", [ask]).then(function (m) {
            if (!m) return
            const out = {}
            for (const k in win.useIcons) out[k] = win.useIcons[k]
            for (const n in m) out[n] = m[n]
            win.useIcons = out
        }, function () { for (let i = 0; i < ask.length; i++) delete win.askedIcons[ask[i]] })
    }
    function iconOf(name) { return useIcons[name] || "" }
    onRouteChanged: {
        if (!route || !pictures) return
        pictures.loadCoins()
        const names = []
        for (let i = 0; i < route.steps.length; i++) { const u = route.steps[i].use || []; for (let k = 0; k < u.length; k++) names.push(u[k].name) }
        const e = store && store.data ? store.data.essences : []
        for (let i = 0; i < e.length; i++) names.push(e[i].n)
        needIcons(names)
    }
    /// The game key that brings a copied item here, as KDE bound it ("Alt+C").
    readonly property string craftKey: {
        let keys = [], kept = {}
        try { keys = JSON.parse(Companion.shortcuts); kept = JSON.parse(Companion.gameKeys) } catch (e) { }
        return GameKeys.keyFor(keys, kept, "poe2", "poe2.take") || "the Craft key (Settings, Shortcuts)"
    }
    readonly property string headline: {
        if (!st || !route) return ""
        const want = st.target.p.want + st.target.s.want + st.target.any.want
        if (want === 0) return ""
        const have = st.target.p.done + st.target.s.done + Math.min(st.target.any.done, st.target.any.want)
        let t = have + " of " + want + " wanted mods"
        if (route.done) return t
        if (route.total !== null && route.total > 0) t += " · about <font color=\"#f2f1f4\"><b>" + win.amount(win.rough(route.total)) + "</b></font> to finish"
        else if (store.priced) t += " · a price is missing"
        return t
    }
    // Two leading digits: an estimate does not know more.
    function rough(n) {
        if (n < 10) return Math.round(n)
        const p = Math.pow(10, Math.floor(Math.log(n) / Math.LN10) - 1)
        return Math.round(n / p) * p
    }
    function changeText(c) {
        if (!c) return ""
        const parts = []
        for (let i = 0; i < c.lines.length; i++) {
            const l = c.lines[i]
            const name = l.text.replace(/&/g, "&amp;").replace(/</g, "&lt;")
            if (l.kind === "gone") parts.push("<font color=\"" + (l.wanted ? "#e88a84" : "#f2f1f4") + "\">\u2212 " + name + "</font> is gone" + (l.wanted ? " (you wanted it)" : ""))
            else parts.push("<font color=\"" + (l.wanted ? "#e0a526" : "#f2f1f4") + "\">+ " + name + "</font>" + (l.kind === "change" ? " changed" : "") + (l.wanted ? " · wanted \u2713" : " · not wanted"))
        }
        if (c.rarity) parts.push("The item is " + c.rarity + " now")
        return "<b>Since your last copy:</b> " + parts.join(". ") + "."
    }

    Column {
        width: parent.width
        spacing: 0

        // The helper, or its guide.
        Row {
            height: 34
            spacing: 6
            Chip { anchors.verticalCenter: parent.verticalCenter; text: "Route"; on: !win.guideOpen && !win.baseOpen && !win.poolOpen && !win.changeOpen; onClicked: { win.guideOpen = false; win.choosing = false; win.poolOpen = false; win.changeOpen = false } }
            Chip { anchors.verticalCenter: parent.verticalCenter; text: "Mod pool"; on: !win.guideOpen && !win.baseOpen && win.poolOpen && !win.changeOpen; onClicked: { win.guideOpen = false; win.choosing = false; win.poolOpen = true; win.changeOpen = false } }
            Chip { anchors.verticalCenter: parent.verticalCenter; visible: win.item !== null; text: "Change a mod"; on: !win.guideOpen && !win.baseOpen && win.changeOpen; onClicked: { win.guideOpen = false; win.choosing = false; win.poolOpen = false; win.changeOpen = true } }
            Chip { anchors.verticalCenter: parent.verticalCenter; text: "Choose a base"; on: win.baseOpen; onClicked: { win.guideOpen = false; win.choosing = true } }
            Chip { anchors.verticalCenter: parent.verticalCenter; text: "Guide"; on: win.guideOpen; onClicked: { win.choosing = false; win.guideOpen = true } }
            // A finished item: the same mods wanted, on a fresh base.
            Chip {
                anchors.verticalCenter: parent.verticalCenter
                visible: win.item !== null && win.item.rarity === "Rare" && win.item.mods.length > 0 && !win.guideOpen && !win.baseOpen
                text: "Craft it again"
                onClicked: { win.poolOpen = false; win.changeOpen = false; win.store.rebuild() }
            }
            // The same base in the price check's search, to buy one.
            Chip {
                anchors.verticalCenter: parent.verticalCenter
                visible: win.item !== null && !win.guideOpen && !win.baseOpen && win.pictures !== null
                text: "Find this base to buy"
                onClicked: { win.pictures.startBlank({ base: win.item.base, itemLevel: win.item.ilvl || 0, sockets: 0, corrupt: "no", exact: true, rarity: "normal" }) }
            }
        }
        // A base without a copied item: kind, base with its picture, item level.
        Loader {
            width: parent.width
            active: win.baseOpen
            visible: active
            sourceComponent: BasePicker {
                store: win.pictures
                forCraft: true
                goText: "Craft on this base"
                listHeight: Math.max(180, 380 + win.grow)
                onPicked: (spec) => { win.store.startOn(spec.base, spec.kind, spec.itemLevel); win.choosing = false }
            }
        }
        CraftGuide {
            width: parent.width
            height: Math.max(220, 650 + win.grow)
            visible: win.guideOpen
            pictures: win.pictures
            // GC_DEMO=craft,guide=bench opens that topic.
            topic: { const m = win.store ? /guide=(\w+)/.exec(win.store.demo) : null; return m ? m[1] : "words" }
        }

        // The item and its slots.
        Item {
            width: parent.width
            height: 54
            visible: win.item !== null && !win.guideOpen && !win.baseOpen
            Column {
                anchors.left: parent.left
                anchors.right: slots.left
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: win.item ? win.item.base : ""
                    color: win.rarityColour(win.item ? win.item.rarity : "")
                    font.family: Theme.display
                    font.pixelSize: 20
                    font.weight: Font.Bold
                    style: Theme.textStyle(); styleColor: Theme.shadow
                }
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: {
                        if (!win.item || !win.store.pool) return ""
                        const p = win.store.pool
                        const parts = [win.item.rarity, p.cls + (p.sub ? " (" + p.sub + ")" : ""), "Item level " + win.item.ilvl]
                        if (win.item.rarity === "Rare" && win.item.name !== win.item.base) parts.splice(1, 0, win.item.name)
                        if (win.item.corrupted) parts.push("Corrupted")
                        return parts.join(" · ")
                    }
                    color: Theme.muted()
                    font.family: Theme.body
                    font.pixelSize: 12
                    style: Theme.textStyle(); styleColor: Theme.shadow
                }
            }
            Row {
                id: slots
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 18
                Repeater {
                    model: [["p", "PREFIXES"], ["s", "SUFFIXES"]]
                    delegate: Row {
                        id: slotRow
                        required property var modelData
                        spacing: 5
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: slotRow.modelData[1]
                            color: Theme.muted()
                            font.family: Theme.display
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.letterSpacing: 2
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                        Item { width: 3; height: 1 }
                        Repeater {
                            model: win.st ? win.st.max : 0
                            delegate: Rectangle {
                                required property int index
                                readonly property bool used: win.st && index < win.st.used[slotRow.modelData[0]]
                                readonly property bool needed: !used && win.st && win.st.target[slotRow.modelData[0]].want > win.st.target[slotRow.modelData[0]].done
                                anchors.verticalCenter: parent.verticalCenter
                                width: 11; height: 11
                                color: used ? Theme.textSoft() : needed ? Theme.tint(0.25) : "transparent"
                                border.color: used ? Theme.textSoft() : needed ? Theme.accent() : Theme.muted()
                            }
                        }
                    }
                }
            }
        }

        Text {
            width: parent.width
            visible: text.length > 0
            topPadding: 4
            bottomPadding: 4
            wrapMode: Text.WordWrap
            text: win.store ? win.store.error : ""
            color: Theme.red
            font.family: Theme.body
            font.pixelSize: 12
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
        Text {
            width: parent.width
            visible: !win.item && !win.guideOpen && !win.baseOpen
            topPadding: 6
            bottomPadding: 8
            wrapMode: Text.WordWrap
            text: {
                if (!win.store) return ""
                if (Poe2.watchError.length > 0) return "Copies can't be read: " + Poe2.watchError
                if (!win.store.on) return "Copies are read only while Path of Exile 2 runs and Game Companion sees it."
                return "Hover an item in Path of Exile 2, press Ctrl+Alt+C (the advanced copy), then " + win.craftKey + ": its mod pool and your route show here. Or take a base without an item with CHOOSE A BASE. Nothing is sent to the game."
            }
            color: Poe2.watchError.length > 0 ? Theme.red : Theme.textSoft()
            font.family: Theme.body
            font.pixelSize: 12
            style: Theme.textStyle(); styleColor: Theme.shadow
        }

        Rectangle { width: parent.width; height: 1; color: Theme.divider; visible: win.item !== null && !win.guideOpen && !win.baseOpen }

        // Filters and search.
        Item {
            width: parent.width
            height: 40
            visible: win.item !== null && !win.guideOpen && !win.baseOpen && win.poolOpen && !win.changeOpen
            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; width: 78; text: "KIND"; color: Theme.muted(); font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 2 }
            Row {
                anchors.left: parent.left
                anchors.leftMargin: 78
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Chip { text: "All"; on: win.chip === ""; onClicked: win.chip = "" }
                Repeater {
                    model: CK.CHIPS
                    delegate: Chip {
                        required property var modelData
                        text: modelData.label
                        on: win.chip === modelData.key
                        onClicked: win.chip = win.chip === modelData.key ? "" : modelData.key
                    }
                }
                Chip {
                    text: "Item level " + (win.item ? win.item.ilvl : "")
                    on: win.reachableOnly
                    onClicked: win.reachableOnly = !win.reachableOnly
                }
            }
            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 200
                height: 26
                color: "transparent"
                border.color: search.activeFocus ? Theme.accent() : Theme.edge
                TextInput {
                    id: search
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 9
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text()
                    selectionColor: Theme.accent()
                    selectedTextColor: "#0c0c0f"
                    font.family: Theme.body
                    font.pixelSize: 12
                    maximumLength: 60
                    clip: true
                    onTextChanged: win.query = text.trim()
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: search.text.length === 0
                        text: "Search mods…"
                        color: Theme.dim()
                        font: search.font
                    }
                    Accessible.name: "Search mods"
                }
            }
        }

        // Where the mods come from (MN, 2026-12-27): only these show.
        Item {
            width: parent.width
            height: 36
            visible: win.item !== null && !win.guideOpen && !win.baseOpen && win.poolOpen && !win.changeOpen
            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "COMES BY"; color: Theme.muted(); font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 2 }
            Row {
                anchors.left: parent.left
                anchors.leftMargin: 78
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Chip { text: "All sources"; on: win.source === ""; onClicked: win.source = "" }
                Repeater {
                    model: CK.SOURCES
                    delegate: Item {
                        required property var modelData
                        width: srcChip.width; height: srcChip.height
                        Chip {
                            id: srcChip
                            text: "      " + modelData.label + "  " + win.sourceCount(modelData.key)
                            on: win.source === modelData.key
                            onClicked: win.source = win.source === modelData.key ? "" : modelData.key
                        }
                        Rectangle { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; color: modelData.color }
                    }
                }
                Item {
                    visible: win.corruptions.length > 0
                    width: corrChip.width; height: corrChip.height
                    Chip { id: corrChip; text: "      CORRUPTION  " + win.corruptions.length; on: win.source === "corr"; onClicked: win.source = win.source === "corr" ? "" : "corr" }
                    Rectangle { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; color: Theme.purple }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.divider; visible: win.item !== null && !win.guideOpen && !win.baseOpen && win.poolOpen && !win.changeOpen }

        // A Vaal Orb's implicits (the "Corruption" source): they are no
        // prefix or suffix, so they show in a list of their own.
        Item {
            width: parent.width
            height: Math.max(220, 560 + win.grow)
            visible: win.item !== null && !win.guideOpen && !win.baseOpen && win.poolOpen && !win.changeOpen && win.source === "corr"
            Flickable {
                id: corrList
                anchors.fill: parent
                contentHeight: corrCol.implicitHeight + 8
                clip: true
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: corrCol
                    width: corrList.width
                    spacing: 0
                    Text {
                        width: parent.width
                        topPadding: 10; bottomPadding: 8
                        wrapMode: Text.WordWrap
                        text: "A Vaal Orb corrupts the item: after it, no currency changes the item any more. It may add one of these implicits, change nothing, or reroll or ruin mods. Not part of a route: shown so that you know what it can give."
                        color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12
                    }
                    Repeater {
                        model: win.corruptions
                        delegate: Rectangle {
                            required property var modelData
                            width: corrCol.width
                            height: 34
                            color: "transparent"
                            border.color: Theme.purple
                            Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: win.joinLines(modelData.lines); color: Theme.text(); font.family: Theme.body; font.pixelSize: 13 }
                            Text { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: "IMPLICIT"; color: Theme.purpleText; font.family: Theme.display; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1.3 }
                        }
                    }
                }
            }
            WheelScroll { anchors.fill: corrList; flick: corrList; step: 80 }
        }

        // The mod pool: prefixes · suffixes.
        Row {
            width: parent.width
            visible: win.item !== null && !win.guideOpen && !win.baseOpen && win.poolOpen && !win.changeOpen && win.source !== "corr"
            height: Math.max(220, 560 + win.grow)
            Repeater {
                model: [["p", "PREFIXES"], ["s", "SUFFIXES"]]
                delegate: Item {
                    id: column
                    required property var modelData
                    required property int index
                    readonly property string side: modelData[0]
                    readonly property var rows: win.entriesOf(side)
                    width: parent.width / 2
                    height: parent.height
                    Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.divider }
                    Item {
                        id: head
                        x: column.index === 0 ? 0 : 12
                        width: parent.width - x - 12
                        height: 30
                        Text {
                            anchors.left: parent.left
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 6
                            text: column.modelData[1] + "   " + (win.st ? win.st.used[column.side] + " / " + win.st.max : "")
                            color: Theme.text()
                            font.family: Theme.display
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.letterSpacing: 2
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 6
                            text: win.st && win.st.max > 0 && win.st.free[column.side] === 0 ? "FULL" : "TIERS AT ILVL " + (win.item ? win.item.ilvl : "")
                            color: Theme.dim()
                            font.family: Theme.display
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 1.5
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                    }
                    WheelScroll { anchors.fill: list; flick: list; step: 80 }
                    Flickable {
                        id: list
                        anchors.top: head.bottom
                        anchors.bottom: parent.bottom
                        x: head.x
                        width: head.width
                        contentHeight: listColumn.implicitHeight + 8
                        clip: true
                        interactive: false
                        boundsBehavior: Flickable.StopAtBounds
                        Column {
                            id: listColumn
                            width: list.width
                            Repeater {
                                model: column.rows
                                delegate: Loader {
                                    required property var modelData
                                    width: listColumn.width
                                    readonly property var entry: modelData
                                    sourceComponent: entry.head ? headPart : rowPart
                                    Component {
                                        id: headPart
                                        Item {
                                            width: listColumn.width
                                            height: 28
                                            Text { id: headText; anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.bottomMargin: 5; text: entry.head; color: entry.color; font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 2 }
                                            Rectangle { anchors.left: headText.right; anchors.leftMargin: 8; anchors.right: parent.right; anchors.verticalCenter: headText.verticalCenter; height: 1; color: entry.color; opacity: 0.35 }
                                        }
                                    }
                                    Component {
                                        id: rowPart
                                        CraftRow {
                                            width: listColumn.width
                                            row: entry.row
                                            frame: { if (entry.row.status === "has") return entry.row.hasDesecrated ? CK.sourceColor("des") : ""; const k = CK.sourceOf(entry.row); return k === "roll" ? "" : CK.sourceColor(k) }
                                            pictures: win.pictures
                                            sourceIcon: entry.row.ess ? win.iconOf(entry.row.ess[entry.row.ess.length - 1].name) : ""
                                            onToggled: win.store.toggle(entry.row)
                                            onTierPicked: (tier) => win.store.setWant(entry.row.key, tier)
                                            onAnyPicked: (on) => win.store.setAny(entry.row.key, on)
                                        }
                                    }
                                }
                            }
                            Text {
                                visible: column.rows.length === 0
                                topPadding: 10
                                text: "No mods match."
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }

        }
            // The route (MN, 2026-12-27, "B zuerst, dann A"): every way side by
        // side until one is picked, then that way as cards.
        CraftChange {
            width: parent.width
            height: Math.max(220, 560 + win.grow)
            visible: win.item !== null && !win.guideOpen && !win.baseOpen && win.changeOpen
            store: win.store; pictures: win.pictures; iconOf: win.iconOf; amount: win.amount
            onPlanned: { win.changeOpen = false; win.poolOpen = false }
        }
        Item {
            width: parent.width
            height: Math.max(220, 560 + win.grow)
            visible: win.item !== null && !win.guideOpen && !win.baseOpen && !win.poolOpen && !win.changeOpen
            Flickable {
                id: side
                anchors.fill: parent
                contentHeight: sideColumn.implicitHeight + 8
                clip: true
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: sideColumn
                    width: side.width
                    spacing: 8
            Item {
                width: parent.width
                height: 30
                Text {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 2
                    text: "YOUR ROUTE"
                    color: Theme.text()
                    font.family: Theme.display
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.letterSpacing: 2
                }
                Text {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 2
                    text: win.headline
                    textFormat: Text.StyledText
                    color: Theme.textSoft()
                    font.family: Theme.body
                    font.pixelSize: 12
                }
            }
            // The choice group: how many of the "one of" mods are enough.
            Row {
                visible: !!win.st && win.st.target.any.of > 0
                spacing: 6
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "AT LEAST"
                    color: Theme.textSoft()
                    font.family: Theme.display
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.letterSpacing: 1.5
                }
                Chip { text: "\u2212"; enabled: !!win.st && win.st.target.any.want > 1; onClicked: win.store.setAnyMin(win.st.target.any.want - 1) }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.st ? win.st.target.any.want : ""
                    color: Theme.accent()
                    font.family: Theme.display
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }
                Chip { text: "+"; enabled: !!win.st && win.st.target.any.want < win.st.target.any.of; onClicked: win.store.setAnyMin(win.st.target.any.want + 1) }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.st ? "OF THE " + win.st.target.any.of + " \"ONE OF\" MODS  (" + win.st.target.any.done + " on the item)" : ""
                    color: Theme.textSoft()
                    font.family: Theme.display
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.letterSpacing: 1.5
                }
            }
            // The verdict on the start.
            Rectangle {
                readonly property var v: win.route ? win.route.verdict : null
                readonly property bool red: !!v && (v.level === "bad" || v.level === "poor")
                visible: !!v && v.level !== "good" && (!win.route.ways.length || win.route.way === "orbs")
                width: parent.width
                height: verdictText.implicitHeight + 14
                color: red ? Qt.rgba(214 / 255, 69 / 255, 61 / 255, 0.12) : Theme.card()
                Rectangle { width: 2; height: parent.height; color: parent.red ? Theme.red : Theme.muted() }
                Text {
                    id: verdictText
                    x: 12; y: 7
                    width: parent.width - 22
                    wrapMode: Text.WordWrap
                    text: parent.v ? parent.v.text : ""
                    color: parent.red ? Theme.text() : Theme.textSoft()
                    font.family: Theme.body
                    font.pixelSize: 12
                }
            }
            // What the last copy changed.
            Rectangle {
                visible: !!win.store && !!win.store.lastChange
                width: parent.width
                height: changeText.implicitHeight + 14
                color: "transparent"
                border.color: Theme.divider
                Text {
                    id: changeText
                    x: 10; y: 7
                    width: parent.width - 20
                    wrapMode: Text.WordWrap
                    textFormat: Text.StyledText
                    text: win.changeText(win.store ? win.store.lastChange : null)
                    color: Theme.textSoft()
                    font.family: Theme.body
                    font.pixelSize: 12
                }
            }
                    Item {
                        width: parent.width
                        // With a planned change the cards come below: the hint takes one line
                        // (QA, beta 0.8.140: the legend under them was cut off).
                        height: noTarget.implicitHeight + (win.planned ? 4 : 50)
                        visible: !win.hasTarget
                        Flow {
                            id: noTarget
                            width: parent.width
                            spacing: 10
                            Text { text: "Choose your target: click the mods you want in the MOD POOL. A click on a mod's tier bars sets the lowest tier you accept."; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 13 }
                            Chip { text: "Open the mod pool"; onClicked: win.poolOpen = true }
                        }
                    }
                    Loader {
                        width: parent.width
                        active: win.hasTarget && !!win.route && win.route.ways.length > 1 && (!win.route.picked || win.store.comparing)
                        visible: active
                        sourceComponent: CraftWays { store: win.store; route: win.route; amount: win.amount }
                    }
                    Loader {
                        width: parent.width
                        active: (win.hasTarget || win.planned) && !!win.route && !(win.route.ways.length > 1 && (!win.route.picked || win.store.comparing))
                        visible: active
                        sourceComponent: CraftCards { store: win.store; route: win.route; pictures: win.pictures; iconOf: win.iconOf; amount: win.amount; craftKey: win.craftKey }
                    }
                }
            }
            WheelScroll { anchors.fill: side; flick: side; step: 80 }
        }
    }
}
