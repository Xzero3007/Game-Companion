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
// Each proposal is three pictures (MN, 2026-12-23): how it is now, what to
// do, what comes of it. The
// trade site is asked only when "Find offers" is pressed on a slot (MN,
// 2026-12-13): the listings are then tried in the build one by one.
Item {
    id: page
    property var store: null
    readonly property var plan: store ? store.plan : null
    readonly property var build: store ? store.build : null
    /// The game's pictures: the price check's store, name -> address, and
    /// the asking for more of them (PlannerWindow).
    property var pictures: null
    property var icons: ({})
    property var needIcons: function (names) { }
    property var setTints: ["#ff3b30", "#35e05a", "#4fa8ff"]
    /// The step of the better tree that is pictured.
    property int treeStep: 0
    onPlanChanged: {
        if (!plan) return
        if (plan.tree && treeStep >= plan.tree.steps.length) treeStep = 0
        const names = []
        const groups = plan.skills ? plan.skills.groups : []
        for (let i = 0; i < groups.length; i++) {
            names.push(groups[i].gem)
            for (let k = 0; k < groups[i].supports.length; k++) names.push(groups[i].supports[k].name)
            if (groups[i].idea) names.push(groups[i].idea.name)
        }
        for (let i = 0; i < plan.slots.length; i++) {
            const it = plan.slots[i].item
            if (it) { names.push(it.base); if (it.rarity === "unique") names.push(it.title) }
        }
        needIcons(names)
        if (store.shown && store.tab === "stronger") store.needTree()
    }
    function pictureOf(item) { return item ? icons[item.title || ""] || icons[item.base] || "" : "" }
    /// The points before step `n` (0: as they are now; steps.length: all done).
    function allocAt(tree, n) {
        const on = {}
        const from = tree.before || []
        for (let i = 0; i < from.length; i++) on[from[i]] = true
        for (let k = 0; k < n; k++) {
            tree.steps[k].out.forEach(function (p) { delete on[p.id] })
            tree.steps[k].into.forEach(function (p) { on[p.id] = true })
        }
        return Object.keys(on).map(Number)
    }
    function idsOf(list) { return list.map(function (p) { return p.id }) }
    /// A number of the build before and after a change: [label, now, then].
    function beforeAfter(delta) {
        if (!delta || !build) return []
        const out = []
        const add = function (label, now, by, unit) {
            if (Math.abs(by || 0) < 0.5) return
            out.push({ label: label, now: compact(now) + unit, then: compact(now + by) + unit, up: by > 0 })
        }
        add("Damage per second", build.dps, delta.dps, "")
        add("Survival (EHP)", store.stat("TotalEHP"), delta.TotalEHP, "")
        add("Energy Shield", store.stat("EnergyShield"), delta.EnergyShield, "")
        add("Life", store.stat("Life"), delta.Life, "")
        add("Mana", store.stat("Mana"), delta.Mana, "")
        add("Evasion", store.stat("Evasion"), delta.Evasion, "")
        add("Armour", store.stat("Armour"), delta.Armour, "")
        add("Fire resistance", store.stat("FireResist"), delta.FireResist, "%")
        add("Cold resistance", store.stat("ColdResist"), delta.ColdResist, "%")
        add("Lightning resistance", store.stat("LightningResist"), delta.LightningResist, "%")
        add("Chaos resistance", store.stat("ChaosResist"), delta.ChaosResist, "%")
        add("Strength", store.stat("Str"), delta.Str, "")
        add("Dexterity", store.stat("Dex"), delta.Dex, "")
        add("Intelligence", store.stat("Int"), delta.Int, "")
        return out
    }
    /// The way of a support that is pictured: into a free socket, or in
    /// place of the weakest one when that brings more (or none is free).
    function swaps(idea) { return !!idea && !!idea.swap && (!idea.room || idea.swap.pct > idea.pct) }
    /// A skill's row of gems: "now", "do" (marked) or "then".
    function gemsOf(group, which) {
        const list = [{ name: group.gem || group.label, mark: "" }]
        const idea = group.idea
        const out = swaps(idea) ? idea.swap.index : -1
        for (let i = 0; i < group.supports.length; i++) {
            const s = group.supports[i]
            const goes = s.index === out
            if (which === "then" && goes) continue
            list.push({ name: s.name, mark: which === "do" && goes ? "out" : "" })
        }
        if (which !== "now" && idea) list.push({ name: idea.name, mark: "in" })
        return list
    }
    function isBest(slot, text) { return !!slot && !!slot.ideal && slot.ideal.lines.indexOf(text) >= 0 }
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
        height: 24
        pixelSize: 11
        pad: 9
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

    component Say: Text {
        width: parent ? parent.width : 0
        wrapMode: Text.WordWrap
        color: Theme.textSoft()
        font.family: Theme.body
        font.pixelSize: 12
    }
    component Arrow: Text {
        text: "➜"
        color: Theme.accent()
        font.pixelSize: 20
    }
    // The numbers before and after, a line each.
    component Numbers: Column {
        id: numbers
        property var list: []
        spacing: 3
        Repeater {
            model: numbers.list
            delegate: Item {
                id: line
                required property var modelData
                width: numbers.width
                height: 18
                Text { width: parent.width - values.width - 8; elide: Text.ElideRight; text: line.modelData.label; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12 }
                Row {
                    id: values
                    anchors.right: parent.right
                    spacing: 5
                    Text { text: line.modelData.now; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 12 }
                    Text { text: "→"; color: Theme.dim(); font.family: Theme.body; font.pixelSize: 12 }
                    Text { text: line.modelData.then; color: line.modelData.up ? "#7fdc9a" : "#ff8a7d"; font.family: Theme.body; font.pixelSize: 12; font.weight: Font.DemiBold }
                }
            }
        }
        Text { visible: numbers.list.length === 0; text: "No number changes much."; color: Theme.dim(); font.family: Theme.body; font.pixelSize: 12 }
    }
    // A picture of the tree round a step's points.
    component StepTree: PassiveTree {
        still: true
        tree: page.store ? page.store.tree : null
        art: page.store ? page.store.treeArt : null
        ascendancy: page.build ? page.build.ascendancy : ""
        attrs: page.build && page.build.attrs ? page.build.attrs : ({})
        sets: page.build && page.build.sets ? page.build.sets.nodes : ({})
        jewels: page.build && page.build.jewels ? page.build.jewels : ({})
        setTints: page.setTints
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
            width: Math.min(list.width - 8, 1180)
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
                    color: Theme.card()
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
                                    : row.kind === "skill" ? row.group.label + ": " + (page.swaps(row.idea) ? row.idea.name + " instead of " + row.idea.swap.out : "add " + row.idea.name)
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
                                    : row.kind === "skill" ? page.pct(page.swaps(row.idea) ? row.idea.swap.pct : row.idea.pct) + " " + row.group.label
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
                            readonly property var step: row.tree ? row.tree.steps[Math.min(page.treeStep, row.tree.steps.length - 1)] : null
                            id: treeBody
                            Say {
                                text: "In " + (row.tree ? row.tree.steps.length : 0) + " steps, each pictured below. Nothing changes in the game: do the steps there, or press \"Take this tree\" to keep it here in the planner."
                            }
                            Item { width: 1; height: 4 }
                            Row {
                                spacing: 8
                                visible: !!row.tree && row.tree.steps.length > 1
                                Small { text: "‹"; width: 26; pad: 0; opacity: page.treeStep > 0 ? 1 : 0.35; onClicked: if (page.treeStep > 0) page.treeStep--; Accessible.name: "The step before" }
                                Text { anchors.verticalCenter: parent.verticalCenter; text: "Step " + (page.treeStep + 1) + " of " + (row.tree ? row.tree.steps.length : 0); color: Theme.text(); font.family: Theme.body; font.pixelSize: 13; font.weight: Font.DemiBold }
                                Small { text: "›"; width: 26; pad: 0; opacity: row.tree && page.treeStep < row.tree.steps.length - 1 ? 1 : 0.35; onClicked: if (row.tree && page.treeStep < row.tree.steps.length - 1) page.treeStep++; Accessible.name: "The next step" }
                            }
                            Item { width: 1; height: 4 }
                            Loader {
                                width: parent.width
                                active: row.kind === "tree" && page.visible && !!treeBody.step
                                sourceComponent: Row {
                                    id: treePanes
                                    readonly property var step: treeBody.step
                                    readonly property var points: step ? page.idsOf(step.out).concat(page.idsOf(step.into)) : []
                                    readonly property real each: (width - 2 * 30) / 3
                                    readonly property real tall: Math.max(p1.needs, p2.needs, p3.needs)
                                    spacing: 5
                                    StepPane {
                                        id: p1
                                        width: treePanes.each; height: treePanes.tall
                                        number: 1; title: "NOW"
                                        StepTree { width: parent.width; height: 230; around: treePanes.points; alloc: page.allocAt(row.tree, page.treeStep) }
                                        Say { text: treePanes.step && treePanes.step.out.length > 0 ? "You have " + page.names(treePanes.step.out) + "." : "These points are not taken yet, and you have points left." }
                                    }
                                    Arrow { width: 20; y: treePanes.tall / 2 - 14 }
                                    StepPane {
                                        id: p2
                                        width: treePanes.each; height: treePanes.tall
                                        number: 2; title: "DO THIS"; tint: Theme.accent()
                                        StepTree { width: parent.width; height: 230; around: treePanes.points; alloc: page.allocAt(row.tree, page.treeStep); giveIds: treePanes.step ? page.idsOf(treePanes.step.out) : []; takeIds: treePanes.step ? page.idsOf(treePanes.step.into) : [] }
                                        Say {
                                            visible: !!treePanes.step && treePanes.step.out.length > 0
                                            textFormat: Text.StyledText
                                            text: treePanes.step ? "<font color=\"#ff6b5e\"><b>× Give back</b></font> " + page.names(treePanes.step.out) : ""
                                        }
                                        Say {
                                            textFormat: Text.StyledText
                                            text: treePanes.step ? "<font color=\"#46d97a\"><b>+ Take</b></font> " + page.names(treePanes.step.into) : ""
                                        }
                                    }
                                    Arrow { width: 20; y: treePanes.tall / 2 - 14 }
                                    StepPane {
                                        id: p3
                                        width: treePanes.each; height: treePanes.tall
                                        number: 3; title: "RESULT"; tint: "#46d97a"
                                        StepTree { width: parent.width; height: 230; around: treePanes.points; alloc: page.allocAt(row.tree, page.treeStep + 1) }
                                        Text {
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            text: treePanes.step ? page.pct(treePanes.step.worth) + " " + page.goalWord(row.tree.goal) : ""
                                            color: "#7fdc9a"
                                            font.family: Theme.body; font.pixelSize: 15; font.weight: Font.DemiBold
                                        }
                                        Numbers { width: parent.width; visible: !!treePanes.step && !!treePanes.step.delta; list: treePanes.step ? page.beforeAfter(treePanes.step.delta).slice(0, 5) : [] }
                                    }
                                }
                            }
                            Item { width: 1; height: 6 }
                            Header { text: "ALL STEPS" }
                            Repeater {
                                model: row.tree ? row.tree.steps : []
                                delegate: Rectangle {
                                    id: stepLine
                                    required property var modelData
                                    required property int index
                                    width: parent.width
                                    height: stepText.implicitHeight + 8
                                    color: page.treeStep === index ? Qt.rgba(1, 1, 1, 0.08) : stepArea.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent"
                                    Text {
                                        id: stepText
                                        x: 8; y: 4
                                        width: parent.width - 16
                                        wrapMode: Text.WordWrap
                                        textFormat: Text.StyledText
                                        text: (stepLine.index + 1) + ".  " + (stepLine.modelData.out.length > 0 ? "<font color=\"#ff6b5e\">Give back</font> " + page.names(stepLine.modelData.out) + ", then " : "")
                                            + "<font color=\"#46d97a\">take</font> " + page.names(stepLine.modelData.into) + "  <font color=\"" + Theme.accent() + "\">" + page.pct(stepLine.modelData.worth) + "</font>"
                                        color: Theme.textSoft()
                                        font.family: Theme.body
                                        font.pixelSize: 12
                                    }
                                    MouseArea { id: stepArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.treeStep = stepLine.index; Accessible.role: Accessible.Button; Accessible.name: "Show step " + (stepLine.index + 1) }
                                }
                            }
                            Item { width: 1; height: 4 }
                            Header { text: "ALL STEPS TOGETHER" }
                            Numbers { width: Math.min(parent.width, 420); list: row.tree ? page.beforeAfter(row.tree.delta) : [] }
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
                            Loader {
                                width: parent.width
                                active: row.kind === "skill" && !!row.idea
                                sourceComponent: Row {
                                    id: gemPanes
                                    readonly property bool swap: page.swaps(row.idea)
                                    readonly property real gain: swap ? row.idea.swap.gain : row.idea.gain
                                    readonly property real each: (width - 2 * 30) / 3
                                    readonly property real tall: Math.max(g1.needs, g2.needs, g3.needs)
                                    spacing: 5
                                    StepPane {
                                        id: g1
                                        width: gemPanes.each; height: gemPanes.tall
                                        number: 1; title: "NOW"
                                        GemRow { width: parent.width; list: page.gemsOf(row.group, "now"); pictures: page.pictures; icons: page.icons }
                                        Say { text: row.group.label + " deals " + page.compact(row.group.dps) + " damage per second" + (row.group.main ? " (your main skill)." : " (a side skill).") }
                                    }
                                    Arrow { width: 20; y: gemPanes.tall / 2 - 14 }
                                    StepPane {
                                        id: g2
                                        width: gemPanes.each; height: gemPanes.tall
                                        number: 2; title: "DO THIS"; tint: Theme.accent()
                                        GemRow { width: parent.width; list: page.gemsOf(row.group, "do"); pictures: page.pictures; icons: page.icons }
                                        Say {
                                            visible: gemPanes.swap
                                            textFormat: Text.StyledText
                                            text: gemPanes.swap ? "<font color=\"#ff6b5e\"><b>× Take out</b></font> " + row.idea.swap.out + (row.idea.swap.brings < 1 ? " (adds no damage here; keep it if you use it for something else)" : " (adds only " + page.compact(row.idea.swap.brings) + " damage per second)") : ""
                                        }
                                        Say { textFormat: Text.StyledText; text: "<font color=\"#46d97a\"><b>+ Put in</b></font> " + row.idea.name + (gemPanes.swap ? " in its place" : " into a free socket") }
                                    }
                                    Arrow { width: 20; y: gemPanes.tall / 2 - 14 }
                                    StepPane {
                                        id: g3
                                        width: gemPanes.each; height: gemPanes.tall
                                        number: 3; title: "RESULT"; tint: "#46d97a"
                                        GemRow { width: parent.width; list: page.gemsOf(row.group, "then"); pictures: page.pictures; icons: page.icons }
                                        Numbers { width: parent.width; list: [{ label: row.group.label + ", damage per second", now: page.compact(row.group.dps), then: page.compact(row.group.dps + gemPanes.gain), up: true }] }
                                    }
                                }
                            }
                            Note {
                                visible: !!row.idea && !!row.idea.swap && row.idea.room
                                text: !row.idea || !row.idea.swap || !row.idea.room ? "" : page.swaps(row.idea) ? "Or keep all and put it into a free socket: " + page.pct(row.idea.pct) + "."
                                    : "No socket free? In place of " + row.idea.swap.out + " it brings " + page.pct(row.idea.swap.pct) + "."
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
                            Loader {
                                width: parent.width
                                active: row.kind === "item"
                                sourceComponent: Row {
                                    id: gearPanes
                                    readonly property var item: row.slot.item || null
                                    readonly property real each: (width - 2 * 30) / 3
                                    readonly property real tall: Math.max(i1.needs, i2.needs, i3.needs)
                                    spacing: 5
                                    StepPane {
                                        id: i1
                                        width: gearPanes.each; height: gearPanes.tall
                                        number: 1; title: "NOW YOU WEAR"
                                        ItemPicture { anchors.horizontalCenter: parent.horizontalCenter; store: page.pictures; url: page.pictureOf(gearPanes.item); box: 72 }
                                        Say { text: row.slot.worn; color: gearPanes.item ? page.rarityTint[gearPanes.item.rarity] || Theme.text() : Theme.text(); horizontalAlignment: Text.AlignHCenter; font.weight: Font.DemiBold }
                                        Repeater {
                                            model: gearPanes.item ? gearPanes.item.lines : []
                                            delegate: Say { required property var modelData; text: modelData.text; color: "#9a9aff" }
                                        }
                                    }
                                    Arrow { width: 20; y: gearPanes.tall / 2 - 14 }
                                    StepPane {
                                        id: i2
                                        width: gearPanes.each; height: gearPanes.tall
                                        number: 2; title: "BUY OR CRAFT"; tint: Theme.accent()
                                        ItemPicture { anchors.horizontalCenter: parent.horizontalCenter; store: page.pictures; url: gearPanes.item ? page.icons[gearPanes.item.base] || "" : ""; box: 72 }
                                        Say { text: "A rare " + row.slot.label.replace(/ \d$/, "").toLowerCase() + " with as many of these as you can get. Behind each: what it brings on its own." }
                                        Repeater {
                                            model: row.slot.mods.slice(0, 7)
                                            delegate: Item {
                                                id: want
                                                required property var modelData
                                                readonly property bool best: page.isBest(row.slot, modelData.text)
                                                width: i2.width - 20
                                                height: wantText.implicitHeight + 2
                                                Text {
                                                    id: wantText
                                                    width: parent.width - 58
                                                    wrapMode: Text.WordWrap
                                                    text: (want.best ? "★ " : "") + want.modelData.text + (want.modelData.kind === "implicit" ? " (comes with the base)" : "")
                                                    color: want.best ? "#f2c46b" : "#9a9aff"
                                                    font.family: Theme.body
                                                    font.pixelSize: 12
                                                }
                                                Text { anchors.right: parent.right; text: page.pct(want.modelData.worth); color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12 }
                                            }
                                        }
                                    }
                                    Arrow { width: 20; y: gearPanes.tall / 2 - 14 }
                                    StepPane {
                                        id: i3
                                        width: gearPanes.each; height: gearPanes.tall
                                        number: 3; title: "RESULT"; tint: "#46d97a"
                                        ItemPicture { anchors.horizontalCenter: parent.horizontalCenter; store: page.pictures; url: gearPanes.item ? page.icons[gearPanes.item.base] || "" : ""; box: 72 }
                                        Say { visible: !!row.slot.ideal; text: "With the lines marked ★ at middle rolls instead of yours:" }
                                        Numbers { width: parent.width; visible: !!row.slot.ideal; list: row.slot.ideal ? page.beforeAfter(row.slot.ideal.delta) : [] }
                                        Say { visible: !row.slot.ideal; text: "Press \"Find offers\": each offer is tried in your build and its numbers are shown." }
                                    }
                                }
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
