import QtQuick
import QtQuick.Shapes
import GameCompanion
import "theme.js" as Theme

// The running game's row under the bar (canvas page "Leiste geteilt und
// Overlay-Map", MN 2026-11-13): smaller than the bar, with the game's purple
// tag and its module's buttons (what Settings → Plugins puts in the bar).
// Only there while one of them is; it can be pinned, so it stays while the
// hub is hidden.
Item {
    id: strip
    property string gameName: ""
    property bool dpsShown: false
    property bool dpsOpen: false
    signal dpsClicked
    property bool mapShown: false
    property bool mapOpen: false
    signal mapClicked
    /// A right-click on MAP: the overlay map on or off.
    property bool overlayOn: false
    signal mapOverlayClicked
    property bool marketShown: false
    property bool marketOpen: false
    signal marketClicked
    property bool charactersShown: false
    property bool charactersOpen: false
    signal charactersClicked
    property bool scheduleShown: false
    property bool scheduleOpen: false
    signal scheduleClicked

    property bool bossShown: false
    property bool bossOpen: false
    signal bossClicked

    property bool lootShown: false
    property bool lootOpen: false
    /// The farm window is on (right-click on Loot): a gold dot on the button.
    property bool farmOn: false
    signal lootClicked
    signal lootRightClicked

    property bool armoryShown: false
    property bool armoryOpen: false
    signal armoryClicked
    // PoE 2's price check (opens by itself when an item is copied).
    property bool priceShown: false
    property bool priceOpen: false
    signal priceClicked
    // PoE 2's crafting helper.
    property bool craftShown: false
    property bool craftOpen: false
    signal craftClicked
    // PoE 2's waystone checker.
    property bool waystonesShown: false
    property bool waystonesOpen: false
    signal waystonesClicked
    // PoE 2's build planner.
    property bool plannerShown: false
    property bool plannerOpen: false
    signal plannerClicked
    /// More of PoE 2's windows: [{ id, icon, label, tip, open }].
    property var extras: []
    signal extraClicked(string id)
    // PoE 2's session tracker (right-click: the session window).
    property bool sessionShown: false
    property bool sessionOpen: false
    /// The session window is on (right-click on Session): a gold dot.
    property bool sessionWindowOn: false
    signal sessionClicked
    signal sessionRightClicked

    readonly property bool active: dpsShown || mapShown || marketShown || charactersShown || scheduleShown || bossShown || lootShown || armoryShown || priceShown || craftShown || waystonesShown || plannerShown || sessionShown || extras.length > 0
    readonly property bool pinned: Companion.pins.indexOf('"game-row"') >= 0

    implicitWidth: row.implicitWidth + 36
    implicitHeight: 34

    Shape {
        anchors.fill: parent
        ShapePath {
            fillColor: Theme.panel(Companion.alpha * 0.96)
            strokeColor: "transparent"
            startX: 0; startY: 0
            PathLine { x: strip.width; y: 0 }
            PathLine { x: strip.width - 12; y: strip.height }
            PathLine { x: 12; y: strip.height }
            PathLine { x: 0; y: 0 }
        }
    }
    Rectangle {
        x: 12
        width: strip.width - 24
        anchors.bottom: parent.bottom
        height: 1
        color: Qt.rgba(0.608, 0.42, 0.91, 0.7)
    }

    Row {
        id: row
        anchors.centerIn: parent
        height: parent.height
        spacing: 2

        Item {
            width: tagBox.width + 8
            height: parent.height
            Rectangle {
                id: tagBox
                anchors.verticalCenter: parent.verticalCenter
                width: tagText.implicitWidth + 12
                height: tagText.implicitHeight + 2
                color: Qt.rgba(0.608, 0.42, 0.91, 0.4)
                Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                    id: tagText
                    anchors.centerIn: parent
                    text: strip.gameName.toUpperCase()
                    color: Theme.purpleText
                    font.family: Theme.display
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 1.5
                }
            }
        }

        GameButton {
            visible: strip.dpsShown
            icon: "dps"
            label: "DPS"
            active: strip.dpsOpen
            tip: strip.gameName + ": DPS meter (listens only)"
            onClicked: strip.dpsClicked()
        }
        GameButton {
            visible: strip.mapShown
            icon: "map"
            label: "Map"
            active: strip.mapOpen
            marked: strip.overlayOn
            tip: strip.gameName + ": map with your position (right-click: the overlay map)"
            onClicked: strip.mapClicked()
            onRightClicked: strip.mapOverlayClicked()
        }
        GameButton {
            visible: strip.marketShown
            icon: "market"
            label: "Market"
            active: strip.marketOpen
            tip: strip.gameName + ": your server's market prices"
            onClicked: strip.marketClicked()
        }
        GameButton {
            visible: strip.charactersShown
            icon: "characters"
            label: "Chars"
            active: strip.charactersOpen
            tip: strip.gameName + ": your characters, their content and limits (listens only)"
            onClicked: strip.charactersClicked()
        }
        GameButton {
            visible: strip.scheduleShown
            icon: "schedule"
            label: "Timers"
            active: strip.scheduleOpen
            tip: strip.gameName + ": field bosses and events with their times, alerts before them"
            onClicked: strip.scheduleClicked()
        }
        GameButton {
            visible: strip.bossShown
            icon: "swords"
            label: "Boss"
            active: strip.bossOpen
            tip: strip.gameName + ": boss calls and your cheat sheets (listens only)"
            onClicked: strip.bossClicked()
        }
        GameButton {
            visible: strip.lootShown
            icon: "loot"
            label: "Loot"
            active: strip.lootOpen
            marked: strip.farmOn
            tip: strip.gameName + ": items, drops, Closet and Shugo Cards (listens only; right-click: the farm window)"
            onClicked: strip.lootClicked()
            onRightClicked: strip.lootRightClicked()
        }
        GameButton {
            visible: strip.armoryShown
            icon: "armory"
            label: "Armory"
            active: strip.armoryOpen
            tip: strip.gameName + ": your characters from NC's character pages, the builds they aim at and how far they are"
            onClicked: strip.armoryClicked()
        }
        GameButton {
            visible: strip.priceShown
            icon: "price"
            label: "Price"
            active: strip.priceOpen
            tip: strip.gameName + ": the price check (hover an item in the game and press Ctrl+C)"
            onClicked: strip.priceClicked()
        }
        GameButton {
            visible: strip.craftShown
            icon: "craft"
            label: "Craft"
            active: strip.craftOpen
            tip: strip.gameName + ": the crafting helper (copy an item in the game with Ctrl+Alt+C, then Alt+C)"
            onClicked: strip.craftClicked()
        }
        GameButton {
            visible: strip.waystonesShown
            icon: "waystone"
            label: "Maps"
            active: strip.waystonesOpen
            tip: strip.gameName + ": the waystone checker (click the mods you want and avoid, copy the stash search)"
            onClicked: strip.waystonesClicked()
        }
        GameButton {
            visible: strip.plannerShown
            icon: "tree"
            label: "Plan"
            active: strip.plannerOpen
            tip: strip.gameName + ": the build planner (a Path of Building code; Path of Building's own numbers)"
            onClicked: strip.plannerClicked()
        }
        Repeater {
            model: strip.extras
            delegate: GameButton {
                required property var modelData
                icon: modelData.icon
                label: modelData.label
                active: modelData.open
                tip: strip.gameName + ": " + modelData.tip
                onClicked: strip.extraClicked(modelData.id)
            }
        }
        GameButton {
            visible: strip.sessionShown
            icon: "history"
            label: "Session"
            active: strip.sessionOpen
            marked: strip.sessionWindowOn
            tip: strip.gameName + ": this play session (from the game's log; right-click: the session window)"
            onClicked: strip.sessionClicked()
            onRightClicked: strip.sessionRightClicked()
        }

        Rectangle { width: 1; height: 18; anchors.verticalCenter: parent.verticalCenter; color: Qt.rgba(1, 1, 1, 0.1) }

        IconButton {
            hud: true
            anchors.verticalCenter: parent.verticalCenter
            width: 30
            icon: "pin"
            iconSize: 13
            filled: strip.pinned
            color: strip.pinned ? Theme.accentFor(true) : Theme.dim(true)
            tip: strip.pinned ? "Unpin: hide with the hub" : "Pin: stay when the hub is hidden"
            onClicked: Companion.togglePin("game-row")
        }
    }

    // A game's button: a small icon and its name beside it; active, gold
    // with a gold line under it. `marked`: a small gold dot, what its
    // right-click switches is on (Map: the overlay map, Loot: the farm
    // window, Session: the session window; MN, 2026-11-25).
    component GameButton: Item {
        id: button
        property string icon
        property string label
        property bool active: false
        property bool marked: false
        property string tip
        signal clicked
        signal rightClicked
        width: visible ? content.implicitWidth + 20 : 0
        height: strip.height
        readonly property color tint: active ? Theme.accentFor(true) : (mouse.containsMouse ? Theme.text(true) : Theme.muted(true))
        Row {
            id: content
            anchors.centerIn: parent
            spacing: 6
            HudIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: button.icon
                size: 15
                color: button.tint
            }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                anchors.verticalCenter: parent.verticalCenter
                text: button.label.toUpperCase()
                color: button.tint
                font.family: Theme.display
                font.pixelSize: 11
                font.weight: Font.Bold
                font.letterSpacing: 1.5
            }
        }
        Rectangle {
            visible: button.marked
            x: content.x + 12
            y: 6
            width: 5
            height: 5
            color: Theme.accentFor(true)
        }
        Rectangle {
            visible: button.active
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 2
            color: Theme.accentFor(true)
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: (m) => m.button === Qt.RightButton ? button.rightClicked() : button.clicked()
        }
        Accessible.role: Accessible.Button
        Accessible.name: button.tip
        Accessible.onPressAction: button.clicked()
    }
}
