import QtQuick
import "../theme.js" as Theme

// A number or a short word that stands out in PoE 2's windows.
Text {
    color: Theme.text()
    font.family: Theme.display
    font.pixelSize: 16
    font.weight: Font.Bold
    style: Theme.textStyle(); styleColor: Theme.shadow
}
