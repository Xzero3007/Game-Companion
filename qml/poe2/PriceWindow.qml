import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// The PoE 2 price check over the game (Exiled Exchange 2 rebuilt, MN
// 2026-11-15): opens when an item is copied in the game (Ctrl+C over it).
// The item in its rarity's colour, EE2's filters (item level, quality …)
// and stat lines to switch on and off, SEARCH, and the trade site's
// cheapest listings (or the currency exchange's rates for stackables).
// It takes clicks also while the overlay is locked; × closes it.
Panel {
    id: win
    closesLocked: true
    // Esc closes it once a click into it gave it the keys (unlocked only:
    // locked, the game keeps the keyboard).
    focus: true
    Keys.onEscapePressed: closeClicked()
    panelId: "poe2-price"
    title: "Price check"
    tag: "PoE 2"
    width: 420
    minWidth: 340
    maxWidth: 700
    stretchy: true
    minGrow: -160
    maxGrow: 600
    pinnable: false
    badge: store && store.busy ? "ASKING…" : ""

    property var store: null
    /// The PoE 2 session tracker (its "+ Session" button), or null.
    property var session: null
    /// The build planner's store ("wear it or sell it"), or null.
    property var planner: null
    /// The followed build (FollowStore) and the class look, or null.
    property var follow: null
    property var look: null
    /// The view last put into the session (the button says so until the next item).
    property var addedFor: null
    readonly property var v: store ? store.view : null
    readonly property var r: store ? store.result : null
    property bool showHidden: false
    /// The item's own mods are listed (advanced copy): ranges sit in the text.
    readonly property bool modsShown: v !== null && (v.mods || []).length > 0
    property bool showSettings: false
    /// The searched lines fold away once a search is in (a click on their
    /// header opens them; they stay open until the next item).
    property bool linesOpen: store !== null && store.demo.indexOf("lines") >= 0
    readonly property bool linesShown: !showSettings && (linesOpen || !r || r.kind !== "trade")
    readonly property int linesOn: v ? v.stats.filter(function (s) { return !s.disabled }).length : 0
    readonly property int linesAll: v ? v.stats.filter(function (s) { return !s.hidden || !s.disabled }).length : 0
    /// All sellers are listed, not only the cheapest six.
    property bool allSellers: false
    /// The listing whose item is shown (its id), "" for none.
    property string openListing: ""
    /// All similar listings are shown, not only the cheapest six.
    property bool allSimilar: false
    /// The width of a seller's row (the page's column).
    readonly property real listWidth: pageColumn.width
    onRChanged: {
        const keys = !r ? [] : (r.listed || []).map(function (l, i) { return l.id || String(i) }).concat(r.similar ? r.similar.listed.map(function (l, i) { return "similar:" + (l.id || String(i)) }) : [])
        if (keys.indexOf(openListing) < 0) openListing = ""
        // GC_DEMO=price,results,listing: the second listing's item shown.
        if (store && store.demo.indexOf("listing") >= 0 && r && r.listed && r.listed.length > 1) openListing = r.listed[1].id
        // GC_DEMO=price,...,least,listing: the second similar item shown.
        else if (store && store.demo.indexOf("listing") >= 0 && r && r.similar && r.similar.listed.length > 1) openListing = "similar:" + r.similar.listed[1].id
    }
    /// One seller's row (direct or similar): a click opens the item.
    component ListingRow: Column {
        id: listing
        required property var modelData
        required property int index
        /// Ids of the direct and the similar list must not meet.
        property string prefix: ""
        readonly property string key: prefix + (modelData.id || String(index))
        readonly property bool open: win.openListing !== "" && win.openListing === key
        width: win.listWidth
        Item {
            width: parent.width
            height: 24
            Rectangle { anchors.fill: parent; color: Theme.accent(); opacity: listing.open ? 0.08 : rowMouse.containsMouse ? 0.05 : 0 }
            Rectangle { x: 0; anchors.verticalCenter: parent.verticalCenter; width: 6; height: 6; color: win.statusColour(listing.modelData.status) }
            Money {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                store: win.store
                amount: win.amount(listing.modelData.amount)
                currency: listing.modelData.currency
                color: listing.modelData.currency === "divine" ? Theme.accentLight() : Theme.text()
            }
            Text {
                x: 126
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                text: listing.modelData.times > 1 ? "×" + listing.modelData.times : (listing.modelData.stack > 1 ? listing.modelData.stack + "×" : "")
                color: Theme.muted()
                font.family: Theme.body
                font.pixelSize: 11
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
            Text {
                x: 158
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 158 - 96
                elide: Text.ElideRight
                text: listing.modelData.bait ? "not counted: bait" : (listing.modelData.sanctified ? "SANCTIFIED · " : "") + (listing.modelData.fractured ? "FRACTURED · " : "") + listing.modelData.account + (listing.modelData.itemLevel ? " · ilvl " + listing.modelData.itemLevel : "")
                color: listing.modelData.bait || listing.modelData.sanctified || listing.modelData.fractured ? "#ee6a62" : listing.modelData.mine ? Theme.accent() : Theme.textSoft()
                font.family: Theme.body
                font.pixelSize: 11
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
            Text {
                anchors.right: openMark.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                text: listing.modelData.age
                color: Theme.dim()
                font.family: Theme.body
                font.pixelSize: 11
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
            Text {
                id: openMark
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 10
                horizontalAlignment: Text.AlignRight
                text: listing.modelData.item ? (listing.open ? "▴" : "▾") : ""
                color: listing.open ? Theme.accent() : Theme.dim()
                font.family: Theme.body
                font.pixelSize: 10
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine; visible: !listing.open && convLine.text === "" }
            PressArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: !!listing.modelData.item
                cursorShape: Qt.PointingHandCursor
                onClicked: win.openListing = listing.open ? "" : listing.key
            }
        }
        // The price in the other two of chaos, exalted and divine
        // (poe.ninja's rates; MN, 2026-12-21).
        Item {
            width: parent.width
            id: convLine
            readonly property string text: win.convText(listing.modelData.conv)
            height: text !== "" ? 18 : 0
            visible: height > 0
            Row {
                x: 14
                spacing: 8
                Repeater {
                    model: listing.modelData.conv || []
                    delegate: Money {
                        required property var modelData
                        required property int index
                        store: win.store
                        before: index === 0 ? "≈ " : "· "
                        amount: win.small(modelData.amount)
                        currency: modelData.currency
                        color: Theme.muted()
                        size: 11
                        bold: false
                        family: Theme.body
                    }
                }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine; visible: !listing.open }
        }
        // The listed item: name, values, requirements, then its mods
        // block by block, each mod's tier on the right.
        Loader {
            active: listing.open && !!listing.modelData.item
            width: parent.width
            visible: active
            sourceComponent: ListedItem { item: listing.modelData.item; note: [listing.modelData.corrupted ? "Corrupted" : "", listing.modelData.fractured ? "Fractured: the marked mod can never be changed or removed" : "", listing.modelData.sanctified ? "Sanctified: cannot be instilled or crafted any more" : ""].filter(function (x) { return x !== "" }).join(" · "); store: win.store }
        }
    }

    // GC_DEMO=price,...,tall: a tall window for screenshots of long lists.
    readonly property int demoTall: store !== null && store.demo.indexOf("tall") >= 0 ? 760 : 0
    /// The list of mods the base can have is open.
    property bool picking: false
    // GC_DEMO=price,...,pick: the list open.
    readonly property bool listOpen: picking || (store !== null && store.demo.indexOf("pick") >= 0)
    onVChanged: if (!v) { showHidden = false; picking = false; allSellers = false; allSimilar = false; linesOpen = false }
    /// The currency rates page is open (GC_DEMO=price,rates).
    property bool ratesChosen: store !== null && store.demo.indexOf("price") >= 0 && store.demo.indexOf("rates") >= 0
    readonly property bool ratesOpen: ratesChosen && !showSettings
    onRatesOpenChanged: if (ratesOpen && store && store.demo.indexOf("rates") < 0) store.loadRates()
    // A price's other two of chaos, exalted and divine: "≈ 199 ex · 0.41 div".
    function convText(list) {
        if (!list || list.length === 0) return ""
        return "≈ " + list.map(function (c) { return win.small(c.amount) + " " + win.currencyName(c.currency) }).join(" · ")
    }
    function small(n) { return n >= 1 ? win.amount(n) : String(Number(n.toPrecision(2))) }
    /// The search from nothing: the list of bases is open.
    property bool choosing: false
    // GC_DEMO=price,new: the list open.
    readonly property bool baseOpen: !ratesChosen && (choosing || (store !== null && store.demo.indexOf("new") >= 0 && store.demo.indexOf("price") >= 0)) && !showSettings
    onBaseOpenChanged: if (baseOpen && store) store.loadBases()
    Component.onCompleted: if (baseOpen && store) store.loadBases()
    readonly property var setNames: ["", "A", "B", "C"]
    /// Stat lines that search for a further line of a mod shown above
    /// (a mod of two lines), by their index.
    readonly property var secondLines: {
        const out = {}
        const mods = v && v.mods ? v.mods : []
        for (let k = 0; k < mods.length; k++) for (let i = 0; i < (mods[k].more || []).length; i++) out[mods[k].more[i]] = true
        return out
    }
    readonly property var corruptNames: ({ no: "Not corrupted", yes: "Corrupted", twice: "Twice corrupted", any: "Corrupted or not" })
    readonly property var corruptNext: ({ no: "yes", yes: "twice", twice: "any", any: "no" })
    readonly property bool tiersShown: store && store.showTiers && v !== null && ((v.mods || []).some(function (m) { return m.tier !== null }) || v.stats.some(function (s) { return s.tier !== null || s.low !== null }))

    // The stat lines in the game's order, in groups with their headers.
    readonly property var groups: {
        if (!v) return []
        const order = [
            // The trade site compares defences and damage as with 20% quality.
            { key: "properties", title: v.wearable || v.blank ? "VALUES · AT 20% QUALITY" : "VALUES" },
            { key: "fixed", title: "IMPLICIT · ENCHANT · RUNES" },
            { key: "prefix", title: "PREFIXES" },
            { key: "suffix", title: "SUFFIXES" },
            { key: "lines", title: v.rarity === "Unique" ? "MODS" : "LINES" },
            // Mods the person added from the base's possible ones.
            { key: "wanted", title: "WANTED" },
            // The choice groups: at least N of each one's lines.
            { key: "anyof1", set: 1 }, { key: "anyof2", set: 2 }, { key: "anyof3", set: 3 },
            { key: "totals", title: "TOTALS" }
        ]
        const out = []
        // With the advanced copy the item's own mods make the fixed lines,
        // prefixes and suffixes (each with the stat line that searches for it).
        const mods = v.mods || []
        const linked = {}
        // Index loops: no array iterators in Qt's JavaScript (0.8.43 crashed in one).
        for (let k = 0; k < mods.length; k++) if (mods[k].filter !== null) linked[mods[k].filter] = true
        // A mod of two lines: its further lines stand right under it, each
        // with its own tick box (not in a group of their own further down).
        for (let k = 0; k < mods.length; k++) if (mods[k].filter !== null && mods[k].group !== "lines") for (let i = 0; i < (mods[k].more || []).length; i++) linked[mods[k].more[i]] = true
        for (let n = 0; n < order.length; n++) {
            const g = order[n]
            let list = []
            let count = 0
            if (g.set) {
                // A group's lines, the item's own mods among them with their rows.
                const sets = v.sets || []
                let info = null
                for (let k = 0; k < sets.length; k++) if (sets[k].n === g.set) info = sets[k]
                for (let k = 0; k < v.stats.length; k++) {
                    const s = v.stats[k]
                    if (s.set !== g.set) continue
                    let m = null
                    for (let j = 0; j < mods.length; j++) if (mods[j].filter === s.index) m = mods[j]
                    list.push({ mod: m, stat: s })
                }
                if (list.length === 0) continue
                out.push({ key: g.key, set: g.set, min: info ? info.min : 1, count: info ? info.count : 0, title: "GROUP " + win.setNames[g.set] + " · AT LEAST " + (info ? info.min : 1) + " OF THESE " + list.length, stats: list, first: out.length === 0 })
                continue
            }
            if (mods.length > 0 && (g.key === "fixed" || g.key === "prefix" || g.key === "suffix")) {
                const own = mods.filter(function (m) { return m.group === g.key && !(m.filter !== null && v.stats[m.filter].set > 0) })
                count = mods.filter(function (m) { return m.group === g.key }).length
                for (let k = 0; k < own.length; k++) {
                    const m = own[k]
                    list.push({ mod: m, stat: m.filter !== null ? v.stats[m.filter] : null })
                    if (m.filter !== null) for (let i = 0; i < (m.more || []).length; i++) if (v.stats[m.more[i]].set === 0) list.push({ mod: null, stat: v.stats[m.more[i]] })
                }
            } else {
                const all = v.stats.filter(function (s) {
                    if (linked[s.index] || s.set > 0) return false
                    if (mods.length > 0 && g.key === "lines") return s.group === "lines" || s.group === "fixed" || s.group === "prefix" || s.group === "suffix"
                    return s.group === g.key
                })
                count = all.length
                list = all.filter(function (s) { return !s.hidden || showHidden }).map(function (s) { return { mod: null, stat: s } })
            }
            if (list.length === 0) continue
            const counted = g.key === "prefix" || g.key === "suffix"
            out.push({ key: g.key, title: g.title + (counted ? "  " + count : ""), stats: list, first: out.length === 0 })
        }
        return out
    }
    // A mod's lines as the game's advanced copy writes them: the rolled
    // value, the tier's range dim in brackets.
    function modText(m) {
        // A mod of several lines with a stat line for each shows its first
        // line here; the others stand under it.
        const lines = m.filter !== null && m.more && m.more.length > 0 && m.more.length === m.lines.length - 1 ? [m.lines[0]] : m.lines
        return lines.map(function (l) {
            return l.parts.map(function (p) {
                const t = String(p.t).replace(/&/g, "&amp;").replace(/</g, "&lt;")
                return p.range ? "<font color=\"#8d8996\">(" + t + ")</font>" : t
            }).join("")
        }).join("<br>")
    }
    // A line as the game writes it: EE2's text with the value put in; a
    // positive flat "to" gets back the game's "+" ("# to Accuracy Rating").
    function lineText(s) {
        const t = s.value > 0 ? s.text.replace(/^#(%?) to /, "+#$1 to ") : s.text
        return t.replace(/#/g, s.value !== null ? statAmount(s.value) : "#")
    }

    // The game's rarity colours.
    function rarityColour(rarity) {
        switch (rarity) {
        case "Magic": return "#8888ff"
        case "Rare": return "#ffff77"
        case "Unique": return "#af6025"
        case "Gem": return "#1ba29b"
        case "Currency": return "#aa9e82"
        case "Divination Card": return "#c8c8c8"
        default: return "#c8c8c8"
        }
    }
    function currencyName(c) {
        const names = { exalted: "ex", divine: "div", chaos: "chaos", "no price": "no price" }
        return names[c] || c
    }
    // A stat's value as the game shows it (18.8 stays 18.8).
    function statAmount(n) { return String(Math.round(n * 100) / 100) }
    function amount(n) { return Math.abs(n) < 10 ? String(Math.round(n * 100) / 100) : String(Math.round(n)) }
    function statusColour(s) { return s === "online" ? Theme.accent() : s === "afk" ? Theme.muted() : "#5b5862" }

    Column {
        width: parent.width
        spacing: 10

        // Edge to edge under the title: the class's picture.
        Item {
            width: parent.width
            height: lookHead.height - 12
            visible: lookHead.shown
            LookHeader {
                id: lookHead
                x: -14
                y: -12
                width: win.width
                look: win.look
                following: win.follow && win.follow.follow && win.follow.follow.plan.ascendancy === (win.look ? win.look.ascendancy : "") ? win.follow.follow.name : ""
            }
        }
        // The league the trade site is asked for (chosen in the settings, ⚙;
        // MN, 0.8.55: the dropdown here opened under the chips), and ⚙.
        Item {
            width: parent.width
            height: 30
            visible: win.store !== null
            Text {
                anchors.left: parent.left
                anchors.right: ratesChip.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: win.store && win.store.league ? "LEAGUE  " + win.store.league : ""
                color: Theme.muted()
                font.family: Theme.display
                font.pixelSize: 11
                font.weight: Font.Bold
                font.letterSpacing: 1
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
            // What the currencies are worth in each other, and their last days.
            Chip {
                id: ratesChip
                anchors.right: fresh.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                visible: !win.showSettings
                text: "Rates"
                on: win.ratesOpen
                onClicked: { win.choosing = false; win.ratesChosen = !win.ratesChosen }
            }
            // The search from nothing: choose a base instead of copying an item.
            Chip {
                id: fresh
                anchors.right: gear.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                visible: !win.showSettings
                text: win.baseOpen ? "Back" : "New search"
                on: win.baseOpen
                onClicked: { const open = win.baseOpen; win.ratesChosen = false; win.choosing = !open }
            }
            IconButton {
                id: gear
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 30; height: 30
                icon: "settings"
                framed: true
                color: win.showSettings ? Theme.accent() : Theme.text()
                tip: win.showSettings ? "Back to the item" : "Price check settings"
                onClicked: win.showSettings = !win.showSettings
            }
        }

        // The item: its picture, name and kind.
        Row {
            width: parent.width
            spacing: headPicture.ready ? 10 : 0
            visible: win.v !== null && !win.baseOpen && !win.ratesOpen
            ItemPicture { id: headPicture; store: win.store; url: win.v && win.v.icon ? win.v.icon : win.v && win.v.base && win.store.learntIcons[win.v.base] ? win.store.learntIcons[win.v.base] : ""; box: 44 }
        Column {
            width: parent.width - headPicture.width - parent.spacing
            spacing: 2
            Text {
                width: parent.width
                elide: Text.ElideRight
                text: win.v ? (win.v.blank ? (win.v.exact ? win.v.base : "Any " + win.v.category) : win.v.name) : ""
                color: win.rarityColour(win.v ? win.v.rarity : "")
                font.family: Theme.display
                font.pixelSize: 19
                font.weight: Font.Bold
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
            Text {
                width: parent.width
                elide: Text.ElideRight
                text: {
                    if (!win.v) return ""
                    if (win.v.blank) return win.v.exact ? "New search · add the mods you want, then SEARCH" : "New search · mods as on " + win.v.base + " · add what you want, then SEARCH"
                    const parts = [win.v.rarity]
                    if (win.v.baseType) parts.push(win.v.baseType)
                    if (win.v.itemLevel) parts.push("Item level " + win.v.itemLevel)
                    if (win.v.corrupted) parts.push("Corrupted")
                    if (win.v.sanctified) parts.push("Sanctified")
                    if (win.v.unidentified) parts.push("Unidentified")
                    return parts.join(" · ")
                }
                color: Theme.muted()
                font.family: Theme.body
                font.pixelSize: 11
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
        }
        }

        // A Sanctified item can no longer be changed (MN, 2026-12-24: bought
        // one and could not instil it): said plainly before anything else.
        Rectangle {
            width: parent.width
            height: sanctText.implicitHeight + 12
            visible: win.v !== null && win.v.sanctified === true && !win.baseOpen && !win.ratesOpen
            color: Qt.rgba(0.85, 0.22, 0.2, 0.16)
            border.color: Theme.red
            border.width: 1
            Text {
                id: sanctText
                x: 8
                y: 6
                width: parent.width - 16
                wrapMode: Text.WordWrap
                textFormat: Text.StyledText
                text: "<b>SANCTIFIED</b> · it can no longer be instilled, and most crafting (orbs, omens, essences) no longer works on it. It stays as it is: wear it or sell it."
                color: Theme.text()
                font.family: Theme.body
                font.pixelSize: 12
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
        }
        Text {
            width: parent.width
            visible: text.length > 0
            wrapMode: Text.WordWrap
            text: win.store ? win.store.error : ""
            color: Theme.red
            font.family: Theme.body
            font.pixelSize: 12
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
        Text {
            width: parent.width
            visible: !win.v && !win.baseOpen && !win.ratesOpen && win.store && !win.store.busy && win.store.error.length === 0
            wrapMode: Text.WordWrap
            text: "Hover an item in Path of Exile 2 and press Ctrl+C: its price shows here. Or start a search from nothing with NEW SEARCH."
            color: Theme.textSoft()
            font.family: Theme.body
            font.pixelSize: 12
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
        // Why a Ctrl+C in the game would not be heard (shown, not guessed).
        Text {
            width: parent.width
            visible: text.length > 0
            wrapMode: Text.WordWrap
            text: {
                if (!win.store) return ""
                if (Poe2.watchError.length > 0) return "Copies can't be read: " + Poe2.watchError
                if (!win.store.on && !win.v) return "Copies are read only while Path of Exile 2 runs and Game Companion sees it (the game row shows PATH OF EXILE 2)."
                return ""
            }
            color: Poe2.watchError.length > 0 ? Theme.red : Theme.muted()
            font.family: Theme.body
            font.pixelSize: 11
            style: Theme.textStyle(); styleColor: Theme.shadow
        }

        // An unidentified unique: the game names only its base, which
        // several uniques share, so which one it is is chosen here (as in
        // Exiled Exchange 2; MN, 2026-12-20). Until then the base is searched.
        Column {
            width: parent.width
            spacing: 6
            visible: win.v !== null && !win.showSettings && win.v.choices !== undefined && win.v.choices.length > 0
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                text: win.v && win.v.chosen ? "UNIDENTIFIED · PRICED AS" : "UNIDENTIFIED · WHICH ONE IS IT?"
                color: win.v && win.v.chosen ? Theme.muted() : Theme.accent()
                font.family: Theme.display
                font.pixelSize: 12
                font.weight: Font.Bold
                font.letterSpacing: 1
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
            // Two in a row, each with its picture (as Exiled Exchange 2 shows them).
            Grid {
                id: choiceGrid
                width: parent.width
                columns: 2
                spacing: 6
                Repeater {
                    model: win.v && win.v.choices ? win.v.choices : []
                    delegate: Rectangle {
                        id: choice
                        required property var modelData
                        readonly property bool on: win.v !== null && win.v.chosen === modelData.refName
                        width: (choiceGrid.width - choiceGrid.spacing) / 2
                        height: 40
                        color: on ? Theme.tint(0.14) : (choiceMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent")
                        border.color: on ? Theme.accent() : Theme.edge
                        Row {
                            x: 6
                            width: parent.width - 12
                            height: parent.height
                            spacing: choicePicture.ready ? 8 : 0
                            ItemPicture { id: choicePicture; anchors.verticalCenter: parent.verticalCenter; store: win.store; url: choice.modelData.icon || ""; box: 32 }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - choicePicture.width - parent.spacing
                                elide: Text.ElideRight
                                maximumLineCount: 2
                                wrapMode: Text.WordWrap
                                lineHeight: 0.9
                                text: choice.modelData.name
                                color: choice.on ? Theme.accent() : (choiceMouse.containsMouse ? Theme.text() : Theme.textSoft())
                                font.family: Theme.body
                                font.pixelSize: 12
                                style: Theme.textStyle(); styleColor: Theme.shadow
                            }
                        }
                        PressArea { id: choiceMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.store.identify(choice.modelData.refName) }
                    }
                }
            }
        }

        // The currency rates.
        Loader {
            width: parent.width
            active: win.ratesOpen
            visible: active
            sourceComponent: Column {
                id: ratesPage
                property string tab: win.store && win.store.demo.indexOf("holding") >= 0 ? "hold" : "rates"
                spacing: 10
                WindowTabs { tabs: [["rates", "Rates"], ["hold", "Worth holding"]]; current: ratesPage.tab; onPicked: (id) => ratesPage.tab = id }
                RatesView {
                    width: parent.width
                    visible: ratesPage.tab === "rates"
                    store: win.store
                    listHeight: Math.max(150, 250 + win.grow + win.demoTall)
                }
                HoldingView {
                    width: parent.width
                    visible: open
                    open: ratesPage.tab === "hold"
                    store: win.store
                    listHeight: Math.max(200, 360 + win.grow + win.demoTall)
                }
            }
        }
        // The search from nothing: kind, base, item level, sockets, corruption.
        Loader {
            width: parent.width
            active: win.baseOpen
            visible: active
            sourceComponent: BasePicker {
                width: win.width > 0 ? parent.width : 0
                store: win.store
                listHeight: Math.max(160, 250 + win.grow + win.demoTall)
                onPicked: (spec) => { win.store.startBlank(spec); win.choosing = false }
                onFound: (row) => { win.store.find(row); win.choosing = false }
            }
        }

        // The item filters, then what kind of listings and which currency.
        Flow {
            width: parent.width
            spacing: 6
            visible: win.v !== null && win.linesShown && !win.baseOpen && !win.ratesOpen
            Chip {
                visible: win.v !== null && win.v.api !== "bulk"
                readonly property var kinds: ({ securable: "Instant buyout", available: "In person", any: "Any listing", online: "Online" })
                text: win.v ? (kinds[win.v.listingType] || win.v.listingType) : ""
                on: true
                onClicked: win.store.setTrade("listingType", win.v.listingType === "securable" ? "available" : win.v.listingType === "available" ? "any" : "securable")
            }
            Chip {
                visible: win.v !== null && win.v.api !== "bulk"
                text: win.v && win.v.currency ? "In " + win.v.currency : "Any currency"
                on: win.v !== null && win.v.currency !== ""
                onClicked: {
                    const next = { "": "exalted", exalted: "divine", divine: "chaos", chaos: "" }
                    win.store.setTrade("currency", next[win.v.currency] !== undefined ? next[win.v.currency] : "")
                }
            }
            // A search from nothing: which corruption, and this base or its kind.
            Chip {
                visible: win.v !== null && win.v.blank === true
                text: win.v && win.v.blank ? win.corruptNames[win.v.corrupt] : ""
                on: win.v !== null && win.v.corrupt !== "any"
                onClicked: win.store.setCorrupt(win.corruptNext[win.v.corrupt])
            }
            Chip {
                visible: win.v !== null && win.v.blank === true
                text: win.v && win.v.blank ? (win.v.exact ? "Only " + win.v.base : "Any " + win.v.category) : ""
                on: win.v !== null && win.v.exact === true
                onClicked: win.store.setExact(!win.v.exact)
            }
            Repeater {
                model: win.v ? win.v.filters : []
                delegate: Chip {
                    required property var modelData
                    text: modelData.label + (modelData.value !== null ? " " + modelData.value + (modelData.max !== null && modelData.max !== modelData.value ? "–" + modelData.max : "") : "")
                    on: !modelData.disabled
                    onClicked: win.store.toggleFilter(modelData.key)
                }
            }
        }

        // The augment sockets wanted (MN, 2026-12-27): the counts this
        // kind of gear can have as buttons, or typed as lowest and highest.
        Flow {
            id: socketRow
            readonly property var so: win.v ? win.v.sockets : null
            width: parent.width
            spacing: 6
            visible: !!so && !win.baseOpen && !win.ratesOpen
            Text {
                height: 26
                verticalAlignment: Text.AlignVCenter
                text: "AUGMENT SOCKETS"
                color: Theme.muted()
                font.family: "Rajdhani"
                font.weight: Font.Bold
                font.pixelSize: 11
                font.letterSpacing: 1.6
            }
            Chip { text: "Any"; on: !!socketRow.so && socketRow.so.min === null && socketRow.so.max === null; onClicked: win.store.setSockets(null, null) }
            Repeater {
                model: socketRow.so ? socketRow.so.most : 0
                delegate: Chip {
                    required property int index
                    text: (index + 1) + "+"
                    on: !!socketRow.so && socketRow.so.min === index + 1
                    onClicked: win.store.setSockets(index + 1, undefined)
                }
            }
            Item { width: 4; height: 26 }
            RangeField { y: 2; placeholder: "min"; value: socketRow.so ? socketRow.so.min : null; onEdited: (n) => win.store.setSockets(n, undefined) }
            RangeField { y: 2; placeholder: "max"; value: socketRow.so ? socketRow.so.max : null; onEdited: (n) => win.store.setSockets(undefined, n) }
            Text {
                width: parent.width
                text: "Counts every socket on the item, filled or empty."
                color: Theme.dim()
                font.family: "Inter"
                font.pixelSize: 11
            }
        }

        // The base values wanted on a search from nothing.
        Flow {
            width: parent.width
            spacing: 6
            visible: !!win.v && !!win.v.baseValues && win.v.baseValues.length > 0 && !win.baseOpen && !win.ratesOpen
            Text {
                height: 26
                verticalAlignment: Text.AlignVCenter
                text: "BASE VALUES"
                color: Theme.muted()
                font.family: "Rajdhani"; font.weight: Font.Bold; font.pixelSize: 11; font.letterSpacing: 1.6
            }
            Repeater {
                model: win.v && win.v.baseValues ? win.v.baseValues : []
                delegate: Row {
                    id: valueBox
                    required property var modelData
                    spacing: 4
                    height: 26
                    Text { anchors.verticalCenter: parent.verticalCenter; text: valueBox.modelData.label; color: Theme.textSoft(); font.family: "Inter"; font.pixelSize: 12 }
                    RangeField { anchors.verticalCenter: parent.verticalCenter; placeholder: "min"; value: valueBox.modelData.min; onEdited: (n) => win.store.setBaseValue(valueBox.modelData.key, n, undefined) }
                    RangeField { anchors.verticalCenter: parent.verticalCenter; placeholder: "max"; value: valueBox.modelData.max; onEdited: (n) => win.store.setBaseValue(valueBox.modelData.key, undefined, n) }
                    Item { width: 6; height: 1 }
                }
            }
        }

        Item {
            width: parent.width
            height: Math.max(80, Math.min(pageColumn.implicitHeight, 470 + win.grow + win.demoTall))
            visible: win.v !== null && !win.baseOpen && !win.ratesOpen
            WheelScroll {
                flick: page
                step: 90
            }
            Flickable {
                id: page
                anchors.fill: parent
                contentHeight: pageColumn.implicitHeight
                clip: true
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: pageColumn
                    width: page.width
                    spacing: 0

                    // The settings (⚙ in the window), in place of the item.
                    PriceSettings {
                        width: pageColumn.width
                        visible: win.showSettings
                        store: win.store
                    }

                    // Wear or sell, a unique's rolls, a weapon's damage, the estimate.
                    PriceWorth {
                        id: worthBox
                        follow: win.follow
                        width: pageColumn.width
                        visible: !win.showSettings && win.v !== null && implicitHeight > 0
                        store: win.store
                        planner: win.planner
                    }
                    // An uncut gem: which of the build's skills it raises.
                    GemWorth {
                        id: gemBox
                        width: pageColumn.width
                        visible: !win.showSettings && win.v !== null && gem !== null
                        store: win.store
                        planner: win.planner
                    }
                    Item { width: 1; height: worthBox.visible || gemBox.visible ? 12 : 0 }

                    // poe.ninja's price of a currency item (MN, 2026-11-15: on by
                    // default, Settings → Plugins → PoE 2 "poe.ninja prices").
                    Item {
                        readonly property var n: win.r && win.r.ninja ? win.r.ninja : (win.v ? win.v.ninja : null)
                        visible: !!n && !win.showSettings
                        width: pageColumn.width
                        height: visible ? 26 : 0
                        Text {
                            id: ninjaLabel
                            anchors.verticalCenter: parent.verticalCenter
                            text: "POE.NINJA"
                            color: Theme.dim()
                            font.family: Theme.display
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.letterSpacing: 1.5
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                        Text {
                            anchors.left: ninjaLabel.right
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: parent.n ? (parent.n.div >= 1 ? win.amount(parent.n.div) + " div" : win.amount(parent.n.exalted) + " ex") + (parent.n.div >= 1 ? " · " + win.amount(parent.n.exalted) + " ex" : (parent.n.div >= 0.01 ? " · " + win.amount(parent.n.div) + " div" : "")) : ""
                            color: Theme.text()
                            font.family: Theme.display
                            font.pixelSize: 14
                            font.weight: Font.Bold
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !!parent.n && parent.n.change !== null
                            text: parent.n && parent.n.change !== null ? "7 days " + (parent.n.change > 0 ? "+" : "") + win.amount(parent.n.change) + " %" : ""
                            color: Theme.muted()
                            font.family: Theme.body
                            font.pixelSize: 11
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                    }

                    // Listings: the price, how often, the seller's state, how old.
                    // A click shows the listed item as the trade site does (MN,
                    // 2026-11-15: "anklicken können und dann sehen ... die werte").
                    Text {
                        visible: !win.showSettings && win.r !== null && win.r.kind === "trade" && win.r.listed.length > 0
                        text: "CHEAPEST SELLERS"
                        color: Theme.muted()
                        font.family: Theme.display
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        font.letterSpacing: 1.6
                        bottomPadding: 3
                        style: Theme.textStyle(); styleColor: Theme.shadow
                    }
                    Repeater {
                        model: win.r && win.r.kind === "trade" && !win.showSettings ? (win.allSellers ? win.r.listed : win.r.listed.slice(0, 6)) : []
                        delegate: ListingRow {}
                    }

                    Item {
                        width: pageColumn.width
                        height: visible ? 32 : 0
                        visible: !win.showSettings && win.r !== null && win.r.kind === "trade" && win.r.listed.length > 6
                        Chip {
                            anchors.bottom: parent.bottom
                            text: win.allSellers ? "Only the cheapest six" : win.r && win.r.listed ? "All " + win.r.listed.length + " sellers" : ""
                            on: win.allSellers
                            onClicked: win.allSellers = !win.allSellers
                        }
                    }

                    // The items the estimate stands on when nobody sells the same
                    // (a wider search), listed as the direct ones are (MN,
                    // 2026-12-24: "so wie die direkten treffer das auch schon machen").
                    Column {
                        id: similarHead
                        readonly property var sim: win.r && win.r.kind === "trade" && !win.showSettings ? win.r.similar : null
                        visible: sim !== null && sim.listed.length > 0
                        width: pageColumn.width
                        topPadding: 8
                        spacing: 2
                        Text {
                            text: similarHead.sim ? "SIMILAR ITEMS IT WAS PRICED FROM · " + similarHead.sim.listed.length : ""
                            color: Theme.muted()
                            font.family: Theme.display
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            font.letterSpacing: 1.6
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            bottomPadding: 3
                            text: !similarHead.sim ? "" : similarHead.sim.text + (similarHead.sim.lines.length ? ": " + similarHead.sim.lines.join(" · ") : "") + ". Click one to see its mods."
                            color: Theme.dim()
                            font.family: Theme.body
                            font.pixelSize: 11
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                    }
                    Repeater {
                        model: similarHead.visible ? (win.allSimilar ? similarHead.sim.listed : similarHead.sim.listed.slice(0, 6)) : []
                        delegate: ListingRow { prefix: "similar:" }
                    }
                    Item {
                        width: pageColumn.width
                        height: visible ? 32 : 0
                        visible: similarHead.visible && similarHead.sim.listed.length > 6
                        Chip {
                            anchors.bottom: parent.bottom
                            text: win.allSimilar ? "Only the cheapest six" : similarHead.sim ? "All " + similarHead.sim.listed.length + " similar" : ""
                            on: win.allSimilar
                            onClicked: win.allSimilar = !win.allSimilar
                        }
                    }

                    // The currency exchange: what one costs, per currency asked.
                    Repeater {
                        model: win.r && win.r.kind === "bulk" && !win.showSettings ? win.r.groups : []
                        delegate: Column {
                            id: group
                            required property var modelData
                            readonly property string have: modelData.have
                            width: pageColumn.width
                            spacing: 0
                            Text {
                                text: ("Paid in " + win.currencyName(modelData.have) + " · " + modelData.total + " offers").toUpperCase()
                                color: Theme.dim()
                                font.family: Theme.display
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                font.letterSpacing: 1.5
                                topPadding: 6
                                bottomPadding: 4
                                style: Theme.textStyle(); styleColor: Theme.shadow
                            }
                            Repeater {
                                model: modelData.listed
                                delegate: Item {
                                    required property var modelData
                                    width: pageColumn.width
                                    height: 24
                                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 6; height: 6; color: win.statusColour(modelData.status) }
                                    Money {
                                        x: 14
                                        anchors.verticalCenter: parent.verticalCenter
                                        store: win.store
                                        amount: win.amount(modelData.rate)
                                        currency: group.have
                                    }
                                    Row {
                                        x: 104
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 128
                                        clip: true
                                        spacing: 6
                                        Repeater {
                                            model: modelData.conv || []
                                            delegate: Money {
                                                required property var modelData
                                                required property int index
                                                store: win.store
                                                before: index === 0 ? "≈ " : "· "
                                                amount: win.small(modelData.amount)
                                                currency: modelData.currency
                                                color: Theme.muted()
                                                size: 11
                                                bold: false
                                                family: Theme.body
                                            }
                                        }
                                    }
                                    Text {
                                        x: 238
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 238 - 84
                                        elide: Text.ElideRight
                                        text: modelData.stock + " in stock · " + modelData.account
                                        color: modelData.mine ? Theme.accent() : Theme.textSoft()
                                        font.family: Theme.body
                                        font.pixelSize: 11
                                        style: Theme.textStyle(); styleColor: Theme.shadow
                                    }
                                    Text {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.age
                                        color: Theme.dim()
                                        font.family: Theme.body
                                        font.pixelSize: 11
                                        style: Theme.textStyle(); styleColor: Theme.shadow
                                    }
                                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                                }
                            }
                        }
                    }
                    // The searched lines' own header, once a search is in.
                    Item {
                        width: pageColumn.width
                        height: visible ? 38 : 0
                        visible: !win.showSettings && win.r !== null && win.r.kind === "trade" && win.v !== null && win.v.stats.length > 0
                        Text {
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 7
                            text: (win.linesOpen ? "▾  " : "▸  ") + "SEARCHED LINES · " + win.linesOn + " OF " + win.linesAll
                            color: foldMouse.containsMouse ? Theme.text() : Theme.textSoft()
                            font.family: Theme.display
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            font.letterSpacing: 1.5
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                        PressArea { id: foldMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.linesOpen = !win.linesOpen }
                    }

                    // The lines as the game's tooltip orders them: the
                    // weapon's or armour's values, fixed lines (implicit,
                    // enchant, runes), prefixes, suffixes, then EE2's totals.
                    // Without the advanced copy explicit lines are one group.
                    Repeater {
                        model: win.linesShown ? win.groups : []
                        delegate: Column {
                            id: groupBox
                            required property var modelData
                            width: pageColumn.width
                            spacing: 0
                            Item {
                                width: parent.width
                                height: 26
                                Text {
                                    id: groupTitle
                                    anchors.left: parent.left
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 4
                                    text: groupBox.modelData.title
                                    color: groupBox.modelData.key === "prefix" || groupBox.modelData.key === "suffix" ? Theme.textSoft() : Theme.dim()
                                    font.family: Theme.display
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    font.letterSpacing: 1.5
                                    style: Theme.textStyle(); styleColor: Theme.shadow
                                }
                                // "At least N of these": N down and up.
                                Row {
                                    anchors.left: groupTitle.right
                                    anchors.leftMargin: 10
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 1
                                    spacing: 4
                                    visible: !!groupBox.modelData.set && win.v !== null
                                    Chip { text: "−"; onClicked: if (groupBox.modelData.min > 1) win.store.setGroupMin(groupBox.modelData.set, groupBox.modelData.min - 1) }
                                    Chip { text: "+"; onClicked: if (groupBox.modelData.min < groupBox.modelData.count) win.store.setGroupMin(groupBox.modelData.set, groupBox.modelData.min + 1) }
                                }
                                Text {
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 4
                                    visible: groupBox.modelData.first
                                    text: "MIN      MAX" + (win.tiersShown ? (win.modsShown ? "      TIER" : "                 RANGE  TIER") : "")
                                    color: Theme.dim()
                                    font.family: Theme.display
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    font.letterSpacing: 1.2
                                    style: Theme.textStyle(); styleColor: Theme.shadow
                                }
                            }
                            Repeater {
                                model: groupBox.modelData.stats
                                delegate: Item {
                                    id: row
                                    required property var modelData
                                    // The stat line (searchable), and the item's mod it stands for.
                                    readonly property var st: modelData.stat
                                    readonly property var md: modelData.mod
                                    readonly property bool off: !st || st.disabled
                                    width: groupBox.width
                                    height: Math.max(30, statBox.implicitHeight + 10)
                                    // The mod's tags, in their colours.
                                    readonly property var tags: win.store ? win.store.tagsOf(st, md) : []
                                    readonly property bool hasRange: !!st && (st.value !== null && st.group !== "totals" || st.min !== null)
                                    Rectangle { anchors.fill: parent; color: statMouse.containsMouse && (row.st || row.exact) ? Qt.rgba(1, 1, 1, 0.04) : "transparent" }
                                    // A mod counted in a total can be ticked too: it then becomes a line of its own.
                                    readonly property bool exact: !st && !!md && md.exact === true
                                    PressArea { id: statMouse; anchors.fill: parent; hoverEnabled: true; enabled: !!row.st || row.exact; cursorShape: Qt.PointingHandCursor; onClicked: row.st ? win.store.toggleStat(row.st.index) : win.store.searchExact(row.md.at) }
                                    Rectangle {
                                        id: box
                                        x: 2
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 12; height: 12
                                        visible: !!row.st || row.exact
                                        color: row.off ? "transparent" : Theme.accent()
                                        border.color: row.off ? "#5b5862" : Theme.accent()
                                    }
                                    Column {
                                        id: statBox
                                        anchors.left: box.right
                                        anchors.leftMargin: 9
                                        anchors.right: fields.left
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 3
                                        Text {
                                            id: statText
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            text: row.md
                                                ? win.modText(row.md) + (row.md.note ? "  <font color=\"#8d8996\">(" + row.md.note + ")</font>" : "") + (row.md.folded ? "  <font color=\"#8d8996\">(" + (row.md.folded === "totals" ? (row.md.exact ? "in TOTALS · tick for this exact line" : "searched under TOTALS") : (row.md.exact ? "in VALUES · tick for this exact line" : "searched under VALUES")) + ")</font>" : "")
                                                : win.lineText(row.st) + (win.secondLines[row.st.index] ? "  <font color=\"#8d8996\">(same mod as the line above)</font>" : "") + (row.st.note ? "  <font color=\"#8d8996\">(" + row.st.note + ")</font>" : "") + (row.st.hidden ? "  <font color=\"#8d8996\">(" + row.st.hidden + ")</font>" : "")
                                            textFormat: Text.StyledText
                                            color: row.off ? Theme.muted() : Theme.text()
                                            font.family: Theme.body
                                            font.pixelSize: 12
                                            style: Theme.textStyle(); styleColor: Theme.shadow
                                        }
                                        Flow {
                                            width: parent.width
                                            spacing: 3
                                            visible: row.tags.length > 0
                                            Repeater {
                                                model: row.tags
                                                delegate: ModTag { required property string modelData; text: modelData; lit: win.store.onlyTag === modelData; opacity: row.off ? 0.6 : 1 }
                                            }
                                        }
                                    }
                                    Row {
                                        id: fields
                                        anchors.right: tierBox.left
                                        anchors.rightMargin: win.tiersShown ? 10 : 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 4
                                        // A wanted mod: into the other group, or out again.
                                        // Any line: into a choice group (A, then B, C), or back to the must-haves.
                                        Chip {
                                            visible: !!row.st && row.st.group !== "properties"
                                            text: !row.st || row.st.set === 0 ? "One of" : win.setNames[row.st.set] + " → " + (row.st.set < 3 ? win.setNames[row.st.set + 1] : "Must")
                                            on: !!row.st && row.st.set > 0
                                            onClicked: win.store.setGroup(row.st.index, (row.st.set + 1) % 4)
                                        }
                                        Chip {
                                            visible: !!row.st && row.st.added === true
                                            text: "×"
                                            onClicked: win.store.unwant(row.st.index)
                                        }
                                        RangeField {
                                            visible: row.hasRange
                                            placeholder: "min"
                                            value: row.st ? row.st.min : null
                                            dp: !!row.st && row.st.dp
                                            dimmed: row.off
                                            onEdited: (n) => win.store.setRange(row.st.index, n, undefined)
                                        }
                                        RangeField {
                                            visible: row.hasRange
                                            placeholder: "max"
                                            value: row.st ? row.st.max : null
                                            dp: !!row.st && row.st.dp
                                            dimmed: row.off
                                            onEdited: (n) => win.store.setRange(row.st.index, undefined, n)
                                        }
                                    }
                                    // Its tier and that tier's range (from the advanced copy).
                                    Item {
                                        id: tierBox
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: win.tiersShown ? (win.modsShown ? 30 : 78) : 0
                                        height: 20
                                        visible: win.tiersShown
                                        Row {
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 6
                                            Text {
                                                anchors.baseline: tierText.baseline
                                                // Not beside the mods' own column (30 px): it ran over the max field.
                                                visible: !win.modsShown && !row.md && !!row.st && row.st.low !== null
                                                text: visible ? win.statAmount(row.st.low) + "–" + win.statAmount(row.st.high) : ""
                                                color: Theme.dim()
                                                font.family: Theme.body
                                                font.pixelSize: 10
                                                style: Theme.textStyle(); styleColor: Theme.shadow
                                            }
                                            Text {
                                                id: tierText
                                                width: 22
                                                horizontalAlignment: Text.AlignRight
                                                readonly property var tier: row.md ? row.md.tier : row.st ? row.st.tier : null
                                                text: tier !== null && tier !== undefined ? "T" + tier : ""
                                                color: tier === 1 ? Theme.accent() : Theme.textSoft()
                                                font.family: Theme.display
                                                font.pixelSize: 13
                                                font.weight: Font.Bold
                                                style: Theme.textStyle(); styleColor: Theme.shadow
                                            }
                                        }
                                    }
                                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                                }
                            }
                        }
                    }

                    // The mods this base can have, to add to the search.
                    Item {
                        width: pageColumn.width
                        height: visible ? 34 : 0
                        visible: win.linesShown && win.store !== null && win.store.possible !== null
                        Chip {
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 2
                            text: win.listOpen ? "Close the list" : "+ Add a mod this base can have"
                            on: win.listOpen
                            onClicked: win.picking = !win.listOpen
                        }
                    }
                    Loader {
                        width: pageColumn.width
                        active: win.listOpen && win.linesShown && win.store !== null && win.store.possible !== null
                        visible: active
                        sourceComponent: ModPicker { width: pageColumn.width; store: win.store }
                    }

                    // The lines EE2 leaves out at first (counted elsewhere,
                    // always the same …), on request.
                    Item {
                        width: pageColumn.width
                        height: hiddenCount > 0 && win.linesShown ? 32 : 0
                        visible: hiddenCount > 0 && win.linesShown
                        readonly property int hiddenCount: win.v ? win.v.stats.filter(function (s) { return !!s.hidden }).length : 0
                        Chip {
                            anchors.bottom: parent.bottom
                            text: win.showHidden ? "Fewer lines" : parent.hiddenCount + (parent.hiddenCount === 1 ? " more line" : " more lines")
                            on: win.showHidden
                            onClicked: win.showHidden = !win.showHidden
                        }
                    }
                    Text {
                        width: pageColumn.width
                        // Only where mods can be: not for currency and the like.
                        visible: win.v !== null && !win.v.advanced && win.linesShown && win.v.api !== "bulk" && win.v.stats.length > 0
                        topPadding: 8
                        wrapMode: Text.WordWrap
                        text: "For prefixes, suffixes and tiers hold Alt (the game's advanced mod key) while pressing Ctrl+C."
                        color: Theme.dim()
                        font.family: Theme.body
                        font.pixelSize: 11
                        style: Theme.textStyle(); styleColor: Theme.shadow
                    }


                }
            }
        }

        // SEARCH and what came back: under the list, always in sight.
        Item {
            width: parent.width
            height: 34
            visible: !win.showSettings && win.v !== null && !win.baseOpen && !win.ratesOpen
            TextButton {
                id: searchButton
                anchors.left: parent.left
                text: win.store && win.store.busy ? "Searching" : "Search"
                onClicked: win.store.search()
            }
            // The same search on the trade site, in the browser (only on a click).
            TextButton {
                id: siteButton
                anchors.left: searchButton.right
                anchors.leftMargin: 6
                text: "Trade site ↗"
                onClicked: win.store.openTrade()
            }
            // Into the PoE 2 session's loot (a currency stack or the item with its price).
            TextButton {
                id: sessionButton
                anchors.left: siteButton.right
                anchors.leftMargin: 6
                visible: !!win.session && (win.session.on || win.session.demoOn) && !!win.v
                width: visible ? implicitWidth : 0
                text: win.addedFor && win.addedFor === win.v ? "In session ✓" : "+ Session"
                onClicked: {
                    if (win.addedFor === win.v) return
                    win.session.addFromPrice(win.v, win.r, win.store.checkedText)
                    win.addedFor = win.v
                }
            }
            Text {
                anchors.left: sessionButton.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: {
                    if (!win.r) return win.v && win.v.api === "bulk" ? "Currency exchange" : ""
                    if (win.r.kind === "bulk") return "Currency exchange" + (win.r.done ? "" : " …")
                    return win.r.listed.length + " shown · " + (win.r.runeforgedHidden > 0 ? win.r.runeforgedHidden + " Runeforged hidden · " : "") + (win.r.similar && win.r.similar.listed.length ? win.r.similar.listed.length + " similar · " : "") + win.r.total + " listed" + (win.r.done ? "" : " …")
                }
                color: Theme.muted()
                font.family: Theme.body
                font.pixelSize: 11
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
        }
    }
}
