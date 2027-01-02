import QtQuick
import "../theme.js" as Theme

// Pictures with a name and a few words, side by side.
Column {
    id: deck
    property var cards: []
    property var store: null
    property var icons: ({})
    readonly property int across: cards.length === 4 && width < 800 ? 2 : cards.length === 2 ? 2 : Math.max(1, Math.min(cards.length === 4 ? 4 : 3, Math.floor(width / 190)))
    readonly property var lines: {
        const out = []
        for (let i = 0; i < cards.length; i += across) out.push(cards.slice(i, i + across))
        return out
    }
    spacing: 6
    Repeater {
        model: deck.lines
        delegate: Row {
            id: row
            required property var modelData
            readonly property real tall: {
                let most = 0
                for (let i = 0; i < cells.count; i++) { const it = cells.itemAt(i); if (it) most = Math.max(most, it.need) }
                return most
            }
            spacing: 6
            Repeater {
                id: cells
                model: row.modelData
                delegate: Rectangle {
                    id: cell
                    required property var modelData
                    readonly property real need: words.implicitHeight + 20
                    width: (deck.width - 6 * (deck.across - 1)) / deck.across
                    height: Math.max(60, row.tall)
                    color: Qt.rgba(1, 1, 1, 0.04)
                    border.color: Theme.divider
                    GuidePicture {
                        id: pic
                        x: 10
                        y: 10
                        box: 40
                        name: cell.modelData[0]
                        store: deck.store
                        icons: deck.icons
                    }
                    Column {
                        id: words
                        x: pic.has ? 60 : 12
                        y: 10
                        width: parent.width - x - 10
                        spacing: 2
                        NoteText { width: parent.width; color: Theme.text(); font.pixelSize: 14; font.weight: Font.DemiBold; text: cell.modelData[1] }
                        NoteText { width: parent.width; font.pixelSize: 12; text: cell.modelData[2] }
                    }
                }
            }
        }
    }
}
