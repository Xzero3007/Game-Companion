import QtQuick
import ".."
import "../theme.js" as Theme

// The class picture on top of a PoE 2 window: one still picture, drawn once.
Item {
    id: head
    /// The ClassLook, or null.
    property var look: null
    /// The followed build's name, "" for none.
    property string following: ""
    readonly property var l: look ? look.now : null
    // Not "visible": that reads false inside a hidden parent.
    readonly property bool shown: l !== null && look.picture !== ""
    visible: shown
    height: shown ? 110 : 0
    clip: true
    Rectangle { anchors.fill: parent; color: "#131316" }
    Image {
        anchors.fill: parent
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        // The figure's upper half of the round picture.
        sourceClipRect: head.l ? Qt.rect(head.l.x + 100, head.l.y + 330, head.l.w - 200, 460) : Qt.rect(0, 0, 1, 1)
        source: head.shown ? head.look.picture : ""
    }
    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 26
        color: Qt.rgba(12 / 255, 12 / 255, 15 / 255, 0.78)
        HeadText { x: 10; anchors.verticalCenter: parent.verticalCenter; color: Theme.accentLight(); text: head.look ? head.look.ascendancy.toUpperCase() : "" }
        NoteText { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 11; color: Theme.textSoft(); text: head.following ? "following " + head.following : "" }
    }
}
