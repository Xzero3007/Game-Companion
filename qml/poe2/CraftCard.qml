import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme
import "craftkit.js" as CK

// A step of the crafting route as a card (MN, 2026-12-27, proposal A): its
// number and title, what to use with its picture, then the prefixes and
// suffixes as they look after it, and its chance and cost. A click shows
// its whole explanation under the cards.
Rectangle {
    id: card
    property var step: null
    /// The item now (the first card) instead of a step.
    property var start: null
    property string num: ""
    property bool selected: false
    property var pictures: null
    property var iconOf: function (n) { return "" }
    property var amount: function (n) { return "" }
    signal picked()
    readonly property var slots: start ? start : step ? step.slots : null
    readonly property bool now: !!step && step.state === "now"
    readonly property bool skipped: !!step && step.state === "skipped"
    width: 196
    height: column.implicitHeight + 20
    color: now ? Theme.tint(0.07) : Qt.rgba(1, 1, 1, 0.035)
    border.color: selected ? Theme.accent() : now ? Theme.accent() : Qt.rgba(1, 1, 1, 0.08)
    border.width: selected && !now ? 2 : 1
    opacity: skipped || start ? 0.62 : 1
    PressArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.picked() }
    Column {
        id: column
        x: 10; y: 10
        width: parent.width - 20
        spacing: 4
        Row {
            spacing: 6
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: card.start ? "NOW" : card.skipped ? card.num + " · LEFT OUT" : card.num
                color: Theme.dim()
                font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 2
            }
            Rectangle {
                visible: card.now
                anchors.verticalCenter: parent.verticalCenter
                width: nowText.implicitWidth + 10; height: 14
                color: Theme.accent()
                Text { id: nowText; anchors.centerIn: parent; text: "NOW"; color: "#0c0c0f"; font.family: Theme.display; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1.5 }
            }
        }
        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            text: card.start ? "Your item" : card.step ? card.step.title.replace(/^Optional: /, "") : ""
            color: Theme.text()
            font.family: Theme.body; font.pixelSize: 13; font.weight: Font.DemiBold
        }
        // What to use.
        Column {
            width: parent.width
            spacing: 2
            Repeater {
                model: card.step ? card.step.use : []
                delegate: Row {
                    required property var modelData
                    width: parent.width
                    spacing: 5
                    Item {
                        width: 16; height: 16
                        ItemPicture { id: pic; anchors.centerIn: parent; store: card.pictures; url: card.iconOf(modelData.name); box: 16 }
                        Rectangle { anchors.centerIn: parent; visible: !pic.ready; width: 6; height: 6; color: modelData.kind === "omen" ? Theme.purple : modelData.kind === "essence" ? Theme.red : modelData.kind === "bone" || modelData.kind === "bench" ? Theme.textSoft() : modelData.kind === "forgemark" ? "#4fa8ff" : Theme.accent() }
                    }
                    Text {
                        width: parent.width - 21
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: modelData.name + (modelData.count > 1 ? " \u00d7" + modelData.count : "")
                        color: Theme.textSoft()
                        font.family: Theme.body; font.pixelSize: 11
                    }
                }
            }
        }
        Repeater {
            model: card.slots ? [["p", "PREFIXES"], ["s", "SUFFIXES"]] : []
            delegate: Column {
                id: sideCol
                required property var modelData
                width: column.width
                spacing: 3
                topPadding: 4
                Text { text: sideCol.modelData[1]; color: Theme.dim(); font.family: Theme.display; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 2 }
                Repeater {
                    model: card.slots ? card.slots[sideCol.modelData[0]] : []
                    delegate: CraftSlot { required property var modelData; width: sideCol.width; slot: modelData }
                }
            }
        }
        Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.08); visible: !!card.step }
        Item {
            width: parent.width
            height: costParts.length > 1 ? 30 : 16
            visible: !!card.step
            // The cost in exalted orbs, then in divine and chaos below it.
            readonly property var costParts: card.step && card.step.cost !== null && card.step.cost > 0 ? card.amount(card.step.cost).split(" \u00b7 ") : []
            Text {
                anchors.left: parent.left
                text: !card.step ? "" : card.step.loop && card.step.id.indexOf("reset") >= 0 ? "then roll again" : card.step.chance === null ? "" : card.step.chance >= 0.9 ? "sure" : CK.oneIn(card.step.chance)
                color: Theme.muted()
                font.family: Theme.body; font.pixelSize: 11
            }
            Text {
                anchors.right: parent.right
                text: parent.costParts.length ? "~" + parent.costParts[0] : ""
                color: Theme.text()
                font.family: Theme.body; font.pixelSize: 11; font.weight: Font.DemiBold
            }
            Text {
                anchors.right: parent.right
                y: 15
                visible: parent.costParts.length > 1
                text: parent.costParts.slice(1).join(" \u00b7 ")
                color: Theme.muted()
                font.family: Theme.body; font.pixelSize: 11
            }
        }
    }
}
