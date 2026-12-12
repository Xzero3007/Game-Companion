import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// The PoE 2 build planner (MN, 2026-12-12; stage 1 of
// poe2-planner/plan.md in the project folder): paste a Path of Building
// code, see the build's numbers, its passive tree and the heatmap of what
// each point would bring (Path of Building's own node power), with the best
// next points; a hovered node shows what taking it (with its path) or
// leaving it changes. Every number comes from Path of Building Community's
// engine.
Panel {
    id: win
    panelId: "poe2-planner"
    title: "Planner"
    tag: "PoE 2"
    width: 1180
    minWidth: 820
    maxWidth: 1600
    stretchy: true
    minGrow: -200
    maxGrow: 500
    pinnable: false

    property var store: null
    readonly property var build: store ? store.build : null
    property bool copied: false

    readonly property var heatStats: [["FullDPS", "DPS"], ["Life", "Life"], ["EnergyShield", "ES"], ["TotalEHP", "EHP"]]
    readonly property var offence: ["FullDPS", "CombinedDPS", "TotalDPS", "AverageDamage", "Speed", "CritChance", "CritMultiplier", "HitChance"]
    readonly property var defence: ["Life", "LifeUnreserved", "LifeRegenRecovery", "EnergyShield", "Mana", "Spirit", "SpiritUnreserved", "Armour", "Evasion", "EffectiveBlockChance", "TotalEHP", "EffectiveMovementSpeedMod"]
    readonly property var resists: ["FireResist", "ColdResist", "LightningResist", "ChaosResist"]
    readonly property var attributes: ["Str", "Dex", "Int"]
    readonly property var percent: ({ CritChance: true, HitChance: true, EffectiveBlockChance: true, FireResist: true, ColdResist: true, LightningResist: true, ChaosResist: true })

    function format(key, v) {
        if (key === "EffectiveMovementSpeedMod") return Math.round(v * 100) + "%"
        if (key === "CritMultiplier") return (Math.round(v * 100) / 100) + "×"
        if (key === "Speed") return (Math.round(v * 100) / 100) + "/s"
        if (percent[key]) return (Math.round(v * 10) / 10) + "%"
        if (Math.abs(v) >= 100000) return (Math.round(v / 100) / 10) + "k"
        if (Math.abs(v) >= 100) return String(Math.round(v))
        return String(Math.round(v * 10) / 10)
    }
    function statsOf(keys) {
        if (!build) return []
        const out = []
        for (let k = 0; k < keys.length; k++) for (let i = 0; i < build.stats.length; i++) {
            const s = build.stats[i]
            if (s.key === keys[k] && !(s.value === 0 && keys[k] !== "Life" && win.resists.indexOf(keys[k]) < 0)) out.push(s)
        }
        return out
    }
    /// The best next points: the most gain per point spent on the way.
    readonly property var bestNext: {
        const p = store ? store.power : null
        if (!p) return []
        const list = p.nodes.filter(function (n) { return n.path > 0 && n.dist > 0 })
        list.sort(function (a, b) { return b.path / b.dist - a.path / a.dist })
        return list.slice(0, 14)
    }
    readonly property var deltaNames: [["dps", "DPS"], ["Life", "Life"], ["EnergyShield", "ES"], ["Mana", "Mana"], ["Spirit", "Spirit"], ["Armour", "Armour"], ["Evasion", "Evasion"], ["FireResist", "Fire res"], ["ColdResist", "Cold res"], ["LightningResist", "Lightning res"], ["ChaosResist", "Chaos res"], ["TotalEHP", "EHP"], ["Str", "Str"], ["Dex", "Dex"], ["Int", "Int"]]
    function deltaLines(d) {
        if (!d) return []
        const out = []
        for (let i = 0; i < deltaNames.length; i++) {
            const v = d[deltaNames[i][0]]
            if (v === undefined || Math.abs(v) < 0.05) continue
            out.push({ text: (v > 0 ? "+" : "") + win.format(deltaNames[i][0] === "dps" ? "FullDPS" : deltaNames[i][0], v) + " " + deltaNames[i][1], up: v > 0 })
        }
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
    component StatLine: Item {
        property string label
        property string value
        property color tint: Theme.text()
        width: parent ? parent.width : 0
        height: 19
        Text { text: parent.label; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12 }
        Text { anchors.right: parent.right; text: parent.value; color: parent.tint; font.family: Theme.body; font.pixelSize: 12; font.weight: Font.Medium }
    }

    Column {
        width: parent.width
        spacing: 0

        // The build, and the code.
        Item {
            width: parent.width
            height: 54
            Column {
                anchors.left: parent.left
                anchors.right: tools.left
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: win.build ? (win.build.ascendancy || win.build.class) + " · level " + win.build.level + (win.build.skill ? " · " + win.build.skill : "")
                        : win.store && win.store.engineState === "starting" ? "Starting Path of Building…" : "No build"
                    color: Theme.text()
                    font.family: Theme.body
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: win.store && win.store.error ? win.store.error
                        : win.build ? win.build.points + " passive points · tree " + win.build.treeVersion.replace("_", ".")
                        : "Paste a Path of Building code (Ctrl+V into the field) and press Load."
                    color: win.store && win.store.error ? Theme.red : Theme.muted()
                    font.family: Theme.body
                    font.pixelSize: 12
                }
            }
            Row {
                id: tools
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Rectangle {
                    width: 260
                    height: 30
                    color: "transparent"
                    border.color: codeIn.activeFocus ? Theme.accent : "#3a3842"
                    TextInput {
                        id: codeIn
                        anchors.fill: parent
                        anchors.leftMargin: 9
                        anchors.rightMargin: 9
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text()
                        selectionColor: Theme.accent
                        selectedTextColor: "#0c0c0f"
                        font.family: Theme.body
                        font.pixelSize: 12
                        maximumLength: 200000
                        clip: true
                        onAccepted: loadButton.clicked()
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: codeIn.text.length === 0
                            text: "Path of Building code…"
                            color: Theme.dim()
                            font: codeIn.font
                        }
                        Accessible.name: "Path of Building code"
                    }
                }
                TextButton {
                    id: loadButton
                    text: win.store && win.store.busy ? "Loading" : "Load"
                    height: 30
                    pixelSize: 12
                    onClicked: {
                        if (!win.store) return
                        if (codeIn.text.trim() === "") codeIn.paste()
                        if (codeIn.text.trim() === "") return
                        win.store.load(codeIn.text, true)
                        codeIn.text = ""
                    }
                }
                TextButton {
                    visible: !!win.build
                    text: win.copied ? "Copied" : "Copy code"
                    height: 30
                    pixelSize: 12
                    onClicked: win.store.copyCode(function (code) { nativeWindow.copyText(code); win.copied = true; copiedTimer.restart() })
                    Timer { id: copiedTimer; interval: 2000; onTriggered: win.copied = false }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.divider }

        Row {
            width: parent.width
            height: Math.max(320, 560 + win.grow)

            // The build's numbers.
            Item {
                width: 230
                height: parent.height
                Flickable {
                    id: statsList
                    width: parent.width - 12
                    height: parent.height
                    contentHeight: statsColumn.implicitHeight + 10
                    clip: true
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: statsColumn
                        width: statsList.width
                        spacing: 2
                        Repeater {
                            model: [["OFFENCE", win.offence], ["DEFENCE", win.defence], ["RESISTANCES", win.resists], ["ATTRIBUTES", win.attributes]]
                            delegate: Column {
                                id: block
                                required property var modelData
                                readonly property var lines: win.statsOf(modelData[1])
                                width: statsColumn.width
                                visible: lines.length > 0
                                Header { topPadding: 12; bottomPadding: 4; text: block.modelData[0] }
                                Repeater {
                                    model: block.lines
                                    delegate: StatLine {
                                        required property var modelData
                                        label: modelData.label
                                        value: win.format(modelData.key, modelData.value)
                                        tint: win.resists.indexOf(modelData.key) >= 0 ? (modelData.value >= 75 ? Theme.text() : Theme.red) : Theme.text()
                                    }
                                }
                            }
                        }
                    }
                }
                WheelScroll { anchors.fill: statsList; flick: statsList; step: 80 }
                Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.divider }
            }

            // The passive tree.
            PassiveTree {
                id: treeView
                width: parent.width - 230 - 270
                height: parent.height
                tree: win.store ? win.store.tree : null
                alloc: win.build ? win.build.alloc : []
                power: win.store ? win.store.power : null
                ascendancy: win.build ? win.build.ascendancy : ""
                onHovered: (id) => { if (win.store) win.store.hover(id) }
                Text {
                    anchors.centerIn: parent
                    visible: !treeView.tree
                    text: win.build ? "Drawing the tree…" : ""
                    color: Theme.dim()
                    font.family: Theme.body
                    font.pixelSize: 12
                }
                Text {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    anchors.margins: 8
                    visible: !!treeView.tree
                    text: "Drag to move · wheel to zoom · double-click to fit"
                    color: Theme.dim()
                    font.family: Theme.body
                    font.pixelSize: 10
                }
            }

            // The heatmap, the best next points, the hovered node.
            Item {
                width: 270
                height: parent.height
                Rectangle { width: 1; height: parent.height; color: Theme.divider }
                Flickable {
                    id: side
                    x: 12
                    width: parent.width - 12
                    height: parent.height
                    contentHeight: sideColumn.implicitHeight + 10
                    clip: true
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: sideColumn
                        width: side.width
                        spacing: 6
                        Item {
                            width: parent.width
                            height: 26
                            Header { anchors.bottom: parent.bottom; text: "HEATMAP" }
                            Text {
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                text: win.store && win.store.heatBusy ? Math.round(win.store.heatDone) + "%" : ""
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 11
                            }
                        }
                        Flow {
                            width: parent.width
                            spacing: 6
                            Repeater {
                                model: win.heatStats
                                delegate: Chip {
                                    required property var modelData
                                    text: modelData[1]
                                    on: !!win.store && win.store.heatStat === modelData[0]
                                    onClicked: if (win.store && win.build) win.store.heat(modelData[0])
                                }
                            }
                            Chip {
                                text: win.store && win.store.heatDepth === 0 ? "Whole tree" : "Near"
                                on: !!win.store && win.store.heatDepth === 0
                                onClicked: if (win.store) { win.store.heatDepth = win.store.heatDepth === 0 ? 10 : 0; if (win.build) win.store.heat(win.store.heatStat) }
                            }
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: win.store && win.store.heatDepth === 0 ? "Every point of the tree is priced: this takes a few seconds." : "Points up to 10 steps from yours are priced."
                            color: Theme.dim()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }

                        // The hovered node.
                        Rectangle {
                            width: parent.width
                            height: hoverColumn.implicitHeight + 14
                            visible: !!treeView.hoverNode
                            color: Qt.rgba(1, 1, 1, 0.03)
                            border.color: Theme.divider
                            Column {
                                id: hoverColumn
                                x: 10; y: 7
                                width: parent.width - 20
                                spacing: 3
                                Text {
                                    width: parent.width
                                    wrapMode: Text.WordWrap
                                    text: treeView.hoverNode ? treeView.hoverNode.name : ""
                                    color: Theme.text()
                                    font.family: Theme.body
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                                Repeater {
                                    model: treeView.hoverNode ? treeView.hoverNode.sd : []
                                    delegate: Text {
                                        required property var modelData
                                        width: hoverColumn.width
                                        wrapMode: Text.WordWrap
                                        text: modelData
                                        color: "#8888ff"
                                        font.family: Theme.body
                                        font.pixelSize: 12
                                    }
                                }
                                Text {
                                    visible: !!win.store && !!win.store.nodeInfo
                                    topPadding: 4
                                    text: win.store && win.store.nodeInfo ? (win.store.nodeInfo.alloc ? "Leaving it (" + win.store.nodeInfo.points + (win.store.nodeInfo.points === 1 ? " point" : " points") + "):" : "Taking it (" + win.store.nodeInfo.points + (win.store.nodeInfo.points === 1 ? " point" : " points") + "):") : ""
                                    color: Theme.muted()
                                    font.family: Theme.body
                                    font.pixelSize: 11
                                }
                                Repeater {
                                    model: win.store && win.store.nodeInfo ? win.deltaLines(win.store.nodeInfo.delta) : []
                                    delegate: Text {
                                        required property var modelData
                                        text: modelData.text
                                        color: modelData.up ? Theme.accentLight : Theme.red
                                        font.family: Theme.body
                                        font.pixelSize: 12
                                    }
                                }
                            }
                        }

                        Header { topPadding: 8; text: "BEST NEXT POINTS"; visible: win.bestNext.length > 0 }
                        Repeater {
                            model: win.bestNext
                            delegate: Item {
                                required property var modelData
                                width: sideColumn.width
                                height: 20
                                Text {
                                    anchors.left: parent.left
                                    anchors.right: gain.left
                                    anchors.rightMargin: 8
                                    elide: Text.ElideRight
                                    text: modelData.name + "  ·  " + modelData.dist + (modelData.dist === 1 ? " pt" : " pts")
                                    color: Theme.textSoft()
                                    font.family: Theme.body
                                    font.pixelSize: 12
                                }
                                Text {
                                    id: gain
                                    anchors.right: parent.right
                                    text: "+" + win.format(win.store.power.stat, modelData.path)
                                    color: Theme.accentLight
                                    font.family: Theme.body
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }
                            }
                        }
                        Text {
                            visible: !!win.store && !!win.store.power && win.bestNext.length === 0
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: "No point nearby raises " + (win.store && win.store.power ? win.store.power.label : "") + "."
                            color: Theme.dim()
                            font.family: Theme.body
                            font.pixelSize: 12
                        }
                        TextButton {
                            visible: !!win.build
                            text: "Forget this build"
                            danger: true
                            height: 28
                            pixelSize: 11
                            onClicked: win.store.forget()
                        }
                        Text {
                            width: parent.width
                            topPadding: 6
                            wrapMode: Text.WordWrap
                            text: "Every number is computed by Path of Building Community's engine (MIT), on this computer. The kept build also tells the crafting helper which mods fit it."
                            color: Theme.dim()
                            font.family: Theme.body
                            font.pixelSize: 11
                        }
                    }
                }
                WheelScroll { anchors.fill: side; flick: side; step: 80 }
            }
        }
    }
}
