import QtQuick
import ".."
import "../theme.js" as Theme

// One prefix or suffix box on a crafting card (MN, 2026-12-27: the item as
// it looks after each step): what stays, what is new and random, what goes
// or may go, what is fixed (fractured), crafted or desecrated, the target.
Rectangle {
    id: box
    /// { text, kind, des, crafted, wanted, last, goes } (craftkit's cards).
    property var slot: ({ text: "", kind: "free" })
    property bool small: false
    readonly property string kind: slot ? slot.kind : "free"
    readonly property color green: "#7fdc9a"
    readonly property color blue: "#4fa8ff"
    readonly property color gold: Theme.accent()
    height: small ? 6 : 24
    color: kind === "fixed" ? Qt.rgba(79 / 255, 168 / 255, 1, 0.12)
         : kind === "hit" || kind === "want" ? Qt.rgba(127 / 255, 220 / 255, 154 / 255, kind === "want" ? 0.12 : 0.07)
         : kind === "new" ? Theme.tint(0.08)
         : kind === "gone" || kind === "maybe" ? Qt.rgba(214 / 255, 69 / 255, 61 / 255, 0.10)
         : small && kind !== "free" ? Qt.rgba(1, 1, 1, 0.22) : "transparent"
    border.width: small ? 0 : 1
    border.color: kind === "fixed" ? blue : kind === "hit" || kind === "want" ? green : kind === "new" ? gold
                : kind === "gone" || kind === "maybe" ? Theme.red : kind === "free" ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.18)
    // The small boxes of the way overview: one colour each.
    Rectangle {
        anchors.fill: parent
        visible: box.small && box.kind !== "free" && box.kind !== "stay" && box.kind !== "rnd"
        color: box.kind === "fixed" ? box.blue : box.kind === "hit" || box.kind === "want" ? box.green : box.kind === "new" ? box.gold : Theme.red
    }
    Text {
        visible: !box.small
        anchors.left: parent.left
        anchors.leftMargin: 6
        anchors.right: tag.left
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        text: box.kind === "rnd" ? "random" : box.slot ? box.slot.text : ""
        font.strikeout: box.kind === "gone"
        color: box.kind === "fixed" ? "#cfe5ff" : box.kind === "hit" || box.kind === "want" ? box.green : box.kind === "new" ? box.gold
             : box.kind === "gone" || box.kind === "maybe" ? "#ef8d86" : box.kind === "free" ? Theme.dim() : Theme.textSoft()
        font.family: Theme.body
        font.pixelSize: 11
        font.weight: box.kind === "want" || box.kind === "hit" ? Font.DemiBold : Font.Normal
    }
    Text {
        id: tag
        visible: !box.small && text.length > 0
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        text: {
            const s = box.slot || {}
            if (box.kind === "fixed") return "FIXED"
            if (box.kind === "want") return "TARGET"
            if (box.kind === "gone") return "GOES"
            if (box.kind === "maybe") return s.goes === 1 ? "MAY GO" : "MAY GO"
            if (box.kind === "new") return "RANDOM"
            if (box.kind === "hit") return "KEEP"
            if (s.des) return "DESECRATED"
            if (s.crafted) return "CRAFTED"
            if (s.last) return "LAST FREE"
            if (box.kind === "hit") return "KEEP"
            return ""
        }
        color: box.kind === "fixed" ? box.blue : box.kind === "want" || box.kind === "hit" ? box.green : box.kind === "new" ? box.gold
             : box.kind === "gone" || box.kind === "maybe" ? Theme.red : (box.slot && box.slot.des) ? Theme.purpleText : box.gold
        font.family: Theme.display
        font.pixelSize: 9
        font.weight: Font.Bold
        font.letterSpacing: 1
    }
}
