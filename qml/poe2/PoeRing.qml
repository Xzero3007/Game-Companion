import QtQuick
import QtQuick.Shapes
import ".."
import "../theme.js" as Theme

// The ring of windows round the mouse (MN, 2026-12-23, "ring A"): its key
// opens it where the mouse is, a click on a part opens that window, the
// middle (or the key again, or Esc) closes it. It takes clicks also while
// the overlay is locked, and is gone after one. Nothing animates.
Item {
    id: ring
    /// [{ id, label, icon, open }], clockwise from the top.
    property var parts: []
    signal picked(string id)
    signal closed

    width: 480
    height: 480
    focus: true
    Keys.onEscapePressed: closed()

    readonly property real outer: 214
    readonly property real inner: 78
    readonly property real step: parts.length > 0 ? 360 / parts.length : 360
    property int over: -1

    /// A point of the ring: `r` from the middle, `a` in degrees from the top.
    function at(r, a) { const w = (a - 90) * Math.PI / 180; return Qt.point(width / 2 + r * Math.cos(w), height / 2 + r * Math.sin(w)) }
    /// The part under a point: -1 the middle, -2 outside.
    function under(x, y) {
        const dx = x - width / 2, dy = y - height / 2
        const r = Math.sqrt(dx * dx + dy * dy)
        if (r < inner) return -1
        if (r > outer + 10 || parts.length === 0) return -2
        const a = (Math.atan2(dy, dx) * 180 / Math.PI + 90 + 360 + step / 2) % 360
        return Math.floor(a / step) % parts.length
    }

    Repeater {
        model: ring.parts
        delegate: Item {
            id: part
            required property var modelData
            required property int index
            readonly property bool on: ring.over === index
            readonly property real from: index * ring.step - ring.step / 2 + 1.2
            readonly property real to: index * ring.step + ring.step / 2 - 1.2
            readonly property color tint: on || modelData.open ? Theme.accent() : Theme.text()
            anchors.fill: parent
            Shape {
                anchors.fill: parent
                ShapePath {
                    fillColor: part.on ? "#2b220f" : "#0c0c0f"
                    strokeColor: part.on ? Theme.accent() : "#3a3843"
                    strokeWidth: part.on ? 2 : 1
                    startX: ring.at(ring.outer, part.from).x; startY: ring.at(ring.outer, part.from).y
                    PathLine { x: ring.at(ring.outer, part.to).x; y: ring.at(ring.outer, part.to).y }
                    PathLine { x: ring.at(ring.inner, part.to).x; y: ring.at(ring.inner, part.to).y }
                    PathLine { x: ring.at(ring.inner, part.from).x; y: ring.at(ring.inner, part.from).y }
                    PathLine { x: ring.at(ring.outer, part.from).x; y: ring.at(ring.outer, part.from).y }
                }
            }
            Column {
                readonly property point mid: ring.at(143, part.index * ring.step)
                x: mid.x - width / 2
                y: mid.y - height / 2
                width: 92
                spacing: 5
                HudIcon { anchors.horizontalCenter: parent.horizontalCenter; name: part.modelData.icon; size: 26; color: part.tint }
                HeadText { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: part.modelData.label.toUpperCase(); font.pixelSize: 13; font.letterSpacing: 1; color: part.on || part.modelData.open ? Theme.accent() : Theme.textSoft() }
            }
            Accessible.role: Accessible.Button
            Accessible.name: modelData.label
        }
    }
    HudIcon { anchors.centerIn: parent; name: "close"; size: 24; color: ring.over === -1 && mouse.containsMouse ? Theme.accent() : Theme.text() }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: ring.over >= -1 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPositionChanged: (e) => { const n = ring.under(e.x, e.y); if (n !== ring.over) ring.over = n }
        onExited: ring.over = -2
        onClicked: (e) => { const n = ring.under(e.x, e.y); if (n >= 0) ring.picked(ring.parts[n].id); else ring.closed() }
    }
}
