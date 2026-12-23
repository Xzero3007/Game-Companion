import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// How the passive tree is drawn: the lines' width and the step numbers'
// size (MN, 2026-12-23). The same two sliders stand beside the tree, in
// STRONGER and under Settings → Plugins → Path of Exile 2.
Column {
    id: look
    spacing: 2
    readonly property var kept: { try { return JSON.parse(Poe2.prefs) } catch (e) { return {} } }

    component Setting: Item {
        id: one
        property string label
        property string key
        property int usual
        property int from
        property int to
        readonly property int now: Number(look.kept[key]) || usual
        width: look.width
        height: 26
        Text { width: 100; height: parent.height; verticalAlignment: Text.AlignVCenter; text: one.label; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12; style: Theme.textStyle(); styleColor: Theme.shadow }
        HudSlider {
            x: 104
            width: Math.min(220, parent.width - 104 - 50)
            anchors.verticalCenter: parent.verticalCenter
            from: one.from
            to: one.to
            stepSize: 5
            value: one.now
            onMoved: (v) => Poe2.setPref(one.key, String(Math.round(v / 5) * 5))
            Accessible.name: "Passive tree: " + one.label
        }
        Text { x: 104 + Math.min(220, parent.width - 154) + 8; height: parent.height; verticalAlignment: Text.AlignVCenter; text: one.now + " %"; color: Theme.accent(); font.family: Theme.body; font.pixelSize: 12; style: Theme.textStyle(); styleColor: Theme.shadow }
    }
    Setting { label: "Line width"; key: "treeLines"; usual: 55; from: 20; to: 150 }
    Setting { label: "Step numbers"; key: "treeNumbers"; usual: 80; from: 50; to: 150 }
}
