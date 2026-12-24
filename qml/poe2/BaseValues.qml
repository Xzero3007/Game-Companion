import QtQuick
import "../theme.js" as Theme

// What an item is by itself, over its lines as the game writes them: energy
// shield, armour, evasion, block, a weapon's damage, its quality (MN,
// 2026-12-24: "die Grundwerte der Items stehen nicht dran"). `item` is the
// engine's `itemView`.
Column {
    id: base
    property var item: null
    readonly property var rows: {
        const out = [], list = item && item.stats ? item.stats : []
        if (item && item.quality > 0) out.push(["Quality", "+" + Math.round(item.quality) + "%"])
        for (let i = 0; i < list.length; i++) out.push([list[i][0], typeof list[i][1] === "string" ? list[i][1] : String(Math.round(list[i][1]))])
        return out
    }
    visible: rows.length > 0
    Repeater {
        model: base.rows
        delegate: Text {
            required property var modelData
            width: base.width
            wrapMode: Text.WordWrap
            textFormat: Text.StyledText
            text: modelData[0] + ": <font color=\"#ffffff\"><b>" + modelData[1] + "</b></font>"
            color: "#9a9aa0"
            font.family: Theme.body
            font.pixelSize: 12
        }
    }
    Rectangle { width: parent.width; height: 5; color: "transparent"; Rectangle { y: 2; width: parent.width; height: 1; color: Theme.divider } }
}
