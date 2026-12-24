import QtQuick
import "../theme.js" as Theme

// A one-line text field in PoE 2's windows (a search, a name).
Rectangle {
    id: field
    property alias text: input.text
    property string placeholder: ""
    property int most: 60
    readonly property bool typing: input.activeFocus
    signal edited(string text)
    signal accepted(string text)
    /// Ready to type over what is there.
    function begin() { input.forceActiveFocus(); input.selectAll() }
    height: 30
    color: "transparent"
    border.color: input.activeFocus ? Theme.accent() : Theme.edge
    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 9
        anchors.rightMargin: 9
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.text()
        selectionColor: Theme.accent()
        selectedTextColor: "#0c0c0f"
        font.family: Theme.body
        font.pixelSize: 13
        maximumLength: field.most
        clip: true
        onTextEdited: field.edited(text)
        onAccepted: field.accepted(text)
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text.length === 0
            text: field.placeholder
            color: Theme.dim()
            font: input.font
        }
        Accessible.name: field.placeholder
    }
}
