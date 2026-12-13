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

    property var store: null
    readonly property var build: store ? store.build : null
    property bool copied: false
    /// The build whose "Delete" was pressed once (asked again before it goes).
    property string deleting: ""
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
        const list = p.nodes.filter(function (n) { return n.path > 0 && n.dist > 0 })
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
            color: tabItem.current ? Theme.accent : (tabMouse.containsMouse ? Theme.text() : Theme.muted())
            font.family: Theme.display
            font.pixelSize: 13
            font.weight: Font.Bold
            font.letterSpacing: 1.5
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
        Rectangle { visible: tabItem.current; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.accent }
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
                color: modelData.up ? Theme.accentLight : Theme.red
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
        border.color: entry && win.copySlots[entry.slot] ? Theme.accent : Theme.divider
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
                text: "Not switched on in Path of Building: not in the numbers."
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
                        : win.store && win.store.engineState === "starting" ? "Starting Path of Building…"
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
                        : win.build ? (win.store.source ? win.store.source + " · " : "") + win.build.points + " passive points · tree " + win.build.treeVersion.replace("_", ".")
                        : "Pick one of your builds, or add one from a Path of Building code."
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
                Tab { name: "character"; label: "CHARACTER" }
                Tab { name: "tree"; label: "TREE" }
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

            // CHARACTER: the gear, a copied item, the skills.
            Item {
                visible: win.tab === "character"
                width: parent.width - 230
                height: parent.height

                Flickable {
                    id: gearList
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

                        // An item copied in the game, against the worn one.
                        Rectangle {
                            visible: !!win.store && !!win.store.copy
                            width: parent.width
                            height: copyColumn.implicitHeight + 18
                            color: Qt.rgba(0.88, 0.65, 0.15, 0.05)
                            border.color: Theme.accent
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
                            Header { anchors.bottom: parent.bottom; text: "GEAR" }
                            Text {
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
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
                                    color: modelData.main ? Qt.rgba(0.88, 0.65, 0.15, 0.07) : (groupMouse.containsMouse && pickable ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.03))
                                    border.color: Theme.divider
                                    Rectangle { visible: group.modelData.main; width: 2; height: parent.height; color: Theme.accent }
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
                                                color: group.modelData.main ? Theme.accent : (group.modelData.on ? Theme.text() : Theme.dim())
                                                font.family: Theme.body
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                            }
                                            Text {
                                                id: groupDps
                                                anchors.right: parent.right
                                                text: group.modelData.dps > 0 ? win.compact(group.modelData.dps) + " DPS" : (group.modelData.main ? "main skill" : "")
                                                color: group.modelData.main ? Theme.accentLight : Theme.textSoft()
                                                font.family: Theme.body
                                                font.pixelSize: 12
                                                font.weight: Font.Medium
                                            }
                                        }
                                        Repeater {
                                            model: group.modelData.gems
                                            delegate: Text {
                                                required property var modelData
                                                width: groupColumn.width
                                                elide: Text.ElideRight
                                                text: (modelData.support ? "+ " : "") + modelData.name + (modelData.support || !modelData.known ? "" : "  ·  level " + modelData.level + (modelData.quality > 0 ? ", " + modelData.quality + "% quality" : "")) + (modelData.on ? "" : "  (off)")
                                                color: !modelData.known ? Theme.red : !modelData.on ? Theme.dim() : modelData.support ? Theme.textSoft() : Theme.text()
                                                font.family: Theme.body
                                                font.pixelSize: 12
                                            }
                                        }
                                        Text {
                                            visible: group.unknown
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            topPadding: 2
                                            text: "Path of Building does not know the red gem yet: it counts nothing here."
                                            color: Theme.dim()
                                            font.family: Theme.body
                                            font.pixelSize: 11
                                        }
                                    }
                                    MouseArea {
                                        id: groupMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: group.pickable ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: if (group.pickable) win.store.setMain(group.modelData.index)
                                    }
                                    Accessible.role: Accessible.Button
                                    Accessible.name: modelData.label + (modelData.main ? ", main skill" : "")
                                }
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
                    onHovered: (id) => { if (win.store) win.store.hover(id) }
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
                        text: "Drag to move · wheel to zoom · double-click to fit"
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
                            Item {
                                width: parent.width
                                height: 26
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
                                        text: treeView.hoverNode ? treeView.hoverNode.name : ""
                                        color: Theme.text()
                                        font.family: Theme.body
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }
                                    Repeater {
                                        model: treeView.hoverNode ? treeView.hoverNode.sd : []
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
                                        text: win.store && win.store.nodeInfo ? (win.store.nodeInfo.alloc ? "Leaving it (" + win.store.nodeInfo.points + (win.store.nodeInfo.points === 1 ? " point" : " points") + "):" : "Taking it (" + win.store.nodeInfo.points + (win.store.nodeInfo.points === 1 ? " point" : " points") + "):") : ""
                                        color: Theme.muted()
                                        font.family: Theme.body
                                        font.pixelSize: 11
                                    }
                                    Repeater {
                                        model: win.store && win.store.nodeInfo ? win.deltaLines(win.store.nodeInfo.delta) : []
                                        delegate: Text {
                                            required property var modelData
                                            text: modelData.text
                                            color: modelData.up ? Theme.accentLight : Theme.red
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
                                        color: Theme.accentLight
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

            // BUILDS: Path of Building's saved builds, or a pasted code.
            Item {
                visible: win.tab === "builds"
                width: parent.width - 230
                height: parent.height
                Flickable {
                    id: buildList
                    x: 12
                    width: parent.width - 12
                    height: parent.height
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
                            text: "No build yet. Add one below from a Path of Building code: it is kept here, in Game Companion's own folder, and Path of Building is not needed after that."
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
                                color: current ? Qt.rgba(0.88, 0.65, 0.15, 0.07) : (rowMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.03))
                                border.color: Theme.divider
                                Rectangle { visible: row.current; width: 2; height: parent.height; color: Theme.accent }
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
                                        color: row.current ? Theme.accent : Theme.text()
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
                                border.color: nameIn.activeFocus ? Theme.accent : "#3a3842"
                                TextInput {
                                    id: nameIn
                                    anchors.fill: parent
                                    anchors.leftMargin: 9
                                    anchors.rightMargin: 9
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.text()
                                    selectionColor: Theme.accent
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
                                border.color: codeIn.activeFocus ? Theme.accent : "#3a3842"
                                TextInput {
                                    id: codeIn
                                    anchors.fill: parent
                                    anchors.leftMargin: 9
                                    anchors.rightMargin: 9
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.text()
                                    selectionColor: Theme.accent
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
