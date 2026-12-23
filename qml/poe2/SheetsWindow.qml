import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// The cheat sheets (MN, 2026-12-23): their key shows them over the game and
// hides them again. Nothing animates.
Panel {
    id: win
    closesLocked: true
    focus: true
    Keys.onEscapePressed: closeClicked()
    panelId: "poe2-sheets"
    title: "Sheets"
    tag: "PoE 2"
    width: 460
    minWidth: 400
    maxWidth: 900
    stretchy: true
    minGrow: -160
    maxGrow: 700
    pinnable: false

    property var store: null
    readonly property string tab: store ? store.tab : "resistances"
    readonly property int most: Math.max(200, 420 + win.grow)

    Column {
        width: parent.width
        spacing: 12
        WindowTabs {
            tabs: [["resistances", "Resistances"], ["rewards", "Rewards"], ["waystones", "Waystones"], ["notes", "My notes"]]
            current: win.tab
            onPicked: (id) => win.store.pickTab(id)
        }
        // Each act's penalty and what to have by then.
        Column {
            width: parent.width
            visible: win.tab === "resistances"
            Item {
                width: parent.width
                height: 24
                HeadText { anchors.verticalCenter: parent.verticalCenter; text: "WHERE" }
                HeadText { anchors.verticalCenter: parent.verticalCenter; x: parent.width - 246; text: "TAKES OFF" }
                HeadText { anchors.verticalCenter: parent.verticalCenter; x: parent.width - 160; text: "YOU WANT" }
            }
            Repeater {
                model: win.store ? win.store.table : []
                delegate: Item {
                    id: act
                    required property var modelData
                    required property int index
                    readonly property bool here: win.store.hereRow === index
                    width: parent.width
                    height: 34
                    NoteText { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 14; font.weight: act.here ? Font.DemiBold : Font.Normal; color: act.here ? Theme.accent() : Theme.textSoft(); text: act.modelData.where }
                    NumberText { anchors.verticalCenter: parent.verticalCenter; x: parent.width - 246; color: act.modelData.off > 0 ? Theme.red : Theme.muted(); text: act.modelData.off > 0 ? "−" + act.modelData.off + "%" : "0" }
                    NoteText { anchors.verticalCenter: parent.verticalCenter; x: parent.width - 160; width: 160; font.pixelSize: 13; color: act.here ? Theme.accent() : Theme.text(); text: act.modelData.want }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                }
            }
            NoteText { width: parent.width; topPadding: 10; color: Theme.muted(); text: (win.store && win.store.hereRow >= 0 ? "Gold: where you are now. " : "") + "The game takes this off fire, cold and lightning resistance. Chaos resistance is never lowered." }
        }
        // What the campaign gives for good.
        Item {
            width: parent.width
            height: Math.min(win.most, rewardColumn.height)
            visible: win.tab === "rewards"
            clip: true
            WheelScroll { flick: rewardFlick }
            Flickable {
                id: rewardFlick
                anchors.fill: parent
                contentHeight: rewardColumn.height
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: rewardColumn
                    width: parent.width
                    Repeater {
                        model: win.tab === "rewards" && win.store ? win.store.rewards : []
                        delegate: Column {
                            id: actRewards
                            required property var modelData
                            width: rewardColumn.width
                            HeadText { topPadding: 8; bottomPadding: 4; text: "ACT " + actRewards.modelData.act; color: win.store.hereRow === actRewards.modelData.act - 1 ? Theme.accent() : Theme.muted() }
                            Repeater {
                                model: actRewards.modelData.list
                                delegate: Item {
                                    id: gift
                                    required property var modelData
                                    width: rewardColumn.width
                                    height: giftText.height + 10
                                    HudIcon { y: 7; visible: gift.modelData.done; name: "check"; size: 14; color: Theme.accent() }
                                    Column {
                                        id: giftText
                                        x: 24
                                        y: 5
                                        width: parent.width - 24
                                        NoteText { width: parent.width; color: gift.modelData.done ? Theme.muted() : Theme.accentLight(); text: gift.modelData.gives }
                                        NoteText { width: parent.width; color: gift.modelData.done ? Theme.dim() : Theme.textSoft(); text: gift.modelData.what + " (" + gift.modelData.zone + ")" }
                                    }
                                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                                }
                            }
                        }
                    }
                }
            }
        }
        // Waystones in short, and what your build should not run.
        Item {
            width: parent.width
            height: Math.min(win.most, stoneColumn.height)
            visible: win.tab === "waystones"
            clip: true
            WheelScroll { flick: stoneFlick }
            Flickable {
                id: stoneFlick
                anchors.fill: parent
                contentHeight: stoneColumn.height
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: stoneColumn
                    width: parent.width
                    spacing: 6
                    HeadText { text: "THE TIERS" }
                    NoteText { width: parent.width; text: "Tier 1 is an area of level 65. Each tier is one level more: tier 15 is level 79, tier 16 level 80. Three waystones of one tier become one of the next at the Reforging Bench." }
                    HeadText { topPadding: 6; text: "WHAT THE NUMBERS MEAN" }
                    NoteText { width: parent.width; text: "Pack Size: more monsters in each group. Magic and Rare Monsters: more of them, so more loot. Item Rarity: better drops. Waystone Drop Chance: how well you keep your stock up. More mods on the stone raise all of these and make the map harder." }
                    HeadText { topPadding: 6; text: "BETTER NOT FOR YOUR BUILD" }
                    NoteText { visible: !!win.store && win.store.avoid.length === 0; width: parent.width; color: Theme.muted(); text: "Nothing known. Load your build in the planner, or tick what fits you in the Waystones window." }
                    Repeater {
                        model: win.tab === "waystones" && win.store ? win.store.avoid : []
                        delegate: Item {
                            id: bad
                            required property var modelData
                            width: stoneColumn.width
                            height: badText.height + 10
                            Column {
                                id: badText
                                y: 5
                                width: parent.width
                                NoteText { width: parent.width; color: Theme.text(); text: bad.modelData.text }
                                NoteText { width: parent.width; visible: text !== ""; color: Theme.muted(); text: bad.modelData.why }
                            }
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                        }
                    }
                }
            }
        }
        // The person's own notes and pictures.
        Item {
            width: parent.width
            height: Math.min(win.most, noteColumn.height)
            visible: win.tab === "notes" && noteColumn.height > 0
            clip: true
            WheelScroll { flick: noteFlick }
            Flickable {
                id: noteFlick
                anchors.fill: parent
                contentHeight: noteColumn.height
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: noteColumn
                    width: parent.width
                    spacing: 8
                    Repeater {
                        // A number, so that writing keeps the field (its
                        // text is read once).
                        model: win.store ? win.store.notes.length : 0
                        delegate: Rectangle {
                            id: note
                            required property int index
                            readonly property var it: win.store.notes[index] || ({})
                            readonly property string pic: it.pic || ""
                            width: noteColumn.width
                            height: pic ? picture.height + 12 : edit.height + 16
                            color: Qt.rgba(1, 1, 1, 0.03)
                            border.color: edit.activeFocus ? Theme.accent() : "transparent"
                            TextEdit {
                                id: edit
                                visible: note.pic === ""
                                x: 10
                                y: 8
                                width: parent.width - 60
                                wrapMode: TextEdit.Wrap
                                textFormat: TextEdit.PlainText
                                color: Theme.text()
                                selectionColor: Theme.accent()
                                selectedTextColor: "#0c0c0f"
                                font.family: Theme.body
                                font.pixelSize: 13
                                Component.onCompleted: text = note.it.text || ""
                                onEditingFinished: win.store.setText(note.index, text)
                                NoteText { visible: edit.text === ""; color: Theme.dim(); font: edit.font; text: "Write here…" }
                                Accessible.name: "Note " + (note.index + 1)
                            }
                            Image {
                                id: picture
                                visible: note.pic !== ""
                                x: 6
                                y: 6
                                width: Math.min(sourceSize.width, parent.width - 56)
                                height: sourceSize.width > 0 ? width * sourceSize.height / sourceSize.width : 24
                                asynchronous: true
                                fillMode: Image.PreserveAspectFit
                                source: note.pic ? Poe2Files.sheet(note.pic) : ""
                                NoteText { visible: note.pic !== "" && picture.source == ""; color: Theme.muted(); text: "This picture is gone." }
                            }
                            Column {
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 6
                                spacing: 2
                                IconButton { visible: note.index > 0; icon: "up"; tip: "Move up"; width: 26; height: 26; onClicked: { win.commit(); win.store.move(note.index); win.renew() } }
                                IconButton { icon: "trash"; tip: "Remove"; width: 26; height: 26; onClicked: { win.commit(); win.store.drop(note.index); win.renew() } }
                            }
                        }
                    }
                }
            }
        }
        NoteText { visible: win.tab === "notes" && !!win.store && win.store.notes.length === 0; width: parent.width; color: Theme.muted(); text: "Your own sheets: a text, or a picture such as a boss's attacks or a layout you copied." }
        NoteText { visible: text !== ""; width: parent.width; color: Theme.red; text: win.store && win.tab === "notes" ? win.store.error : "" }
        Row {
            visible: win.tab === "notes"
            spacing: 8
            TextButton { text: "+ Text"; height: 30; onClicked: win.store.add({ text: "" }) }
            TextButton { text: "+ Copied picture"; height: 30; onClicked: win.store.pastePicture(nativeWindow) }
            TextButton { text: "+ Picture file"; height: 30; onClicked: Poe2Files.pick("picture") }
        }
    }
    /// Takes the text being written before the list changes.
    function commit() { win.forceActiveFocus() }
    /// The delegates read their text once: made anew after a move.
    function renew() { const n = store.notes; store.notes = []; store.notes = n }
}
