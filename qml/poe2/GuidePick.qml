import QtQuick
import ".."
import "../theme.js" as Theme

// One of several things, chosen by its picture: what it is, and its rows.
Column {
    id: pick
    property var choices: []
    property var store: null
    property var icons: ({})
    property int chosen: 0
    readonly property var current: choices[chosen] || ["", "", "", []]
    spacing: 8
    Flow {
        width: parent.width
        spacing: 6
        Repeater {
            model: pick.choices
            delegate: Rectangle {
                id: chip
                required property var modelData
                required property int index
                readonly property bool on: pick.chosen === index
                width: label.implicitWidth + (pic.has ? 48 : 24)
                height: 38
                color: on ? Theme.tint(0.14) : mouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.04)
                border.color: on ? Theme.accent() : Theme.edge
                GuidePicture { id: pic; x: 6; anchors.verticalCenter: parent.verticalCenter; box: 28; name: chip.modelData[1]; store: pick.store; icons: pick.icons }
                NoteText { id: label; x: pic.has ? 38 : 12; anchors.verticalCenter: parent.verticalCenter; wrapMode: Text.NoWrap; font.pixelSize: 13; font.weight: chip.on ? Font.DemiBold : Font.Normal; color: chip.on ? Theme.accentLight() : Theme.textSoft(); text: chip.modelData[0] }
                PressArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pick.chosen = chip.index }
                Accessible.role: Accessible.RadioButton
                Accessible.name: chip.modelData[0]
            }
        }
    }
    Rectangle {
        width: parent.width
        height: Math.max(84, head.implicitHeight + 24)
        color: "#0f0f13"
        border.color: Theme.divider
        GuidePicture { id: big; x: 14; anchors.verticalCenter: parent.verticalCenter; box: 60; name: pick.current[1]; store: pick.store; icons: pick.icons }
        Column {
            id: head
            x: big.has ? 90 : 14
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 14
            spacing: 2
            HeadText { width: parent.width; wrapMode: Text.WordWrap; color: Theme.accent(); font.pixelSize: 16; text: pick.current[0].toUpperCase() }
            NoteText { width: parent.width; color: Theme.text(); font.pixelSize: 14; text: pick.current[2] }
        }
    }
    GuideRows { width: parent.width; visible: rows.length > 0; rows: pick.current[3] || []; store: pick.store; icons: pick.icons }
}
