import QtQuick
import "../theme.js" as Theme
import "tags.js" as Tags

// One mod tag as a small chip in its colour (qml/poe2/tags.js): the planner's
// GEAR MATH and CHARACTER and the price check show tags with it. `lit`: a
// worn jewel's Affinity counts this tag (filled, brighter).
Rectangle {
    id: chip
    property string text
    property bool lit: false
    /// The line may or may not have this tag: a "?" after it, dimmed.
    property bool unsure: false
    readonly property color tint: Tags.tint(text)
    width: chipText.implicitWidth + 10
    height: chipText.implicitHeight + 3
    color: Qt.rgba(tint.r, tint.g, tint.b, lit ? 0.30 : 0.10)
    border.width: 1
    border.color: Qt.rgba(tint.r, tint.g, tint.b, lit ? 1 : 0.45)
    Text {
        id: chipText
        anchors.centerIn: parent
        text: Tags.label(chip.text) + (chip.unsure ? " ?" : "")
        color: chip.tint
        font.family: Theme.body
        font.pixelSize: 10
        font.weight: chip.lit ? Font.DemiBold : Font.Normal
    }
    Accessible.role: Accessible.StaticText
    opacity: unsure ? 0.7 : 1
    Accessible.name: Tags.label(text) + " tag" + (unsure ? ", not certain" : lit ? ", counted by an Affinity" : "")
}
