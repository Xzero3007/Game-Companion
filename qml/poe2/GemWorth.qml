import QtQuick
import ".."
import "../theme.js" as Theme
import "verdict.js" as Verdict

// An uncut gem in the price check (MN, 2026-12-23): which of the build's
// skills it raises and what that brings (the planner's engine), and what
// it sells for (poe.ninja's uncut gems).
Column {
    id: worth
    property var store: null
    property var planner: null
    readonly property var gem: store && store.shown ? Verdict.uncutGem(store.checkedText) : null
    readonly property var g: planner && planner.gemAsked ? planner.gemVerdict : null
    readonly property bool waiting: !!planner && planner.gemAsked !== null && planner.enabled && planner.hasKept && !g && planner.error === ""
    property var price: null
    property string asked: ""
    onGemChanged: ask()
    onVisibleChanged: ask()
    function ask() {
        if (!gem || !store || asked === gem.name) return
        price = null
        const name = asked = gem.name
        store.market(["UncutGems"]).then(function (t) {
            if (worth.asked !== name || !t || !t.list) return
            for (let i = 0; i < t.list.length; i++) if (t.list[i].name === name) worth.price = t.list[i]
        }, function () { worth.asked = "" })
    }
    function amount(n) { return Math.abs(n) < 10 ? String(Math.round(n * 100) / 100) : String(Math.round(n)) }
    function percent(x) { return (x > 0 ? "+" : "") + Math.round(x * 1000) / 10 + "%" }
    spacing: 12

    Rectangle {
        id: box
        width: parent.width
        height: column.height + 20
        visible: worth.waiting || !!worth.g
        readonly property bool use: !!worth.g && worth.g.word === "use"
        color: use ? Theme.tint(0.1) : Qt.rgba(1, 1, 1, 0.04)
        border.color: use ? Theme.accent() : Theme.edge
        Column {
            id: column
            x: 12; y: 10
            width: parent.width - 24
            spacing: 7
            NoteText { visible: worth.waiting; width: parent.width; color: Theme.muted(); text: "Looking which of your skills it raises …" }
            Row {
                visible: !!worth.g
                width: parent.width
                spacing: 14
                NumberText { id: word; font.pixelSize: 27; font.letterSpacing: 1; text: box.use ? "USE IT" : "SELL IT"; color: box.use ? Theme.accent() : Theme.text() }
                NoteText {
                    anchors.verticalCenter: word.verticalCenter
                    width: parent.width - word.width - parent.spacing
                    text: {
                        const g = worth.g
                        if (!g) return ""
                        if (worth.planner.gemUsed) return "Raised in the planner now. Undo is there too."
                        if (g.word !== "use") return g.others.length === 0 && !g.best ? "Your build has no skill for it." : "All your skills are at level " + g.level + " or above, or gain nothing."
                        return "Raises " + g.best.name + " from level " + g.best.level + " to " + g.level + "." + (g.best.needs ? " It needs level " + g.best.needs + "." : "")
                    }
                }
            }
            Flow {
                width: parent.width
                visible: !!worth.g && !!worth.g.best && worth.g.word === "use"
                spacing: 12
                Repeater {
                    model: worth.g && worth.g.best ? worth.g.best.changes : []
                    delegate: NumberText { required property var modelData; font.pixelSize: 15; text: modelData.text; color: modelData.up ? Theme.accentLight() : "#ee6a62" }
                }
                NumberText { visible: !!worth.g && !!worth.g.best && worth.g.best.changes.length === 0; font.pixelSize: 15; color: Theme.accentLight(); text: worth.g && worth.g.best ? percent(worth.g.best.own) + " for this skill" : "" }
            }
            Chip { visible: !!worth.g && !!worth.g.best && worth.g.word === "use" && !worth.planner.gemUsed; text: "Raise it in the planner"; onClicked: worth.planner.useGem() }
        }
    }
    Column {
        width: parent.width
        visible: !!worth.g && worth.g.others.length > 0
        HeadText { text: "YOUR OTHER SKILLS"; bottomPadding: 3 }
        Repeater {
            model: worth.g ? worth.g.others : []
            delegate: Item {
                id: other
                required property var modelData
                width: worth.width
                height: 28
                NoteText { anchors.verticalCenter: parent.verticalCenter; text: other.modelData.name + ", level " + other.modelData.level }
                NoteText { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; visible: other.modelData.there; color: Theme.muted(); text: "already there" }
                NumberText { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; visible: !other.modelData.there; font.pixelSize: 15; color: other.modelData.own > 0 ? Theme.accentLight() : Theme.muted(); text: other.modelData.own > 0 ? worth.percent(other.modelData.own) + " for this skill" : "no gain in damage" }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
            }
        }
    }
    Item {
        width: parent.width
        height: 28
        visible: !!worth.price
        NoteText { anchors.verticalCenter: parent.verticalCenter; text: "If you sell it" }
        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Money { anchors.verticalCenter: parent.verticalCenter; store: worth.store; size: 18; amount: worth.price ? worth.amount(worth.price.divine >= 1 ? worth.price.divine : worth.price.exalted) : ""; currency: worth.price && worth.price.divine >= 1 ? "divine" : "exalted" }
            NoteText { anchors.verticalCenter: parent.verticalCenter; color: Theme.muted(); text: "poe.ninja" }
        }
    }
    NoteText {
        width: parent.width
        visible: !!worth.gem && worth.gem.kind !== "support" && !!worth.planner && worth.planner.enabled && !worth.planner.hasKept
        color: Theme.dim(); font.pixelSize: 11
        text: "Load your build in the planner, then this window also says which skill the gem raises."
    }
}
