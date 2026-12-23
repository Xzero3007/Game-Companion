import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// The passive tree of the build planner, looking as in the game (MN,
// 2026-12-23): Path of Building's tree data (the engine's `tree`) and the
// game's icons, frames and glowing motifs from its GitHub (`art`, kept on
// disk by src/tree_art.rs; plain dots until they are there). The build's
// lines are light gold, a weapon set's red (I) and green (II), stronger than
// the game draws them; a line to a point that could be taken is bronze.
// What moves with the pointer or the search (rings, numbers) is a picture of
// its own above, so a hover never draws the tree again. A click takes a
// point or gives it back (`picked`), a right click turns an attribute point
// (`switched`). Drag to pan, wheel to zoom; it paints only when something
// changes (never while idle), and a drag moves the finished picture until
// the button is let go.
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
    property var setTints: ["#ff3b30", "#35e05a", "#4fa8ff"]
    /// The jewels in the tree's sockets (id: [unique's name, base]).
    property var jewels: ({})
    /// The pictures' sheets: [{ url, w, h }] or null.
    property var art: null
    /// The best next points, best first (ids): numbered in the tree.
    property var best: []
    /// The points a search found (ids), and the one it stands on.
    property var found: []
    property int foundAt: -1
    /// What a click on the hovered point would change: { ids, remove }.
    property var preview: null
    /// The followed build's next points (ids): ringed in the accent.
    property var next: []
    onNextChanged: marks.requestPaint()
    onBestChanged: marks.requestPaint()
    onFoundChanged: marks.requestPaint()
    onFoundAtChanged: marks.requestPaint()
    onSetTintsChanged: draw()
    onJewelsChanged: canvas.requestPaint()
    onArtChanged: canvas.bring()
    Component.onCompleted: canvas.bring()
    /// Both pictures anew.
    function draw() { canvas.requestPaint(); marks.requestPaint() }
    /// Other builds laid over it: [{ name, tint, ids: { id: true } }], and
    /// what stands out: "all", "same" (every one has it), "mine", "theirs".
    property var layers: []
    property string focusOn: "all"
    onLayersChanged: canvas.requestPaint()
    onFocusOnChanged: canvas.requestPaint()
    /// How strong a point of any of the builds is drawn (0 to 1).
    function strength(id) {
        if (layers.length === 0 || focusOn === "all") return 1
        let n = 0
        for (let i = 0; i < layers.length; i++) if (layers[i].ids[id]) n++
        const mine = allocSet[id] === true
        const fits = focusOn === "same" ? mine && n === layers.length : focusOn === "mine" ? mine && n === 0 : !mine && n > 0
        return fits ? 1 : 0.2
    }
    /// A picture only (STRONGER's steps): no mouse, always fitted to `around`
    /// (ids), with the points to give back crossed out in red (`giveIds`)
    /// and the ones to take marked with a green plus (`takeIds`).
    property bool still: false
    property var around: []
    property var giveIds: []
    property var takeIds: []
    onAroundChanged: if (still) fit()
    onGiveIdsChanged: marks.requestPaint()
    onTakeIdsChanged: marks.requestPaint()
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
    /// The groups with a taken notable (their motif glows).
    property var litGroups: ({})
    /// Drawn larger than the tree's own measure when far out, so points stay
    /// recognisable.
    readonly property real grow: Math.max(1, Math.min(2.1, 0.17 / zoom))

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
        light()
        fit()
    }
    onAllocChanged: {
        const s = {}
        for (let i = 0; i < (alloc || []).length; i++) s[alloc[i]] = true
        allocSet = s
        light()
        // A point taken here leaves the picture where it is.
        if (fitted) canvas.requestPaint(); else fit()
    }
    function light() {
        const lit = {}
        for (const id in allocSet) {
            const n = byId[id]
            if (n && n.kind === "Notable") lit[n.gx + ":" + n.gy] = true
        }
        litGroups = lit
    }
    // Later: the build's points arrive with its name.
    onFitKeyChanged: { fitted = false; Qt.callLater(fit) }
    onAttrsChanged: canvas.requestPaint()
    onSetsChanged: canvas.requestPaint()
    onPreviewChanged: marks.requestPaint()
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
    onWidthChanged: if (still) fit(); else draw()
    onHeightChanged: if (still) fit(); else draw()

    /// Shows the build's points (or the whole tree without any).
    function fit() {
        if (!tree || width <= 0 || height <= 0) return
        let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity
        for (let i = 0; i < nodes.length; i++) {
            const n = nodes[i]
            if (still ? around.indexOf(n.id) < 0 : !allocSet[n.id] || n.asc !== "") continue
            x0 = Math.min(x0, n.x); y0 = Math.min(y0, n.y); x1 = Math.max(x1, n.x); y1 = Math.max(y1, n.y)
        }
        if (x0 === Infinity) { x0 = tree.box[0]; y0 = tree.box[1]; x1 = tree.box[2]; y1 = tree.box[3] }
        const pad = still ? 420 : 2500
        x0 -= pad; y0 -= pad; x1 += pad; y1 += pad
        zoom = Math.min(width / (x1 - x0), height / (y1 - y0))
        cx = (x0 + x1) / 2
        cy = (y0 + y1) / 2
        if (still) zoom = Math.min(zoom, 0.3)
        fitted = (alloc || []).length > 0
        draw()
    }
    /// Where a point stands in the view.
    function screenX(n) { return (n.x - cx) * zoom + width / 2 }
    function screenY(n) { return (n.y - cy) * zoom + height / 2 }
    /// Brings a point into the middle, near enough to read it.
    function goTo(id) {
        const n = byId[id]
        if (!n) return
        cx = n.x
        cy = n.y
        zoom = Math.max(zoom, 0.14)
        draw()
    }
    function zoomAt(px, py, factor) {
        const z = Math.max(0.006, Math.min(0.6, zoom * factor))
        // The point under the pointer stays put.
        const tx = (px - width / 2) / zoom + cx
        const ty = (py - height / 2) / zoom + cy
        zoom = z
        cx = tx - (px - width / 2) / z
        cy = ty - (py - height / 2) / z
        draw()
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
                const reach = Math.max(kindRadius(n.kind) * 1.3 * grow, 8 / zoom)
                if (d < reach && d < bestD) { best = n; bestD = d }
            }
        }
        return best
    }

    Rectangle { anchors.fill: parent; color: "#0a0f15" }

    Canvas {
        id: canvas
        width: view.width
        height: view.height
        renderTarget: Canvas.Image
        renderStrategy: Canvas.Immediate
        /// Tiles side by side in a sheet (src/tree_art.rs).
        readonly property int columns: 16
        function bring() {
            for (let i = 0; i < (view.art || []).length; i++) if (!isImageLoaded(view.art[i].url)) loadImage(view.art[i].url)
            requestPaint()
        }
        onImageLoaded: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)
            if (!view.tree) return
            const z = view.zoom, w2 = width / 2, h2 = height / 2, cx = view.cx, cy = view.cy
            const sx = function (x) { return (x - cx) * z + w2 }
            const sy = function (y) { return (y - cy) * z + h2 }
            const margin = 200
            const left = cx - w2 / z - margin, right = cx + w2 / z + margin
            const top = cy - h2 / z - margin, bottom = cy + h2 / z + margin
            const inView = function (n) { return n.x > left && n.x < right && n.y > top && n.y < bottom }
            const art = view.tree.art && view.art && view.art.every(function (s) { return canvas.isImageLoaded(s.url) }) ? view.art : null
            // A tile of a sheet, `size` tree units wide, its middle at x, y.
            const tile = function (at, x, y, size) {
                const s = art[at[0]]
                const w = size * z, h = w * s.h / s.w
                ctx.drawImage(s.url, (at[1] % columns) * s.w, Math.floor(at[1] / columns) * s.h, s.w, s.h, x - w / 2, y - h / 2, w, h)
            }
            const sets = view.sets, taken = view.allocSet, grow = view.grow

            // The motifs behind the groups: faint, glowing once taken.
            if (art) {
                const motifs = view.tree.motifs
                for (let i = 0; i < motifs.length; i++) {
                    const m = motifs[i]
                    if ((m.asc !== "" && m.asc !== view.ascendancy) || !inView(m)) continue
                    ctx.globalAlpha = view.litGroups[m.gx + ":" + m.gy] ? 1 : 0.16
                    tile([8, m.at], sx(m.x), sy(m.y), 380)
                }
                for (let i = 0; i < view.nodes.length; i++) {
                    const n = view.nodes[i]
                    if (n.motif === undefined || !view.shownNode(n) || !inView(n)) continue
                    ctx.globalAlpha = taken[n.id] ? 1 : 0.16
                    tile([8, n.motif], sx(n.x), sy(n.y), 380)
                }
                ctx.globalAlpha = 1
            }

            // Links by what they are: free, within reach, the build's, and
            // each weapon set's; the brighter ones later, over a soft glow.
            const kinds = [[], [], [], [], [], []], faint = [[], [], [], [], [], []]
            const over = view.layers.map(function () { return { on: [], faint: [] } })
            const links = view.tree.links
            for (let i = 0; i < links.length; i++) {
                const l = links[i]
                const a = view.byId[l[0]], b = view.byId[l[1]]
                if (!a || !b || !view.shownNode(a) || !view.shownNode(b)) continue
                if (!inView(a) && !inView(b)) continue
                const onA = taken[a.id], onB = taken[b.id]
                const set = Math.max(sets[a.id] || 0, sets[b.id] || 0)
                const strong = view.layers.length === 0 || Math.max(view.strength(a.id), view.strength(b.id)) === 1
                const kind = onA && onB ? (set > 0 ? 2 + Math.min(set, 3) : 2) : onA || onB ? 1 : 0
                if (strong || kind === 0) kinds[kind].push(l); else faint[kind].push(l)
                for (let k = 0; k < over.length; k++) if (view.layers[k].ids[a.id] && view.layers[k].ids[b.id]) (strong ? over[k].on : over[k].faint).push(l)
            }
            // A list of links as one path; `shift` screen pixels to the side,
            // so that several builds' lines run beside each other.
            const beside = function (list, shift) {
                ctx.beginPath()
                for (let i = 0; i < list.length; i++) {
                    const l = list[i], a = view.byId[l[0]], b = view.byId[l[1]]
                    const off = view.layers.length === 1 && !(taken[a.id] && taken[b.id]) ? 0 : shift
                    if (l.length === 5) {
                        const a0 = Math.atan2(a.y - l[3], a.x - l[2])
                        let d = Math.atan2(b.y - l[3], b.x - l[2]) - a0
                        while (d > Math.PI) d -= 2 * Math.PI
                        while (d < -Math.PI) d += 2 * Math.PI
                        const r = Math.max(1, l[4] * z + off), mx = sx(l[2]), my = sy(l[3])
                        ctx.moveTo(mx + Math.cos(a0) * r, my + Math.sin(a0) * r)
                        ctx.arc(mx, my, r, a0, a0 + d, d < 0)
                    } else {
                        let dx = b.x - a.x, dy = b.y - a.y
                        const far = Math.hypot(dx, dy) || 1
                        const way = dx > 0 || (dx === 0 && dy > 0) ? 1 : -1
                        const nx = -dy / far * way * off, ny = dx / far * way * off
                        ctx.moveTo(sx(a.x) + nx, sy(a.y) + ny)
                        ctx.lineTo(sx(b.x) + nx, sy(b.y) + ny)
                    }
                }
            }
            const path = function (list) {
                ctx.beginPath()
                for (let i = 0; i < list.length; i++) {
                    const l = list[i], a = view.byId[l[0]], b = view.byId[l[1]]
                    ctx.moveTo(sx(a.x), sy(a.y))
                    if (l.length === 5) {
                        const a0 = Math.atan2(a.y - l[3], a.x - l[2])
                        let d = Math.atan2(b.y - l[3], b.x - l[2]) - a0
                        while (d > Math.PI) d -= 2 * Math.PI
                        while (d < -Math.PI) d += 2 * Math.PI
                        ctx.arc(sx(l[2]), sy(l[3]), l[4] * z, a0, a0 + d, d < 0)
                    } else ctx.lineTo(sx(b.x), sy(b.y))
                }
            }
            const looks = [["#4d4738", 5, 1], ["#a5682c", 7, 1.3], ["#fbe9a9", 11, 2.2], [view.setTints[0], 14, 3], [view.setTints[1], 14, 3], [view.setTints[2], 14, 3]]
            ctx.lineCap = "round"
            // No spikes where a line meets a flat bend.
            ctx.lineJoin = "round"
            for (let k = 1; k < faint.length; k++) {
                if (faint[k].length === 0) continue
                path(faint[k])
                ctx.globalAlpha = 0.25
                ctx.strokeStyle = looks[k][0]
                ctx.lineWidth = Math.max(looks[k][2] * 0.7, looks[k][1] * z)
                ctx.stroke()
                ctx.globalAlpha = 1
            }
            for (let k = 0; k < kinds.length; k++) {
                if (kinds[k].length === 0) continue
                const w = Math.max(looks[k][2], looks[k][1] * z)
                path(kinds[k])
                ctx.strokeStyle = looks[k][0]
                if (k >= 2) {
                    ctx.globalAlpha = 0.22
                    ctx.lineWidth = w * 3
                    ctx.stroke()
                    ctx.globalAlpha = 1
                }
                ctx.lineWidth = w
                ctx.stroke()
            }

            // The other builds' lines, each beside the open one's.
            const step = Math.max(3.2, 13 * z)
            for (let k = 0; k < over.length; k++) {
                const shift = step * (Math.floor(k / 2) + 1) * (k % 2 === 0 ? 1 : -1)
                ctx.strokeStyle = view.layers[k].tint
                ctx.lineWidth = Math.max(2, 8 * z)
                if (over[k].faint.length > 0) { ctx.globalAlpha = 0.22; beside(over[k].faint, shift); ctx.stroke(); ctx.globalAlpha = 1 }
                if (over[k].on.length > 0) { beside(over[k].on, shift); ctx.stroke() }
            }

            // Points.
            for (let i = 0; i < view.nodes.length; i++) {
                const n = view.nodes[i]
                if (!view.shownNode(n) || !inView(n)) continue
                const x = sx(n.x), y = sy(n.y)
                const on = taken[n.id]
                const heat = view.heatOf[n.id]
                const set = on ? sets[n.id] || 0 : 0
                const attr = on ? view.attrs[n.id] : undefined
                const there = []
                for (let k = 0; k < view.layers.length; k++) if (view.layers[k].ids[n.id]) there.push(view.layers[k].tint)
                const strong = on || there.length > 0 ? view.strength(n.id) : 1
                let r = Math.max(n.kind === "Normal" ? 1.5 : 2.5, view.kindRadius(n.kind) * z)
                if (n.kind === "ClassStart" || n.kind === "AscendClassStart") {
                    ctx.beginPath()
                    ctx.arc(x, y, r, 0, 2 * Math.PI)
                    ctx.lineWidth = 1
                    ctx.strokeStyle = on ? "#fbe9a9" : "rgba(150,150,160,0.4)"
                    ctx.stroke()
                    continue
                }
                const frame = art && n.frame !== undefined ? view.tree.frames[n.frame] : null
                if (frame && frame.off) {
                    const size = (n.size || 37) * grow, around = (n.fsize || 54) * grow
                    r = around * z / 2
                    ctx.beginPath()
                    ctx.arc(x, y, r * 0.86, 0, 2 * Math.PI)
                    ctx.fillStyle = "#0a0f15"
                    ctx.fill()
                    const icon = attr && view.tree.attrs[attr] ? view.tree.attrs[attr] : n.at
                    if (icon && n.kind !== "Socket") {
                        ctx.globalAlpha = (on || heat || there.length > 0 ? 1 : 0.5) * (strong < 1 ? 0.45 : 1)
                        tile(icon, x, y, size)
                        ctx.globalAlpha = 1
                    }
                    if (n.kind === "Socket" && on) {
                        const j = view.jewels[n.id]
                        const at = j ? (view.tree.jewels[j[0]] !== undefined ? view.tree.jewels[j[0]] : view.tree.jewels[j[1]]) : undefined
                        if (at !== undefined) tile([7, at], x, y, around)
                    }
                    tile(on && frame.on ? frame.on : frame.off, x, y, around)
                } else {
                    // Without the pictures: a plain point.
                    ctx.beginPath()
                    ctx.arc(x, y, r, 0, 2 * Math.PI)
                    if (attr) ctx.fillStyle = attr === "Strength" ? "#e0563f" : attr === "Dexterity" ? "#6cc56f" : attr === "Intelligence" ? "#5b9cf0" : "#fbe9a9"
                    else if (on) ctx.fillStyle = "#fbe9a9"
                    else ctx.fillStyle = n.kind === "Keystone" ? "#8d8a96" : n.kind === "Notable" ? "#74717d" : n.kind === "Socket" ? "#5d6a80" : "#4a4852"
                    ctx.fill()
                }
                // What a free point would bring: violet, the stronger the more.
                if (heat && !on) {
                    ctx.beginPath()
                    ctx.arc(x, y, r + Math.max(1.5, 5 * z), 0, 2 * Math.PI)
                    ctx.globalAlpha = 0.35 + 0.65 * heat
                    ctx.lineWidth = Math.max(1.5, 4 * z) + 2.5 * heat
                    ctx.strokeStyle = "#c06bff"
                    ctx.stroke()
                    ctx.globalAlpha = 1
                }
                // A point only others have: their colours share a ring. One of
                // the open build's own shows it by the lines beside it.
                if (there.length > 0 && !on) {
                    const wide = Math.max(2.4, 9 * z), far = r + Math.max(1.5, 3 * z) + (set > 0 ? wide : 0) + wide / 2
                    ctx.globalAlpha = strong
                    ctx.lineWidth = wide
                    ctx.lineCap = "butt"
                    for (let k = 0; k < there.length; k++) {
                        ctx.beginPath()
                        ctx.arc(x, y, far, -Math.PI / 2 + 2 * Math.PI * k / there.length, -Math.PI / 2 + 2 * Math.PI * (k + 1) / there.length)
                        ctx.strokeStyle = there[k]
                        ctx.stroke()
                    }
                    ctx.lineCap = "round"
                    ctx.globalAlpha = 1
                }
                // A weapon set's point: ringed in the set's colour.
                if (set > 0) {
                    ctx.beginPath()
                    ctx.arc(x, y, r + Math.max(1, 3 * z), 0, 2 * Math.PI)
                    ctx.lineWidth = Math.max(2, 9 * z)
                    ctx.strokeStyle = view.setTints[Math.min(set, 3) - 1]
                    ctx.stroke()
                }
            }
        }
    }

    // Rings and numbers over the tree: the followed build's next points, the
    // best next points, what a search found, what a click would change, the
    // point under the pointer.
    Canvas {
        id: marks
        x: canvas.x
        y: canvas.y
        width: view.width
        height: view.height
        renderTarget: Canvas.Image
        renderStrategy: Canvas.Immediate
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)
            if (!view.tree) return
            const z = view.zoom, w2 = width / 2, h2 = height / 2
            const ring = function (id, least, more, thick, colour, fill) {
                const n = view.byId[id]
                if (!n || !view.shownNode(n)) return null
                const x = (n.x - view.cx) * z + w2, y = (n.y - view.cy) * z + h2
                if (x < -40 || y < -40 || x > width + 40 || y > height + 40) return null
                const r = Math.max(least, view.kindRadius(n.kind) * z * view.grow + more)
                ctx.beginPath()
                ctx.arc(x, y, r, 0, 2 * Math.PI)
                if (fill) { ctx.fillStyle = fill; ctx.fill() }
                ctx.lineWidth = thick
                ctx.strokeStyle = colour
                ctx.stroke()
                return { x: x, y: y, r: r }
            }
            for (let i = 0; i < (view.next || []).length; i++) ring(view.next[i], 6, 4, 2.5, Theme.accent())
            for (let i = 0; i < view.found.length; i++) ring(view.found[i], 10, 6, 3, "#ffffff", "rgba(255,255,255,0.3)")
            if (view.foundAt >= 0) ring(view.foundAt, 16, 14, 3, Theme.accentLight())
            ctx.font = "bold 11px " + Theme.body
            ctx.textAlign = "center"
            ctx.textBaseline = "middle"
            for (let i = (view.best || []).length - 1; i >= 0; i--) {
                const at = ring(view.best[i], 7, 4, 2.5, "#c06bff")
                if (!at) continue
                const bx = at.x + at.r * 0.75 + 5, by = at.y - at.r * 0.75 - 5
                ctx.beginPath()
                ctx.arc(bx, by, 9, 0, 2 * Math.PI)
                ctx.fillStyle = "#7a2fc0"
                ctx.fill()
                ctx.fillStyle = "#ffffff"
                ctx.fillText(String(i + 1), bx, by + 0.5)
            }
            const badge = function (at, text, tint) {
                if (!at) return
                const bx = at.x + at.r * 0.7 + 4, by = at.y - at.r * 0.7 - 4
                ctx.beginPath()
                ctx.arc(bx, by, 9, 0, 2 * Math.PI)
                ctx.fillStyle = tint
                ctx.fill()
                ctx.fillStyle = "#ffffff"
                ctx.font = "bold 14px " + Theme.body
                ctx.fillText(text, bx, by + 0.5)
            }
            for (let i = 0; i < view.giveIds.length; i++) badge(ring(view.giveIds[i], 8, 4, 3, "#ff4b3e", "rgba(255,75,62,0.25)"), "×", "#d12f24")
            for (let i = 0; i < view.takeIds.length; i++) badge(ring(view.takeIds[i], 8, 4, 3, "#46d97a", "rgba(70,217,122,0.25)"), "+", "#1f9a4d")
            // What a click would take (white) or give back (red).
            const pv = view.preview
            if (pv && pv.ids) for (let i = 0; i < pv.ids.length; i++) ring(pv.ids[i], 4, 2, 2, pv.remove ? "#ff6b5e" : "#ffffff")
            if (view.hoverNode) ring(view.hoverNode.id, 6, 3, 2, "#ffffff")
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: !view.still
        visible: !view.still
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
                marks.requestPaint()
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
            view.draw()
        }
        onExited: if (view.hoverId >= 0) { view.hoverId = -1; view.hoverNode = null; view.hovered(-1); marks.requestPaint() }
        onWheel: (w) => view.zoomAt(w.x, w.y, w.angleDelta.y > 0 ? 1.25 : 0.8)
        onDoubleClicked: (m) => { if (!view.nodeAt(m.x, m.y)) view.fit() }
    }
}
