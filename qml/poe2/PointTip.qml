import QtQuick

// A point's window in the planner's own tree: what NodeTip shows, filled
// from the engine's answer (PlannerStore's nodeInfo and heldInfo). One
// follows the pointer, a second one stays with the pinned point.
NodeTip {
    id: tip
    /// The planner's window, its tree and the builds laid over it.
    property var page: null
    property var view: null
    property var compare: null
    property var node: null
    property var info: null
    readonly property var store: page ? page.store : null
    readonly property var build: page ? page.build : null
    readonly property var jewel: node && build && build.jewels ? build.jewels[node.id] : undefined
    readonly property int set: node && view.sets[node.id] ? view.sets[node.id] : 0
    readonly property bool spending: !!store && store.treeTool === "spend"
    readonly property bool several: !!info && info.points > 1
    visible: !!node
    name: page ? page.nodeName(node) : ""
    kind: node ? node.kind : ""
    lines: jewel ? [jewel[0] || jewel[1]] : page && node ? page.nodeLines(node) : []
    recipe: node && node.recipe ? node.recipe : []
    pictures: page ? page.pictures : null
    icons: page ? page.emotionIcons : ({})
    taken: !!node && view.allocSet[node.id] === true
    takenText: !taken ? (info && info.from ? "You have it from " + info.from : "Unallocated") : set > 0 ? "Allocated for weapon set " + page.setNames[set - 1] : "Allocated"
    takenTint: !taken ? "#9a9aa0" : set > 0 ? page.setTints[set - 1] : "#fbe9a9"
    holdKey: spending ? "MIDDLE CLICK" : "CLICK"
    click: {
        const n = info
        if (!n) return ""
        const to = n.set > 0 ? page.setNames[n.set - 1] : ""
        if (n.reach === false) return n.whole ? "It counts for the whole character: pick Both to take it."
            : to ? "No way to it for weapon set " + to + "." : "Not reachable from your tree."
        const count = n.points + (n.points === 1 ? " point" : " points")
        const none = numbers.length > 0 || skills.length > 0 ? "" : " No change in your numbers."
        if (spending) return (n.alloc ? "Click gives back " + count + "." : "Click takes " + count + (to ? " for weapon set " + to : "") + ".") + none
        return (store.pins.indexOf(n.id) >= 0 ? "It is marked; a click takes the mark off. " : n.alloc ? "A click marks it, nothing is spent. " : "A click marks its way, nothing is spent. ")
            + (n.alloc ? "Giving it back frees " + count + "." : "It needs " + count + ".") + none
    }
    numbersTitle: !info ? "" : (info.alloc ? "IF YOU GIVE IT BACK" : "IF YOU TAKE IT") + (several ? ", WITH ITS " + info.points + " POINTS" : "")
    numbers: page ? page.pointNumbers(info) : []
    skills: page ? page.pointSkills(info) : []
    judged: info && !jewel && info.judged ? info.judged : null
    // A click that moves only this point: the numbers beside say it.
    own: several && info.own && !jewel ? store.changes(info.own, 8) : []
    beside: several && info.others && !jewel ? info.others : []
    atX: node ? view.screenX(node) : 0
    atY: node ? view.screenY(node) : 0
    others: node && compare ? compare.layers.filter(function (l) { return l.ids[tip.node.id] === true }) : []
    compared: !!compare && compare.layers.length > 0 && !view.bare
    gap: node ? Math.max(22, view.kindRadius(node.kind) * view.zoom * view.grow + 16) : 30
    onRecipeChanged: if (recipe.length > 0 && page) page.needEmotions()
    onInfoChanged: if (info && info.skills && page) page.needIcons(info.skills.map(function (s) { return s.name }))
}
