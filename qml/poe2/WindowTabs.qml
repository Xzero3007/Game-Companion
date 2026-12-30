import QtQuick
import ".."
import "../theme.js" as Theme

// The underlined tabs at the top of a PoE 2 window: `tabs` is
// [[id, label]], `current` the shown one's id.
Item {
    id: tabs
    property var tabs: []
    property string current: ""
    signal picked(string id)
    width: parent ? parent.width : 0
    height: 31
    Row {
        spacing: 22
        Repeater {
            model: tabs.tabs
            delegate: Item {
                id: tab
                required property var modelData
                readonly property bool on: tabs.current === modelData[0]
                width: label.implicitWidth
                height: 30
                Text {
                    id: label
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(tab.modelData[1]).toUpperCase()
                    color: tab.on ? Theme.accent() : (mouse.containsMouse ? Theme.text() : Theme.muted())
                    font.family: Theme.display
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    font.letterSpacing: 1.5
                    style: Theme.textStyle(); styleColor: Theme.shadow
                }
                Rectangle { visible: tab.on; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.accent() }
                PressArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tabs.picked(tab.modelData[0]) }
                Accessible.role: Accessible.PageTab
                Accessible.name: String(modelData[1])
            }
        }
    }
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.divider }
}
