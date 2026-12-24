import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// The planner's MY BUILD tab (MN, 2026-12-23: "das heisst, dass ich meinen
// Build definieren koennen muss, an einer Stelle"). Left: what the planner
// read out of the build, and how it knows; each can be corrected. Middle:
// what it cannot see. Right: the taken points that do nothing for this
// build. Tooltips, CONFIG and STRONGER go by it. Kept with the build.
Item {
    id: page
    property var store: null
    signal showPoint(int id)
    readonly property var about: store ? store.about : null
    readonly property var profile: store ? store.profile : ({})

    /// The points that do nothing, those of one name and reason together.
    readonly property var idlePoints: {
        const out = [], at = {}
        const list = about ? about.bad : []
        for (let i = 0; i < list.length; i++) {
            const key = list[i].name + "|" + list[i].why
            if (at[key] === undefined) { at[key] = out.length; out.push(Object.assign({ count: 1 }, list[i])) } else out[at[key]].count++
        }
        return out
    }

    /// The skills that hit, each name once (the strongest).
    readonly property var skills: {
        const out = [], seen = {}
        const list = about && about.skills ? about.skills.slice() : []
        list.sort(function (a, b) { return (b.main - a.main) || (b.counts - a.counts) || b.dps - a.dps })
        for (let i = 0; i < list.length; i++) if (!seen[list[i].name] && (list[i].dps > 0 || list[i].counts)) { seen[list[i].name] = true; out.push(list[i]) }
        return out
    }

    component Head: Text { color: Theme.text(); font.family: Theme.display; font.pixelSize: 13; font.weight: Font.Bold; font.letterSpacing: 2; bottomPadding: 2 }
    component Say: Text { width: parent ? parent.width : 0; wrapMode: Text.WordWrap; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 12 }
    // A question with its answers; the first is usually "as found".
    component Ask: Column {
        id: ask
        property string name: ""
        property string says: ""
        property var choices: []
        property var now: undefined
        signal chosen(var value)
        width: parent ? parent.width : 0
        spacing: 5
        Text { text: ask.name; color: Theme.text(); font.family: Theme.body; font.pixelSize: 14; font.weight: Font.DemiBold }
        Say { visible: ask.says !== ""; text: ask.says }
        Flow {
            width: parent.width
            spacing: 6
            Repeater {
                model: ask.choices
                delegate: Chip { required property var modelData; text: modelData[1]; on: ask.now === modelData[0]; onClicked: ask.chosen(modelData[0]) }
            }
        }
        Item { width: 1; height: 7 }
    }
    // Several at once (damage types, ailments): a click corrects one.
    component Many: Column {
        id: many
        property string name: ""
        property string says: ""
        property var all: []
        property var on: []
        property bool changed: false
        signal picked(var list)
        signal asFound()
        width: parent ? parent.width : 0
        spacing: 5
        Text { text: many.name; color: Theme.text(); font.family: Theme.body; font.pixelSize: 14; font.weight: Font.DemiBold }
        Say { visible: many.says !== ""; text: many.says }
        Flow {
            width: parent.width
            spacing: 6
            Repeater {
                model: many.all
                delegate: Chip {
                    required property string modelData
                    text: modelData
                    on: many.on.indexOf(modelData) >= 0
                    onClicked: many.picked(on ? many.on.filter(function (x) { return x !== modelData }) : many.on.concat([modelData]))
                }
            }
            TextButton { visible: many.changed; text: "As found"; height: 24; pixelSize: 11; pad: 9; onClicked: many.asFound() }
        }
        Item { width: 1; height: 7 }
    }

    Flickable {
        id: list
        x: 14
        width: parent.width - 24
        height: parent.height
        contentHeight: Math.max(found.height, asked.height, idle.height) + 20
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds
        readonly property real each: (width - 2 * 22 - 6) / 3
        Text { visible: !page.about; y: 12; text: page.store && page.store.build ? "Reading your build…" : "Open one of your builds first."; color: Theme.dim(); font.family: Theme.body; font.pixelSize: 13 }

        Column {
            id: found
            visible: !!page.about
            y: 10
            width: list.each
            spacing: 4
            Head { text: "WHAT I FOUND" }
            Say { text: "Read from your gear, gems and tree. Wrong? Correct it here." }
            Item { width: 1; height: 6 }
            Ask {
                name: "Main skill"
                says: page.about ? (page.about.kind === "spell" ? "A spell. " : page.about.kind === "attack" ? "An attack. " : page.about.kind === "minions" ? "Minions. " : "") + "The big numbers (DPS) are this skill's. Advice counts the others below too." : ""
                choices: page.about ? page.about.groups.map(function (g) { return [g.group, g.name] }) : []
                now: { const g = page.about ? page.about.groups.filter(function (x) { return x.main })[0] : null; return g ? g.group : 0 }
                onChosen: (v) => { if (v !== now) page.store.setMain(v) }
            }
            Ask {
                visible: !!page.about && (page.about.freezeHit > 0 || page.about.freeze)
                name: "Does your build live on freezing?"
                says: { const a = page.about; return !a ? "" : (a.freezeFound ? "It looks so: " : "It does not look so. ") + (a.freezeFound ? (a.freezers.length > 0 ? a.freezers.slice(0, 3).join(", ") + "; " : "") + a.freezeBy + " freezes best." : "Say yes if it does.") + " Yes: freezing counts in every advice, and nothing that weakens it is proposed." }
                choices: [[undefined, "As found"], [true, "Yes"], [false, "No"]]
                now: page.profile.freeze
                onChosen: (v) => page.store.say("freeze", v)
            }
            Column {
                width: parent.width
                spacing: 3
                visible: !!page.about && page.skills.length > 1
                Text { text: "Skills that count"; color: Theme.text(); font.family: Theme.body; font.pixelSize: 14; font.weight: Font.DemiBold }
                Say { text: "Ticked: a point, support or item is judged by what it does for these together. The damage is of one use after the other, without what skills do to each other." }
                Repeater {
                    model: page.skills
                    delegate: Item {
                        id: skill
                        required property var modelData
                        width: parent ? parent.width : 0
                        height: skillText.implicitHeight + 8
                        Rectangle {
                            y: 5
                            width: 16; height: 16
                            color: "transparent"
                            border.width: 2
                            border.color: skill.modelData.counts ? Theme.accent() : "#6a6772"
                            Rectangle { visible: skill.modelData.counts; anchors.centerIn: parent; width: 8; height: 8; color: Theme.accent() }
                        }
                        Column {
                            id: skillText
                            x: 26; y: 3
                            width: parent.width - 26
                            Text { width: parent.width; elide: Text.ElideRight; text: skill.modelData.name + (skill.modelData.main ? "  ·  main skill" : ""); color: Theme.text(); font.family: Theme.body; font.pixelSize: 13 }
                            Say {
                                text: {
                                    const s = skill.modelData, parts = []
                                    if (s.hit > 0) parts.push(page.store.brief_(s.hit) + " a hit")
                                    if (s.dps > 0) parts.push(page.store.brief_(s.dps) + " DPS")
                                    for (let i = 0; i < s.ailments.length; i++) if (s.ailments[i][0] !== "Freeze" && s.ailments[i][1] >= 5) parts.push(s.ailments[i][0].toLowerCase() + " " + Math.round(s.ailments[i][1]) + "%")
                                    return parts.join(" · ") + (s.beyond ? ". " + s.beyond : "")
                                }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: !skill.modelData.main
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                const on = page.skills.filter(function (x) { return x.counts }).map(function (x) { return x.name })
                                const n = skill.modelData.name
                                page.store.say("skills", skill.modelData.counts ? on.filter(function (x) { return x !== n }) : on.concat([n]))
                            }
                            Accessible.role: Accessible.CheckBox
                            Accessible.checked: skill.modelData.counts
                            Accessible.name: skill.modelData.name + " counts"
                        }
                    }
                }
                TextButton { visible: page.profile.skills !== undefined; text: "As found"; height: 24; pixelSize: 11; pad: 9; onClicked: page.store.say("skills", undefined) }
                Item { width: 1; height: 7 }
            }
            Many {
                name: "Damage"
                says: page.about ? "What a hit of " + page.about.skill + " is made of." : ""
                all: ["Physical", "Fire", "Cold", "Lightning", "Chaos"]
                on: page.about ? page.about.deals : []
                changed: page.profile.damage !== undefined
                onPicked: (l) => page.store.say("damage", l)
                onAsFound: page.store.say("damage", undefined)
            }
            Many {
                name: "Ailments"
                says: { const a = page.about; if (!a) return ""; const parts = []; for (const k in a.chance) if (a.chance[k] >= 0.5) parts.push(k + " " + Math.round(a.chance[k]) + "% of hits"); return parts.length > 0 ? parts.join(", ") + "." : "Your hits cause none." }
                all: ["Ignite", "Chill", "Freeze", "Shock", "Electrocute", "Bleed", "Poison"]
                on: page.about ? page.about.ailments : []
                changed: page.profile.ailments !== undefined
                onPicked: (l) => page.store.say("ailments", l)
                onAsFound: page.store.say("ailments", undefined)
            }
            Ask {
                name: "Do you crit?"
                says: page.about ? page.about.critWhy : ""
                choices: [[undefined, "As found"], ["yes", "Yes"], ["no", "No"]]
                now: page.profile.crit
                onChosen: (v) => page.store.say("crit", v)
            }
            Ask {
                name: "Mana flask"
                says: { const a = page.about; return !a ? "" : a.manaUsed ? "You use " + (a.mana ? a.mana.name : "one") + "." : a.manaWhy || "" }
                choices: [[undefined, "As found"], ["yes", "I use it"], ["no", "I don't"]]
                now: page.profile.mana
                onChosen: (v) => page.store.say("mana", v)
            }
            Ask {
                name: "Life flask"
                says: { const a = page.about; return !a ? "" : a.lifeUsed ? "You use " + (a.life ? a.life.name : "one") + "." : a.lifeWhy || "" }
                choices: [[undefined, "As found"], ["yes", "I use it"], ["no", "I don't"]]
                now: page.profile.life
                onChosen: (v) => page.store.say("life", v)
            }
            Ask { name: "What keeps you alive"; says: page.about ? page.about.alive + ": " + page.about.aliveWhy : "" }
        }

        Column {
            id: asked
            visible: !!page.about
            x: list.each + 22
            y: 10
            width: list.each
            spacing: 4
            Head { text: "WHAT ONLY YOU KNOW" }
            Say { text: "No build says this. The planner's advice follows your answers." }
            Item { width: 1; height: 6 }
            Ask { name: "I mostly fight"; choices: [["boss", "Bosses"], ["maps", "Maps"], [undefined, "Both"]]; now: page.profile.fight; onChosen: (v) => page.store.say("fight", v) }
            Ask { name: "While I fight, I am"; choices: [["moving", "Moving"], ["standing", "Standing"], [undefined, "Both"]]; now: page.profile.moves; onChosen: (v) => page.store.say("moves", v) }
            Ask { name: "I get hit"; choices: [["often", "Often"], ["seldom", "Seldom"], [undefined, "Not sure"]]; now: page.profile.hit; onChosen: (v) => page.store.say("hit", v) }
            Ask {
                visible: !!page.about && page.about.infusions.length > 0
                name: "I pick up infusions"
                says: page.about && page.about.infusions.length > 0 ? page.about.infusions[0] + " makes them." : ""
                choices: [[true, "Always"], [false, "No"], [undefined, "Sometimes"]]
                now: page.profile.infusions
                onChosen: (v) => page.store.say("infusions", v)
            }
            Ask {
                visible: !!page.about && !!page.about.curse
                name: "I curse first"
                says: page.about && page.about.curse ? page.about.curse + " is a curse." : ""
                choices: [[true, "Always"], [false, "No"], [undefined, "Sometimes"]]
                now: page.profile.curses
                onChosen: (v) => page.store.say("curses", v)
            }
        }

        Column {
            id: idle
            visible: !!page.about
            x: 2 * (list.each + 22)
            y: 10
            width: list.each
            spacing: 4
            Head { text: "POINTS THAT DO NOTHING" }
            Say { text: page.about && page.about.bad.length > 0 ? "Taken, but useless for you, and why. A click shows the point in the tree (red \"!\" there)." : "None: every point you took does something for this build." }
            Item { width: 1; height: 6 }
            Repeater {
                model: page.idlePoints
                delegate: Rectangle {
                    id: point
                    required property var modelData
                    width: idle.width
                    height: pointText.implicitHeight + 12
                    color: pointArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Theme.card()
                    Rectangle { width: 3; height: parent.height; color: point.modelData.says === "no" ? "#ff6b5e" : "#e0a526" }
                    Column {
                        id: pointText
                        x: 12; y: 6
                        width: parent.width - 20
                        spacing: 1
                        Text { width: parent.width; elide: Text.ElideRight; text: (point.modelData.count > 1 ? point.modelData.count + "× " : "") + point.modelData.name + (point.modelData.says === "part" ? "  ·  only in part" : ""); color: Theme.text(); font.family: Theme.body; font.pixelSize: 13; font.weight: point.modelData.notable ? Font.DemiBold : Font.Normal }
                        Say { text: point.modelData.why }
                    }
                    MouseArea { id: pointArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.showPoint(point.modelData.id); Accessible.role: Accessible.Button; Accessible.name: "Show " + point.modelData.name + " in the tree" }
                }
            }
        }
    }
    WheelScroll { anchors.fill: list; flick: list; step: 90 }
}
