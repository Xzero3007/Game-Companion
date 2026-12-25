import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme
import "waykit.js" as Way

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
    /// Other builds laid over it: [{ name, tint, ids: { id: true }, sets:
    /// { id: weapon set } }], and what stands out: "all", "same" (every one
    /// has it), "mine", "theirs". Only what differs is drawn in their
    /// colours; a way all share is drawn once, as the open build's (MN,
    /// 2026-12-23), or in grey (`commonGrey`).
    property var layers: []
    property string focusOn: "all"
    property bool commonGrey: false
    /// Compared with `layers`, but only this build is drawn (side by side).
    property bool bare: false
    onLayersChanged: canvas.requestPaint()
    onFocusOnChanged: canvas.requestPaint()
    onCommonGreyChanged: canvas.requestPaint()
    /// Whether each of the builds has a point.
    function shared(id) {
        if (layers.length === 0 || !allocSet[id]) return false
        for (let i = 0; i < layers.length; i++) if (!layers[i].ids[id]) return false
        return true
    }
    /// A way to follow: [{ n, ids, end }] (waykit.js), numbered at each
    /// step's end; `wayGive` the points to give back; `wayAt` the step that
    /// stands out (0: all).
    property var way: []
    property var wayGive: []
    property int wayAt: 0
    onWayChanged: marks.requestPaint()
    onWayGiveChanged: marks.requestPaint()
    onWayAtChanged: marks.requestPaint()
    readonly property color wayTint: "#5ee6ff"
    /// How wide lines, dots and rings are drawn, 1 as first built (MN,
    /// 2026-12-23: "zu fett"; Settings → Plugins → Path of Exile 2).
    readonly property real thick: { let v = 55; try { v = Number(JSON.parse(Poe2.prefs).treeLines) || 55 } catch (e) { } return Math.max(20, Math.min(150, v)) / 100 }
    onThickChanged: draw()
    /// The step numbers' radius in pixels (settings "treeNumbers", percent).
    readonly property real numberSize: { let v = 80; try { v = Number(JSON.parse(Poe2.prefs).treeNumbers) || 80 } catch (e) { } return 11 * Math.max(50, Math.min(150, v)) / 100 }
    onNumberSizeChanged: marks.requestPaint()
    /// Where the numbers went last, worked out again only for another view.
    property var numberSpots: ({ key: "", at: [] })
    /// The links of one step, up to where it hangs on the tree.
    function wayLinks(step) {
        const own = {}, held = {}
        for (let i = 0; i < step.ids.length; i++) own[step.ids[i]] = true
        for (let k = 0; k < way.length && way[k].n < step.n; k++) for (let i = 0; i < way[k].ids.length; i++) held[way[k].ids[i]] = true
        const gone = {}
        for (let i = 0; i < wayGive.length; i++) gone[wayGive[i]] = true
        const has = function (id) { return own[id] || held[id] || allocSet[id] && !gone[id] }
        return tree ? tree.links.filter(function (l) { return (own[l[0]] || own[l[1]]) && has(l[0]) && has(l[1]) }) : []
    }
    /// Taken points that do nothing for the build (ids), and the ones the
    /// person locked (they stay).
    property var bad: []
    property var locked: []
    /// Points pinned to look at (ids), and the ways there: [[id, …]].
    property var pinned: []
    property var pinWays: []
    onPinnedChanged: marks.requestPaint()
    onPinWaysChanged: marks.requestPaint()
    onBadChanged: marks.requestPaint()
    onLockedChanged: marks.requestPaint()
    /// Tells a second view beside it where this one looks.
    signal looked(real x, real y, real zoom)
    function look(x, y, z) { if (cx === x && cy === y && zoom === z) return; cx = x; cy = y; zoom = z; draw() }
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
    /// The point whose window is pinned (MN, 2026-12-25: as in the game, to
    /// take a screenshot): it stays whatever the pointer does, until its X,
    /// Esc or a middle click; other points still show theirs.
    property var heldNode: null
    readonly property bool held: !!heldNode
    signal holding(int id)
    function hold(n) {
        if (!n || heldNode === n) return
        heldNode = n
        holding(n.id)
        marks.requestPaint()
    }
    /// Alt is down over a point: its whole window shows and stays until the
    /// pointer reaches another point, so its sign can be clicked.
    property bool inspect: false
    onInspectChanged: if (!inspect && !still) lookAgain()
    function lookAgain() { hoverOver(pointer.containsMouse ? nodeAt(pointer.mouseX, pointer.mouseY) : null) }
    function hoverOver(n) {
        const id = n ? n.id : -1
        if (id === hoverId) return
        hoverId = id
        hoverNode = n
        hovered(id)
        marks.requestPaint()
    }
    function letGo() {
        if (!heldNode) return
        heldNode = null
        holding(-1)
        marks.requestPaint()
    }
    onVisibleChanged: if (!visible && held) letGo()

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
    onFitKeyChanged: { letGo(); fitted = false; Qt.callLater(fit) }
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
            if (still ? around.indexOf(n.id) < 0 : n.asc !== "" || !(allocSet[n.id] || layers.some(function (l) { return l.ids[n.id] }))) continue
            x0 = Math.min(x0, n.x); y0 = Math.min(y0, n.y); x1 = Math.max(x1, n.x); y1 = Math.max(y1, n.y)
        }
        if (x0 === Infinity) { x0 = tree.box[0]; y0 = tree.box[1]; x1 = tree.box[2]; y1 = tree.box[3] }
        const pad = still ? 420 : 1100
        x0 -= pad; y0 -= pad; x1 += pad; y1 += pad
        zoom = Math.min(width / (x1 - x0), height / (y1 - y0))
        cx = (x0 + x1) / 2
        cy = (y0 + y1) / 2
        if (still) zoom = Math.min(zoom, 0.3)
        fitted = (alloc || []).length > 0
        draw()
        looked(cx, cy, zoom)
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
        looked(cx, cy, zoom)
    }
    /// Brings several points into view, with room round them.
    function goToAll(ids) {
        let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity
        for (let i = 0; i < ids.length; i++) {
            const n = byId[ids[i]]
            if (n) { x0 = Math.min(x0, n.x); y0 = Math.min(y0, n.y); x1 = Math.max(x1, n.x); y1 = Math.max(y1, n.y) }
        }
        if (x0 === Infinity || width <= 0) return
        cx = (x0 + x1) / 2
        cy = (y0 + y1) / 2
        zoom = Math.max(0.03, Math.min(0.16, width / (x1 - x0 + 1600), height / (y1 - y0 + 1600)))
        draw()
        looked(cx, cy, zoom)
    }
    /// Links as one path of a picture.
    function trace(ctx, list) {
        ctx.beginPath()
        for (let i = 0; i < list.length; i++) {
            const l = list[i], a = byId[l[0]], b = byId[l[1]]
            if (!a || !b) continue
            ctx.moveTo(screenX(a), screenY(a))
            if (l.length === 5) {
                const a0 = Math.atan2(a.y - l[3], a.x - l[2])
                let d = Math.atan2(b.y - l[3], b.x - l[2]) - a0
                while (d > Math.PI) d -= 2 * Math.PI
                while (d < -Math.PI) d += 2 * Math.PI
                ctx.arc((l[2] - cx) * zoom + width / 2, (l[3] - cy) * zoom + height / 2, l[4] * zoom, a0, a0 + d, d < 0)
            } else ctx.lineTo(screenX(b), screenY(b))
        }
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
        looked(cx, cy, zoom)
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
                const reach = Math.max(kindRadius(n.kind) * 1.3 * grow, 12 / zoom)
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
            const over = {}, common = []
            const links = view.tree.links
            for (let i = 0; i < links.length; i++) {
                const l = links[i]
                const a = view.byId[l[0]], b = view.byId[l[1]]
                if (!a || !b || !view.shownNode(a) || !view.shownNode(b)) continue
                if (!inView(a) && !inView(b)) continue
                const onA = taken[a.id], onB = taken[b.id]
                const set = Math.max(sets[a.id] || 0, sets[b.id] || 0)
                const strong = view.layers.length === 0 || Math.max(view.strength(a.id), view.strength(b.id)) === 1
                // Whose way it is: the open build's keeps its own colours.
                const kind = onA && onB ? (set > 0 ? 2 + Math.min(set, 3) : 2) : onA || onB ? 1 : 0
                if (kind >= 2 && view.commonGrey && view.shared(a.id) && view.shared(b.id)) { common.push(l); continue }
                if (strong || kind === 0) kinds[kind].push(l); else faint[kind].push(l)
                if (kind >= 2 || view.bare) continue
                const who = []
                let theirSet = 0
                for (let k = 0; k < view.layers.length; k++) {
                    const y = view.layers[k]
                    if (!y.ids[a.id] || !y.ids[b.id]) continue
                    who.push(k)
                    if (y.sets) theirSet = Math.max(theirSet, y.sets[a.id] || 0, y.sets[b.id] || 0)
                }
                if (who.length === 0) continue
                const key = who.join(",") + "|" + theirSet + "|" + strong
                if (!over[key]) over[key] = { who: who, set: theirSet, strong: strong, list: [] }
                over[key].list.push(l)
            }
            const path = function (list) { view.trace(ctx, list) }
            const looks = [["#4d4738", 5, 1], ["#a5682c", 7, 1.3], ["#fbe9a9", 11, 2.2], [view.setTints[0], 14, 3], [view.setTints[1], 14, 3], [view.setTints[2], 14, 3]]
            ctx.lineCap = "round"
            // No spikes where a line meets a flat bend.
            ctx.lineJoin = "round"
            for (let k = 1; k < faint.length; k++) {
                if (faint[k].length === 0) continue
                path(faint[k])
                ctx.globalAlpha = 0.25
                ctx.strokeStyle = looks[k][0]
                ctx.lineWidth = Math.max(1, Math.max(looks[k][2] * 0.7, looks[k][1] * z) * view.thick)
                ctx.stroke()
                ctx.globalAlpha = 1
            }
            for (let k = 0; k < kinds.length; k++) {
                if (kinds[k].length === 0) continue
                const w = Math.max(looks[k][2], looks[k][1] * z) * (k >= 2 ? view.thick : 1)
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

            if (common.length > 0) {
                path(common)
                ctx.strokeStyle = "#8f8f98"
                ctx.lineWidth = Math.max(1, Math.max(2, 9 * z) * view.thick)
                ctx.stroke()
            }

            // Where the other builds go another way: a dark edge, the
            // build's colour, and a core in the weapon set's red or green.
            // A way that several of them share is striped in their colours.
            for (const key in over) {
                const o = over[key]
                // A weapon set's core needs three pixels round it to be seen.
                const w = Math.max(o.set > 0 ? 3.6 : 1.4, Math.max(o.set > 0 ? 7.5 : 3.4, (o.set > 0 ? 20 : 15) * z) * view.thick)
                ctx.globalAlpha = o.strong ? 1 : 0.22
                path(o.list)
                ctx.strokeStyle = "#05070a"
                ctx.lineWidth = w + 1 + 2 * view.thick
                ctx.stroke()
                ctx.lineWidth = w
                ctx.strokeStyle = view.layers[o.who[0]].tint
                ctx.stroke()
                if (o.who.length > 1) {
                    ctx.lineCap = "butt"
                    for (let k = 1; k < o.who.length; k++) {
                        // Dash lengths are in line widths here.
                        ctx.setLineDash([2.4, 2.4 * (o.who.length - 1)])
                        ctx.lineDashOffset = -2.4 * (k - 1)
                        ctx.strokeStyle = view.layers[o.who[k]].tint
                        ctx.stroke()
                    }
                    ctx.setLineDash([])
                    ctx.lineDashOffset = 0
                    ctx.lineCap = "round"
                }
                if (o.set > 0) {
                    ctx.lineWidth = w * 0.45
                    ctx.strokeStyle = view.setTints[Math.min(o.set, 3) - 1]
                    ctx.stroke()
                }
                ctx.globalAlpha = 1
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
                let theirSet = 0
                for (let k = 0; k < view.layers.length && !view.bare; k++) if (view.layers[k].ids[n.id]) {
                    there.push(view.layers[k].tint)
                    if (view.layers[k].sets) theirSet = Math.max(theirSet, view.layers[k].sets[n.id] || 0)
                }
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
                // A point only others have: their colours share a ring, with
                // the weapon set's red or green inside it.
                if (there.length > 0 && !on && n.kind === "Normal" && z < 0.07) {
                    // Far out a small point is a dot on its line, no ring.
                    const dot = 0.45 + 0.55 * view.thick
                    ctx.globalAlpha = strong
                    ctx.beginPath()
                    ctx.arc(x, y, Math.max(3.4, 34 * z) * dot, 0, 2 * Math.PI)
                    ctx.fillStyle = "#05070a"
                    ctx.fill()
                    for (let k = 0; k < there.length; k++) {
                        ctx.beginPath()
                        ctx.moveTo(x, y)
                        ctx.arc(x, y, Math.max(2.6, 28 * z) * dot, -Math.PI / 2 + 2 * Math.PI * k / there.length, -Math.PI / 2 + 2 * Math.PI * (k + 1) / there.length)
                        ctx.closePath()
                        ctx.fillStyle = there[k]
                        ctx.fill()
                    }
                    ctx.globalAlpha = 1
                } else if (there.length > 0 && !on) {
                    const wide = Math.max(1.2, Math.max(2.4, 9 * z) * view.thick), far = r + Math.max(1.5, 3 * z) + (set > 0 ? wide : 0) + wide / 2
                    ctx.globalAlpha = strong
                    ctx.lineWidth = wide
                    ctx.lineCap = "butt"
                    for (let k = 0; k < there.length; k++) {
                        ctx.beginPath()
                        ctx.arc(x, y, far, -Math.PI / 2 + 2 * Math.PI * k / there.length, -Math.PI / 2 + 2 * Math.PI * (k + 1) / there.length)
                        ctx.strokeStyle = there[k]
                        ctx.stroke()
                    }
                    if (theirSet > 0) {
                        ctx.beginPath()
                        ctx.arc(x, y, Math.max(1, far - wide * 0.9), 0, 2 * Math.PI)
                        ctx.lineWidth = Math.max(1.2, wide * 0.7)
                        ctx.strokeStyle = view.setTints[Math.min(theirSet, 3) - 1]
                        ctx.stroke()
                    }
                    ctx.lineCap = "round"
                    ctx.globalAlpha = 1
                }
                // A weapon set's point: ringed in the set's colour.
                if (set > 0) {
                    ctx.beginPath()
                    ctx.arc(x, y, r + Math.max(1, 3 * z), 0, 2 * Math.PI)
                    ctx.lineWidth = Math.max(1.2, Math.max(2, 9 * z) * view.thick)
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
            // The way to follow: its lines and points, a number at each step's
            // end, a red cross on what is given back.
            const wide = Math.max(1.3, Math.max(3.2, 13 * z) * view.thick)
            for (let i = 0; i < view.way.length; i++) {
                const step = view.way[i]
                const strong = view.wayAt === 0 || view.wayAt === step.n
                ctx.globalAlpha = strong ? 1 : 0.4
                ctx.lineCap = "round"
                view.trace(ctx, view.wayLinks(step))
                ctx.strokeStyle = "#05070a"
                ctx.lineWidth = wide + 1 + 2 * view.thick
                ctx.stroke()
                ctx.strokeStyle = view.wayTint
                ctx.lineWidth = wide
                ctx.stroke()
                for (let k = 0; k < step.ids.length; k++) {
                    const p = view.byId[step.ids[k]]
                    if (z < 0.07 && p && p.kind === "Normal") ring(p.id, 2.4, -8, 1.5, "#05070a", view.wayTint)
                    else ring(step.ids[k], 3.5, 2, Math.max(1.2, 2.4 * view.thick), view.wayTint)
                }
            }
            ctx.globalAlpha = 1
            for (let i = 0; i < view.wayGive.length; i++) {
                const small = z < 0.07
                const at = ring(view.wayGive[i], small ? 3 + 1.5 * view.thick : 6, small ? -6 : 3, small ? 1.4 : Math.max(1.4, 2.4 * view.thick), "#ff4b3e", small ? "#3a0f0c" : undefined)
                if (!at) continue
                const c = at.r * 0.55
                ctx.beginPath()
                ctx.moveTo(at.x - c, at.y - c); ctx.lineTo(at.x + c, at.y + c)
                ctx.moveTo(at.x + c, at.y - c); ctx.lineTo(at.x - c, at.y + c)
                ctx.stroke()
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
            for (let i = 0; i < view.pinWays.length; i++) {
                ctx.lineCap = "round"
                view.trace(ctx, view.wayLinks({ n: -1, ids: view.pinWays[i] }))
                ctx.strokeStyle = "#05070a"
                ctx.lineWidth = wide + 1 + 2 * view.thick
                ctx.stroke()
                ctx.strokeStyle = "#ffffff"
                ctx.lineWidth = wide * 0.7
                ctx.stroke()
            }
            for (let i = 0; i < view.pinned.length; i++) badge(ring(view.pinned[i], 9, 5, 3, "#ffffff"), "◆", "#8b5bd6")
            for (let i = 0; i < view.bad.length; i++) badge(ring(view.bad[i], 6, 3, 2, "#ff6b5e"), "!", "#d12f24")
            for (let i = 0; i < view.locked.length; i++) badge(ring(view.locked[i], 6, 3, 2.4, "#ffffff"), "■", "#4a4852")
            // The numbers last: nothing may cover them. The first is on top.
            // A thin line leads to a point its number could not sit at.
            const steps = [], size = view.numberSize
            for (let i = 0; i < view.way.length; i++) {
                const n = view.byId[view.way[i].end]
                if (!n || !view.shownNode(n)) continue
                const x = view.screenX(n), y = view.screenY(n)
                if (x < -5 || y < -5 || x > width + 5 || y > height + 5) continue
                steps.push({ n: view.way[i].n, x: x, y: y, r: Math.max(5, view.kindRadius(n.kind) * z * view.grow + 2) })
            }
            const key = [z, view.cx, view.cy, width, height, size, view.wayGive.length, steps.map((s) => s.n + ":" + Math.round(s.x) + ":" + Math.round(s.y)).join()].join()
            if (view.numberSpots.key !== key) {
                const off = []
                const keepOff = function (id, r) { const n = view.byId[id]; if (n && view.shownNode(n)) off.push({ x: view.screenX(n), y: view.screenY(n), r: r }) }
                for (let i = 0; i < view.way.length; i++) for (let k = 0; k < view.way[i].ids.length; k++) keepOff(view.way[i].ids[k], 3)
                for (let i = 0; i < view.wayGive.length; i++) keepOff(view.wayGive[i], 5)
                view.numberSpots = { key: key, at: Way.placeNumbers(steps, size, off, width, height) }
            }
            const spots = view.numberSpots.at
            for (let i = 0; i < steps.length; i++) {
                if (!spots[i].far) continue
                ctx.beginPath()
                ctx.moveTo(spots[i].x, spots[i].y)
                ctx.lineTo(steps[i].x, steps[i].y)
                ctx.lineWidth = 3; ctx.strokeStyle = "#05070a"; ctx.stroke()
                ctx.lineWidth = 1.2; ctx.strokeStyle = "#ffffff"; ctx.stroke()
            }
            for (let i = steps.length - 1; i >= 0; i--) {
                const now = view.wayAt === steps[i].n
                ctx.beginPath()
                ctx.arc(spots[i].x, spots[i].y, size, 0, 2 * Math.PI)
                ctx.fillStyle = now ? "#ffffff" : view.wayTint
                ctx.fill()
                ctx.lineWidth = 1.5
                ctx.strokeStyle = "#05070a"
                ctx.stroke()
                ctx.fillStyle = "#05070a"
                ctx.font = "bold " + Math.max(8, Math.round(size * 1.25)) + "px " + Theme.body
                ctx.fillText(String(steps[i].n), spots[i].x, spots[i].y + 0.5)
            }
            ctx.font = "bold 12px " + Theme.body
            for (let i = 0; i < view.giveIds.length; i++) badge(ring(view.giveIds[i], 8, 4, 3, "#ff4b3e", "rgba(255,75,62,0.25)"), "×", "#d12f24")
            for (let i = 0; i < view.takeIds.length; i++) badge(ring(view.takeIds[i], 8, 4, 3, "#46d97a", "rgba(70,217,122,0.25)"), "+", "#1f9a4d")
            // What a click would take (white) or give back (red).
            const pv = view.preview
            if (pv && pv.ids) for (let i = 0; i < pv.ids.length; i++) ring(pv.ids[i], 4, 2, 2, pv.remove ? "#ff6b5e" : "#ffffff")
            if (view.hoverNode) ring(view.hoverNode.id, 6, 3, 2, "#ffffff")
            if (view.heldNode) ring(view.heldNode.id, 6, 3, 2, Theme.accent())
        }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        enabled: !view.still
        visible: !view.still
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: moved ? Qt.ClosedHandCursor : view.hoverId >= 0 ? Qt.PointingHandCursor : Qt.OpenHandCursor
        property real downX: 0
        property real downY: 0
        /// The press became a drag (a few pixels): no click then.
        property bool moved: false
        onPressed: (m) => { downX = m.x; downY = m.y; moved = false }
        onPositionChanged: (m) => {
            if (pressed) {
                if (pressedButtons & (Qt.RightButton | Qt.MiddleButton)) return
                if (!moved && Math.hypot(m.x - downX, m.y - downY) < 5) return
                moved = true
                // The picture moves; it is drawn again when let go.
                canvas.x = m.x - downX
                canvas.y = m.y - downY
                return
            }
            const n = view.nodeAt(m.x, m.y)
            if (n || !view.inspect) view.hoverOver(n)
        }
        onReleased: (m) => {
            if (!moved) {
                const n = view.nodeAt(m.x, m.y)
                if (m.button === Qt.MiddleButton) {
                    // Another point: its window is held instead.
                    if (!n || n === view.heldNode) view.letGo(); else view.hold(n)
                    return
                }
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
            view.looked(view.cx, view.cy, view.zoom)
        }
        onExited: if (!view.inspect) view.hoverOver(null)
        onWheel: (w) => view.zoomAt(w.x, w.y, w.angleDelta.y > 0 ? 1.25 : 0.8)
        onDoubleClicked: (m) => { if (!view.nodeAt(m.x, m.y)) view.fit() }
    }
}
