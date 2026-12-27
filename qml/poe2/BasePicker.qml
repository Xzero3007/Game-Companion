import QtQuick
import ".."
import "../theme.js" as Theme

// The search from nothing (MN, 2026-12-20: "eine Suche von Grund auf"):
// the kind of item, then its base with the game's picture, the item level
// and sockets it must have at least, and which corruption. "Search this
// base" opens it in the price check as a Rare without mods; the wanted
// mods are then added from the list of what that base can have.
// Only bases the search knows are listed (PriceStore.knownBases).
// Beside the bases (MN, 2026-12-27: "das soll meine Suche im Allgemeinen
// ersetzen, also muss ich alles finden können"): uniques by kind, gems,
// currency, map items and the rest (PriceStore.catalog); such a row is
// opened as if it had been copied in the game. A typed name looks through
// everything at once.
Column {
    id: picker
    /// The price store (`knownBases`, `craft`, `iconUrl`).
    property var store: null
    /// For the crafting helper: every base of the crafting data (also those
    /// the search does not know yet), and no sockets or corruption to choose.
    property bool forCraft: false
    property string goText: "Search this base"
    /// The room the list of bases may take.
    property int listHeight: 300
    property string kind: "Body Armour"
    property string sub: ""
    property string query: ""
    property string chosen: ""
    property var itemLevel: null
    property var sockets: null
    property string corrupt: "no"
    /// The choice: { base, kind, itemLevel, sockets, corrupt, exact }.
    signal picked(var spec)
    spacing: 8

    readonly property var known: {
        const k = store && store.knownBases ? store.knownBases : null
        if (!forCraft || !k || !all) return k
        const out = {}
        for (const n in all) if (all[n][2].indexOf("not_for_sale") < 0) out[n] = k[n] || ""
        return out
    }
    readonly property var rawBases: store && store.craft && store.craft.data ? store.craft.data.bases : null
    /// The bases by name: [kind, sort, tags], named as the game names them
    /// (the data files a Quarterstaff under Staff as "Warstaff"; MN,
    /// 2026-12-27: "ein Quarterstaff ist kein Staff").
    readonly property var all: {
        if (!rawBases) return null
        const out = {}
        for (const n in rawBases) {
            const b = rawBases[n]
            out[n] = b[1] === "Warstaff" ? ["Quarterstaff", "", b[2]] : b[1] === "Timeless" ? [b[0], "Time-Lost", b[2]] : b
        }
        return out
    }
    readonly property var kinds: {
        if (!known || !all) return []
        const seen = {}
        for (const n in known) if (all[n]) seen[all[n][0]] = true
        const order = ["Body Armour", "Helmet", "Gloves", "Boots", "Shield", "Focus", "Quiver", "Amulet", "Ring", "Belt", "Jewel"]
        const rest = Object.keys(seen).filter(function (k) { return order.indexOf(k) < 0 }).sort()
        return order.filter(function (k) { return seen[k] }).concat(rest)
    }
    /// The chosen kind's sorts ("Armour", "Energy Shield" …), where it has any.
    readonly property var subs: {
        if (!known || !all) return []
        const seen = {}
        for (const n in known) if (all[n] && all[n][0] === kind && all[n][1]) seen[all[n][1]] = true
        return Object.keys(seen).sort()
    }
    /// What is listed: the craftable bases, or one of the catalogue's
    /// sections (not in the crafting helper).
    property string section: "base"
    readonly property var sections: [["base", "Bases"], ["unique", "Uniques"], ["gem", "Gems"], ["currency", "Currency"], ["maps", "Maps and keys"], ["other", "Flasks and more"]]
    readonly property var sectionName: ({ base: "Base", unique: "Unique", gem: "Gem", currency: "Currency", maps: "Maps and keys", other: "" })
    readonly property var catalog: store && store.catalog ? store.catalog : null
    /// The chosen row of a section other than the bases.
    property var chosenRow: null
    /// A row of the catalogue was chosen: { name, ns, cat, base }.
    signal found(var row)
    readonly property bool waiting: !known || (!forCraft && !catalog && (section !== "base" || query.length > 0))
    function needCatalog() { if (!forCraft && store && (section !== "base" || query.length > 0)) store.loadCatalog() }
    onSectionChanged: { chosen = ""; chosenRow = null; kind = section === "base" ? "Body Armour" : ""; needCatalog() }
    onQueryChanged: needCatalog()
    // GC_DEMO=price,new,uniques: the unique jewels; price,new,seek: a name typed.
    Component.onCompleted: {
        const d = store && store.demo ? store.demo : ""
        if (forCraft) return
        if (d.indexOf("uniques") >= 0) { section = "unique"; kind = "Jewel" }
        if (d.indexOf("coins") >= 0) section = "currency"
        if (d.indexOf("seek") >= 0) find.text = "heart"
    }
    readonly property var rows: {
        if (!known || !all) return []
        const q = query.toLowerCase()
        const out = []
        if (section === "base" || q.length > 0) for (const n in known) {
            const b = all[n]
            if (!b) continue
            if (q.length > 0) { if (n.toLowerCase().indexOf(q) < 0) continue }
            else if (b[0] !== kind || (sub !== "" && b[1] !== sub)) continue
            out.push({ name: n, kind: b[0], sub: b[1], icon: known[n] || (store.learntIcons[n] || ""), runeforged: b[2].indexOf("runeforged") >= 0, ns: "", note: (q.length > 0 ? "Base · " + b[0] + (b[1] ? " · " : "") : "") + b[1] + (b[2].indexOf("runeforged") >= 0 ? (b[1] || q.length > 0 ? " · " : "") + "Runeforged" : "") })
        }
        if (!forCraft && catalog && (section !== "base" || q.length > 0)) for (const s in catalog) {
            if (q.length === 0 && s !== section) continue
            const list = catalog[s]
            for (let i = 0; i < list.length; i++) {
                const r = list[i]
                if (q.length > 0) { if (r.name.toLowerCase().indexOf(q) < 0) continue }
                else if (kind !== "" && r.kind !== kind) continue
                out.push({ name: r.name, kind: r.kind, sub: "", icon: r.icon, runeforged: false, ns: r.ns, cat: r.cat, base: r.base,
                    note: q.length > 0 ? (sectionName[s] ? sectionName[s] + " · " : "") + (r.base || r.kind) : (r.base || (kind === "" ? r.kind : "")) })
            }
        }
        out.sort(function (a, b) { return a.name < b.name ? -1 : a.name > b.name ? 1 : 0 })
        return out
    }
    /// The kinds of the chosen section (the bases have their own above).
    readonly property var catalogKinds: {
        if (section === "base" || !catalog || !catalog[section]) return []
        const seen = {}
        const list = catalog[section]
        for (let i = 0; i < list.length; i++) seen[list[i].kind] = true
        const order = ["Body Armour", "Helmet", "Gloves", "Boots", "Shield", "Focus", "Quiver", "Amulet", "Ring", "Belt", "Jewel", "Currency", "Waystones"]
        const rest = Object.keys(seen).filter(function (k) { return order.indexOf(k) < 0 && k !== "Other" }).sort()
        return order.filter(function (k) { return seen[k] }).concat(rest).concat(seen["Other"] ? ["Other"] : [])
    }
    onKindChanged: { sub = ""; chosen = ""; chosenRow = null }
    readonly property var corruptNames: ({ no: "Not corrupted", yes: "Corrupted", twice: "Twice corrupted", any: "Corrupted or not" })
    readonly property var corruptNext: ({ no: "yes", yes: "twice", twice: "any", any: "no" })

    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: picker.waiting ? "Reading the list…" : picker.forCraft ? "Choose the base you want to craft on." : picker.query.length > 0 ? "Choose what you look for. A base is opened empty, for the mods you want; anything else is searched as if you had copied it." : picker.section === "base" ? "Choose what you look for. The mods it can have come after." : "Choose what you look for. It is searched as if you had copied it in the game."
        color: Theme.textSoft()
        font.family: Theme.body
        font.pixelSize: 12
        style: Theme.textStyle(); styleColor: Theme.shadow
    }
    Rectangle {
        width: parent.width
        height: 26
        color: "transparent"
        border.color: find.activeFocus ? Theme.accent() : Theme.edge
        TextInput {
            id: find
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
            onTextChanged: picker.query = text.trim()
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: find.text.length === 0
                text: picker.forCraft ? "Find a base by name…" : "Find anything by name: base, unique, gem, currency…"
                color: Theme.dim()
                font: find.font
            }
            Accessible.name: picker.forCraft ? "Find a base by name" : "Find anything by name"
        }
    }
    Flow {
        width: parent.width
        spacing: 4
        visible: picker.query.length === 0 && !picker.forCraft
        Repeater {
            model: picker.sections
            delegate: Chip {
                required property var modelData
                text: modelData[1]
                on: picker.section === modelData[0]
                onClicked: picker.section = modelData[0]
            }
        }
    }
    Rectangle { width: parent.width; height: 1; color: Theme.divider; visible: picker.query.length === 0 && !picker.forCraft }
    Flow {
        width: parent.width
        spacing: 4
        visible: picker.query.length === 0 && picker.section !== "base" && picker.catalogKinds.length > 1
        Chip { text: "All"; on: picker.kind === ""; onClicked: picker.kind = "" }
        Repeater {
            model: picker.catalogKinds
            delegate: Chip {
                required property string modelData
                text: modelData
                on: picker.kind === modelData
                onClicked: picker.kind = modelData
            }
        }
    }
    Flow {
        width: parent.width
        spacing: 4
        visible: picker.query.length === 0 && picker.section === "base"
        Repeater {
            model: picker.kinds
            delegate: Chip {
                required property string modelData
                text: modelData
                on: picker.kind === modelData
                onClicked: picker.kind = modelData
            }
        }
    }
    Flow {
        width: parent.width
        spacing: 4
        visible: picker.query.length === 0 && picker.section === "base" && picker.subs.length > 1
        Chip { text: "All"; on: picker.sub === ""; onClicked: picker.sub = "" }
        Repeater {
            model: picker.subs
            delegate: Chip {
                required property string modelData
                text: modelData
                on: picker.sub === modelData
                onClicked: picker.sub = modelData
            }
        }
    }
    Rectangle { width: parent.width; height: 1; color: Theme.divider }

    // The bases: only the rows in sight exist, so only their pictures are
    // asked for.
    Item {
        width: parent.width
        height: picker.listHeight
        WheelScroll { flick: list; step: 96 }
        ListView {
            id: list
            anchors.fill: parent
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            model: picker.rows
            delegate: Item {
                id: row
                required property var modelData
                readonly property bool on: picker.chosen === modelData.name && (picker.chosenRow ? picker.chosenRow.ns : "") === modelData.ns
                width: list.width
                height: 40
                Rectangle {
                    anchors.fill: parent
                    color: row.on ? Theme.tint(0.14) : (over.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent")
                }
                Rectangle { visible: row.on; width: 2; height: parent.height; color: Theme.accent() }
                Item {
                    id: slot
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34; height: 34
                    ItemPicture { anchors.centerIn: parent; store: picker.store; url: row.modelData.icon; box: 34 }
                }
                Text {
                    anchors.left: slot.right
                    anchors.leftMargin: 10
                    anchors.right: what.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: row.modelData.name
                    color: row.on ? Theme.accent() : Theme.text()
                    font.family: Theme.body
                    font.pixelSize: 13
                    style: Theme.textStyle(); styleColor: Theme.shadow
                }
                Text {
                    id: what
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.note
                    color: Theme.dim()
                    font.family: Theme.body
                    font.pixelSize: 11
                    style: Theme.textStyle(); styleColor: Theme.shadow
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                MouseArea {
                    id: over
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: picker.choose(row.modelData)
                    onDoubleClicked: { picker.choose(row.modelData); picker.start() }
                }
            }
        }
        Text {
            anchors.centerIn: parent
            visible: !picker.waiting && picker.rows.length === 0
            text: picker.forCraft ? "No base with this name" : "Nothing with this name"
            color: Theme.dim()
            font.family: Theme.body
            font.pixelSize: 12
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
    }
    Rectangle { width: parent.width; height: 1; color: Theme.divider }

    // What it must have at least, and which corruption (bases only: the
    // rest is searched as a copied item, and set in the price check).
    Flow {
        width: parent.width
        spacing: 8
        visible: picker.chosenRow === null && (picker.section === "base" || picker.query.length > 0)
        Row {
            spacing: 6
            height: 24
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "ITEM LEVEL FROM"
                color: Theme.muted()
                font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 1
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
            RangeField {
                anchors.verticalCenter: parent.verticalCenter
                value: picker.itemLevel
                placeholder: "any"
                onEdited: (v) => picker.itemLevel = v === null ? null : Math.max(1, Math.min(100, v))
            }
        }
        Row {
            spacing: 6
            height: 24
            visible: !picker.forCraft && (picker.kind !== "Jewel" || picker.query.length > 0)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "SOCKETS FROM"
                color: Theme.muted()
                font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 1
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
            RangeField {
                anchors.verticalCenter: parent.verticalCenter
                value: picker.sockets
                placeholder: "any"
                onEdited: (v) => picker.sockets = v === null || v <= 0 ? null : Math.min(6, v)
            }
        }
        Chip {
            visible: !picker.forCraft
            text: picker.corruptNames[picker.corrupt]
            on: picker.corrupt !== "any"
            onClicked: picker.corrupt = picker.corruptNext[picker.corrupt]
        }
    }
    Item {
        width: parent.width
        height: 30
        Text {
            anchors.left: parent.left
            anchors.right: go.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: picker.chosen !== "" ? picker.chosen + (picker.chosenRow && picker.chosenRow.base ? " · " + picker.chosenRow.base : "") : picker.forCraft || (picker.section === "base" && picker.query.length === 0) ? "No base chosen yet" : "Nothing chosen yet"
            color: picker.chosen !== "" ? Theme.text() : Theme.dim()
            font.family: Theme.body
            font.pixelSize: 12
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
        Chip {
            id: go
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: picker.chosenRow || (!picker.forCraft && picker.chosen === "" && (picker.section !== "base" || picker.query.length > 0)) ? "Search this" : picker.goText
            on: picker.chosen !== ""
            opacity: picker.chosen !== "" ? 1 : 0.45
            onClicked: picker.start()
        }
    }
    function choose(row) { chosenRow = row.ns ? row : null; chosen = row.name }
    function start() {
        if (chosenRow) { found(chosenRow); return }
        if (chosen === "" || !all || !all[chosen]) return
        picked({ base: chosen, kind: rawBases[chosen][0], itemLevel: itemLevel || 0, sockets: sockets || 0, corrupt: corrupt, exact: true })
    }
}
