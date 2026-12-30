import QtQuick
import "theme.js" as Theme

// "LINK COPIED" for a moment, where a link to share went on the clipboard
// (MN, 2026-12-30). Nothing is sent: the person pastes it where they like.
Rectangle {
    id: note
    property string text: "LINK COPIED"
    /// Puts `link` on the clipboard and says so; an empty one says why not.
    function copy(link, what) {
        if (!link) { text = "NO LINK FOR THIS"; shown.restart(); return }
        nativeWindow.copyText(link)
        text = (what || "LINK") + " COPIED"
        shown.restart()
    }
    visible: shown.running
    z: 60
    width: noteText.implicitWidth + 24
    height: 28
    color: Qt.rgba(0, 0, 0, 0.85)
    Timer { id: shown; interval: 1500 }
    Text {
        id: noteText
        style: Theme.textStyle(); styleColor: Theme.shadow
        anchors.centerIn: parent
        text: note.text
        color: Theme.accent()
        font.family: Theme.display
        font.pixelSize: 13
        font.weight: Font.Bold
        font.letterSpacing: 1.5
    }
}
