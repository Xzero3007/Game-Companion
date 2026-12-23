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
    property bool reachableOnly: true
    property string query: ""

    readonly property color red: Theme.red
    readonly property color redSoft: "#e88a84"

    function rarityColour(r) { return r === "Magic" ? "#8888ff" : r === "Rare" ? "#ffff77" : r === "Unique" ? "#af6025" : "#c8c8c8" }
    function shown(row) {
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
    function joinLines(lines) { return (lines || []).join(", ").replace(/-/g, "–").replace(/–(?=\d+ to)/g, "-") }
    function amount(n) { return n === null ? "—" : n < 10 ? String(Math.round(n * 100) / 100) + " ex" : String(Math.round(n)) + " ex" }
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
            Chip { anchors.verticalCenter: parent.verticalCenter; text: "Craft"; on: !win.guideOpen && !win.baseOpen; onClicked: { win.guideOpen = false; win.choosing = false } }
            Chip { anchors.verticalCenter: parent.verticalCenter; text: "Choose a base"; on: win.baseOpen; onClicked: { win.guideOpen = false; win.choosing = true } }
            Chip { anchors.verticalCenter: parent.verticalCenter; text: "Guide"; on: win.guideOpen; onClicked: { win.choosing = false; win.guideOpen = true } }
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
            visible: win.item !== null && !win.guideOpen && !win.baseOpen
            Row {
                anchors.left: parent.left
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
                border.color: search.activeFocus ? Theme.accent() : "#3a3842"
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

        Rectangle { width: parent.width; height: 1; color: Theme.divider; visible: win.item !== null && !win.guideOpen && !win.baseOpen }

        // Prefixes · suffixes · target and steps.
        Row {
            width: parent.width
            visible: win.item !== null && !win.guideOpen && !win.baseOpen
            height: Math.max(220, 560 + win.grow)
            Repeater {
                model: [["p", "PREFIXES"], ["s", "SUFFIXES"]]
                delegate: Item {
                    id: column
                    required property var modelData
                    required property int index
                    readonly property string side: modelData[0]
                    readonly property var rows: win.rowsOf(side)
                    width: (parent.width - 400) / 2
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
                                delegate: CraftRow {
                                    width: listColumn.width
                                    row: modelData
                                    pictures: win.pictures
                                    sourceIcon: modelData.ess ? win.iconOf(modelData.ess[modelData.ess.length - 1].name) : ""
                                    onToggled: win.store.toggle(modelData)
                                    onTierPicked: (tier) => win.store.setWant(modelData.key, tier)
                                    onAnyPicked: (on) => win.store.setAny(modelData.key, on)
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

            // Your route: the verdict on the start, what the last copy
            // changed, and the steps (one is NOW).
            Item {
                width: 400
                height: parent.height
                Flickable {
                    id: side
                    x: 12
                    width: parent.width - 12
                    height: parent.height
                    contentHeight: sideColumn.implicitHeight + 8
                    clip: true
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: sideColumn
                        width: side.width
                        spacing: 7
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
                            visible: !!v && v.level !== "good"
                            width: parent.width
                            height: verdictText.implicitHeight + 14
                            color: red ? Qt.rgba(214 / 255, 69 / 255, 61 / 255, 0.12) : Qt.rgba(1, 1, 1, 0.03)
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
                        Repeater {
                            model: win.route ? win.route.steps : []
                            delegate: Rectangle {
                                id: step
                                required property var modelData
                                required property int index
                                readonly property bool now: modelData.state === "now"
                                readonly property bool skipped: modelData.state === "skipped"
                                readonly property bool done: modelData.state === "done"
                                width: sideColumn.width
                                height: stepColumn.implicitHeight + (done ? 10 : 16)
                                opacity: done ? 0.6 : 1
                                color: now ? Theme.tint(0.09) : Qt.rgba(1, 1, 1, 0.025)
                                Rectangle { width: 2; height: parent.height; color: step.now ? Theme.accent() : Qt.rgba(1, 1, 1, 0.15) }
                                Text {
                                    x: 8
                                    y: step.done ? 5 : 8
                                    width: 22
                                    horizontalAlignment: Text.AlignHCenter
                                    text: step.done ? "✓" : step.skipped ? "–" : String(step.index + 1)
                                    color: step.now || step.done ? Theme.accent() : Theme.muted()
                                    font.family: Theme.display
                                    font.pixelSize: 15
                                    font.weight: Font.Bold
                                }
                                Column {
                                    id: stepColumn
                                    x: 38
                                    y: step.done ? 5 : 8
                                    width: parent.width - 48
                                    spacing: 4
                                    Row {
                                        width: parent.width
                                        spacing: 8
                                        Rectangle {
                                            visible: step.now
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: nowLabel.implicitWidth + 10
                                            height: 15
                                            color: Theme.accent()
                                            Text {
                                                id: nowLabel
                                                anchors.centerIn: parent
                                                text: "NOW"
                                                color: "#0c0c0f"
                                                font.family: Theme.display
                                                font.pixelSize: 10
                                                font.weight: Font.Bold
                                                font.letterSpacing: 2
                                            }
                                        }
                                        Text {
                                            width: parent.width - (step.now ? nowLabel.implicitWidth + 18 : 0) - (laterCost.visible ? laterCost.implicitWidth + 8 : 0)
                                            wrapMode: Text.WordWrap
                                            text: step.modelData.title
                                            color: step.now ? Theme.text() : Theme.textSoft()
                                            font.family: Theme.body
                                            font.pixelSize: step.now ? 14 : 13
                                            font.weight: Font.DemiBold
                                        }
                                        Money {
                                            id: laterCost
                                            visible: !step.now && !step.done && step.modelData.cost !== null && step.modelData.cost > 0
                                            store: win.pictures
                                            before: "~"
                                            amount: win.amount(step.modelData.cost).replace(" ex", "")
                                            currency: "exalted"
                                            color: Theme.muted()
                                            size: 12
                                            bold: false
                                            family: Theme.body
                                        }
                                    }
                                    // A later step's items, small.
                                    Row {
                                        spacing: 4
                                        visible: !step.now && !step.done && !step.skipped && (step.modelData.use || []).length > 0
                                        Repeater {
                                            model: !step.now && !step.done && !step.skipped ? (step.modelData.use || []) : []
                                            delegate: ItemPicture {
                                                required property var modelData
                                                store: win.pictures
                                                url: win.iconOf(modelData.name)
                                                box: 20
                                            }
                                        }
                                    }
                                    Text {
                                        width: parent.width
                                        visible: text.length > 0
                                        wrapMode: Text.WordWrap
                                        text: step.now ? step.modelData.why : step.skipped ? (step.modelData.id.indexOf("remove") === 0 ? step.modelData.why : "Left out: you go on without this step.") : step.modelData.brief
                                        color: step.now ? Theme.textSoft() : Theme.muted()
                                        font.family: Theme.body
                                        font.pixelSize: 12
                                    }
                                    // What to use, in this order.
                                    Repeater {
                                        model: step.now ? step.modelData.use : []
                                        delegate: Rectangle {
                                            required property var modelData
                                            required property int index
                                            width: stepColumn.width
                                            height: 34
                                            color: Qt.rgba(0, 0, 0, 0.35)
                                            // The item's picture; a dot in its kind's colour until it is there.
                                            Item {
                                                id: dot
                                                x: 6
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 28; height: 28
                                                ItemPicture { id: usePicture; anchors.centerIn: parent; store: win.pictures; url: win.iconOf(modelData.name); box: 28 }
                                                Rectangle {
                                                    anchors.centerIn: parent
                                                    visible: !usePicture.ready
                                                    width: 8; height: 8
                                                    color: modelData.kind === "omen" ? Theme.purple : modelData.kind === "essence" ? Theme.red : modelData.kind === "bone" ? Theme.textSoft() : Theme.accent()
                                                }
                                            }
                                            Text {
                                                anchors.left: dot.right
                                                anchors.leftMargin: 8
                                                anchors.right: usePrice.left
                                                anchors.rightMargin: 8
                                                anchors.verticalCenter: parent.verticalCenter
                                                elide: Text.ElideRight
                                                text: (index > 0 ? "then " : "") + modelData.name
                                                color: Theme.text()
                                                font.family: Theme.body
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                            }
                                            Money {
                                                id: usePrice
                                                anchors.right: parent.right
                                                anchors.rightMargin: 8
                                                anchors.verticalCenter: parent.verticalCenter
                                                store: win.pictures
                                                amount: win.amount(modelData.price).replace(" ex", "")
                                                currency: modelData.price === null ? "" : "exalted"
                                                color: Theme.textSoft()
                                                size: 12
                                                bold: false
                                                family: Theme.body
                                            }
                                        }
                                    }
                                    // Another way, or none: the route is a proposal.
                                    Flow {
                                        width: parent.width
                                        spacing: 6
                                        visible: (step.now || step.skipped) && step.modelData.id.length > 0 && step.modelData.id !== "finish"
                                        Repeater {
                                            model: step.now && step.modelData.ways.length > 1 ? step.modelData.ways : []
                                            delegate: Chip {
                                                required property var modelData
                                                text: modelData.label
                                                on: step.modelData.way === modelData.id
                                                onClicked: win.store.setWay(step.modelData.id, modelData.id)
                                            }
                                        }
                                        Chip {
                                            text: step.skipped ? "Take this step again" : "Skip this step"
                                            onClicked: win.store.skipStep(step.modelData.id, !step.skipped)
                                        }
                                    }
                                    Text {
                                        width: parent.width
                                        visible: step.now && text.length > 0
                                        wrapMode: Text.WordWrap
                                        text: step.modelData.alt
                                        color: Theme.muted()
                                        font.family: Theme.body
                                        font.pixelSize: 12
                                    }
                                    Text {
                                        width: parent.width
                                        visible: step.now && step.modelData.use.length > 0
                                        wrapMode: Text.WordWrap
                                        textFormat: Text.StyledText
                                        text: (step.modelData.chance !== null ? step.modelData.chanceOf + ": <font color=\"#f2f1f4\"><b>" + CK.oneIn(step.modelData.chance) + "</b></font>" + (step.modelData.chance < 0.9 ? " (estimate)" : "") + ".<br>" : "")
                                            + "Then copy the item again and press <font color=\"#f2f1f4\"><b>" + win.craftKey + "</b></font>: I tell you what it did and what comes next."
                                        color: Theme.textSoft()
                                        font.family: Theme.body
                                        font.pixelSize: 12
                                    }
                                }
                            }
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: "Chances and costs are estimates with average luck: the game's real roll weights are not public. Mod data: Path of Building Community (MIT)."
                            color: Theme.dim()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }
                    }
                }
                WheelScroll { anchors.fill: side; flick: side; step: 80 }
            }
        }
    }
}
