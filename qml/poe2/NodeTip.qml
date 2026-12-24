import QtQuick
import ".."
import "../theme.js" as Theme

// What a point of the passive tree does, beside it as in the game (MN,
// 2026-12-23): its name with the liquid emotions that anoint it, its lines,
// whether it is taken, and below what a click would change. It takes no
// mouse input and stays inside its parent. Held open (a middle click on the
// point), it shows a pin that lets it go.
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
    /// What a click does, and what it changes: [{ text, up }].
    property string click: ""
    property var changes: []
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
    /// Held open: it stays until let go.
    property bool held: false
    /// Whether a middle click holds it (said below while it is not held).
    property bool holdable: true
    signal letGo

    readonly property bool grand: kind === "Keystone" || kind === "Notable"
    width: Math.min(parent ? parent.width - 16 : 420, Math.max(300, Math.min(460, Math.max(head.implicitWidth + 56, longest.width + 34))))
    height: body.y + body.implicitHeight + 14
    x: {
        const room = parent ? parent.width : 0
        const right = atX + gap
        return right + width <= room - 8 ? right : Math.max(8, atX - gap - width)
    }
    y: Math.max(8, Math.min((parent ? parent.height : 0) - height - 8, atY - 40))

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

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.92) }
    // Held, a click on it does not reach the points under it.
    MouseArea {
        anchors.fill: parent
        enabled: tip.held
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: (m) => { if (m.button === Qt.MiddleButton) tip.letGo() }
    }
    // The name's plate: the game's double frame.
    Rectangle {
        id: plate
        width: parent.width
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
        Item {
            visible: tip.held
            anchors.right: parent.right
            anchors.top: parent.top
            width: 30
            height: 30
            HudIcon { anchors.centerIn: parent; name: "pin"; size: 13; filled: true; color: Theme.accent() }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: tip.letGo() }
            Accessible.role: Accessible.Button
            Accessible.name: "Let this window go"
        }
        Row {
            id: head
            anchors.centerIn: parent
            spacing: 6
            Text {
                width: Math.min(implicitWidth, 404 - (tip.recipe.length > 0 ? 100 : 0))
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
                model: tip.recipe
                delegate: ItemPicture {
                    required property string modelData
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    store: tip.pictures
                    url: tip.icons[modelData] || ""
                    box: 28
                }
            }
        }
    }
    Column {
        id: body
        x: 14
        y: plate.height + 12
        width: parent.width - 28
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
                readonly property string why: tip.reason(index)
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
            visible: !!tip.verdict && (tip.judged.says === "yes" || tip.judged.says === "unsure" || (tip.judged.says === "part" && (tip.own.length > 0 || tip.beside.length > 0 || tip.judged.lines.some(function (l) { return l.ok === true }))))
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
            visible: tip.recipe.length > 0
            text: "Liquid Emotions: " + tip.recipe.join(", ")
            color: "#dcdce0"
            font.family: Theme.body
            font.pixelSize: 13
        }
        Repeater {
            model: tip.others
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
        Text { visible: tip.compared && tip.taken && tip.others.length === 0; text: "Only in the open build"; color: "#fbe9a9"; font.family: Theme.body; font.pixelSize: 13 }
        Rectangle { visible: tip.click.length > 0; width: parent.width; height: 1; color: "#3a352a" }
        Text {
            width: parent.width
            visible: tip.click.length > 0
            wrapMode: Text.WordWrap
            text: tip.click
            color: Theme.muted()
            font.family: Theme.body
            font.pixelSize: 12
        }
        Repeater {
            model: tip.numbers
            delegate: Item {
                id: number
                required property var modelData
                width: body.width
                height: 19
                Text { width: parent.width - values.width - 8; elide: Text.ElideRight; text: number.modelData.label; color: "#dcdce0"; font.family: Theme.body; font.pixelSize: 13 }
                Row {
                    id: values
                    anchors.right: parent.right
                    spacing: 6
                    Text { text: number.modelData.now; color: "#9a9aa0"; font.family: Theme.body; font.pixelSize: 13 }
                    Text { text: "→"; color: "#77777f"; font.family: Theme.body; font.pixelSize: 13 }
                    Text { text: number.modelData.then; color: number.modelData.up ? "#7fdc9a" : "#ff8a7d"; font.family: Theme.body; font.pixelSize: 13; font.weight: Font.DemiBold }
                }
            }
        }
        Flow {
            width: parent.width
            spacing: 10
            visible: tip.changes.length > 0
            Repeater {
                model: tip.changes
                delegate: Text {
                    required property var modelData
                    text: modelData.text
                    color: modelData.up ? "#7fdc9a" : "#ff8a7d"
                    font.family: Theme.body
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }
            }
        }
        Text {
            visible: tip.holdable && !tip.held
            topPadding: 4
            text: "Middle click: keep this window open"
            color: "#77777f"
            font.family: Theme.body
            font.pixelSize: 11
        }
    }
}
