import QtQuick
import ".."
import "../theme.js" as Theme

// The top of the price check (MN, 2026-12-23: "alles auf einen Blick",
// after 9SKY Overlay's price card): wear it or sell it, how good a unique's
// rolls are, a weapon's damage, and what the item is worth. The estimate is
// the kit's `result.value` (tools/poe2-ee2/value.ts), the comparison the
// planner's (`verdict`). Nothing here animates.
Column {
    id: worth
    property var store: null
    /// The build planner's store, or null.
    property var planner: null
    /// The followed build's store, or null.
    property var follow: null
    readonly property var v: store ? store.view : null
    readonly property var r: store && store.result && store.result.kind === "trade" ? store.result : null
    readonly property var value: r && r.value ? r.value : null
    /// "Sell instead": what to ask stands in place of the comparison.
    property bool selling: false
    onVChanged: if (!v) selling = false
    readonly property string judged: store ? store.wearText : ""
    onJudgedChanged: selling = false
    spacing: 14

    function amount(n) { return Math.abs(n) < 10 ? String(Math.round(n * 100) / 100) : String(Math.round(n)) }
    function round(n) { return String(Math.round(n)) }
    function shortName(c) { return ({ exalted: "ex", divine: "div" })[c] || c }
    // "38 to 65 ex", "300 ex to 1.2 div".
    function range(a, b) {
        if (!a || !b) return ""
        return (a.currency === b.currency ? amount(a.amount) : amount(a.amount) + " " + shortName(a.currency)) + " to " + amount(b.amount) + " " + shortName(b.currency)
    }
    function sellers(n) { return n === 1 ? "1 seller" : n + " sellers" }
    function lineText(t, n) { return (n > 0 ? t.replace(/^#(%?) to /, "+#$1 to ") : t).replace("#", amount(n)) }

    component Head: Text {
        color: Theme.muted()
        font.family: Theme.display
        font.pixelSize: 12
        font.weight: Font.Bold
        font.letterSpacing: 1.6
        bottomPadding: 3
        style: Theme.textStyle(); styleColor: Theme.shadow
    }
    component Note: Text {
        wrapMode: Text.WordWrap
        color: Theme.textSoft()
        font.family: Theme.body
        font.pixelSize: 12
        style: Theme.textStyle(); styleColor: Theme.shadow
    }
    component Big: Text {
        font.family: Theme.display
        font.pixelSize: 27
        font.weight: Font.Bold
        font.letterSpacing: 1
        style: Theme.textStyle(); styleColor: Theme.shadow
    }
    // One row of WHAT IT IS WORTH: its name, the price, what it stands on.
    component Row3: Item {
        id: row3
        property string label: ""
        property var price: null
        property var second: null
        property string plus: ""
        property string none: ""
        property string note: ""
        property color tint: Theme.text()
        width: parent ? parent.width : 0
        height: Math.max(30, noteText.implicitHeight + 10)
        Note { id: labelText; anchors.verticalCenter: parent.verticalCenter; width: 92; text: row3.label; elide: Text.ElideRight; maximumLineCount: 1 }
        Row {
            id: prices
            x: 96
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Text { visible: !row3.price; text: row3.none; color: Theme.dim(); font.family: Theme.display; font.pixelSize: 15; font.weight: Font.Bold; style: Theme.textStyle(); styleColor: Theme.shadow }
            Money { visible: !!row3.price; anchors.verticalCenter: parent.verticalCenter; store: worth.store; amount: row3.price ? worth.amount(row3.price.amount) : ""; currency: row3.price ? row3.price.currency : ""; color: row3.tint; size: 15 }
            Text { visible: row3.plus !== "" && !!row3.price; anchors.verticalCenter: parent.verticalCenter; text: row3.plus; color: Theme.accentLight(); font.family: Theme.display; font.pixelSize: 17; font.weight: Font.Bold; style: Theme.textStyle(); styleColor: Theme.shadow }
            Text { visible: !!row3.second; anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted(); font.family: Theme.display; font.pixelSize: 15; style: Theme.textStyle(); styleColor: Theme.shadow }
            Money { visible: !!row3.second; anchors.verticalCenter: parent.verticalCenter; store: worth.store; amount: row3.second ? worth.amount(row3.second.amount) : ""; currency: row3.second ? row3.second.currency : ""; color: row3.tint; size: 15 }
        }
        Note { id: noteText; anchors.verticalCenter: parent.verticalCenter; x: Math.max(200, prices.x + prices.width + 12); width: parent.width - x; text: row3.note; color: Theme.muted(); font.pixelSize: 11 }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
    }

    // ---------------------------------------------- wear it or sell it
    Rectangle {
        id: box
        readonly property var j: worth.planner ? worth.planner.verdict : null
        readonly property bool waiting: worth.judged !== "" && !!worth.planner && worth.planner.enabled && worth.planner.hasKept && !worth.planner.judged && worth.planner.error === ""
        readonly property var ask: worth.value ? worth.value.ask : null
        readonly property bool sell: worth.selling || (!!j && j.word === "sell")
        readonly property var words: ({ wear: "WEAR IT", even: "NO CHANGE", mixed: "YOUR CALL", sell: "SELL IT" })
        width: parent.width
        height: boxColumn.implicitHeight + 20
        visible: worth.judged !== "" && (!!j || waiting)
        color: sell || !j ? Qt.rgba(1, 1, 1, 0.04) : Theme.tint(0.1)
        border.color: sell || !j || j.word === "even" ? Theme.edge : Theme.accent()
        Column {
            id: boxColumn
            x: 12; y: 10
            width: parent.width - 24
            spacing: 7
            Note { visible: box.waiting && !box.j; width: parent.width; text: "Comparing it with what your build wears …"; color: Theme.muted() }
            Row {
                visible: !!box.j
                width: parent.width
                spacing: 14
                Big { id: word; text: box.j ? (worth.selling ? "SELL IT" : box.words[box.j.word]) : ""; color: box.sell || (box.j && box.j.word === "even") ? Theme.text() : Theme.accent() }
                Note {
                    anchors.verticalCenter: word.verticalCenter
                    width: parent.width - word.width - parent.spacing
                    text: {
                        const j = box.j
                        if (!j) return ""
                        const own = j.worn ? "your " + j.worn : "an empty slot"
                        if (worth.planner.wornNow) return "Worn in the planner now (" + j.label + "). Undo is there too."
                        const level = j.tooHigh ? " It needs level " + j.tooHigh + "." : ""
                        if (worth.selling) return "Not for this build."
                        if (j.word === "wear") return "Better than " + own + " (" + j.label + ")." + level
                        if (j.word === "even") return "About as good as " + own + " (" + j.label + ")." + level
                        if (j.word === "mixed") {
                            // No sure word where nothing sure was calculated.
                            if (j.lost) return "It would cost you an Affinity step. Compared with " + own + " (" + j.label + ")." + level
                            if (j.damage === "none") return "No verdict: the planner has no damage figure for any skill of this build. Compared with " + own + " (" + j.label + ")." + level
                            if (j.damage === "same") return "No verdict: no change in damage was found. What else changes against " + own + " (" + j.label + ") is below." + level
                            return "Some things get better, others worse than with " + own + " (" + j.label + ")." + level
                        }
                        return j.worn ? "Your " + j.worn + " (" + j.label + ") is better." : "It does nothing good for this build."
                    }
                }
            }
            // The build you follow: what it wears there.
            Note {
                readonly property var g: box.j && worth.follow && worth.follow.follow && !worth.follow.needsOwn ? worth.follow.gearFor(box.j.slot) : null
                visible: g !== null
                width: parent.width
                color: Theme.muted()
                text: !g ? "" : worth.v && (g.rarity === "unique" ? worth.judged.indexOf("\n" + g.name + "\n") >= 0 : g.base !== "" && worth.judged.indexOf(g.base) >= 0) ? "This is what the build you follow wears here." : "The build you follow wears here: " + g.name + (g.base && g.base !== g.name ? " (" + g.base + ")" : "") + "."
            }
            // What to ask, once the search is in.
            Row {
                visible: !!box.j && box.sell && !!box.ask
                spacing: 8
                Note { anchors.verticalCenter: parent.verticalCenter; text: "Ask" }
                Money { anchors.verticalCenter: parent.verticalCenter; store: worth.store; amount: box.ask ? worth.amount(box.ask.quick.amount) : ""; currency: box.ask ? box.ask.quick.currency : ""; color: Theme.accentLight(); size: 17 }
                Note { visible: !!box.ask && !!box.ask.patient; anchors.verticalCenter: parent.verticalCenter; text: "or, if you can wait," }
                Money { visible: !!box.ask && !!box.ask.patient; anchors.verticalCenter: parent.verticalCenter; store: worth.store; amount: box.ask && box.ask.patient ? worth.amount(box.ask.patient.amount) : ""; currency: box.ask && box.ask.patient ? box.ask.patient.currency : ""; color: Theme.accentLight(); size: 17 }
            }
            Flow {
                width: parent.width
                visible: !!box.j && !worth.selling && (box.j.changes || []).length > 0
                spacing: 12
                Repeater {
                    model: box.j ? box.j.changes || [] : []
                    delegate: Text {
                        required property var modelData
                        text: modelData.text
                        color: modelData.up ? Theme.accentLight() : "#ee6a62"
                        font.family: Theme.display
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        style: Theme.textStyle(); styleColor: Theme.shadow
                    }
                }
            }
            // An Affinity step that goes out or comes on with the item.
            Repeater {
                model: box.j && !worth.selling ? box.j.affinities || [] : []
                delegate: Note {
                    required property var modelData
                    width: boxColumn.width
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: modelData.steps < 0 ? "#ee6a62" : modelData.steps > 0 ? Theme.accentLight() : Theme.textSoft()
                    text: modelData.name + ": " + modelData.before + " \u2192 " + modelData.after + " of " + modelData.need + " pieces with a " + modelData.tag + " mod"
                        + (modelData.steps < 0 ? ", " + (-modelData.steps) + " step" + (modelData.steps < -1 ? "s go" : " goes") + " out." : modelData.steps > 0 ? ", " + modelData.steps + " more step" + (modelData.steps > 1 ? "s" : "") + " on." : ", the steps stay.")
                        + (modelData.unsure ? " Not certain: a line may carry the " + modelData.tag + " tag or not." : "")
                }
            }
            // The damage, skill by skill: always said, also when nothing
            // changes or nothing could be calculated (MN, 2026-12-30).
            Column {
                id: damage
                readonly property var rows: box.j ? box.j.skills || [] : []
                readonly property var moved: rows.filter(function (r) { return Math.abs(r.rel) >= 0.0005 })
                readonly property var still: rows.filter(function (r) { return Math.abs(r.rel) < 0.0005 })
                visible: !!box.j && !worth.selling && box.j.damage !== undefined
                width: parent.width
                spacing: 3
                Head { text: "DAMAGE, SKILL BY SKILL"; bottomPadding: 0 }
                Note {
                    visible: !!box.j && box.j.damage === "none"
                    width: parent.width
                    color: "#ee6a62"
                    text: "Damage: not calculated. No skill of this build has a damage figure in the planner."
                }
                Note {
                    visible: !!box.j && box.j.damage === "same"
                    width: parent.width
                    text: "Damage: no change found (" + damage.still.map(function (r) { return r.name }).join(", ") + ")."
                }
                Flow {
                    width: parent.width
                    visible: damage.moved.length > 0
                    spacing: 12
                    Repeater {
                        model: damage.moved
                        delegate: Text {
                            required property var modelData
                            text: modelData.name + " " + (modelData.gone ? "gone" : modelData.fresh ? "new" : (modelData.rel > 0 ? "+" : "\u2212") + (Math.round(Math.abs(modelData.rel) * 1000) / 10).toFixed(1) + "%")
                            color: modelData.rel > 0 ? Theme.accentLight() : "#ee6a62"
                            font.family: Theme.display
                            font.pixelSize: 15
                            font.weight: Font.Bold
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                    }
                }
                Note {
                    visible: !!box.j && box.j.damage === "changed" && damage.still.length > 0
                    width: parent.width
                    color: Theme.muted()
                    text: "No change: " + damage.still.map(function (r) { return r.name }).join(", ") + "."
                }
                Note {
                    visible: !!box.j && !!box.j.failed
                    width: parent.width
                    color: Theme.muted()
                    text: "Some skills could not be calculated and are left out."
                }
                Note {
                    visible: !!box.j && box.j.damage !== "none"
                    width: parent.width
                    color: Theme.dim()
                    font.pixelSize: 11
                    text: "Each skill's own damage per second as the planner calculates it. What skills do to each other, and the figures in the game's own skill window, can differ."
                }
            }
            Row {
                visible: !!box.j && !worth.planner.wornNow && box.j.word !== "sell"
                spacing: 6
                Chip { text: "Wear in planner"; on: !worth.selling; onClicked: { worth.selling = false; worth.planner.wearJudged() } }
                Chip { text: worth.selling ? "Back" : "Sell instead"; onClicked: worth.selling = !worth.selling }
            }
        }
    }
    Note {
        width: parent.width
        visible: worth.judged !== "" && !!worth.planner && worth.planner.enabled && !worth.planner.hasKept
        text: "Load your build in the planner, then this window also says whether to wear an item or sell it."
        color: Theme.dim()
        font.pixelSize: 11
    }

    // ---------------------------------------------- a unique's rolls
    Column {
        id: rolls
        readonly property var q: worth.v ? worth.v.rolls : null
        width: parent.width
        visible: !!q
        spacing: 0
        Row {
            width: parent.width
            spacing: 14
            bottomPadding: 4
            Big { id: pct; text: rolls.q ? rolls.q.pct + "%" : ""; font.pixelSize: 34; color: rolls.q && rolls.q.pct >= 40 ? Theme.accentLight() : "#ee6a62" }
            Column {
                anchors.verticalCenter: pct.verticalCenter
                width: parent.width - pct.width - parent.spacing
                Note { width: parent.width; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text(); text: !rolls.q ? "" : rolls.q.pct >= 70 ? "Good rolls" : rolls.q.pct >= 40 ? "Middling rolls" : "Low rolls" }
                Note { width: parent.width; color: Theme.muted(); text: !rolls.q ? "" : rolls.q.pct >= 70 ? "Worth more than a normal copy." : rolls.q.pct >= 40 ? "Worth about what other copies cost." : "Most copies are better." }
            }
        }
        Head { text: "ROLLS, EACH IN ITS OWN RANGE" }
        Repeater {
            model: rolls.q ? rolls.q.lines : []
            delegate: Item {
                id: roll
                required property var modelData
                width: rolls.width
                height: Math.max(32, texts.implicitHeight + 8)
                Column {
                    id: texts
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 150
                    Note { width: parent.width; text: worth.lineText(roll.modelData.text, roll.modelData.value) }
                    Note { width: parent.width; color: Theme.dim(); font.pixelSize: 11; text: worth.amount(roll.modelData.low) + " to " + worth.amount(roll.modelData.high) }
                }
                Rectangle {
                    x: parent.width - 140
                    anchors.verticalCenter: parent.verticalCenter
                    width: 94; height: 6
                    color: Theme.trackDark
                    Rectangle { width: parent.width * roll.modelData.pct / 100; height: 6; color: roll.modelData.pct >= 40 ? Theme.accent() : "#ee6a62" }
                }
                Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: roll.modelData.pct + "%"; color: roll.modelData.pct >= 40 ? Theme.accentLight() : "#ee6a62"; font.family: Theme.display; font.pixelSize: 14; font.weight: Font.Bold; style: Theme.textStyle(); styleColor: Theme.shadow }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
            }
        }
    }

    // ---------------------------------------------- a weapon's damage
    Column {
        id: weapon
        readonly property var w: worth.v ? worth.v.weapon : null
        width: parent.width
        visible: !!w
        Head { text: "DAMAGE PER SECOND" }
        Row {
            width: parent.width
            spacing: 8
            Repeater {
                model: weapon.w ? [["TOTAL", weapon.w.total, weapon.w.total20], ["PHYSICAL", weapon.w.physical, weapon.w.physical20], ["ELEMENTAL", weapon.w.elemental, weapon.w.elemental]].concat(weapon.w.chaos > 0 ? [["CHAOS", weapon.w.chaos, weapon.w.chaos]] : []) : []
                delegate: Rectangle {
                    id: dps
                    required property var modelData
                    readonly property int cells: weapon.w && weapon.w.chaos > 0 ? 4 : 3
                    width: (weapon.width - (cells - 1) * 8) / cells
                    height: dpsColumn.implicitHeight + 14
                    color: Qt.rgba(1, 1, 1, 0.05)
                    Column {
                        id: dpsColumn
                        x: 9; y: 7
                        Head { text: dps.modelData[0]; font.pixelSize: 11; bottomPadding: 0 }
                        Text { text: worth.round(dps.modelData[1]); color: Theme.text(); font.family: Theme.display; font.pixelSize: 19; font.weight: Font.Bold; style: Theme.textStyle(); styleColor: Theme.shadow }
                        Note { color: Theme.muted(); font.pixelSize: 11; text: Math.round(dps.modelData[2]) > Math.round(dps.modelData[1]) ? worth.round(dps.modelData[2]) + " at 20%" : " " }
                    }
                }
            }
        }
    }

    // ---------------------------------------------- nobody sells one
    Column {
        id: nohits
        readonly property var lower: worth.v ? worth.v.lower || [] : []
        width: parent.width
        visible: !!worth.r && worth.r.done && worth.r.total === 0 && worth.r.error === ""
        spacing: 4
        Note { width: parent.width; text: "Nobody sells an item like this."; color: Theme.text(); font.pixelSize: 15; font.weight: Font.DemiBold }
        Note { width: parent.width; visible: nohits.lower.length > 0; text: "Your minimum values may be the reason. Lower them all by 15% and search again." }
        Repeater {
            model: nohits.lower
            delegate: Item {
                id: low
                required property var modelData
                width: nohits.width
                height: 28
                Note { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 130; elide: Text.ElideRight; maximumLineCount: 1; wrapMode: Text.NoWrap; text: low.modelData.text.replace(/: #%?$/, "").replace(/^#%? to /, "").replace(/^#%? /, "").replace(/^./, function (c) { return c.toUpperCase() }) }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Text { text: worth.amount(low.modelData.from); color: Theme.dim(); font.family: Theme.display; font.pixelSize: 15; font.weight: Font.Bold; font.strikeout: true; style: Theme.textStyle(); styleColor: Theme.shadow }
                    Text { text: worth.amount(low.modelData.to); color: Theme.accentLight(); font.family: Theme.display; font.pixelSize: 15; font.weight: Font.Bold; style: Theme.textStyle(); styleColor: Theme.shadow }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
            }
        }
        Item { width: 1; height: 4 }
        TextButton { visible: nohits.lower.length > 0; text: "Search 15% lower"; onClicked: worth.store.searchLower() }
    }

    // ---------------------------------------------- what it is worth
    Column {
        id: money
        readonly property var w: worth.value
        /// Prices of items that lack something: at least this much.
        readonly property bool least: !!w && w.least && w.sellers > 0
        width: parent.width
        visible: !!w
        spacing: 0
        Head { text: "WHAT IT IS WORTH" }
        Row3 {
            label: worth.v && worth.v.rarity === "Unique" ? "Rolled like it" : "Exact match"
            visible: !!money.w && !(money.w.basis === "base" && money.w.exact)
            price: money.w && money.w.exact ? money.w.exact.price : null
            none: "none"
            note: money.w && money.w.exact ? worth.sellers(money.w.exact.n) + ", middle of the cheapest" : "nobody sells the same"
        }
        Row3 {
            label: "Base only"
            visible: !!money.w && money.w.basis === "base" && !!money.w.exact
            price: money.w && money.w.exact ? money.w.exact.price : null
            plus: "+"
            note: "no line was ticked: its mods come on top"
        }
        Row3 {
            label: "Any copy"
            visible: !!money.w && !!money.w.any
            price: money.w && money.w.any ? money.w.any.price : null
            plus: money.least ? "+" : ""
            note: money.w && money.w.any ? worth.sellers(money.w.any.n) + ", whatever the rolls" : ""
        }
        Row3 {
            label: money.w && money.w.basis === "floor" ? "Without mods" : "Similar"
            visible: !!money.w && !!money.w.similar && !money.w.any
            price: money.w && money.w.similar ? money.w.similar.price : null
            plus: money.least ? "+" : ""
            tint: money.least ? Theme.accentLight() : Theme.text()
            note: money.w && money.w.similar ? worth.sellers(money.w.similar.n) + (money.least ? ", but weaker items" : ", middle price") : ""
        }
        Row3 {
            label: "Average"
            visible: !!money.w && !!money.w.average
            price: money.w && money.w.average ? money.w.average.price : null
            note: money.w && money.w.average ? "of " + money.w.average.n + " sellers, " + worth.range(money.w.average.low, money.w.average.high)  : ""
        }
        Row3 {
            label: "Ask for it"
            visible: !!money.w && !!money.w.ask
            price: money.w && money.w.ask ? money.w.ask.quick : null
            second: money.w && money.w.ask ? money.w.ask.patient : null
            tint: Theme.accentLight()
            note: money.w && money.w.ask ? (money.w.ask.patient ? "quick sale · if you can wait" : money.w.ask.recent ? "cheapest of the last 3 days" : "nothing new was listed lately") : ""
        }
        Note {
            width: parent.width
            topPadding: 8
            visible: money.least
            text: {
                const w = money.w
                if (!w) return ""
                if (w.any) return "At least this much: your copy rolled better than most. Do not sell it cheap."
                if (w.basis === "base" || w.basis === "floor") return "Only what its base costs. Its mods make it worth more, so do not sell it cheap."
                return "At least this much: those items have only some of its lines" + (w.basis === "core" && w.lines && w.lines.length ? " (" + w.lines.join(", ") + ")" : "") + ". Do not sell it cheap."
            }
        }
        // How it was looked for: only where one search was not enough.
        Column {
            width: parent.width
            topPadding: 10
            visible: !!money.w && !!worth.v && worth.v.rarity !== "Unique" && money.w.steps.length > 1
            Head { text: "HOW IT WAS SEARCHED" }
            Repeater {
                model: money.w ? money.w.steps : []
                delegate: Item {
                    id: step
                    required property var modelData
                    readonly property bool hit: modelData.sellers > 0
                    width: money.width
                    height: 26
                    HudIcon { id: mark; anchors.verticalCenter: parent.verticalCenter; name: step.hit ? "check" : "close"; size: 12; lineWidth: 2.2; color: step.hit ? Theme.accent() : Theme.dim() }
                    Note { anchors.verticalCenter: parent.verticalCenter; x: 22; width: parent.width - 130; elide: Text.ElideRight; maximumLineCount: 1; wrapMode: Text.NoWrap; text: step.modelData.text; color: step.hit ? Theme.textSoft() : Theme.muted() }
                    Note { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: step.modelData.sellers < 0 ? "limit reached" : worth.sellers(step.modelData.sellers); color: step.hit ? Theme.text() : Theme.dim() }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                }
            }
        }
        Note { width: parent.width; topPadding: 8; visible: !!worth.r && worth.r.widening === true; text: worth.v && worth.v.rarity === "Unique" ? "Looking at every copy, whatever its rolls …" : "Too few sellers: looking for similar items …"; color: Theme.muted() }
        Note {
            width: parent.width
            topPadding: 8
            visible: !!money.w && worth.r.done && !worth.r.widening && money.w.steps[money.w.steps.length - 1].sellers < 0
            text: "The trade site allows only so many searches a minute. Press SEARCH again in a moment for the rest."
            color: Theme.muted()
        }
    }
}
