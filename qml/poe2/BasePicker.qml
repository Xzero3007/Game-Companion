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
    /// A shield's kind follows from its defence, as the game names them.
    readonly property var shieldNames: ({ "Evasion": "Buckler", "Armour/Evasion": "Targe", "Armour/Energy Shield": "Crest Shield" })
    readonly property var all: {
        if (!rawBases) return null
        const out = {}
        for (const n in rawBases) {
            const b = rawBases[n]
            out[n] = b[1] === "Warstaff" ? ["Quarterstaff", "", b[2]] : b[1] === "Timeless" ? [b[0], "Time-Lost", b[2]] : b[0] === "Shield" && shieldNames[b[1]] ? [shieldNames[b[1]], "", b[2]] : b
        }
        return out
    }
    /// The areas (MN, 2026-12-27: "Waffen ein Bereich, Rüstung ein Bereich,
    /// Schmuck ein Bereich ..."): each with its kinds in labelled rows. A
    /// kind is [label, kind] for gear and [label, section, kind] for the
    /// rest of the catalogue.
    readonly property var areas: [
        { key: "weapons", label: "Weapons", gear: true, rows: [
            ["One hand", [["Wand", "Wand"], ["Sceptre", "Sceptre"], ["Dagger", "Dagger"], ["Claw", "Claw"], ["Sword", "One Hand Sword"], ["Axe", "One Hand Axe"], ["Mace", "One Hand Mace"], ["Flail", "Flail"], ["Spear", "Spear"]]],
            ["Two hand", [["Staff", "Staff"], ["Quarterstaff", "Quarterstaff"], ["Sword", "Two Hand Sword"], ["Axe", "Two Hand Axe"], ["Mace", "Two Hand Mace"], ["Talisman", "Talisman"]]],
            ["Ranged", [["Bow", "Bow"], ["Crossbow", "Crossbow"], ["Trap", "Trap"]]]] },
        { key: "offhand", label: "Off-hand", gear: true, rows: [["", [["Shield", "Shield"], ["Buckler", "Buckler"], ["Crest Shield", "Crest Shield"], ["Targe", "Targe"], ["Focus", "Focus"], ["Quiver", "Quiver"]]]] },
        { key: "armour", label: "Armour", gear: true, rows: [["", [["Body Armour", "Body Armour"], ["Helmet", "Helmet"], ["Gloves", "Gloves"], ["Boots", "Boots"]]]] },
        { key: "jewellery", label: "Jewellery", gear: true, rows: [["", [["Amulet", "Amulet"], ["Ring", "Ring"], ["Belt", "Belt"]]]] },
        { key: "jewels", label: "Jewels", gear: true, rows: [["", [["Jewel", "Jewel"]]]] },
        { key: "gems", label: "Gems", gear: false, rows: [["", [["Skill gems", "gem", "Skill gems"], ["Support gems", "gem", "Support gems"], ["Meta gems", "gem", "Meta gems"], ["Uncut gems", "gem", "Uncut gems"], ["Other", "gem", "Other gems"]]]] },
        { key: "currency", label: "Currency", gear: false, rows: [["", [["Orbs and more", "currency", "Orbs and more"], ["Essences", "currency", "Essences"], ["Omens", "currency", "Omens"], ["Catalysts", "currency", "Catalysts"], ["Abyssal bones", "currency", "Abyssal bones"], ["Liquid emotions", "currency", "Liquid emotions"], ["Other", "currency", "Other"]]]] },
        { key: "runes", label: "Runes", gear: false, rows: [["", [["Runes", "runes", "Runes"], ["Soul cores", "runes", "Soul cores"], ["Idols", "runes", "Idols"], ["Other augments", "runes", "Other augments"]]]] },
        { key: "maps", label: "Maps", gear: false, rows: [["", [["Waystones", "maps", "Waystones"], ["Tablets", "maps", "Tablets"], ["Fragments", "maps", "Fragments"], ["Pinnacle keys", "maps", "Pinnacle keys"], ["Vault keys", "maps", "Vault keys"], ["Other", "maps", "Other"]]]] },
        { key: "flasks", label: "Flasks", gear: false, rows: [["", [["Flasks", "other", "Flasks"], ["Charms", "other", "Charms"], ["Relics", "other", "Relics"]]]] }
    ]
    property string area: "armour"
    /// Runeforged and Runemastered bases are left out unless asked for
    /// (MN, 2026-12-28: "weil ich das für gewöhnlich nicht will").
    property bool runeforged: false
    /// The base values wanted, by the trade site's key: { min, max }.
    property var values: ({})
    readonly property var valueFields: {
        if (forCraft || !gear || what === "unique") return []
        const def = [["ar", "Armour"], ["ev", "Evasion"], ["es", "Energy Shield"]]
        if (area === "armour" || (area === "offhand" && kind !== "Quiver")) {
            if (kind === "Focus") return [def[2]]
            if (sub === "") return def
            return def.filter(function (f) { return sub.indexOf(f[1]) >= 0 })
        }
        if (area === "weapons" && kind !== "Sceptre" && kind !== "Trap") return [["dps", "Total DPS"], ["pdps", "Physical DPS"], ["edps", "Elemental DPS"]]
        return []
    }
    function setValue(key, min, max) {
        const v = JSON.parse(JSON.stringify(values))
        const w = v[key] || { min: null, max: null }
        if (min !== undefined) w.min = min
        if (max !== undefined) w.max = max
        v[key] = w
        values = v
    }
    function wantedValues() {
        const out = {}
        for (let i = 0; i < valueFields.length; i++) { const k = valueFields[i][0]; if (values[k] && (values[k].min !== null || values[k].max !== null)) out[k] = values[k] }
        return out
    }
    /// Bases to craft on, uniques, or both (gear only).
    property string what: "base"
    readonly property var areaNow: { for (let i = 0; i < areas.length; i++) if (areas[i].key === area) return areas[i]; return areas[2] }
    readonly property bool gear: areaNow.gear
    readonly property bool basesOnly: forCraft || (gear && what === "base")
    /// The area's kinds that have anything to show: [[row label, [kind …]]].
    readonly property var kindRows: {
        const have = {}
        if (gear) {
            if (what !== "unique" || forCraft) { if (known && all) for (const n in known) if (all[n]) have[all[n][0]] = true }
            if (what !== "base" && !forCraft && catalog) for (let i = 0; i < catalog.unique.length; i++) have[catalog.unique[i].kind] = true
        } else if (catalog) {
            for (const sec in catalog) for (let i = 0; i < catalog[sec].length; i++) have[sec + "/" + catalog[sec][i].kind] = true
        }
        const out = []
        for (let r = 0; r < areaNow.rows.length; r++) {
            const list = areaNow.rows[r][1].filter(function (k) { return have[gear ? k[1] : k[1] + "/" + k[2]] })
            if (list.length > 0) out.push([areaNow.rows[r][0], list])
        }
        return out
    }
    /// The area's kinds as a set: gear kind or "section/kind".
    readonly property var areaKinds: {
        const out = {}
        for (let r = 0; r < areaNow.rows.length; r++) for (let i = 0; i < areaNow.rows[r][1].length; i++) { const k = areaNow.rows[r][1][i]; out[gear ? k[1] : k[1] + "/" + k[2]] = true }
        return out
    }
    readonly property int kindCount: { let n = 0; for (let i = 0; i < kindRows.length; i++) n += kindRows[i][1].length; return n }
    /// The chosen kind's sorts ("Armour", "Energy Shield" …), where it has any.
    readonly property var subs: {
        if (!known || !all) return []
        const seen = {}
        for (const n in known) if (all[n] && all[n][0] === kind && all[n][1]) seen[all[n][1]] = true
        return Object.keys(seen).sort()
    }
    readonly property var sectionName: ({ unique: "Unique", gem: "Gem", currency: "Currency", runes: "Augment", maps: "Maps and keys", other: "" })
    readonly property var catalog: store && store.catalog ? store.catalog : null
    /// The chosen row of a section other than the bases.
    property var chosenRow: null
    /// A row of the catalogue was chosen: { name, ns, cat, base }.
    signal found(var row)
    readonly property bool wantsCatalog: !forCraft && (!basesOnly || query.length > 0)
    readonly property bool waiting: !known || (wantsCatalog && !catalog)
    // Asked from the raw choices: a change handler can run before the
    // bindings above have followed the change.
    function needCatalog() {
        if (forCraft || !store) return
        let g = false
        for (let i = 0; i < areas.length; i++) if (areas[i].key === area) g = areas[i].gear
        if (query.length > 0 || !g || what !== "base") store.loadCatalog()
    }
    function firstKind() {
        for (let i = 0; i < areas.length; i++) if (areas[i].key === area) return areas[i].gear && area !== "jewels" ? areas[i].rows[0][1][0][1] : ""
        return ""
    }
    onAreaChanged: { chosen = ""; chosenRow = null; kind = firstKind(); needCatalog() }
    onWhatChanged: { chosen = ""; chosenRow = null; needCatalog() }
    onQueryChanged: needCatalog()
    // GC_DEMO=price,new,uniques: the unique jewels; price,new,seek: a name
    // typed; price,new,weapons / coins / both: other areas.
    Component.onCompleted: {
        const d = store && store.demo ? store.demo : ""
        if (forCraft) return
        if (d.indexOf("uniques") >= 0) { area = "jewels"; what = "unique" }
        if (d.indexOf("weapons") >= 0) { area = "weapons"; kind = "Quarterstaff" }
        if (d.indexOf("bothkinds") >= 0) what = "both"
        if (d.indexOf("coins") >= 0) area = "currency"
        if (d.indexOf("seek") >= 0) find.text = "heart"
    }
    readonly property var rows: {
        if (!known || !all) return []
        const q = query.toLowerCase()
        const out = []
        if (q.length > 0 || (gear && (forCraft || what !== "unique"))) for (const n in known) {
            const b = all[n]
            if (!b) continue
            if (!runeforged && !forCraft && b[2].indexOf("runeforged") >= 0) continue
            if (q.length > 0) { if (n.toLowerCase().indexOf(q) < 0) continue }
            else if (!areaKinds[b[0]] || (kind !== "" && b[0] !== kind) || (sub !== "" && b[1] !== sub)) continue
            const wide = q.length > 0 || kind === "" || (what === "both" && !forCraft)
            out.push({ name: n, kind: b[0], sub: b[1], icon: known[n] || (store.learntIcons[n] || ""), runeforged: b[2].indexOf("runeforged") >= 0, ns: "", note: (wide ? "Base · " + b[0] + (b[1] ? " · " : "") : "") + b[1] + (b[2].indexOf("runeforged") >= 0 ? (b[1] || wide ? " · " : "") + "Runeforged" : "") })
        }
        if (!forCraft && catalog && (q.length > 0 || !basesOnly)) for (const s in catalog) {
            if (q.length === 0 && (gear ? s !== "unique" : false)) continue
            const list = catalog[s]
            for (let i = 0; i < list.length; i++) {
                const r = list[i]
                if (q.length > 0) { if (r.name.toLowerCase().indexOf(q) < 0) continue }
                else if (gear) { if (!areaKinds[r.kind] || (kind !== "" && r.kind !== kind)) continue }
                else if (!areaKinds[s + "/" + r.kind] || (kind !== "" && s + "/" + r.kind !== kind)) continue
                out.push({ name: r.name, kind: r.kind, sub: "", icon: r.icon, runeforged: false, ns: r.ns, cat: r.cat, base: r.base,
                    note: q.length > 0 ? (sectionName[s] ? sectionName[s] + " · " : "") + (r.base || r.kind) : gear ? "Unique · " + (r.base || r.kind) : (kind === "" ? r.kind : "") })
            }
        }
        out.sort(function (a, b) { return a.name < b.name ? -1 : a.name > b.name ? 1 : 0 })
        return out
    }
    onKindChanged: { sub = ""; chosen = ""; chosenRow = null }
    readonly property var corruptNames: ({ no: "Not corrupted", yes: "Corrupted", twice: "Twice corrupted", any: "Corrupted or not" })
    readonly property var corruptNext: ({ no: "yes", yes: "twice", twice: "any", any: "no" })

    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: picker.waiting ? "Reading the list…" : picker.forCraft ? "Choose the base you want to craft on." : picker.query.length > 0 ? "Choose what you look for. A base is opened empty, for the mods you want; anything else is searched as if you had copied it." : picker.basesOnly ? "Choose what you look for. The mods it can have come after." : picker.gear ? "Choose what you look for. A base is opened empty, for the mods you want; a unique is searched as if you had copied it." : "Choose what you look for. It is searched as if you had copied it in the game."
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
    // The areas: equipment, then everything else.
    Repeater {
        model: picker.forCraft ? [true] : [true, false]
        delegate: Item {
            id: band
            required property bool modelData
            width: picker.width
            height: bandFlow.height
            visible: picker.query.length === 0
            Text {
                id: bandName
                width: 74
                height: 26
                verticalAlignment: Text.AlignVCenter
                text: band.modelData ? "EQUIPMENT" : "THE REST"
                color: Theme.muted()
                font.family: Theme.display; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1.2
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
            Flow {
                id: bandFlow
                anchors.left: bandName.right
                anchors.right: parent.right
                spacing: 4
                Repeater {
                    model: picker.areas.filter(function (a) { return a.gear === band.modelData })
                    delegate: Chip {
                        required property var modelData
                        text: modelData.label
                        on: picker.area === modelData.key
                        onClicked: picker.area = modelData.key
                    }
                }
            }
        }
    }
    // Bases to craft on, uniques, or both.
    Row {
        spacing: 4
        visible: picker.query.length === 0 && picker.gear && !picker.forCraft
        Text {
            width: 74
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: "SHOW"
            color: Theme.muted()
            font.family: Theme.display; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1.2
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
        Chip { text: "Bases"; on: picker.what === "base"; onClicked: picker.what = "base" }
        Chip { text: "Uniques"; on: picker.what === "unique"; onClicked: picker.what = "unique" }
        Chip { text: "Both"; on: picker.what === "both"; onClicked: picker.what = "both" }
        Item { width: 8; height: 1 }
        Chip { text: picker.runeforged ? "With Runeforged" : "No Runeforged"; on: !picker.runeforged; onClicked: picker.runeforged = !picker.runeforged }
    }
    Rectangle { width: parent.width; height: 1; color: Theme.divider; visible: picker.query.length === 0 }
    // The area's kinds, in labelled rows.
    Repeater {
        model: picker.query.length === 0 && picker.kindCount > 1 ? picker.kindRows : []
        delegate: Item {
            id: kindRow
            required property var modelData
            required property int index
            width: picker.width
            height: kindFlow.height
            Text {
                id: kindName
                width: 74
                height: 26
                verticalAlignment: Text.AlignVCenter
                text: kindRow.modelData[0] !== "" ? kindRow.modelData[0].toUpperCase() : "KIND"
                color: Theme.muted()
                font.family: Theme.display; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1.2
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
            Flow {
                id: kindFlow
                anchors.left: kindName.right
                anchors.right: parent.right
                spacing: 4
                Chip { visible: kindRow.index === 0; text: "All"; on: picker.kind === ""; onClicked: picker.kind = "" }
                Repeater {
                    model: kindRow.modelData[1]
                    delegate: Chip {
                        required property var modelData
                        readonly property string key: picker.gear ? modelData[1] : modelData[1] + "/" + modelData[2]
                        text: modelData[0]
                        on: picker.kind === key
                        onClicked: picker.kind = key
                    }
                }
            }
        }
    }
    Flow {
        width: parent.width
        spacing: 4
        visible: picker.query.length === 0 && picker.gear && picker.what !== "unique" && picker.kind !== "" && picker.subs.length > 1
        Text {
            width: 70
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: picker.kind === "Jewel" ? "SORT" : "DEFENCE"
            color: Theme.muted()
            font.family: Theme.display; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1.2
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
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
                PressArea {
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
        visible: picker.chosenRow === null && ((picker.gear && (picker.forCraft || picker.what !== "unique")) || picker.query.length > 0)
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
        Repeater {
            model: picker.valueFields
            delegate: Row {
                id: wantBox
                required property var modelData
                spacing: 6
                height: 24
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: wantBox.modelData[1].toUpperCase()
                    color: Theme.muted()
                    font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 1
                    style: Theme.textStyle(); styleColor: Theme.shadow
                }
                RangeField { anchors.verticalCenter: parent.verticalCenter; placeholder: "min"; value: picker.values[wantBox.modelData[0]] ? picker.values[wantBox.modelData[0]].min : null; onEdited: (v) => picker.setValue(wantBox.modelData[0], v, undefined) }
                RangeField { anchors.verticalCenter: parent.verticalCenter; placeholder: "max"; value: picker.values[wantBox.modelData[0]] ? picker.values[wantBox.modelData[0]].max : null; onEdited: (v) => picker.setValue(wantBox.modelData[0], undefined, v) }
            }
        }
        Row {
            spacing: 6
            height: 24
            visible: !picker.forCraft && (picker.area !== "jewels" || picker.query.length > 0)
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
            text: picker.chosen !== "" ? picker.chosen + (picker.chosenRow && picker.chosenRow.base ? " · " + picker.chosenRow.base : "") : picker.standIn !== "" ? "No base needed: search the kind, or pick one above" : picker.forCraft || (picker.basesOnly && picker.query.length === 0) ? "No base chosen yet" : "Nothing chosen yet"
            color: picker.chosen !== "" ? Theme.text() : Theme.dim()
            font.family: Theme.body
            font.pixelSize: 12
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
        Chip {
            id: go
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: picker.standIn !== "" ? "Search any " + picker.kindLabel + (picker.sub !== "" ? " · " + picker.sub : "") : picker.chosenRow || (!picker.forCraft && picker.chosen === "" && (!picker.basesOnly || picker.query.length > 0)) ? "Search this" : picker.goText
            on: picker.chosen !== "" || picker.standIn !== ""
            opacity: picker.chosen !== "" || picker.standIn !== "" ? 1 : 0.45
            onClicked: picker.start()
        }
    }
    function choose(row) { chosenRow = row.ns ? row : null; chosen = row.name }
    /// Without a base chosen the kind is enough (MN, 2026-12-28: "es muss
    /// reichen was ich ausgewählt habe"): the first base of the chosen kind
    /// and defence stands in for the list of mods, and the search takes any
    /// base of that kind.
    readonly property string standIn: {
        if (forCraft || chosen !== "" || query.length > 0 || !gear || what === "unique" || kind === "") return ""
        for (let i = 0; i < rows.length; i++) if (rows[i].ns === "") return rows[i].name
        return ""
    }
    readonly property string kindLabel: {
        for (let r = 0; r < areaNow.rows.length; r++) for (let i = 0; i < areaNow.rows[r][1].length; i++) if (areaNow.rows[r][1][i][1] === kind) return kind
        return kind
    }
    function start() {
        if (chosenRow) { found(chosenRow); return }
        if (chosen === "" && standIn !== "") { picked({ base: standIn, kind: rawBases[standIn][0], itemLevel: itemLevel || 0, sockets: sockets || 0, corrupt: corrupt, exact: false, values: wantedValues(), runeforged: runeforged }); return }
        if (chosen === "" || !all || !all[chosen]) return
        picked({ base: chosen, kind: rawBases[chosen][0], itemLevel: itemLevel || 0, sockets: sockets || 0, corrupt: corrupt, exact: true, values: wantedValues() })
    }
}
