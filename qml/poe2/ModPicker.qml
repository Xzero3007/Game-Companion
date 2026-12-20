import QtQuick
import ".."
import "../theme.js" as Theme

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
    property string side: "p"
    readonly property var pool: store ? store.possible : null
    spacing: 0

    // The tier a row starts from: two under the best the item level
    // reaches (a value many listings have), never past the lowest.
    function startTier(g) {
        const i = Math.min(g.tiers.length - 1, g.top - 1 + 2)
        return g.tiers[Math.max(0, i)]
    }
    function sectionOf(g) { return g.blood ? "BLOODMARKS · " + g.blood.toUpperCase() : g.lord ? "ABYSS · " + g.lord.toUpperCase() : g.only ? "ESSENCE ONLY" : "" }
    readonly property var rows: {
        if (!pool) return []
        const out = []
        let last = null
        for (let i = 0; i < pool.groups.length; i++) {
            const g = pool.groups[i]
            if (g.t !== side || g.tiers.length === 0) continue
            const tier = startTier(g)
            if (!tier.h || tier.h.length === 0) continue
            const section = sectionOf(g)
            out.push({ group: g, tier: tier, head: section !== last && section !== "" ? section : "" })
            last = section
        }
        return out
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
                height: Math.max(28, lineText.implicitHeight + 8)
                Text {
                    id: lineText
                    anchors.left: parent.left
                    anchors.leftMargin: 2
                    anchors.right: buttons.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    wrapMode: Text.WordWrap
                    text: entry.modelData.tier.lines.join(" · ")
                    color: Theme.textSoft()
                    font.family: Theme.body
                    font.pixelSize: 12
                    style: Theme.textStyle(); styleColor: Theme.shadow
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
