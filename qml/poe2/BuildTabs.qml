import QtQuick
import ".."
import "../theme.js" as Theme

// The planner's builds as tabs under its head: the person's own first. A
// click opens one; the square lays it over the open one in its colour (in
// the tree, and beside it under COMPARE).
Flow {
    id: tabs
    property var store: null
    signal picked(string file)
    spacing: 6
    Repeater {
        model: tabs.store ? tabs.store.tabs : []
        delegate: Rectangle {
            id: tab
            required property var modelData
            readonly property color tint: modelData.open ? "#fbe9a9" : modelData.tint ? modelData.tint : "#6a6772"
            width: Math.min(name.implicitWidth, 240) + (box.visible ? 26 : 0) + (own.visible ? own.width + 8 : 0) + 24
            height: 30
            color: modelData.open ? Qt.rgba(1, 1, 1, 0.1) : area.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : Theme.card()
            border.color: modelData.open || modelData.tint ? tint : Theme.divider
            Rectangle { width: parent.width; height: 2; color: tab.tint; visible: tab.modelData.open || !!tab.modelData.tint }
            MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (!tab.modelData.open) tabs.picked(tab.modelData.file) }
            Accessible.role: Accessible.PageTab
            Accessible.name: modelData.name + (modelData.mine ? ", my build" : "")
            Rectangle {
                id: box
                visible: !tab.modelData.open
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 16; height: 16
                color: "transparent"
                border.width: 2
                border.color: tab.modelData.tint ? tab.tint : boxArea.containsMouse ? Theme.text() : "#6a6772"
                Rectangle { visible: !!tab.modelData.tint; anchors.centerIn: parent; width: 8; height: 8; color: tab.tint }
                MouseArea { id: boxArea; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tabs.store.toggle(tab.modelData.file) }
                Accessible.role: Accessible.CheckBox
                Accessible.checked: !!tab.modelData.tint
                Accessible.name: "Lay " + tab.modelData.name + " over the open build"
            }
            Row {
                x: 12 + (box.visible ? 24 : 0)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Rectangle {
                    id: own
                    visible: tab.modelData.mine
                    anchors.verticalCenter: parent.verticalCenter
                    width: ownText.implicitWidth + 10
                    height: 16
                    color: "#fbe9a9"
                    Text { id: ownText; anchors.centerIn: parent; text: "MINE"; color: "#14110a"; font.family: Theme.display; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1 }
                }
                Text {
                    id: name
                    width: Math.min(implicitWidth, 240)
                    elide: Text.ElideRight
                    text: tab.modelData.name
                    color: tab.modelData.open ? Theme.text() : tab.modelData.tint ? tab.tint : Theme.textSoft()
                    font.family: Theme.body
                    font.pixelSize: 13
                    font.weight: tab.modelData.open ? Font.DemiBold : Font.Normal
                }
            }
        }
    }
    TextButton {
        visible: !!tabs.store && tabs.store.open !== "" && tabs.store.open !== tabs.store.mine
        text: "This is my build"
        height: 30; pixelSize: 11; pad: 10
        onClicked: tabs.store.setMine(tabs.store.open)
    }
}
