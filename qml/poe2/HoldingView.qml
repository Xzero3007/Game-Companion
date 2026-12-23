import QtQuick
import ".."
import "../theme.js" as Theme

// "Worth holding" beside the rates (MN, 2026-12-23): whether the last
// days say to keep something or to sell it, from poe.ninja's overview
// (the change and how much is traded; the rule is the kit's `holding`,
// tools/poe2-ee2/ninja.ts). Each kind is asked when it is opened, at most
// every 30 minutes. Only a hint: nothing is bought or sold.
Column {
    id: view
    property var store: null
    property int listHeight: 300
    property bool open: false
    property string kind: "Currency"
    property var got: ({})
    property string error: ""
    property bool off: false
    readonly property var t: got[kind] || null
    readonly property var rows: {
        if (!t) return []
        const l = t.list.slice()
        // Qt's sort is not stable: equal ranks keep their order by name.
        l.sort(function (a, b) { return b.hold.rank - a.hold.rank || (a.name < b.name ? -1 : 1) })
        return l
    }
    onOpenChanged: if (open) ask()
    onKindChanged: if (open) ask()
    function ask() {
        if (!store) return
        const asked = kind
        error = ""
        store.market([asked]).then(function (r) {
            off = !!(r && r.off)
            if (r && r.list) { const g = Object.assign({}, got); g[asked] = r; got = g }
            else if (r && r.error) error = r.error
        }, function (e) { if (e.message !== "gone") error = String(e.message || e) })
    }
    function worth(r) {
        if (r.divine >= 1) return { amount: view.show(r.divine), currency: "divine" }
        return { amount: view.show(r.exalted), currency: "exalted" }
    }
    function show(n) { return n >= 100 ? String(Math.round(n)) : n >= 10 ? String(Math.round(n * 10) / 10) : n >= 1 ? String(Math.round(n * 100) / 100) : String(Number(n.toPrecision(2))) }
    spacing: 8

    Flow {
        width: parent.width
        spacing: 5
        Repeater {
            model: [["Currency", "Currency"], ["Essences", "Essences"], ["Runes", "Runes"], ["SoulCores", "Soul cores"], ["Delirium", "Emotions"], ["Ritual", "Omens"]]
            delegate: Chip { required property var modelData; text: modelData[1]; on: view.kind === modelData[0]; onClicked: view.kind = modelData[0] }
        }
    }
    NoteText {
        width: parent.width
        text: view.off ? "poe.ninja's prices are switched off (the settings here, \"poe.ninja prices\")." : view.error !== "" ? "No prices: " + view.error : view.t ? "Best to keep first. A price that rises but hardly sells is worth nothing, so how much is traded counts too." : "Asking poe.ninja…"
        color: view.error !== "" ? Theme.red : Theme.textSoft()
    }
    Item {
        width: parent.width
        height: view.listHeight
        visible: view.t !== null
        WheelScroll { flick: list; step: 84 }
        ListView {
            id: list
            anchors.fill: parent
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            model: view.rows
            delegate: Item {
                id: row
                required property var modelData
                readonly property bool hold: modelData.hold.word === "hold"
                readonly property bool sell: modelData.hold.word === "sell"
                readonly property var price: view.worth(modelData)
                width: list.width
                height: 40
                Item {
                    id: slot
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28; height: 28
                    ItemPicture { anchors.centerIn: parent; store: view.store; url: row.modelData.icon || ""; box: 28 }
                }
                Column {
                    anchors.left: slot.right
                    anchors.leftMargin: 8
                    anchors.right: numbers.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    NoteText { width: parent.width; wrapMode: Text.NoWrap; elide: Text.ElideRight; color: Theme.text(); text: row.modelData.name }
                    NoteText { width: parent.width; wrapMode: Text.NoWrap; elide: Text.ElideRight; font.pixelSize: 11; color: row.hold ? Theme.accentLight() : row.sell ? "#e88a84" : Theme.muted(); text: row.modelData.hold.why }
                }
                Row {
                    id: numbers
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Money { anchors.verticalCenter: parent.verticalCenter; store: view.store; amount: row.price.amount; currency: row.price.currency; size: 13; named: false }
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34; height: 18
                        readonly property var points: row.modelData.spark || []
                        readonly property real low: points.length ? Math.min.apply(null, points) : 0
                        readonly property real high: points.length ? Math.max.apply(null, points) : 0
                        Row {
                            id: bars
                            anchors.bottom: parent.bottom
                            spacing: 1
                            Repeater {
                                model: bars.parent.points
                                delegate: Rectangle {
                                    required property var modelData
                                    anchors.bottom: parent.bottom
                                    width: 4
                                    height: 3 + (bars.parent.high > bars.parent.low ? 14 * (modelData - bars.parent.low) / (bars.parent.high - bars.parent.low) : 0)
                                    color: (row.modelData.change || 0) >= 0 ? Theme.accent() : Theme.red
                                    opacity: 0.75
                                }
                            }
                        }
                    }
                    NumberText { anchors.verticalCenter: parent.verticalCenter; width: 44; horizontalAlignment: Text.AlignRight; font.pixelSize: 14; color: (row.modelData.change || 0) >= 0 ? Theme.accentLight() : "#e88a84"; text: row.modelData.change === null ? "" : (row.modelData.change > 0 ? "+" : "") + Math.round(row.modelData.change) + "%" }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
            }
        }
    }
    NoteText { width: parent.width; font.pixelSize: 10; color: Theme.dim(); text: "Only a hint from poe.ninja's last 7 days, counted in divines. Game Companion never buys or sells." }
}
