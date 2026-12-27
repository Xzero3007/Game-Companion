import QtQuick
import ".."
import "../theme.js" as Theme
import "tags.js" as Tags
import "craftkit.js" as CK

// The mods the checked item's base can have (MN, 2026-12-20: neither the
// game nor the trade site narrows them down): prefixes or suffixes, the
// pool's own first, then what only an essence, an Abyssal Lord's bone or
// a Bloodvial gives. A row adds its mod to the search as a must-have
// (MUST) or into "at least N of these" (ONE OF), with the lowest value of
// a good tier the item level reaches; the value can be changed after.
Column {
    id: picker
    /// The price store (`possible`, `want`).
    property var store: null
    property string side: store && (store.demo.indexOf("coldtag") >= 0 || store.demo.indexOf("sfx") >= 0) ? "s" : store && store.demo.indexOf("bothsides") >= 0 ? "b" : "p"
    readonly property var pool: store ? store.possible : null
    spacing: 0

    // The tier a row starts from: two under the best the item level
    // reaches (a value many listings have), never past the lowest.
    function startTier(g) {
        const i = Math.min(g.tiers.length - 1, g.top - 1 + 2)
        return g.tiers[Math.max(0, i)]
    }
    /// Where a mod comes from, as in the crafting helper's MOD POOL (MN,
    /// 2026-12-27: the same filter row, sections and frames here): rolls,
    /// essence (blue), desecration (green), Bloodmark (red).
    readonly property string source: store ? store.onlySource : ""
    function noteOf(g) {
        if (g.lord) return "only by desecration · " + g.lord
        if (g.blood) return "only by Bloodvial and the Reforging Bench · " + g.blood
        if (g.alloy && g.alloy.length > 0) return "only from " + g.alloy[g.alloy.length - 1].name
        if (g.ess && g.ess.length > 0) return (g.only ? "only from " : "also from ") + g.ess[g.ess.length - 1].name
        return ""
    }
    /// The sources of the list: the crafting kit's, then a Vaal Orb's
    /// implicits (no prefix or suffix) and what the trade site has no
    /// filter for (MN, 2026-12-27: nothing may be missing from the list).
    readonly property var sources: CK.SOURCES.concat([
        { key: "corr", label: "CORRUPTION", color: String(Theme.purple) },
        { key: "other", label: "OTHER", color: "#77747f" }
    ])
    /// The one tag the list is narrowed to ("" = every mod): kept in the
    /// store, so it stays while the list is closed and opened.
    readonly property string only: store ? store.onlyTag : ""
    /// The implicits a Vaal Orb may give this base, with their trade numbers.
    readonly property var corruptions: {
        const data = store && store.craft ? store.craft.data : null
        if (!pool || !data || !data.corrupted) return []
        const list = CK.corruptionsOf(data, pool.base)
        const out = []
        for (let i = 0; i < list.length; i++) {
            let h = []
            for (let j = 0; j < data.corrupted.length && h.length === 0; j++) if (data.corrupted[j].g === list[i].group && String(data.corrupted[j].x) === String(list[i].lines)) h = data.corrupted[j].h || []
            out.push({ group: { key: "corr:" + list[i].group, t: "", corr: true, tiers: [1], top: 1 }, tier: { tier: 1, lines: list[i].lines, h: h } })
        }
        return out
    }
    /// The chosen side's mods (both sides with "b"), each with its source.
    readonly property var sided: {
        if (!pool) return []
        const out = []
        for (let i = 0; i < pool.groups.length; i++) {
            const g = pool.groups[i]
            if ((side !== "b" && g.t !== side) || g.tiers.length === 0) continue
            const tier = startTier(g)
            const tags = g.tags.filter(Tags.shown)
            if (only !== "" && tags.indexOf(only) < 0) continue
            const dead = !tier.h || tier.h.length === 0
            const where = side === "b" ? (g.t === "p" ? "Prefix" : "Suffix") : ""
            const note = noteOf(g)
            out.push({ group: g, tier: tier, tags: tags, src: dead ? "other" : CK.sourceOf(g), dead: dead, of: g.tiers.length,
                note: [where, note, dead ? "the trade site has no filter for it" : ""].filter(function (x) { return x !== "" }).join(" · ") })
        }
        if (only === "") for (let c = 0; c < corruptions.length; c++) {
            const r = corruptions[c]
            const dead = r.tier.h.length === 0
            out.push({ group: r.group, tier: r.tier, tags: [], src: "corr", dead: dead, of: 0, note: "implicit a Vaal Orb may give; it corrupts the item" + (dead ? " · the trade site has no filter for it" : "") })
        }
        return out
    }
    function sourceCount(key) { let n = 0; for (let i = 0; i < sided.length; i++) if (sided[i].src === key) n++; return n }
    /// The list in sections by source, each with its heading:
    /// { head, color } or { group, tier, tags, frame, note, dead, of }.
    readonly property var rows: {
        const out = []
        for (let k = 0; k < sources.length; k++) {
            const src = sources[k]
            if (source !== "" && source !== src.key) continue
            const list = sided.filter(function (r) { return r.src === src.key })
            if (list.length === 0) continue
            out.push({ head: src.label + "  " + list.length, color: src.key === "roll" ? Theme.textSoft() : src.color })
            for (let j = 0; j < list.length; j++) out.push({ head: "", group: list[j].group, tier: list[j].tier, tags: list[j].tags, note: list[j].note, dead: list[j].dead, of: list[j].of, frame: src.key === "roll" || src.key === "other" ? "" : src.color })
        }
        return out
    }
    readonly property int shownMods: rows.filter(function (r) { return r.head === "" }).length
    /// Every tag a mod of this base has (both sides), most common first.
    readonly property var tags: {
        if (!pool) return []
        const count = {}
        for (let i = 0; i < pool.groups.length; i++) {
            const g = pool.groups[i]
            if (g.tiers.length === 0) continue
            for (let k = 0; k < g.tags.length; k++) if (Tags.shown(g.tags[k])) count[g.tags[k]] = (count[g.tags[k]] || 0) + 1
        }
        return Object.keys(count).sort(function (a, b) { return count[b] - count[a] || (a < b ? -1 : 1) })
    }
    /// How many mods of the other side have the chosen tag.
    readonly property int otherSide: {
        if (!pool || only === "") return 0
        let n = 0
        for (let i = 0; i < pool.groups.length; i++) {
            const g = pool.groups[i]
            if (side !== "b" && g.t !== side && g.tiers.length > 0 && g.tags.indexOf(only) >= 0) n++
        }
        return n
    }

    // Prefixes or suffixes, and beside them where the mods come from
    // (only that source shows), as in the crafting helper's MOD POOL.
    Flow {
        width: parent.width
        spacing: 5
        topPadding: 3
        bottomPadding: 6
        Chip { text: "Prefixes"; on: picker.side === "p"; onClicked: picker.side = "p" }
        Chip { text: "Suffixes"; on: picker.side === "s"; onClicked: picker.side = "s" }
        Chip { text: "Both"; on: picker.side === "b"; onClicked: picker.side = "b" }
        Item { width: 10; height: 24; Rectangle { anchors.centerIn: parent; width: 1; height: 18; color: Theme.divider } }
        Chip { text: "All"; on: picker.source === ""; onClicked: picker.store.onlySource = "" }
        Repeater {
            model: picker.sources
            delegate: Item {
                required property var modelData
                readonly property int count: picker.sourceCount(modelData.key)
                visible: count > 0 || picker.source === modelData.key
                width: srcChip.width; height: srcChip.height
                Chip {
                    id: srcChip
                    text: "      " + modelData.label + "  " + parent.count
                    on: picker.source === modelData.key
                    onClicked: picker.store.onlySource = picker.source === modelData.key ? "" : modelData.key
                }
                Rectangle { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; color: modelData.color }
            }
        }
    }
    // The tags: a click shows only the mods with that tag (for a piece
    // that must keep a tag an Affinity counts).
    Flow {
        width: parent.width
        spacing: 4
        topPadding: 2
        bottomPadding: 6
        visible: picker.tags.length > 0
        Text {
            height: 17
            verticalAlignment: Text.AlignVCenter
            text: "ONLY WITH TAG"
            color: Theme.muted()
            font.family: Theme.display; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1.2
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
        Repeater {
            model: picker.tags
            delegate: ModTag {
                required property string modelData
                text: modelData
                lit: picker.only === modelData
                opacity: picker.only === "" || lit ? 1 : 0.55
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -2
                    cursorShape: Qt.PointingHandCursor
                    onClicked: picker.store.onlyTag = parent.lit ? "" : parent.modelData
                }
                Accessible.role: Accessible.Button
                Accessible.name: "Only mods with the " + Tags.label(modelData) + " tag"
            }
        }
    }
    Text {
        width: parent.width
        visible: picker.only !== ""
        bottomPadding: 4
        wrapMode: Text.WordWrap
        text: (picker.shownMods === 0 ? "No " + (picker.side === "p" ? "prefix" : picker.side === "s" ? "suffix" : "mod") + " of this base has the " + Tags.label(picker.only) + " tag" : picker.shownMods + (picker.side === "p" ? (picker.shownMods === 1 ? " prefix" : " prefixes") : picker.side === "s" ? (picker.shownMods === 1 ? " suffix" : " suffixes") : (picker.shownMods === 1 ? " mod" : " mods")) + " with the " + Tags.label(picker.only) + " tag")
            + (picker.otherSide > 0 ? "; " + picker.otherSide + " more under " + (picker.side === "p" ? "Suffixes" : "Prefixes") : "") + ". Click the tag again for every mod."
        color: Theme.dim()
        font.family: Theme.body
        font.pixelSize: 11
        style: Theme.textStyle(); styleColor: Theme.shadow
    }
    Repeater {
        model: picker.rows
        delegate: Column {
            id: entry
            required property var modelData
            width: picker.width
            Item {
                width: parent.width
                height: entry.modelData.head !== "" ? 26 : 0
                visible: entry.modelData.head !== ""
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: entry.modelData.head !== "" ? entry.modelData.color : "transparent"; opacity: 0.5 }
                Text {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    text: entry.modelData.head
                    color: entry.modelData.head !== "" ? entry.modelData.color : Theme.dim()
                    font.family: Theme.display
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.letterSpacing: 1.2
                    style: Theme.textStyle(); styleColor: Theme.shadow
                }
            }
            Item {
                width: parent.width
                visible: entry.modelData.head === ""
                height: visible ? Math.max(30, lineBox.implicitHeight + 12) : 0
                // The source's frame round the line.
                Rectangle {
                    readonly property color tone: entry.modelData.frame ? entry.modelData.frame : "transparent"
                    anchors.fill: parent
                    anchors.topMargin: 2; anchors.bottomMargin: 2
                    visible: !!entry.modelData.frame
                    color: Qt.rgba(tone.r, tone.g, tone.b, 0.08)
                    border.color: Qt.rgba(tone.r, tone.g, tone.b, 0.75)
                }
                Column {
                    id: lineBox
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.right: buttons.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: entry.modelData.head === "" ? entry.modelData.tier.lines.join(" · ") : ""
                        color: entry.modelData.dead ? Theme.dim() : Theme.textSoft()
                        font.family: Theme.body
                        font.pixelSize: 12
                        style: Theme.textStyle(); styleColor: Theme.shadow
                    }
                    Text {
                        width: parent.width
                        visible: !!entry.modelData.note
                        elide: Text.ElideRight
                        text: entry.modelData.note || ""
                        color: Theme.dim()
                        font.family: Theme.body
                        font.pixelSize: 11
                        style: Theme.textStyle(); styleColor: Theme.shadow
                    }
                    Flow {
                        width: parent.width
                        spacing: 3
                        visible: entry.modelData.head === "" && entry.modelData.tags.length > 0
                        Repeater {
                            model: entry.modelData.head === "" ? entry.modelData.tags : []
                            delegate: ModTag { required property string modelData; text: modelData; lit: picker.only === modelData }
                        }
                    }
                }
                Row {
                    id: buttons
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData.head === "" && entry.modelData.of > 0 ? "T" + entry.modelData.tier.tier + " of " + entry.modelData.of : ""
                        color: Theme.dim()
                        font.family: Theme.body
                        font.pixelSize: 10
                        style: Theme.textStyle(); styleColor: Theme.shadow
                    }
                    Chip { visible: !entry.modelData.dead; text: "Must"; onClicked: picker.store.want(entry.modelData.group, entry.modelData.tier, false) }
                    Chip { visible: !entry.modelData.dead; text: "One of"; onClicked: picker.store.want(entry.modelData.group, entry.modelData.tier, true) }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
            }
        }
    }
}
