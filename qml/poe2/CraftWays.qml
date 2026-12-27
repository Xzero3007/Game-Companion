import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme
import "craftkit.js" as CK

// Every way to the target side by side (MN, 2026-12-27: "der crafting
// helfer muss alle diese wege kennen und ich muss aussuchen können was ich
// machen will"; proposal B): what a try costs, how many tries, what it
// risks of the mods you keep, the item after each step as small boxes, and
// a button that shows the way step by step.
Column {
    id: ways
    property var store: null
    property var route: null
    property var amount: function (n) { return "" }
    spacing: 10
    function groups(steps) {
        const out = []
        for (let i = 0; i < steps.length; i++) {
            const s = steps[i]
            if (s.state === "done" || s.id === "finish") continue
            const last = out.length ? out[out.length - 1] : null
            if (s.loop && last && last.loop === s.loop) last.steps.push(s)
            else out.push({ loop: s.loop, steps: [s] })
        }
        return out
    }
    Item {
        width: parent.width
        height: 26
        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: (ways.route ? ways.route.ways.length : 0) + " WAYS TO YOUR TARGET · PICK ONE, THEN IT SHOWS STEP BY STEP"
            color: Theme.muted()
            font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 2
        }
        Chip {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: !!ways.route && ways.route.breach
            text: "One level higher: Essence of the Breach"
            on: !!ways.store && ways.store.choice.finish === "breach"
            onClicked: ways.store.setFinish(!on)
        }
    }
    Row {
        id: grid
        width: parent.width
        spacing: 10
        Repeater {
            model: ways.route ? ways.route.ways : []
            delegate: Rectangle {
                id: wc
                required property var modelData
                readonly property bool shown: !!ways.route && ways.route.way === modelData.id && ways.route.picked
                width: (grid.width - grid.spacing * (ways.route.ways.length - 1)) / ways.route.ways.length
                height: Math.max(wcol.implicitHeight + 24, 300)
                color: shown ? Theme.tint(0.05) : Qt.rgba(1, 1, 1, 0.03)
                border.color: shown ? Theme.accent() : Qt.rgba(1, 1, 1, 0.08)
                Column {
                    id: wcol
                    x: 12; y: 12
                    width: parent.width - 24
                    spacing: 7
                    Text { width: parent.width; wrapMode: Text.WordWrap; text: wc.modelData.label.toUpperCase(); color: wc.shown ? Theme.accent() : Theme.text(); font.family: Theme.display; font.pixelSize: 15; font.weight: Font.Bold; font.letterSpacing: 1.5 }
                    Text { width: parent.width; wrapMode: Text.WordWrap; text: wc.modelData.sub; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 11 }
                    Repeater {
                        model: {
                            const w = wc.modelData, rows = []
                            if (w.perTry) rows.push(["A try", "~" + ways.amount(w.perTry)])
                            if (w.tries) rows.push(["Tries", "about " + Math.max(1, Math.round(w.tries)) + " (nobody knows)"])
                            rows.push([w.perTry ? "All in all" : "Until the target", w.total === null ? "a price is missing" : "~" + ways.amount(w.total) + (w.gap ? " + prices not known" : "")])
                            return rows
                        }
                        delegate: Item {
                            required property var modelData
                            width: wcol.width; height: 22
                            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: modelData[0]; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12 }
                            Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: parent.width * 0.62; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight; text: modelData[1]; color: Theme.text(); font.family: Theme.body; font.pixelSize: 12; font.weight: Font.DemiBold }
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.07) }
                        }
                    }
                    // What it risks of the mods you keep.
                    Rectangle {
                        readonly property bool ok: !wc.modelData.risk || wc.modelData.risk.level === "ok"
                        width: parent.width
                        height: riskText.implicitHeight + 12
                        color: ok ? Qt.rgba(127 / 255, 220 / 255, 154 / 255, 0.10) : Qt.rgba(232 / 255, 184 / 255, 106 / 255, 0.10)
                        border.color: ok ? Qt.rgba(127 / 255, 220 / 255, 154 / 255, 0.45) : Qt.rgba(232 / 255, 184 / 255, 106 / 255, 0.45)
                        Text {
                            id: riskText
                            x: 8; y: 6
                            width: parent.width - 16
                            wrapMode: Text.WordWrap
                            text: wc.modelData.risk ? wc.modelData.risk.text : ""
                            color: parent.ok ? "#7fdc9a" : "#e8b86a"
                            font.family: Theme.body; font.pixelSize: 12; font.weight: Font.DemiBold
                        }
                    }
                    // The item after each step, small; the frame repeats.
                    Flow {
                        width: parent.width
                        spacing: 4
                        Repeater {
                            model: ways.groups(wc.modelData.steps)
                            delegate: Rectangle {
                                id: grp
                                required property var modelData
                                width: miniRow.implicitWidth + (modelData.loop ? 6 : 0)
                                height: miniRow.implicitHeight + (modelData.loop ? 6 : 0)
                                color: "transparent"
                                border.color: modelData.loop ? Theme.accent() : "transparent"
                                Row {
                                    id: miniRow
                                    anchors.centerIn: parent
                                    spacing: 3
                                    Repeater {
                                        model: grp.modelData.steps
                                        delegate: Rectangle {
                                            required property var modelData
                                            width: 30
                                            height: miniCol.implicitHeight + 4
                                            color: "transparent"
                                            border.color: Qt.rgba(1, 1, 1, 0.15)
                                            Column {
                                                id: miniCol
                                                x: 2; y: 2
                                                width: 26
                                                spacing: 2
                                                Repeater {
                                                    model: modelData.slots ? modelData.slots.p.concat(modelData.slots.s) : []
                                                    delegate: CraftSlot { required property var modelData; width: 26; slot: modelData; small: true }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Column {
                        width: parent.width
                        spacing: 3
                        Repeater {
                            model: ways.groups(wc.modelData.steps)
                            delegate: Text {
                                required property var modelData
                                required property int index
                                width: wcol.width
                                wrapMode: Text.WordWrap
                                text: (index + 1) + ". " + (modelData.loop ? "Loop: " + modelData.steps.map(function (s) { return s.title.replace(/^Missed\? /, "") }).join(", then ") : modelData.steps[0].title.replace(/^Optional: /, ""))
                                color: Theme.textSoft()
                                font.family: Theme.body; font.pixelSize: 12
                            }
                        }
                    }
                    Item { width: 1; height: 4 }
                    Chip {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: wc.shown ? "Showing" : "Show this way"
                        on: wc.shown
                        onClicked: ways.store.setRoute(wc.modelData.id)
                    }
                }
            }
        }
    }
    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: "Each little column is the item after a step, prefixes on top: green what you want, blue fixed, gold new and random, red what may go. A gold frame is the part you repeat. Chances and costs are estimates: the game's real roll weights are not public."
        color: Theme.dim()
        font.family: Theme.body; font.pixelSize: 11
    }
}
