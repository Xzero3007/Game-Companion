import QtQuick
import "../theme.js" as Theme

// Running text in PoE 2's windows.
Text {
    color: Theme.textSoft()
    font.family: Theme.body
    font.pixelSize: 12
    wrapMode: Text.WordWrap
    style: Theme.textStyle(); styleColor: Theme.shadow
}
