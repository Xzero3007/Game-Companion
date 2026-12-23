import QtQuick
import "../theme.js" as Theme

// One of the three pictures of a proposal (MN, 2026-12-23: the state now,
// what to do, the result): a headed frame around what it shows.
Rectangle {
    id: pane
    property int number: 1
    property string title: ""
    property color tint: Theme.muted()
    default property alias content: inner.data
    /// The pane is as high as its content, the row makes all three alike.
    readonly property real needs: inner.y + inner.implicitHeight + 10
    color: Qt.rgba(0, 0, 0, 0.28)
    border.color: Theme.divider
    Rectangle { width: parent.width; height: 2; color: pane.tint }
    Rectangle {
        id: badge
        x: 10; y: 10
        width: 20; height: 20; radius: 10
        color: "transparent"
        border.color: pane.tint
        Text { anchors.centerIn: parent; text: pane.number; color: pane.tint; font.family: Theme.body; font.pixelSize: 11; font.weight: Font.Bold }
    }
    Text {
        anchors.left: badge.right
        anchors.leftMargin: 8
        anchors.verticalCenter: badge.verticalCenter
        text: pane.title
        color: pane.tint
        font.family: Theme.display
        font.pixelSize: 12
        font.weight: Font.Bold
        font.letterSpacing: 1.6
    }
    Column {
        id: inner
        x: 10
        y: 40
        width: parent.width - 20
        spacing: 6
    }
}
