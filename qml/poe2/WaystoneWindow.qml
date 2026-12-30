import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme
import "waystonekit.js" as WK

// The PoE 2 waystone checker over the game (MN, 2026-12-20): every
// waystone mod, a click wants it (gold), a second avoids it (red), a third
// lets it be; mods that do not fit the build are marked with why. On the
// right the search text for the waystone stash with COPY, the values and
// tiers it asks for, and a waystone copied in the game checked against it.
// Takes clicks also while the overlay is locked; × closes it.
Panel {
    id: win
    closesLocked: true
    focus: true
    Keys.onEscapePressed: closeClicked()
    panelId: "poe2-waystones"
    title: "Waystones"
    tag: "PoE 2"
    width: 1180
    minWidth: 900
    maxWidth: 1400
    stretchy: true
    minGrow: -200
    maxGrow: 400
    pinnable: false

    property var store: null
    readonly property var data: store ? store.data : null
    readonly property var sel: store ? store.sel : ({})
    readonly property var advice: store ? store.advice : ({})
    property string query: ""
    /// "" all, "must", "should", "avoid", "search" (all in the search), "bad" (does not fit).
    property string show: ""
    property bool copied: false
    property string presetName: ""

    readonly property color redSoft: "#e88a84"

    function stateOf(id) { return WK.stateOf(sel, id) }
    function rowsOf(side) {
        if (!data) return []
        const out = []
        for (let i = 0; i < data.mods.length; i++) {
            const m = data.mods[i]
            if (m.side !== side) continue
            const st = stateOf(m.id)
            if ((win.show === "must" || win.show === "should") && st !== win.show) continue
            // Everything the search holds now (MN, 2026-12-21).
            if (win.show === "search" && !st) continue
            if (win.show === "avoid" && st !== "avoid") continue
            if (win.show === "bad" && !advice[m.id]) continue
            if (win.query && m.text.toLowerCase().indexOf(win.query.toLowerCase()) < 0) continue
            out.push(m)
        }
        return out
    }
    /// A mod's lines with its numbers from the lowest tier to the highest.
    function linesOf(m) {
        const num = /\(-?\d+--?\d+\)|-?\d+/g
        // "(5-9)" or "12": its low and high ends (look-behind is not in Qt 6.4's JavaScript).
        const ends = function (t) {
            const r = /^\((-?\d+)-(-?\d+)\)$/.exec(t || "")
            return r ? [r[1], r[2]] : [String(t || ""), String(t || "")]
        }
        const first = m.tiers[0].lines
        const last = m.tiers[m.tiers.length - 1].lines
        const out = []
        for (let l = 0; l < first.length; l++) {
            if (first[l] === last[l]) { out.push(first[l]); continue }
            const a = first[l].match(num) || []
            const b = (last[l] || "").match(num) || []
            let k = 0
            out.push(first[l].replace(num, function () {
                const lo = ends(a[k])[0]
                const hi = ends(b[k])[1]
                k++
                return lo === hi ? lo : "(" + lo + "–" + hi + ")"
            }))
        }
        return out.join("\n")
    }
    function bonusOf(m) {
        const b = []
        for (let i = 0; i < m.bonus.length; i++) b.push(m.bonus[i].replace(/^Monsters have /, "").replace(/ found in this Area| found in Area/, "").replace(/^Rare Monsters have /, "rares: "))
        return b.join(" · ")
    }
    readonly property var check: store ? store.checked : null
    /// How many mods the search holds now.
    readonly property int inSearch: {
        let n = 0
        const lists = [sel.must, sel.should, sel.avoid]
        for (let i = 0; i < lists.length; i++) for (const id in (lists[i] || {})) if (lists[i][id]) n++
        return n
    }
    function tintOf(state) { return state === "avoid" ? Theme.red : state === "should" ? win.shouldTint : Theme.accent() }
    readonly property color shouldTint: "#f2c46b"
    readonly property var traitNames: WK.TRAITS

    component Stepper: Row {
        id: stepper
        property real value: 0
        property real step: 10
        property real low: 0
        property real high: 990
        property string unit: "%"
        property string offText: "off"
        signal picked(real value)
        spacing: 4
        TextButton { text: "−"; pad: 8; height: 24; pixelSize: 12; onClicked: stepper.picked(Math.max(stepper.low, stepper.value - stepper.step)) }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: 50
            horizontalAlignment: Text.AlignHCenter
            text: stepper.value <= stepper.low && stepper.offText ? stepper.offText : stepper.value + stepper.unit
            color: stepper.value <= stepper.low && stepper.offText ? Theme.dim() : Theme.accent()
            font.family: Theme.body
            font.pixelSize: 12
        }
        TextButton { text: "+"; pad: 8; height: 24; pixelSize: 12; onClicked: stepper.picked(Math.min(stepper.high, stepper.value + stepper.step)) }
    }
    component Head: Text {
        color: Theme.text()
        font.family: Theme.display
        font.pixelSize: 11
        font.weight: Font.Bold
        font.letterSpacing: 2
        topPadding: 8
        style: Theme.textStyle(); styleColor: Theme.shadow
    }
    component Note: Text {
        color: Theme.textSoft()
        font.family: Theme.body
        font.pixelSize: 12
        wrapMode: Text.WordWrap
        style: Theme.textStyle(); styleColor: Theme.shadow
    }

    Column {
        width: parent.width
        spacing: 0

        // The build the marks are for, and the starts.
        Item {
            width: parent.width
            height: 34
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "BUILD"
                    color: Theme.muted()
                    font.family: Theme.display
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.letterSpacing: 2
                }
                Chip {
                    visible: !!(win.store && win.store.brief)
                    text: win.store && win.store.brief ? "Planner: " + (win.store.brief.ascendancy || win.store.brief.cls || "build") : ""
                    on: !!(win.store && win.store.fromBuild)
                    onClicked: win.store.setFromBuild(!win.store.fromBuild)
                }
                Repeater {
                    model: win.store && !win.store.fromBuild ? win.traitNames : []
                    delegate: Chip {
                        required property var modelData
                        text: modelData[1]
                        on: !!win.store.traits[modelData[0]]
                        onClicked: win.store.setTrait(modelData[0], !win.store.traits[modelData[0]])
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !!(win.store && win.store.fromBuild)
                    text: {
                        if (!win.store || !win.store.fromBuild) return ""
                        const t = win.store.traits
                        const s = win.store.brief.stats || {}
                        const parts = []
                        if (s.EnergyShield) parts.push("ES " + Math.round(s.EnergyShield))
                        if (s.Life) parts.push("life " + Math.round(s.Life))
                        for (let i = 0; i < win.traitNames.length; i++) if (t[win.traitNames[i][0]] && win.traitNames[i][0] !== "es") parts.push(win.traitNames[i][1].toLowerCase())
                        return parts.join(" · ")
                    }
                    color: Theme.textSoft()
                    font.family: Theme.body
                    font.pixelSize: 12
                }
            }
        }
        Item {
            width: parent.width
            height: 32
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "START"
                    color: Theme.muted()
                    font.family: Theme.display
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.letterSpacing: 2
                }
                Repeater {
                    model: win.store ? win.store.starters.concat(win.store.presets) : []
                    delegate: Chip {
                        required property var modelData
                        required property int index
                        text: modelData.name + (index >= win.store.starters.length ? "  ×" : "")
                        onClicked: win.store.usePreset(modelData)
                        PressArea {
                            target: null
                            visible: index >= win.store.starters.length
                            anchors.right: parent.right
                            width: 18
                            height: parent.height
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.store.dropPreset(modelData.name)
                        }
                    }
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 150
                    height: 24
                    color: "transparent"
                    border.color: nameInput.activeFocus ? Theme.accent() : Theme.edge
                    TextInput {
                        id: nameInput
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text()
                        selectionColor: Theme.accent()
                        font.family: Theme.body
                        font.pixelSize: 12
                        maximumLength: 40
                        clip: true
                        onAccepted: { win.store.savePreset(text); text = "" }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: nameInput.text.length === 0
                            text: "Name for this choice…"
                            color: Theme.dim()
                            font: nameInput.font
                        }
                    }
                }
                TextButton { text: "Save"; height: 24; pad: 9; pixelSize: 11; onClicked: { win.store.savePreset(nameInput.text); nameInput.text = "" } }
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
        }

        Rectangle { width: parent.width; height: 1; color: Theme.divider }

        Row {
            width: parent.width
            height: Math.max(260, 580 + win.grow)

            // The mods.
            Item {
                id: mods
                width: parent.width - 390
                height: parent.height
                Item {
                    id: filters
                    width: parent.width - 12
                    height: 40
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Chip { text: "All"; on: win.show === ""; onClicked: win.show = "" }
                        Chip { text: "Must"; on: win.show === "must"; onClicked: win.show = win.show === "must" ? "" : "must" }
                        Chip { text: "Should"; on: win.show === "should"; onClicked: win.show = win.show === "should" ? "" : "should" }
                        Chip { text: "Avoided"; on: win.show === "avoid"; onClicked: win.show = win.show === "avoid" ? "" : "avoid" }
                        Chip { text: "In search " + win.inSearch; on: win.show === "search"; onClicked: win.show = win.show === "search" ? "" : "search" }
                        Chip { text: "Doesn't fit"; dot: Theme.red; on: win.show === "bad"; onClicked: win.show = win.show === "bad" ? "" : "bad" }
                    }
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 190
                        height: 26
                        color: "transparent"
                        border.color: search.activeFocus ? Theme.accent() : Theme.edge
                        TextInput {
                            id: search
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 9
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.text()
                            selectionColor: Theme.accent()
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
                Row {
                    anchors.top: filters.bottom
                    anchors.bottom: parent.bottom
                    width: parent.width
                    Repeater {
                        model: [["prefix", "PREFIXES"], ["suffix", "SUFFIXES"]]
                        delegate: Item {
                            id: column
                            required property var modelData
                            required property int index
                            readonly property var rows: win.rowsOf(modelData[0])
                            width: parent.width / 2
                            height: parent.height
                            Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.divider }
                            Text {
                                id: head
                                x: column.index === 0 ? 0 : 12
                                height: 24
                                verticalAlignment: Text.AlignVCenter
                                text: column.modelData[1] + "   " + column.rows.length
                                color: Theme.text()
                                font.family: Theme.display
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                font.letterSpacing: 2
                            }
                            WheelScroll { anchors.fill: list; flick: list; step: 80 }
                            Flickable {
                                id: list
                                anchors.top: head.bottom
                                anchors.bottom: parent.bottom
                                x: head.x
                                width: parent.width - x - 12
                                contentHeight: listColumn.implicitHeight + 8
                                clip: true
                                interactive: false
                                boundsBehavior: Flickable.StopAtBounds
                                Column {
                                    id: listColumn
                                    width: list.width
                                    Repeater {
                                        model: column.rows
                                        delegate: Item {
                                            id: row
                                            required property var modelData
                                            readonly property string state: win.stateOf(modelData.id)
                                            readonly property var adv: win.advice[modelData.id] || null
                                            width: listColumn.width
                                            height: texts.implicitHeight + 10
                                            Rectangle {
                                                anchors.fill: parent
                                                color: row.state === "must" ? Theme.tint(0.12) : row.state === "should" ? Theme.tint(0.06) : row.state === "avoid" ? Qt.rgba(0.85, 0.3, 0.27, 0.10) : "transparent"
                                            }
                                            Rectangle {
                                                id: box
                                                x: 4
                                                y: 7
                                                width: 14
                                                height: 14
                                                color: row.state ? win.tintOf(row.state) : "transparent"
                                                border.color: row.state ? win.tintOf(row.state) : Theme.muted()
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: row.state === "must" ? "!" : row.state === "should" ? "?" : row.state === "avoid" ? "✕" : ""
                                                    color: "#0c0c0f"
                                                    font.pixelSize: 11
                                                    font.bold: true
                                                }
                                            }
                                            Column {
                                                id: texts
                                                x: 26
                                                y: 5
                                                width: parent.width - x - 128
                                                spacing: 2
                                                Text {
                                                    width: parent.width
                                                    wrapMode: Text.WordWrap
                                                    text: win.linesOf(row.modelData)
                                                    color: row.state === "avoid" ? win.redSoft : Theme.text()
                                                    font.family: Theme.body
                                                    font.pixelSize: 12
                                                }
                                                Text {
                                                    width: parent.width
                                                    visible: text.length > 0
                                                    wrapMode: Text.WordWrap
                                                    text: (row.modelData.kind === "abyss" ? "Abyss · " : "") + win.bonusOf(row.modelData) + "   \"" + row.modelData.piece + "\""
                                                    color: Theme.dim()
                                                    font.family: Theme.body
                                                    font.pixelSize: 11
                                                }
                                                Text {
                                                    width: parent.width
                                                    visible: row.adv !== null
                                                    wrapMode: Text.WordWrap
                                                    text: row.adv ? (row.adv.level === "bad" ? "✕ Doesn't fit: " : "! Careful: ") + row.adv.why : ""
                                                    color: row.adv && row.adv.level === "bad" ? Theme.red : win.redSoft
                                                    font.family: Theme.body
                                                    font.pixelSize: 11
                                                }
                                            }
                                            // Only the buttons change a mod: a click on the row
                                            // made mods wanted by mistake (MN, 2026-12-21).
                                            Row {
                                                anchors.right: parent.right
                                                anchors.rightMargin: 4
                                                y: 4
                                                spacing: 4
                                                Repeater {
                                                    model: [["must", "MUST", "Must have it"], ["should", "SHOULD", "One of the should mods"], ["avoid", "✕", "Keep it out"]]
                                                    delegate: Rectangle {
                                                        id: pick
                                                        required property var modelData
                                                        readonly property bool on: row.state === modelData[0]
                                                        readonly property color tint: win.tintOf(modelData[0])
                                                        width: modelData[0] === "avoid" ? 20 : pickText.implicitWidth + 10
                                                        height: 20
                                                        color: on ? tint : pickMouse.containsMouse ? Qt.rgba(tint.r, tint.g, tint.b, 0.2) : "transparent"
                                                        border.color: on || pickMouse.containsMouse ? tint : Theme.edge
                                                        Text {
                                                            id: pickText
                                                            anchors.centerIn: parent
                                                            text: pick.modelData[1]
                                                            color: pick.on ? "#0c0c0f" : pick.tint
                                                            font.family: Theme.display
                                                            font.pixelSize: pick.modelData[0] === "avoid" ? 12 : 10
                                                            font.weight: Font.Bold
                                                            font.letterSpacing: 1
                                                        }
                                                        PressArea {
                                                            id: pickMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: win.store.setState(row.modelData.id, pick.modelData[0])
                                                        }
                                                        Accessible.role: Accessible.Button
                                                        Accessible.name: pick.modelData[2] + ": " + row.modelData.text
                                                    }
                                                }
                                            }
                                            Accessible.role: Accessible.CheckBox
                                            Accessible.name: row.modelData.text + (row.state ? ", " + row.state : "")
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
                }
            }

            // The search text, what it asks for, and the copied waystone.
            Item {
                width: 390
                height: parent.height
                WheelScroll { anchors.fill: side; flick: side; step: 80 }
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
                        spacing: 6
                        Item {
                            width: parent.width
                            height: 30
                            Head { anchors.bottom: parent.bottom; anchors.bottomMargin: 2; text: "STASH SEARCH" }
                            Text {
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 4
                                text: win.store && win.store.search ? win.store.search.length + " / " + win.store.limit : ""
                                color: win.store && win.store.search && win.store.search.over ? Theme.red : Theme.muted()
                                font.family: Theme.body
                                font.pixelSize: 12
                            }
                        }
                        Rectangle {
                            width: parent.width
                            height: Math.max(54, regexText.implicitHeight + 14)
                            color: Qt.rgba(1, 1, 1, 0.04)
                            border.color: Theme.edge
                            TextEdit {
                                id: regexText
                                x: 8
                                y: 7
                                width: parent.width - 16
                                readOnly: true
                                selectByMouse: true
                                wrapMode: TextEdit.WrapAnywhere
                                text: win.store && win.store.search && win.store.search.text ? win.store.search.text : ""
                                color: Theme.text()
                                selectionColor: Theme.accent()
                                font.family: "monospace"
                                font.pixelSize: 12
                            }
                            Text {
                                x: 8
                                y: 7
                                visible: regexText.text.length === 0
                                width: parent.width - 16
                                wrapMode: Text.WordWrap
                                text: "On each mod: MUST (it has to be there), SHOULD (one of the SHOULD mods is enough) or ✕ (keep it out)."
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 12
                            }
                        }
                        Row {
                            spacing: 8
                            TextButton {
                                text: win.copied ? "Copied ✓" : "Copy"
                                height: 28
                                onClicked: {
                                    if (!regexText.text) return
                                    nativeWindow.copyText(regexText.text)
                                    win.copied = true
                                    copiedTimer.restart()
                                }
                            }
                            TextButton { text: "Avoid what doesn't fit"; height: 28; pad: 10; pixelSize: 11; onClicked: win.store.avoidBad() }
                            TextButton { text: "Clear"; height: 28; pad: 10; pixelSize: 11; danger: true; onClicked: win.store.clear() }
                        }
                        Timer { id: copiedTimer; interval: 2000; onTriggered: win.copied = false }
                        Repeater {
                            model: win.store ? win.store.said : []
                            delegate: Note {
                                required property var modelData
                                width: sideColumn.width
                                text: (modelData.kind === "avoid" ? "✕ " : modelData.kind === "other" ? "· " : "✓ ") + modelData.text
                                color: modelData.kind === "avoid" ? win.redSoft : modelData.kind === "other" ? Theme.textSoft() : win.tintOf(modelData.kind)
                            }
                        }
                        Note {
                            width: parent.width
                            text: win.store && win.store.search && win.store.search.over
                                ? "Longer than the search box takes (" + win.store.limit + "): leave some mods out, or raise the limit below if your game takes more."
                                : "Paste it into your waystone stash's search with Ctrl+V. Waystones that fit light up."
                            color: win.store && win.store.search && win.store.search.over ? Theme.red : Theme.dim()
                            font.pixelSize: 11
                        }

                        Rectangle { width: parent.width; height: 1; color: Theme.divider }
                        Head { text: "CHECK A WAYSTONE" }
                        Note {
                            width: parent.width
                            visible: !win.check
                            text: {
                                if (!win.store) return ""
                                if (Poe2.watchError.length > 0) return "Copies can't be read: " + Poe2.watchError
                                if (!win.store.on) return "Copies are read only while Path of Exile 2 runs."
                                return "Hover a waystone in the game and press Ctrl+C while this window is open: it is checked here. Nothing is sent to the game."
                            }
                            color: Poe2.watchError.length > 0 ? Theme.red : Theme.dim()
                        }
                        Column {
                            width: parent.width
                            visible: !!win.check
                            spacing: 4
                            Item {
                                width: parent.width
                                height: 26
                                Text {
                                    anchors.left: parent.left
                                    anchors.right: verdict.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    text: win.store && win.store.item ? (win.store.item.name || "Waystone") + " · Tier " + win.store.item.tier + (win.store.item.corrupted ? " · Corrupted" : "") : ""
                                    color: win.store && win.store.item && win.store.item.rarity === "Rare" ? "#ffff77" : win.store && win.store.item && win.store.item.rarity === "Magic" ? "#8888ff" : Theme.text()
                                    font.family: Theme.display
                                    font.pixelSize: 15
                                    font.weight: Font.Bold
                                }
                                Text {
                                    id: verdict
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: win.check ? (win.check.fits ? "FITS ✓" : "DOESN'T FIT") : ""
                                    color: win.check && win.check.fits ? Theme.accent() : Theme.red
                                    font.family: Theme.display
                                    font.pixelSize: 14
                                    font.weight: Font.Bold
                                    font.letterSpacing: 1.5
                                }
                            }
                            Repeater {
                                model: win.check ? win.check.rows : []
                                delegate: Text {
                                    required property var modelData
                                    width: parent.width
                                    wrapMode: Text.WordWrap
                                    text: (modelData.state === "must" ? "MUST ✓ " : modelData.state === "should" ? "SHOULD ✓ " : modelData.state === "avoid" ? "✕ " : "· ") + modelData.line
                                          + (modelData.bad ? "  — " + modelData.bad.why : "")
                                    color: modelData.state === "must" || modelData.state === "should" ? win.tintOf(modelData.state) : modelData.state === "avoid" || (modelData.bad && modelData.bad.level === "bad") ? Theme.red : modelData.bad ? win.redSoft : Theme.textSoft()
                                    font.family: Theme.body
                                    font.pixelSize: 12
                                }
                            }
                            Note {
                                width: parent.width
                                visible: text.length > 0
                                text: {
                                    if (!win.check || !win.data) return ""
                                    const out = []
                                    for (let i = 0; i < win.check.missing.length; i++) {
                                        const m = win.data.byId[win.check.missing[i]]
                                        if (m) out.push("Missing: " + m.lines[0].replace(/#/g, "x"))
                                    }
                                    for (let i = 0; i < win.check.failed.length; i++) {
                                        const f = win.check.failed[i]
                                        if (/^has/.test(f.why)) continue
                                        if (/^one of/.test(f.why)) { out.push("None of the SHOULD mods"); continue }
                                        out.push(/^none of/.test(f.why) ? "Has a mod you avoid" : "Not met: " + f.why)
                                    }
                                    return out.join("\n")
                                }
                                color: win.redSoft
                            }
                        }
                        Rectangle { width: parent.width; height: 1; color: Theme.divider }
                        Head { text: "TIER" }
                        Row {
                            spacing: 8
                            Note { anchors.verticalCenter: parent.verticalCenter; text: "from"; width: 34 }
                            Stepper { value: win.sel.tierMin || 1; low: 1; high: 16; step: 1; unit: ""; offText: ""; onPicked: (v) => win.store.setSel("tierMin", Math.min(v, win.sel.tierMax || 16)) }
                            Note { anchors.verticalCenter: parent.verticalCenter; text: "to"; width: 20 }
                            Stepper { value: win.sel.tierMax || 16; low: 1; high: 16; step: 1; unit: ""; offText: ""; onPicked: (v) => win.store.setSel("tierMax", Math.max(v, win.sel.tierMin || 1)) }
                        }
                        Head { text: "AT LEAST" }
                        Repeater {
                            model: WK.VALUES
                            delegate: Row {
                                required property var modelData
                                spacing: 8
                                Note { anchors.verticalCenter: parent.verticalCenter; text: modelData[2]; width: 130 }
                                Stepper {
                                    value: win.sel.min && win.sel.min[modelData[0]] ? win.sel.min[modelData[0]] : 0
                                    onPicked: (v) => win.store.setMin(modelData[0], v)
                                }
                            }
                        }
                        Head { text: "CORRUPTED" }
                        Row {
                            spacing: 6
                            Chip { text: "Any"; on: (win.sel.corrupted || "any") === "any"; onClicked: win.store.setSel("corrupted", "any") }
                            Chip { text: "Only corrupted"; on: win.sel.corrupted === "yes"; onClicked: win.store.setSel("corrupted", "yes") }
                            Chip { text: "Not corrupted"; on: win.sel.corrupted === "no"; onClicked: win.store.setSel("corrupted", "no") }
                        }
                        Row {
                            spacing: 8
                            Note { anchors.verticalCenter: parent.verticalCenter; text: "Search box limit"; width: 130; color: Theme.dim() }
                            Stepper { value: win.store ? win.store.limit : 250; low: 20; high: 1000; step: 10; unit: ""; offText: ""; onPicked: (v) => win.store.setLimit(v) }
                        }

                        Note {
                            width: parent.width
                            topPadding: 10
                            text: "Waystone mods from poe2db.tw · game data © Grinding Gear Games"
                            color: Theme.dim()
                            font.pixelSize: 10
                        }
                    }
                }
            }
        }
    }
}
