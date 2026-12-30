import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme
import "craftkit.js" as CK

// CHANGE A MOD (MN, 2026-12-27: "ein Item scannen, einen Mod antippen,
// alle Möglichkeiten sehen, wie ich ihn entfernen oder ändern kann"; design
// mockups/poe2-craft/mod-change.png): the copied item's mods to tap on the
// left, with tier and level, and the chosen way as two cards; on the right
// every way to remove, swap or better the tapped mod, safest first.
Item {
    id: view
    property var store: null
    property var pictures: null
    property var iconOf: function (n) { return "" }
    property var amount: function (n) { return "" }
    /// Goes to the route after "Plan this".
    signal planned()
    readonly property var item: store ? store.item : null
    readonly property var mw: store ? store.modWays : null
    readonly property var levels: store ? store.modLevels : []

    // The mods that show tier and level out of step (MN, 2026-12-27: "ich
    // hätte es so gelesen, dass dort zwei T5 drauf sind ... +3 Melee ist
    // T3"): a lower tier number that needs no more level than a higher one.
    readonly property string levelNote: {
        if (!item) return ""
        let ex = ""
        for (let a = 0; a < item.mods.length && !ex; a++) for (let b = 0; b < item.mods.length && !ex; b++) {
            const la = levels[a], lb = levels[b]
            if (!la || !lb || la.level === null || lb.level === null || la.tier === null || lb.tier === null) continue
            if (la.tier < lb.tier && la.level <= lb.level) ex = CK.label(item.mods[a].lines) + " is T" + la.tier + " but needs level " + la.level + ", " + CK.label(item.mods[b].lines) + " is T" + lb.tier + " and needs " + lb.level + "."
        }
        return "Tier or level? A tier counts only among mods of one kind (T1 is that kind's best), so tiers of two different mods say nothing about each other. The level is the item level a tier needs (Path of Building's data): the Omen of Whittling and the higher Chaos Orbs go by it." + (ex ? " Here: " + ex : "")
    }

    Row {
        anchors.fill: parent
        spacing: 18

        // The item: tap a mod, keep others.
        Item {
        width: 440
        height: parent.height
        Flickable {
            id: leftSide
            anchors.fill: parent
            contentHeight: leftCol.implicitHeight + 8
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: leftCol
                width: leftSide.width
                spacing: 5
                Text { text: "YOUR ITEM \u00b7 TAP A MOD"; color: Theme.text(); font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 2 }
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: "Tap the mod to change. \u201cKeep\u201d marks one that must not be hit: ways that may hit it go down the list."
                    color: Theme.muted(); font.family: Theme.body; font.pixelSize: 11
                }
                Repeater {
                    model: [["p", "PREFIXES"], ["s", "SUFFIXES"]]
                    delegate: Column {
                        id: sideCol
                        required property var modelData
                        width: leftCol.width
                        spacing: 4
                        topPadding: 4
                        Text { text: sideCol.modelData[1]; color: Theme.dim(); font.family: Theme.display; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 2 }
                        Repeater {
                            model: view.item ? view.item.mods.length : 0
                            delegate: Rectangle {
                                id: modRow
                                required property int index
                                readonly property var m: view.item.mods[index]
                                readonly property bool sel: !!view.store && view.store.modAt === index
                                readonly property bool kept: !!view.store && !!view.store.modKeepAt[index]
                                readonly property var lv: view.levels[index] || null
                                visible: m.t === sideCol.modelData[0]
                                width: sideCol.width
                                height: visible ? 30 : 0
                                color: sel ? Qt.rgba(224 / 255, 165 / 255, 38 / 255, 0.10) : kept ? Qt.rgba(127 / 255, 220 / 255, 154 / 255, 0.07) : "transparent"
                                border.color: sel ? Theme.accent() : kept ? "#7fdc9a" : m.desecrated ? Qt.rgba(155 / 255, 107 / 255, 232 / 255, 0.6) : m.fractured ? "#4fa8ff" : Qt.rgba(1, 1, 1, 0.12)
                                Rectangle { visible: modRow.sel; width: 3; height: parent.height; color: Theme.accent() }
                                PressArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: view.store.tapMod(modRow.index) }
                                Text {
                                    anchors.left: parent.left; anchors.leftMargin: 10
                                    anchors.right: kindTag.left; anchors.rightMargin: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    text: modRow.m.lines.join(", ").replace(/\((-?[\d.]+)-(-?[\d.]+)\)/g, "")
                                    color: modRow.sel ? Theme.text() : Theme.textSoft()
                                    font.family: Theme.body; font.pixelSize: 12; font.weight: modRow.sel ? Font.DemiBold : Font.Normal
                                }
                                Text {
                                    id: kindTag
                                    anchors.right: tierText.left; anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modRow.m.fractured ? "FRACTURED" : modRow.m.desecrated ? "DESECRATED" : modRow.m.crafted ? "CRAFTED" : ""
                                    color: modRow.m.fractured ? "#4fa8ff" : modRow.m.desecrated ? Theme.purpleText : Theme.accent()
                                    font.family: Theme.display; font.pixelSize: 9; font.weight: Font.Bold; font.letterSpacing: 1.2
                                }
                                Text {
                                    id: tierText
                                    anchors.right: keepChip.left; anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (modRow.lv && modRow.lv.tier !== null ? "T" + modRow.lv.tier : "T?") + " \u00b7 lvl " + (modRow.lv && modRow.lv.level !== null ? modRow.lv.level : "?")
                                    color: Theme.muted()
                                    font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 1
                                }
                                Rectangle {
                                    id: keepChip
                                    anchors.right: parent.right; anchors.rightMargin: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 44; height: 20
                                    color: modRow.kept ? Qt.rgba(127 / 255, 220 / 255, 154 / 255, 0.18) : "transparent"
                                    border.color: modRow.kept ? "#7fdc9a" : Qt.rgba(1, 1, 1, 0.16)
                                    Text { anchors.centerIn: parent; text: "KEEP"; color: modRow.kept ? "#7fdc9a" : Theme.muted(); font.family: Theme.display; font.pixelSize: 9; font.weight: Font.Bold; font.letterSpacing: 1.2 }
                                    PressArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: view.store.keepMod(modRow.index) }
                                }
                            }
                        }
                    }
                }
                Text {
                    width: parent.width
                    topPadding: 4
                    wrapMode: Text.WordWrap
                    text: view.levelNote
                    color: Theme.muted(); font.family: Theme.body; font.pixelSize: 11
                }
            }
        }

        WheelScroll { flick: leftSide; step: 80 }
        }

        Rectangle { width: 1; height: parent.height; color: Theme.divider }

        // The ways for the tapped mod.
        Item {
        width: parent.width - 440 - 1 - parent.spacing * 2
        height: parent.height
        Flickable {
            id: rightSide
            anchors.fill: parent
            contentHeight: rightCol.implicitHeight + 8
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: rightCol
                width: rightSide.width
                spacing: 6
                Text {
                    width: parent.width
                    visible: !view.mw
                    wrapMode: Text.WordWrap
                    text: "Tap a mod on the left: every way to remove it, swap it or make it better shows here."
                    color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 13
                }
                Text {
                    visible: !!view.mw
                    width: parent.width; elide: Text.ElideRight
                    text: view.mw ? "WAYS FOR: " + view.mw.name.toUpperCase() : ""
                    color: Theme.text(); font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 2
                }
                Row {
                    visible: !!view.mw
                    spacing: 6
                    Repeater {
                        model: [["remove", "Remove it"], ["swap", "Swap for something new"], ["better", "Make it better"]]
                        delegate: Chip {
                            required property var modelData
                            text: modelData[1] + (view.mw ? " (" + view.mw[modelData[0]].length + ")" : "")
                            on: !!view.store && view.store.modMode === modelData[0]
                            onClicked: { view.store.modMode = modelData[0]; view.store.modWay = "" }
                        }
                    }
                }
                Repeater {
                    model: view.mw ? view.mw[view.store.modMode] : []
                    delegate: Rectangle {
                        id: wayRow
                        required property var modelData
                        required property int index
                        readonly property bool shown: !!view.store.modShown && view.store.modShown.id === modelData.id
                        readonly property bool works: modelData.chance !== null
                        width: rightCol.width
                        height: Math.max(58, wayText.implicitHeight + 18)
                        color: shown ? Qt.rgba(224 / 255, 165 / 255, 38 / 255, 0.05) : Theme.tint(0.025)
                        border.color: shown ? Theme.accent() : Qt.rgba(1, 1, 1, 0.08)
                        opacity: works ? 1 : 0.6
                        PressArea { anchors.fill: parent; onClicked: view.store.modWay = wayRow.modelData.id }
                        Column {
                            id: useCol
                            x: 10; width: 230
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3
                            Text { width: parent.width; wrapMode: Text.WordWrap; text: wayRow.modelData.label; color: Theme.text(); font.family: Theme.body; font.pixelSize: 13; font.weight: Font.DemiBold }
                            Row {
                                spacing: 6
                                Repeater {
                                    model: wayRow.modelData.use
                                    delegate: ItemPicture { required property var modelData; store: view.pictures; url: view.iconOf(modelData.name); box: 20 }
                                }
                            }
                        }
                        Column {
                            id: hitCol
                            anchors.left: useCol.right; anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 110
                            spacing: 4
                            Text { text: !wayRow.works ? "refused now" : wayRow.modelData.sure ? "sure" : CK.oneIn(wayRow.modelData.chance); color: Theme.text(); font.family: Theme.body; font.pixelSize: 12; font.weight: Font.DemiBold }
                            Rectangle {
                                width: parent.width; height: 5; color: Qt.rgba(1, 1, 1, 0.08)
                                Rectangle { height: parent.height; width: parent.width * (wayRow.modelData.chance || 0); color: (wayRow.modelData.chance || 0) >= 0.99 ? "#7fdc9a" : (wayRow.modelData.chance || 0) >= 0.3 ? Theme.accent() : Theme.red }
                            }
                        }
                        Column {
                            id: costCol
                            anchors.left: hitCol.right; anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 100
                            readonly property var parts: wayRow.modelData.cost === null ? [] : view.amount(wayRow.modelData.cost).split(" \u00b7 ")
                            Text { anchors.right: parent.right; text: costCol.parts.length ? "~" + costCol.parts[0] + (wayRow.modelData.sure || !wayRow.works ? "" : " a try") : "price ?"; color: Theme.text(); font.family: Theme.body; font.pixelSize: 12; font.weight: Font.DemiBold }
                            Text { anchors.right: parent.right; visible: costCol.parts.length > 1; text: costCol.parts.slice(1).join(" \u00b7 "); color: Theme.muted(); font.family: Theme.body; font.pixelSize: 11 }
                        }
                        Text {
                            id: wayText
                            anchors.left: costCol.right; anchors.leftMargin: 14
                            anchors.right: planChip.left; anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            wrapMode: Text.WordWrap
                            textFormat: Text.StyledText
                            text: wayRow.modelData.text + (wayRow.modelData.warn ? " <font color=\"#e8b86a\">" + wayRow.modelData.warn + "</font>" : "")
                                + (wayRow.modelData.risk.length ? " <font color=\"#d6453d\">Can hit what you keep: " + wayRow.modelData.risk.join(", ") + ".</font>" : "")
                            color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 11
                        }
                        Chip {
                            id: planChip
                            anchors.right: parent.right; anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            visible: wayRow.works
                            text: "Plan this"
                            on: wayRow.shown
                            onClicked: { view.store.planChange(wayRow.modelData.id); view.planned() }
                        }
                    }
                }
                // What does not work, and why.
                Repeater {
                    model: view.mw ? view.mw.off : []
                    delegate: Rectangle {
                        required property var modelData
                        width: rightCol.width
                        height: Math.max(34, offText.implicitHeight + 14)
                        color: "transparent"
                        border.color: Qt.rgba(1, 1, 1, 0.06)
                        Text { id: offName; x: 10; width: 230; anchors.verticalCenter: parent.verticalCenter; wrapMode: Text.WordWrap; text: modelData.label; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 12; font.weight: Font.DemiBold }
                        Text { id: offText; anchors.left: offName.right; anchors.leftMargin: 12; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; wrapMode: Text.WordWrap; text: "Not here: " + modelData.off; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 11 }
                    }
                }
                // The chosen way as cards: now, and after it.
                Text {
                    visible: !!view.store && !!view.store.modCards
                    topPadding: 6
                    text: "IN PICTURES: " + (view.store && view.store.modShown ? view.store.modShown.label.toUpperCase() : "")
                    width: parent.width; elide: Text.ElideRight
                    color: Theme.muted(); font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 2
                }
                Row {
                    visible: !!view.store && !!view.store.modCards
                    spacing: 12
                    CraftCard { width: 206; start: view.store && view.store.modCards ? view.store.modCards.start : null; pictures: view.pictures }
                    CraftCard { width: 206; step: view.store && view.store.modCards ? view.store.modCards.step : null; num: "1"; selected: true; pictures: view.pictures; iconOf: view.iconOf; amount: view.amount }
                }
                Text {
                    width: parent.width
                    topPadding: 6
                    wrapMode: Text.WordWrap
                    text: "Chances count every mod the currency can take as equally likely: an estimate, the game's real weights are not public. Prices from poe.ninja (30 minutes). \u201cPlan this\u201d puts the way first in your ROUTE; it can be skipped there."
                    color: Theme.dim(); font.family: Theme.body; font.pixelSize: 11
                }
            }
        }
        WheelScroll { flick: rightSide; step: 80 }
        }
    }
}
