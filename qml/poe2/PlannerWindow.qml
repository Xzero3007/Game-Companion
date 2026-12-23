import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// The PoE 2 build planner (MN, 2026-12-12; poe2-planner/plan.md in the
// project folder). It stands alone: Path of Building is not needed, and no
// other program's folder is read. CHARACTER: the open build's gear (with
// what the build loses without each piece), its skills with their supports
// (a click makes one the main skill) and an item copied in the game against
// the worn one, with "Wear" to put it on. TREE: the passive tree and the
// heatmap of what each point would bring (Path of Building's own node
// power), with the best next points. BUILDS: the planner's own builds, kept
// in Game Companion's folder; a pasted Path of Building code adds one.
// STRONGER (PlannerStronger.qml): what to do next to get stronger.
// ADVISER (PlannerAdviser.qml): a mechanic's map and a skill tried in the build.
// CONFIG (PlannerConfig.qml): Path of Building's settings for the fight.
// Every number comes from Path of Building Community's engine.
Panel {
    id: win
    closesLocked: true
    // Esc closes it once a click into it gave it the keys (unlocked only:
    // locked, the game keeps the keyboard).
    focus: true
    Keys.onEscapePressed: closeClicked()
    panelId: "poe2-planner"
    title: "Planner"
    tag: "PoE 2"
    width: 1180
    minWidth: 820
    maxWidth: 1600
    stretchy: true
    minGrow: -200
    maxGrow: 500
    pinnable: false

    /// Builds found and followed (FollowStore), or null.
    property var follow: null
    property var store: null
    readonly property var build: store ? store.build : null
    property bool copied: false
    /// The build whose "Delete" was pressed once (asked again before it goes).
    property string deleting: ""
    /// The class choice of the tree's side column is open.
    property bool classOpen: false
    /// Gear and skills show their edit buttons.
    property bool editing: !!store && (store.demoPick || store.demoEdit)
    /// "New character" is open on the builds tab.
    property bool creating: !!store && store.demoNew
    onCreatingChanged: if (creating && store && !store.classes && store.engineState === "ready") store.askClasses()
    Connections {
        target: win.store
        function onEngineStateChanged() { if (win.creating && win.store.engineState === "ready" && !win.store.classes) win.store.askClasses() }
    }
    readonly property string tab: store ? store.tab : "character"

    // The game's own colours for an item's rarity and its lines.
    readonly property var rarityTint: ({ normal: "#c8c8c8", magic: "#8888ff", rare: "#ffff77", unique: "#af6025" })
    readonly property color modTint: "#8888ff"
    readonly property color enchantTint: "#b4b4ff"

    /// The gear in two columns of about the same height.
    readonly property var gearColumns: {
        const slots = store && store.gear ? store.gear.slots : []
        const cols = [[], []]
        const high = [0, 0]
        for (let i = 0; i < slots.length; i++) {
            const c = high[0] <= high[1] ? 0 : 1
            cols[c].push(slots[i])
            high[c] += slots[i].item ? slots[i].item.lines.length + 4 : 2
        }
        return cols
    }
    /// The slots a copied item is compared in.
    readonly property var copySlots: {
        const out = {}
        const c = store ? store.copy : null
        if (c) for (let i = 0; i < c.slots.length; i++) out[c.slots[i].slot] = true
        return out
    }
    function when(secs) {
        if (!secs) return ""
        return Qt.formatDateTime(new Date(secs * 1000), "d MMM yyyy, hh:mm")
    }
    function compact(v) {
        if (Math.abs(v) >= 1000000) return (Math.round(v / 10000) / 100) + "M"
        if (Math.abs(v) >= 10000) return (Math.round(v / 100) / 10) + "k"
        return String(Math.round(v))
    }

    readonly property var heatStats: [["FullDPS", "DPS"], ["Life", "Life"], ["EnergyShield", "ES"], ["TotalEHP", "EHP"]]
    readonly property var offence: ["FullDPS", "CombinedDPS", "TotalDPS", "AverageDamage", "Speed", "CritChance", "CritMultiplier", "HitChance"]
    readonly property var defence: ["Life", "LifeUnreserved", "LifeRegenRecovery", "EnergyShield", "Mana", "Spirit", "SpiritUnreserved", "Armour", "Evasion", "EffectiveBlockChance", "TotalEHP", "EffectiveMovementSpeedMod"]
    readonly property var resists: ["FireResist", "ColdResist", "LightningResist", "ChaosResist"]
    readonly property var attributes: ["Str", "Dex", "Int"]
    readonly property var percent: ({ CritChance: true, HitChance: true, EffectiveBlockChance: true, FireResist: true, ColdResist: true, LightningResist: true, ChaosResist: true })

    function format(key, v) {
        if (key === "EffectiveMovementSpeedMod") return Math.round(v * 100) + "%"
        if (key === "CritMultiplier") return (Math.round(v * 100) / 100) + "×"
        if (key === "Speed") return (Math.round(v * 100) / 100) + "/s"
        if (percent[key]) return (Math.round(v * 10) / 10) + "%"
        if (Math.abs(v) >= 100000) return (Math.round(v / 100) / 10) + "k"
        if (Math.abs(v) >= 100) return String(Math.round(v))
        return String(Math.round(v * 10) / 10)
    }
    function statsOf(keys) {
        if (!build) return []
        const out = []
        for (let k = 0; k < keys.length; k++) for (let i = 0; i < build.stats.length; i++) {
            const s = build.stats[i]
            if (s.key === keys[k] && !(s.value === 0 && keys[k] !== "Life" && win.resists.indexOf(keys[k]) < 0)) out.push(s)
        }
        return out
    }
    /// The best next points: the most gain per point spent on the way.
    readonly property var bestNext: {
        const p = store ? store.power : null
        if (!p) return []
        const on = {}
        const alloc = build ? build.alloc : []
        for (let i = 0; i < alloc.length; i++) on[alloc[i]] = true
        const list = p.nodes.filter(function (n) { return n.path > 0 && n.dist > 0 && !on[n.id] })
        list.sort(function (a, b) { return b.path / b.dist - a.path / a.dist })
        return list.slice(0, 14)
    }
    readonly property var deltaNames: [["dps", "DPS"], ["Life", "Life"], ["EnergyShield", "ES"], ["Mana", "Mana"], ["Spirit", "Spirit"], ["Armour", "Armour"], ["Evasion", "Evasion"], ["FireResist", "Fire res"], ["ColdResist", "Cold res"], ["LightningResist", "Lightning res"], ["ChaosResist", "Chaos res"], ["TotalEHP", "EHP"], ["Str", "Str"], ["Dex", "Dex"], ["Int", "Int"]]
    function deltaLines(d) {
        if (!d) return []
        const out = []
        for (let i = 0; i < deltaNames.length; i++) {
            const v = d[deltaNames[i][0]]
            if (v === undefined || Math.abs(v) < 0.05) continue
            out.push({ text: (v > 0 ? "+" : "") + win.format(deltaNames[i][0] === "dps" ? "FullDPS" : deltaNames[i][0], v) + " " + deltaNames[i][1], up: v > 0 })
        }
        return out
    }

    /// A point's name and lines: an attribute point shows what it gives.
    function nodeName(n) {
        const a = n && build && build.attrs ? build.attrs[n.id] : ""
        const c = chosenOf(n)
        return a ? a : c ? n.name + " · " + c.name : n ? n.name : ""
    }
    function nodeLines(n) {
        const a = n && build && build.attrs ? build.attrs[n.id] : ""
        const c = chosenOf(n)
        return a ? ["+5 to " + a] : c ? c.sd : n ? n.sd : []
    }
    /// What was chosen for a taken passive that has several choices.
    function chosenOf(n) {
        const list = n && build && build.variants ? build.variants : []
        for (let i = 0; i < list.length; i++) if (list[i].id === n.id) return list[i].options[list[i].chosen - 1] || null
        return null
    }
    readonly property var setNames: ["I", "II", "III"]
    /// The colour a weapon set's points are ringed in.
    readonly property var setTints: ["#c4a8f0", "#4fa8ff", "#ffffff"]
    /// The class picked in a ClassPick, from the store's list.
    function classOf(name) {
        const list = store && store.classes ? store.classes : []
        for (let i = 0; i < list.length; i++) if (list[i].name === name) return list[i]
        return null
    }

    // A small square button in a row (a level step, a gem taken out).
    component MiniButton: TextButton {
        width: 20
        height: 20
        pad: 0
        pixelSize: 13
    }
    // A one-line text field with a hint while empty.
    component Field: Rectangle {
        id: field
        property alias text: fieldIn.text
        property alias input: fieldIn
        property string hint
        signal accepted
        height: 30
        color: "transparent"
        border.color: fieldIn.activeFocus ? Theme.accent() : "#3a3842"
        // A field that is out of sight keeps no focus (and takes no keys).
        onVisibleChanged: if (!visible) fieldIn.focus = false
        TextInput {
            id: fieldIn
            anchors.fill: parent
            anchors.leftMargin: 9
            anchors.rightMargin: 9
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.text()
            selectionColor: Theme.accent()
            selectedTextColor: "#0c0c0f"
            font.family: Theme.body
            font.pixelSize: 12
            maximumLength: 80
            clip: true
            onAccepted: field.accepted()
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: fieldIn.text.length === 0
                text: field.hint
                color: Theme.dim()
                font: fieldIn.font
            }
            Accessible.name: field.hint
        }
    }
    // A class and one of its ascendancies, picked from chips.
    component ClassPick: Column {
        id: pick
        property string cls: ""
        property string ascendancy: ""
        readonly property var picked: win.classOf(cls)
        spacing: 6
        Flow {
            width: parent.width
            spacing: 6
            Repeater {
                model: win.store && win.store.classes ? win.store.classes : []
                delegate: Chip {
                    required property var modelData
                    text: modelData.name
                    on: pick.cls === modelData.name
                    onClicked: { pick.cls = modelData.name; pick.ascendancy = "" }
                }
            }
        }
        Flow {
            width: parent.width
            spacing: 6
            visible: !!pick.picked
            Chip { text: "No ascendancy"; on: pick.ascendancy === ""; onClicked: pick.ascendancy = "" }
            Repeater {
                model: pick.picked ? pick.picked.ascendancies : []
                delegate: Chip {
                    required property string modelData
                    text: modelData
                    on: pick.ascendancy === modelData
                    onClicked: pick.ascendancy = modelData
                }
            }
        }
    }

    component Header: Text {
        color: Theme.text()
        font.family: Theme.display
        font.pixelSize: 11
        font.weight: Font.Bold
        font.letterSpacing: 2
        style: Theme.textStyle(); styleColor: Theme.shadow
    }
    component StatLine: Item {
        property string label
        property string value
        property color tint: Theme.text()
        width: parent ? parent.width : 0
        height: 19
        Text { text: parent.label; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12 }
        Text { anchors.right: parent.right; text: parent.value; color: parent.tint; font.family: Theme.body; font.pixelSize: 12; font.weight: Font.Medium }
    }

    // Shows that a list goes on, and where it is (drawn only when it moves).
    component ScrollMark: Rectangle {
        property Flickable flick
        /// Right of the list (in the gap beside it) instead of on its edge.
        property bool beside: false
        readonly property real over: flick ? flick.contentHeight - flick.height : 0
        visible: over > 1
        x: flick ? flick.x + flick.width + (beside ? 4 : -2) : 0
        y: flick && over > 0 ? flick.y + (flick.height - height) * Math.max(0, Math.min(1, flick.contentY / over)) : 0
        width: 2
        height: flick && flick.contentHeight > 0 ? Math.max(24, flick.height * flick.height / flick.contentHeight) : 0
        color: Qt.rgba(1, 1, 1, 0.2)
    }
    component Tab: Item {
        id: tabItem
        property string name
        property string label
        readonly property bool current: win.tab === name
        width: tabLabel.implicitWidth
        height: 30
        Text {
            id: tabLabel
            anchors.verticalCenter: parent.verticalCenter
            text: tabItem.label
            color: tabItem.current ? Theme.accent() : (tabMouse.containsMouse ? Theme.text() : Theme.muted())
            font.family: Theme.display
            font.pixelSize: 13
            font.weight: Font.Bold
            font.letterSpacing: 1.5
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
        Rectangle { visible: tabItem.current; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.accent() }
        MouseArea {
            id: tabMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (win.store) win.store.tab = tabItem.name
        }
        Accessible.role: Accessible.PageTab
        Accessible.name: label
    }
    // A change of the build's numbers: gains in gold, losses in red.
    component ChangeFlow: Flow {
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
                color: modelData.up ? Theme.accentLight() : Theme.red
                font.family: Theme.body
                font.pixelSize: 11
                font.weight: Font.Medium
            }
        }
        Text {
            visible: flow.list.length === 0 && flow.lead.length > 0
            text: "no change"
            color: Theme.dim()
            font.family: Theme.body
            font.pixelSize: 11
        }
    }
    // An item's name and lines as Path of Building reads them.
    component ItemLines: Column {
        id: itemLines
        property var item: null
        spacing: 1
        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            text: itemLines.item ? itemLines.item.name : ""
            color: itemLines.item ? win.rarityTint[itemLines.item.rarity] : Theme.text()
            font.family: Theme.body
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
        Text {
            width: parent.width
            elide: Text.ElideRight
            visible: !!itemLines.item && itemLines.item.base.length > 0 && itemLines.item.base !== itemLines.item.name
            text: itemLines.item ? itemLines.item.base : ""
            color: Theme.muted()
            font.family: Theme.body
            font.pixelSize: 11
            bottomPadding: 3
        }
        Repeater {
            model: itemLines.item ? itemLines.item.lines : []
            delegate: Text {
                required property var modelData
                width: itemLines.width
                wrapMode: Text.WordWrap
                text: modelData.text + (modelData.uncounted ? "  (not counted)" : "")
                color: modelData.uncounted ? Theme.dim() : (modelData.kind === "enchant" || modelData.kind === "rune" ? win.enchantTint : win.modTint)
                font.family: Theme.body
                font.pixelSize: 12
                font.italic: modelData.kind === "implicit"
            }
        }
    }
    // A slot of the gear: the piece in it, and what the build loses without it.
    component ItemCard: Rectangle {
        id: card
        property var entry: null
        readonly property var item: entry ? entry.item : null
        height: cardColumn.implicitHeight + 16
        color: Qt.rgba(1, 1, 1, 0.03)
        border.color: entry && win.copySlots[entry.slot] ? Theme.accent() : Theme.divider
        Column {
            id: cardColumn
            x: 10
            y: 8
            width: parent.width - 20
            spacing: 2
            Item {
                width: parent.width
                height: 14
                Text {
                    text: card.entry ? card.entry.label.toUpperCase() : ""
                    color: Theme.dim()
                    font.family: Theme.display
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 1.5
                }
                Text {
                    anchors.right: parent.right
                    text: {
                        if (!card.item) return ""
                        const parts = []
                        for (let i = 0; i < card.item.stats.length; i++) parts.push(card.item.stats[i][0] + " " + Math.round(card.item.stats[i][1]))
                        return parts.join(" · ")
                    }
                    color: Theme.muted()
                    font.family: Theme.body
                    font.pixelSize: 10
                }
            }
            Text {
                visible: !card.item
                text: "Empty"
                color: Theme.dim()
                font.family: Theme.body
                font.pixelSize: 12
            }
            ItemLines { width: parent.width; visible: !!card.item; item: card.item }
            Item { width: 1; height: 2; visible: !!card.item }
            Row {
                visible: win.editing && !!card.entry
                spacing: 6
                TextButton {
                    visible: !!card.item
                    text: "Take off"
                    danger: true
                    height: 22; pixelSize: 10; pad: 8
                    onClicked: win.store.takeOff(card.entry.slot)
                    Accessible.name: "Take off " + (card.item ? card.item.name : "")
                }
                TextButton {
                    text: card.item ? "Change its text" : "Put an item here"
                    height: 22; pixelSize: 10; pad: 8
                    onClicked: win.store.editItem(card.entry.slot, card.entry.label)
                    Accessible.name: text + ": " + (card.entry ? card.entry.label : "")
                }
            }
            ChangeFlow {
                width: parent.width
                visible: !!card.entry && !!card.entry.without
                lead: "Without it:"
                list: card.entry && card.entry.without && win.store ? win.store.changes(card.entry.without, 0) : []
            }
            Text {
                visible: !!card.entry && !!card.item && card.entry.other === true
                width: parent.width
                wrapMode: Text.WordWrap
                text: "Other weapon set: not in the main skill's numbers."
                color: Theme.dim()
                font.family: Theme.body
                font.pixelSize: 11
            }
            Text {
                visible: !!card.entry && !!card.item && card.entry.active === false
                width: parent.width
                wrapMode: Text.WordWrap
                text: "Not switched on: not in the numbers."
                color: Theme.dim()
                font.family: Theme.body
                font.pixelSize: 11
            }
        }
    }

    Column {
        width: parent.width
        spacing: 0

        // The build, the tabs.
        Item {
            width: parent.width
            height: 54
            Column {
                anchors.left: parent.left
                anchors.right: tools.left
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: win.build ? (win.build.ascendancy || win.build.class) + " · level " + win.build.level + (win.build.skill ? " · " + win.build.skill : "")
                        : win.store && win.store.engineState === "starting" ? "Starting the planner's engine…"
                        : win.store && win.store.busy ? "Loading the build…" : "No build"
                    color: Theme.text()
                    font.family: Theme.body
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: win.store && win.store.error ? win.store.error
                        : win.build ? (win.store.source ? win.store.source + " · " : "") + win.build.points + " of " + win.build.allowed + " passive points · tree " + win.build.treeVersion.replace("_", ".")
                        : "Pick one of your builds, add one from a code, or start a new character."
                    color: win.store && win.store.error ? Theme.red : Theme.muted()
                    font.family: Theme.body
                    font.pixelSize: 12
                }
            }
            Row {
                id: tools
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 22
                // What was changed here (points, skills, items) one step
                // back, and forward again.
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !!win.build
                    spacing: 6
                    TextButton {
                        text: "Undo"
                        height: 22; pixelSize: 10; pad: 8
                        opacity: win.build && win.build.undo ? 1 : 0.35
                        onClicked: if (win.build && win.build.undo) win.store.undo(false)
                    }
                    TextButton {
                        text: "Redo"
                        height: 22; pixelSize: 10; pad: 8
                        opacity: win.build && win.build.redo ? 1 : 0.35
                        onClicked: if (win.build && win.build.redo) win.store.undo(true)
                    }
                }
                Tab { name: "character"; label: "CHARACTER" }
                Tab { name: "tree"; label: "TREE" }
                Tab { name: "stronger"; label: "STRONGER" }
                Tab { name: "adviser"; label: "ADVISER" }
                Tab { name: "config"; label: "CONFIG" }
                Tab { name: "builds"; label: "BUILDS" }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.divider }

        Row {
            width: parent.width
            height: Math.max(320, 560 + win.grow)

            // The build's numbers.
            Item {
                width: 230
                height: parent.height
                Flickable {
                    id: statsList
                    width: parent.width - 12
                    height: parent.height
                    contentHeight: statsColumn.implicitHeight + 10
                    clip: true
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: statsColumn
                        width: statsList.width
                        spacing: 2
                        Repeater {
                            model: [["OFFENCE", win.offence], ["DEFENCE", win.defence], ["RESISTANCES", win.resists], ["ATTRIBUTES", win.attributes]]
                            delegate: Column {
                                id: block
                                required property var modelData
                                readonly property var lines: win.statsOf(modelData[1])
                                width: statsColumn.width
                                visible: lines.length > 0
                                Header { topPadding: 12; bottomPadding: 4; text: block.modelData[0] }
                                Repeater {
                                    model: block.lines
                                    delegate: StatLine {
                                        required property var modelData
                                        label: modelData.label
                                        value: win.format(modelData.key, modelData.value)
                                        tint: win.resists.indexOf(modelData.key) >= 0 ? (modelData.value >= 75 ? Theme.text() : Theme.red) : Theme.text()
                                    }
                                }
                            }
                        }
                    }
                }
                WheelScroll { anchors.fill: statsList; flick: statsList; step: 80 }
                ScrollMark { flick: statsList; beside: true }
                Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.divider }
            }

            // STRONGER: what to do next (a better tree, supports, gear).
            PlannerStronger {
                visible: win.tab === "stronger"
                width: parent.width - 230
                height: parent.height
                store: win.store
            }

            // ADVISER: a mechanic's map and a skill tried in the build.
            PlannerAdviser {
                visible: win.tab === "adviser"
                width: parent.width - 230
                height: parent.height
                store: win.store
            }

            // CONFIG: what Path of Building assumes about the fight.
            PlannerConfig {
                visible: win.tab === "config"
                width: parent.width - 230
                height: parent.height
                store: win.store
            }

            // CHARACTER: the gear, a copied item, the skills.
            Item {
                visible: win.tab === "character"
                width: parent.width - 230
                height: parent.height

                Flickable {
                    id: gearList
                    // The gem picker or an item's text takes its place while open.
                    visible: !win.store || (!win.store.picking && !win.store.itemEdit)
                    x: 12
                    width: parent.width - 290 - 24
                    height: parent.height
                    contentHeight: gearColumn.implicitHeight + 12
                    clip: true
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: gearColumn
                        width: gearList.width
                        spacing: 8

                        // The whole gear read in one go from the game.
                        Row {
                            spacing: 10
                            TextButton { text: "Read my gear"; height: 26; pad: 10; pixelSize: 11; onClicked: win.store.startReading() }
                            NoteText { anchors.verticalCenter: parent.verticalCenter; color: Theme.muted(); text: "Copy each worn item in the game once: this build then wears what you wear." }
                        }

                        // An item copied in the game, against the worn one.
                        Rectangle {
                            visible: !!win.store && !!win.store.copy
                            width: parent.width
                            height: copyColumn.implicitHeight + 18
                            color: Theme.tint(0.05)
                            border.color: Theme.accent()
                            Column {
                                id: copyColumn
                                x: 10
                                y: 9
                                width: parent.width - 20
                                spacing: 4
                                Item {
                                    width: parent.width
                                    height: 16
                                    Header { text: "COPIED ITEM" }
                                    Text {
                                        anchors.right: parent.right
                                        text: "Close"
                                        color: closeCopy.containsMouse ? Theme.text() : Theme.muted()
                                        font.family: Theme.body
                                        font.pixelSize: 11
                                        MouseArea {
                                            id: closeCopy
                                            anchors.fill: parent
                                            anchors.margins: -4
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: win.store.dropCopy()
                                        }
                                        Accessible.role: Accessible.Button
                                        Accessible.name: "Close the copied item"
                                    }
                                }
                                ItemLines { width: parent.width; item: win.store && win.store.copy ? win.store.copy.item : null }
                                Repeater {
                                    model: win.store && win.store.copy ? win.store.copy.slots : []
                                    delegate: Item {
                                        id: place
                                        required property var modelData
                                        width: copyColumn.width
                                        height: Math.max(placeFlow.implicitHeight, wearButton.height) + 3
                                        ChangeFlow {
                                            id: placeFlow
                                            anchors.left: parent.left
                                            anchors.right: wearButton.left
                                            anchors.rightMargin: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            lead: place.modelData.worn ? "Instead of " + place.modelData.worn + " (" + place.modelData.label + "):" : "In the empty " + place.modelData.label + ":"
                                            list: win.store.changes(place.modelData.delta, 0)
                                        }
                                        TextButton {
                                            id: wearButton
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "Wear"
                                            height: 24
                                            pixelSize: 11
                                            pad: 10
                                            onClicked: win.store.wear(place.modelData.slot)
                                            Accessible.name: "Wear it in " + place.modelData.label
                                        }
                                    }
                                }
                            }
                        }

                        Item {
                            width: parent.width
                            height: 26
                            Header { id: gearHeader; anchors.bottom: parent.bottom; text: "GEAR" }
                            // The weapon set that is held: its weapons show and count.
                            Row {
                                id: heldSets
                                anchors.left: gearHeader.right
                                anchors.leftMargin: 14
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: -4
                                visible: !!win.build && !!win.build.sets
                                spacing: 5
                                Repeater {
                                    model: win.build && win.build.sets ? win.build.sets.count : 0
                                    delegate: Chip {
                                        required property int index
                                        text: "Set " + win.setNames[index]
                                        on: !!win.build && !!win.build.sets && win.build.sets.active === index + 1
                                        onClicked: win.store.holdSet(index + 1)
                                        Accessible.name: "Hold weapon set " + win.setNames[index]
                                    }
                                }
                            }
                            Text {
                                anchors.left: heldSets.right
                                anchors.leftMargin: 12
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                horizontalAlignment: Text.AlignRight
                                elide: Text.ElideRight
                                visible: !!win.build
                                text: "Copy an item in the game (Ctrl+C) to compare it and put it on."
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 11
                            }
                        }
                        Row {
                            width: parent.width
                            spacing: 8
                            Repeater {
                                model: win.gearColumns
                                delegate: Column {
                                    id: gearSide
                                    required property var modelData
                                    width: (gearColumn.width - 8) / 2
                                    spacing: 8
                                    Repeater {
                                        model: gearSide.modelData
                                        delegate: ItemCard {
                                            required property var modelData
                                            width: gearSide.width
                                            entry: modelData
                                        }
                                    }
                                }
                            }
                        }
                        Text {
                            visible: !!win.build && !!win.store.gear && win.store.gear.slots.length === 0
                            text: "This build has no gear."
                            color: Theme.dim()
                            font.family: Theme.body
                            font.pixelSize: 12
                        }
                    }
                }
                WheelScroll { anchors.fill: gearList; flick: gearList; step: 90 }
                ScrollMark { flick: gearList; beside: true }

                // The gem picker, over the gear while it is open: skills by
                // name, or the supports that work with a skill, the best first.
                Rectangle {
                    id: picker
                    readonly property var picking: win.store ? win.store.picking : null
                    readonly property var found: win.store && win.store.gemList ? win.store.gemList : null
                    visible: !!picking
                    x: gearList.x
                    width: gearList.width
                    height: parent.height
                    color: "transparent"
                    onVisibleChanged: {
                        if (visible) { pickIn.text = ""; pickIn.input.forceActiveFocus() }
                        else pickIn.input.focus = false
                    }
                    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: (w) => w.accepted = true }
                    Item {
                        id: pickHead
                        width: parent.width
                        height: 34
                        Header {
                            anchors.left: parent.left
                            anchors.right: pickClose.left
                            anchors.rightMargin: 8
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 6
                            elide: Text.ElideRight
                            text: !picker.picking ? "" : picker.picking.support ? "ADD A SUPPORT TO " + picker.picking.label.toUpperCase() : "ADD A SKILL"
                        }
                        TextButton {
                            id: pickClose
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Close"
                            height: 22; pixelSize: 10; pad: 8
                            onClicked: win.store.closePick()
                        }
                    }
                    Field {
                        id: pickIn
                        anchors.top: pickHead.bottom
                        width: parent.width
                        hint: picker.picking && picker.picking.support ? "Search supports by name or tag…" : "Search skills by name or tag (lightning, minion, projectile)…"
                        input.onTextEdited: if (win.store) win.store.searchGems(pickIn.text)
                    }
                    Text {
                        id: pickNote
                        anchors.top: pickIn.bottom
                        anchors.topMargin: 6
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: !picker.found ? (win.store && win.store.gemBusy ? "Looking…" : "")
                            : picker.found.total === 0 ? "Nothing found. The engine's data may not have the newest gems yet."
                            : (picker.found.priced ? "Only supports that work with this skill, with what each adds to its damage, the best first. " : "")
                                + (picker.found.total > picker.found.gems.length ? picker.found.gems.length + " of " + picker.found.total + " shown: type to narrow it." : picker.found.total + " found.")
                        color: Theme.dim()
                        font.family: Theme.body
                        font.pixelSize: 11
                    }
                    Flickable {
                        id: pickList
                        anchors.top: pickNote.bottom
                        anchors.topMargin: 6
                        anchors.bottom: parent.bottom
                        width: parent.width
                        contentHeight: pickColumn.implicitHeight + 8
                        clip: true
                        interactive: false
                        boundsBehavior: Flickable.StopAtBounds
                        Column {
                            id: pickColumn
                            width: pickList.width - 10
                            spacing: 3
                            Repeater {
                                model: picker.found ? picker.found.gems : []
                                delegate: Rectangle {
                                    id: gemPick
                                    required property var modelData
                                    readonly property bool taken: modelData.used !== ""
                                    width: pickColumn.width
                                    height: 38
                                    color: pickMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.03)
                                    border.color: Theme.divider
                                    Rectangle {
                                        width: 2
                                        height: parent.height
                                        color: gemPick.modelData.attr === "str" ? "#e0563f" : gemPick.modelData.attr === "dex" ? "#6cc56f" : gemPick.modelData.attr === "int" ? "#5b9cf0" : "transparent"
                                    }
                                    Column {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 10
                                        anchors.right: pickGain.left
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 1
                                        Text {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            text: gemPick.modelData.name + (gemPick.modelData.lineage ? "  ·  lineage" : "") + (gemPick.taken ? "  ·  already in " + gemPick.modelData.used : "")
                                            color: gemPick.taken ? Theme.dim() : Theme.text()
                                            font.family: Theme.body
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }
                                        Text {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            text: (picker.found && picker.found.support ? "" : gemPick.modelData.type + (gemPick.modelData.tags ? "  ·  " : "")) + gemPick.modelData.tags
                                                + (win.build && gemPick.modelData.need > win.build.level ? "  ·  from level " + gemPick.modelData.need : "")
                                            color: Theme.muted()
                                            font.family: Theme.body
                                            font.pixelSize: 11
                                        }
                                    }
                                    Text {
                                        id: pickGain
                                        anchors.right: parent.right
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: !!picker.found && picker.found.priced
                                        text: !visible ? "" : gemPick.modelData.gain > 0.5 ? "+" + win.compact(gemPick.modelData.gain) + " DPS" : gemPick.modelData.gain < -0.5 ? "−" + win.compact(-gemPick.modelData.gain) + " DPS" : "no damage"
                                        color: gemPick.modelData.gain > 0.5 ? Theme.accentLight() : gemPick.modelData.gain < -0.5 ? Theme.red : Theme.dim()
                                        font.family: Theme.body
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                    }
                                    MouseArea {
                                        id: pickMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.store.addGem(gemPick.modelData.id)
                                    }
                                    Accessible.role: Accessible.Button
                                    Accessible.name: "Add " + modelData.name
                                }
                            }
                        }
                    }
                    WheelScroll { anchors.fill: pickList; flick: pickList; step: 82 }
                    ScrollMark { flick: pickList }
                }

                // An item's text, over the gear while it is open: changed or
                // pasted, then worn in that slot.
                Item {
                    id: itemEditor
                    readonly property var edit: win.store ? win.store.itemEdit : null
                    visible: !!edit
                    x: gearList.x
                    width: gearList.width
                    height: parent.height
                    onEditChanged: {
                        itemText.text = edit ? edit.text : ""
                        if (edit) itemText.forceActiveFocus(); else itemText.focus = false
                    }
                    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: (w) => w.accepted = true }
                    Item {
                        id: editHead
                        width: parent.width
                        height: 34
                        Header {
                            anchors.left: parent.left
                            anchors.right: editClose.left
                            anchors.rightMargin: 8
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 6
                            elide: Text.ElideRight
                            text: !itemEditor.edit ? "" : (itemEditor.edit.text ? "THE TEXT OF " : "AN ITEM FOR ") + itemEditor.edit.label.toUpperCase()
                        }
                        TextButton {
                            id: editClose
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Close"
                            height: 22; pixelSize: 10; pad: 8
                            onClicked: win.store.closeItemEdit()
                        }
                    }
                    Text {
                        id: editNote
                        anchors.top: editHead.bottom
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: "Change a line, add one or take one out, then wear it: the numbers follow, and Undo brings the piece back as it was. An item copied in the game (Ctrl+C on it) can be pasted here as it is."
                        color: Theme.dim()
                        font.family: Theme.body
                        font.pixelSize: 11
                    }
                    Rectangle {
                        id: editBox
                        anchors.top: editNote.bottom
                        anchors.topMargin: 8
                        anchors.bottom: editButtons.top
                        anchors.bottomMargin: 8
                        width: parent.width
                        color: Qt.rgba(1, 1, 1, 0.03)
                        border.color: itemText.activeFocus ? Theme.accent() : "#3a3842"
                        Flickable {
                            id: editFlick
                            anchors.fill: parent
                            anchors.margins: 8
                            contentHeight: itemText.implicitHeight
                            clip: true
                            interactive: false
                            boundsBehavior: Flickable.StopAtBounds
                            TextEdit {
                                id: itemText
                                width: editFlick.width
                                height: Math.max(implicitHeight, editFlick.height)
                                color: Theme.text()
                                selectionColor: Theme.accent()
                                selectedTextColor: "#0c0c0f"
                                font.family: Theme.body
                                font.pixelSize: 12
                                wrapMode: TextEdit.Wrap
                                textFormat: TextEdit.PlainText
                                selectByMouse: true
                                // The line being typed stays in sight.
                                onCursorRectangleChanged: {
                                    if (cursorRectangle.y < editFlick.contentY) editFlick.contentY = cursorRectangle.y
                                    else if (cursorRectangle.y + cursorRectangle.height > editFlick.contentY + editFlick.height)
                                        editFlick.contentY = cursorRectangle.y + cursorRectangle.height - editFlick.height
                                }
                                Accessible.name: "The item's text"
                            }
                        }
                        WheelScroll { anchors.fill: editFlick; flick: editFlick; step: 60 }
                    }
                    Row {
                        id: editButtons
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 10
                        spacing: 8
                        TextButton {
                            text: "Wear this"
                            height: 26; pixelSize: 11; pad: 10
                            opacity: itemText.text.trim().length > 0 ? 1 : 0.35
                            onClicked: if (itemText.text.trim().length > 0) win.store.wearText(itemText.text)
                        }
                        TextButton {
                            text: "Paste over it"
                            height: 26; pixelSize: 11; pad: 10
                            onClicked: { itemText.forceActiveFocus(); itemText.selectAll(); itemText.paste() }
                            Accessible.name: "Paste the copied item over this text"
                        }
                    }
                }

                // The skills.
                Item {
                    anchors.right: parent.right
                    width: 290
                    height: parent.height
                    Rectangle { width: 1; height: parent.height; color: Theme.divider }
                    Flickable {
                        id: skillList
                        x: 12
                        width: parent.width - 12
                        height: parent.height
                        contentHeight: skillColumn.implicitHeight + 12
                        clip: true
                        interactive: false
                        boundsBehavior: Flickable.StopAtBounds
                        Column {
                            id: skillColumn
                            width: skillList.width - 8
                            spacing: 6
                            Item {
                                width: parent.width
                                height: 26
                                Header { anchors.bottom: parent.bottom; text: "SKILLS" }
                                TextButton {
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    visible: !!win.build
                                    text: win.editing ? "Done" : "Edit"
                                    height: 22; pixelSize: 10; pad: 8
                                    onClicked: {
                                        win.editing = !win.editing
                                        if (!win.editing && win.store) win.store.closePick()
                                    }
                                }
                            }
                            Text {
                                width: parent.width
                                wrapMode: Text.WordWrap
                                visible: !!win.store && !!win.store.skills && win.store.skills.groups.length > 1
                                text: "Click a skill to make it the main skill: every number follows it."
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 11
                            }
                            Repeater {
                                model: win.store && win.store.skills ? win.store.skills.groups : []
                                delegate: Rectangle {
                                    id: group
                                    required property var modelData
                                    readonly property bool unknown: modelData.gems.some(function (g) { return !g.known })
                                    readonly property bool pickable: modelData.active && modelData.on && !modelData.main
                                    width: skillColumn.width
                                    height: groupColumn.implicitHeight + 14
                                    color: modelData.main ? Theme.tint(0.07) : (groupMouse.containsMouse && pickable ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.03))
                                    border.color: Theme.divider
                                    Rectangle { visible: group.modelData.main; width: 2; height: parent.height; color: Theme.accent() }
                                    MouseArea {
                                        id: groupMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: group.pickable ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: if (group.pickable) win.store.setMain(group.modelData.index)
                                    }
                                    Column {
                                        id: groupColumn
                                        x: 10
                                        y: 7
                                        width: parent.width - 20
                                        spacing: 2
                                        Item {
                                            width: parent.width
                                            height: 18
                                            Text {
                                                anchors.left: parent.left
                                                anchors.right: groupDps.left
                                                anchors.rightMargin: 8
                                                elide: Text.ElideRight
                                                text: group.modelData.label + (group.modelData.on ? "" : "  (off)")
                                                color: group.modelData.main ? Theme.accent() : (group.modelData.on ? Theme.text() : Theme.dim())
                                                font.family: Theme.body
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                            }
                                            Text {
                                                id: groupDps
                                                anchors.right: parent.right
                                                text: group.modelData.dps > 0 ? win.compact(group.modelData.dps) + " DPS" : (group.modelData.main ? "main skill" : "")
                                                color: group.modelData.main ? Theme.accentLight() : Theme.textSoft()
                                                font.family: Theme.body
                                                font.pixelSize: 12
                                                font.weight: Font.Medium
                                            }
                                        }
                                        Repeater {
                                            model: group.modelData.gems
                                            delegate: Item {
                                                id: gemRow
                                                required property var modelData
                                                required property int index
                                                readonly property bool tools: win.editing && !group.modelData.granted
                                                /// A skill gem's quality has its own line of buttons.
                                                readonly property bool graded: tools && !modelData.support && modelData.known
                                                width: groupColumn.width
                                                height: tools ? (graded ? 46 : 22) : gemName.implicitHeight
                                                Text {
                                                    id: gemName
                                                    anchors.left: parent.left
                                                    anchors.right: gemTools.left
                                                    anchors.rightMargin: gemRow.tools ? 6 : 0
                                                    height: gemRow.tools ? 22 : implicitHeight
                                                    verticalAlignment: Text.AlignVCenter
                                                    elide: Text.ElideRight
                                                    text: (gemRow.modelData.support ? "+ " : "") + gemRow.modelData.name + (gemRow.modelData.support || !gemRow.modelData.known ? "" : "  ·  level " + gemRow.modelData.level + (gemRow.modelData.quality > 0 ? ", " + gemRow.modelData.quality + "% quality" : "")) + (gemRow.modelData.on ? "" : "  (off)")
                                                    color: !gemRow.modelData.known ? Theme.red : !gemRow.modelData.on ? Theme.dim() : gemRow.modelData.support ? Theme.textSoft() : Theme.text()
                                                    font.family: Theme.body
                                                    font.pixelSize: 12
                                                }
                                                Row {
                                                    anchors.right: parent.right
                                                    y: 24
                                                    visible: gemRow.graded
                                                    spacing: 4
                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        rightPadding: 4
                                                        text: "quality " + gemRow.modelData.quality + "%"
                                                        color: Theme.muted()
                                                        font.family: Theme.body
                                                        font.pixelSize: 11
                                                    }
                                                    MiniButton {
                                                        text: "0"
                                                        pixelSize: 10
                                                        onClicked: win.store.setGemQuality(group.modelData.index, gemRow.index + 1, 0)
                                                        Accessible.name: gemRow.modelData.name + ", no quality"
                                                    }
                                                    MiniButton {
                                                        text: "−"
                                                        onClicked: win.store.setGemQuality(group.modelData.index, gemRow.index + 1, gemRow.modelData.quality - 1)
                                                        Accessible.name: gemRow.modelData.name + ", one quality less"
                                                    }
                                                    MiniButton {
                                                        text: "+"
                                                        onClicked: win.store.setGemQuality(group.modelData.index, gemRow.index + 1, gemRow.modelData.quality + 1)
                                                        Accessible.name: gemRow.modelData.name + ", one quality more"
                                                    }
                                                    MiniButton {
                                                        width: 26
                                                        text: "20"
                                                        pixelSize: 10
                                                        onClicked: win.store.setGemQuality(group.modelData.index, gemRow.index + 1, 20)
                                                        Accessible.name: gemRow.modelData.name + ", 20% quality"
                                                    }
                                                }
                                                Row {
                                                    id: gemTools
                                                    anchors.right: parent.right
                                                    y: gemRow.tools ? 1 : 0
                                                    visible: gemRow.tools
                                                    width: visible ? implicitWidth : 0
                                                    spacing: 4
                                                    MiniButton {
                                                        visible: !gemRow.modelData.support && gemRow.modelData.known
                                                        text: "−"
                                                        onClicked: win.store.setGemLevel(group.modelData.index, gemRow.index + 1, gemRow.modelData.level - 1)
                                                        Accessible.name: gemRow.modelData.name + ", one level less"
                                                    }
                                                    MiniButton {
                                                        visible: !gemRow.modelData.support && gemRow.modelData.known
                                                        text: "+"
                                                        onClicked: win.store.setGemLevel(group.modelData.index, gemRow.index + 1, gemRow.modelData.level + 1)
                                                        Accessible.name: gemRow.modelData.name + ", one level more"
                                                    }
                                                    MiniButton {
                                                        text: "×"
                                                        danger: true
                                                        onClicked: win.store.dropGem(group.modelData.index, gemRow.index + 1)
                                                        Accessible.name: "Take out " + gemRow.modelData.name
                                                    }
                                                }
                                            }
                                        }
                                        Row {
                                            visible: win.editing && !group.modelData.granted
                                            topPadding: 4
                                            spacing: 6
                                            TextButton {
                                                readonly property bool open: !!win.store && !!win.store.picking && win.store.picking.support && win.store.picking.group === group.modelData.index
                                                text: open ? "Close" : "Add a support"
                                                height: 22; pixelSize: 10; pad: 8
                                                onClicked: if (open) win.store.closePick(); else win.store.pick(true, group.modelData.index, group.modelData.label)
                                            }
                                            TextButton {
                                                text: "Remove skill"
                                                danger: true
                                                height: 22; pixelSize: 10; pad: 8
                                                onClicked: win.store.dropGroup(group.modelData.index)
                                            }
                                        }
                                        // The weapon set it is used in.
                                        Row {
                                            visible: win.editing && !group.modelData.granted && !group.modelData.setFixed && group.modelData.active && !!win.build && !!win.build.sets
                                            topPadding: 4
                                            spacing: 5
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.verticalCenterOffset: 2
                                                rightPadding: 3
                                                text: "Weapon set"
                                                color: Theme.muted()
                                                font.family: Theme.body
                                                font.pixelSize: 11
                                            }
                                            Chip {
                                                text: "Both"
                                                on: group.modelData.set === 0
                                                onClicked: win.store.setGroupSet(group.modelData.index, 0)
                                                Accessible.name: group.modelData.label + " in every weapon set"
                                            }
                                            Repeater {
                                                model: win.build && win.build.sets ? win.build.sets.count : 0
                                                delegate: Chip {
                                                    required property int index
                                                    text: win.setNames[index]
                                                    on: group.modelData.set === index + 1
                                                    onClicked: win.store.setGroupSet(group.modelData.index, index + 1)
                                                    Accessible.name: group.modelData.label + " in weapon set " + win.setNames[index] + " only"
                                                }
                                            }
                                        }
                                        Text {
                                            visible: !win.editing && group.modelData.set > 0
                                            width: parent.width
                                            text: "Weapon set " + (win.setNames[group.modelData.set - 1] || "") + " only"
                                            color: Theme.dim()
                                            font.family: Theme.body
                                            font.pixelSize: 11
                                        }
                                        Text {
                                            visible: win.editing && group.modelData.granted
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            text: "Comes from an item or the tree: it changes with them."
                                            color: Theme.dim()
                                            font.family: Theme.body
                                            font.pixelSize: 11
                                        }
                                        Text {
                                            visible: group.unknown
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            topPadding: 2
                                            text: "The planner's game data does not know the red gem (too new, or gone from the game): it counts nothing here."
                                            color: Theme.dim()
                                            font.family: Theme.body
                                            font.pixelSize: 11
                                        }
                                    }
                                    Accessible.role: Accessible.Button
                                    Accessible.name: modelData.label + (modelData.main ? ", main skill" : "")
                                }
                            }
                            TextButton {
                                readonly property bool open: !!win.store && !!win.store.picking && !win.store.picking.support
                                visible: win.editing
                                text: open ? "Close" : "Add a skill"
                                height: 26; pixelSize: 11; pad: 10
                                onClicked: if (open) win.store.closePick(); else win.store.pick(false, 0, "")
                            }
                            Text {
                                width: parent.width
                                wrapMode: Text.WordWrap
                                visible: !!win.store && !!win.store.skills && win.store.skills.groups.length === 0 && !win.editing
                                text: "No skills yet. Press Edit to add one."
                                color: Theme.textSoft()
                                font.family: Theme.body
                                font.pixelSize: 12
                            }
                            Text {
                                width: parent.width
                                topPadding: 6
                                wrapMode: Text.WordWrap
                                text: "Every number is computed by Path of Building Community's engine (MIT), on this computer."
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 11
                            }
                        }
                    }
                    WheelScroll { anchors.fill: skillList; flick: skillList; step: 90 }
                ScrollMark { flick: skillList }
                }
            }

            // TREE: the passive tree, the heatmap, the best next points.
            Row {
                visible: win.tab === "tree"
                width: parent.width - 230
                height: parent.height

                // The passive tree.
                PassiveTree {
                    id: treeView
                    width: parent.width - 270
                    height: parent.height
                    tree: win.store ? win.store.tree : null
                    alloc: win.build ? win.build.alloc : []
                    power: win.store ? win.store.power : null
                    ascendancy: win.build ? win.build.ascendancy : ""
                    attrs: win.build && win.build.attrs ? win.build.attrs : ({})
                    sets: win.build && win.build.sets ? win.build.sets.nodes : ({})
                    setTints: win.setTints
                    next: win.follow && win.follow.ahead && win.follow.ahead.next ? win.follow.ahead.next.map(function (n) { return n.id }) : []
                    fitKey: win.store && win.build ? win.store.source + "|" + win.build.class : ""
                    preview: win.store && win.store.nodeInfo && win.store.nodeInfo.id === treeView.hoverId
                        ? { ids: win.store.nodeInfo.path || [], remove: win.store.nodeInfo.alloc } : null
                    onHovered: (id) => { if (win.store) win.store.hover(id) }
                    onPicked: (id) => { if (win.store) win.store.take(id) }
                    onSwitched: (id) => { if (win.store) win.store.switchAttribute(id) }
                    Text {
                        anchors.centerIn: parent
                        visible: !treeView.tree
                        text: win.build ? "Drawing the tree…" : ""
                        color: Theme.dim()
                        font.family: Theme.body
                        font.pixelSize: 12
                    }
                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.margins: 8
                        visible: !!treeView.tree
                        text: "Click a point to take it or give it back · right-click turns an attribute point · drag to move · wheel to zoom"
                        color: Theme.dim()
                        font.family: Theme.body
                        font.pixelSize: 10
                    }
                }

                // The heatmap, the best next points, the hovered node.
                Item {
                    width: 270
                    height: parent.height
                    Rectangle { width: 1; height: parent.height; color: Theme.divider }
                    Flickable {
                        id: side
                        x: 12
                        width: parent.width - 12
                        height: parent.height
                        contentHeight: sideColumn.implicitHeight + 10
                        clip: true
                        interactive: false
                        boundsBehavior: Flickable.StopAtBounds
                        Column {
                            id: sideColumn
                            width: side.width - 8
                            spacing: 6
                            // The tree's points, level, attribute choice, class.
                            Item {
                                width: parent.width
                                height: 26
                                Header { anchors.bottom: parent.bottom; text: "YOUR TREE" }
                            }
                            Text {
                                width: parent.width
                                wrapMode: Text.WordWrap
                                textFormat: Text.StyledText
                                text: !win.build ? "" : "<font color='" + (win.build.points > win.build.allowed ? Theme.red : Theme.text()) + "'>" + win.build.points + "</font> of " + win.build.allowed + " points"
                                    + " · ascendancy <font color='" + (win.build.ascPoints > 8 ? Theme.red : Theme.text()) + "'>" + win.build.ascPoints + "</font> of 8"
                                color: Theme.textSoft()
                                font.family: Theme.body
                                font.pixelSize: 12
                            }
                            // What a click takes: a point for the whole
                            // character, or one of a weapon set's.
                            Row {
                                visible: !!win.build && !!win.build.sets
                                spacing: 6
                                Text { anchors.verticalCenter: parent.verticalCenter; width: 92; text: "Points go to"; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12 }
                                Chip {
                                    text: "Both"
                                    on: !!win.store && win.store.treeSet === 0
                                    onClicked: if (win.store) win.store.treeSet = 0
                                    Accessible.name: "Points for the whole character"
                                }
                                Repeater {
                                    model: win.build && win.build.sets ? win.build.sets.count : 0
                                    delegate: Chip {
                                        required property int index
                                        text: win.setNames[index]
                                        dot: win.setTints[index]
                                        on: !!win.store && win.store.treeSet === index + 1
                                        onClicked: if (win.store) win.store.treeSet = index + 1
                                        Accessible.name: "Points for weapon set " + win.setNames[index]
                                    }
                                }
                            }
                            Text {
                                readonly property var sets: win.build ? win.build.sets : null
                                width: parent.width
                                visible: !!sets && (win.build.setPoints > 0 || (!!win.store && win.store.treeSet > 0))
                                wrapMode: Text.WordWrap
                                textFormat: Text.StyledText
                                text: {
                                    if (!sets) return ""
                                    const parts = []
                                    for (let i = 0; i < sets.count; i++) parts.push(win.setNames[i] + " <font color='" + (sets.used[i] > sets.allowed ? Theme.red : Theme.text()) + "'>" + sets.used[i] + "</font>")
                                    return "Weapon set points: " + parts.join(" · ") + " of " + sets.allowed + " each"
                                }
                                color: Theme.textSoft()
                                font.family: Theme.body
                                font.pixelSize: 12
                            }
                            Text {
                                width: parent.width
                                visible: !!win.store && win.store.treeSet > 0
                                wrapMode: Text.WordWrap
                                text: "A click now takes points that count only while weapon set " + (win.store ? win.setNames[win.store.treeSet - 1] || "" : "") + " is held (ringed in the tree). Keystones, jewel sockets and the ascendancy always count for both."
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 11
                            }
                            // A taken passive with a choice: what it gives.
                            Repeater {
                                model: win.build && win.build.variants ? win.build.variants : []
                                delegate: Column {
                                    id: variant
                                    required property var modelData
                                    width: sideColumn.width
                                    spacing: 4
                                    Header { topPadding: 8; width: parent.width; elide: Text.ElideRight; text: "YOUR CHOICE · " + variant.modelData.name.toUpperCase() }
                                    Flow {
                                        width: parent.width
                                        spacing: 5
                                        Repeater {
                                            model: variant.modelData.options
                                            delegate: Chip {
                                                required property var modelData
                                                required property int index
                                                width: Math.min(Math.ceil(implicitWidth), variant.width)
                                                clip: true
                                                text: modelData.name
                                                on: variant.modelData.chosen === index + 1
                                                onClicked: win.store.setVariant(variant.modelData.id, index + 1)
                                            }
                                        }
                                    }
                                    Repeater {
                                        model: variant.modelData.chosen > 0 ? variant.modelData.options[variant.modelData.chosen - 1].sd : []
                                        delegate: Text {
                                            required property string modelData
                                            width: variant.width
                                            wrapMode: Text.WordWrap
                                            text: modelData
                                            color: "#8888ff"
                                            font.family: Theme.body
                                            font.pixelSize: 12
                                        }
                                    }
                                }
                            }
                            Row {
                                spacing: 6
                                Text { anchors.verticalCenter: parent.verticalCenter; width: 92; text: "Level"; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12 }
                                TextButton { text: "−"; width: 26; height: 26; pad: 0; onClicked: if (win.build) win.store.setLevel(win.build.level - 1); Accessible.name: "One level less" }
                                Field {
                                    id: levelIn
                                    width: 46
                                    height: 26
                                    hint: ""
                                    // Set, not bound: typing would break a binding.
                                    readonly property int level: win.build ? win.build.level : 0
                                    onLevelChanged: text = level > 0 ? String(level) : ""
                                    Component.onCompleted: text = level > 0 ? String(level) : ""
                                    input.horizontalAlignment: TextInput.AlignHCenter
                                    input.validator: IntValidator { bottom: 1; top: 100 }
                                    onAccepted: { if (win.build) win.store.setLevel(Number(text)); input.focus = false }
                                    Accessible.name: "Level"
                                }
                                TextButton { text: "+"; width: 26; height: 26; pad: 0; onClicked: if (win.build) win.store.setLevel(win.build.level + 1); Accessible.name: "One level more" }
                            }
                            Row {
                                spacing: 6
                                Text { anchors.verticalCenter: parent.verticalCenter; width: 92; text: "Attribute points"; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12 }
                                Repeater {
                                    model: [["Strength", "Str"], ["Dexterity", "Dex"], ["Intelligence", "Int"]]
                                    delegate: Chip {
                                        required property var modelData
                                        text: modelData[1]
                                        on: !!win.store && win.store.attribute === modelData[0]
                                        onClicked: if (win.store) win.store.attribute = modelData[0]
                                        Accessible.name: "Attribute points give " + modelData[0]
                                    }
                                }
                            }
                            Item {
                                width: parent.width
                                height: 24
                                Text {
                                    anchors.left: parent.left
                                    anchors.right: classButton.left
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    text: win.build ? win.build.class + (win.build.ascendancy ? " · " + win.build.ascendancy : "") : ""
                                    color: Theme.textSoft()
                                    font.family: Theme.body
                                    font.pixelSize: 12
                                }
                                TextButton {
                                    id: classButton
                                    anchors.right: parent.right
                                    text: win.classOpen ? "Close" : "Change"
                                    height: 22; pixelSize: 10; pad: 8
                                    onClicked: {
                                        win.classOpen = !win.classOpen
                                        if (win.classOpen && win.store) {
                                            win.store.askClasses()
                                            classPick.cls = win.build ? win.build.class : ""
                                            classPick.ascendancy = win.build ? win.build.ascendancy : ""
                                        }
                                    }
                                }
                            }
                            ClassPick {
                                id: classPick
                                width: parent.width
                                visible: win.classOpen
                            }
                            Text {
                                // Said before it happens: another class starts elsewhere in the tree.
                                readonly property bool resets: !!win.build && !!classPick.picked && classPick.cls !== win.build.class && !classPick.picked.connected
                                width: parent.width
                                visible: win.classOpen && !!win.build && !!classPick.picked && (classPick.cls !== win.build.class || classPick.ascendancy !== win.build.ascendancy)
                                wrapMode: Text.WordWrap
                                text: resets ? classPick.cls + " starts elsewhere in the tree: all " + win.build.points + " points are given back (Undo brings them back)."
                                    : win.build && win.build.ascPoints > 0 && classPick.ascendancy !== win.build.ascendancy ? "The " + win.build.ascPoints + " ascendancy points are given back." : "Your points stay."
                                color: resets ? Theme.red : Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 11
                            }
                            TextButton {
                                visible: win.classOpen && !!win.build && !!classPick.picked && (classPick.cls !== win.build.class || classPick.ascendancy !== win.build.ascendancy)
                                text: "Change to " + (classPick.ascendancy || classPick.cls)
                                height: 26; pixelSize: 11; pad: 10
                                onClicked: { win.store.setClass(classPick.cls, classPick.ascendancy); win.classOpen = false }
                            }

                            Item {
                                width: parent.width
                                height: 30
                                Header { anchors.bottom: parent.bottom; text: "HEATMAP" }
                                Text {
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    text: win.store && win.store.heatBusy ? Math.round(win.store.heatDone) + "%" : ""
                                    color: Theme.dim()
                                    font.family: Theme.body
                                    font.pixelSize: 11
                                }
                            }
                            Flow {
                                width: parent.width
                                spacing: 6
                                Repeater {
                                    model: win.heatStats
                                    delegate: Chip {
                                        required property var modelData
                                        text: modelData[1]
                                        on: !!win.store && win.store.heatStat === modelData[0]
                                        onClicked: if (win.store && win.build) win.store.heat(modelData[0])
                                    }
                                }
                                Chip {
                                    text: win.store && win.store.heatDepth === 0 ? "Whole tree" : "Near"
                                    on: !!win.store && win.store.heatDepth === 0
                                    onClicked: if (win.store) { win.store.heatDepth = win.store.heatDepth === 0 ? 10 : 0; if (win.build) win.store.heat(win.store.heatStat) }
                                }
                            }
                            Text {
                                width: parent.width
                                wrapMode: Text.WordWrap
                                text: win.store && win.store.heatDepth === 0 ? "Every point of the tree is priced: this takes a few seconds." : "Points up to 10 steps from yours are priced."
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 11
                            }

                            // The hovered node.
                            Rectangle {
                                width: parent.width
                                height: hoverColumn.implicitHeight + 14
                                visible: !!treeView.hoverNode
                                color: Qt.rgba(1, 1, 1, 0.03)
                                border.color: Theme.divider
                                Column {
                                    id: hoverColumn
                                    x: 10; y: 7
                                    width: parent.width - 20
                                    spacing: 3
                                    Text {
                                        width: parent.width
                                        wrapMode: Text.WordWrap
                                        text: win.nodeName(treeView.hoverNode)
                                        color: Theme.text()
                                        font.family: Theme.body
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }
                                    Repeater {
                                        model: win.nodeLines(treeView.hoverNode)
                                        delegate: Text {
                                            required property var modelData
                                            width: hoverColumn.width
                                            wrapMode: Text.WordWrap
                                            text: modelData
                                            color: "#8888ff"
                                            font.family: Theme.body
                                            font.pixelSize: 12
                                        }
                                    }
                                    Text {
                                        visible: !!win.store && !!win.store.nodeInfo
                                        topPadding: 4
                                        wrapMode: Text.WordWrap
                                        width: parent.width
                                        text: {
                                            const n = win.store ? win.store.nodeInfo : null
                                            if (!n) return ""
                                            const set = n.set > 0 ? win.setNames[n.set - 1] : ""
                                            if (n.reach === false) return n.whole ? "It counts for the whole character: pick Both to take it."
                                                : set ? "No way to it for weapon set " + set + "." : "Not reachable from your tree."
                                            const count = n.points + (n.points === 1 ? " point" : " points")
                                            if (n.alloc) return (set ? "Weapon set " + set + " only. " : "") + "Click gives back " + count + ":"
                                            return "Click takes " + count + (set ? " for weapon set " + set : "") + ":"
                                        }
                                        color: Theme.muted()
                                        font.family: Theme.body
                                        font.pixelSize: 11
                                    }
                                    Repeater {
                                        model: win.store && win.store.nodeInfo ? win.deltaLines(win.store.nodeInfo.delta) : []
                                        delegate: Text {
                                            required property var modelData
                                            text: modelData.text
                                            color: modelData.up ? Theme.accentLight() : Theme.red
                                            font.family: Theme.body
                                            font.pixelSize: 12
                                        }
                                    }
                                }
                            }

                            Header { topPadding: 8; text: "BEST NEXT POINTS"; visible: win.bestNext.length > 0 }
                            Repeater {
                                model: win.bestNext
                                delegate: Item {
                                    required property var modelData
                                    width: sideColumn.width
                                    height: 20
                                    Text {
                                        anchors.left: parent.left
                                        anchors.right: gain.left
                                        anchors.rightMargin: 8
                                        elide: Text.ElideRight
                                        text: modelData.name + "  ·  " + modelData.dist + (modelData.dist === 1 ? " pt" : " pts")
                                        color: Theme.textSoft()
                                        font.family: Theme.body
                                        font.pixelSize: 12
                                    }
                                    Text {
                                        id: gain
                                        anchors.right: parent.right
                                        text: "+" + win.format(win.store.power.stat, modelData.path)
                                        color: Theme.accentLight()
                                        font.family: Theme.body
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                    }
                                }
                            }
                            Text {
                                visible: !!win.store && !!win.store.power && win.bestNext.length === 0
                                width: parent.width
                                wrapMode: Text.WordWrap
                                text: "No point nearby raises " + (win.store && win.store.power ? win.store.power.label : "") + "."
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 12
                            }
                        }
                    }
                    WheelScroll { anchors.fill: side; flick: side; step: 80 }
                ScrollMark { flick: side }
                }
            }

            // BUILDS: the planner's own builds, a pasted code, a new character.
            Item {
                visible: win.tab === "builds"
                width: parent.width - 230
                height: parent.height
                WindowTabs {
                    id: buildTabs
                    x: 12
                    y: 6
                    width: Math.min(parent.width - 24, 720)
                    tabs: [["find", "Find"], ["follow", "Follow"], ["mine", "My builds"]]
                    current: win.follow ? win.follow.page : "mine"
                    onPicked: (id) => win.follow.page = id
                }
                PlannerBuilds {
                    visible: buildTabs.current !== "mine"
                    x: 12
                    y: 48
                    width: parent.width - 12
                    height: parent.height - 48
                    store: win.store
                    follow: win.follow
                    onTreeWanted: win.store.tab = "tree"
                }
                Flickable {
                    id: buildList
                    visible: buildTabs.current === "mine"
                    x: 12
                    y: 40
                    width: parent.width - 12
                    height: parent.height - 40
                    contentHeight: buildColumn.implicitHeight + 12
                    clip: true
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: buildColumn
                        width: Math.min(buildList.width - 12, 720)
                        spacing: 6
                        Item {
                            width: parent.width
                            height: 34
                            Header { anchors.bottom: parent.bottom; anchors.bottomMargin: 4; text: "YOUR BUILDS" }
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.WrapAnywhere
                            visible: !!win.store && !!win.store.builds
                            text: win.store && win.store.builds ? win.store.builds.dir : ""
                            color: Theme.dim()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            visible: !!win.store && !!win.store.builds && win.store.builds.builds.length === 0
                            text: "No build yet. Add one below from a Path of Building code, or start a new character: builds are kept here, in Game Companion's own folder, and Path of Building is not needed."
                            color: Theme.textSoft()
                            font.family: Theme.body
                            font.pixelSize: 12
                        }
                        Repeater {
                            model: win.store && win.store.builds ? win.store.builds.builds : []
                            delegate: Rectangle {
                                id: row
                                required property var modelData
                                readonly property bool current: !!win.build && win.store.source === modelData.file
                                width: buildColumn.width
                                height: 46
                                color: current ? Theme.tint(0.07) : (rowMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.03))
                                border.color: Theme.divider
                                Rectangle { visible: row.current; width: 2; height: parent.height; color: Theme.accent() }
                                Column {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    anchors.right: changed.left
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 1
                                    Text {
                                        width: parent.width
                                        elide: Text.ElideRight
                                        text: row.modelData.name
                                        color: row.current ? Theme.accent() : Theme.text()
                                        font.family: Theme.body
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        width: parent.width
                                        elide: Text.ElideRight
                                        text: (row.modelData.ascendancy || row.modelData.class || "Build") + (row.modelData.level > 0 ? " · level " + row.modelData.level : "") + (row.modelData.folder ? " · " + row.modelData.folder : "")
                                        color: Theme.muted()
                                        font.family: Theme.body
                                        font.pixelSize: 11
                                    }
                                }
                                Text {
                                    id: changed
                                    anchors.right: removeButton.left
                                    anchors.rightMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: win.when(row.modelData.changed)
                                    color: Theme.dim()
                                    font.family: Theme.body
                                    font.pixelSize: 11
                                }
                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { win.deleting = ""; win.store.loadFile(row.modelData.file, true) }
                                }
                                // Asked twice: a build that is gone is gone.
                                TextButton {
                                    id: removeButton
                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    readonly property bool sure: win.deleting === row.modelData.file
                                    text: sure ? "Really delete" : "Delete"
                                    danger: true
                                    height: 24
                                    pixelSize: 11
                                    pad: 10
                                    onClicked: {
                                        if (sure) { win.deleting = ""; win.store.remove(row.modelData.file) }
                                        else win.deleting = row.modelData.file
                                    }
                                    Accessible.name: (sure ? "Really delete " : "Delete ") + row.modelData.name
                                }
                                Accessible.role: Accessible.Button
                                Accessible.name: "Open " + modelData.name
                            }
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            visible: !!win.store && !!win.store.builds && win.store.builds.builds.length > 0
                            text: "Kept in Game Companion's own folder. What you change in the planner is saved at once."
                            color: Theme.dim()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }

                        Header { topPadding: 14; bottomPadding: 2; text: "ADD A BUILD FROM A CODE" }
                        Row {
                            spacing: 8
                            Rectangle {
                                width: 180
                                height: 30
                                color: "transparent"
                                border.color: nameIn.activeFocus ? Theme.accent() : "#3a3842"
                                TextInput {
                                    id: nameIn
                                    onVisibleChanged: if (!visible) focus = false
                                    anchors.fill: parent
                                    anchors.leftMargin: 9
                                    anchors.rightMargin: 9
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.text()
                                    selectionColor: Theme.accent()
                                    selectedTextColor: "#0c0c0f"
                                    font.family: Theme.body
                                    font.pixelSize: 12
                                    maximumLength: 80
                                    clip: true
                                    onAccepted: loadButton.clicked()
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: nameIn.text.length === 0
                                        text: "Name (optional)"
                                        color: Theme.dim()
                                        font: nameIn.font
                                    }
                                    Accessible.name: "Name of the build"
                                }
                            }
                            Rectangle {
                                width: 280
                                height: 30
                                color: "transparent"
                                border.color: codeIn.activeFocus ? Theme.accent() : "#3a3842"
                                TextInput {
                                    id: codeIn
                                    onVisibleChanged: if (!visible) focus = false
                                    anchors.fill: parent
                                    anchors.leftMargin: 9
                                    anchors.rightMargin: 9
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.text()
                                    selectionColor: Theme.accent()
                                    selectedTextColor: "#0c0c0f"
                                    font.family: Theme.body
                                    font.pixelSize: 12
                                    maximumLength: 200000
                                    clip: true
                                    onAccepted: loadButton.clicked()
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: codeIn.text.length === 0
                                        text: "Path of Building code…"
                                        color: Theme.dim()
                                        font: codeIn.font
                                    }
                                    Accessible.name: "Path of Building code"
                                }
                            }
                            TextButton {
                                id: loadButton
                                text: win.store && win.store.busy ? "Loading" : "Load"
                                height: 30
                                pixelSize: 12
                                onClicked: {
                                    if (!win.store) return
                                    if (codeIn.text.trim() === "") codeIn.paste()
                                    if (codeIn.text.trim() === "") return
                                    win.store.load(codeIn.text, nameIn.text)
                                    codeIn.text = ""
                                    nameIn.text = ""
                                }
                            }
                            TextButton {
                                visible: !!win.build
                                text: win.copied ? "Copied" : "Copy this build's code"
                                height: 30
                                pixelSize: 12
                                onClicked: win.store.copyCode(function (code) { nativeWindow.copyText(code); win.copied = true; copiedTimer.restart() })
                                Timer { id: copiedTimer; interval: 2000; onTriggered: win.copied = false }
                            }
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: "A code comes from Path of Building (Import/Export Build, Generate, Copy) or from a build site. Paste it into the field (Ctrl+V) and press Load."
                            color: Theme.dim()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }

                        Header { topPadding: 14; bottomPadding: 2; text: "START A NEW ONE" }
                        Row {
                            spacing: 8
                            TextButton {
                                text: win.creating ? "Close" : "New character"
                                height: 30
                                pixelSize: 12
                                onClicked: {
                                    win.creating = !win.creating
                                    if (win.creating && win.store) win.store.askClasses()
                                }
                            }
                            TextButton {
                                visible: !!win.build && !!win.store && win.store.source !== ""
                                text: "Duplicate the open build"
                                height: 30
                                pixelSize: 12
                                onClicked: win.store.duplicate()
                            }
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: "A new character starts without points, gear and skills. A duplicate is the open build under another name, to try something without losing it."
                            color: Theme.dim()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }
                        ClassPick {
                            id: newPick
                            width: parent.width
                            visible: win.creating
                        }
                        Row {
                            visible: win.creating
                            spacing: 8
                            Field { id: newName; width: 220; hint: "Name (optional)"; onAccepted: createButton.clicked() }
                            Field {
                                id: newLevel
                                width: 80
                                hint: "Level"
                                input.validator: IntValidator { bottom: 1; top: 100 }
                                onAccepted: createButton.clicked()
                            }
                            TextButton {
                                id: createButton
                                text: "Create"
                                height: 30
                                pixelSize: 12
                                opacity: newPick.picked ? 1 : 0.35
                                onClicked: {
                                    if (!win.store || !newPick.picked) return
                                    win.store.create(newName.text, newPick.cls, newPick.ascendancy, Number(newLevel.text) || 1)
                                    newName.text = ""
                                    newLevel.text = ""
                                    win.creating = false
                                }
                            }
                        }
                        Text {
                            width: parent.width
                            topPadding: 6
                            wrapMode: Text.WordWrap
                            text: "Every number is computed by Path of Building Community's engine (MIT), which Game Companion brings along, on this computer. The open build also tells the crafting helper which mods fit it."
                            color: Theme.dim()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }
                    }
                }
                WheelScroll { anchors.fill: buildList; flick: buildList; step: 90 }
                ScrollMark { flick: buildList }
            }
        }
    }
}
