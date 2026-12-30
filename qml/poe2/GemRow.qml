import QtQuick
import ".."
import "../theme.js" as Theme

// A skill with its supports as pictures: { name, mark }, mark "out" crossed
// out in red, "in" with a green plus, "new" ringed in `tint` (another
// build has it, the open one not) and, with `takes`, clickable.
Flow {
    id: gems
    property var list: []
    property var pictures: null
    property var icons: ({})
    property color tint: Theme.accent()
    property bool takes: false
    signal picked(int index)
    spacing: 5
    Repeater {
        model: gems.list
        delegate: Column {
            id: gem
            required property var modelData
            required property int index
            readonly property bool out: modelData.mark === "out"
            readonly property bool into: modelData.mark === "in"
            readonly property bool fresh: modelData.mark === "new"
            width: 78
            spacing: 3
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 52; height: 52
                radius: 26
                color: "#0a0f15"
                border.width: gem.out || gem.into || gem.fresh ? 2 : 1
                border.color: gem.out ? "#ff4b3e" : gem.into ? "#46d97a" : gem.fresh ? gems.tint : gem.index === 0 ? "#fbe9a9" : "#5d5644"
                ItemPicture {
                    anchors.centerIn: parent
                    store: gems.pictures
                    url: gems.icons[gem.modelData.name] || ""
                    box: 40
                    opacity: gem.out ? 0.45 : 1
                }
                // A gem without a picture: its first letter.
                Text { anchors.centerIn: parent; visible: !gems.icons[gem.modelData.name]; text: gem.modelData.name.charAt(0); color: Theme.muted(); font.family: Theme.display; font.pixelSize: 22; font.weight: Font.Bold }
                Rectangle {
                    visible: gem.out || gem.into
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: 18; height: 18; radius: 9
                    color: gem.out ? "#d12f24" : "#1f9a4d"
                    Text { anchors.centerIn: parent; text: gem.out ? "×" : "+"; color: "#ffffff"; font.family: Theme.body; font.pixelSize: 14; font.weight: Font.Bold }
                }
                PressArea {
                    anchors.fill: parent
                    enabled: gems.takes && gem.fresh
                    hoverEnabled: enabled
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: gems.picked(gem.index)
                    Accessible.name: "Take " + gem.modelData.name
                }
            }
            Text {
                width: parent.width
                Accessible.role: gems.takes && gem.fresh ? Accessible.Button : Accessible.StaticText
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: gem.modelData.name
                color: gem.out ? "#ff8a7d" : gem.into ? "#7fdc9a" : gem.fresh ? gems.tint : gem.index === 0 ? Theme.text() : Theme.textSoft()
                font.family: Theme.body
                // The longest gem names are one word.
                font.pixelSize: /\S{14,}/.test(text) ? 9 : 11
                font.strikeout: gem.out
            }
        }
    }
}
