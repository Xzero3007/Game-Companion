import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// The planner's COMPARE tab (MN, 2026-12-23: "ich übernehme von
// unterschiedlichen Builds unterschiedliche Dinge"): the open build at the
// left, each build laid over it beside it, row by row: skills with their
// gems, gear slot by slot, the notable points. What another build has and
// the open one lacks is in that build's colour, and one click takes it over
// (Undo gives it back).
Item {
    id: page
    property var store: null
    property var compare: null
    property var pictures: null
    property var icons: ({})
    property var needIcons: function (names) { }
    signal showPoint(int id)
    readonly property var layers: compare ? compare.layers : []
    readonly property var rarityTint: ({ normal: "#c8c8c8", magic: "#8888ff", rare: "#ffff77", unique: "#d9773a" })
    readonly property real cellWidth: Math.max(250, (list.width - 8 - layers.length * 10) / (layers.length + 1))

    onLayersChanged: ask()
    onVisibleChanged: ask()
    function ask() {
        if (!visible || !store) return
        store.needTree()
        store.needDetails()
        const names = []
        for (let i = 0; i < layers.length; i++) {
            const p = layers[i].plan
            for (let k = 0; k < p.skills.length; k++) { names.push(p.skills[k].name); for (let s = 0; s < p.skills[k].supports.length; s++) names.push(p.skills[k].supports[s].name) }
            for (let g = 0; g < p.gear.length; g++) { names.push(p.gear[g].item.base); if (p.gear[g].item.rarity === "unique") names.push(p.gear[g].item.title) }
        }
        for (let i = 0; i < own.length; i++) { names.push(own[i].name); for (let s = 0; s < own[i].supports.length; s++) names.push(own[i].supports[s].name) }
        needIcons(names)
    }

    /// The open build's own skills: [{ name, group, supports: [{ name }] }].
    readonly property var own: {
        const groups = store && store.skills ? store.skills.groups : []
        const out = []
        for (let i = 0; i < groups.length; i++) {
            if (!groups[i].on || groups[i].granted) continue
            const gems = groups[i].gems.filter(function (g) { return g.on })
            const skill = gems.filter(function (g) { return !g.support && g.known })[0]
            if (skill) out.push({ name: skill.name, group: groups[i].index, supports: gems.filter(function (g) { return g.support }) })
        }
        return out
    }
    onOwnChanged: ask()
    /// Every skill of any of them: the open build's first.
    readonly property var skillRows: {
        const names = own.map(function (s) { return s.name })
        for (let i = 0; i < layers.length; i++) layers[i].plan.skills.forEach(function (s) { if (names.indexOf(s.name) < 0) names.push(s.name) })
        return names
    }
    function ownSkill(name) { for (let i = 0; i < own.length; i++) if (own[i].name === name) return own[i]; return null }
    function skillOf(layer, name) { for (let i = 0; i < layer.plan.skills.length; i++) if (layer.plan.skills[i].name === name) return layer.plan.skills[i]; return null }
    function gemsOf(skill, against) {
        if (!skill) return []
        const have = against ? against.supports.map(function (g) { return g.name }) : []
        return [{ name: skill.name, mark: against ? "" : "new" }].concat(skill.supports.map(function (g) { return { name: g.name, mark: have.indexOf(g.name) >= 0 ? "" : "new" } }))
    }
    readonly property var ownGear: {
        const out = {}
        const slots = store && store.gear ? store.gear.slots : []
        for (let i = 0; i < slots.length; i++) if (slots[i].item) out[slots[i].slot] = slots[i]
        return out
    }
    readonly property var slotRows: {
        const out = [], seen = {}
        const add = function (e) { if (e && !seen[e.slot]) { seen[e.slot] = true; out.push({ slot: e.slot, label: e.label }) } }
        const slots = store && store.gear ? store.gear.slots : []
        for (let i = 0; i < slots.length; i++) if (slots[i].item) add(slots[i])
        for (let i = 0; i < layers.length; i++) layers[i].plan.gear.forEach(add)
        return out
    }
    function gearOf(layer, slot) { for (let i = 0; i < layer.plan.gear.length; i++) if (layer.plan.gear[i].slot === slot) return layer.plan.gear[i]; return null }
    function pictureOf(item) { return item ? icons[item.title || ""] || icons[item.base] || "" : "" }

    /// The notables and keystones a build has, by name.
    function notables(ids) {
        const nodes = store && store.tree ? store.tree.nodes : []
        const out = []
        for (let i = 0; i < nodes.length; i++) if (ids[nodes[i].id] && (nodes[i].kind === "Notable" || nodes[i].kind === "Keystone")) out.push(nodes[i])
        out.sort(function (a, b) { return a.name.localeCompare(b.name) })
        return out
    }
    readonly property var ownIds: { const o = {}; const a = store && store.build ? store.build.alloc : []; for (let i = 0; i < a.length; i++) o[a[i]] = true; return o }

    component Title: Text {
        topPadding: 10
        color: Theme.text()
        font.family: Theme.display
        font.pixelSize: 14
        font.weight: Font.Bold
        font.letterSpacing: 2
    }
    component Small: TextButton { height: 24; pixelSize: 11; pad: 9 }
    component Cell: Rectangle {
        id: cell
        property color tint: "#fbe9a9"
        default property alias content: inside.data
        readonly property real needs: inside.implicitHeight + 16
        width: page.cellWidth
        color: Theme.card()
        border.color: Theme.divider
        Rectangle { width: 3; height: parent.height; color: cell.tint }
        Column { id: inside; x: 12; y: 8; width: parent.width - 20; spacing: 4 }
    }
    component Item1: Column {
        id: shown
        property var item: null
        property string none: ""
        width: parent ? parent.width : 0
        spacing: 2
        Text { visible: !shown.item; text: shown.none; color: Theme.dim(); font.family: Theme.body; font.pixelSize: 12 }
        ItemPicture { store: page.pictures; url: page.pictureOf(shown.item); box: 56 }
        Text { visible: !!shown.item; width: parent.width; wrapMode: Text.WordWrap; text: shown.item ? shown.item.name : ""; color: shown.item ? page.rarityTint[shown.item.rarity] : Theme.text(); font.family: Theme.body; font.pixelSize: 13; font.weight: Font.DemiBold }
        Text { visible: !!shown.item && shown.item.base !== shown.item.name; width: parent.width; elide: Text.ElideRight; text: shown.item ? shown.item.base : ""; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 11 }
        // The base values, as the game writes them (MN, 2026-12-24).
        BaseValues { width: shown.width; item: shown.item }
        Repeater {
            model: shown.item ? shown.item.lines : []
            delegate: Text { required property var modelData; width: shown.width; wrapMode: Text.WordWrap; text: modelData.text; color: "#a3a3ff"; font.family: Theme.body; font.pixelSize: 12 }
        }
    }

    Column {
        visible: page.layers.length === 0
        x: 24
        y: 24
        width: Math.min(parent.width - 48, 620)
        spacing: 8
        Title { text: "COMPARE BUILDS" }
        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            text: page.compare && page.compare.tabs.length > 1 ? "Tick the square on one or more of the builds above. Their skills, gems, gear and passive points then stand here beside the open build, and their trees lie over yours under TREE."
                : "Take in a second build first: under BUILDS, \"Find\"."
            color: Theme.textSoft()
            font.family: Theme.body
            font.pixelSize: 14
        }
    }

    Flickable {
        id: list
        visible: page.layers.length > 0
        x: 12
        width: parent.width - 24
        height: parent.height
        contentHeight: column.implicitHeight + 16
        contentWidth: Math.max(width, column.width)
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: column
            width: (page.layers.length + 1) * page.cellWidth + page.layers.length * 10
            spacing: 6
            Item { width: 1; height: 4 }
            // Whose column it is.
            Row {
                spacing: 10
                Cell {
                    height: needs
                    Text { width: parent.width; elide: Text.ElideRight; text: page.compare ? page.compare.nameOf(page.compare.open) : ""; color: "#fbe9a9"; font.family: Theme.body; font.pixelSize: 15; font.weight: Font.DemiBold }
                    Text { text: page.compare && page.compare.open === page.compare.mine ? "Your build" : "The open build"; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 12 }
                }
                Repeater {
                    model: page.layers
                    delegate: Cell {
                        required property var modelData
                        readonly property var n: page.compare.counts(modelData)
                        tint: modelData.tint
                        height: needs
                        Text { width: parent.width; elide: Text.ElideRight; text: modelData.name; color: modelData.tint; font.family: Theme.body; font.pixelSize: 15; font.weight: Font.DemiBold }
                        Text { width: parent.width; wrapMode: Text.WordWrap; text: (modelData.plan.ascendancy || modelData.plan.class) + ", level " + modelData.plan.level + " · " + n.both + " points the same, " + n.theirs + " different"; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 12 }
                    }
                }
            }
            Text {
                text: "In a build's colour: what the open build does not have. Click a coloured gem to put it into your skill; Undo takes everything back."
                color: Theme.muted()
                font.family: Theme.body
                font.pixelSize: 12
            }

            Title { text: "IN NUMBERS" }
            Rectangle {
                width: Math.min(column.width, list.width - 8)
                height: numbers.implicitHeight + 20
                color: Theme.card()
                border.color: Theme.divider
                CompareNumbers { id: numbers; x: 14; y: 10; width: parent.width - 28; full: true; store: page.store; compare: page.compare }
            }

            Title { text: "SKILLS AND GEMS" }
            Repeater {
                model: page.skillRows
                delegate: Row {
                    id: skillRow
                    required property string modelData
                    readonly property var mine: page.ownSkill(modelData)
                    readonly property real tall: { let m = ownCell.needs; for (let i = 0; i < theirs.count; i++) { const c = theirs.itemAt(i); if (c) m = Math.max(m, c.needs) } return m }
                    spacing: 10
                    Cell {
                        id: ownCell
                        height: skillRow.tall
                        GemRow { visible: !!skillRow.mine; width: parent.width; list: skillRow.mine ? page.gemsOf(skillRow.mine, skillRow.mine) : []; pictures: page.pictures; icons: page.icons }
                        Text { visible: !skillRow.mine; text: "You do not have " + skillRow.modelData; color: Theme.dim(); font.family: Theme.body; font.pixelSize: 12 }
                    }
                    Repeater {
                        id: theirs
                        model: page.layers
                        delegate: Cell {
                            id: their
                            required property var modelData
                            readonly property var skill: page.skillOf(modelData, skillRow.modelData)
                            tint: modelData.tint
                            height: skillRow.tall
                            GemRow {
                                visible: !!their.skill
                                width: parent.width
                                list: page.gemsOf(their.skill, skillRow.mine)
                                pictures: page.pictures
                                icons: page.icons
                                tint: their.modelData.tint
                                takes: !!skillRow.mine
                                onPicked: (i) => page.store.addSupport(skillRow.mine.group, their.skill.supports[i - 1].id)
                            }
                            Text { visible: !their.skill; text: "Not in this build"; color: Theme.dim(); font.family: Theme.body; font.pixelSize: 12 }
                            Small { visible: !!their.skill && !skillRow.mine; text: "Take this skill"; onClicked: page.store.takeSkill(their.skill) }
                        }
                    }
                }
            }

            Title { text: "GEAR" }
            Repeater {
                model: page.slotRows
                delegate: Column {
                    id: slotRow
                    required property var modelData
                    readonly property var mine: page.ownGear[modelData.slot] || null
                    readonly property real tall: { let m = ownGearCell.needs; for (let i = 0; i < theirGear.count; i++) { const c = theirGear.itemAt(i); if (c) m = Math.max(m, c.needs) } return m }
                    spacing: 3
                    Text { topPadding: 4; text: slotRow.modelData.label.toUpperCase(); color: Theme.muted(); font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 1.5 }
                    Row {
                        spacing: 10
                        Cell { id: ownGearCell; height: slotRow.tall; Item1 { item: slotRow.mine ? slotRow.mine.item : null; none: "Empty" } }
                        Repeater {
                            id: theirGear
                            model: page.layers
                            delegate: Cell {
                                id: worn
                                required property var modelData
                                readonly property var entry: page.gearOf(modelData, slotRow.modelData.slot)
                                tint: modelData.tint
                                height: slotRow.tall
                                Item1 { item: worn.entry ? worn.entry.item : null; none: "Empty" }
                                Small { visible: !!worn.entry; text: "Try it in your build"; onClicked: page.store.wearOther(slotRow.modelData.slot, worn.entry.text) }
                            }
                        }
                    }
                }
            }

            Title { text: "NOTABLE PASSIVES" }
            Row {
                id: noteRow
                readonly property real tall: { let m = ownNotes.needs; for (let i = 0; i < theirNotes.count; i++) { const c = theirNotes.itemAt(i); if (c) m = Math.max(m, c.needs) } return m }
                spacing: 10
                Cell {
                    id: ownNotes
                    height: noteRow.tall
                    Repeater {
                        model: page.visible ? page.notables(page.ownIds) : []
                        delegate: Text {
                            required property var modelData
                            readonly property bool shared: page.layers.some(function (l) { return l.ids[modelData.id] })
                            text: modelData.name + (shared ? "  ✓" : "")
                            color: shared ? Theme.textSoft() : "#fbe9a9"
                            font.family: Theme.body; font.pixelSize: 12
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.showPoint(modelData.id) }
                        }
                    }
                }
                Repeater {
                    id: theirNotes
                    model: page.layers
                    delegate: Cell {
                        id: notes
                        required property var modelData
                        tint: modelData.tint
                        height: noteRow.tall
                        Repeater {
                            model: page.visible ? page.notables(notes.modelData.ids) : []
                            delegate: Text {
                                required property var modelData
                                readonly property bool shared: page.ownIds[modelData.id] === true
                                text: modelData.name + (shared ? "  ✓" : "")
                                color: shared ? Theme.textSoft() : notes.modelData.tint
                                font.family: Theme.body; font.pixelSize: 12
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.showPoint(modelData.id) }
                            }
                        }
                    }
                }
            }
            Text { text: "✓ both have it. Click a point to see it in the tree."; color: Theme.dim(); font.family: Theme.body; font.pixelSize: 11 }
        }
    }
    WheelScroll { anchors.fill: list; flick: list; step: 90 }
    Rectangle {
        // Shows that the list goes on, and where it is.
        readonly property real over: list.contentHeight - list.height
        visible: list.visible && over > 1
        x: list.x + list.width + 2
        y: over > 0 ? (list.height - height) * Math.max(0, Math.min(1, list.contentY / over)) : 0
        width: 2
        height: list.contentHeight > 0 ? Math.max(24, list.height * list.height / list.contentHeight) : 0
        color: Qt.rgba(1, 1, 1, 0.3)
    }
}
