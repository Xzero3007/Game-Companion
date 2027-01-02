import QtQuick
import ".."
import "../theme.js" as Theme
import "guidekit.js" as GK

// The Simulacrum's shards to try out: one before each wave from the second
// on, and what then works on every wave.
Column {
    id: waves
    property int count: 7
    property var store: null
    property var icons: ({})
    /// What was taken before waves 2, 3, ...: "a", "p", "e" or "".
    property var choices: ["p", "p", "", "", "", ""]
    readonly property var shards: [["a", "@sim_apex", "Apex Predators"], ["p", "@sim_pure", "Pure Emotions"], ["e", "@sim_esc", "Escalating Threats"]]
    function choose(i, id) { const c = choices.slice(); c[i] = c[i] === id ? "" : id; choices = c }
    spacing: 4
    Flow {
        width: parent.width
        spacing: 6
        Repeater {
            model: [["Only monsters", "pppppp"], ["Only bosses", "aaaaaa"], ["First monsters, late harder rules", "ppppee"], ["Clear", "------"]]
            delegate: Chip {
                required property var modelData
                text: modelData[0]
                on: waves.choices.map((c) => c || "-").join("") === modelData[1]
                onClicked: waves.choices = modelData[1].split("").map((c) => c === "-" ? "" : c)
            }
        }
    }
    Repeater {
        model: waves.count
        delegate: Rectangle {
            id: wave
            required property int index
            readonly property var adds: GK.wave(waves.choices, index + 1)
            width: waves.width
            height: 46
            color: Qt.rgba(1, 1, 1, 0.04)
            Rectangle { width: 2; height: parent.height; color: Theme.edge }
            HeadText { x: 14; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 15; color: Theme.text(); text: "WAVE " + (wave.index + 1) }
            Row {
                x: 96
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                visible: wave.index > 0
                Repeater {
                    model: waves.shards
                    delegate: Rectangle {
                        id: shard
                        required property var modelData
                        readonly property bool on: waves.choices[wave.index - 1] === modelData[0]
                        width: 38
                        height: 38
                        color: "#0f0f13"
                        border.color: on ? Theme.accent() : mouse.containsMouse ? Theme.muted() : Theme.edge
                        border.width: on ? 2 : 1
                        GuidePicture { anchors.centerIn: parent; box: 30; opacity: shard.on ? 1 : 0.45; name: shard.modelData[1]; store: waves.store; icons: waves.icons }
                        PressArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: waves.choose(wave.index - 1, shard.modelData[0]) }
                        Accessible.role: Accessible.Button
                        Accessible.name: shard.modelData[2] + " before wave " + (wave.index + 1)
                    }
                }
            }
            NoteText { x: 96; visible: wave.index === 0; anchors.verticalCenter: parent.verticalCenter; color: Theme.dim(); text: "No choice yet" }
            Row {
                x: 234
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                NoteText { visible: wave.index > 0 && wave.adds.a + wave.adds.p + wave.adds.e === 0; anchors.verticalCenter: parent.verticalCenter; color: Theme.dim(); text: "as it is" }
                Repeater {
                    model: [["a", "boss", "bosses"], ["p", "× more packs", "× more packs"], ["e", "modifier", "modifiers"]].filter((k) => wave.adds[k[0]] > 0)
                    delegate: Rectangle {
                        id: sign
                        required property var modelData
                        readonly property int n: wave.adds[modelData[0]]
                        width: signText.implicitWidth + 16
                        height: 26
                        color: Theme.tint(0.1)
                        border.color: Theme.edge
                        NoteText { id: signText; anchors.centerIn: parent; wrapMode: Text.NoWrap; color: Theme.text(); text: (sign.modelData[0] === "p" ? sign.n + " " : "+" + sign.n + " ") + sign.modelData[sign.n === 1 ? 1 : 2] }
                    }
                }
            }
        }
    }
}
