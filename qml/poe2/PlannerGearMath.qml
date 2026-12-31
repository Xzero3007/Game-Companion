import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme
import "tags.js" as Tags

// The planner's GEAR MATH tab (MN, 2026-12-27: "wo siehst du denn die cold
// tags? bau mir auch einen rechner für so außergewöhnliche dinge ein"; "ich
// brauche eine übersicht welche catalysten was bringen und es muss dann
// anhand von einem gescannten ring oder amulet das durchrechnen"). What the
// game counts but does not show: left, a jewel's Affinities (which pieces
// count, by which mod, which steps are on), other counts of items, and the
// tags at every mod of the worn gear; right, what each catalyst does to a
// ring, an amulet or a jewel (the copied one first), and the overview of all
// catalysts. Path of Building computes every number (src/pob_gear.lua).
Item {
    id: page
    property var store: null
    readonly property var math: store ? store.gearMath : null
    readonly property var copied: math ? math.copied || null : null

    // The game's own colours for an item's rarity.
    readonly property var rarityTint: ({ normal: "#c8c8c8", magic: "#8888ff", rare: "#ffff77", unique: "#af6025" })
    /// The tags the worn jewels' Affinities count, lit in the gear list.
    readonly property var countedTags: {
        const out = {}
        const list = math && math.affinities ? math.affinities : []
        for (let i = 0; i < list.length; i++) out[list[i].tag] = true
        return out
    }
    /// The pieces whose catalysts can be shown: the copied one first.
    readonly property var catalystPieces: {
        const out = []
        if (copied && copied.catalysts) out.push({ key: "copied", label: "COPIED", name: copied.name, rarity: copied.rarity, catalysts: copied.catalysts, fits: copied.fits || [] })
        const list = math && math.pieces ? math.pieces : []
        for (let i = 0; i < list.length; i++) if (list[i].catalysts) out.push({ key: list[i].slot, label: list[i].label.toUpperCase(), name: list[i].name, rarity: list[i].rarity, catalysts: list[i].catalysts })
        const jewels = math && math.jewels ? math.jewels : []
        for (let i = 0; i < jewels.length; i++) if (jewels[i].catalysts) out.push({ key: jewels[i].slot, label: "JEWEL", name: jewels[i].name, rarity: jewels[i].rarity, catalysts: jewels[i].catalysts })
        return out
    }
    property string pickedKey: ""
    readonly property var picked: {
        const list = catalystPieces
        for (let i = 0; i < list.length; i++) if (list[i].key === pickedKey) return list[i]
        return list.length ? list[0] : null
    }
    // A new copy shows its catalysts at once.
    onCopiedChanged: if (copied && copied.catalysts && !(store && store.demo.indexOf("math-amulet") >= 0)) pickedKey = "copied"
    property bool showOverview: !!store && store.demo.indexOf("math-overview") >= 0
    // GC_DEMO=planner-math,math-tags: the gear's tags in view; math-amulet:
    // the amulet's catalysts.
    Component.onCompleted: if (store && store.demo.indexOf("math-amulet") >= 0) pickedKey = "Amulet"
    onMathChanged: if (math && store && (store.demo.indexOf("math-tags") >= 0 || store.demo.indexOf("math-grid") >= 0)) tagsLater.restart()
    // math-grid: the tags on the gear, piece by piece.
    Timer { id: tagsLater; interval: 400; onTriggered: left.contentY = Math.max(0, Math.min((page.store.demo.indexOf("math-grid") >= 0 ? gridHead.y : gearHead.y), left.contentHeight - left.height)) }

    /// What a catalyst brings the build, as short texts.
    function gains(d) { return d && store ? store.changes(d, 3) : [] }
    /// A catalyst's options, the best first: what it raises for the build,
    /// then how many lines it raises; those that change nothing apart.
    function ranked(cat) {
        if (!cat) return { some: [], none: [] }
        const some = [], none = []
        cat.options.forEach(function (o) { if (o.changes.length > 0 || o.current) some.push(o); else none.push(o) })
        const worth = function (o) {
            const d = o.delta || (o.bySlot && o.bySlot.length ? o.bySlot[0].delta : null)
            return d ? (d.dps || 0) / Math.max(1, store && store.build ? store.build.dps : 1) * 100 + (d.TotalEHP || 0) / 1000 : 0
        }
        some.sort(function (a, b) { return worth(b) - worth(a) || b.raised - a.raised })
        return { some: some, none: none }
    }
    /// A line before and after: "39 → 46% increased Cold Damage", the new
    /// numbers in gold (red when they fall); two different lines whole.
    function change(from, to, up) {
        const num = /-?\d+(?:\.\d+)?/g
        const tint = up ? Theme.accentLight() : Theme.red
        if (from.replace(num, "#") !== to.replace(num, "#")) return from + "  \u2192  <font color='" + tint + "'>" + to + "</font>"
        const was = from.match(num) || []
        let i = 0
        return to.replace(num, function (n) {
            const old = was[i++]
            return old === n ? n : old + " \u2192 <font color='" + tint + "'>" + n + "</font>"
        })
    }
    function price(name) {
        const p = store ? store.catalystPrice(name) : -1
        return p < 0 ? "" : p >= 10 ? Math.round(p) + " ex each" : (Math.round(p * 10) / 10) + " ex each"
    }

    component Head: Text { color: Theme.text(); font.family: Theme.display; font.pixelSize: 13; font.weight: Font.Bold; font.letterSpacing: 2; bottomPadding: 2; style: Theme.textStyle(); styleColor: Theme.shadow }
    component Small: Text { color: Theme.muted(); font.family: Theme.display; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1.5 }
    component Say: Text { width: parent ? parent.width : 0; wrapMode: Text.WordWrap; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 12 }
    // A piece of gear by its slot: "Ring 1 · Sorrow Knuckle".
    component Piece: Text {
        property var entry: null
        width: parent ? parent.width : 0
        wrapMode: Text.WordWrap
        textFormat: Text.StyledText
        text: !entry ? "" : "<font color='" + Theme.dim() + "'>" + entry.label + "</font>  " + entry.name
        color: Theme.textSoft()
        font.family: Theme.body
        font.pixelSize: 12
    }

    Text {
        anchors.centerIn: parent
        visible: !page.math
        text: page.store && page.store.gearMathBusy ? "Counting your gear…" : "No build open."
        color: Theme.muted()
        font.family: Theme.body
        font.pixelSize: 13
    }

    // ------------------------------------------------ left: counts and tags
    // MN, 2026-12-27: "links muss eine aufschlüsselung an tags und dem
    // jeweiligen gear geben ... die übersicht die mir sagt das ich 7 cold
    // tags habe worauf die sind und was ich austauschen kann und wo ich
    // aufpassen muss". Each Affinity first (an empty one folded), then every
    // tag on the gear piece by piece, then the gear's lines.
    readonly property int leftWidth: Math.max(470, Math.round((width - 60) * 0.56))
    /// A slot as a short column head.
    function shortSlot(s) {
        const names = { "Weapon 1": "Wpn", "Weapon 2": "Off", "Weapon 1 Swap": "Wpn II", "Weapon 2 Swap": "Off II", "Helmet": "Helm", "Body Armour": "Body", "Gloves": "Glove", "Boots": "Boot", "Amulet": "Amu", "Ring 1": "R1", "Ring 2": "R2", "Ring 3": "R3", "Belt": "Belt" }
        return names[s] || s
    }
    property var openSteps: ({})

    Flickable {
        id: left
        visible: !!page.math
        x: 16
        y: 10
        width: page.leftWidth
        height: parent.height - 20
        contentHeight: leftColumn.implicitHeight + 16
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: leftColumn
            width: left.width - 12
            spacing: 10

            Head { text: "AFFINITIES" }
            Say {
                visible: !!page.math && page.math.affinities.length === 0
                text: "No worn jewel grants an Affinity. An Affinity gives one bonus for each equipped item that has at least one mod with its tag; each item counts once, however many such mods it has."
            }
            Repeater {
                model: page.math ? page.math.affinities : []
                delegate: Rectangle {
                    id: affCard
                    required property var modelData
                    readonly property var aff: modelData
                    readonly property bool empty: aff.count === 0
                    readonly property bool open: !empty || !!page.openSteps[aff.name]
                    readonly property bool tight: aff.count <= aff.need
                    readonly property var unsure: aff.unsure || []
                    width: leftColumn.width
                    height: aff2.implicitHeight + 20
                    color: Theme.card()
                    border.color: empty ? Theme.divider : Qt.rgba(0.88, 0.65, 0.15, 0.45)
                    Column {
                        id: aff2
                        x: 12
                        y: 10
                        width: parent.width - 24
                        spacing: 6
                        Item {
                            width: parent.width
                            height: Math.max(affName.implicitHeight, stepsButton.height)
                            Row {
                                spacing: 8
                                anchors.verticalCenter: parent.verticalCenter
                                Text {
                                    id: affName
                                    text: affCard.aff.name
                                    color: affCard.empty ? Theme.textSoft() : Theme.text()
                                    font.family: Theme.body
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }
                                ModTag { anchors.verticalCenter: parent.verticalCenter; text: affCard.aff.tag; lit: !affCard.empty }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: affCard.aff.count + " of " + affCard.aff.need
                                    color: affCard.aff.count >= affCard.aff.need ? Theme.accentLight() : affCard.empty ? Theme.dim() : Theme.textSoft()
                                    font.family: Theme.display
                                    font.pixelSize: 14
                                    font.weight: Font.Bold
                                }
                            }
                            TextButton {
                                id: stepsButton
                                visible: affCard.empty
                                anchors.right: parent.right
                                text: affCard.open ? "Hide steps" : "Show steps"
                                height: 22; pixelSize: 10; pad: 8
                                onClicked: { const o = Object.assign({}, page.openSteps); o[affCard.aff.name] = !o[affCard.aff.name]; page.openSteps = o }
                            }
                        }
                        Say {
                            text: (affCard.empty
                                    ? "No worn piece has a mod with the " + affCard.aff.tag + " tag: no step is on. " + affCard.aff.need + " pieces with such a mod turn on every step."
                                    : affCard.aff.count >= affCard.aff.need
                                    ? (affCard.aff.spare > 0 ? "Every step is on, with " + affCard.aff.spare + " to spare: " + (affCard.aff.spare > 1 ? "any " + affCard.aff.spare + " of the pieces below may go, not more." : "any ONE of the pieces below may go, not two.") : "Every step is on, none to spare: every piece below must keep a " + affCard.aff.tag + " mod.")
                                    : (affCard.aff.need - affCard.aff.count === 1 ? "1 more piece with a " + affCard.aff.tag + " mod turns on every step." : (affCard.aff.need - affCard.aff.count) + " more pieces with a " + affCard.aff.tag + " mod turn on every step."))
                                + "  From " + affCard.aff.jewel + "."
                            color: affCard.aff.count >= affCard.aff.need ? Theme.accentLight() : Theme.muted()
                        }
                        // The steps: on in gold, the rest grey.
                        Repeater {
                            model: affCard.open ? affCard.aff.steps : []
                            delegate: Row {
                                id: step
                                required property var modelData
                                spacing: 8
                                width: aff2.width
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 16; height: 16
                                    color: step.modelData.active ? Theme.accent() : "transparent"
                                    border.width: 1
                                    border.color: step.modelData.active ? Theme.accent() : "#5a5862"
                                    Text {
                                        anchors.centerIn: parent
                                        text: step.modelData.n
                                        color: step.modelData.active ? "#121116" : Theme.dim()
                                        font.family: Theme.display
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                    }
                                }
                                Text {
                                    width: aff2.width - 24
                                    wrapMode: Text.WordWrap
                                    text: step.modelData.text + (step.modelData.counted ? "" : "  (not in the planner's numbers)")
                                    color: step.modelData.active ? Theme.text() : Theme.dim()
                                    font.family: Theme.body
                                    font.pixelSize: 12
                                }
                            }
                        }
                        // The pieces that count: what to keep, where to take care.
                        Small { visible: affCard.aff.by.length > 0; topPadding: 4; text: "YOUR " + affCard.aff.by.length + " PIECES WITH A " + affCard.aff.tag.toUpperCase() + " MOD" }
                        Column {
                            visible: affCard.aff.by.length > 0
                            width: aff2.width
                            Repeater {
                                model: affCard.aff.by
                                delegate: Item {
                                    id: counted
                                    required property var modelData
                                    required property int index
                                    readonly property int many: (modelData.lines || []).length
                                    width: aff2.width
                                    height: countedCol.implicitHeight + 10
                                    Rectangle { visible: counted.index > 0; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.07) }
                                    Column {
                                        id: countedCol
                                        y: 5
                                        width: parent.width
                                        spacing: 2
                                        Item {
                                            width: parent.width
                                            height: pieceName.implicitHeight
                                            Piece { id: pieceName; width: parent.width - careTag.width - 8; entry: counted.modelData }
                                            Tag {
                                                id: careTag
                                                anchors.right: parent.right
                                                text: affCard.tight ? "KEEP " + affCard.aff.tag.toUpperCase() : "COUNTS"
                                                tint: affCard.tight ? Theme.red : Theme.accent()
                                            }
                                        }
                                        Repeater {
                                            model: counted.modelData.lines || [counted.modelData.line]
                                            delegate: Text {
                                                required property var modelData
                                                width: countedCol.width
                                                leftPadding: 12
                                                wrapMode: Text.WordWrap
                                                text: "\u2022 " + modelData
                                                color: Tags.tint(affCard.aff.tag)
                                                font.family: Theme.body
                                                font.pixelSize: 12
                                            }
                                        }
                                        Text {
                                            width: countedCol.width
                                            leftPadding: 12
                                            wrapMode: Text.WordWrap
                                            text: (affCard.tight ? "Swap it only for a piece that has a " + affCard.aff.tag + " mod, or a step goes. " : (affCard.aff.spare > 1 ? "Counts for a step. Up to " + affCard.aff.spare + " of these pieces may go; each one beyond that costs a step. " : "Counts for a step. This one may go only if all the others stay. "))
                                                + (counted.many > 1 ? counted.many + " of its lines carry " + affCard.aff.tag + ": crafting one away still leaves it counted."
                                                   : "Only this one line carries " + affCard.aff.tag + ": take care when crafting it away.")
                                            color: Theme.muted()
                                            font.family: Theme.body
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }
                        }
                        Small { visible: affCard.aff.without.length > 0 && !affCard.empty; topPadding: 4; text: "FREE TO SWAP FOR THIS AFFINITY" }
                        Say {
                            visible: affCard.aff.without.length > 0 && !affCard.empty
                            text: affCard.aff.without.map(function (w) { return w.label + " " + w.name }).join(", ")
                                + ": no " + affCard.aff.tag + " mod, so swapping " + (affCard.aff.without.length > 1 ? "them" : "it") + " changes nothing here."
                                + (affCard.tight && affCard.aff.count >= affCard.aff.need ? " A new piece with a " + affCard.aff.tag + " mod in such a slot would give you one to spare." : "")
                            color: Theme.textSoft()
                        }
                        // A line that may or may not carry the tag: not counted, and
                        // not called free either (cornerstone 28e: nothing guessed
                        // gets a sure word).
                        Small { visible: affCard.unsure.length > 0; topPadding: 2; text: "NOT CERTAIN"; color: Theme.red }
                        Say {
                            visible: affCard.unsure.length > 0
                            text: affCard.unsure.map(function (u) { return u.label + " " + u.name + " (\u201c" + u.line + "\u201d)" }).join(", ")
                                + ": the same words are written by a mod with the " + affCard.aff.tag + " tag and by one without it, and the item's text does not say which this is. Not counted here. To be sure, copy the item with Ctrl+Alt+C in the game (that copy names each mod's tags), or take the piece off in the game and watch whether a step goes out."
                        }
                        Small { visible: affCard.aff.unknown.length > 0; topPadding: 2; text: "TAGS NOT KNOWN"; color: Theme.red }
                        Say {
                            visible: affCard.aff.unknown.length > 0
                            text: affCard.aff.unknown.map(function (u) { return u.label + " " + u.name }).join(", ") + ": a mod the planner's data does not know. Copy the item with Ctrl+Alt+C in the game: the game writes the tags into that copy."
                        }
                        Small { visible: affCard.aff.other.length > 0; topPadding: 2; text: "IN ANOTHER WEAPON SET" }
                        Say {
                            visible: affCard.aff.other.length > 0
                            text: affCard.aff.other.map(function (o) { return o.label + " " + o.name + " (\u201c" + o.line + "\u201d)" }).join(", ")
                                + " would count too, but only the held weapon set is counted here. Whether the game counts the other set is not confirmed: hold set I, note a Cold skill's level, swap and look again."
                        }
                    }
                }
            }

            // Every tag on the gear, piece by piece.
            Head { id: gridHead; topPadding: 6; text: "TAGS ON YOUR GEAR" }
            Say { text: "Which worn piece (held weapon set) has at least one mod with each tag; a number says how many of its lines do. The Affinities count pieces, not lines." }
            Item {
                id: grid
                readonly property var table: page.math && page.math.tagTable
                    ? { slots: page.math.tagTable.slots, tags: page.math.tagTable.tags.filter(function (t) { return Tags.shown(t.tag) }) }
                    : { slots: [], tags: [] }
                readonly property int nameWidth: 128
                readonly property int cell: Math.max(26, Math.min(56, Math.floor((leftColumn.width - nameWidth - 44) / Math.max(1, table.slots.length))))
                width: leftColumn.width
                height: gridCol.implicitHeight
                Column {
                    id: gridCol
                    width: parent.width
                    Row {
                        height: 20
                        Item { width: grid.nameWidth + 44; height: 1 }
                        Repeater {
                            model: grid.table.slots
                            delegate: Text {
                                required property var modelData
                                width: grid.cell
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: page.shortSlot(modelData.slot).toUpperCase()
                                color: Theme.dim()
                                font.family: Theme.display
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                font.letterSpacing: 1
                            }
                        }
                    }
                    Repeater {
                        model: grid.table.tags
                        delegate: Item {
                            id: tagRow
                            required property var modelData
                            required property int index
                            readonly property var at: {
                                const o = {}
                                for (let i = 0; i < modelData.pieces.length; i++) o[modelData.pieces[i].slot] = modelData.pieces[i].lines.length
                                return o
                            }
                            readonly property color tint: Tags.tint(modelData.tag)
                            width: grid.width
                            height: 24
                            Rectangle { anchors.fill: parent; color: tagRow.index % 2 ? Qt.rgba(1, 1, 1, 0.025) : "transparent" }
                            Rectangle { visible: !!tagRow.modelData.affinity; width: 2; height: parent.height; color: Theme.accent() }
                            ModTag { x: 6; anchors.verticalCenter: parent.verticalCenter; text: tagRow.modelData.tag; lit: !!tagRow.modelData.affinity }
                            Text {
                                x: grid.nameWidth
                                width: 40
                                anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: Text.AlignRight
                                text: tagRow.modelData.affinity ? tagRow.modelData.count + "/" + tagRow.modelData.need : String(tagRow.modelData.count)
                                color: tagRow.modelData.affinity ? (tagRow.modelData.count >= tagRow.modelData.need ? Theme.accentLight() : Theme.text()) : Theme.muted()
                                font.family: Theme.display
                                font.pixelSize: 12
                                font.weight: Font.Bold
                            }
                            Row {
                                x: grid.nameWidth + 44
                                anchors.verticalCenter: parent.verticalCenter
                                Repeater {
                                    model: grid.table.slots
                                    delegate: Item {
                                        required property var modelData
                                        readonly property int n: tagRow.at[modelData.slot] || 0
                                        width: grid.cell
                                        height: 16
                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 18; height: 14
                                            visible: parent.n > 0
                                            color: Qt.rgba(tagRow.tint.r, tagRow.tint.g, tagRow.tint.b, 0.7)
                                            Text {
                                                anchors.centerIn: parent
                                                visible: parent.parent.n > 1
                                                text: parent.parent.n
                                                color: "#121116"
                                                font.family: Theme.display
                                                font.pixelSize: 10
                                                font.weight: Font.Bold
                                            }
                                        }
                                        Rectangle { anchors.centerIn: parent; visible: parent.n === 0; width: 4; height: 1; color: Theme.dim() }
                                    }
                                }
                            }
                            Accessible.role: Accessible.Row
                            Accessible.name: tagRow.modelData.tag + ": " + tagRow.modelData.pieces.map(function (p) { return p.label }).join(", ")
                        }
                    }
                }
            }

            // Other counts of items that the build's own lines use.
            Head { visible: !!page.math && page.math.counts.length > 0; topPadding: 6; text: "OTHER COUNTS" }
            Repeater {
                model: page.math ? page.math.counts : []
                delegate: Column {
                    id: cnt
                    required property var modelData
                    width: leftColumn.width
                    Text {
                        text: cnt.modelData.count + " " + cnt.modelData.what
                        color: Theme.text()
                        font.family: Theme.body
                        font.pixelSize: 13
                    }
                    Say { text: "Used by " + cnt.modelData.from.join(", ") + (cnt.modelData.items.length ? ". Counted: " + cnt.modelData.items.map(function (i) { return i.label }).join(", ") + "." : ".") }
                }
            }

            Head { id: gearHead; topPadding: 6; text: "YOUR GEAR, MOD BY MOD" }
            Say { text: "Each line with its tier (T1 is the best that can roll on that base) and its roll range, and the tags the game counts for Affinities and catalysts; lit tags are counted by your Affinities. A gold bracket joins the lines of one mod. A line with NO TIER has none, and the reason stands under it." }
            Repeater {
                model: page.math ? page.math.pieces.concat(page.math.jewels) : []
                delegate: Rectangle {
                    id: piece
                    required property var modelData
                    width: leftColumn.width
                    height: pieceCol.implicitHeight + 16
                    color: Theme.card()
                    border.color: Theme.divider
                    Column {
                        id: pieceCol
                        x: 10
                        y: 8
                        width: parent.width - 20
                        spacing: 4
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            textFormat: Text.StyledText
                            text: "<font color='" + Theme.dim() + "'>" + piece.modelData.label + "</font>  <font color='" + (page.rarityTint[piece.modelData.rarity] || "#ffffff") + "'>" + piece.modelData.name + "</font>"
                                + (piece.modelData.corrupted ? "  <font color='" + Theme.red + "'>corrupted</font>" : "")
                            font.family: Theme.body
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        ModLines {
                            width: parent.width
                            lines: piece.modelData.lines.filter(function (l) { return l.kind === "implicit" || l.kind === "explicit" })
                            countedTags: page.countedTags
                        }
                        Text {
                            visible: piece.modelData.lines.some(function (l) { return l.from === "none" && (l.kind === "implicit" || l.kind === "explicit") && l.text.indexOf("Grants ") !== 0 })
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: "A line without tags: the planner's data does not know its mod. Ctrl+Alt+C in the game copies the tags with the item."
                            color: Theme.red
                            font.family: Theme.body
                            font.pixelSize: 10
                        }
                    }
                }
            }
        }
    }
    WheelScroll { anchors.fill: left; flick: left; step: 90 }

    Rectangle { visible: !!page.math; x: left.x + left.width + 14; y: 10; width: 1; height: parent.height - 20; color: Theme.divider }

    // ------------------------------------------------- right: catalysts
    Flickable {
        id: right
        visible: !!page.math
        x: left.x + left.width + 30
        y: 10
        width: parent.width - x - 12
        height: parent.height - 20
        contentHeight: rightColumn.implicitHeight + 16
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: rightColumn
            width: right.width - 10
            spacing: 8

            Row {
                width: parent.width
                Head { text: "CATALYSTS"; width: parent.width - overviewButton.width }
                TextButton {
                    id: overviewButton
                    text: page.showOverview ? "Back" : "All catalysts"
                    height: 22; pixelSize: 10; pad: 8
                    onClicked: page.showOverview = !page.showOverview
                }
            }
            Say {
                visible: !page.showOverview && page.catalystPieces.length === 0
                text: "Catalysts add quality to a ring, an amulet or a jewel that raises its mods with one tag. Copy a ring or an amulet in the game (Ctrl+Alt+C) while this shows, worn or not, to see what each catalyst does to it."
            }
            Say {
                visible: !!page.math && !!page.math.copiedError && !page.copied
                text: "The last copy is no item the planner can read."
                color: Theme.red
            }
            // The pieces to choose from.
            Flow {
                visible: !page.showOverview && page.catalystPieces.length > 0
                width: parent.width
                spacing: 12
                Repeater {
                    model: page.catalystPieces
                    delegate: Item {
                        id: pick
                        required property var modelData
                        readonly property bool current: !!page.picked && page.picked.key === modelData.key
                        width: pickLabel.implicitWidth
                        height: 24
                        Text {
                            id: pickLabel
                            anchors.verticalCenter: parent.verticalCenter
                            text: pick.modelData.label
                            color: pick.current ? Theme.accent() : (pickMouse.containsMouse ? Theme.text() : Theme.muted())
                            font.family: Theme.display
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            font.letterSpacing: 1.5
                        }
                        Rectangle { visible: pick.current; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.accent() }
                        PressArea { id: pickMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.pickedKey = pick.modelData.key }
                    }
                }
            }
            // The picked piece: what its quality does now, then each catalyst.
            Column {
                id: chosen
                visible: !page.showOverview && !!page.picked
                width: parent.width
                spacing: 6
                readonly property var cat: page.picked ? page.picked.catalysts : null
                readonly property var options: page.ranked(cat)
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: page.picked ? page.picked.name : ""
                    color: page.picked ? (page.rarityTint[page.picked.rarity] || Theme.text()) : Theme.text()
                    font.family: Theme.body
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
                Say {
                    readonly property var c: chosen.cat
                    text: !c ? "" : !c.current || c.quality <= 0
                        ? "No catalyst quality yet. Up to " + c.max + "% quality: each catalyst below is counted at " + c.max + "%."
                        : c.currentKind + " quality " + c.quality + "% (" + c.current + ")" + (c.raised.length === 0
                            ? ": it raises nothing on this item, because no mod here has the " + c.currentKind + " tag."
                            : " raises: " + c.raised.join(", ") + ".")
                            + (c.max !== 20 ? " Up to " + c.max + "% here." : "")
                    color: chosen.cat && chosen.cat.current && chosen.cat.raised.length === 0 ? Theme.red : Theme.muted()
                }
                Repeater {
                    model: chosen.options.some
                    delegate: Column {
                        id: opt
                        required property var modelData
                        width: chosen.width
                        spacing: 2
                        Item { width: 1; height: 3 }
                        Row {
                            spacing: 8
                            Text {
                                text: opt.modelData.name
                                color: opt.modelData.raised > 0 ? Theme.text() : Theme.muted()
                                font.family: Theme.body
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                            ModTag { anchors.verticalCenter: parent.verticalCenter; text: opt.modelData.kind }
                            Tag { visible: !!opt.modelData.current; anchors.verticalCenter: parent.verticalCenter; text: "ON IT NOW"; tint: Theme.accent() }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: page.price(opt.modelData.name)
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 11
                            }
                        }
                        Repeater {
                            model: opt.modelData.changes
                            delegate: Text {
                                required property var modelData
                                width: opt.width
                                leftPadding: 10
                                wrapMode: Text.WordWrap
                                textFormat: Text.StyledText
                                text: page.change(modelData.from, modelData.to, modelData.up)
                                color: Theme.muted()
                                font.family: Theme.body
                                font.pixelSize: 12
                            }
                        }
                        Text {
                            visible: !!opt.modelData.current && opt.modelData.changes.length === 0
                            leftPadding: 10
                            text: "as it is now"
                            color: Theme.dim()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }
                        // For the build: worn there, or where the copied item fits.
                        Flow {
                            visible: !!opt.modelData.delta
                            width: opt.width
                            leftPadding: 10
                            spacing: 8
                            Text { text: "your build:"; color: Theme.dim(); font.family: Theme.body; font.pixelSize: 11 }
                            Repeater {
                                model: page.gains(opt.modelData.delta)
                                delegate: Text { required property var modelData; text: modelData.text; color: modelData.up ? Theme.accentLight() : Theme.red; font.family: Theme.body; font.pixelSize: 11; font.weight: Font.Medium }
                            }
                            Text { visible: page.gains(opt.modelData.delta).length === 0; text: "no change"; color: Theme.dim(); font.family: Theme.body; font.pixelSize: 11 }
                        }
                        Repeater {
                            model: opt.modelData.bySlot || []
                            delegate: Flow {
                                id: slotGain
                                required property var modelData
                                width: opt.width
                                leftPadding: 10
                                spacing: 8
                                Text { text: "worn as " + slotGain.modelData.label + ":"; color: Theme.dim(); font.family: Theme.body; font.pixelSize: 11 }
                                Repeater {
                                    model: page.gains(slotGain.modelData.delta)
                                    delegate: Text { required property var modelData; text: modelData.text; color: modelData.up ? Theme.accentLight() : Theme.red; font.family: Theme.body; font.pixelSize: 11; font.weight: Font.Medium }
                                }
                                Text { visible: page.gains(slotGain.modelData.delta).length === 0; text: "no change"; color: Theme.dim(); font.family: Theme.body; font.pixelSize: 11 }
                            }
                        }
                    }
                }
                Say {
                    visible: chosen.options.none.length > 0
                    topPadding: 4
                    text: "Raise nothing here: " + chosen.options.none.map(function (o) { return o.name.replace(" Catalyst", "") }).join(", ") + "."
                    color: Theme.dim()
                }
                // What the copied item changes in the Affinities where it fits.
                Repeater {
                    model: page.picked && page.picked.key === "copied" ? page.picked.fits : []
                    delegate: Say {
                        required property var modelData
                        readonly property var changed: modelData.affinities.filter(function (a) { return a.after !== a.before })
                        visible: modelData.affinities.length > 0
                        text: "Worn as " + modelData.label + " in place of " + modelData.worn + ": "
                            + (changed.length === 0 ? "your Affinities stay as they are."
                               : changed.map(function (a) { return a.name + " " + a.before + " \u2192 " + a.after + (a.steps < 0 ? " (" + (-a.steps) + " step" + (a.steps < -1 ? "s" : "") + " fewer)" : a.steps > 0 ? " (" + a.steps + " more)" : "") }).join(", ") + ".")
                            + modelData.affinities.filter(function (a) { return a.unsure }).map(function (a) { return " Not certain for " + a.name + ": a line of this item may carry the " + a.tag + " tag or not; it is not counted." }).join("")
                        color: changed.some(function (a) { return a.steps < 0 }) ? Theme.red : Theme.muted()
                    }
                }
            }
            // The overview: every catalyst and what it raises.
            Column {
                visible: page.showOverview
                width: parent.width
                spacing: 5
                Say { text: "A catalyst adds quality to a ring or an amulet (a \u201cRefined\u201d one to a jewel) and replaces any other quality there. The quality raises every mod with its tag by that much: 20% makes 40% increased Cold Damage 48%. A mod without the tag gains nothing. Up to 20% quality, more where a mod raises the maximum." }
                Repeater {
                    model: page.store && page.store.catalystList ? page.store.catalystList : []
                    delegate: Column {
                        id: over
                        required property var modelData
                        width: parent.width
                        Item {
                            width: parent.width
                            height: overName.implicitHeight
                            Text {
                                id: overName
                                text: over.modelData.name
                                color: Theme.text()
                                font.family: Theme.body
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                            Text {
                                anchors.right: parent.right
                                text: page.price(over.modelData.name)
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 11
                            }
                        }
                        Text {
                            width: parent.width
                            leftPadding: 10
                            wrapMode: Text.WordWrap
                            text: "raises mods tagged " + over.modelData.tags.join(", ") + "  ·  jewels: " + over.modelData.jewel
                            color: Theme.muted()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }
                        Text {
                            readonly property var opt: page.picked ? page.picked.catalysts.options.filter(function (o) { return o.n === over.modelData.n })[0] : null
                            visible: !!opt
                            width: parent.width
                            leftPadding: 10
                            wrapMode: Text.WordWrap
                            text: !opt ? "" : "on " + page.picked.name + ": " + (opt.current ? "on it now" : opt.raised === 0 ? "raises nothing" : "raises " + opt.raised + (opt.raised === 1 ? " line" : " lines"))
                            color: opt && opt.raised > 0 ? Theme.accentLight() : Theme.dim()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }
                    }
                }
                Say { text: "Prices: poe.ninja's exchange, when it is switched on (Settings \u2192 Plugins \u2192 PoE 2)."; color: Theme.dim() }
            }
        }
    }
    WheelScroll { anchors.fill: right; flick: right; step: 90 }
}
