import QtQuick
import "../theme.js" as Theme

// A small capitals header in PoE 2's windows.
Text {
    color: Theme.muted()
    font.family: Theme.display
    font.pixelSize: 12
    font.weight: Font.Bold
    font.letterSpacing: 1.6
    style: Theme.textStyle(); styleColor: Theme.shadow
}
