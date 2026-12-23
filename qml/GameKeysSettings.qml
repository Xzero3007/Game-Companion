import QtQuick
import GameCompanion
import "theme.js" as Theme
import "plugins.js" as Plugins
import "gamekeys.js" as GameKeys

// Settings → Shortcuts: what the four game keys do, one choice per game
// (MN, 2026-12-23: "je nach spiel ... die selben tasten belegen"), and what
// the ring round the mouse shows there.
Column {
    id: page
    property var keys: []
    property var kept: ({})
    property var plugins: null
    /// The ChoiceList that shows the actions.
    property var choices: null
    /// The game whose keys show.
    property string game: "other"
    spacing: 6

    /// The games with keys of their own: the modules, the running game,
    /// those chosen for before, and every other game.
    readonly property var games: {
        const out = [{ id: "poe2", name: "Path of Exile 2" }, { id: "aion2", name: "AION 2" }]
        const add = (id, name) => { if (id && id !== "other" && !out.some((g) => g.id === id)) out.push({ id: id, name: name || id }) }
        const library = JSON.parse(Games.library)
        const nameOf = (id) => { const g = library.find((x) => x.id === id); return g ? g.name : id }
        add(Games.runningKnown === "poe2" || Games.runningKnown === "aion2" ? "" : Games.running, Games.runningName)
        for (const id in page.kept) add(id, nameOf(id))
        out.push({ id: "other", name: "Desktop and other games" })
        return out
    }
    readonly property var actions: GameKeys.actionsFor(game).filter((a) => !a.plugin || Plugins.choice(plugins, a.plugin).on)

    function nameOf(action) {
        const list = GameKeys.actionsFor(game)
        for (let i = 0; i < list.length; i++) if (list[i].id === action) return list[i].name
        return ""
    }
    function stateOf(id) { for (let i = 0; i < keys.length; i++) if (keys[i].id === id) return keys[i]; return { key: "", state: "nokey" } }

    component Head: Text { style: Theme.textStyle(); styleColor: Theme.shadow
        topPadding: 10
        color: Theme.muted()
        font.family: Theme.display
        font.pixelSize: 13
        font.weight: Font.Bold
        font.letterSpacing: 1.5
    }
    component Line: Text { style: Theme.textStyle(); styleColor: Theme.shadow
        width: page.width
        wrapMode: Text.WordWrap
        color: Theme.dim()
        font.family: Theme.body
        font.pixelSize: 11
    }

    Head { text: "GAME KEYS" }
    Line { text: "The same key does something else in each game. Pick a game, then what its keys do." }
    Flow {
        width: parent.width
        spacing: 6
        Repeater {
            model: page.games
            Chip { required property var modelData; text: modelData.name; on: page.game === modelData.id; onClicked: page.game = modelData.id }
        }
    }
    Repeater {
        model: GameKeys.KEYS
        delegate: Item {
            id: line
            required property var modelData
            readonly property var bound: page.stateOf(modelData.id)
            width: page.width
            height: 44
            Text { style: Theme.textStyle(); styleColor: Theme.shadow
                anchors.verticalCenter: parent.verticalCenter
                width: 112
                elide: Text.ElideRight
                text: line.bound.key ? line.bound.key.toUpperCase() : "NO KEY YET"
                color: line.bound.key ? Theme.accent() : Theme.dim()
                font.family: Theme.display
                font.pixelSize: line.bound.key ? 15 : 12
                font.weight: Font.Bold
                font.letterSpacing: 1
            }
            SelectBox {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 120
                choices: page.choices
                accessibleName: line.modelData.name
                options: page.actions.map((a) => ({ id: a.id, name: a.name }))
                current: GameKeys.actionOf(page.kept, page.game, line.modelData.id)
                placeholder: page.nameOf(current)
                onChosen: (id) => Companion.setGameKey(page.game, line.modelData.id, id)
            }
        }
    }

    component RingChoice: Flow {
        id: choice
        property string which
        readonly property var chosen: GameKeys.ringChosen(page.kept, page.game, which)
        width: page.width
        spacing: 6
        Repeater {
            model: GameKeys.ringAll(page.game, choice.which)
            Chip {
                required property var modelData
                visible: !GameKeys.pluginOf(modelData.id) || Plugins.choice(page.plugins, GameKeys.pluginOf(modelData.id)).on
                text: modelData.label
                icon: modelData.icon
                on: choice.chosen.indexOf(modelData.id) >= 0
                onClicked: Companion.setGameKey(page.game, "ring-" + choice.which, GameKeys.ringWith(page.kept, page.game, choice.which, modelData.id))
            }
        }
    }
    readonly property bool hasInside: GameKeys.ringAll(game, "inside").length > 0
    Head { visible: page.hasInside; text: "INNER RING: THE GAME" }
    RingChoice { visible: page.hasInside; which: "inside" }
    Head { text: page.hasInside ? "OUTER RING: GAME COMPANION" : "THE RING" }
    RingChoice { which: "outside" }
    Line { text: "What the ring round the mouse shows here. At least three parts stay in a ring." }
}
