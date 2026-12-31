import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// One mod group of the crafting helper's pool (CraftWindow): a box (or a
// lock for a mod on the item), its lines at the best tier the item level
// reaches (the item's own values for a mod on it), a second line, and its
// tier bars, T1 on the left. Wanted: gold, its tiers down to the worst
// still good enough filled. On the item: red, its tier filled, locked (MN,
// 2026-12-12). A click on the row wants it or not; a click on a bar sets
// the worst tier still good enough.
Item {
    id: r
    property var row: null
    /// The price store, and the picture of the essence the mod comes from ("" none).
    property var pictures: null
    property string sourceIcon: ""
    /// The frame of the mod's source ("" none; MN, 2026-12-27: essence
    /// blue, desecration green, Bloodmark red).
    property string frame: ""
    signal toggled
    signal tierPicked(int tier)
    /// A wanted mod becomes a must or one of the choice ("at least N of these").
    signal anyPicked(bool on)

    readonly property bool has: !!row && row.status === "has"
    readonly property bool want: !!row && row.status === "want"
    readonly property bool out: !!row && row.status === "out"
    readonly property color red: Theme.red
    readonly property color redSoft: "#e88a84"

    height: Math.max(40, texts.implicitHeight + 12)
    opacity: out ? 0.4 : 1

    // A tier's values only ("+(147-176) to Evasion Rating" → "147–176").
    function values(lines) {
        const out = []
        for (let i = 0; i < lines.length; i++) {
            const re = /\((-?\d+(?:\.\d+)?)-(-?\d+(?:\.\d+)?)\)|(-?\d+(?:\.\d+)?)/g
            let m
            while ((m = re.exec(lines[i])) !== null) out.push(m[3] !== undefined ? m[3] : m[1] + "\u2013" + m[2])
        }
        return out.join(" · ")
    }
    function dash(s) { return String(s).replace(/\((\d+(?:\.\d+)?)-(\d+(?:\.\d+)?)\)/g, "($1–$2)") }
    readonly property string mainText: {
        if (!row) return ""
        if (has) return dash((row.hasShown || row.hasLines).join(", ")) + (row.hasNote ? " (" + row.hasNote + ")" : "")
        return dash(row.best.lines.join(", "))
    }
    readonly property string subText: {
        if (!row) return ""
        if (has) return row.hasTier === 1 ? "The best tier" : (row.top > 1 ? "T" + row.top + " (best at this item level): " : "T1: ") + values(row.best.lines)
        if (want && row.blood) return "by Bloodvial and the Reforging Bench · " + row.blood
        if (want && row.lord) return "by desecration · " + row.lord
        if (want && row.alloy) return "by " + row.alloy[0].name + " · crafted"
        if (want) return row.min > 0 && row.minTier ? "min T" + row.min + ": " + values(row.minTier.lines) : "any tier"
        if (out) return "Item level too low (needs " + row.best.level + ")"
        if (row.fit && row.fit.why) return String(row.fit.why)
        if (row.blood) return "only by Bloodvial and the Reforging Bench · " + row.blood
        if (row.lord) return "only by desecration · " + row.lord
        if (row.alloy) return "only from " + row.alloy[0].name + " · crafted"
        if (row.ess) return (row.only ? "only from " : "also from ") + row.ess[row.ess.length - 1].name
        return row.tags.slice(0, 3).join(" · ").replace(/_/g, " ")
    }
    readonly property string tierLabel: {
        if (!row) return ""
        if (has) return row.hasTier !== null ? "T" + row.hasTier : "ON"
        if (want) return row.blood ? "BLD" : row.lord ? "DES" : row.alloy ? "ALY" : row.only ? "ESS" : row.min > 0 ? (row.top === row.min ? "T" + row.min : "T" + row.top + "–" + row.min) : "ANY"
        if (out) return "ILVL"
        if (row.only) return row.blood ? "BLD" : row.lord ? "DES" : row.alloy ? "ALY" : "ESS"
        return row.top === row.tiers ? "T" + row.top : "T" + row.top + "–" + row.tiers
    }

    Rectangle {
        anchors.fill: parent
        anchors.bottomMargin: 1
        color: r.has ? Qt.rgba(214 / 255, 69 / 255, 61 / 255, 0.12)
             : r.want ? Theme.tint(0.08)
             : mouse.containsMouse && !r.out ? Qt.rgba(1, 1, 1, 0.04) : "transparent"
    }
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 2; anchors.bottomMargin: 2
        visible: r.frame !== ""
        color: "transparent"
        border.color: r.frame !== "" ? r.frame : "transparent"
    }
    PressArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: !r.has && !r.out
        cursorShape: Qt.PointingHandCursor
        onClicked: r.toggled()
    }

    // The box, or a lock for a mod on the item.
    Rectangle {
        id: box
        x: 6
        anchors.verticalCenter: parent.verticalCenter
        width: 12; height: 12
        visible: !r.has
        color: r.want ? Theme.accent() : "transparent"
        border.color: r.want ? Theme.accent() : "#5b5862"
    }
    HudIcon {
        x: 4
        anchors.verticalCenter: parent.verticalCenter
        visible: r.has
        name: "lock"
        size: 15
        lineWidth: 2
        color: r.redSoft
    }

    Column {
        id: texts
        anchors.left: parent.left
        anchors.leftMargin: 28
        anchors.right: bars.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Flow {
            width: parent.width
            spacing: 6
            Text {
                width: Math.min(implicitWidth, parent.width)
                wrapMode: Text.WordWrap
                text: r.mainText
                color: Theme.text()
                font.family: Theme.body
                font.pixelSize: 13
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
            // Fits the build (the build planner, later): the game module's purple.
            Rectangle {
                visible: !!r.row && !!r.row.fit
                width: fitText.implicitWidth + 10
                height: 15
                color: Qt.rgba(155 / 255, 107 / 255, 232 / 255, 0.3)
                Text {
                    id: fitText
                    anchors.centerIn: parent
                    text: "FITS BUILD"
                    color: Theme.purpleText
                    font.family: Theme.display
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 1.3
                }
            }
            // An essence gives this mod for sure, or only desecration
            // gives it (a mod of the Abyssal Lords).
            Rectangle {
                visible: !!r.row && (!!r.row.ess || !!r.row.lord || !!r.row.blood || !!r.row.alloy) && !r.has
                width: essText.implicitWidth + 10
                height: 15
                color: "transparent"
                border.color: r.frame !== "" ? r.frame : Qt.rgba(1, 1, 1, 0.3)
                Text {
                    id: essText
                    anchors.centerIn: parent
                    text: r.row && r.row.blood ? "BLOODMARK" : r.row && r.row.lord ? "DESECRATED" : r.row && r.row.alloy ? "ALLOY" : "ESSENCE"
                    color: r.frame !== "" ? r.frame : Theme.textSoft()
                    font.family: Theme.display
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 1.3
                }
            }
            // Wanted: a must, or one of the choice. A click changes it.
            Rectangle {
                visible: !!r.row && r.row.min !== null
                width: anyText.implicitWidth + 10
                height: 15
                color: r.row && r.row.any ? Theme.tint(0.25) : "transparent"
                border.color: Theme.accent()
                Text {
                    id: anyText
                    anchors.centerIn: parent
                    text: r.row && r.row.any ? "ONE OF" : "MUST"
                    color: Theme.accent()
                    font.family: Theme.display
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 1.3
                }
                PressArea {
                    anchors.fill: parent
                    anchors.margins: -3
                    cursorShape: Qt.PointingHandCursor
                    onClicked: r.anyPicked(!r.row.any)
                }
            }
            Rectangle {
                visible: r.has
                width: onItem.implicitWidth + 10
                height: 15
                color: "transparent"
                border.color: Qt.rgba(214 / 255, 69 / 255, 61 / 255, 0.7)
                Text {
                    id: onItem
                    anchors.centerIn: parent
                    text: "ON ITEM" + (r.row && r.row.hasTier !== null ? " T" + r.row.hasTier : "") + (r.row && r.row.hasDesecrated ? " \u00b7 DESECRATED" : "")
                    color: r.redSoft
                    font.family: Theme.display
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 1.3
                }
            }
        }
        Row {
            width: parent.width
            spacing: sourcePicture.ready ? 4 : 0
            ItemPicture { id: sourcePicture; anchors.verticalCenter: parent.verticalCenter; store: r.pictures; url: r.has ? "" : r.sourceIcon; box: 18 }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - sourcePicture.width - parent.spacing
                elide: Text.ElideRight
                text: r.subText
                color: Theme.dim()
                font.family: Theme.body
                font.pixelSize: 11
                style: Theme.textStyle(); styleColor: Theme.shadow
            }
        }
    }

    // The tier bars: T1 on the left; a click wants the group down to that tier.
    Row {
        id: bars
        anchors.right: label.left
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Repeater {
            model: r.row ? r.row.tiers : 0
            delegate: Rectangle {
                required property int index
                readonly property int tier: index + 1
                readonly property bool reached: r.row && tier >= r.row.top
                readonly property bool filled: r.has ? (r.row.hasTier !== null && tier <= r.row.hasTier)
                    : r.want ? reached && (r.row.min === 0 || tier <= r.row.min) : false
                width: 7
                height: 12
                color: filled ? (r.has ? r.red : Theme.accent())
                     : barMouse.containsMouse && !r.has && reached ? Theme.tint(0.55)
                     : reached ? Qt.rgba(1, 1, 1, 0.33) : Qt.rgba(1, 1, 1, 0.1)
                PressArea {
                    id: barMouse
                    anchors.fill: parent
                    anchors.margins: -2
                    hoverEnabled: true
                    enabled: !r.has && !r.out && parent.reached
                    cursorShape: Qt.PointingHandCursor
                    onClicked: r.tierPicked(parent.tier)
                }
            }
        }
    }
    Text {
        id: label
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: 40
        horizontalAlignment: Text.AlignRight
        text: r.tierLabel
        color: r.has ? r.redSoft : r.want ? Theme.accent() : Theme.muted()
        font.family: Theme.display
        font.pixelSize: 11
        font.weight: Font.Bold
        font.letterSpacing: 1
    }
}
