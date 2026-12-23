import QtQuick
import ".."
import "../theme.js" as Theme

// The currency rates (MN, 2026-12-21: "einen Reiter mit
// Währungsumrechnungen und Verläufen"): what chaos, exalted and divine
// orbs are worth in each other, a small calculator, and every currency of
// poe.ninja's overview with its worth in the three, its change and its
// last days as bars. The numbers are PriceStore.rates (the one request in
// 30 minutes the price check makes anyway). Nothing here animates.
Column {
    id: view
    /// The price store (`rates`, `ratesError`, `iconUrl`).
    property var store: null
    property int listHeight: 300
    readonly property var t: store ? store.rates : null
    property var amount: 1
    property string from: "divine"
    property string query: ""
    spacing: 8

    readonly property var names: ({ chaos: "chaos", exalted: "ex", divine: "div" })
    /// How many divines one of the three is worth.
    function inDiv(c) { return !t ? 0 : c === "divine" ? 1 : c === "exalted" ? 1 / t.exalted : (t.chaos > 0 ? 1 / t.chaos : 0) }
    function convert(n, a, b) { const d = inDiv(b); return d > 0 ? n * inDiv(a) / d : 0 }
    /// A number with about three telling digits (0.0021, 0.37, 15.2, 1 240).
    function show(n) {
        if (!(n > 0)) return "0"
        if (n >= 100) return String(Math.round(n))
        if (n >= 10) return String(Math.round(n * 10) / 10)
        if (n >= 1) return String(Math.round(n * 100) / 100)
        return String(Number(n.toPrecision(2)))
    }
    function when(ms) { const d = new Date(ms); return ("0" + d.getHours()).slice(-2) + ":" + ("0" + d.getMinutes()).slice(-2) }
    readonly property var rows: {
        if (!t) return []
        const q = query.toLowerCase()
        return q.length === 0 ? t.list : t.list.filter(function (r) { return String(r.name).toLowerCase().indexOf(q) >= 0 })
    }

    Text {
        width: parent.width
        visible: view.t === null
        wrapMode: Text.WordWrap
        text: !view.store ? "" : view.store.ratesOff ? "poe.ninja's prices are switched off (the settings here, \"poe.ninja prices\"). Without them there are no rates."
            : view.store.ratesError !== "" ? "No rates: " + view.store.ratesError : "Asking poe.ninja for the rates…"
        color: view.store && view.store.ratesError !== "" ? Theme.red : Theme.textSoft()
        font.family: Theme.body
        font.pixelSize: 12
        style: Theme.textStyle(); styleColor: Theme.shadow
    }

    // The three in each other.
    Repeater {
        model: view.t ? ["divine", "exalted", "chaos"] : []
        delegate: Row {
            id: line
            required property string modelData
            spacing: 6
            height: 22
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: 88; height: 22
                Money {
                    anchors.verticalCenter: parent.verticalCenter
                    store: view.store
                    amount: "1"
                    currency: line.modelData
                    color: line.modelData === "divine" ? Theme.accentLight() : Theme.text()
                    size: 15
                }
            }
            Repeater {
                model: ["divine", "exalted", "chaos"].filter(function (c) { return c !== line.modelData })
                delegate: Item {
                    required property string modelData
                    anchors.verticalCenter: parent.verticalCenter
                    width: 112; height: 22
                    Money {
                        anchors.verticalCenter: parent.verticalCenter
                        store: view.store
                        before: "= "
                        amount: view.show(view.convert(1, line.modelData, parent.modelData))
                        currency: parent.modelData
                        color: Theme.textSoft()
                        size: 13
                        bold: false
                        family: Theme.body
                    }
                }
            }
        }
    }

    // The calculator: an amount of one of the three in the other two.
    Flow {
        width: parent.width
        spacing: 6
        visible: view.t !== null
        RangeField {
            width: 64
            dp: true
            value: view.amount
            placeholder: "amount"
            start: 1
            onEdited: (v) => view.amount = v === null || v < 0 ? 0 : v
        }
        Repeater {
            model: ["divine", "exalted", "chaos"]
            delegate: Chip {
                required property string modelData
                text: view.names[modelData]
                on: view.from === modelData
                onClicked: view.from = modelData
            }
        }
        Row {
            height: 24
            spacing: 8
            Repeater {
                model: ["divine", "exalted", "chaos"].filter(function (c) { return c !== view.from })
                delegate: Money {
                    required property string modelData
                    required property int index
                    anchors.verticalCenter: parent.verticalCenter
                    store: view.store
                    before: index === 0 ? "= " : "· "
                    amount: view.show(view.convert(view.amount || 0, view.from, modelData))
                    currency: modelData
                    color: Theme.accent()
                }
            }
        }
    }
    Rectangle { width: parent.width; height: 1; color: Theme.divider; visible: view.t !== null }

    // Every currency: worth in the three, the change, the last days.
    Item {
        width: parent.width
        height: 26
        visible: view.t !== null
        Rectangle {
            anchors.left: parent.left
            anchors.right: heads.left
            anchors.rightMargin: 8
            height: 24
            color: "transparent"
            border.color: find.activeFocus ? Theme.accent() : Theme.edge
            TextInput {
                id: find
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.text()
                selectionColor: Theme.accent()
                selectedTextColor: "#0c0c0f"
                font.family: Theme.body
                font.pixelSize: 12
                maximumLength: 40
                clip: true
                onTextChanged: view.query = text.trim()
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: find.text.length === 0
                    text: "Find a currency…"
                    color: Theme.dim()
                    font: find.font
                }
                Accessible.name: "Find a currency"
            }
        }
        Row {
            id: heads
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            Repeater {
                model: [{ t: "EX", w: 54 }, { t: "CHAOS", w: 54 }, { t: "DIV", w: 54 }, { t: "LAST DAYS", w: 96 }]
                delegate: Text {
                    required property var modelData
                    width: modelData.w
                    horizontalAlignment: Text.AlignRight
                    text: modelData.t
                    color: Theme.dim()
                    font.family: Theme.display; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1
                    style: Theme.textStyle(); styleColor: Theme.shadow
                }
            }
        }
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
                width: list.width
                height: 30
                Item {
                    id: slot
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24; height: 24
                    ItemPicture { anchors.centerIn: parent; store: view.store; url: row.modelData.icon || ""; box: 24 }
                }
                Text {
                    anchors.left: slot.right
                    anchors.leftMargin: 8
                    anchors.right: numbers.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: row.modelData.name
                    color: Theme.text()
                    font.family: Theme.body; font.pixelSize: 12
                    style: Theme.textStyle(); styleColor: Theme.shadow
                }
                Row {
                    id: numbers
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    Repeater {
                        model: [row.modelData.exalted, row.modelData.chaos, row.modelData.divine]
                        delegate: Text {
                            required property var modelData
                            required property int index
                            anchors.verticalCenter: parent.verticalCenter
                            width: 54
                            horizontalAlignment: Text.AlignRight
                            text: view.show(modelData)
                            color: index === 2 ? Theme.accentLight() : Theme.textSoft()
                            font.family: Theme.display; font.pixelSize: 13; font.weight: Font.Bold
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                    }
                    // The last days as bars from their lowest to their highest, then the change.
                    Item {
                        id: days
                        anchors.verticalCenter: parent.verticalCenter
                        width: 96; height: 22
                        readonly property var points: row.modelData.spark || []
                        readonly property real low: points.length ? Math.min.apply(null, points) : 0
                        readonly property real high: points.length ? Math.max.apply(null, points) : 0
                        readonly property bool up: (row.modelData.change || 0) >= 0
                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 3
                            height: 16
                            spacing: 1
                            Repeater {
                                model: days.points
                                delegate: Rectangle {
                                    required property var modelData
                                    anchors.bottom: parent.bottom
                                    width: 4
                                    height: 3 + (days.high > days.low ? 13 * (modelData - days.low) / (days.high - days.low) : 0)
                                    color: days.up ? Theme.accent() : Theme.red
                                    opacity: 0.75
                                }
                            }
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: row.modelData.change !== null && row.modelData.change !== undefined
                            text: (days.up ? "+" : "") + Math.round(row.modelData.change || 0) + "%"
                            color: days.up ? Theme.accent() : Theme.red
                            font.family: Theme.body; font.pixelSize: 11
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                    }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
            }
        }
    }
    Text {
        width: parent.width
        visible: view.t !== null
        wrapMode: Text.WordWrap
        text: view.t ? "poe.ninja · " + view.t.league + " · as of " + view.when(view.t.at) + " (asked at most every 30 minutes)" : ""
        color: Theme.dim()
        font.family: Theme.body; font.pixelSize: 10
        style: Theme.textStyle(); styleColor: Theme.shadow
    }
}
