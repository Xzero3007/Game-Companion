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
// GEAR MATH (PlannerGearMath.qml): mod tags, Affinities, catalysts.
// Every number comes from Path of Building Community's engine.
Panel {
    id: win
    closesLocked: true
    // Esc closes it once a click into it gave it the keys (unlocked only:
    // locked, the game keeps the keyboard).
    focus: true
    // Esc lets a held window go first.
    Keys.onEscapePressed: { if (treeView.held) treeView.letGo(); else if (otherTree.held) otherTree.letGo(); else closeClicked() }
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
    /// The build whose name is being changed (its file), or "".
    property string renaming: ""
    /// The person's own build, that a code can be the newer state of.
    readonly property string ownFile: compareStore.mine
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
    /// The tags the worn jewels' Affinities count (GEAR MATH): lit on the cards.
    readonly property var countedTags: {
        const out = {}
        const list = store && store.gearMath && store.gearMath.affinities ? store.gearMath.affinities : []
        for (let i = 0; i < list.length; i++) out[list[i].tag] = true
        return out
    }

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

    readonly property var heatStats: [["FullDPS", "Damage"], ["Life", "Life"], ["EnergyShield", "Energy Shield"], ["TotalEHP", "Survival (EHP)"]]
    function heatName(stat) {
        for (let i = 0; i < heatStats.length; i++) if (heatStats[i][0] === stat) return heatStats[i][1]
        return ""
    }
    /// Life brings nothing to a character who has chosen Chaos Inoculation.
    readonly property bool inoculated: !!build && build.inoculated === true
    CompareStore {
        id: compareStore
        planner: win.store
        follow: win.follow
        wantNumbers: win.visible && (win.tab === "compare" || (win.tab === "tree" && !folded))
    }
    /// The price check's store: the items' and emotions' pictures.
    property var pictures: null
    // The pictures of the gear (MN, 2026-12-23): name -> address, asked of
    // the kit's data by name, each picture kept on disk once.
    property var icons: ({})
    property var askedIcons: ({})
    function needIcons(names) {
        if (!pictures) return
        for (let i = 0; i < names.length; i++) if (names[i] && !askedIcons[names[i]]) { askedIcons[names[i]] = true; iconQueue.push(names[i]) }
        // Every piece and gem asks for its own: one call for all of them.
        if (iconQueue.length > 0) Qt.callLater(askIcons)
    }
    property var iconQueue: []
    function askIcons() {
        const ask = iconQueue
        iconQueue = []
        if (ask.length === 0) return
        pictures.kit("icons", [ask]).then(function (m) {
            if (!m) return
            const out = {}
            for (const k in win.icons) out[k] = win.icons[k]
            for (const n in m) out[n] = m[n]
            win.icons = out
        }, function () { for (let i = 0; i < ask.length; i++) delete win.askedIcons[ask[i]] })
    }
    /// A unique's own picture, else its base's.
    function pictureOf(item) { return item ? icons[item.title || ""] || icons[item.base] || "" : "" }
    /// Every piece of gear that has come by, whichever list shows it.
    function needPictureOf(item) { if (item) needIcons(item.rarity === "unique" ? [item.title || "", item.base] : [item.base]) }
    readonly property var emotions: ({ Ire: "Diluted Liquid Ire", Guilt: "Diluted Liquid Guilt", Greed: "Diluted Liquid Greed", Paranoia: "Liquid Paranoia", Envy: "Liquid Envy", Disgust: "Liquid Disgust", Despair: "Liquid Despair", Fear: "Concentrated Liquid Fear", Suffering: "Concentrated Liquid Suffering", Isolation: "Concentrated Liquid Isolation", Melancholy: "Potent Liquid Melancholy", Ferocity: "Potent Liquid Ferocity", Contempt: "Potent Liquid Contempt" })
    readonly property var emotionIcons: {
        const out = {}
        for (const e in emotions) if (icons[emotions[e]]) out[e] = icons[emotions[e]]
        return out
    }
    function needEmotions() { needIcons(Object.keys(emotions).map(function (e) { return win.emotions[e] })) }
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
    /// The numbers of a point's window, named as in the game.
    readonly property var tipNames: [["Life", "Maximum Life"], ["EnergyShield", "Energy Shield"], ["EnergyShieldRecharge", "Recharge per Second"], ["LifeRegenRecovery", "Life Regeneration per Second"], ["Mana", "Maximum Mana"], ["ManaRegenRecovery", "Mana Regeneration per Second"], ["Spirit", "Spirit"], ["Armour", "Armour"], ["Evasion", "Evasion Rating"], ["EffectiveBlockChance", "Block Chance"], ["FireResist", "Fire Resistance"], ["ColdResist", "Cold Resistance"], ["LightningResist", "Lightning Resistance"], ["ChaosResist", "Chaos Resistance"], ["AilmentThreshold", "Elemental Ailment Threshold"], ["StunThreshold", "Stun Threshold"], ["EffectiveMovementSpeedMod", "Movement Speed"], ["Str", "Strength"], ["Dex", "Dexterity"], ["Int", "Intelligence"], ["TotalEHP", "Effective Hit Pool"]]
    /// What a click on a point moves: [{ label, now, then, up }].
    function pointNumbers(info) {
        const d = info && info.delta ? info.delta : null, now = info && info.now ? info.now : {}
        if (!d || info.reach === false) return []
        const out = []
        for (let i = 0; i < tipNames.length; i++) {
            const key = tipNames[i][0], v = d[key]
            if (!v || now[key] === undefined || (inoculated && key.indexOf("Life") === 0)) continue
            const a = win.format(key, now[key]), b = win.format(key, now[key] + v)
            if (a !== b) out.push({ label: tipNames[i][1], now: a, then: b, up: v > 0 })
        }
        return out
    }
    /// And what each skill that counts does then.
    function pointSkills(info) {
        const out = []
        if (!info || info.reach === false) return out
        const list = info.skills || []
        function dps(v) { return v >= 1000 ? Math.round(v).toLocaleString(Qt.locale("en_US"), "f", 0) : v.toFixed(1) }
        for (let i = 0; i < list.length; i++) {
            const a = dps(list[i].now), b = dps(list[i].after)
            if (a !== b) out.push({ name: list[i].name, icon: icons[list[i].name] || "", label: "Damage per second", now: a, then: b, up: list[i].after > list[i].now })
        }
        const f = info.freeze
        if (f && f.now > 0 && Math.abs(f.after / f.now - 1) >= 0.001) {
            const less = f.after < f.now, pct = Math.abs(f.after / f.now - 1) * 100
            out.push({ name: "Freezing with " + f.name, icon: icons[f.name] || "", label: "Freeze buildup", now: "100%", then: (100 + (less ? -pct : pct)).toFixed(1) + "%", up: !less })
        }
        return out
    }
    /// A click while no points are spent: marks the point's way and pins its
    /// window, a second one takes both back (MN, 2026-12-25).
    function markPoint(id) {
        const on = store.pins.indexOf(id) >= 0
        store.togglePin(id)
        if (!on) treeView.hold(treeView.byId[id]); else if (treeView.heldNode && treeView.heldNode.id === id) treeView.letGo()
    }

    /// Brings a found point into the tree's middle.
    function showFound(id) {
        store.treeFoundAt = id
        treeView.goTo(id)
    }
    /// The next of the found points, round and round.
    function nextFound() {
        const list = store ? store.treeFound : []
        if (list.length === 0) return
        let at = -1
        for (let i = 0; i < list.length; i++) if (list[i].id === store.treeFoundAt) at = i
        showFound(list[(at + 1) % list.length].id)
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
    /// A weapon set's colour in the tree: red and green as in the game, only
    /// stronger (MN, 2026-12-23).
    readonly property var setTints: ["#ff3b30", "#35e05a", "#4fa8ff"]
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
        border.color: fieldIn.activeFocus ? Theme.accent() : Theme.edge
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
        PressArea {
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
        onItemChanged: win.needPictureOf(item)
        Component.onCompleted: win.needPictureOf(item)
        ItemPicture {
            anchors.horizontalCenter: parent.horizontalCenter
            store: win.pictures
            url: win.pictureOf(itemLines.item)
            box: 72
        }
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
        BaseValues { width: parent.width; item: itemLines.item }
        // Each line with its tier, range and tags; one mod's lines joined.
        ModLines {
            width: parent.width
            lines: itemLines.item ? itemLines.item.lines : []
            countedTags: win.countedTags
            modTint: win.modTint
            enchantTint: win.enchantTint
        }
    }
    // A slot of the gear: the piece in it, and what the build loses without it.
    component ItemCard: Rectangle {
        id: card
        property var entry: null
        readonly property var item: entry ? entry.item : null
        height: cardColumn.implicitHeight + 16
        color: Theme.card()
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

        // The planner's builds, the person's own first.
        BuildTabs {
            id: buildRow
            visible: compareStore.tabs.length > 0
            width: parent.width
            bottomPadding: 6
            store: compareStore
            busy: (!!win.store && win.store.busy) || (!!win.follow && win.follow.updating !== "")
            last: win.store ? win.store.lastRenew : null
            page: win.follow ? win.follow.pageOf(compareStore.mine) : ""
            note: win.follow ? win.follow.updateNote : ""
            noteFailed: !!win.follow && win.follow.updateFailed
            onUpdateAsked: if (win.follow) { if (page !== "") win.follow.openToUpdate(nativeWindow, compareStore.mine); else win.follow.updateCopied(nativeWindow, compareStore.mine) }
            waiting: !!win.follow && !!win.follow.awaiting
            onStopAsked: win.follow.stopWaiting()
            offer: win.follow ? win.follow.offer : null
            onOfferTaken: win.follow.takeOffer()
            onOfferDropped: win.follow.dropOffer()
            onPageAsked: win.follow.openPage(compareStore.mine)
            onMineAsked: (file) => compareStore.setMine(file)
            doubt: win.store ? win.store.renewDoubt : null
            onAnywayAsked: win.store.renewAnyway()
            onDropAsked: win.store.renewDoubt = null
            onBackAsked: win.store.putBack()
            onKeepAsked: win.store.lastRenew = null
            onPicked: (file) => { const tab = win.store.tab; win.store.loadFile(file, true); if (tab === "builds") win.store.tab = "character" }
        }
        // The build, the tabs.
        Item {
            id: head
            width: parent.width
            // Too narrow for the title and every tab in one row: the tabs go
            // under the title, nothing is cut off at the right (MN,
            // 2026-12-27: GEAR MATH was out of sight).
            readonly property bool twoRows: width < tools.implicitWidth + 320
            // A long red line (why nothing was changed) wraps: the head grows
            // with it (QA, 0.8.144: it was cut off).
            height: Math.max(54, titleColumn.implicitHeight + 8) + (twoRows ? 34 : 0)
            Column {
                id: titleColumn
                x: 0
                y: head.twoRows ? 7 : Math.max(4, (54 - implicitHeight) / 2)
                width: head.twoRows ? head.width : head.width - tools.implicitWidth - 16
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
                    elide: win.store && win.store.error ? Text.ElideNone : Text.ElideRight
                    wrapMode: win.store && win.store.error ? Text.WordWrap : Text.NoWrap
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
                x: head.twoRows ? 0 : head.width - implicitWidth
                y: head.twoRows ? head.height - 34 : (Math.max(54, titleColumn.implicitHeight + 8) - height) / 2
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
                Tab { name: "mine"; label: "MY BUILD" }
                Tab { name: "tree"; label: "TREE" }
                Tab { name: "compare"; label: "COMPARE" }
                Tab { name: "stronger"; label: "STRONGER" }
                Tab { name: "adviser"; label: "ADVISER" }
                Tab { name: "config"; label: "CONFIG" }
                Tab { name: "gearmath"; label: "GEAR MATH" }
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
            // MY BUILD: what the build is, corrected where the planner erred.
            PlannerMine {
                visible: win.tab === "mine"
                width: parent.width - 230
                height: parent.height
                store: win.store
                onShowPoint: (id) => { win.store.tab = "tree"; Qt.callLater(treeView.goTo, id) }
            }
            // COMPARE: the ticked builds beside the open one.
            PlannerCompare {
                visible: win.tab === "compare"
                width: parent.width - 230
                height: parent.height
                store: win.store
                compare: compareStore
                pictures: win.pictures
                icons: win.icons
                needIcons: win.needIcons
                onShowPoint: (id) => { win.store.tab = "tree"; Qt.callLater(treeView.goTo, id) }
            }
            PlannerStronger {
                visible: win.tab === "stronger"
                width: parent.width - 230
                height: parent.height
                store: win.store
                pictures: win.pictures
                icons: win.icons
                needIcons: win.needIcons
                setTints: win.setTints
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

            // GEAR MATH: tags, Affinities, other counts, catalysts.
            PlannerGearMath {
                visible: win.tab === "gearmath"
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
                                        PressArea {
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
                                    color: pickMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : Theme.card()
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
                                    PressArea {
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
                        color: Theme.card()
                        border.color: itemText.activeFocus ? Theme.accent() : Theme.edge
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
                                    Component.onCompleted: win.needIcons(modelData.gems.map(function (g) { return g.name }))
                                    readonly property bool pickable: modelData.active && modelData.on && !modelData.main
                                    width: skillColumn.width
                                    height: groupColumn.implicitHeight + 14
                                    color: modelData.main ? Theme.tint(0.07) : (groupMouse.containsMouse && pickable ? Qt.rgba(1, 1, 1, 0.06) : Theme.card())
                                    border.color: Theme.divider
                                    Rectangle { visible: group.modelData.main; width: 2; height: parent.height; color: Theme.accent() }
                                    PressArea {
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
                                                height: tools ? (graded ? 46 : 22) : Math.max(24, gemName.implicitHeight)
                                                ItemPicture {
                                                    id: gemPicture
                                                    y: Math.round((gemName.height - 22) / 2)
                                                    store: win.pictures
                                                    url: win.icons[gemRow.modelData.name] || ""
                                                    box: 22
                                                }
                                                Text {
                                                    id: gemName
                                                    anchors.left: parent.left
                                                    anchors.leftMargin: 27
                                                    anchors.right: gemTools.left
                                                    anchors.rightMargin: gemRow.tools ? 6 : 0
                                                    height: gemRow.tools ? 22 : Math.max(24, implicitHeight)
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
                Column {
                width: parent.width - 270
                height: parent.height
                // What a click in the tree does (MN, 2026-12-24): look and
                // pin first; points are spent only after choosing which.
                Item {
                    id: toolBar
                    width: parent.width
                    height: toolChips.height + 14
                    Flow {
                        id: toolChips
                        x: 8; y: 7
                        width: parent.width - 16
                        spacing: 6
                        Text { height: 24; verticalAlignment: Text.AlignVCenter; text: "A click"; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 13 }
                        Chip { text: "Look and pin"; icon: "pin"; on: !!win.store && win.store.treeTool === "look"; onClicked: win.store.setTool("look", 0); Accessible.name: "A click pins the point and its window, no point is spent" }
                        Text { height: 24; leftPadding: 6; verticalAlignment: Text.AlignVCenter; text: "or spends"; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 13 }
                        Chip { text: "Standard points"; dot: "#fbe9a9"; on: !!win.store && win.store.treeTool === "spend" && win.store.treeSet === 0; onClicked: win.store.setTool("spend", 0) }
                        Repeater {
                            model: win.build && win.build.sets ? win.build.sets.count : 0
                            delegate: Chip {
                                required property int index
                                text: "Weapon set " + win.setNames[index]
                                dot: win.setTints[index]
                                on: !!win.store && win.store.treeTool === "spend" && win.store.treeSet === index + 1
                                onClicked: win.store.setTool("spend", index + 1)
                            }
                        }
                    }
                }
                // How the other builds are shown.
                Item {
                    id: compareBar
                    width: parent.width
                    height: visible ? compareChips.height + 14 : 0
                    visible: compareStore.layers.length > 0
                    Flow {
                        id: compareChips
                        x: 8; y: 7
                        width: parent.width - 16
                        spacing: 6
                        Chip { text: "One map"; on: compareStore.view === "map"; onClicked: compareStore.setView("map") }
                        Chip { text: "Side by side"; on: compareStore.view === "side"; onClicked: compareStore.setView("side") }
                        Chip {
                            visible: compareStore.view === "map"
                            text: "Grey what all share"
                            on: compareStore.commonGrey
                            onClicked: compareStore.setCommonGrey(!on)
                        }
                        Repeater {
                            model: compareStore.layers
                            delegate: Chip {
                                required property var modelData
                                text: "My way to " + (modelData.name.length > 22 ? modelData.name.slice(0, 21) + "…" : modelData.name)
                                dot: modelData.tint
                                on: compareStore.wayFile === modelData.file
                                onClicked: { compareStore.wayFile = on ? "" : modelData.file }
                                Accessible.name: "Show my way to " + modelData.name
                            }
                        }
                    }
                }
                Row {
                width: parent.width
                height: parent.height - toolBar.height - compareBar.height - numbersBox.height
                spacing: 4
                PassiveTree {
                    id: treeView
                    width: otherTree.visible ? (parent.width - 4) / 2 : parent.width
                    height: parent.height
                    // Another width: the same place stays in the middle.
                    bare: otherTree.visible
                    commonGrey: compareStore.layers.length > 0 && (compareStore.commonGrey || bare)
                    way: compareStore.way ? compareStore.way.steps : []
                    wayGive: compareStore.way ? compareStore.way.give : []
                    wayAt: compareStore.wayAt
                    bad: win.store && win.store.about && compareStore.layers.length === 0 ? win.store.about.bad.map(function (b) { return b.id }) : []
                    locked: win.store ? win.store.lockedPoints : []
                    pinned: win.store ? win.store.pins : []
                    pinWays: {
                        const out = [], s = win.store
                        if (s) for (let i = 0; i < s.pins.length; i++) { const n = s.pinInfo[s.pins[i]]; if (n && !n.alloc && n.path && n.path.length > 0) out.push(n.path) }
                        return out
                    }
                    onLooked: (x, y, z) => { if (otherTree.visible) otherTree.look(x, y, z) }
                    tree: win.store ? win.store.tree : null
                    alloc: win.build ? win.build.alloc : []
                    power: win.store ? win.store.power : null
                    ascendancy: win.build ? win.build.ascendancy : ""
                    attrs: win.build && win.build.attrs ? win.build.attrs : ({})
                    sets: win.build && win.build.sets ? win.build.sets.nodes : ({})
                    setTints: win.setTints
                    layers: otherTree.visible ? [otherTree.other] : compareStore.wayFile ? [] : compareStore.layers
                    focusOn: compareStore.focus
                    jewels: win.build && win.build.jewels ? win.build.jewels : ({})
                    art: win.store ? win.store.treeArt : null
                    best: win.bestNext.map(function (n) { return n.id })
                    found: win.store ? win.store.treeFound.map(function (n) { return n.id }) : []
                    foundAt: win.store ? win.store.treeFoundAt : -1
                    next: win.follow && win.follow.ahead && win.follow.ahead.next ? win.follow.ahead.next.map(function (n) { return n.id }) : []
                    fitKey: win.store && win.build ? win.store.source + "|" + win.build.class : ""
                    preview: win.store && win.store.nodeInfo && win.store.nodeInfo.id === treeView.hoverId
                        ? { ids: win.store.nodeInfo.path || [], remove: win.store.nodeInfo.alloc } : null
                    onHovered: (id) => { if (win.store) win.store.hover(id) }
                    onFittedChanged: if (fitted && win.store && win.store.demoHover >= 0 && byId[win.store.demoHover]) { goTo(win.store.demoHover); hoverNode = byId[win.store.demoHover]; hoverId = win.store.demoHover; hovered(hoverId) }
                    onPicked: (id) => { if (!win.store) return; if (win.store.treeTool === "spend") win.store.take(id); else win.markPoint(id) }
                    inspect: nativeWindow.alt
                    onHolding: (id) => { if (win.store) win.store.holdPoint(id) }
                    onSwitched: (id) => { if (win.store && win.build) { if (attrs[id]) win.store.switchAttribute(id); else win.store.toggleLock(id) } }
                    PointTip {
                        page: win
                        view: treeView
                        compare: compareStore
                        node: treeView.hoverNode === treeView.heldNode ? null : treeView.hoverNode
                        info: win.store && win.store.nodeInfo && node && win.store.nodeInfo.id === node.id ? win.store.nodeInfo : null
                        inspect: treeView.inspect
                        onPin: treeView.hold(node)
                        z: 6
                    }
                    PointTip {
                        page: win
                        view: treeView
                        compare: compareStore
                        node: treeView.heldNode
                        info: win.store && win.store.heldInfo && node && win.store.heldInfo.id === node.id ? win.store.heldInfo : null
                        held: true
                        onLetGo: treeView.letGo()
                        z: 5
                    }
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
                        width: parent.width - 16
                        elide: Text.ElideRight
                        text: (win.store && win.store.treeTool === "spend" ? "Click: take or give back · middle click: pin its window" : "Click: mark the way and pin its window, spends nothing") + " · Alt: its whole window · right-click: turn an attribute point, lock any other · drag to move · wheel to zoom"
                        color: Theme.dim()
                        font.family: Theme.body
                        font.pixelSize: 10
                    }
                }

                // The other build's tree, in step with this one.
                PassiveTree {
                    id: otherTree
                    readonly property var other: compareStore.wayLayer || compareStore.layers[0] || null
                    visible: compareStore.view === "side" && !!other && !compareStore.wayFile
                    width: visible ? (parent.width - 4) / 2 : 0
                    height: parent.height
                    tree: visible ? treeView.tree : null
                    art: treeView.art
                    ascendancy: other ? other.plan.ascendancy || "" : ""
                    alloc: other ? other.plan.nodes.map(function (n) { return n.id }) : []
                    sets: other ? other.sets : ({})
                    setTints: win.setTints
                    bare: true
                    commonGrey: true
                    layers: other ? [{ name: "", tint: "#fbe9a9", ids: treeView.allocSet, sets: treeView.sets }] : []
                    inspect: nativeWindow.alt
                    onPicked: (id) => { if (held && heldNode.id === id) letGo(); else hold(byId[id]) }
                    onVisibleChanged: if (visible) Qt.callLater(function () { otherTree.look(treeView.cx, treeView.cy, treeView.zoom); otherTree.draw() })
                    onFittedChanged: if (fitted) Qt.callLater(function () { otherTree.look(treeView.cx, treeView.cy, treeView.zoom) })
                    onLooked: (x, y, z) => { if (visible && fitted) treeView.look(x, y, z) }
                    NodeTip {
                        readonly property var node: otherTree.heldNode || otherTree.hoverNode
                        held: !!otherTree.heldNode
                        inspect: otherTree.inspect
                        onPin: otherTree.hold(node)
                        onLetGo: otherTree.letGo()
                        visible: !!node
                        name: node ? node.name : ""
                        kind: node ? node.kind : ""
                        lines: node ? node.sd : []
                        taken: !!node && otherTree.allocSet[node.id] === true
                        takenText: !node ? "" : !taken ? "Not in this build" : otherTree.sets[node.id] ? "Allocated for weapon set " + win.setNames[otherTree.sets[node.id] - 1] : "Allocated in this build"
                        atX: node ? otherTree.screenX(node) : 0
                        atY: node ? otherTree.screenY(node) : 0
                        z: 5
                    }
                    Rectangle {
                        width: otherName.implicitWidth + 20
                        height: 26
                        color: Qt.rgba(0, 0, 0, 0.7)
                        Text { id: otherName; anchors.centerIn: parent; text: otherTree.other ? otherTree.other.name : ""; color: otherTree.other ? otherTree.other.tint : "white"; font.family: Theme.body; font.pixelSize: 13; font.weight: Font.DemiBold }
                    }
                }
                }
                // Below: the builds in numbers, or the way's steps.
                Rectangle {
                    id: numbersBox
                    readonly property real most: Math.max(170, Math.min(236, parent.height * 0.36))
                    width: parent.width
                    visible: compareStore.layers.length > 0
                    height: visible ? (compareStore.folded ? 28 : Math.min(most, numbers.implicitHeight + 38)) : 0
                    color: Theme.card()
                    Rectangle { width: parent.width; height: 1; color: Theme.divider }
                    Header { x: 12; y: 8; text: "COMPARED WITH YOUR BUILD" }
                    TextButton { anchors.right: parent.right; anchors.rightMargin: 8; y: 4; text: compareStore.folded ? "Show" : "Hide"; height: 20; pixelSize: 10; pad: 8; onClicked: compareStore.setFolded(!compareStore.folded) }
                    TextButton { anchors.right: parent.right; anchors.rightMargin: 66; y: 4; text: "Skills and gear"; height: 20; pixelSize: 10; pad: 8; onClicked: win.store.tab = "compare" }
                    Flickable {
                        id: numbersFlick
                        visible: !compareStore.folded
                        x: 12; y: 30
                        width: parent.width - 24
                        height: parent.height - 34
                        contentHeight: numbers.implicitHeight
                        clip: true
                        interactive: false
                        boundsBehavior: Flickable.StopAtBounds
                        CompareNumbers { id: numbers; width: numbersFlick.width; store: win.store; compare: compareStore }
                    }
                    WheelScroll { anchors.fill: numbersFlick; flick: numbersFlick; step: 60 }
                    ScrollMark { flick: numbersFlick }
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
                            // The way to another build, step by step.
                            Column {
                                id: wayList
                                readonly property var way: compareStore.way
                                width: parent.width
                                visible: !!way
                                spacing: 5
                                topPadding: 6
                                Header { text: "MY WAY THERE" }
                                Text {
                                    width: parent.width
                                    wrapMode: Text.WordWrap
                                    textFormat: Text.StyledText
                                    text: {
                                        const w = wayList.way
                                        if (!w) return ""
                                        let n = 0
                                        for (let i = 0; i < w.steps.length; i++) n += w.steps[i].ids.length
                                        return n === 0 ? "You have every point of it already." : "<font color='#5ee6ff'><b>Take " + n + "</b></font> along the numbers" + (w.give.length > 0 ? ", <font color='#ff6b5e'><b>give back " + w.give.length + "</b></font> (red crosses)" : "") + ". Your build has " + win.build.points + " of " + win.build.allowed + " points."
                                            + (w.far > 0 ? " " + w.far + " more hang on nothing of yours (another ascendancy or class)." : "")
                                    }
                                    color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12
                                }
                                ChangeFlow { width: parent.width; visible: !!compareStore.wayEnd; lead: "At the end:"; list: compareStore.wayEnd ? win.store.changes(compareStore.wayEnd.delta, 6) : [] }
                                Repeater {
                                    model: wayList.way ? wayList.way.steps : []
                                    delegate: Rectangle {
                                        id: wayStep
                                        required property var modelData
                                        readonly property var end: treeView.byId[modelData.end]
                                        readonly property bool now: compareStore.wayAt === modelData.n
                                        width: wayList.width
                                        height: 28
                                        color: now ? Qt.rgba(1, 1, 1, 0.1) : wayArea.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
                                        Rectangle {
                                            x: 3
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 20; height: 20; radius: 10
                                            color: wayStep.now ? "#ffffff" : "#5ee6ff"
                                            Text { anchors.centerIn: parent; text: String(wayStep.modelData.n); color: "#05070a"; font.family: Theme.body; font.pixelSize: 11; font.weight: Font.Bold }
                                        }
                                        Text {
                                            x: 30
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width - 30 - wayCost.implicitWidth - 12
                                            elide: Text.ElideRight
                                            textFormat: Text.StyledText
                                            text: (wayStep.end ? wayStep.end.name : "") + (wayStep.modelData.set > 0 ? "  <font color='" + win.setTints[wayStep.modelData.set - 1] + "'><b>" + win.setNames[wayStep.modelData.set - 1] + "</b></font>" : "")
                                            color: Theme.text(); font.family: Theme.body; font.pixelSize: 12
                                        }
                                        Text { id: wayCost; anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: wayStep.modelData.ids.length + (wayStep.modelData.ids.length === 1 ? " pt" : " pts"); color: Theme.muted(); font.family: Theme.body; font.pixelSize: 11 }
                                        PressArea {
                                            id: wayArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: { compareStore.wayAt = wayStep.now ? 0 : wayStep.modelData.n; if (!wayStep.now) return; treeView.goToAll(wayStep.modelData.ids) }
                                            Accessible.role: Accessible.Button
                                            Accessible.name: "Show step " + wayStep.modelData.n
                                        }
                                    }
                                }
                                Rectangle { width: parent.width; height: 1; color: Theme.divider }
                            }
                            // The pinned points: what each needs and brings.
                            Header { visible: !!win.store && win.store.pins.length > 0; topPadding: 6; text: "PINNED POINTS" }
                            Repeater {
                                model: win.store ? win.store.pins : []
                                delegate: Rectangle {
                                    id: pin
                                    required property int modelData
                                    readonly property var node: treeView.byId[modelData]
                                    readonly property var info: win.store.pinInfo[modelData] || null
                                    width: sideColumn.width
                                    height: pinText.implicitHeight + 12
                                    color: pinArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Theme.card()
                                    Rectangle { width: 3; height: parent.height; color: "#8b5bd6" }
                                    PressArea { id: pinArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: treeView.goTo(pin.modelData); Accessible.role: Accessible.Button; Accessible.name: "Show " + (pin.node ? pin.node.name : "the point") }
                                    Column {
                                        id: pinText
                                        x: 11; y: 6
                                        width: parent.width - 48
                                        spacing: 2
                                        Text { width: parent.width; wrapMode: Text.WordWrap; text: pin.node ? win.nodeName(pin.node) : ""; color: Theme.text(); font.family: Theme.body; font.pixelSize: 13; font.weight: Font.DemiBold }
                                        Text {
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            text: !pin.info ? "" : pin.info.alloc ? "You have it. Without it:" : pin.info.reach === false ? "No way to it from your tree." : pin.info.points + (pin.info.points === 1 ? " point away. " : " points away. ") + (win.store.changes(pin.info.delta, 1).length > 0 ? "With them:" : "No change in your numbers.")
                                            color: Theme.muted(); font.family: Theme.body; font.pixelSize: 12
                                        }
                                        ChangeFlow { width: parent.width; visible: !!pin.info && pin.info.reach !== false; lead: ""; list: pin.info ? win.store.changes(pin.info.delta, 4) : [] }
                                        TextButton {
                                            visible: !!pin.info && !pin.info.alloc && pin.info.reach !== false && win.store.treeTool === "spend"
                                            text: "Take it" + (win.store && win.store.treeSet > 0 ? " for set " + win.setNames[win.store.treeSet - 1] : "")
                                            height: 24; pixelSize: 11; pad: 9
                                            onClicked: win.store.take(pin.modelData)
                                        }
                                    }
                                    TextButton { anchors.right: parent.right; anchors.rightMargin: 5; y: 5; text: "×"; width: 26; height: 26; pad: 0; onClicked: win.store.togglePin(pin.modelData); Accessible.name: "Take the pin off" }
                                }
                            }
                            TextButton { visible: !!win.store && win.store.pins.length > 1; text: "Take all pins off"; height: 24; pixelSize: 11; pad: 9; onClicked: win.store.keepPins([]) }
                            Header { topPadding: win.store && win.store.pins.length > 0 ? 10 : 0; text: "HOW THE TREE IS DRAWN" }
                            TreeLook { width: parent.width }
                            // Search: what matches lights up in the tree.
                            Item {
                                width: parent.width
                                height: 26
                                Header { anchors.bottom: parent.bottom; text: "SEARCH THE TREE" }
                                Text {
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    visible: !!win.store && win.store.treeSearch.trim().length > 1
                                    text: win.store ? win.store.treeFound.length + " found" : ""
                                    color: win.store && win.store.treeFound.length > 0 ? Theme.text() : Theme.red
                                    font.family: Theme.body
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }
                            }
                            Item {
                                width: parent.width
                                height: 30
                                FindField {
                                    id: treeFind
                                    width: parent.width - (clearFind.visible ? clearFind.width + 6 : 0)
                                    placeholder: "cold damage, energy shield…"
                                    // Set once, not bound: typing would break a binding.
                                    Component.onCompleted: text = win.store ? win.store.treeSearch : ""
                                    onEdited: (t) => { win.store.treeFoundAt = -1; win.store.treeSearch = t }
                                    onAccepted: win.nextFound()
                                }
                                TextButton {
                                    id: clearFind
                                    anchors.right: parent.right
                                    visible: treeFind.text.length > 0
                                    text: "×"; width: 30; height: 30; pad: 0
                                    onClicked: { treeFind.text = ""; win.store.treeSearch = ""; win.store.treeFoundAt = -1 }
                                    Accessible.name: "Clear the search"
                                }
                            }
                            Repeater {
                                model: win.store ? win.store.treeFound.slice(0, 8) : []
                                delegate: Item {
                                    id: hit
                                    required property var modelData
                                    width: sideColumn.width
                                    height: hitText.implicitHeight + 8
                                    Rectangle {
                                        anchors.fill: parent
                                        color: hitArea.containsMouse || (win.store && win.store.treeFoundAt === hit.modelData.id) ? Qt.rgba(1, 1, 1, 0.07) : "transparent"
                                    }
                                    Column {
                                        id: hitText
                                        x: 6
                                        y: 4
                                        width: parent.width - 12
                                        Text {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            text: hit.modelData.name + (hit.modelData.taken ? "  ·  yours" : "")
                                            color: hit.modelData.taken ? "#fbe9a9" : Theme.text()
                                            font.family: Theme.body
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }
                                        Text {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                            visible: text.length > 0
                                            text: hit.modelData.sd.join(" · ").replace(/\n/g, " ")
                                            color: Theme.muted()
                                            font.family: Theme.body
                                            font.pixelSize: 11
                                        }
                                    }
                                    PressArea {
                                        id: hitArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.showFound(hit.modelData.id)
                                        Accessible.role: Accessible.Button
                                        Accessible.name: "Show " + hit.modelData.name
                                    }
                                }
                            }
                            Text {
                                width: parent.width
                                visible: !!win.store && win.store.treeFound.length > 0
                                wrapMode: Text.WordWrap
                                text: (win.store && win.store.treeFound.length > 8 ? "and " + (win.store.treeFound.length - 8) + " more, all ringed in white. " : "Ringed in white. ") + "Enter goes to the next one."
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 11
                            }
                            // Other builds' trees over this one.
                            Header { topPadding: 10; visible: compareStore.tabs.length > 1; text: "LAY OTHER BUILDS OVER IT" }
                            Repeater {
                                model: compareStore.tabs.filter(function (t) { return !t.open })
                                delegate: Item {
                                    id: over
                                    required property var modelData
                                    readonly property var laid: { for (let i = 0; i < compareStore.layers.length; i++) if (compareStore.layers[i].file === modelData.file) return compareStore.layers[i]; return null }
                                    readonly property var n: laid ? compareStore.counts(laid) : null
                                    width: sideColumn.width
                                    height: overText.implicitHeight + 6
                                    Rectangle {
                                        y: 4
                                        width: 16; height: 16
                                        color: "transparent"
                                        border.width: 2
                                        border.color: over.modelData.tint || "#6a6772"
                                        Rectangle { visible: !!over.modelData.tint; anchors.centerIn: parent; width: 8; height: 8; color: over.modelData.tint || "transparent" }
                                    }
                                    Column {
                                        id: overText
                                        x: 26; y: 3
                                        width: parent.width - 26
                                        Text { width: parent.width; elide: Text.ElideRight; text: over.modelData.name; color: over.modelData.tint || Theme.textSoft(); font.family: Theme.body; font.pixelSize: 13; font.weight: over.modelData.tint ? Font.DemiBold : Font.Normal }
                                        Text { visible: !!over.n; width: parent.width; wrapMode: Text.WordWrap; text: over.n ? over.n.both + " the same · " + over.n.mine + " only here · " + over.n.theirs + " only there" : ""; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 11 }
                                    }
                                    PressArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: compareStore.toggle(over.modelData.file); Accessible.role: Accessible.CheckBox; Accessible.checked: !!over.modelData.tint; Accessible.name: over.modelData.name }
                                }
                            }
                            Flow {
                                width: parent.width
                                spacing: 6
                                visible: compareStore.layers.length > 0
                                Repeater {
                                    model: [["all", "All"], ["same", "The same"], ["mine", "Only here"], ["theirs", "Only there"]]
                                    delegate: Chip {
                                        required property var modelData
                                        text: modelData[1]
                                        on: compareStore.focus === modelData[0]
                                        onClicked: compareStore.focus = modelData[0]
                                    }
                                }
                            }
                            // What the lines mean, each drawn.
                            Column {
                                width: parent.width
                                visible: compareStore.layers.length > 0 && !compareStore.wayFile
                                topPadding: 4
                                spacing: 5
                                Repeater {
                                    model: [["#fbe9a9", "", "", "Your way, alone or with others"], [compareStore.layers.length > 0 ? compareStore.layers[0].tint : "", "", "", "Only that build goes here"],
                                        [compareStore.layers.length > 0 ? compareStore.layers[0].tint : "", win.setTints[0], "", "… only with weapon set I"], [compareStore.layers.length > 0 ? compareStore.layers[0].tint : "", win.setTints[1], "", "… only with weapon set II"]]
                                        .concat(compareStore.layers.length > 1 ? [[compareStore.layers[0].tint, "", compareStore.layers[1].tint, "Striped: both of them, not you"]] : [])
                                    delegate: Row {
                                        id: legend
                                        required property var modelData
                                        spacing: 9
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 30; height: legend.modelData[1] ? 8 : 5
                                            color: legend.modelData[0] || "transparent"
                                            clip: true
                                            Row { visible: legend.modelData[2] !== ""; x: 6; spacing: 6; Repeater { model: 2; delegate: Rectangle { width: 6; height: 5; color: legend.modelData[2] || "transparent" } } }
                                            Rectangle { visible: legend.modelData[1] !== ""; anchors.centerIn: parent; width: parent.width; height: 3; color: legend.modelData[1] || "transparent" }
                                        }
                                        Text { width: sideColumn.width - 39; elide: Text.ElideRight; text: legend.modelData[3]; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12 }
                                    }
                                }
                            }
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

                            Header { topPadding: 8; text: "WHAT SHOULD I TAKE NEXT?" }
                            Text {
                                width: parent.width
                                wrapMode: Text.WordWrap
                                text: "Pick what you want more of. The planner tries every free point and numbers the best ones in the tree in violet. Pick it again to switch it off."
                                color: Theme.muted()
                                font.family: Theme.body
                                font.pixelSize: 11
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
                                        onClicked: if (win.store && win.build) win.store.heat(on ? "" : modelData[0])
                                    }
                                }
                            }
                            Flow {
                                width: parent.width
                                spacing: 6
                                visible: !!win.store && win.store.heatStat.length > 0
                                Repeater {
                                    model: [[10, "Up to 10 points away"], [0, "Whole tree"]]
                                    delegate: Chip {
                                        required property var modelData
                                        text: modelData[1]
                                        on: !!win.store && win.store.heatDepth === modelData[0]
                                        onClicked: if (win.store && win.build && !on) { win.store.heatDepth = modelData[0]; win.store.heat(win.store.heatStat) }
                                    }
                                }
                            }
                            Text {
                                width: parent.width
                                visible: !!win.store && win.store.heatStat.length > 0 && !win.store.power && win.store.heatBusy
                                text: "Working it out… " + (win.store && !win.store.heatAgain ? Math.round(win.store.heatDone) + "%" : "")
                                color: Theme.accentLight()
                                font.family: Theme.body
                                font.pixelSize: 13
                                font.weight: Font.Medium
                            }

                            Header { topPadding: 8; text: "BEST FOR " + (win.store && win.store.power ? win.heatName(win.store.heatStat).toUpperCase() : "") + " PER POINT"; visible: win.bestNext.length > 0 }
                            Repeater {
                                model: win.bestNext
                                delegate: Item {
                                    required property var modelData
                                    required property int index
                                    width: sideColumn.width
                                    height: 22
                                    PressArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: treeView.goTo(modelData.id); Accessible.role: Accessible.Button; Accessible.name: "Show " + modelData.name }
                                    Rectangle {
                                        id: rankDot
                                        width: 18; height: 18; radius: 9
                                        color: "#7a2fc0"
                                        Text { anchors.centerIn: parent; text: index + 1; color: "#ffffff"; font.family: Theme.body; font.pixelSize: 10; font.weight: Font.Bold }
                                    }
                                    Text {
                                        anchors.left: rankDot.right
                                        anchors.leftMargin: 7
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
                                text: win.inoculated && win.store && win.store.heatStat === "Life" ? "Chaos Inoculation keeps your Life at 1, so no point raises it."
                                    : "No free point" + (win.store && win.store.heatDepth > 0 ? " within 10 steps" : "") + " raises " + win.heatName(win.store ? win.store.heatStat : "") + "."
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
                            visible: text !== ""
                            text: win.follow ? win.follow.updateNote : ""
                            color: win.follow && win.follow.updateFailed ? Theme.red : Theme.textSoft()
                            font.family: Theme.body
                            font.pixelSize: 12
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            visible: !!win.store && !!win.store.builds && win.store.builds.builds.length > 0
                            text: "A build can keep its page on Mobalytics or poe.ninja: copy the page's address and press \u201cLink its page\u201d. \u201cUpdate from its page\u201d opens it in the browser: copy the Path of Building code there, click back into the planner, and it offers to update that build with one click. \u201cOpen its page\u201d only opens it."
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
                                readonly property bool naming: win.renaming === modelData.file
                                readonly property string role: win.follow ? win.follow.roleOf(modelData.file) : ""
                                readonly property string page: win.follow ? win.follow.pageOf(modelData.file) : ""
                                width: buildColumn.width
                                height: (naming ? 84 : 46) + 30
                                color: current ? Theme.tint(0.07) : (rowMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : Theme.card())
                                border.color: Theme.divider
                                Rectangle { visible: row.current; width: 2; height: parent.height; color: Theme.accent() }
                                Column {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    anchors.right: changed.left
                                    anchors.rightMargin: 12
                                    y: 7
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
                                        text: (row.role === "mine" ? "My character · " : row.role === "follow" ? "The build I follow · " : "")
                                            + (row.modelData.ascendancy || row.modelData.class || "Build") + (row.modelData.level > 0 ? " · level " + row.modelData.level : "") + (row.modelData.folder ? " · " + row.modelData.folder : "")
                                            + (row.page !== "" ? " · page: " + row.page.replace(/^https:\/\/(www\.)?/, "") : "")
                                        color: Theme.muted()
                                        font.family: Theme.body
                                        font.pixelSize: 11
                                    }
                                }
                                Text {
                                    id: changed
                                    anchors.right: renameButton.left
                                    anchors.rightMargin: 14
                                    y: 16
                                    text: win.when(row.modelData.changed)
                                    color: Theme.dim()
                                    font.family: Theme.body
                                    font.pixelSize: 11
                                }
                                PressArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { win.deleting = ""; win.store.loadFile(row.modelData.file, true) }
                                }
                                TextButton {
                                    id: renameButton
                                    anchors.right: removeButton.left
                                    anchors.rightMargin: 6
                                    y: 11
                                    text: row.naming ? "Cancel" : "Rename"
                                    height: 24
                                    pixelSize: 11
                                    pad: 10
                                    onClicked: { win.deleting = ""; win.renaming = row.naming ? "" : row.modelData.file }
                                    Accessible.name: text + " " + row.modelData.name
                                }
                                // The build's own page (MN, 2026-12-24): open it to copy
                                // its code for an update, or only open it.
                                Row {
                                    x: 12; y: 42
                                    spacing: 6
                                    TextButton {
                                        visible: row.page !== ""
                                        text: win.follow && win.follow.awaiting && win.follow.awaiting.file === row.modelData.file ? "Waiting for the copied code…" : "Update from its page"
                                        height: 24; pixelSize: 11; pad: 10
                                        onClicked: win.follow.openToUpdate(nativeWindow, row.modelData.file)
                                        Accessible.name: "Update " + row.modelData.name + ": open its page, copy its code there"
                                    }
                                    TextButton {
                                        visible: row.page !== ""
                                        text: "Open its page ↗"
                                        height: 24; pixelSize: 11; pad: 10
                                        onClicked: win.follow.openPage(row.modelData.file)
                                        Accessible.name: "Open the page of " + row.modelData.name
                                    }
                                    TextButton {
                                        property string why: ""
                                        text: row.page !== "" ? "Change page" : "Link its page (copy the address first)"
                                        height: 24; pixelSize: 11; pad: 10
                                        onClicked: { why = win.follow.linkPage(nativeWindow, row.modelData.file); if (why) win.store.error = why }
                                    }
                                }
                                Loader {
                                    x: 12; y: 47 + 30
                                    width: parent.width - 24
                                    active: row.naming
                                    sourceComponent: Row {
                                        spacing: 6
                                        FindField {
                                            id: newName
                                            width: 300
                                            most: 80
                                            placeholder: "New name"
                                            Component.onCompleted: { text = row.modelData.name; begin() }
                                            onAccepted: save.clicked()
                                        }
                                        TextButton {
                                            id: save
                                            text: "Save the name"
                                            height: 30
                                            pixelSize: 11
                                            onClicked: { win.renaming = ""; win.store.rename(row.modelData.file, newName.text) }
                                        }
                                    }
                                }
                                // Asked twice: a build that is gone is gone.
                                TextButton {
                                    id: removeButton
                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    y: 11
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

                        Header { topPadding: 14; bottomPadding: 2; text: "TAKE IN A CODE" }
                        Row {
                            spacing: 8
                            Rectangle {
                                width: 180
                                height: 30
                                color: "transparent"
                                border.color: nameIn.activeFocus ? Theme.accent() : Theme.edge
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
                                border.color: codeIn.activeFocus ? Theme.accent() : Theme.edge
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
                                text: win.store && win.store.busy ? "Loading" : "Add as a new build"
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
                        }
                        Flow {
                            width: parent.width
                            spacing: 8
                            // The own character's newer state: in its place.
                            TextButton {
                                visible: win.ownFile !== "" && !!win.store && !win.store.busy
                                text: "Update my character (" + compareStore.nameOf(win.ownFile) + ") with this code"
                                height: 30
                                pixelSize: 12
                                onClicked: {
                                    if (codeIn.text.trim() === "") codeIn.paste()
                                    if (codeIn.text.trim() === "") return
                                    win.store.renew(codeIn.text, win.ownFile)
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
                            text: "A code comes from Path of Building (Import/Export Build, Generate, Copy) or from a build site. Paste it into the field (Ctrl+V). \"Update my character\" puts it in the place of your character (same name, your answers and settings stay), \"Add as a new build\" keeps it beside."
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
