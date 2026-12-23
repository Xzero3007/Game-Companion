import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// The planner's STRONGER tab (MN, 2026-12-12: "der rechner muss durchrechnen
// wie ich am stärksten werde, welche items ich brauche"). One button works
// out, with Path of Building's own numbers: a better tree with the same
// points, the best support for each skill, and the mods that would bring
// most in each slot. The result is one list, the most worthwhile first; a
// tree or a support is taken over with a click (undo takes it back). The
// trade site is asked only when "Find offers" is pressed on a slot (MN,
// 2026-12-13): the listings are then tried in the build one by one.
Item {
    id: page
    property var store: null
    readonly property var plan: store ? store.plan : null
    readonly property var rarityTint: ({ normal: "#c8c8c8", magic: "#8888ff", rare: "#ffff77", unique: "#af6025" })
    readonly property var goals: [["damage", "Damage"], ["defence", "Toughness"], ["both", "Both"]]
    /// The offers of a slot by what they bring ("best") or by what they
    /// bring for their price ("value").
    property string order: "best"

    function pct(v) {
        const r = Math.round(v * 10) / 10
        return (r > 0 ? "+" : "") + r + " %"
    }
    function compact(v) {
        if (Math.abs(v) >= 1000000) return (Math.round(v / 10000) / 100) + "M"
        if (Math.abs(v) >= 10000) return (Math.round(v / 100) / 10) + "k"
        return String(Math.round(v))
    }
    function goalWord(goal) {
        return goal === "damage" ? "damage" : goal === "defence" ? "toughness" : "damage and toughness"
    }
    function names(list) {
        const count = {}
        const order = []
        for (let i = 0; i < list.length; i++) {
            const n = list[i].name || "Point"
            if (!count[n]) order.push(n)
            count[n] = (count[n] || 0) + 1
        }
        return order.map(function (n) { return count[n] > 1 ? count[n] + "× " + n : n }).join(", ")
    }
    function treeTitle(t) {
        let free = 0
        for (let i = 0; i < t.steps.length; i++) free += t.steps[i].into.length - t.steps[i].out.length
        const better = t.moved + (t.moved === 1 ? " point" : " points") + " placed better"
        if (free > 0) return "Spend " + free + (free === 1 ? " free point" : " free points") + (t.moved > 0 ? ", " + better : "")
        return "Rebuild the tree: " + better
    }
    function price(o) {
        const amount = Math.round(o.amount * 100) / 100
        let text = amount + " " + o.currency
        if (o.div > 0 && o.currency !== "divine") text += " (" + (o.div >= 0.1 ? Math.round(o.div * 100) / 100 : "<0.1") + " div)"
        return text
    }
    function sorted(list) {
        const out = list.slice()
        if (order === "value") out.sort(function (a, b) {
            const va = a.div > 0 ? a.worth / a.div : -1e9, vb = b.div > 0 ? b.worth / b.div : -1e9
            return vb - va
        })
        return out
    }

    /// What to do next, the most worthwhile first.
    readonly property var rows: {
        const p = plan
        if (!p) return []
        const out = []
        if (p.tree && p.tree.steps.length > 0) out.push({ kind: "tree", rank: p.tree.worth, tree: p.tree })
        const groups = p.skills ? p.skills.groups : []
        const share = p.goal === "damage" ? 1 : p.goal === "both" ? 0.5 : 0.05
        for (let i = 0; i < groups.length; i++) {
            const g = groups[i]
            // A side skill's gain counts less than the main skill's.
            if (g.idea) out.push({ kind: "skill", rank: g.idea.pct * share * (g.main ? 1 : 0.3), group: g })
        }
        for (let k = 0; k < p.slots.length; k++) {
            const m = p.slots[k]
            if (m.mods.length > 0) out.push({ kind: "item", rank: m.ideal ? m.ideal.worth : 0, slot: m })
        }
        out.sort(function (a, b) { return b.rank - a.rank })
        return out
    }

    component Header: Text {
        color: Theme.text()
        font.family: Theme.display
        font.pixelSize: 11
        font.weight: Font.Bold
        font.letterSpacing: 2
        style: Theme.textStyle(); styleColor: Theme.shadow
    }
    component Note: Text {
        width: parent ? parent.width : 0
        wrapMode: Text.WordWrap
        color: Theme.muted()
        font.family: Theme.body
        font.pixelSize: 11
    }
    component Small: TextButton {
        height: 22
        pixelSize: 10
        pad: 8
    }
    // A change of the build's numbers: gains in gold, losses in red.
    component Changes: Flow {
        id: flow
        property string lead: ""
        property var list: []
        spacing: 8
        Text {
            visible: flow.lead.length > 0
            text: flow.lead
            color: Theme.muted()
            font.family: Theme.body
            font.pixelSize: 11
        }
        Repeater {
            model: flow.list
            delegate: Text {
                required property var modelData
                text: modelData.text
                color: modelData.up ? Theme.accent() : Theme.red
                font.family: Theme.body
                font.pixelSize: 11
                font.weight: Font.Medium
            }
        }
    }

    // The goal, the points to move, the button.
    Item {
        id: side
        x: 12
        width: 250
        height: parent.height
        Column {
            width: parent.width - 12
            spacing: 6
            Item { width: 1; height: 6 }
            Header { text: "STRONGER IN" }
            Flow {
                width: parent.width
                spacing: 6
                Repeater {
                    model: page.goals
                    delegate: Chip {
                        required property var modelData
                        text: modelData[1]
                        on: !!page.store && page.store.goal === modelData[0]
                        onClicked: page.store.goal = modelData[0]
                    }
                }
            }
            Note {
                text: page.store && page.store.goal === "damage" ? "The main skill's damage. Toughness may not drop by more than a fiftieth."
                    : page.store && page.store.goal === "defence" ? "Path of Building's effective hit pool: what a hit must get through. Damage may not drop by more than a fiftieth."
                    : "Damage and effective hit pool count the same: a gain shown is the mean of the two."
            }
            Item { width: 1; height: 6 }
            Header { text: "POINTS TO MOVE" }
            Flow {
                width: parent.width
                spacing: 6
                Repeater {
                    model: [5, 10, 20, 40]
                    delegate: Chip {
                        required property int modelData
                        text: String(modelData)
                        on: !!page.store && page.store.respec === modelData
                        onClicked: page.store.respec = modelData
                    }
                }
            }
            Note { text: "How many passive points the tree may give back and place better. Points you have not spent yet are spent first." }
            Item { width: 1; height: 8 }
            TextButton {
                text: page.store && page.store.planBusy ? "Working…" : page.plan ? "Work it out again" : "Work it out"
                opacity: page.store && page.store.build && !page.store.planBusy ? 1 : 0.4
                onClicked: if (page.store && page.store.build && !page.store.planBusy) page.store.workOut()
            }
            Note {
                visible: !!page.store && page.store.planBusy
                text: page.store ? page.store.planStep + " · " + Math.round(page.store.planDone) + " %" : ""
                color: Theme.textSoft()
            }
            Note {
                visible: !!page.store && page.store.planStale && !page.store.planBusy
                text: "The build changed since: the numbers below are from before."
                color: Theme.accent()
            }
            Item { width: 1; height: 8 }
            Header { text: "TRADE SITE" }
            Note {
                text: "Nothing is sent while this works. Only \"Find offers\" on a slot asks the trade site for pieces with that slot's best mods"
                    + (page.store && page.store.price && page.store.price.league ? " (league " + page.store.price.league + ")" : "")
                    + "; each offer is then tried in your build."
            }
        }
        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.divider }
    }

    Flickable {
        id: list
        x: side.x + side.width + 12
        width: parent.width - x - 12
        height: parent.height
        contentHeight: column.implicitHeight + 12
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: column
            width: Math.min(list.width - 8, 860)
            spacing: 8
            Item {
                width: parent.width
                height: 28
                Header { anchors.bottom: parent.bottom; text: "DO THIS NEXT" }
            }
            Note {
                visible: !page.plan
                color: Theme.textSoft()
                font.pixelSize: 12
                text: page.store && page.store.planBusy ? "Working it out…"
                    : page.store && page.store.build ? "Press \"Work it out\": the planner tries a better tree with your points, every fitting support on each skill and every mod in each slot, and lists what brings most. It takes some seconds."
                    : "Open one of your builds first."
            }
            Note {
                visible: !!page.plan && page.rows.length === 0 && !!page.store && !page.store.planBusy
                color: Theme.textSoft()
                font.pixelSize: 12
                text: "Nothing found that would make this build stronger in " + (page.plan ? page.goalWord(page.plan.goal) : "") + "."
            }
            Repeater {
                model: page.rows
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property string kind: modelData.kind
                    readonly property var tree: modelData.tree || null
                    readonly property var group: modelData.group || null
                    readonly property var idea: group ? group.idea : null
                    readonly property var slot: modelData.slot || null
                    readonly property var found: slot && page.store ? (page.store.offers[slot.slot] || null) : null
                    width: column.width
                    height: body.implicitHeight + 20
                    color: Qt.rgba(1, 1, 1, 0.03)
                    border.color: Theme.divider
                    Column {
                        id: body
                        x: 12
                        y: 10
                        width: parent.width - 24
                        spacing: 5
                        Item {
                            width: parent.width
                            height: Math.max(title.implicitHeight, 18)
                            Text {
                                id: tag
                                anchors.baseline: title.baseline
                                text: row.kind === "tree" ? "TREE" : row.kind === "skill" ? "SKILL" : "GEAR"
                                color: Theme.muted()
                                font.family: Theme.display
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                font.letterSpacing: 1.5
                            }
                            Text {
                                id: title
                                x: 48
                                width: parent.width - 48 - gain.implicitWidth - 12
                                elide: Text.ElideRight
                                text: row.kind === "tree" ? page.treeTitle(row.tree)
                                    : row.kind === "skill" ? row.group.label + ": " + (row.idea.room ? "add " : "use ") + row.idea.name
                                    : row.slot.label + " · " + row.slot.worn
                                color: Theme.text()
                                font.family: Theme.body
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                            Text {
                                id: gain
                                anchors.right: parent.right
                                anchors.baseline: title.baseline
                                text: row.kind === "tree" ? page.pct(row.tree.worth)
                                    : row.kind === "skill" ? page.pct(row.idea.pct) + " " + row.group.label
                                    : row.slot.ideal && row.slot.ideal.worth > 0.05 ? "up to " + page.pct(row.slot.ideal.worth) : ""
                                color: Theme.accent()
                                font.family: Theme.body
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                        }

                        // A better tree: swap by swap.
                        Column {
                            visible: row.kind === "tree"
                            width: parent.width
                            spacing: 2
                            Repeater {
                                model: row.tree ? row.tree.steps : []
                                delegate: Text {
                                    required property var modelData
                                    width: parent.width
                                    wrapMode: Text.WordWrap
                                    textFormat: Text.StyledText
                                    text: (modelData.out.length > 0 ? "<font color=\"#ff6b5e\">Give back</font> " + page.names(modelData.out) + " <font color=\"" + Theme.muted() + "\">→</font> take " : "Take ")
                                        + page.names(modelData.into) + " <font color=\"" + Theme.accent() + "\">" + page.pct(modelData.worth) + "</font>"
                                    color: Theme.textSoft()
                                    font.family: Theme.body
                                    font.pixelSize: 11
                                }
                            }
                            Item { width: 1; height: 2 }
                            Changes {
                                width: parent.width
                                lead: "Together:"
                                list: row.tree && page.store ? page.store.changes(row.tree.delta, 7) : []
                            }
                            Item { width: 1; height: 2 }
                            Small {
                                text: "Take this tree"
                                opacity: page.store && !page.store.planStale ? 1 : 0.4
                                onClicked: if (page.store && !page.store.planStale) page.store.applyTree()
                            }
                        }

                        // A support for a skill.
                        Column {
                            visible: row.kind === "skill"
                            width: parent.width
                            spacing: 3
                            Note {
                                text: row.idea ? "Path of Building counts +" + page.compact(row.idea.gain) + " DPS for " + row.group.label + " (now " + page.compact(row.group.dps) + ")"
                                    + (row.group.main ? ", your main skill." : ", a side skill.") : ""
                                color: Theme.textSoft()
                            }
                            Note {
                                visible: !!row.idea && !!row.idea.swap
                                text: row.idea && row.idea.swap ? "In place of " + row.idea.swap.out + " (" + (row.idea.swap.brings < 1 ? "brings nothing to this skill's damage in these numbers; it may be there for something else" : "brings " + page.compact(row.idea.swap.brings) + " DPS") + "): " + page.pct(row.idea.swap.pct) + "." : ""
                            }
                            Note {
                                visible: !!row.idea && !!row.idea.rare
                                text: row.idea && row.idea.rare ? "If you own the lineage support " + row.idea.rare.name + ": " + page.pct(row.idea.rare.pct) + "." : ""
                            }
                            Item { width: 1; height: 2 }
                            Row {
                                spacing: 6
                                opacity: page.store && !page.store.planStale ? 1 : 0.4
                                Small {
                                    visible: !!row.idea && row.idea.room
                                    text: "Add to a free socket"
                                    onClicked: if (page.store && !page.store.planStale) page.store.applySupport(row.group.group, row.idea.gem, 0)
                                }
                                Small {
                                    visible: !!row.idea && !!row.idea.swap
                                    text: row.idea && row.idea.swap ? "Replace " + row.idea.swap.out : ""
                                    onClicked: if (page.store && !page.store.planStale) page.store.applySupport(row.group.group, row.idea.gem, row.idea.swap.index)
                                }
                            }
                        }

                        // A slot: the mods that would bring most, and the trade site's offers.
                        Column {
                            visible: row.kind === "item"
                            width: parent.width
                            spacing: 2
                            Repeater {
                                model: row.slot ? row.slot.mods.slice(0, 7) : []
                                delegate: Item {
                                    required property var modelData
                                    width: parent.width
                                    height: 16
                                    Text {
                                        width: parent.width - 70
                                        elide: Text.ElideRight
                                        text: modelData.text + (modelData.kind === "implicit" ? "  (of the base type)" : "")
                                        color: "#8888ff"
                                        font.family: Theme.body
                                        font.pixelSize: 11
                                    }
                                    Text {
                                        anchors.right: parent.right
                                        text: page.pct(modelData.worth)
                                        color: Theme.textSoft()
                                        font.family: Theme.body
                                        font.pixelSize: 11
                                    }
                                }
                            }
                            Item { width: 1; height: 2 }
                            Changes {
                                width: parent.width
                                visible: !!row.slot && !!row.slot.ideal
                                lead: "A rare with the best four at middle rolls, against yours:"
                                list: row.slot && row.slot.ideal && page.store ? page.store.changes(row.slot.ideal.delta, 5) : []
                            }
                            Item { width: 1; height: 2 }
                            Row {
                                spacing: 6
                                Small {
                                    visible: !!row.slot && !!row.slot.query
                                    text: row.found && row.found.busy ? "Asking…" : row.found ? "Ask again" : "Find offers"
                                    opacity: row.found && row.found.busy ? 0.4 : 1
                                    onClicked: if (page.store) page.store.findOffers(row.slot.slot)
                                    Accessible.name: "Find offers for " + (row.slot ? row.slot.label : "")
                                }
                                Small {
                                    visible: !!row.found && !!row.found.link
                                    text: "Trade site ↗"
                                    onClicked: page.store.openOffers(row.slot.slot)
                                }
                                Chip { visible: !!row.found && row.found.offers.length > 1; text: "Best"; on: page.order === "best"; onClicked: page.order = "best" }
                                Chip { visible: !!row.found && row.found.offers.length > 1; text: "Best for its price"; on: page.order === "value"; onClicked: page.order = "value" }
                            }
                            Note {
                                visible: !!row.found && !!row.found.error
                                text: row.found ? row.found.error : ""
                                color: Theme.red
                            }
                            Note {
                                visible: !!row.found && !row.found.busy && !row.found.error
                                text: row.found ? (row.found.total === 0 ? "The trade site lists nothing like it."
                                    : row.found.total + " on the trade site; the first " + row.found.offers.length + " tried in your build:") : ""
                            }
                            Repeater {
                                model: row.found ? page.sorted(row.found.offers) : []
                                delegate: Rectangle {
                                    id: offer
                                    required property var modelData
                                    width: parent.width
                                    height: offerBody.implicitHeight + 12
                                    color: Qt.rgba(0, 0, 0, 0.18)
                                    border.color: Theme.divider
                                    Column {
                                        id: offerBody
                                        x: 8
                                        y: 6
                                        width: parent.width - 16
                                        spacing: 2
                                        Item {
                                            width: parent.width
                                            height: 18
                                            Text {
                                                width: parent.width - offerGain.implicitWidth - offerPrice.implicitWidth - 30
                                                elide: Text.ElideRight
                                                text: offer.modelData.item.name + (offer.modelData.item.base && offer.modelData.item.base !== offer.modelData.item.name ? " · " + offer.modelData.item.base : "")
                                                color: page.rarityTint[offer.modelData.item.rarity] || Theme.text()
                                                font.family: Theme.body
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                            }
                                            Text {
                                                id: offerPrice
                                                anchors.right: offerGain.left
                                                anchors.rightMargin: 14
                                                text: page.price(offer.modelData)
                                                color: Theme.textSoft()
                                                font.family: Theme.body
                                                font.pixelSize: 12
                                            }
                                            Text {
                                                id: offerGain
                                                anchors.right: parent.right
                                                text: page.pct(offer.modelData.worth)
                                                color: offer.modelData.worth >= 0 ? Theme.accent() : Theme.red
                                                font.family: Theme.body
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                        Text {
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            text: offer.modelData.item.lines.map(function (l) { return l.text }).join("  ·  ")
                                            color: "#8888ff"
                                            font.family: Theme.body
                                            font.pixelSize: 11
                                        }
                                        Changes {
                                            width: parent.width
                                            lead: "Against yours:"
                                            list: page.store ? page.store.changes(offer.modelData.delta, 6) : []
                                        }
                                        Small {
                                            text: "Try it on"
                                            onClicked: page.store.wearOffer(row.slot.slot, offer.modelData.text)
                                            Accessible.name: "Try on " + offer.modelData.item.name
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    // GC_DEMO=planner-offers: the helmet's row is brought into view.
    Connections {
        target: page.store
        enabled: !!page.store && page.store.demoOn
        function onOffersChanged() { Qt.callLater(page.showAsked) }
    }
    function showAsked() {
        for (let i = 0; i < column.children.length; i++) {
            const c = column.children[i]
            if (c.slot && store.offers[c.slot.slot]) { list.contentY = Math.max(0, Math.min(c.y - 8, list.contentHeight - list.height)); return }
        }
    }
    WheelScroll { anchors.fill: list; flick: list; step: 80 }
    Rectangle {
        readonly property real over: list.contentHeight - list.height
        visible: over > 1
        x: list.x + list.width + 2
        y: over > 0 ? (list.height - height) * Math.max(0, Math.min(1, list.contentY / over)) : 0
        width: 2
        height: list.contentHeight > 0 ? Math.max(24, list.height * list.height / list.contentHeight) : 0
        color: Qt.rgba(1, 1, 1, 0.2)
    }
}
