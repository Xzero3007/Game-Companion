import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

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
    onMathChanged: if (math && store && store.demo.indexOf("math-tags") >= 0) tagsLater.restart()
    Timer { id: tagsLater; interval: 400; onTriggered: left.contentY = Math.max(0, Math.min(gearHead.y, left.contentHeight - left.height)) }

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
    // A mod's tag as the game names it: lit when a worn Affinity counts it.
    component TagChip: Rectangle {
        id: chip
        property string text
        property bool lit: false
        width: chipText.implicitWidth + 8
        height: chipText.implicitHeight + 2
        color: lit ? Qt.rgba(0.88, 0.65, 0.15, 0.18) : Qt.rgba(1, 1, 1, 0.05)
        border.width: 1
        border.color: lit ? Theme.accent() : "#55525c"
        Text {
            id: chipText
            anchors.centerIn: parent
            text: chip.text
            color: chip.lit ? Theme.accentLight() : Theme.dim()
            font.family: Theme.body
            font.pixelSize: 10
        }
    }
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
    Flickable {
        id: left
        visible: !!page.math
        x: 16
        y: 10
        width: 500
        height: parent.height - 20
        contentHeight: leftColumn.implicitHeight + 16
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: leftColumn
            width: left.width - 10
            spacing: 8

            Head { text: "AFFINITIES" }
            Say {
                visible: !!page.math && page.math.affinities.length === 0
                text: "No worn jewel grants an Affinity. An Affinity gives one bonus for each equipped item that has at least one mod with its tag; each item counts once, however many such mods it has."
            }
            Repeater {
                model: page.math ? page.math.affinities : []
                delegate: Column {
                    id: aff
                    required property var modelData
                    width: leftColumn.width
                    spacing: 4
                    Item { width: 1; height: 2 }
                    Row {
                        spacing: 8
                        Text {
                            text: aff.modelData.name
                            color: Theme.text()
                            font.family: Theme.body
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                        }
                        Tag { anchors.verticalCenter: parent.verticalCenter; text: aff.modelData.tag.toUpperCase() + " TAG"; tint: Theme.accent() }
                    }
                    Say {
                        text: aff.modelData.count + " of " + aff.modelData.need + " items have a mod with the " + aff.modelData.tag + " tag"
                            + (aff.modelData.count >= aff.modelData.need
                                ? (aff.modelData.spare > 0 ? ": every step is on, with " + aff.modelData.spare + " to spare." : ": every step is on, none to spare.")
                                : ": " + (aff.modelData.need - aff.modelData.count) + " more for every step.")
                            + "  From " + aff.modelData.jewel + "."
                        color: aff.modelData.count >= aff.modelData.need ? Theme.accentLight() : Theme.muted()
                    }
                    // The steps: on in gold, the rest grey; a step Path of
                    // Building has no rule for is said so.
                    Repeater {
                        model: aff.modelData.steps
                        delegate: Row {
                            id: step
                            required property var modelData
                            spacing: 8
                            width: aff.width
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
                                width: aff.width - 24
                                wrapMode: Text.WordWrap
                                text: step.modelData.text + (step.modelData.counted ? "" : "  (not in the planner's numbers)")
                                color: step.modelData.active ? Theme.text() : Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 12
                            }
                        }
                    }
                    Item { width: 1; height: 2 }
                    Small { visible: aff.modelData.by.length > 0; text: "COUNTED" }
                    Repeater {
                        model: aff.modelData.by
                        delegate: Column {
                            id: counted
                            required property var modelData
                            width: aff.width
                            Piece { entry: counted.modelData }
                            Text {
                                width: parent.width
                                leftPadding: 12
                                wrapMode: Text.WordWrap
                                text: "by \u201c" + counted.modelData.line + "\u201d" + (counted.modelData.loses ? "  ·  without it a step goes" : "")
                                color: Theme.accentLight()
                                font.family: Theme.body
                                font.pixelSize: 11
                            }
                        }
                    }
                    Small { visible: aff.modelData.without.length > 0; topPadding: 2; text: "NOT COUNTED: NO MOD WITH THE " + aff.modelData.tag.toUpperCase() + " TAG" }
                    Say {
                        visible: aff.modelData.without.length > 0
                        text: aff.modelData.without.map(function (w) { return w.label + " " + w.name }).join(", ")
                        color: Theme.dim()
                    }
                    Small { visible: aff.modelData.unknown.length > 0; topPadding: 2; text: "TAGS NOT KNOWN"; color: Theme.red }
                    Say {
                        visible: aff.modelData.unknown.length > 0
                        text: aff.modelData.unknown.map(function (u) { return u.label + " " + u.name }).join(", ") + ": a mod the planner's data does not know. Copy the item with Ctrl+Alt+C in the game: the game writes the tags into that copy."
                    }
                    Small { visible: aff.modelData.other.length > 0; topPadding: 2; text: "IN ANOTHER WEAPON SET" }
                    Say {
                        visible: aff.modelData.other.length > 0
                        text: aff.modelData.other.map(function (o) { return o.label + " " + o.name + " (\u201c" + o.line + "\u201d)" }).join(", ")
                            + " would count too, but only the held weapon set is counted here. Whether the game counts the other set is not confirmed: hold set I, note a Cold skill's level, swap and look again."
                    }
                    Rectangle { width: aff.width; height: 1; color: Theme.divider }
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
            Say { text: "The tags the game counts for Affinities and catalysts. Most come from the game's mod data; the gold ones are counted by your Affinities. A line without tags has none." }
            Repeater {
                model: page.math ? page.math.pieces.concat(page.math.jewels) : []
                delegate: Column {
                    id: piece
                    required property var modelData
                    width: leftColumn.width
                    spacing: 3
                    Item { width: 1; height: 3 }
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
                    Repeater {
                        model: piece.modelData.lines.filter(function (l) { return l.kind === "implicit" || l.kind === "explicit" })
                        delegate: Flow {
                            id: line
                            required property var modelData
                            width: piece.width
                            leftPadding: 10
                            spacing: 4
                            Text {
                                text: line.modelData.text
                                color: line.modelData.kind === "implicit" ? Theme.muted() : "#9a9af0"
                                font.family: Theme.body
                                font.pixelSize: 12
                            }
                            Repeater {
                                model: line.modelData.tags
                                delegate: TagChip { required property var modelData; text: modelData; lit: !!page.countedTags[modelData] }
                            }
                            Text {
                                visible: line.modelData.from === "none" && line.modelData.text.indexOf("Grants Skill:") !== 0
                                text: "tags not known"
                                color: Theme.red
                                font.family: Theme.body
                                font.pixelSize: 10
                            }
                        }
                    }
                }
            }
        }
    }
    WheelScroll { anchors.fill: left; flick: left; step: 90 }

    Rectangle { visible: !!page.math; x: 530; y: 10; width: 1; height: parent.height - 20; color: Theme.divider }

    // ------------------------------------------------- right: catalysts
    Flickable {
        id: right
        visible: !!page.math
        x: 546
        y: 10
        width: parent.width - 546 - 12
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
                        MouseArea { id: pickMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.pickedKey = pick.modelData.key }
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
                            Tag { anchors.verticalCenter: parent.verticalCenter; text: opt.modelData.kind.toUpperCase(); tint: Theme.dim() }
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
