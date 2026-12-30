import QtQuick
import "theme.js" as Theme

// The MouseArea of everything that is clicked: what it sits in is seen to
// go in while pressed (a little smaller, a gold sheen; MN, 2026-12-30:
// "ich brauche feedback dass dieser gedrückt wurde"). A quick click shows
// it for a moment too. The area itself keeps its size, so a click at the
// very edge still counts. Runs only for the press: idle, nothing redraws.
MouseArea {
    id: area
    /// What goes in (null: only the sheen).
    property Item target: parent
    property color glow: Theme.accent()
    /// Shown as pressed: while held, and at least a moment.
    property bool down: false
    // Small buttons by 8 %, wide rows by a few pixels only.
    readonly property real small: target ? Math.max(0.92, 1 - 8 / Math.max(1, target.width, target.height)) : 1
    scale: target && target.scale > 0 ? 1 / target.scale : 1

    onPressedChanged: {
        if (pressed) { down = true; moment.restart() }
        else if (!moment.running) down = false
    }
    onDownChanged: {
        if (!target) return
        move.to = down ? small : 1
        move.restart()
    }
    Timer { id: moment; interval: 130; onTriggered: if (!area.pressed) area.down = false }
    NumberAnimation { id: move; target: area.target; property: "scale"; duration: 70; easing.type: Easing.OutQuad }
    Rectangle {
        anchors.fill: parent
        // Not where the area reaches past its button.
        visible: area.down && area.anchors.margins >= 0
        color: Qt.rgba(area.glow.r, area.glow.g, area.glow.b, 0.22)
    }
}
