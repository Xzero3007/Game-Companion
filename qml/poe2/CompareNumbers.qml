import QtQuick
import ".."
import "../theme.js" as Theme

// The compared builds in numbers (MN, 2026-12-23): survival, damage, which
// ailments land, side by side with the open one's, the better one brighter;
// below, what each does better and worse than the open build, and what they
// have in common. Under the tree and on top of COMPARE. The numbers of
// another build are worked out once (the engine's `measure`).
Column {
    id: box
    property var store: null
    property var compare: null
    /// Everything (COMPARE), not only the most important lines.
    property bool full: false
    readonly property var layers: compare ? compare.layers : []
    readonly property var build: store ? store.build : null
    readonly property real label: 116
    readonly property real each: Math.min(250, (width - label) / (layers.length + 1))
    spacing: 0

    function statIn(list, key) { for (let i = 0; i < (list || []).length; i++) if (list[i].key === key) return list[i].value; return 0 }
    function compact(v) {
        const a = Math.abs(v)
        return a >= 1000000 ? (Math.round(v / 10000) / 100) + "M" : a >= 10000 ? (Math.round(v / 100) / 10) + "k" : String(Math.round(v))
    }
    readonly property var keys: full ? [["DPS", "dps"], ["Effective HP", "TotalEHP"], ["Life", "Life"], ["Energy Shield", "EnergyShield"], ["Mana", "Mana"], ["Spirit", "Spirit"], ["Armour", "Armour"], ["Evasion", "Evasion"], ["Crit chance", "CritChance"], ["Movement", "EffectiveMovementSpeedMod"]]
        : [["DPS", "dps"], ["Effective HP", "TotalEHP"], ["Life · ES", "pool"]]
    /// One build's numbers in one shape: the open one, or a layer's.
    function numbersOf(layer) {
        if (!layer) return build ? { dps: build.dps, stats: build.stats, about: store.about, skill: build.skill } : null
        return layer.numbers && !layer.numbers.error ? layer.numbers : null
    }
    function value(n, key) { return key === "dps" ? n.dps : key === "pool" ? statIn(n.stats, "Life") + statIn(n.stats, "EnergyShield") : statIn(n.stats, key) }
    function shown(n, key) {
        if (!n) return "…"
        if (key === "pool") return compact(statIn(n.stats, "Life")) + " · " + compact(statIn(n.stats, "EnergyShield"))
        const v = value(n, key)
        return key === "CritChance" ? Math.round(v * 10) / 10 + "%" : key === "EffectiveMovementSpeedMod" ? Math.round(v * 100) + "%" : compact(v)
    }
    function resists(n) { return ["FireResist", "ColdResist", "LightningResist", "ChaosResist"].map(function (k) { return Math.round(statIn(n.stats, k)) }) }
    readonly property var ailmentTint: ({ Ignite: "#ff8a4a", Chill: "#7fc4ff", Freeze: "#7fc4ff", Shock: "#ffe14a", Electrocute: "#ffe14a", Bleed: "#ff6b5e", Poison: "#8fd35a" })

    /// What a build does better and worse than the open one, in words.
    function against(layer) {
        const mine = numbersOf(null), n = numbersOf(layer)
        const out = { better: [], worse: [] }
        if (!mine || !n) return out
        const add = function (label, key, least) {
            const a = value(mine, key), b = value(n, key)
            if (Math.max(a, b) < least) return
            const text = a > least / 4 ? label + " " + (b > a ? "+" : "−") + Math.round(Math.abs(b / a - 1) * 100) + "%" : label + " " + compact(b) + " instead of " + compact(a)
            if (b > a * 1.08) out.better.push(text); else if (b < a * 0.92) out.worse.push(text)
        }
        add("damage", "dps", 1)
        add("effective HP", "TotalEHP", 1)
        if (full) { add("Life", "Life", 300); add("Energy Shield", "EnergyShield", 300); add("Armour", "Armour", 1000); add("Evasion", "Evasion", 1000); add("Mana", "Mana", 300) }
        const res = ["fire", "cold", "lightning", "chaos"], ra = resists(mine), rb = resists(n)
        for (let i = 0; i < 4; i++) {
            if (Math.abs(rb[i] - ra[i]) < 10) continue
            (rb[i] > ra[i] ? out.better : out.worse).push(res[i] + " res " + rb[i] + "% instead of " + ra[i] + "%")
        }
        const xa = mine.about ? mine.about.ailments : [], xb = n.about ? n.about.ailments : []
        const gains = xb.filter(function (x) { return xa.indexOf(x) < 0 }), lacks = xa.filter(function (x) { return xb.indexOf(x) < 0 })
        if (gains.length > 0) out.better.push("can " + gains.join(", ").toLowerCase())
        if (lacks.length > 0) out.worse.push("no " + lacks.join(", ").toLowerCase())
        if (mine.about && n.about && mine.about.crits !== n.about.crits) (n.about.crits ? out.better : out.worse).push(n.about.crits ? "crits" : "never crits")
        return out
    }
    /// What both have: points, notables, skills.
    function common(layer) {
        const c = compare.counts(layer)
        const mine = numbersOf(null), n = numbersOf(layer)
        const parts = [c.both + " points"]
        if (mine && n && mine.skill === n.skill) parts.push("the main skill " + n.skill)
        if (mine && n && mine.about && n.about && mine.about.alive === n.about.alive) parts.push("living from " + n.about.alive)
        return "The same: " + parts.join(", ") + ". Different: " + c.mine + " points only here, " + c.theirs + " only there."
    }

    component Cell: Text {
        width: box.each
        elide: Text.ElideRight
        font.family: Theme.body
        font.pixelSize: 13
        color: Theme.textSoft()
    }
    component Line: Row {
        id: line
        property string name: ""
        height: 21
        Text { width: box.label; topPadding: 1; text: line.name; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 12 }
    }

    Line {
        height: 24
        Cell { text: box.compare ? box.compare.nameOf(box.compare.open) : ""; color: "#fbe9a9"; font.weight: Font.DemiBold }
        Repeater { model: box.layers; delegate: Cell { required property var modelData; text: modelData.name; color: modelData.tint; font.weight: Font.DemiBold } }
    }
    Line {
        name: "Main skill"
        Cell { text: box.build ? box.build.skill : "" }
        Repeater { model: box.layers; delegate: Cell { required property var modelData; readonly property var n: box.numbersOf(modelData); text: modelData.numbers && modelData.numbers.error ? "Could not be worked out" : n ? n.skill : "Working it out…"; color: n ? Theme.textSoft() : Theme.dim() } }
    }
    Repeater {
        model: box.keys
        delegate: Line {
            id: statLine
            required property var modelData
            readonly property var mine: box.numbersOf(null)
            readonly property real most: { let m = mine ? box.value(mine, modelData[1]) : 0; for (let i = 0; i < box.layers.length; i++) { const n = box.numbersOf(box.layers[i]); if (n) m = Math.max(m, box.value(n, modelData[1])) } return m }
            /// They differ: only then the best one stands out.
            readonly property bool differ: { const all = [mine].concat(box.layers.map(function (l) { return box.numbersOf(l) })).filter(function (n) { return !!n }); return all.some(function (n) { return box.value(n, statLine.modelData[1]) < statLine.most * 0.98 }) }
            name: modelData[0]
            Cell { readonly property bool wins: !!statLine.mine && statLine.differ && box.value(statLine.mine, statLine.modelData[1]) >= statLine.most * 0.995; text: box.shown(statLine.mine, statLine.modelData[1]); color: wins ? "#7fdc9a" : Theme.textSoft(); font.weight: wins ? Font.DemiBold : Font.Normal }
            Repeater {
                model: box.layers
                delegate: Cell {
                    required property var modelData
                    readonly property var n: box.numbersOf(modelData)
                    readonly property bool wins: !!n && statLine.differ && box.value(n, statLine.modelData[1]) >= statLine.most * 0.995
                    text: box.shown(n, statLine.modelData[1])
                    color: wins ? "#7fdc9a" : Theme.textSoft()
                    font.weight: wins ? Font.DemiBold : Font.Normal
                }
            }
        }
    }
    component Resists: Row {
        property var n: null
        width: box.each
        spacing: 7
        Repeater {
            model: parent.n ? box.resists(parent.n) : []
            delegate: Text { required property var modelData; required property int index; text: modelData + "%"; color: ["#ff8a5a", "#7fc4ff", "#ffe14a", "#d68aff"][index]; opacity: modelData >= 75 ? 1 : 0.75; font.family: Theme.body; font.pixelSize: 13 }
        }
    }
    Line {
        name: "Resistances"
        Resists { n: box.numbersOf(null) }
        Repeater { model: box.layers; delegate: Resists { required property var modelData; n: box.numbersOf(modelData) } }
    }
    component Ailments: Row {
        property var about: null
        width: box.each
        spacing: 7
        Repeater {
            model: parent.about ? parent.about.ailments : []
            delegate: Text { required property string modelData; text: modelData; color: box.ailmentTint[modelData] || Theme.text(); font.family: Theme.body; font.pixelSize: 13 }
        }
        Text { visible: !!parent.about && parent.about.ailments.length === 0; text: "none"; color: Theme.dim(); font.family: Theme.body; font.pixelSize: 13 }
    }
    Line {
        name: "Ailments"
        Ailments { about: box.store ? box.store.about : null }
        Repeater { model: box.layers; delegate: Ailments { required property var modelData; readonly property var n: box.numbersOf(modelData); about: n ? n.about : null } }
    }
    Item { width: 1; height: 6 }
    Repeater {
        model: box.layers
        delegate: Column {
            id: words
            required property var modelData
            readonly property var says: box.against(modelData)
            width: box.width
            bottomPadding: 6
            Text { width: parent.width; wrapMode: Text.WordWrap; textFormat: Text.StyledText; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12
                visible: words.says.better.length > 0
                text: "<font color='" + words.modelData.tint + "'><b>" + words.modelData.name + "</b></font> is <font color='#7fdc9a'><b>stronger</b></font> in: " + words.says.better.join(", ") }
            Text { width: parent.width; wrapMode: Text.WordWrap; textFormat: Text.StyledText; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12
                visible: words.says.worse.length > 0
                text: "<font color='" + words.modelData.tint + "'><b>" + words.modelData.name + "</b></font> is <font color='#ff8a7d'><b>weaker</b></font> in: " + words.says.worse.join(", ") }
            Text { width: parent.width; wrapMode: Text.WordWrap; text: box.common(words.modelData); color: Theme.muted(); font.family: Theme.body; font.pixelSize: 12 }
        }
    }
}
