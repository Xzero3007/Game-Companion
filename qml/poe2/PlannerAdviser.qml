import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// The planner's ADVISER tab (MN, 2026-12-12: "ich will dass der build
// planner mir hilft beim planen eines ungewöhnlichen builds ... die
// möglichkeiten aufzeigen, die grenzen nennen ... synergien erkennen").
// Pick a mechanic of the game, or type any word: the map of it from Path of
// Building's data (what makes it, what uses it, what makes it stronger),
// with what stands between your character and each skill (weapon,
// attributes, spirit; never the class, any class can socket any gem). A
// skill is tried in your build on a click: the best supports you have free,
// its damage against your main skill's, what of your tree and gear carries
// over, and the limits in words. Roles come from the skill flags in the
// data where there are any, else from the wording of the game's lines;
// numbers are Path of Building's, and where it has none this says so.
Item {
    id: page
    property var store: null
    readonly property var idea: store ? store.idea : null
    readonly property var mechanics: store && store.mechanics ? store.mechanics.mechanics : []
    readonly property var parts: [["makes", "MAKES IT"], ["uses", "USES IT OR PAYS OFF WITH IT"], ["scales", "MAKES IT STRONGER"],
        ["with", "GOES WITH IT"], ["also", "NAMES IT"]]
    property bool copied: false

    function compact(v) {
        if (Math.abs(v) >= 1000000) return (Math.round(v / 10000) / 100) + "M"
        if (Math.abs(v) >= 10000) return (Math.round(v / 100) / 10) + "k"
        return String(Math.round(v))
    }
    function pct(v) {
        const r = Math.round(v * 10) / 10
        return (r > 0 ? "+" : "") + r + " %"
    }
    function loss(v) {
        const r = Math.round(v)
        return r > 0 ? "−" + r + " %" : r < 0 ? "+" + (-r) + " %" : "0 %"
    }
    function of(list, role) {
        return (list || []).filter(function (e) { return e.role === role })
    }
    function any(role) {
        const i = idea
        if (!i) return false
        return of(i.skills, role).length + of(i.supports, role).length + of(i.nodes, role).length + of(i.uniques, role).length > 0
    }
    /// A skill's number in the list: Path of Building's for the build as it is.
    function number(e) {
        if (e.blocked) return ""
        if (e.dps > 0) return compact(e.dps) + " DPS" + (e.level < e.top ? " at level " + e.level : "")
        if (e.yours) return ""
        return e.dps === undefined ? "" : "no damage number"
    }
    function where(n) {
        if (n.taken > 0) return n.count > 1 ? n.taken + " of " + n.count + " taken" : "taken"
        if (n.foreign) return n.asc ? n.asc + " only" : "no way to it"
        const own = n.asc ? n.asc + " · " : ""
        if (n.dist >= 1000) return own + "not open yet"
        return own + (n.dist === 1 ? "next to your tree" : n.dist + " points away") + (n.count > 1 ? " · " + n.count + " of them" : "")
    }

    /// What of the map ties in with the character: the entries whose lines
    /// also name a mechanic the build already makes, uses or has passives for.
    readonly property var tied: {
        const i = idea
        const out = []
        if (!i) return out
        function add(list, kind) {
            for (let k = 0; k < list.length && out.length < 12; k++) {
                const e = list[k]
                // Not what the character cannot use as it is.
                if (e.role === "with" || e.role === "also" || e.blocked || !e.ties) continue
                for (let t = 0; t < e.ties.length; t++) out.push({ name: e.name, kind: kind, tie: e.ties[t] })
            }
        }
        add(i.skills, "skill")
        add(i.supports, "support")
        add(i.nodes, "passive")
        add(i.uniques, "unique")
        return out
    }

    component Header: Text {
        color: Theme.text()
        font.family: Theme.display
        font.pixelSize: 11
        font.weight: Font.Bold
        font.letterSpacing: 2
        style: Theme.textStyle(); styleColor: Theme.shadow
    }
    component Sub: Text {
        color: Theme.muted()
        font.family: Theme.display
        font.pixelSize: 10
        font.weight: Font.Bold
        font.letterSpacing: 1.5
    }
    component Note: Text {
        width: parent ? parent.width : 0
        wrapMode: Text.WordWrap
        color: Theme.muted()
        font.family: Theme.body
        font.pixelSize: 11
    }
    component Small: TextButton {
        height: 22
        pixelSize: 10
        pad: 8
    }
    // The game's own lines for a thing.
    component Lines: Column {
        id: lines
        property var list: []
        property int most: 4
        spacing: 1
        Repeater {
            model: lines.list.slice(0, lines.most)
            delegate: Text {
                required property string modelData
                width: lines.width
                wrapMode: Text.WordWrap
                text: modelData
                color: Theme.textSoft()
                font.family: Theme.body
                font.pixelSize: 11
            }
        }
    }
    // Where a thing meets what the character already has.
    component Ties: Column {
        id: ties
        property var list: []
        property var shown: []
        spacing: 1
        Repeater {
            model: ties.list || []
            delegate: Text {
                required property var modelData
                width: ties.width
                wrapMode: Text.WordWrap
                text: "Ties in with your " + modelData.name + " (" + modelData["with"] + ")" + (ties.shown.indexOf(modelData.line) < 0 ? ": " + modelData.line : "")
                color: Theme.accent()
                font.family: Theme.body
                font.pixelSize: 11
            }
        }
    }
    // A name with a small tag after it and something at the right.
    component Title: Item {
        id: title
        property string name
        property string tag
        property string mark
        property string aside
        property color asideTint: Theme.textSoft()
        width: parent ? parent.width : 0
        height: 18
        Row {
            spacing: 8
            width: parent.width - rightText.implicitWidth - 10
            clip: true
            Text {
                text: title.name
                color: Theme.text()
                font.family: Theme.body
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Text {
                visible: title.tag.length > 0
                anchors.baseline: parent.children[0].baseline
                text: title.tag
                color: Theme.muted()
                font.family: Theme.body
                font.pixelSize: 11
            }
            Text {
                visible: title.mark.length > 0
                anchors.baseline: parent.children[0].baseline
                text: title.mark
                color: Theme.accent()
                font.family: Theme.display
                font.pixelSize: 10
                font.weight: Font.Bold
                font.letterSpacing: 1.5
            }
        }
        Text {
            id: rightText
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: title.aside
            color: title.asideTint
            font.family: Theme.body
            font.pixelSize: 11
        }
    }

    // A skill: the game's lines, what stands in the way, and the trial.
    component SkillRow: Rectangle {
        id: row
        property var entry
        readonly property var trial: page.store ? (page.store.trials[entry.gem] || null) : null
        readonly property var tried: trial && trial.result ? trial.result : null
        // GC_DEMO=planner-try: the tried skill is brought into view.
        onTriedChanged: if (tried && page.store && page.store.demoOn) Qt.callLater(function () {
            list.contentY = Math.max(0, Math.min(row.mapToItem(column, 0, 0).y - 8, list.contentHeight - list.height))
        })
        width: parent ? parent.width : 0
        height: body.implicitHeight + 16
        color: Qt.rgba(1, 1, 1, 0.03)
        border.color: Theme.divider
        Column {
            id: body
            x: 10
            y: 8
            width: parent.width - 20
            spacing: 3
            Title {
                name: row.entry.name
                tag: row.entry.kind
                mark: row.entry.yours ? "IN YOUR BUILD" : ""
                aside: page.number(row.entry)
                asideTint: row.entry.dps > 0 ? Theme.text() : Theme.muted()
            }
            Lines { width: parent.width; list: row.entry.lines; most: row.entry.role === "with" || row.entry.role === "also" ? 1 : 3 }
            Ties { width: parent.width; list: row.entry.ties; shown: row.entry.lines.slice(0, 3) }
            Repeater {
                model: row.entry.limits
                delegate: Text {
                    required property var modelData
                    width: body.width
                    wrapMode: Text.WordWrap
                    text: modelData.text
                    color: (modelData.kind === "weapon" || modelData.kind === "level") && row.entry.blocked ? Theme.red : "#c4a8f0"
                    font.family: Theme.body
                    font.pixelSize: 11
                }
            }
            Row {
                spacing: 8
                visible: !row.entry.blocked && !row.entry.yours
                Item { width: 1; height: 26 }
                Small {
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.trial && row.trial.busy ? "Trying… " + Math.round(row.trial.done) + " %" : row.tried ? "Try again" : "Try in my build"
                    opacity: row.trial && row.trial.busy ? 0.4 : 1
                    onClicked: if (page.store && !(row.trial && row.trial.busy)) page.store.trySkill(row.entry.gem)
                    Accessible.name: "Try " + row.entry.name + " in my build"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !!row.trial && !!row.trial.error
                    text: row.trial ? row.trial.error : ""
                    color: Theme.red
                    font.family: Theme.body
                    font.pixelSize: 11
                }
            }

            // Tried in the build.
            Column {
                visible: !!row.tried
                width: parent.width
                spacing: 4
                Rectangle { width: parent.width; height: 1; color: Theme.divider }
                Sub { text: row.tried ? "TRIED IN YOUR BUILD · LEVEL " + row.tried.level : "" }
                Text {
                    visible: !!row.tried && row.tried.computed
                    width: parent.width
                    wrapMode: Text.WordWrap
                    textFormat: Text.StyledText
                    text: {
                        const t = row.tried
                        if (!t || !t.computed) return ""
                        const share = t.main.dps > 0 ? Math.round(t.dps / t.main.dps * 100) : 0
                        let s = "<font color=\"" + Theme.accent() + "\"><b>" + page.compact(t.dps) + (t.average ? " a hit" : " DPS") + "</b></font>"
                        if (t.main.dps > 0) s += " · " + share + " % of " + t.main.name + " (" + page.compact(t.main.dps) + ")"
                        if (t.supports.length > 0) s += " · without supports " + page.compact(t.bare)
                        if (t.full) s += "<br>At level " + t.full.level + ", once your attributes carry it: " + page.compact(t.full.dps)
                        return s
                    }
                    color: Theme.textSoft()
                    font.family: Theme.body
                    font.pixelSize: 12
                }
                Flow {
                    visible: !!row.tried && row.tried.supports.length > 0
                    width: parent.width
                    spacing: 10
                    Text { text: "Best supports you have free:"; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 11 }
                    Repeater {
                        model: row.tried ? row.tried.supports : []
                        delegate: Text {
                            required property var modelData
                            textFormat: Text.StyledText
                            text: modelData.name + " <font color=\"" + Theme.accent() + "\">" + page.pct(modelData.gain) + "</font>"
                            color: Theme.textSoft()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }
                    }
                }
                Sub { visible: !!row.tried && row.tried.why.length > 0; text: "WHAT LIMITS IT" }
                Repeater {
                    model: row.tried ? row.tried.why : []
                    delegate: Text {
                        required property string modelData
                        width: body.width
                        wrapMode: Text.WordWrap
                        text: "· " + modelData
                        color: Theme.text()
                        font.family: Theme.body
                        font.pixelSize: 11
                    }
                }
                Sub { visible: !!row.tried && !!row.tried.carry; text: "WHAT OF YOUR BUILD CARRIES OVER (LOST WITHOUT IT)" }
                Column {
                    visible: !!row.tried && !!row.tried.carry
                    width: Math.min(parent.width, 520)
                    spacing: 1
                    Item {
                        width: parent.width
                        height: 15
                        Text { anchors.right: parent.right; anchors.rightMargin: 90; width: 90; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight; text: row.tried ? row.tried.main.name : ""; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 10 }
                        Text { anchors.right: parent.right; width: 86; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight; text: row.entry.name; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 10 }
                    }
                    Repeater {
                        model: {
                            const c = row.tried ? row.tried.carry : null
                            if (!c) return []
                            return [{ label: "Your passive tree", name: "", main: c.tree.main, "this": c.tree["this"] }].concat(c.items)
                        }
                        delegate: Item {
                            required property var modelData
                            width: parent.width
                            height: 15
                            Text {
                                width: parent.width - 190
                                elide: Text.ElideRight
                                text: modelData.label + (modelData.name ? " · " + modelData.name : "")
                                color: Theme.textSoft()
                                font.family: Theme.body
                                font.pixelSize: 11
                            }
                            Text { anchors.right: parent.right; anchors.rightMargin: 90; width: 90; horizontalAlignment: Text.AlignRight; text: page.loss(modelData.main); color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 11 }
                            Text {
                                anchors.right: parent.right; width: 86; horizontalAlignment: Text.AlignRight
                                text: page.loss(modelData["this"])
                                color: modelData["this"] < 1 && modelData.main >= 5 ? Theme.red : Theme.text()
                                font.family: Theme.body; font.pixelSize: 11
                            }
                        }
                    }
                }
                Flow {
                    visible: !!row.tried && row.tried.helps.length > 0
                    width: parent.width
                    spacing: 10
                    Text { text: "Taken notables that carry it:"; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 11 }
                    Repeater {
                        model: row.tried ? row.tried.helps : []
                        delegate: Text {
                            required property var modelData
                            text: modelData.name + " " + Math.round(modelData.pct * 10) / 10 + " %"
                            color: Theme.textSoft()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }
                    }
                }
                Sub { visible: !!row.tried && row.tried.nodes.length > 0; text: page.idea ? "PASSIVES FOR " + page.idea.name.toUpperCase() + " WITHIN REACH, FOR THIS SKILL" : "" }
                Repeater {
                    model: row.tried ? row.tried.nodes : []
                    delegate: Item {
                        required property var modelData
                        width: body.width
                        height: 15
                        Text {
                            width: parent.width - 150
                            elide: Text.ElideRight
                            text: modelData.name + " · " + modelData.lines.join(" · ")
                            color: Theme.textSoft()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }
                        Text {
                            anchors.right: parent.right
                            textFormat: Text.StyledText
                            text: modelData.points + (modelData.points === 1 ? " point" : " points") + " <font color=\"" + Theme.accent() + "\">" + page.pct(modelData.pct) + "</font>"
                            color: Theme.muted()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }
                    }
                }
                Row {
                    spacing: 8
                    Item { width: 1; height: 26 }
                    Small {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Put it in my build"
                        onClicked: if (page.store && row.tried) page.store.putIn(row.tried)
                        Accessible.name: "Put " + row.entry.name + " in my build"
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "As a skill of its own with these supports. Undo takes it out again."
                        color: Theme.muted()
                        font.family: Theme.body
                        font.pixelSize: 11
                    }
                }
            }
        }
    }

    // The mechanics to pick from, and the text for a talk.
    Item {
        id: side
        x: 12
        width: 250
        height: parent.height
        Flickable {
            id: sideList
            width: parent.width - 12
            height: parent.height
            contentHeight: sideColumn.implicitHeight + 12
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: sideColumn
                width: parent.width
                spacing: 6
                Item { width: 1; height: 6 }
                Header { text: "AN IDEA" }
                Rectangle {
                    id: field
                    width: parent.width
                    height: 30
                    color: "transparent"
                    border.color: wordIn.activeFocus ? Theme.accent() : "#3a3842"
                    // A field that is out of sight keeps no focus (and takes no keys).
                    onVisibleChanged: if (!visible) wordIn.focus = false
                    TextInput {
                        id: wordIn
                        anchors.fill: parent
                        anchors.leftMargin: 9
                        anchors.rightMargin: 9
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text()
                        selectionColor: Theme.accent()
                        selectedTextColor: "#0c0c0f"
                        font.family: Theme.body
                        font.pixelSize: 12
                        maximumLength: 40
                        clip: true
                        onAccepted: { if (page.store && text.trim().length >= 3) page.store.askIdea("", text.trim()); focus = false }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: wordIn.text.length === 0
                            text: "Any word: wither, blind, parry…"
                            color: Theme.dim()
                            font: wordIn.font
                        }
                        Accessible.name: "A word to look up in the game's skills, passives and uniques"
                    }
                }
                Note { text: "Pick a mechanic or type a word and press Enter: what in the game makes it, uses it and makes it stronger, and what your character can do with it." }
                Item { width: 1; height: 4 }
                Header { visible: yoursFlow.count > 0; text: "YOUR BUILD TOUCHES" }
                Flow {
                    id: yoursFlow
                    readonly property int count: page.mechanics.filter(function (m) { return m.yours }).length
                    visible: count > 0
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: page.mechanics.filter(function (m) { return m.yours })
                        delegate: Chip {
                            required property var modelData
                            text: modelData.name
                            on: !!page.idea && page.idea.id === modelData.id
                            onClicked: page.store.askIdea(modelData.id, "")
                        }
                    }
                }
                Item { width: 1; height: 4 }
                Header { text: "MECHANICS" }
                Flow {
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: page.mechanics.filter(function (m) { return !m.yours })
                        delegate: Chip {
                            required property var modelData
                            text: modelData.name
                            on: !!page.idea && page.idea.id === modelData.id
                            onClicked: page.store.askIdea(modelData.id, "")
                        }
                    }
                }
                Item { width: 1; height: 8 }
                Header { text: "TALK IT THROUGH" }
                TextButton {
                    text: page.copied ? "Copied" : "Copy as text"
                    height: 26
                    pixelSize: 11
                    pad: 10
                    opacity: page.store && page.store.build ? 1 : 0.4
                    onClicked: if (page.store && page.store.build) page.store.copyBrief(function (text) { nativeWindow.copyText(text); page.copied = true; copiedTimer.restart() })
                    Timer { id: copiedTimer; interval: 2000; onTriggered: page.copied = false }
                }
                Note { text: "Your character and the open map as plain text on the clipboard, to talk an idea through with someone. Nothing is sent from here." }
            }
        }
        WheelScroll { anchors.fill: sideList; flick: sideList; step: 80 }
        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.divider }
    }

    Flickable {
        id: list
        x: side.x + side.width + 12
        width: parent.width - x - 12
        height: parent.height
        contentHeight: column.implicitHeight + 12
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds
        // Another mechanic's map starts at its top.
        property string shownIdea: ""
        Connections {
            target: page.store
            function onIdeaChanged() {
                const name = page.store.idea ? page.store.idea.name : ""
                if (name !== list.shownIdea) { list.shownIdea = name; list.contentY = 0 }
            }
        }
        Column {
            id: column
            width: Math.min(list.width - 8, 860)
            spacing: 8
            Item {
                width: parent.width
                height: 30
                Text {
                    id: ideaName
                    anchors.bottom: parent.bottom
                    text: page.idea ? page.idea.name.toUpperCase() : "BUILD ADVISER"
                    color: Theme.text()
                    font.family: Theme.display
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    font.letterSpacing: 2
                    style: Theme.textStyle(); styleColor: Theme.shadow
                }
                Text {
                    anchors.left: ideaName.right
                    anchors.leftMargin: 12
                    anchors.baseline: ideaName.baseline
                    visible: !!page.store && page.store.ideaBusy
                    text: page.store ? "Reading the game's data… " + Math.round(page.store.ideaDone) + " %" : ""
                    color: Theme.muted()
                    font.family: Theme.body
                    font.pixelSize: 11
                }
                Chip {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    visible: !!page.idea && (page.idea.others > 0 || (!!page.store && page.store.ideaOthers))
                    text: page.store && page.store.ideaOthers ? "Other ascendancies shown" : page.idea ? "Other ascendancies: " + page.idea.others : ""
                    on: !!page.store && page.store.ideaOthers
                    onClicked: if (page.store) page.store.showOthers(!page.store.ideaOthers)
                }
            }
            Note {
                visible: !page.idea
                color: Theme.textSoft()
                font.pixelSize: 12
                text: page.store && page.store.ideaBusy ? "Reading the game's data…"
                    : page.store && page.store.build ? "Pick a mechanic on the left, or type any word. You get its map from the game's data: the skills, supports, passives and uniques that make it, use it or make it stronger, each with what your character would need for it. \"Try in my build\" then puts a skill into your build for a moment and tells you its damage with the best supports you have free, what of your tree and gear carries over to it, and what limits it."
                    : "Open one of your builds first."
            }
            // Where it leads, and what the character has of it.
            Flow {
                visible: !!page.idea && page.idea.links.length > 0
                width: parent.width
                spacing: 6
                Text { height: 24; verticalAlignment: Text.AlignVCenter; text: "Its lines also name:"; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 11 }
                Repeater {
                    model: page.idea ? page.idea.links : []
                    delegate: Chip {
                        required property var modelData
                        text: modelData.name
                        onClicked: page.store.askIdea(modelData.id, "")
                    }
                }
            }
            Note {
                visible: !!page.idea && page.idea.worn.length > 0
                color: Theme.textSoft()
                text: page.idea ? "You wear: " + page.idea.worn.map(function (w) { return w.item + " (" + w.text + ")" }).join(" · ") : ""
            }
            // The synergies: where this mechanic meets what the build has.
            Column {
                visible: page.tied.length > 0
                width: parent.width
                spacing: 3
                Item {
                    width: parent.width
                    height: 22
                    Header { anchors.bottom: parent.bottom; text: "TIES IN WITH YOUR BUILD" }
                }
                Repeater {
                    model: page.tied
                    delegate: Text {
                        required property var modelData
                        width: column.width
                        wrapMode: Text.WordWrap
                        textFormat: Text.StyledText
                        text: "<b>" + modelData.name + "</b> <font color=\"" + Theme.muted() + "\">(" + modelData.kind + ")</font> "
                            + modelData.tie.line + " <font color=\"" + Theme.accent() + "\">Your " + modelData.tie.name + ": " + modelData.tie["with"] + ".</font>"
                        color: Theme.textSoft()
                        font.family: Theme.body
                        font.pixelSize: 11
                    }
                }
            }
            Note {
                visible: !!page.idea
                text: "Sorted by the skill flags in Path of Building's data and by the wording of the game's own lines, which are shown. Numbers are Path of Building's for your build as it is, without supports; \"no damage number\" means it computes none for that skill."
            }

            Repeater {
                model: page.parts
                delegate: Column {
                    id: part
                    required property var modelData
                    readonly property string role: modelData[0]
                    readonly property var skills: page.idea ? page.of(page.idea.skills, role) : []
                    readonly property var supports: page.idea ? page.of(page.idea.supports, role) : []
                    readonly property var nodes: page.idea ? page.of(page.idea.nodes, role) : []
                    readonly property var uniques: page.idea ? page.of(page.idea.uniques, role) : []
                    visible: skills.length + supports.length + nodes.length + uniques.length > 0
                    width: column.width
                    spacing: 6
                    Item {
                        width: parent.width
                        height: 26
                        Header { anchors.bottom: parent.bottom; text: part.modelData[1] }
                    }
                    Sub { visible: part.skills.length > 0; text: "SKILLS" }
                    Repeater {
                        model: part.skills
                        delegate: SkillRow {
                            required property var modelData
                            entry: modelData
                        }
                    }
                    Sub { visible: part.supports.length > 0; text: "SUPPORTS" }
                    Repeater {
                        model: part.supports
                        delegate: Column {
                            id: support
                            required property var modelData
                            width: part.width
                            spacing: 1
                            Title {
                                name: support.modelData.name
                                tag: support.modelData.lineage ? "lineage" : ""
                                mark: support.modelData.yours ? "IN YOUR BUILD" : ""
                                aside: support.modelData.fits.length > 0 ? "fits your " + support.modelData.fits.join(", ") : "fits none of your skills"
                                asideTint: support.modelData.fits.length > 0 ? Theme.text() : Theme.muted()
                            }
                            Lines { width: parent.width; list: support.modelData.lines; most: 3 }
                            Ties { width: parent.width; list: support.modelData.ties; shown: support.modelData.lines.slice(0, 3) }
                            Item { width: 1; height: 3 }
                        }
                    }
                    Sub { visible: part.nodes.length > 0; text: "PASSIVES" }
                    Repeater {
                        model: part.nodes
                        delegate: Column {
                            id: node
                            required property var modelData
                            width: part.width
                            spacing: 1
                            Title {
                                name: node.modelData.name
                                tag: node.modelData.kind === "Normal" ? "" : node.modelData.kind.toLowerCase()
                                mark: node.modelData.taken > 0 ? "TAKEN" : ""
                                aside: page.where(node.modelData)
                                asideTint: node.modelData.foreign ? Theme.muted() : Theme.textSoft()
                            }
                            Lines { width: parent.width; list: node.modelData.lines; most: 5 }
                            Ties { width: parent.width; list: node.modelData.ties; shown: node.modelData.lines }
                            Item { width: 1; height: 3 }
                        }
                    }
                    Sub { visible: part.uniques.length > 0; text: "UNIQUES" }
                    Repeater {
                        model: part.uniques
                        delegate: Column {
                            id: unique
                            required property var modelData
                            width: part.width
                            spacing: 1
                            Title {
                                name: unique.modelData.name
                                tag: unique.modelData.base
                            }
                            Lines { width: parent.width; list: unique.modelData.lines; most: 4 }
                            Ties { width: parent.width; list: unique.modelData.ties; shown: unique.modelData.lines }
                            Item { width: 1; height: 3 }
                        }
                    }
                }
            }
            Note {
                visible: !!page.idea && !page.any("makes") && !page.any("uses") && !page.any("scales") && !page.any("with") && !page.any("also")
                color: Theme.textSoft()
                font.pixelSize: 12
                text: "Nothing in the game's skills, passives or uniques names that."
            }
        }
    }
    WheelScroll { anchors.fill: list; flick: list; step: 80 }
    Rectangle {
        readonly property real over: list.contentHeight - list.height
        visible: over > 1
        x: list.x + list.width + 2
        y: over > 0 ? (list.height - height) * Math.max(0, Math.min(1, list.contentY / over)) : 0
        width: 2
        height: list.contentHeight > 0 ? Math.max(24, list.height * list.height / list.contentHeight) : 0
        color: Qt.rgba(1, 1, 1, 0.2)
    }
}
