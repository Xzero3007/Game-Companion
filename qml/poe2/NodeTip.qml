import QtQuick
import ".."
import "../theme.js" as Theme

// What a point of the passive tree does, beside it as in the game (MN,
// 2026-12-25, with pictures of the game's own): while the pointer is on the
// point only its name and lines. With Alt the rest: the liquid emotions that
// anoint it, whether it works for this build, and beside it the numbers it
// moves; then the sign at the top right pins the window, and an X there
// closes a pinned one. It stays inside its parent.
Item {
    id: tip
    property string name: ""
    property string kind: ""
    property var lines: []
    /// The emotions' names ("Envy") and their pictures ([{ url }]).
    property var recipe: []
    property var pictures: null
    /// Emotion -> the game's picture address.
    property var icons: ({})
    property bool taken: false
    property string takenText: taken ? "Allocated" : "Unallocated"
    property color takenTint: "#9a9aa0"
    /// The builds laid over the tree that have it too: [{ name, tint }].
    property var others: []
    property bool compared: false
    /// What a click does.
    property string click: ""
    /// The numbers it moves: [{ label, now, then, up }].
    property var numbers: []
    /// What it does for this build (src/pob_judge.lua): { says: "yes", "no",
    /// "part" or "unsure", why, lines: [{ ok, why }] }, or null.
    property var judged: null
    readonly property var verdict: !judged ? null : ({ yes: ["WORKS IN YOUR BUILD", "#7fdc9a"], part: ["THE REST WORKS IN YOUR BUILD", "#7fdc9a"], no: ["DOES NOT WORK IN YOUR BUILD, BECAUSE", "#ff6b5e"], unsure: ["NOT SURE", "#e0a526"] })[judged.says] || null
    /// What the point by itself is worth to this build: [{ text, up }].
    property var own: []
    /// What it does for the build's other skills and freezing: [{ name, pct }].
    property var beside: []
    /// A line of the point that does nothing: on red, with the reason.
    function dead(i) { const l = judged && judged.lines ? judged.lines[i] : null; return !!l && l.ok === false }
    /// The reason under a dead line, once for lines that share it.
    function reason(i) { return dead(i) && !(dead(i + 1) && judged.lines[i + 1].why === judged.lines[i].why) ? judged.lines[i].why || "" : "" }
    /// The point's middle and how far the tip keeps from it.
    property real atX: 0
    property real atY: 0
    property real gap: 30
    /// Pinned: it stays until let go.
    property bool held: false
    /// Alt is down: the whole window, not only the name and the lines.
    property bool inspect: false
    readonly property bool full: held || inspect
    /// What pins the window with the mouse alone (said below the short one).
    property string holdKey: "CLICK"
    /// Over the numbers: "IF YOU TAKE IT", and each skill's damage a second:
    /// [{ name, icon, now, then, up }].
    property string numbersTitle: ""
    property var skills: []
    signal pin
    signal letGo

    // A number before and after.
    component Move: Item {
        id: move
        property string label: ""
        property string now: ""
        property string then: ""
        property bool up: true
        width: parent ? parent.width : 0
        height: 20
        Text { width: parent.width - figures.width - 8; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: move.label; color: "#c9bf9f"; font.family: Theme.body; font.pixelSize: 13 }
        Row {
            id: figures
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 5
            Text { text: move.now; color: "#c9bf9f"; font.family: Theme.body; font.pixelSize: 13 }
            Text { text: "›"; color: "#8b8468"; font.family: Theme.body; font.pixelSize: 13 }
            Text { text: move.then; color: move.up ? "#9a9aff" : "#ff6b5e"; font.family: Theme.body; font.pixelSize: 13; font.weight: Font.DemiBold }
        }
    }
    // A key and what it does.
    component Way: Row {
        property string key: ""
        property string does: ""
        spacing: 6
        Rectangle {
            width: cap.implicitWidth + 12
            height: 20
            color: "#c9bf9f"
            border.width: 1
            border.color: "#6d6448"
            Text { id: cap; anchors.centerIn: parent; text: parent.parent.key; color: "#1b1811"; font.family: Theme.display; font.pixelSize: 12; font.weight: Font.Bold; font.letterSpacing: 0.8 }
        }
        Rectangle {
            width: what.implicitWidth + 10
            height: 20
            color: Qt.rgba(0, 0, 0, 0.8)
            Text { id: what; anchors.centerIn: parent; text: parent.parent.does; color: "#c9bf9f"; font.family: Theme.body; font.pixelSize: 12 }
        }
    }

    readonly property bool grand: kind === "Keystone" || kind === "Notable"
    readonly property real mainWidth: Math.min(parent ? parent.width - 16 : 420, Math.max(full ? 300 : 220, Math.min(460, Math.max(head.implicitWidth + 76, longest.width + 34))))
    /// The numbers stand beside, as in the game; below where the window
    /// would lie over its own point and there is height for it.
    readonly property bool wide: {
        if (!parent) return true
        function beside(w) { return atX + gap + w <= parent.width - 8 || atX - gap - w >= 8 }
        if (beside(mainWidth + 306)) return true
        const tall = frame.height + 6 + moves.implicitHeight + 20 <= parent.height - 16
        return parent.width >= mainWidth + 324 && !(beside(mainWidth) && tall)
    }
    width: mainWidth + (side.visible && wide ? 306 : 0)
    height: Math.max(frame.height + (hint.visible ? hint.height + 6 : 0), side.visible ? side.y + side.height : 0)
    x: {
        const room = parent ? parent.width : 0
        const right = atX + gap
        if (right + width <= room - 8) return right
        const left = atX - gap - width
        // No room on either side: as far right as it goes, below the point.
        return left >= 8 ? left : Math.max(8, room - 8 - width)
    }
    readonly property bool over: x < atX + gap && x + width > atX - gap
    y: {
        const room = parent ? parent.height : 0
        if (over) return atY + gap + height <= room - 8 ? atY + gap : Math.max(8, Math.min(room - height - 8, atY - gap - height))
        return Math.max(8, Math.min(room - height - 8, atY - 40))
    }

    // The widest line sets the width (up to 460, then lines wrap).
    TextMetrics {
        id: longest
        font.family: Theme.body
        font.pixelSize: 14
        text: {
            let most = ""
            for (let i = 0; i < tip.lines.length; i++) {
                const parts = String(tip.lines[i]).split("\n")
                for (let k = 0; k < parts.length; k++) if (parts[k].length > most.length) most = parts[k]
            }
            return most
        }
    }

    Rectangle { id: frame; width: tip.mainWidth; height: body.y + body.implicitHeight + 14; color: Qt.rgba(0, 0, 0, 0.92); border.width: tip.full ? 1 : 0; border.color: "#8a7a55" }
    // The whole window keeps the pointer from the points under it.
    MouseArea {
        width: tip.width
        height: tip.height
        enabled: tip.full
        visible: tip.full
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: (m) => { if (m.button === Qt.MiddleButton) { if (tip.held) tip.letGo(); else tip.pin() } }
        onWheel: (w) => { w.accepted = true }
    }
    // The name's plate: the game's double frame.
    Rectangle {
        id: plate
        width: tip.mainWidth
        height: Math.max(42, head.implicitHeight + 16)
        color: "#15130f"
        border.width: 1
        border.color: "#8a7a55"
        Rectangle {
            anchors.fill: parent
            anchors.margins: 4
            color: "transparent"
            border.width: 1
            border.color: "#4d4430"
        }
        // Where the game has its X: the sign that pins, then the X.
        Rectangle {
            visible: tip.full
            anchors.right: parent.right
            anchors.top: parent.top
            width: 30
            height: 30
            color: sign.containsMouse ? "#4d4430" : "#26221a"
            border.width: 1
            border.color: tip.held ? "#8a7a55" : Theme.accent()
            HudIcon { anchors.centerIn: parent; name: tip.held ? "close" : "pin"; size: 17; color: tip.held ? "#ffffff" : Theme.accent() }
            MouseArea { id: sign; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (tip.held) tip.letGo(); else tip.pin() } }
            Accessible.role: Accessible.Button
            Accessible.name: tip.held ? "Close this window" : "Pin this window"
        }
        Row {
            id: head
            anchors.centerIn: parent
            spacing: 6
            Text {
                width: Math.min(implicitWidth, 384 - (tip.full && tip.recipe.length > 0 ? 120 : 0))
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                anchors.verticalCenter: parent.verticalCenter
                text: tip.name
                color: tip.grand ? "#ffffff" : "#e6e2d6"
                font.family: Theme.body
                font.pixelSize: 18
                font.weight: Font.Medium
            }
            Repeater {
                model: tip.full ? tip.recipe : []
                delegate: ItemPicture {
                    required property string modelData
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    store: tip.pictures
                    url: tip.icons[modelData] || ""
                    box: 34
                }
            }
        }
    }
    Column {
        id: body
        x: 14
        y: plate.height + 12
        width: tip.mainWidth - 28
        spacing: 4
        Repeater {
            model: tip.lines
            // A line that does nothing for this build stands on red, never
            // struck through: it has to stay readable (MN, 2026-12-23).
            delegate: Rectangle {
                id: line
                required property string modelData
                required property int index
                readonly property bool dead: tip.dead(index)
                width: body.width
                readonly property string why: tip.full ? tip.reason(index) : ""
                height: lineText.implicitHeight + (dead ? 8 : 0) + (why ? because.implicitHeight + 4 : 0)
                color: dead ? "#4d1a1a" : "transparent"
                Rectangle { visible: line.dead; width: 3; height: parent.height; color: "#ff4b3e" }
                Text {
                    id: lineText
                    x: line.dead ? 12 : 0
                    y: line.dead ? 4 : 0
                    width: parent.width - 2 * x
                    wrapMode: Text.WordWrap
                    text: line.modelData
                    color: line.dead ? "#f4dedb" : "#9a9aff"
                    font.family: Theme.body
                    font.pixelSize: 14
                }
                Column {
                    id: because
                    visible: line.why.length > 0
                    x: 12
                    y: lineText.y + lineText.implicitHeight + 4
                    width: parent.width - 24
                    Text { text: "DOES NOT WORK IN YOUR BUILD, BECAUSE"; color: "#ff8a7d"; font.family: Theme.display; font.pixelSize: 12; font.weight: Font.Bold; font.letterSpacing: 1.1 }
                    Text { width: parent.width; wrapMode: Text.WordWrap; text: line.why; color: "#ffffff"; font.family: Theme.body; font.pixelSize: 13 }
                }
            }
        }
        // Whether it does something for this build, and why (MN, 2026-12-23:
        // mana flask points beside Lavianga's Spirits).
        Rectangle {
            // All dead: the red lines above have said it; "the rest works"
            // only where something shows that it does.
            visible: tip.full && !!tip.verdict && (tip.judged.says === "yes" || tip.judged.says === "unsure" || (tip.judged.says === "part" && (tip.own.length > 0 || tip.beside.length > 0 || tip.judged.lines.some(function (l) { return l.ok === true }))))
            width: parent.width
            height: said.implicitHeight + 14
            color: tip.verdict ? Qt.rgba(tint.r, tint.g, tint.b, 0.13) : "transparent"
            property color tint: tip.verdict ? tip.verdict[1] : "#000000"
            Rectangle { width: 3; height: parent.height; color: parent.tint }
            Column {
                id: said
                x: 12; y: 7
                width: parent.width - 20
                spacing: 2
                Text { text: tip.verdict ? tip.verdict[0] : ""; color: tip.verdict ? tip.verdict[1] : "#ffffff"; font.family: Theme.display; font.pixelSize: 13; font.weight: Font.Bold; font.letterSpacing: 1.2 }
                Text { width: parent.width; wrapMode: Text.WordWrap; visible: text.length > 0; text: tip.judged && (tip.judged.says === "yes" || tip.judged.says === "unsure") ? tip.judged.why || "" : ""; color: "#dcdce0"; font.family: Theme.body; font.pixelSize: 13 }
                Flow {
                    width: parent.width
                    spacing: 10
                    visible: tip.own.length > 0
                    Text { text: tip.taken ? "It gives you:" : "It would give you:"; color: "#dcdce0"; font.family: Theme.body; font.pixelSize: 13 }
                    Repeater {
                        model: tip.own
                        delegate: Text { required property var modelData; text: modelData.text; color: modelData.up ? "#7fdc9a" : "#ff8a7d"; font.family: Theme.body; font.pixelSize: 14; font.weight: Font.DemiBold }
                    }
                }
                Repeater {
                    model: tip.beside
                    delegate: Text {
                        required property var modelData
                        width: said.width
                        wrapMode: Text.WordWrap
                        text: (modelData.pct > 0 ? "+" : "−") + Math.abs(modelData.pct).toFixed(1) + "% " + (modelData.name.indexOf("freezing") === 0 ? modelData.name : "damage with " + modelData.name)
                        color: modelData.pct > 0 ? "#7fdc9a" : "#ff8a7d"
                        font.family: Theme.body
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                }
            }
        }
        Text {
            visible: tip.full
            topPadding: 8
            width: parent.width
            wrapMode: Text.WordWrap
            text: tip.takenText
            color: tip.takenTint
            font.family: Theme.body
            font.pixelSize: 13
        }
        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            visible: tip.full && tip.recipe.length > 0
            text: "Liquid Emotions: " + tip.recipe.join(", ")
            color: "#dcdce0"
            font.family: Theme.body
            font.pixelSize: 13
        }
        Repeater {
            model: tip.full ? tip.others : []
            delegate: Text {
                required property var modelData
                width: body.width
                elide: Text.ElideRight
                text: (tip.taken ? "Also in " : "In ") + modelData.name
                color: modelData.tint
                font.family: Theme.body
                font.pixelSize: 13
                font.weight: Font.Medium
            }
        }
        Text { visible: tip.full && tip.compared && tip.taken && tip.others.length === 0; text: "Only in the open build"; color: "#fbe9a9"; font.family: Theme.body; font.pixelSize: 13 }
        Rectangle { visible: tip.full && tip.click.length > 0; width: parent.width; height: 1; color: "#3a352a" }
        Text {
            width: parent.width
            visible: tip.full && tip.click.length > 0
            wrapMode: Text.WordWrap
            text: tip.click
            color: Theme.muted()
            font.family: Theme.body
            font.pixelSize: 12
        }
    }

    // The numbers, as in the game: before > after, blue up, red down.
    Rectangle {
        id: side
        visible: tip.full && (tip.numbers.length > 0 || tip.skills.length > 0)
        x: tip.wide ? tip.mainWidth + 6 : 0
        y: tip.wide ? 0 : frame.height + 6
        width: tip.wide ? 300 : tip.mainWidth
        height: moves.implicitHeight + 20
        color: Qt.rgba(0, 0, 0, 0.92)
        border.width: 1
        border.color: "#3a352a"
        Column {
            id: moves
            x: 12; y: 10
            width: parent.width - 24
            spacing: 1
            Text { width: parent.width; wrapMode: Text.WordWrap; visible: text.length > 0; text: tip.numbersTitle; color: Theme.muted(); font.family: Theme.display; font.pixelSize: 12; font.weight: Font.Bold; font.letterSpacing: 1.1; bottomPadding: 4 }
            Repeater {
                model: tip.numbers
                delegate: Move { required property var modelData; label: modelData.label; now: modelData.now; then: modelData.then; up: modelData.up }
            }
            Repeater {
                model: tip.skills
                delegate: Column {
                    id: skill
                    required property var modelData
                    width: moves.width
                    topPadding: 5
                    Rectangle { width: parent.width; height: 1; color: "#4d4430" }
                    Row {
                        height: 30
                        spacing: 8
                        ItemPicture { anchors.verticalCenter: parent.verticalCenter; store: tip.pictures; url: skill.modelData.icon; box: 24 }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: skill.modelData.name; color: "#fbe9a9"; font.family: Theme.body; font.pixelSize: 14; font.weight: Font.Medium }
                    }
                    Move { label: skill.modelData.label; now: skill.modelData.now; then: skill.modelData.then; up: skill.modelData.up }
                }
            }
        }
    }

    // How to see the rest and to keep it, as the game says it. Alt only
    // where it reaches this window (after a click into it).
    Row {
        id: hint
        visible: !tip.full
        y: frame.height + 6
        spacing: 12
        Way { visible: tip.Window.active; key: "ALT"; does: "Inspect" }
        Way { key: tip.holdKey; does: "Pin this window" }
    }
}
