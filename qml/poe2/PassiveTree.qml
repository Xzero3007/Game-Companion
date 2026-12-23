import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// The passive tree of the build planner, drawn from Path of Building's tree
// data (the engine's `tree`): links (arcs on a group's orbit), nodes by
// kind, the build's points in gold (an attribute point in its attribute's
// colour, a weapon set's point ringed in the set's colour), the heatmap
// in red. A click takes a point or gives it back
// (`picked`), a right click turns an attribute point (`switched`); the
// points a click would change are ringed (`preview`). Drag to pan, wheel
// to zoom; it paints only when something changes (never while idle), and a
// drag moves the finished picture until the button is let go.
Item {
    id: view
    clip: true

    property var tree: null
    property var alloc: []
    property var power: null
    property string ascendancy: ""
    /// The attribute each taken attribute point gives (id: name).
    property var attrs: ({})
    /// The points that count for one weapon set only (id: the set's
    /// number), and the colour each set's points are ringed in.
    property var sets: ({})
    property var setTints: ["#c4a8f0", "#4fa8ff", "#ffffff"]
    /// What a click on the hovered point would change: { ids, remove }.
    property var preview: null
    /// The followed build's next points (ids): ringed in the accent.
    property var next: []
    onNextChanged: canvas.requestPaint()
    /// The view is fitted to the build once for each key (the build's name).
    property string fitKey: ""
    property bool fitted: false
    signal picked(int id)
    signal switched(int id)
    /// The hovered node's id (-1: none) and the node itself.
    property int hoverId: -1
    property var hoverNode: null
    signal hovered(int id)

    // Tree units to screen: (x - cx) * zoom + width / 2.
    property real zoom: 0.02
    property real cx: 0
    property real cy: 0

    property var nodes: []
    property var byId: ({})
    property var grid: ({})
    readonly property int cell: 400
    property var allocSet: ({})
    property var heatOf: ({})

    function kindRadius(k) {
        return k === "Keystone" ? 52 : k === "Notable" ? 38 : k === "Socket" ? 36 : k === "ClassStart" || k === "AscendClassStart" ? 58 : 24
    }
    function shownNode(n) { return n.asc === "" || n.asc === view.ascendancy }

    onTreeChanged: {
        const list = []
        const ids = {}
        const g = {}
        if (tree) {
            for (let i = 0; i < tree.nodes.length; i++) {
                const n = tree.nodes[i]
                list.push(n)
                ids[n.id] = n
                const key = Math.floor(n.x / cell) + ":" + Math.floor(n.y / cell)
                if (!g[key]) g[key] = []
                g[key].push(n)
            }
        }
        nodes = list
        byId = ids
        grid = g
        fit()
    }
    onAllocChanged: {
        const s = {}
        for (let i = 0; i < (alloc || []).length; i++) s[alloc[i]] = true
        allocSet = s
        // A point taken here leaves the picture where it is.
        if (fitted) canvas.requestPaint(); else fit()
    }
    // Later: the build's points arrive with its name.
    onFitKeyChanged: { fitted = false; Qt.callLater(fit) }
    onAttrsChanged: canvas.requestPaint()
    onSetsChanged: canvas.requestPaint()
    onPreviewChanged: canvas.requestPaint()
    onPowerChanged: {
        const h = {}
        if (power && power.max > 0) for (let i = 0; i < power.nodes.length; i++) {
            const p = power.nodes[i]
            if (p.v > 0) h[p.id] = Math.min(1, p.v / power.max)
        }
        heatOf = h
        canvas.requestPaint()
    }
    onAscendancyChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    /// Shows the build's points (or the whole tree without any).
    function fit() {
        if (!tree || width <= 0 || height <= 0) return
        let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity
        for (let i = 0; i < nodes.length; i++) {
            const n = nodes[i]
            if (!allocSet[n.id] || n.asc !== "") continue
            x0 = Math.min(x0, n.x); y0 = Math.min(y0, n.y); x1 = Math.max(x1, n.x); y1 = Math.max(y1, n.y)
        }
        if (x0 === Infinity) { x0 = tree.box[0]; y0 = tree.box[1]; x1 = tree.box[2]; y1 = tree.box[3] }
        const pad = 2500
        x0 -= pad; y0 -= pad; x1 += pad; y1 += pad
        zoom = Math.min(width / (x1 - x0), height / (y1 - y0))
        cx = (x0 + x1) / 2
        cy = (y0 + y1) / 2
        fitted = (alloc || []).length > 0
        canvas.requestPaint()
    }
    function zoomAt(px, py, factor) {
        const z = Math.max(0.006, Math.min(0.4, zoom * factor))
        // The point under the pointer stays put.
        const tx = (px - width / 2) / zoom + cx
        const ty = (py - height / 2) / zoom + cy
        zoom = z
        cx = tx - (px - width / 2) / z
        cy = ty - (py - height / 2) / z
        canvas.requestPaint()
    }
    /// The node under a point of the view, or null.
    function nodeAt(px, py) {
        const tx = (px - width / 2) / zoom + cx
        const ty = (py - height / 2) / zoom + cy
        const gx = Math.floor(tx / cell), gy = Math.floor(ty / cell)
        let best = null, bestD = Infinity
        for (let dx = -1; dx <= 1; dx++) for (let dy = -1; dy <= 1; dy++) {
            const list = grid[(gx + dx) + ":" + (gy + dy)]
            if (!list) continue
            for (let i = 0; i < list.length; i++) {
                const n = list[i]
                if (!shownNode(n) || n.kind === "ClassStart" || n.kind === "AscendClassStart") continue
                const d = Math.hypot(n.x - tx, n.y - ty)
                const reach = Math.max(kindRadius(n.kind) * 1.3, 8 / zoom)
                if (d < reach && d < bestD) { best = n; bestD = d }
            }
        }
        return best
    }

    Canvas {
        id: canvas
        width: view.width
        height: view.height
        renderTarget: Canvas.Image
        renderStrategy: Canvas.Immediate
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)
            if (!view.tree) return
            const z = view.zoom, w2 = width / 2, h2 = height / 2, cx = view.cx, cy = view.cy
            const sx = function (x) { return (x - cx) * z + w2 }
            const sy = function (y) { return (y - cy) * z + h2 }
            const radii = view.tree.radii
            const links = view.tree.links
            const margin = 60 / z
            const left = cx - w2 / z - margin, right = cx + w2 / z + margin
            const top = cy - h2 / z - margin, bottom = cy + h2 / z + margin
            const inView = function (n) { return n.x > left && n.x < right && n.y > top && n.y < bottom }
            const gold = Theme.accent()
            // Links: those of the build last, so they stay on top.
            for (let pass = 0; pass < 2; pass++) {
                ctx.beginPath()
                ctx.lineWidth = pass === 1 ? Math.max(1.5, 10 * z) : Math.max(1, 6 * z)
                ctx.strokeStyle = pass === 1 ? gold : "rgba(150,150,160,0.32)"
                for (let i = 0; i < links.length; i++) {
                    const a = view.byId[links[i][0]], b = view.byId[links[i][1]]
                    if (!a || !b || !view.shownNode(a) || !view.shownNode(b)) continue
                    if (a.kind === "ClassStart" || b.kind === "ClassStart") continue
                    if (!inView(a) && !inView(b)) continue
                    const on = view.allocSet[a.id] && view.allocSet[b.id]
                    if ((pass === 1) !== !!on) continue
                    if (a.gx === b.gx && a.gy === b.gy && a.o === b.o && a.o > 0 && radii[a.o]) {
                        // On the same orbit: the shorter arc around the group's centre.
                        let a0 = Math.atan2(a.y - a.gy, a.x - a.gx), a1 = Math.atan2(b.y - b.gy, b.x - b.gx)
                        let d = a1 - a0
                        while (d > Math.PI) d -= 2 * Math.PI
                        while (d < -Math.PI) d += 2 * Math.PI
                        ctx.moveTo(sx(a.x), sy(a.y))
                        ctx.arc(sx(a.gx), sy(a.gy), radii[a.o] * z, a0, a0 + d, d < 0)
                    } else {
                        ctx.moveTo(sx(a.x), sy(a.y))
                        ctx.lineTo(sx(b.x), sy(b.y))
                    }
                }
                ctx.stroke()
            }
            // Nodes.
            for (let i = 0; i < view.nodes.length; i++) {
                const n = view.nodes[i]
                if (!view.shownNode(n) || !inView(n)) continue
                const r = Math.max(n.kind === "Normal" ? 1.5 : 2.5, view.kindRadius(n.kind) * z)
                const x = sx(n.x), y = sy(n.y)
                const on = view.allocSet[n.id]
                const heat = view.heatOf[n.id]
                ctx.beginPath()
                ctx.arc(x, y, r, 0, 2 * Math.PI)
                if (n.kind === "ClassStart" || n.kind === "AscendClassStart") {
                    ctx.lineWidth = 1
                    ctx.strokeStyle = on ? gold : "rgba(150,150,160,0.4)"
                    ctx.stroke()
                    continue
                }
                const attr = on ? view.attrs[n.id] : undefined
                if (attr) ctx.fillStyle = attr === "Strength" ? "#e0563f" : attr === "Dexterity" ? "#6cc56f" : attr === "Intelligence" ? "#5b9cf0" : gold
                else if (on) ctx.fillStyle = gold
                else if (heat) ctx.fillStyle = "rgba(232,77,64," + (0.35 + 0.65 * heat).toFixed(2) + ")"
                else ctx.fillStyle = n.kind === "Keystone" ? "#8d8a96" : n.kind === "Notable" ? "#74717d" : n.kind === "Socket" ? "#5d6a80" : "#4a4852"
                ctx.fill()
                if (n.kind === "Keystone" || n.kind === "Notable" || n.kind === "Socket") {
                    ctx.lineWidth = 1
                    ctx.strokeStyle = on ? "#f2c46b" : heat ? "#ff9b8f" : "#9c99a6"
                    ctx.stroke()
                }
                // A weapon set's point: ringed in the set's colour.
                const set = on ? view.sets[n.id] : undefined
                if (set > 0) {
                    ctx.beginPath()
                    ctx.arc(x, y, r + Math.max(1.5, 7 * z), 0, 2 * Math.PI)
                    ctx.lineWidth = Math.max(1.5, 5 * z)
                    ctx.strokeStyle = view.setTints[set - 1] || "#ffffff"
                    ctx.stroke()
                }
            }
            const nx = view.next || []
            ctx.lineWidth = 2.5
            ctx.strokeStyle = gold
            for (let i = 0; i < nx.length; i++) {
                const n = view.byId[nx[i]]
                if (!n || !view.shownNode(n) || !inView(n)) continue
                ctx.beginPath()
                ctx.arc(sx(n.x), sy(n.y), Math.max(5, view.kindRadius(n.kind) * z + 4), 0, 2 * Math.PI)
                ctx.stroke()
            }
            // What a click would take (white) or give back (red).
            const pv = view.preview
            if (pv && pv.ids) {
                ctx.lineWidth = 1.5
                ctx.strokeStyle = pv.remove ? "#ff6b5e" : "#ffffff"
                for (let i = 0; i < pv.ids.length; i++) {
                    const n = view.byId[pv.ids[i]]
                    if (!n || !view.shownNode(n) || !inView(n)) continue
                    ctx.beginPath()
                    ctx.arc(sx(n.x), sy(n.y), Math.max(3.5, view.kindRadius(n.kind) * z + 2), 0, 2 * Math.PI)
                    ctx.stroke()
                }
            }
            // The hovered node.
            const hn = view.hoverNode
            if (hn) {
                ctx.beginPath()
                ctx.arc(sx(hn.x), sy(hn.y), Math.max(5, view.kindRadius(hn.kind) * z + 3), 0, 2 * Math.PI)
                ctx.lineWidth = 2
                ctx.strokeStyle = "#ffffff"
                ctx.stroke()
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: moved ? Qt.ClosedHandCursor : view.hoverId >= 0 ? Qt.PointingHandCursor : Qt.OpenHandCursor
        property real downX: 0
        property real downY: 0
        /// The press became a drag (a few pixels): no click then.
        property bool moved: false
        onPressed: (m) => { downX = m.x; downY = m.y; moved = false }
        onPositionChanged: (m) => {
            if (pressed) {
                if (pressedButtons & Qt.RightButton) return
                if (!moved && Math.hypot(m.x - downX, m.y - downY) < 5) return
                moved = true
                // The picture moves; it is drawn again when let go.
                canvas.x = m.x - downX
                canvas.y = m.y - downY
                return
            }
            const n = view.nodeAt(m.x, m.y)
            const id = n ? n.id : -1
            if (id !== view.hoverId) {
                view.hoverId = id
                view.hoverNode = n
                view.hovered(id)
                canvas.requestPaint()
            }
        }
        onReleased: (m) => {
            if (!moved) {
                const n = view.nodeAt(m.x, m.y)
                if (n && m.button === Qt.RightButton) view.switched(n.id)
                else if (n) view.picked(n.id)
                return
            }
            moved = false
            view.cx -= canvas.x / view.zoom
            view.cy -= canvas.y / view.zoom
            canvas.x = 0
            canvas.y = 0
            canvas.requestPaint()
        }
        onExited: if (view.hoverId >= 0) { view.hoverId = -1; view.hoverNode = null; view.hovered(-1); canvas.requestPaint() }
        onWheel: (w) => view.zoomAt(w.x, w.y, w.angleDelta.y > 0 ? 1.25 : 0.8)
        onDoubleClicked: (m) => { if (!view.nodeAt(m.x, m.y)) view.fit() }
    }
}
