import QtQuick
import "../theme.js" as Theme

// A min or max for a stat line of the price check, typed (needs the
// overlay unlocked for keys). Empty means no bound. The mouse wheel does
// not change it: the wheel over a field scrolls the list (MN, 2026-12-23).
Rectangle {
    id: field
    property var value: null
    property string placeholder: "min"
    /// Values with decimals (attacks per second, regeneration …).
    property bool dp: false
    property bool dimmed: false
    signal edited(var value)
    objectName: "rangeField"
    width: 46
    height: 22
    color: "#1b1a20"
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: input.activeFocus ? Theme.accent() : Theme.edge }

    function shown(v) { return v === null || v === undefined || v === "" ? "" : String(Math.round(v * 100) / 100) }
    function send(text) {
        const t = String(text).trim().replace(",", ".")
        if (t === "") { field.edited(null); return }
        const n = Number(t)
        if (!isNaN(n)) field.edited(dp ? Math.round(n * 100) / 100 : Math.round(n))
        else input.text = shown(field.value)
    }

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 5
        anchors.rightMargin: 5
        verticalAlignment: TextInput.AlignVCenter
        horizontalAlignment: TextInput.AlignRight
        text: field.shown(field.value)
        color: field.dimmed ? Theme.muted() : Theme.accent()
        selectionColor: Theme.accent()
        selectedTextColor: "#0c0c0f"
        font.family: Theme.display
        font.pixelSize: 13
        font.weight: Font.Bold
        maximumLength: 8
        clip: true
        validator: RegularExpressionValidator { regularExpression: /-?[0-9]*([.,][0-9]{0,2})?/ }
        onEditingFinished: if (text !== field.shown(field.value)) field.send(text)
        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text.length === 0 && !input.activeFocus
            text: field.placeholder
            color: Theme.dim()
            font.family: Theme.body
            font.pixelSize: 10
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
    }
}
