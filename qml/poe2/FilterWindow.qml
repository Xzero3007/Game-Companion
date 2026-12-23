import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme
import "filterkit.js" as FK

// The loot filter helper (MN, 2026-12-23): copy an item, see what your
// filter does with it and why, and set your own rule for it with a
// picture of before and after. Nothing animates.
Panel {
    id: win
    closesLocked: true
    focus: true
    Keys.onEscapePressed: closeClicked()
    panelId: "poe2-filter"
    title: "Loot filter"
    tag: "PoE 2"
    width: 640
    minWidth: 560
    maxWidth: 900
    pinnable: false

    property var store: null
    /// The item database's pictures (PriceStore), or null.
    property var pictures: null
    readonly property var it: store ? store.item : null
    readonly property var now: store && store.view && store.view.now ? store.view.now : null
    readonly property var pick: store ? store.pick : null
    readonly property var look: pick ? pick.look : null
    readonly property var own: store && store.view && store.view.own ? store.view.own : []

    component Lying: Rectangle {
        property var look: null
        readonly property bool there: !!look && look.show
        width: Math.min(label.implicitWidth + 26, 280)
        height: label.implicitHeight + 10
        color: there ? FK.qt(look.ground) : "transparent"
        border.color: there ? (look.border ? FK.qt(look.border) : "transparent") : Theme.dim()
        border.width: there && look.size >= 40 ? 2 : 1
        Text {
            id: label
            anchors.centerIn: parent
            width: Math.min(implicitWidth, 254)
            elide: Text.ElideRight
            text: win.it ? win.it.base : ""
            color: !parent.there ? Theme.dim() : parent.look.text ? FK.qt(parent.look.text) : FK.ink(win.it)
            font.family: Theme.body
            // The game's 18 to 45 as it looks at this size.
            font.pixelSize: parent.there ? Math.round((parent.look.size || 32) * 0.45) : 13
            font.strikeout: !parent.there
        }
    }
    component Swatches: Row {
        id: swatches
        property var tints: []
        property string value: ""
        property string what: ""
        signal chosen(string tint)
        spacing: 5
        Repeater {
            model: swatches.tints
            delegate: Rectangle {
                id: swatch
                required property string modelData
                width: 24; height: 24
                color: modelData
                border.color: swatches.value === modelData ? Theme.accent() : "#55525e"
                border.width: swatches.value === modelData ? 3 : 1
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: swatches.chosen(swatch.modelData) }
                Accessible.role: Accessible.RadioButton
                Accessible.name: swatches.what + " " + modelData
                Accessible.checked: swatches.value === modelData
            }
        }
    }

    Column {
        width: parent.width
        spacing: 12
        // Which filter.
        Row {
            width: parent.width
            spacing: 8
            HeadText { height: 24; verticalAlignment: Text.AlignVCenter; text: "YOUR FILTER" }
            NoteText {
                width: parent.width - 90 - chooseFile.width - (nextFile.visible ? nextFile.width + 8 : 0) - 16
                height: 24
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
                font.pixelSize: 13
                color: Theme.text()
                text: !win.store ? "" : win.store.file ? win.store.file.name + (win.store.file.active ? " (in use)" : "") + (win.store.file.online ? ", from the website" : "") : win.store.looked ? "none found" : "looking…"
            }
            Chip { id: nextFile; visible: !!win.store && win.store.filters.length > 1; text: "Next"; onClicked: win.store.nextFilter() }
            Chip { id: chooseFile; text: "Choose file"; onClicked: Poe2Files.pick("filter") }
        }
        NoteText {
            width: parent.width
            visible: !win.it
            font.pixelSize: 13
            text: "Point at an item in the game and press Ctrl+C: you see here whether your filter shows it, how, and why. Then set your own rule for it."
        }
        NoteText { width: parent.width; visible: text !== ""; color: Theme.red; text: win.store ? win.store.error : "" }
        // The item and what the filter does with it now.
        Rectangle {
            visible: !!win.it
            width: parent.width
            height: itemColumn.height + 20
            color: Qt.rgba(1, 1, 1, 0.03)
            Column {
                id: itemColumn
                x: 12
                y: 10
                width: parent.width - 180
                NumberText { width: parent.width; elide: Text.ElideRight; color: win.it ? FK.ink(win.it) : Theme.text(); text: win.it ? win.it.base : "" }
                NoteText { text: win.it ? (FK.hasRarity(win.it) ? win.it.rarity + " · " : "") + win.it["class"] + (win.it.level ? " · item level " + win.it.level : "") : "" }
                NoteText {
                    width: parent.width
                    visible: !!win.now
                    color: Theme.muted()
                    text: !win.now ? "" : win.now.line === 0 ? "No rule of your filter names it: the game shows it plain." : win.now.own ? "Your own rule decides this." : "Line " + win.now.line + " decides this: " + win.now.why
                }
                NoteText { width: parent.width; visible: !!win.now && win.now.unsure !== ""; color: Theme.dim(); font.pixelSize: 11; text: win.now ? win.now.unsure + " asks something a copied item does not say. It may decide first." : "" }
            }
            Column {
                anchors.right: parent.right
                anchors.rightMargin: 12
                y: 10
                HeadText { anchors.right: parent.right; text: "NOW IN THE GAME" }
                NumberText { anchors.right: parent.right; font.pixelSize: 18; color: win.now && !win.now.look.show ? Theme.red : Theme.text(); text: win.now ? FK.sizeWord(win.now.look) : "…" }
            }
        }
        // Before and after, as it lies on the ground.
        Rectangle {
            visible: !!win.it && !!win.now && !!win.look
            width: parent.width
            height: 104
            color: "#23262b"
            Item {
                width: parent.width / 2 - 16
                height: parent.height
                HeadText { anchors.horizontalCenter: parent.horizontalCenter; y: 10; text: "BEFORE" }
                Lying { anchors.horizontalCenter: parent.horizontalCenter; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: 10; look: win.now ? win.now.look : null }
            }
            HudIcon { anchors.centerIn: parent; name: "forward"; size: 20; color: Theme.accent() }
            Item {
                x: parent.width / 2 + 16
                width: parent.width / 2 - 16
                height: parent.height
                HeadText { anchors.horizontalCenter: parent.horizontalCenter; y: 10; color: Theme.accent(); text: "AFTER" }
                Lying { anchors.horizontalCenter: parent.horizontalCenter; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: 10; look: win.look }
            }
        }
        Row {
            visible: !!win.look && !!win.it
            width: parent.width
            spacing: 24
            Column {
                width: (parent.width - 24) / 2
                spacing: 8
                HeadText { text: "FOR WHICH ITEMS" }
                Flow {
                    width: parent.width
                    spacing: 6
                    Chip { height: 28; text: "Only this base"; on: !!win.pick && !win.pick.whole; onClicked: win.store.set((p) => { p.whole = false }) }
                    Chip { height: 28; text: win.it ? FK.scopeWord(win.it) : ""; on: !!win.pick && win.pick.whole; onClicked: win.store.set((p) => { p.whole = true }) }
                }
                HeadText { topPadding: 4; text: "SHOW IT" }
                Row {
                    spacing: 6
                    Chip { height: 28; text: "Show"; on: !!win.look && win.look.show; onClicked: win.store.set((p) => { p.look.show = true }) }
                    Chip { height: 28; text: "Hide"; on: !!win.look && !win.look.show; onClicked: win.store.set((p) => { p.look.show = false }) }
                }
                NoteText { width: parent.width; visible: !!win.look && !win.look.show && !!win.pick && win.pick.whole; color: Theme.red; text: "This hides every one of them, good ones too." }
            }
            Column {
                width: (parent.width - 24) / 2
                spacing: 8
                opacity: win.look && win.look.show ? 1 : 0.35
                enabled: !!win.look && win.look.show
                HeadText { text: "HOW IT LOOKS" }
                Row { spacing: 8; NoteText { width: 48; height: 24; verticalAlignment: Text.AlignVCenter; text: "Ground" } Swatches { what: "Ground"; tints: FK.GROUNDS; value: win.look ? win.look.ground : ""; onChosen: (t) => win.store.set((p) => { p.look.ground = t }) } }
                Row { spacing: 8; NoteText { width: 48; height: 24; verticalAlignment: Text.AlignVCenter; text: "Text" } Swatches { what: "Text"; tints: FK.TEXTS; value: win.look ? win.look.text : ""; onChosen: (t) => win.store.set((p) => { p.look.text = t }) } }
                Row {
                    spacing: 6
                    NoteText { width: 50; height: 28; verticalAlignment: Text.AlignVCenter; text: "Size" }
                    Chip { height: 28; text: "−"; onClicked: win.store.set((p) => { p.look.size = Math.max(18, p.look.size - 3) }) }
                    NumberText { width: 26; height: 28; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: win.look ? win.look.size : "" }
                    Chip { height: 28; text: "+"; onClicked: win.store.set((p) => { p.look.size = Math.min(45, p.look.size + 3) }) }
                }
                Flow {
                    width: parent.width
                    spacing: 6
                    Chip { height: 28; icon: "volume"; text: "Sound: " + (win.look && win.look.sound > 0 ? win.look.sound : "none"); on: !!win.look && win.look.sound > 0; onClicked: win.store.set((p) => { p.look.sound = (p.look.sound + 1) % 17 }) }
                    Chip { height: 28; icon: "map"; text: "Map icon: " + (win.look ? FK.word(FK.ICONS, win.look.icon) : ""); on: !!win.look && win.look.icon !== ""; onClicked: win.store.set((p) => { p.look.icon = FK.after(FK.ICONS, p.look.icon) }) }
                    Chip { height: 28; text: "Beam: " + (win.look ? FK.word(FK.BEAMS, win.look.beam) : ""); on: !!win.look && win.look.beam !== ""; onClicked: win.store.set((p) => { p.look.beam = FK.after(FK.BEAMS, p.look.beam) }) }
                }
            }
        }
        Row {
            width: parent.width
            spacing: 10
            TextButton { id: saveButton; visible: !!win.look && !!win.it; text: win.store && win.store.busy ? "Saving" : "Save"; height: 32; onClicked: win.store.save() }
            TextButton { id: undoButton; visible: !!win.store && !!win.store.view && win.store.view.undo === true; text: "Undo last change"; height: 32; onClicked: win.store.undo() }
            NoteText {
                width: parent.width - (saveButton.visible ? saveButton.width + 10 : 0) - (undoButton.visible ? undoButton.width + 10 : 0)
                color: win.store && win.store.note ? Theme.accentLight() : Theme.muted()
                text: win.store && win.store.note ? win.store.note + " Now paste /\u2060reloaditemfilter into the game's chat: it is copied." : "A copy of your filter is kept first. Save also copies /\u2060reloaditemfilter: paste it into the game's chat."
            }
        }
        // The rules made here.
        Column {
            width: parent.width
            visible: win.own.length > 0
            HeadText { bottomPadding: 4; text: "YOUR OWN RULES" }
            Repeater {
                model: win.own.slice(0, 8)
                delegate: Item {
                    id: ownRule
                    required property var modelData
                    width: win.width - 28
                    height: 30
                    NoteText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 110; wrapMode: Text.NoWrap; elide: Text.ElideRight; font.pixelSize: 13; text: (ownRule.modelData.look.show ? "Show " : "Hide ") + (ownRule.modelData.rarity ? ownRule.modelData.rarity.toLowerCase() + " " : "") + (ownRule.modelData.base || ownRule.modelData["class"].toLowerCase()) }
                    Chip { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: "Remove"; onClicked: win.store.drop(ownRule.modelData) }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                }
            }
            NoteText { visible: win.own.length > 8; color: Theme.dim(); text: "and " + (win.own.length - 8) + " more" }
        }
    }
    Connections { target: win.store; function onReloadWanted() { nativeWindow.copyText("/reloaditemfilter") } }
}
