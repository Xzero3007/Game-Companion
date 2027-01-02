import QtQuick
import ".."
import "../theme.js" as Theme
import "guidekit.js" as GK

// Numbered steps, with a drawing over them where the page has one: a click
// on a step (or on a place in the drawing) lights up what it is about.
Column {
    id: guide
    property var steps: []
    property var scene: null
    property var store: null
    property var icons: ({})
    property int step: 0
    spacing: 6

    Rectangle {
        id: board
        visible: guide.scene !== null
        width: parent.width
        height: laid.height
        color: "#0f0f13"
        border.color: Theme.divider
        readonly property var nodes: guide.scene ? guide.scene.nodes : []
        readonly property var laid: GK.board(guide.scene, width)
        function px(i) { return laid.at[i] ? laid.at[i][0] : 0 }
        function py(i) { return laid.at[i] ? laid.at[i][1] : 0 }
        Repeater {
            model: guide.scene ? guide.scene.links : []
            delegate: Rectangle {
                required property var modelData
                readonly property real x1: board.px(modelData[0])
                readonly property real y1: board.py(modelData[0])
                readonly property real dx: board.px(modelData[1]) - x1
                readonly property real dy: board.py(modelData[1]) - y1
                x: x1
                y: y1 - 1
                width: Math.sqrt(dx * dx + dy * dy)
                height: 2
                color: Theme.edge
                antialiasing: true
                transformOrigin: Item.Left
                rotation: Math.atan2(dy, dx) * 180 / Math.PI
            }
        }
        Repeater {
            model: board.nodes
            delegate: Item {
                id: node
                required property var modelData
                required property int index
                readonly property bool lit: modelData[4].indexOf(guide.step) >= 0
                x: board.px(index) - 26
                y: board.py(index) - 26
                width: 52
                height: 52
                Rectangle {
                    anchors.fill: parent
                    color: node.lit ? Qt.tint("#17171c", Theme.tint(0.16)) : "#17171c"
                    border.color: node.lit ? Theme.accent() : Theme.edge
                    border.width: node.lit ? 2 : 1
                }
                GuidePicture { anchors.centerIn: parent; box: 40; opacity: node.lit ? 1 : 0.55; name: node.modelData[2]; store: guide.store; icons: guide.icons }
                NoteText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height + 3
                    width: 108
                    horizontalAlignment: Text.AlignHCenter
                    maximumLineCount: 2
                    font.pixelSize: 12
                    font.weight: node.lit ? Font.DemiBold : Font.Normal
                    color: node.lit ? Theme.text() : Theme.dim()
                    text: node.modelData[3]
                }
                PressArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (node.modelData[4].length > 0 && !node.lit) guide.step = node.modelData[4][0] }
                Accessible.role: Accessible.Button
                Accessible.name: node.modelData[3]
            }
        }
    }
    Repeater {
        model: guide.steps
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool on: guide.scene !== null && guide.step === index
            width: guide.width
            height: words.implicitHeight + 18
            color: on ? Theme.tint(0.1) : mouse.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.04)
            Rectangle { width: 2; height: parent.height; color: row.on ? Theme.accent() : Theme.edge }
            Text {
                x: 2
                width: 40
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text: row.index + 1
                color: row.on ? Theme.accent() : Theme.muted()
                font.family: Theme.display
                font.pixelSize: 20
                font.weight: Font.Bold
            }
            Column {
                id: words
                x: 44
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 12
                spacing: 1
                NoteText { width: parent.width; color: row.on ? Theme.accentLight() : Theme.text(); font.pixelSize: 14; font.weight: Font.DemiBold; text: row.modelData[0] }
                NoteText { width: parent.width; font.pixelSize: 13; text: row.modelData[1] }
            }
            PressArea { id: mouse; anchors.fill: parent; enabled: guide.scene !== null; hoverEnabled: guide.scene !== null; cursorShape: Qt.PointingHandCursor; onClicked: guide.step = row.index }
        }
    }
}
