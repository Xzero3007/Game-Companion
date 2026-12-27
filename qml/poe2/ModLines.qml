import QtQuick
import "../theme.js" as Theme
import "tags.js" as Tags

// An item's mod lines as the planner shows them (MN, 2026-12-27: "die tags
// und neben die lines die t stufe die range und mach noch linien zu den
// lines die zusammen gehören"; "die lines bekommen trennlinien"): each line
// with its tier and roll range on the right ("T1 · 36–45"), its tags as
// coloured chips under it (ModTag), a thin line between lines, and a gold
// bracket on the left joining the lines of one mod (a hybrid). The lines
// come from the planner's engine (pob_engine.lua itemView, pob_gear.lua
// lineInfo / linesOut): text, kind, tags, tier, tiers, range, mod.
Column {
    id: list
    property var lines: []
    /// Tags a worn jewel's Affinity counts: their chips are lit.
    property var countedTags: ({})
    property bool showTags: true
    property color modTint: "#8888ff"
    property color enchantTint: "#b4b4ff"
    property int pixelSize: 12
    spacing: 0

    /// The lines with those of one mod next to each other, where the first
    /// of them stands; each knows whether it opens or closes its bracket.
    readonly property var shown: {
        const src = lines || []
        const out = [], taken = {}
        for (let i = 0; i < src.length; i++) {
            if (taken[i]) continue
            const l = src[i]
            if (l.mod) {
                const group = []
                for (let j = i; j < src.length; j++) if (src[j].mod === l.mod && src[j].kind === l.kind) { group.push(src[j]); taken[j] = true }
                for (let k = 0; k < group.length; k++)
                    out.push({ line: group[k], first: k === 0, last: k === group.length - 1, joined: group.length > 1, lead: k === 0 })
            } else {
                out.push({ line: l, first: true, last: true, joined: false, lead: true })
            }
        }
        return out
    }
    function tierText(l) {
        const parts = []
        if (l.tier) parts.push("T" + l.tier)
        // A mod that cannot roll on this base (old, an essence's): no tier.
        // Why: "above T1 (2 mods?)", "corrupted", "unknown mod" ...
        else if (l.note) parts.push(l.note)
        else if (l.noTier) parts.push("no tier")
        if (l.range) parts.push(l.range)
        return parts.join("  ·  ")
    }
    function tierTint(l) {
        if (!l.tier) return Theme.dim()
        if (l.tier === 1) return Theme.accentLight()
        if (l.tier <= 3) return Theme.textSoft()
        return Theme.muted()
    }

    Repeater {
        model: list.shown
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property var line: modelData.line
            readonly property bool mod: line.kind === "implicit" || line.kind === "explicit"
            readonly property var tags: list.showTags && line.tags ? line.tags.filter(Tags.shown) : []
            width: list.width
            height: body.implicitHeight + 7

            // The bracket of a mod with several lines.
            Rectangle {
                visible: row.modelData.joined
                x: 1
                y: row.modelData.first ? 6 : 0
                width: 2
                height: row.height - y - (row.modelData.last ? 6 : 0)
                color: Theme.accent()
            }
            Rectangle { visible: row.modelData.joined && row.modelData.first; x: 1; y: 6; width: 6; height: 2; color: Theme.accent() }
            Rectangle { visible: row.modelData.joined && row.modelData.last; x: 1; y: row.height - 8; width: 6; height: 2; color: Theme.accent() }

            Column {
                id: body
                x: 10
                y: 3
                width: row.width - 10
                spacing: 3
                Item {
                    width: parent.width
                    height: Math.max(lineText.implicitHeight, tier.implicitHeight)
                    Text {
                        id: lineText
                        width: parent.width - (tier.visible ? tier.implicitWidth + 10 : 0)
                        wrapMode: Text.WordWrap
                        text: row.line.text + (row.line.uncounted ? "  (not counted)" : "")
                        color: row.line.uncounted ? Theme.dim() : (row.line.kind === "enchant" || row.line.kind === "rune" ? list.enchantTint
                            : row.line.kind === "implicit" ? Theme.muted() : list.modTint)
                        font.family: Theme.body
                        font.pixelSize: list.pixelSize
                        font.italic: row.line.kind === "implicit"
                    }
                    // Tier and range: once for a mod of several lines, on
                    // each line its own range.
                    Text {
                        id: tier
                        anchors.right: parent.right
                        visible: text !== ""
                        text: row.modelData.lead || !row.line.tier ? list.tierText(row.line) : (row.line.range || "")
                        color: list.tierTint(row.line)
                        font.family: Theme.body
                        font.pixelSize: list.pixelSize - 1
                        font.weight: row.line.tier === 1 ? Font.DemiBold : Font.Normal
                    }
                }
                Flow {
                    visible: row.tags.length > 0
                    width: parent.width
                    spacing: 4
                    Repeater {
                        model: row.tags
                        delegate: ModTag { required property var modelData; text: modelData; lit: !!list.countedTags[Tags.label(modelData)] }
                    }
                }
            }
            Rectangle {
                visible: row.index < list.shown.length - 1
                anchors.bottom: parent.bottom
                x: 10
                width: row.width - 10
                height: 1
                color: Qt.rgba(1, 1, 1, 0.06)
            }
            Accessible.role: Accessible.StaticText
            Accessible.name: row.line.text + (row.line.tier ? ", tier " + row.line.tier : row.line.note ? ", " + row.line.note : row.line.noTier ? ", no tier: cannot roll on this base" : "") + (row.line.range ? ", range " + row.line.range : "")
                + (row.tags.length ? ", tags " + row.tags.join(", ") : "")
        }
    }
}
