import QtQuick
import QtQuick.Shapes
import "theme.js" as Theme
import "poe2"

// The ring round the mouse (MN, 2026-12-23, "ring A"; on the desktop and in
// every game since the same day): its key opens it where the mouse is, a
// click on a part does what it says, the middle (or the key again, or Esc)
// closes it. The running game's own windows are the inner ring, Game
// Companion's the outer one; without a game's module there is one ring. It
// takes clicks also while the overlay is locked, and is gone after one.
// Nothing animates.
Item {
    id: ring
    /// [{ id, label, icon, open }], clockwise from the top: the game's own.
    property var inside: []
    /// Game Companion's.
    property var outside: []
    signal picked(string id)
    signal closed

    readonly property bool both: inside.length > 0 && outside.length > 0
    /// From the middle: where each ring starts and ends.
    readonly property var bands: both ? [{ from: 70, to: 188, parts: inside }, { from: 194, to: 296, parts: outside }]
        : [{ from: 78, to: 214, parts: inside.length > 0 ? inside : outside }]
    readonly property real reach: bands[bands.length - 1].to
    width: 2 * reach + 20
    height: width
    focus: true
    Keys.onEscapePressed: closed()

    /// What the mouse is over: the band and the part; band -1 is the
    /// middle, -2 outside.
    property int overBand: -2
    property int overPart: -1

    /// A point of the ring: `r` from the middle, `a` in degrees from the top.
    function at(r, a) { const w = (a - 90) * Math.PI / 180; return Qt.point(width / 2 + r * Math.cos(w), height / 2 + r * Math.sin(w)) }
    /// The band and part under a point.
    function under(x, y) {
        const dx = x - width / 2, dy = y - height / 2
        const r = Math.sqrt(dx * dx + dy * dy)
        if (r < bands[0].from) return { band: -1, part: -1 }
        for (let b = 0; b < bands.length; b++) {
            const n = bands[b].parts.length
            // The gap between the two rings belongs to the inner one.
            if (n === 0 || r > bands[b].to + 6) continue
            const step = 360 / n
            const a = (Math.atan2(dy, dx) * 180 / Math.PI + 90 + 360 + step / 2) % 360
            return { band: b, part: Math.floor(a / step) % n }
        }
        return { band: -2, part: -1 }
    }
    function away() { overBand = -2; overPart = -1 }

    Repeater {
        model: ring.bands
        delegate: Item {
            id: band
            required property var modelData
            required property int index
            readonly property real step: modelData.parts.length > 0 ? 360 / modelData.parts.length : 360
            anchors.fill: parent
            Repeater {
                model: band.modelData.parts
                delegate: Item {
                    id: part
                    required property var modelData
                    required property int index
                    readonly property bool on: ring.overBand === band.index && ring.overPart === index
                    readonly property real gap: 180 / band.modelData.to
                    readonly property real from: index * band.step - band.step / 2 + gap
                    readonly property real to: index * band.step + band.step / 2 - gap
                    readonly property color tint: on || modelData.open ? Theme.accent() : Theme.text()
                    anchors.fill: parent
                    Shape {
                        anchors.fill: parent
                        ShapePath {
                            fillColor: part.on ? "#2b2620" : "#0c0c0f"
                            strokeColor: part.on ? Theme.accent() : "#3a3843"
                            strokeWidth: part.on ? 2 : 1
                            startX: ring.at(band.modelData.to, part.from).x; startY: ring.at(band.modelData.to, part.from).y
                            PathArc { x: ring.at(band.modelData.to, part.to).x; y: ring.at(band.modelData.to, part.to).y; radiusX: band.modelData.to; radiusY: radiusX; useLargeArc: band.step > 180 }
                            PathLine { x: ring.at(band.modelData.from, part.to).x; y: ring.at(band.modelData.from, part.to).y }
                            PathArc { x: ring.at(band.modelData.from, part.from).x; y: ring.at(band.modelData.from, part.from).y; radiusX: band.modelData.from; radiusY: radiusX; direction: PathArc.Counterclockwise; useLargeArc: band.step > 180 }
                            PathLine { x: ring.at(band.modelData.to, part.from).x; y: ring.at(band.modelData.to, part.from).y }
                        }
                    }
                    Column {
                        readonly property point mid: ring.at((band.modelData.from + band.modelData.to) / 2 + 2, part.index * band.step)
                        x: mid.x - width / 2
                        y: mid.y - height / 2
                        width: 92
                        spacing: 4
                        HudIcon { anchors.horizontalCenter: parent.horizontalCenter; name: part.modelData.icon; size: ring.both ? 22 : 26; color: part.tint }
                        HeadText { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: part.modelData.label.toUpperCase(); font.pixelSize: ring.both ? 12 : 13; font.letterSpacing: ring.both ? 0.5 : 1; color: part.on || part.modelData.open ? Theme.accent() : Theme.textSoft() }
                    }
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.label
                }
            }
        }
    }
    HudIcon { anchors.centerIn: parent; name: "close"; size: 24; color: ring.overBand === -1 ? Theme.accent() : Theme.text() }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: ring.overBand >= -1 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPositionChanged: (e) => { const n = ring.under(e.x, e.y); if (n.band !== ring.overBand) ring.overBand = n.band; if (n.part !== ring.overPart) ring.overPart = n.part }
        onExited: ring.away()
        onClicked: (e) => { const n = ring.under(e.x, e.y); if (n.band >= 0) ring.picked(ring.bands[n.band].parts[n.part].id); else ring.closed() }
    }
}
