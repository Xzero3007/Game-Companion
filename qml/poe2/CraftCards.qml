import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme
import "craftkit.js" as CK

// The chosen way as cards side by side (MN, 2026-12-27, proposal A): the
// item now, then one card per step with the item after it; the steps you
// repeat in a gold frame. A click on a card shows its explanation beside them.
Column {
    id: cards
    property var store: null
    property var route: null
    property var pictures: null
    property var iconOf: function (n) { return "" }
    property var amount: function (n) { return "" }
    function shortAmount(n) { return amount(n).split(" \u00b7 ").slice(0, 2).join(" \u00b7 ") }
    property string craftKey: ""
    /// The card whose explanation shows (-1: the NOW step).
    property int sel: -1
    readonly property var steps: {
        const out = []
        if (!route) return out
        for (let i = 0; i < route.steps.length; i++) if (route.steps[i].state !== "done") out.push(route.steps[i])
        return out
    }
    readonly property int nowIndex: { for (let i = 0; i < steps.length; i++) if (steps[i].state === "now") return i; return 0 }
    readonly property int shownIndex: sel >= 0 && sel < steps.length ? sel : nowIndex
    readonly property var shown: steps.length ? steps[shownIndex] : null
    onRouteChanged: if (sel >= steps.length) sel = -1
    readonly property var groups: {
        const out = []
        for (let i = 0; i < steps.length; i++) {
            const last = out.length ? out[out.length - 1] : null
            if (steps[i].loop && last && last.loop === steps[i].loop) last.items.push(i)
            else out.push({ loop: steps[i].loop, items: [i] })
        }
        return out
    }
    readonly property var wayInfo: { if (!route) return null; for (let i = 0; i < route.ways.length; i++) if (route.ways[i].id === route.way) return route.ways[i]; return null }
    spacing: 10

    // The ways as buttons, the overview, the Breach.
    Flow {
        width: parent.width
        spacing: 6
        visible: !!cards.route && cards.route.ways.length > 0
        Text { height: 26; verticalAlignment: Text.AlignVCenter; text: "WAY"; color: Theme.muted(); font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 2; rightPadding: 4 }
        Repeater {
            model: cards.route ? cards.route.ways : []
            delegate: Chip {
                required property var modelData
                // Short on the button (ex and div); the full cost is in the frame and the overview.
                text: modelData.label + (modelData.perTry ? " · ~" + cards.shortAmount(modelData.perTry) + " a try" : modelData.total !== null ? " · ~" + cards.shortAmount(modelData.total) : "")
                on: cards.route.way === modelData.id
                onClicked: { cards.sel = -1; cards.store.setRoute(modelData.id) }
            }
        }
        Chip { visible: !!cards.route && cards.route.ways.length > 1; text: "Compare ways"; onClicked: cards.store.comparing = true }
        Chip {
            visible: !!cards.route && cards.route.breach
            text: "One level higher (Breach)"
            on: !!cards.store && cards.store.choice.finish === "breach"
            onClicked: cards.store.setFinish(!on)
        }
    }
    Text {
        width: parent.width
        visible: !!cards.wayInfo && !!cards.wayInfo.risk
        wrapMode: Text.WordWrap
        text: cards.wayInfo && cards.wayInfo.risk ? cards.wayInfo.risk.text : ""
        color: cards.wayInfo && cards.wayInfo.risk && cards.wayInfo.risk.level !== "ok" ? "#e8b86a" : "#7fdc9a"
        font.family: Theme.body; font.pixelSize: 12; font.weight: Font.DemiBold
    }

    // The cards, and the chosen card's explanation beside them, so that the
    // explanation shows at the window's first size without scrolling (QA,
    // beta 0.8.138: below the cards it was cut off).
    Row {
    width: parent.width
    spacing: 14
    Item {
    id: stripBox
    width: parent.width - detail.width - 15 - parent.spacing * 2
    height: strip.height
    Flickable {
        id: strip
        width: parent.width
        height: stripRow.implicitHeight + 30
        contentWidth: stripRow.implicitWidth
        clip: true
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        readonly property int count: cards.steps.length + 1
        readonly property real cardWidth: Math.max(150, Math.min(206, (width - 12 * count - 40) / count))
        // Keep the card whose explanation shows in sight.
        function follow() {
            const room = contentWidth - width
            if (room <= 0) { contentX = 0; return }
            const left = (cards.shownIndex + 1) * (cardWidth + 12) + 10
            if (left + cardWidth + 20 > contentX + width) contentX = Math.min(room, left + cardWidth + 20 - width)
            else if (left - 10 < contentX) contentX = Math.max(0, left - 10)
        }
        onContentWidthChanged: follow()
        onWidthChanged: follow()
        Connections { target: cards; function onShownIndexChanged() { strip.follow() } }
        Row {
            id: stripRow
            spacing: 12
            CraftCard {
                width: strip.cardWidth
                start: cards.route ? cards.route.start : null
                pictures: cards.pictures
            }
            Repeater {
                model: cards.groups
                delegate: Rectangle {
                    id: grp
                    required property var modelData
                    width: inner.implicitWidth + (modelData.loop ? 20 : 0)
                    height: inner.implicitHeight + (modelData.loop ? 38 : 0)
                    color: modelData.loop ? Theme.tint(0.03) : "transparent"
                    border.color: modelData.loop ? Theme.accent() : "transparent"
                    Text {
                        visible: !!grp.modelData.loop
                        x: 10; y: 8
                        text: {
                            if (!grp.modelData.loop || !cards.wayInfo) return ""
                            const n = cards.store && cards.store.tries[cards.route.way + ":" + grp.modelData.loop] || 0
                            return "REPEAT UNTIL HIT" + (cards.wayInfo.perTry ? "  ·  ~" + cards.amount(cards.wayInfo.perTry) + " a try" : "") + (n > 0 ? "  ·  try " + (n + 1) : "")
                        }
                        color: Theme.accent()
                        font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 1.5
                    }
                    Row {
                        id: inner
                        x: grp.modelData.loop ? 10 : 0
                        y: grp.modelData.loop ? 28 : 0
                        spacing: 12
                        Repeater {
                            model: grp.modelData.items
                            delegate: CraftCard {
                                required property var modelData
                                width: strip.cardWidth
                                step: cards.steps[modelData]
                                num: String(modelData + 1)
                                selected: modelData === cards.shownIndex
                                pictures: cards.pictures
                                iconOf: cards.iconOf
                                amount: cards.amount
                                onPicked: cards.sel = modelData
                            }
                        }
                    }
                    Text {
                        visible: !!grp.modelData.loop
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.bottom
                        anchors.topMargin: 4
                        text: "\u21ba  back to " + (grp.modelData.items[0] + 1) + " until it hits"
                        color: Theme.accent()
                        font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 1.5
                    }
                }
            }
        }
    }
    // The wheel moves the cards sideways when they do not fit.
    MouseArea {
        anchors.fill: strip
        acceptedButtons: Qt.NoButton
        onWheel: (wheel) => {
            const room = strip.contentWidth - strip.width
            if (room <= 0) { wheel.accepted = false; return }
            const d = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x
            strip.contentX = Math.max(0, Math.min(room, strip.contentX - d))
        }
    }
    }
    Rectangle { width: 1; height: Math.max(stripBox.height, detail.implicitHeight); color: Theme.divider }
        Column {
            id: detail
            width: 330
            spacing: 6
            readonly property var s: cards.shown
            Text {
                text: detail.s ? "STEP " + (cards.shownIndex + 1) + " · " + detail.s.title.toUpperCase() : ""
                color: Theme.muted()
                font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 2
            }
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                visible: text.length > 0
                text: !detail.s ? "" : detail.s.state === "skipped" ? (detail.s.id.indexOf("remove") === 0 ? detail.s.why : "Left out: you go on without this step.") : detail.s.why
                color: Theme.textSoft()
                font.family: Theme.body; font.pixelSize: 12
            }
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                visible: text.length > 0
                text: detail.s ? detail.s.warn : ""
                color: "#e8b86a"
                font.family: Theme.body; font.pixelSize: 12
            }
            // What to use, in this order, with its price.
            Repeater {
                model: detail.s && detail.s.state !== "skipped" ? detail.s.use : []
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: Math.min(detail.width, 460)
                    height: 30
                    color: Qt.rgba(0, 0, 0, 0.35)
                    Item {
                        id: dot
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 24; height: 24
                        ItemPicture { id: usePic; anchors.centerIn: parent; store: cards.pictures; url: cards.iconOf(modelData.name); box: 24 }
                        Rectangle { anchors.centerIn: parent; visible: !usePic.ready; width: 8; height: 8; color: modelData.kind === "omen" ? Theme.purple : modelData.kind === "essence" ? Theme.red : modelData.kind === "forgemark" ? "#4fa8ff" : modelData.kind === "bone" || modelData.kind === "bench" ? Theme.textSoft() : Theme.accent() }
                    }
                    Text {
                        anchors.left: dot.right; anchors.leftMargin: 8
                        anchors.right: usePrice.left; anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: (index > 0 ? "then " : "") + modelData.name + (modelData.count > 1 ? " \u00d7" + modelData.count : "")
                        color: Theme.text()
                        font.family: Theme.body; font.pixelSize: 13; font.weight: Font.DemiBold
                    }
                    Money {
                        id: usePrice
                        anchors.right: parent.right; anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        visible: modelData.kind !== "bench"
                        store: cards.pictures
                        amount: cards.amount(modelData.price).split(" \u00b7 ")[0].replace(" ex", "")
                        currency: modelData.price === null ? "" : "exalted"
                        color: Theme.textSoft(); size: 12; bold: false; family: Theme.body
                    }
                }
            }
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                textFormat: Text.StyledText
                visible: !!detail.s && detail.s.state !== "skipped" && detail.s.id !== "finish" && detail.s.id !== "sanctified"
                text: !detail.s ? "" : (detail.s.chance !== null && detail.s.chance < 1 ? detail.s.chanceOf + ": <font color=\"#f2f1f4\"><b>" + CK.oneIn(detail.s.chance) + "</b></font> (estimate).<br>" : "")
                    + "Then copy the item again and press <font color=\"#f2f1f4\"><b>" + cards.craftKey + "</b></font>: the cards follow what it did."
                color: Theme.textSoft()
                font.family: Theme.body; font.pixelSize: 12
            }
            Flow {
                width: parent.width
                spacing: 6
                visible: !!detail.s && detail.s.id.length > 0 && detail.s.id !== "finish" && detail.s.id !== "sanctified"
                Repeater {
                    model: detail.s && (detail.s.state === "now" || detail.s.state === "later") && detail.s.ways.length > 1 ? detail.s.ways : []
                    delegate: Chip {
                        required property var modelData
                        text: modelData.label
                        on: detail.s.way === modelData.id
                        onClicked: cards.store.setWay(detail.s.id, modelData.id)
                    }
                }
                Chip {
                    text: detail.s && detail.s.state === "skipped" ? "Take this step again" : "Skip this step"
                    onClicked: cards.store.skipStep(detail.s.id, detail.s.state !== "skipped")
                }
            }
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                visible: text.length > 0
                text: detail.s && detail.s.state !== "skipped" ? detail.s.alt : ""
                color: Theme.muted()
                font.family: Theme.body; font.pixelSize: 12
            }
        }
    }
    // What the boxes mean, in one line.
    Flow {
        width: parent.width
        spacing: 14
        Text { height: 22; verticalAlignment: Text.AlignVCenter; text: "BOXES"; color: Theme.muted(); font.family: Theme.display; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 2 }
        Repeater {
            model: [["stay", "", "stays"], ["new", "", "new mod, random"], ["maybe", "", "one of these goes"], ["gone", "", "removed"],
                    ["fixed", "", "fractured, nothing changes it"], ["want", "", "you want it"], ["hit", "", "yours, on the item"]]
            delegate: Row {
                required property var modelData
                spacing: 6
                CraftSlot { width: modelData[0] === "stay" ? 28 : 64; slot: ({ text: modelData[1], kind: modelData[0] }) }
                Text { anchors.verticalCenter: parent.verticalCenter; text: modelData[2]; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 11 }
            }
        }
    }
    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: "Chances and costs are estimates with average luck: the game's real roll weights are not public. Mod data: Path of Building Community (MIT)."
        color: Theme.dim()
        font.family: Theme.body; font.pixelSize: 11
    }
}
