import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme
import "craftkit.js" as CK

// The PoE 2 crafting helper over the game (MN, 2026-12-12; design
// mockups/poe2-craft in the project folder): the copied item with its
// prefix and suffix slots, the whole mod pool of its base at its item
// level (prefixes, suffixes), a click wants a mod (gold), a click on its
// tier bars sets the worst tier still good enough; mods on the item are
// red, with their tier filled, and locked. On the right the target and the
// currencies that fit next, with poe.ninja's prices. Takes clicks also
// while the overlay is locked; × closes it.
Panel {
    id: win
    panelId: "poe2-craft"
    title: "Craft"
    tag: "PoE 2"
    width: 1120
    minWidth: 760
    maxWidth: 1400
    stretchy: true
    minGrow: -200
    maxGrow: 500
    pinnable: false

    property var store: null
    readonly property var item: store ? store.item : null
    readonly property var st: store ? store.st : null
    property string chip: ""
    property bool reachableOnly: true
    property string query: ""

    readonly property color red: Theme.red
    readonly property color redSoft: "#e88a84"

    function rarityColour(r) { return r === "Magic" ? "#8888ff" : r === "Rare" ? "#ffff77" : r === "Unique" ? "#af6025" : "#c8c8c8" }
    function shown(row) {
        if (win.reachableOnly && row.status === "out") return false
        if (win.chip && row.status !== "has" && !CK.chipHas(win.chip, row.tags)) return false
        if (win.query) {
            const q = win.query.toLowerCase()
            const text = (row.best.lines.join(" ") + " " + row.group + " " + (row.hasLines || []).join(" ")).toLowerCase()
            if (text.indexOf(q) < 0) return false
        }
        return true
    }
    function rowsOf(t) {
        if (!st) return []
        const out = []
        for (let i = 0; i < st.rows.length; i++) if (st.rows[i].t === t && shown(st.rows[i])) out.push(st.rows[i])
        // On the item first, then wanted, then the rest as the pool lists them.
        const rank = { has: 0, want: 1, open: 2, out: 3 }
        const keyed = out.map(function (r, i) { return { r: r, i: i } })
        keyed.sort(function (a, b) { return rank[a.r.status] - rank[b.r.status] || a.i - b.i })
        return keyed.map(function (k) { return k.r })
    }
    function joinLines(lines) { return (lines || []).join(", ").replace(/-/g, "–").replace(/–(?=\d+ to)/g, "-") }
    function amount(n) { return n === null ? "—" : n < 10 ? String(Math.round(n * 100) / 100) + " ex" : String(Math.round(n)) + " ex" }
    function slotText(t) {
        if (!st) return ""
        const tg = st.target[t]
        const free = st.free[t]
        return tg.done + " of " + tg.want + " · " + (st.max === 0 ? "no slots" : free > 0 ? free + (free === 1 ? " slot free" : " slots free") : "full")
    }

    Column {
        width: parent.width
        spacing: 0

        // The item and its slots.
        Item {
            width: parent.width
            height: 54
            visible: win.item !== null
            Column {
                anchors.left: parent.left
                anchors.right: slots.left
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: win.item ? win.item.base : ""
                    color: win.rarityColour(win.item ? win.item.rarity : "")
                    font.family: Theme.display
                    font.pixelSize: 20
                    font.weight: Font.Bold
                    style: Theme.textStyle(); styleColor: Theme.shadow
                }
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: {
                        if (!win.item || !win.store.pool) return ""
                        const p = win.store.pool
                        const parts = [win.item.rarity, p.cls + (p.sub ? " (" + p.sub + ")" : ""), "Item level " + win.item.ilvl]
                        if (win.item.rarity === "Rare" && win.item.name !== win.item.base) parts.splice(1, 0, win.item.name)
                        if (win.item.corrupted) parts.push("Corrupted")
                        return parts.join(" · ")
                    }
                    color: Theme.muted()
                    font.family: Theme.body
                    font.pixelSize: 12
                    style: Theme.textStyle(); styleColor: Theme.shadow
                }
            }
            Row {
                id: slots
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 18
                Repeater {
                    model: [["p", "PREFIXES"], ["s", "SUFFIXES"]]
                    delegate: Row {
                        id: slotRow
                        required property var modelData
                        spacing: 5
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: slotRow.modelData[1]
                            color: Theme.muted()
                            font.family: Theme.display
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.letterSpacing: 2
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                        Item { width: 3; height: 1 }
                        Repeater {
                            model: win.st ? win.st.max : 0
                            delegate: Rectangle {
                                required property int index
                                readonly property bool used: win.st && index < win.st.used[slotRow.modelData[0]]
                                readonly property bool needed: !used && win.st && win.st.target[slotRow.modelData[0]].want > win.st.target[slotRow.modelData[0]].done
                                anchors.verticalCenter: parent.verticalCenter
                                width: 11; height: 11
                                color: used ? Theme.textSoft() : needed ? Qt.rgba(224 / 255, 165 / 255, 38 / 255, 0.25) : "transparent"
                                border.color: used ? Theme.textSoft() : needed ? Theme.accent : Theme.muted()
                            }
                        }
                    }
                }
            }
        }

        Text {
            width: parent.width
            visible: text.length > 0
            topPadding: 4
            bottomPadding: 4
            wrapMode: Text.WordWrap
            text: win.store ? win.store.error : ""
            color: Theme.red
            font.family: Theme.body
            font.pixelSize: 12
            style: Theme.textStyle(); styleColor: Theme.shadow
        }
        Text {
            width: parent.width
            visible: !win.item
            topPadding: 6
            bottomPadding: 8
            wrapMode: Text.WordWrap
            text: {
                if (!win.store) return ""
                if (Poe2.watchError.length > 0) return "Copies can't be read: " + Poe2.watchError
                if (!win.store.on) return "Copies are read only while Path of Exile 2 runs and Game Companion sees it."
                return "Hover an item in Path of Exile 2 and press Ctrl+Alt+C (the advanced copy): its mod pool shows here. Nothing is sent to the game."
            }
            color: Poe2.watchError.length > 0 ? Theme.red : Theme.textSoft()
            font.family: Theme.body
            font.pixelSize: 12
            style: Theme.textStyle(); styleColor: Theme.shadow
        }

        Rectangle { width: parent.width; height: 1; color: Theme.divider; visible: win.item !== null }

        // Filters and search.
        Item {
            width: parent.width
            height: 40
            visible: win.item !== null
            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Chip { text: "All"; on: win.chip === ""; onClicked: win.chip = "" }
                Repeater {
                    model: CK.CHIPS
                    delegate: Chip {
                        required property var modelData
                        text: modelData.label
                        on: win.chip === modelData.key
                        onClicked: win.chip = win.chip === modelData.key ? "" : modelData.key
                    }
                }
                Chip {
                    text: "Item level " + (win.item ? win.item.ilvl : "")
                    on: win.reachableOnly
                    onClicked: win.reachableOnly = !win.reachableOnly
                }
            }
            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 200
                height: 26
                color: "transparent"
                border.color: search.activeFocus ? Theme.accent : "#3a3842"
                TextInput {
                    id: search
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 9
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text()
                    selectionColor: Theme.accent
                    selectedTextColor: "#0c0c0f"
                    font.family: Theme.body
                    font.pixelSize: 12
                    maximumLength: 60
                    clip: true
                    onTextChanged: win.query = text.trim()
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: search.text.length === 0
                        text: "Search mods…"
                        color: Theme.dim()
                        font: search.font
                    }
                    Accessible.name: "Search mods"
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.divider; visible: win.item !== null }

        // Prefixes · suffixes · target and steps.
        Row {
            width: parent.width
            visible: win.item !== null
            height: Math.max(220, 470 + win.grow)
            Repeater {
                model: [["p", "PREFIXES"], ["s", "SUFFIXES"]]
                delegate: Item {
                    id: column
                    required property var modelData
                    required property int index
                    readonly property string side: modelData[0]
                    readonly property var rows: win.rowsOf(side)
                    width: (parent.width - 290) / 2
                    height: parent.height
                    Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.divider }
                    Item {
                        id: head
                        x: column.index === 0 ? 0 : 12
                        width: parent.width - x - 12
                        height: 30
                        Text {
                            anchors.left: parent.left
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 6
                            text: column.modelData[1] + "   " + (win.st ? win.st.used[column.side] + " / " + win.st.max : "")
                            color: Theme.text()
                            font.family: Theme.display
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.letterSpacing: 2
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 6
                            text: win.st && win.st.max > 0 && win.st.free[column.side] === 0 ? "FULL" : "TIERS AT ILVL " + (win.item ? win.item.ilvl : "")
                            color: Theme.dim()
                            font.family: Theme.display
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 1.5
                            style: Theme.textStyle(); styleColor: Theme.shadow
                        }
                    }
                    WheelScroll { anchors.fill: list; flick: list; step: 80 }
                    Flickable {
                        id: list
                        anchors.top: head.bottom
                        anchors.bottom: parent.bottom
                        x: head.x
                        width: head.width
                        contentHeight: listColumn.implicitHeight + 8
                        clip: true
                        interactive: false
                        boundsBehavior: Flickable.StopAtBounds
                        Column {
                            id: listColumn
                            width: list.width
                            Repeater {
                                model: column.rows
                                delegate: CraftRow {
                                    width: listColumn.width
                                    row: modelData
                                    onToggled: win.store.toggle(modelData)
                                    onTierPicked: (tier) => win.store.setWant(modelData.key, tier)
                                }
                            }
                            Text {
                                visible: column.rows.length === 0
                                topPadding: 10
                                text: "No mods match."
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }

            // The target and the next step.
            Item {
                width: 290
                height: parent.height
                Flickable {
                    id: side
                    x: 12
                    width: parent.width - 12
                    height: parent.height
                    contentHeight: sideColumn.implicitHeight + 8
                    clip: true
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: sideColumn
                        width: side.width
                        spacing: 8
                        Text {
                            topPadding: 12
                            text: "TARGET"
                            color: Theme.text()
                            font.family: Theme.display
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.letterSpacing: 2
                        }
                        Rectangle {
                            width: parent.width
                            height: targetColumn.implicitHeight + 14
                            color: "transparent"
                            border.color: Theme.divider
                            Column {
                                id: targetColumn
                                x: 10; y: 7
                                width: parent.width - 20
                                spacing: 4
                                Repeater {
                                    model: [["Wanted prefixes", win.slotText("p")], ["Wanted suffixes", win.slotText("s")], ["Mods on item", win.item ? win.item.mods.length + " · locked" : ""]]
                                    delegate: Item {
                                        required property var modelData
                                        width: targetColumn.width
                                        height: 18
                                        Text { text: modelData[0]; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12 }
                                        Text { anchors.right: parent.right; text: modelData[1]; color: Theme.text(); font.family: Theme.body; font.pixelSize: 12; font.weight: Font.Medium }
                                    }
                                }
                                Text {
                                    width: parent.width
                                    visible: !!win.st && win.st.unknown.length > 0
                                    wrapMode: Text.WordWrap
                                    text: win.st ? "Not in the pool: " + win.st.unknown.map(function (m) { return m.lines.join(", ") }).join("; ") : ""
                                    color: Theme.dim()
                                    font.family: Theme.body
                                    font.pixelSize: 11
                                }
                                Text {
                                    visible: !!win.st && (win.st.target.p.want + win.st.target.s.want) > 0
                                    text: "Clear wanted mods"
                                    color: clearMouse.containsMouse ? Theme.accent : Theme.muted()
                                    font.family: Theme.body
                                    font.pixelSize: 11
                                    font.underline: clearMouse.containsMouse
                                    MouseArea { id: clearMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.store.clearWants() }
                                }
                            }
                        }
                        Item {
                            width: parent.width
                            height: 22
                            Text {
                                anchors.bottom: parent.bottom
                                text: "NEXT STEP"
                                color: Theme.text()
                                font.family: Theme.display
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                font.letterSpacing: 2
                            }
                            Text {
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                text: win.store && win.store.priced ? "POE.NINJA" : "NO PRICES"
                                color: Theme.dim()
                                font.family: Theme.display
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                font.letterSpacing: 1.5
                            }
                        }
                        Repeater {
                            model: win.store ? win.store.steps : []
                            delegate: Rectangle {
                                id: step
                                required property var modelData
                                width: sideColumn.width
                                height: stepColumn.implicitHeight + 14
                                color: modelData.best ? Qt.rgba(224 / 255, 165 / 255, 38 / 255, 0.07) : Qt.rgba(1, 1, 1, 0.025)
                                Rectangle { width: 2; height: parent.height; color: step.modelData.best ? Theme.accent : Qt.rgba(1, 1, 1, 0.15) }
                                Column {
                                    id: stepColumn
                                    x: 12; y: 7
                                    width: parent.width - 22
                                    spacing: 3
                                    Item {
                                        width: parent.width
                                        height: 18
                                        visible: step.modelData.name !== ""
                                        Text {
                                            anchors.left: parent.left
                                            anchors.right: price.left
                                            anchors.rightMargin: 8
                                            elide: Text.ElideRight
                                            text: step.modelData.name
                                            color: Theme.text()
                                            font.family: Theme.body
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                        }
                                        Text {
                                            id: price
                                            anchors.right: parent.right
                                            text: win.amount(step.modelData.price)
                                            color: Theme.textSoft()
                                            font.family: Theme.body
                                            font.pixelSize: 12
                                        }
                                    }
                                    Text {
                                        width: parent.width
                                        wrapMode: Text.WordWrap
                                        text: step.modelData.note
                                        color: step.modelData.name === "" ? (step.modelData.done ? Theme.accent : Theme.textSoft()) : Theme.muted()
                                        font.family: Theme.body
                                        font.pixelSize: 12
                                    }
                                    Item {
                                        width: parent.width
                                        height: 12
                                        visible: step.modelData.share !== null
                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.right: pct.left
                                            anchors.rightMargin: 8
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 4
                                            color: Qt.rgba(1, 1, 1, 0.1)
                                            Rectangle { height: 4; width: parent.width * Math.min(1, step.modelData.share || 0); color: Theme.accent }
                                        }
                                        Text {
                                            id: pct
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: CK.percent(step.modelData.share) + (step.modelData.annul ? " free" : " hit")
                                            color: Theme.muted()
                                            font.family: Theme.body
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: "Every mod tier that can roll counts the same: PoE 2's real roll weights are not public, so the shares are estimates. Mod data: Path of Building Community (MIT)."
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
