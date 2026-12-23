import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// "Read my gear" (MN, 2026-12-23): a small window beside the game's
// inventory. Each worn item copied with Ctrl+C goes into the planner's
// build; nothing is searched meanwhile. Takes clicks also while locked.
Panel {
    id: win
    closesLocked: true
    focus: true
    Keys.onEscapePressed: closeClicked()
    panelId: "poe2-gear-reader"
    title: "Read my gear"
    tag: "PoE 2"
    width: 420
    pinnable: false
    property var store: null
    readonly property int count: store ? store.gearCount : 0

    Column {
        width: parent.width
        spacing: 12
        NoteText {
            width: parent.width
            font.pixelSize: 13
            text: win.store && !win.store.hasKept ? "First make or load a build in the planner: your gear is read into it." : "Open your inventory in the game, point at each item you wear and press Ctrl+C. Nothing is searched meanwhile."
        }
        Row {
            width: parent.width
            spacing: 12
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - counted.width - 12
                height: 6
                color: Theme.trackDark
                Rectangle { width: parent.width * win.count / 10; height: parent.height; color: Theme.accent() }
            }
            NumberText { id: counted; text: win.count + " of 10"; color: Theme.accentLight() }
        }
        Column {
            width: parent.width
            Repeater {
                model: win.store ? win.store.gearSlots : []
                delegate: Item {
                    id: row
                    required property var modelData
                    readonly property string name: win.store.gearRead[modelData.slot] || ""
                    readonly property bool next: win.store.gearNext === modelData.slot
                    readonly property bool skipped: !!win.store.gearSkipped[modelData.slot]
                    width: win.width - 28
                    height: 30
                    HudIcon { anchors.verticalCenter: parent.verticalCenter; name: row.name ? "check" : row.next ? "forward" : "minus"; size: 14; color: row.name || row.next ? Theme.accent() : Theme.dim() }
                    NoteText { x: 24; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 13; color: row.next ? Theme.text() : Theme.textSoft(); text: row.modelData.label }
                    NoteText { x: 140; width: parent.width - 140; anchors.verticalCenter: parent.verticalCenter; wrapMode: Text.NoWrap; elide: Text.ElideRight; font.pixelSize: 13; color: row.name ? "#ffff77" : row.next ? Theme.accent() : Theme.dim(); text: row.name || (row.next ? "hover it, press Ctrl+C" : row.skipped ? "left as it is" : "still missing") }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.store.gearWant = row.next && win.store.gearWant ? "" : row.modelData.slot }
                }
            }
        }
        NoteText { width: parent.width; visible: text !== ""; color: Theme.red; text: win.store ? win.store.gearError || win.store.error : "" }
        Row {
            spacing: 8
            TextButton { text: "Done"; onClicked: win.closeClicked() }
            TextButton { visible: !!win.store && win.store.gearNext !== ""; text: "Skip this slot"; onClicked: win.store.skipGear() }
        }
    }
}
