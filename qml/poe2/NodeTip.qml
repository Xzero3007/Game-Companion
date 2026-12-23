import QtQuick
import "../theme.js" as Theme

// What a point of the passive tree does, beside it as in the game (MN,
// 2026-12-23): its name with the liquid emotions that anoint it, its lines,
// whether it is taken, and below what a click would change. It takes no
// mouse input and stays inside its parent.
Item {
    id: tip
    property string name: ""
    property string kind: ""
    property var lines: []
    /// The emotions' names ("Envy") and their pictures ([{ url }]).
    property var recipe: []
    property var pictures: null
    /// Emotion -> the game's picture address.
    property var icons: ({})
    property bool taken: false
    property string takenText: taken ? "Allocated" : "Unallocated"
    property color takenTint: "#9a9aa0"
    /// The builds laid over the tree that have it too: [{ name, tint }].
    property var others: []
    property bool compared: false
    /// What a click does, and what it changes: [{ text, up }].
    property string click: ""
    property var changes: []
    /// The point's middle and how far the tip keeps from it.
    property real atX: 0
    property real atY: 0
    property real gap: 30

    readonly property bool grand: kind === "Keystone" || kind === "Notable"
    width: Math.min(parent ? parent.width - 16 : 420, Math.max(300, Math.min(460, Math.max(head.implicitWidth + 56, longest.width + 34))))
    height: body.y + body.implicitHeight + 14
    x: {
        const room = parent ? parent.width : 0
        const right = atX + gap
        return right + width <= room - 8 ? right : Math.max(8, atX - gap - width)
    }
    y: Math.max(8, Math.min((parent ? parent.height : 0) - height - 8, atY - 40))

    // The widest line sets the width (up to 460, then lines wrap).
    TextMetrics {
        id: longest
        font.family: Theme.body
        font.pixelSize: 14
        text: {
            let most = ""
            for (let i = 0; i < tip.lines.length; i++) {
                const parts = String(tip.lines[i]).split("\n")
                for (let k = 0; k < parts.length; k++) if (parts[k].length > most.length) most = parts[k]
            }
            return most
        }
    }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.92) }
    // The name's plate: the game's double frame.
    Rectangle {
        id: plate
        width: parent.width
        height: Math.max(42, head.implicitHeight + 16)
        color: "#15130f"
        border.width: 1
        border.color: "#8a7a55"
        Rectangle {
            anchors.fill: parent
            anchors.margins: 4
            color: "transparent"
            border.width: 1
            border.color: "#4d4430"
        }
        Row {
            id: head
            anchors.centerIn: parent
            spacing: 6
            Text {
                width: Math.min(implicitWidth, 404 - (tip.recipe.length > 0 ? 100 : 0))
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                anchors.verticalCenter: parent.verticalCenter
                text: tip.name
                color: tip.grand ? "#ffffff" : "#e6e2d6"
                font.family: Theme.body
                font.pixelSize: 18
                font.weight: Font.Medium
            }
            Repeater {
                model: tip.recipe
                delegate: ItemPicture {
                    required property string modelData
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    store: tip.pictures
                    url: tip.icons[modelData] || ""
                    box: 28
                }
            }
        }
    }
    Column {
        id: body
        x: 14
        y: plate.height + 12
        width: parent.width - 28
        spacing: 4
        Repeater {
            model: tip.lines
            delegate: Text {
                required property string modelData
                width: body.width
                wrapMode: Text.WordWrap
                text: modelData
                color: "#9a9aff"
                font.family: Theme.body
                font.pixelSize: 14
            }
        }
        Text {
            topPadding: 8
            width: parent.width
            wrapMode: Text.WordWrap
            text: tip.takenText
            color: tip.takenTint
            font.family: Theme.body
            font.pixelSize: 13
        }
        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            visible: tip.recipe.length > 0
            text: "Liquid Emotions: " + tip.recipe.join(", ")
            color: "#dcdce0"
            font.family: Theme.body
            font.pixelSize: 13
        }
        Repeater {
            model: tip.others
            delegate: Text {
                required property var modelData
                width: body.width
                elide: Text.ElideRight
                text: (tip.taken ? "Also in " : "In ") + modelData.name
                color: modelData.tint
                font.family: Theme.body
                font.pixelSize: 13
                font.weight: Font.Medium
            }
        }
        Text { visible: tip.compared && tip.taken && tip.others.length === 0; text: "Only in the open build"; color: "#fbe9a9"; font.family: Theme.body; font.pixelSize: 13 }
        Rectangle { visible: tip.click.length > 0; width: parent.width; height: 1; color: "#3a352a" }
        Text {
            width: parent.width
            visible: tip.click.length > 0
            wrapMode: Text.WordWrap
            text: tip.click
            color: Theme.muted()
            font.family: Theme.body
            font.pixelSize: 12
        }
        Flow {
            width: parent.width
            spacing: 10
            visible: tip.changes.length > 0
            Repeater {
                model: tip.changes
                delegate: Text {
                    required property var modelData
                    text: modelData.text
                    color: modelData.up ? "#7fdc9a" : "#ff8a7d"
                    font.family: Theme.body
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }
            }
        }
    }
}
