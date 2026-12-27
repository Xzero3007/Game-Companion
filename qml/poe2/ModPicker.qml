import QtQuick
import ".."
import "../theme.js" as Theme
import "tags.js" as Tags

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
    property string side: store && store.demo.indexOf("coldtag") >= 0 ? "s" : "p"
    readonly property var pool: store ? store.possible : null
    spacing: 0

    // The tier a row starts from: two under the best the item level
    // reaches (a value many listings have), never past the lowest.
    function startTier(g) {
        const i = Math.min(g.tiers.length - 1, g.top - 1 + 2)
        return g.tiers[Math.max(0, i)]
    }
    function sectionOf(g) { return g.blood ? "BLOODMARKS · " + g.blood.toUpperCase() : g.lord ? "ABYSS · " + g.lord.toUpperCase() : g.only ? "ESSENCE ONLY" : "" }
    /// The one tag the list is narrowed to ("" = every mod): kept in the
    /// store, so it stays while the list is closed and opened.
    readonly property string only: store ? store.onlyTag : ""
    readonly property var rows: {
        if (!pool) return []
        const out = []
        let last = null
        for (let i = 0; i < pool.groups.length; i++) {
            const g = pool.groups[i]
            if (g.t !== side || g.tiers.length === 0) continue
            const tier = startTier(g)
            if (!tier.h || tier.h.length === 0) continue
            const tags = g.tags.filter(Tags.shown)
            if (only !== "" && tags.indexOf(only) < 0) continue
            const section = sectionOf(g)
            out.push({ group: g, tier: tier, tags: tags, head: section !== last && section !== "" ? section : "" })
            last = section
        }
        return out
    }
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
            if (g.t !== side && g.tiers.length > 0 && g.tags.indexOf(only) >= 0) n++
        }
        return n
    }

    Row {
        height: 30
        spacing: 6
        Chip { anchors.verticalCenter: parent.verticalCenter; text: "Prefixes"; on: picker.side === "p"; onClicked: picker.side = "p" }
        Chip { anchors.verticalCenter: parent.verticalCenter; text: "Suffixes"; on: picker.side === "s"; onClicked: picker.side = "s" }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: picker.pool ? "possible on " + picker.pool.base : ""
            color: Theme.dim()
            font.family: Theme.body
            font.pixelSize: 11
            style: Theme.textStyle(); styleColor: Theme.shadow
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
        text: (picker.rows.length === 0 ? "No " + (picker.side === "p" ? "prefix" : "suffix") + " of this base has the " + Tags.label(picker.only) + " tag" : picker.rows.length + (picker.side === "p" ? (picker.rows.length === 1 ? " prefix" : " prefixes") : (picker.rows.length === 1 ? " suffix" : " suffixes")) + " with the " + Tags.label(picker.only) + " tag")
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
                height: entry.modelData.head !== "" ? 24 : 0
                visible: entry.modelData.head !== ""
                Text {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 3
                    text: entry.modelData.head
                    color: Theme.dim()
                    font.family: Theme.display
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 1.2
                    style: Theme.textStyle(); styleColor: Theme.shadow
                }
            }
            Item {
                width: parent.width
                height: Math.max(28, lineBox.implicitHeight + 8)
                Column {
                    id: lineBox
                    anchors.left: parent.left
                    anchors.leftMargin: 2
                    anchors.right: buttons.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: entry.modelData.tier.lines.join(" · ")
                        color: Theme.textSoft()
                        font.family: Theme.body
                        font.pixelSize: 12
                        style: Theme.textStyle(); styleColor: Theme.shadow
                    }
                    Flow {
                        width: parent.width
                        spacing: 3
                        visible: entry.modelData.tags.length > 0
                        Repeater {
                            model: entry.modelData.tags
                            delegate: ModTag { required property string modelData; text: modelData; lit: picker.only === modelData }
                        }
                    }
                }
                Row {
                    id: buttons
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "T" + entry.modelData.tier.tier + " of " + entry.modelData.group.tiers.length
                        color: Theme.dim()
                        font.family: Theme.body
                        font.pixelSize: 10
                        style: Theme.textStyle(); styleColor: Theme.shadow
                    }
                    Chip { text: "Must"; onClicked: picker.store.want(entry.modelData.group, entry.modelData.tier, false) }
                    Chip { text: "One of"; onClicked: picker.store.want(entry.modelData.group, entry.modelData.tier, true) }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
            }
        }
    }
}
