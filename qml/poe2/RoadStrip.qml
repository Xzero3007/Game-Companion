import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// The roadmap's small strip over the game: what to do now, what it gives
// for good, and whether the level fits the area. It changes only when the
// log names a new area or a level-up. Unlocked, it moves and "Done" ticks.
Panel {
    id: strip
    panelId: "poe2-roadmap-strip"
    title: "Roadmap"
    bare: true
    pinnable: false
    width: 360
    minWidth: 260
    maxWidth: 560

    property var store: null
    /// The followed build's store (its next step), or null.
    property var follow: null
    readonly property var n: store ? store.now : null

    MoveArea {
        width: strip.width
        height: column.height + 20
        enabled: !Companion.locked
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        target: strip
        onReleased: strip.remember()
    }
    Item {
        width: parent.width
        height: column.height + 20
        Rectangle { width: 3; height: parent.height; color: Theme.purple }
        Column {
            id: column
            x: 13
            y: 10
            width: parent.width - 26
            spacing: 4
            HeadText { width: parent.width; elide: Text.ElideRight; font.pixelSize: 11; text: strip.n ? (strip.n.passed ? "YOU PASSED THIS · ACT " : "DO THIS NOW · ACT ") + strip.n.act : "" }
            NumberText { width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 18; text: strip.n ? strip.n.title : "" }
            NoteText {
                width: parent.width
                visible: text !== ""
                text: !strip.n ? "" : strip.n.then ? "Then: " + strip.n.then.title + ", in " + strip.n.then.zone + "." : strip.n.task ? "In " + strip.n.zone + "." + (strip.n.gives ? " For good: " + strip.n.gives : "") : ""
            }
            NoteText { visible: text !== ""; width: parent.width; color: Theme.accentLight(); text: strip.follow && strip.follow.hint ? "Your build: " + strip.follow.hint : "" }
            Item {
                width: parent.width
                height: 24
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7
                    visible: !!strip.store && strip.store.state.level > 0
                    HeadText { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 11; text: "LEVEL" }
                    NumberText { anchors.verticalCenter: parent.verticalCenter; text: strip.store ? String(strip.store.state.level) : "" }
                    NoteText { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, column.width - 150); wrapMode: Text.NoWrap; elide: Text.ElideRight; text: strip.store && strip.store.here && strip.store.pace ? "area " + strip.store.here.l + ": " + strip.store.pace : "" }
                }
                Row {
                    anchors.right: parent.right
                    spacing: 4
                    visible: !Companion.locked
                    TextButton { visible: !!strip.n && !!strip.n.task; text: "Done"; height: 22; pad: 7; pixelSize: 11; onClicked: strip.store.next() }
                    TextButton { text: "×"; height: 22; pad: 7; pixelSize: 11; onClicked: strip.store.setStrip(false) }
                }
            }
        }
    }
}
