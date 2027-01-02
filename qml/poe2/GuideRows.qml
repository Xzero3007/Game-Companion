import QtQuick
import "../theme.js" as Theme

// Pictures with what they are, one under the other: [pic, "text"] or
// [pic, "Name", "text"].
Column {
    id: list
    property var rows: []
    property var store: null
    property var icons: ({})
    spacing: 3
    Repeater {
        model: list.rows
        delegate: Rectangle {
            id: line
            required property var modelData
            readonly property bool named: modelData.length > 2
            width: list.width
            height: Math.max(46, words.implicitHeight + 16)
            color: Qt.rgba(1, 1, 1, 0.04)
            Rectangle { width: 2; height: parent.height; color: Theme.edge }
            GuidePicture {
                id: pic
                x: 11
                anchors.verticalCenter: parent.verticalCenter
                box: 34
                name: line.modelData[0]
                store: list.store
                icons: list.icons
            }
            Column {
                id: words
                x: pic.has ? 56 : 14
                width: parent.width - x - 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                NoteText { visible: line.named; width: parent.width; color: Theme.text(); font.pixelSize: 14; font.weight: Font.DemiBold; text: line.named ? line.modelData[1] : "" }
                NoteText { width: parent.width; color: line.named ? Theme.textSoft() : Theme.text(); font.pixelSize: 13; text: line.modelData[line.named ? 2 : 1] }
            }
        }
    }
}
