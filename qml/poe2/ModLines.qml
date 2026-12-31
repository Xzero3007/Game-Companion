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
        if (l.range) parts.push(l.range)
        return parts.join("  ·  ")
    }
    /// Why a line has no tier, in a short sentence under it (MN chose an
    /// outlined NO TIER box with the reason under the line, 2026-12-27).
    function whyText(l) {
        const n = l.note || ""
        const kinds = { "corrupted": "A corrupted mod", "desecrated": "A desecrated mod", "Bloodmark": "A Bloodmark mod",
            "rune": "A rune's mod", "special mod": "A special mod", "jewel mod": "A jewel mod", "flask mod": "A flask mod", "charm mod": "A charm mod" }
        if (n === "from an Alloy") return "From an Alloy: an Alloy brings its own mod. It has no tier and, in the game's data, no tags, so it counts for no Affinity."
        if (n === "from an essence") return "From an essence: an essence's own mod has no tier."
        if (n === "Abyssal Lord") return "An Abyssal Lord's mod: it has no tier."
        if (n === "not a roll here") return "This mod does not roll on this base (an old mod or another base's), so it has no tier."
        if (n === "sanctified") return "Sanctified: sanctifying pushed this value outside the mod\u2019s normal range, so its tier cannot be read from the number."
        if (n === "above T1 (2 mods?)") return "Higher than any tier: most likely two mods that the game adds into one line."
        if (n === "outside every tier") return "The number lies outside every tier of this mod (raised by quality, or an older roll)."
        if (n === "granted skill") return "A skill the item grants: no tier."
        if (n === "Affinity") return "The jewel's Affinity: no tier."
        if (n === "unique") return "A unique item: its lines have ranges, no tiers."
        if (n === "unknown mod") return "A mod the planner's data does not know."
        if (kinds[n]) return kinds[n] + ": these have no tiers."
        return "No tier."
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
            readonly property var maybe: list.showTags && line.maybe ? line.maybe.filter(Tags.shown) : []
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
                    // Tier and range on each line; no tier: an outlined box
                    // (once for a mod of several lines).
                    Row {
                        id: tier
                        anchors.right: parent.right
                        spacing: 6
                        readonly property bool box: !!row.line.noTier
                        // The tier on every line of a mod, so a joined line does not look
                        // as if it had none (MN's Ghoul Roar, 2026-12-27).
                        readonly property string words: list.tierText(row.line)
                        visible: box || words !== ""
                        Rectangle {
                            visible: tier.box
                            anchors.verticalCenter: parent.verticalCenter
                            width: boxText.implicitWidth + 8
                            height: boxText.implicitHeight + 2
                            color: "transparent"
                            border.width: 1
                            border.color: "#6d6a78"
                            Text {
                                id: boxText
                                anchors.centerIn: parent
                                text: "NO TIER"
                                color: "#b9b6c4"
                                font.family: Theme.display
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                font.letterSpacing: 1
                            }
                        }
                        Text {
                            visible: text !== ""
                            text: tier.words
                            color: list.tierTint(row.line)
                            font.family: Theme.body
                            font.pixelSize: list.pixelSize - 1
                            font.weight: row.line.tier === 1 ? Font.DemiBold : Font.Normal
                        }
                    }
                }
                Flow {
                    visible: row.tags.length > 0 || row.maybe.length > 0
                    width: parent.width
                    spacing: 4
                    Repeater {
                        model: row.tags
                        delegate: ModTag { required property var modelData; text: modelData; lit: !!list.countedTags[Tags.label(modelData)] }
                    }
                    // Tags this line may or may not have: with a "?", never lit.
                    Repeater {
                        model: row.maybe
                        delegate: ModTag { required property var modelData; text: modelData; unsure: true }
                    }
                }
                Text {
                    visible: row.maybe.length > 0
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: "\u201c?\u201d: not certain. Mods with and without this tag write the same words; it is not counted. Ctrl+Alt+C in the game copies the item with each mod's tags."
                    color: Theme.muted()
                    font.family: Theme.body
                    font.pixelSize: list.pixelSize - 1
                }
                // Why there is no tier: once, under the mod's last line.
                Text {
                    visible: !!row.line.noTier && row.modelData.last
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: list.whyText(row.line)
                    color: Theme.muted()
                    font.family: Theme.body
                    font.pixelSize: list.pixelSize - 1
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
            Accessible.name: row.line.text + (row.line.tier ? ", tier " + row.line.tier : row.line.noTier ? ", no tier: " + list.whyText(row.line) : "") + (row.line.range ? ", range " + row.line.range : "")
                + (row.tags.length ? ", tags " + row.tags.join(", ") : "")
                + (row.maybe.length ? ", not certain: " + row.maybe.join(", ") : "")
        }
    }
}
