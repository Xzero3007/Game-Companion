import QtQuick
import ".."
import "../theme.js" as Theme

// The search from nothing (MN, 2026-12-20: "eine Suche von Grund auf"):
// the kind of item, then its base with the game's picture, the item level
// and sockets it must have at least, and which corruption. "Search this
// base" opens it in the price check as a Rare without mods; the wanted
// mods are then added from the list of what that base can have.
// Only bases the search knows are listed (PriceStore.knownBases).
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
    readonly property var all: store && store.craft && store.craft.data ? store.craft.data.bases : null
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
    readonly property var rows: {
        if (!known || !all) return []
        const q = query.toLowerCase()
        const out = []
        for (const n in known) {
            const b = all[n]
            if (!b) continue
            if (q.length > 0) { if (n.toLowerCase().indexOf(q) < 0) continue }
            else if (b[0] !== kind || (sub !== "" && b[1] !== sub)) continue
            out.push({ name: n, kind: b[0], sub: b[1], icon: known[n], runeforged: b[2].indexOf("runeforged") >= 0 })
        }
        out.sort(function (a, b) { return a.name < b.name ? -1 : a.name > b.name ? 1 : 0 })
        return out
    }
    onKindChanged: { sub = ""; chosen = "" }
    readonly property var corruptNames: ({ no: "Not corrupted", yes: "Corrupted", twice: "Twice corrupted", any: "Corrupted or not" })
    readonly property var corruptNext: ({ no: "yes", yes: "twice", twice: "any", any: "no" })

    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: !picker.known ? "Reading the list of bases…" : picker.forCraft ? "Choose the base you want to craft on." : "Choose what you look for. The mods it can have come after."
        color: Theme.textSoft()
        font.family: Theme.body
        font.pixelSize: 12
        style: Theme.textStyle(); styleColor: Theme.shadow
    }
    Rectangle {
        width: parent.width
        height: 26
        color: "transparent"
        border.color: find.activeFocus ? Theme.accent : "#3a3842"
        TextInput {
            id: find
            anchors.fill: parent
            anchors.leftMargin: 9
            anchors.rightMargin: 9
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.text()
            selectionColor: Theme.accent
            selectedTextColor: "#0c0c0f"
            font.family: Theme.body
            font.pixelSize: 12
            maximumLength: 60
            clip: true
            onTextChanged: picker.query = text.trim()
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: find.text.length === 0
                text: "Find a base by name…"
                color: Theme.dim()
                font: find.font
            }
            Accessible.name: "Find a base by name"
        }
    }
    Flow {
        width: parent.width
        spacing: 4
        visible: picker.query.length === 0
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
        visible: picker.query.length === 0 && picker.subs.length > 1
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
                readonly property bool on: picker.chosen === modelData.name
                width: list.width
                height: 40
                Rectangle {
                    anchors.fill: parent
                    color: row.on ? Qt.rgba(224 / 255, 165 / 255, 38 / 255, 0.14) : (over.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent")
                }
                Rectangle { visible: row.on; width: 2; height: parent.height; color: Theme.accent }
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
                    color: row.on ? Theme.accent : Theme.text()
                    font.family: Theme.body
                    font.pixelSize: 13
                    style: Theme.textStyle(); styleColor: Theme.shadow
                }
                Text {
                    id: what
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: (picker.query.length > 0 ? row.modelData.kind + (row.modelData.sub ? " · " : "") : "") + row.modelData.sub + (row.modelData.runeforged ? (row.modelData.sub || picker.query.length > 0 ? " · " : "") + "Runeforged" : "")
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
                    onClicked: picker.chosen = row.modelData.name
                    onDoubleClicked: { picker.chosen = row.modelData.name; picker.start() }
                }
            }
        }
        Text {
            anchors.centerIn: parent
            visible: picker.known !== null && picker.rows.length === 0
            text: "No base with this name"
            color: Theme.dim()
            font.family: Theme.body
            font.pixelSize: 12
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
    }
    Rectangle { width: parent.width; height: 1; color: Theme.divider }

    // What it must have at least, and which corruption.
    Flow {
        width: parent.width
        spacing: 8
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
                start: 80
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
                start: 0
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
            text: picker.chosen !== "" ? picker.chosen : "No base chosen yet"
            color: picker.chosen !== "" ? Theme.text() : Theme.dim()
            font.family: Theme.body
            font.pixelSize: 12
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
        Chip {
            id: go
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: picker.goText
            on: picker.chosen !== ""
            opacity: picker.chosen !== "" ? 1 : 0.45
            onClicked: picker.start()
        }
    }
    function start() {
        if (chosen === "" || !all || !all[chosen]) return
        picked({ base: chosen, kind: all[chosen][0], itemLevel: itemLevel || 0, sockets: sockets || 0, corrupt: corrupt, exact: true })
    }
}
