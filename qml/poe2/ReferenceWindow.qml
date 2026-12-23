import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme
import "referencekit.js" as RK

// The PoE 2 Reference window (MN, 2026-12-23): what the three abyssal
// lords can offer at the Well of Souls, how an amulet is instilled with a
// passive, and which rune a remnant offers is worth taking. The gold
// numbers are what a line does for the planner's build. Nothing here
// animates; it takes clicks also while the overlay is locked.
Panel {
    id: win
    closesLocked: true
    focus: true
    Keys.onEscapePressed: closeClicked()
    panelId: "poe2-reference"
    title: "Reference"
    tag: "PoE 2"
    width: 980
    minWidth: 780
    maxWidth: 1400
    stretchy: true
    minGrow: -160
    maxGrow: 500
    pinnable: false

    property var store: null
    /// The price store: item pictures and currencies.
    property var pictures: null
    readonly property string tab: store ? store.tab : "wells"
    readonly property int pageHeight: Math.max(260, 440 + win.grow)
    readonly property color magic: "#a9a9ff"

    Column {
        width: parent.width
        spacing: 12
        WindowTabs {
            tabs: [["wells", "Well of Souls"], ["instilling", "Instilling"], ["runes", "Rune rewards"]]
            current: win.tab
            onPicked: (id) => { if (win.store) win.store.tab = id }
        }
        NoteText {
            width: parent.width
            visible: text !== ""
            text: win.store ? win.store.error : ""
            color: Theme.red
        }

        // ------------------------------------------------ Well of Souls
        Column {
            width: parent.width
            spacing: 10
            visible: win.tab === "wells"
            Flow {
                width: parent.width
                spacing: 5
                Repeater {
                    model: win.tab === "wells" && win.store ? win.store.classes : []
                    delegate: Chip {
                        required property string modelData
                        text: RK.classLabel(modelData)
                        on: win.store.cls === modelData
                        onClicked: win.store.pick(modelData)
                    }
                }
            }
            NoteText {
                width: parent.width
                text: {
                    if (!win.store) return ""
                    if (!win.store.hasBuild) return "Pick the mod that helps you when the well offers three. With a build in the planner, each line also shows what it brings."
                    if (win.store.gains) return "Pick the mod that helps your build when the well offers three. At the right of a line: what it brings your build on " + win.store.worn + "."
                    if (win.store.gainsFor !== "") return "Your build wears nothing there in the planner, so there are no numbers for these lines."
                    return win.store.engineReady ? "Pick the mod that helps your build when the well offers three." : "Working out what each line brings your build…"
                }
            }
            Item {
                width: parent.width
                height: win.pageHeight - 60
                clip: true
                WheelScroll { flick: wellsFlick }
                Flickable {
                    id: wellsFlick
                    anchors.fill: parent
                    contentHeight: lordRow.height
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    Row {
                        id: lordRow
                        spacing: 10
                        Repeater {
                            model: win.tab === "wells" && win.store ? win.store.lords : []
                            delegate: Rectangle {
                                id: lord
                                required property var modelData
                                width: (wellsFlick.width - 20) / 3
                                height: Math.max(wellsFlick.height, lordColumn.height + 20)
                                color: Theme.card()
                                Column {
                                    id: lordColumn
                                    x: 12; y: 10
                                    width: parent.width - 24
                                    Item {
                                        width: parent.width
                                        height: 34
                                        HeadText { id: lordName; anchors.verticalCenter: parent.verticalCenter; text: lord.modelData.lord.toUpperCase(); color: Theme.accent(); font.pixelSize: 15 }
                                        Row {
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 5
                                            ItemPicture { anchors.verticalCenter: parent.verticalCenter; store: win.pictures; url: win.store ? win.store.icon(lord.modelData.omen) : ""; box: 24 }
                                            NoteText { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, lordColumn.width - lordName.width - 44); text: lord.modelData.omen; font.pixelSize: 11; color: Theme.muted(); wrapMode: Text.NoWrap; elide: Text.ElideRight }
                                        }
                                    }
                                    NoteText { visible: lord.modelData.mods.length === 0; text: "Nothing for this item."; color: Theme.dim() }
                                    Repeater {
                                        model: lord.modelData.mods
                                        delegate: Item {
                                            id: mod
                                            required property var modelData
                                            readonly property string gain: win.store ? win.store.gainText(modelData.id) : ""
                                            width: lordColumn.width
                                            // As tall as the taller side: a gain never runs into the next row.
                                            height: Math.max(34, modText.height + 14, side.height + 12)
                                            Rectangle { width: parent.width; height: 1; color: Theme.rowLine }
                                            Column {
                                                id: modText
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width - side.width - 8
                                                spacing: 1
                                                Repeater {
                                                    model: mod.modelData.lines
                                                    delegate: NoteText { required property string modelData; width: modText.width; text: modelData; color: win.magic }
                                                }
                                                NoteText { visible: mod.modelData.part !== ""; width: modText.width; text: "only on " + mod.modelData.part; font.pixelSize: 10; color: Theme.dim() }
                                            }
                                            Column {
                                                id: side
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: mod.gain !== "" ? 104 : 40
                                                spacing: 1
                                                NumberText { width: parent.width; visible: mod.gain !== ""; horizontalAlignment: Text.AlignRight; text: mod.gain; color: Theme.accentLight(); font.pixelSize: 14; wrapMode: Text.NoWrap; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 10 }
                                                NoteText { width: parent.width; horizontalAlignment: Text.AlignRight; text: mod.modelData.side; font.pixelSize: 11; color: Theme.muted() }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            NoteText { width: parent.width; text: "An omen decides which lord's mods the well can offer. Without one, any of the three may come."; color: Theme.muted() }
        }

        // --------------------------------------------------- Instilling
        Column {
            width: parent.width
            spacing: 10
            visible: win.tab === "instilling"
            Row {
                spacing: 8
                FindField {
                    width: win.width - 28 - bestButton.width - 8 - (keptButton.visible ? keptButton.width + 8 : 0)
                    placeholder: "Find a passive: its name or what it does (\"movement speed\")"
                    text: win.store ? win.store.query : ""
                    onEdited: (t) => win.store.query = t
                }
                Chip {
                    id: keptButton
                    height: 30
                    visible: !!win.store && win.store.kept.length > 0
                    icon: "star"
                    text: "Remembered (" + (win.store ? win.store.kept.length : 0) + ")"
                    on: !!win.store && win.store.onlyKept
                    onClicked: win.store.onlyKept = !win.store.onlyKept
                }
                Chip {
                    id: bestButton
                    height: 30
                    visible: !!(win.store && win.store.hasBuild)
                    width: visible ? implicitWidth : 0
                    text: win.store && win.store.bestBusy ? "Trying " + Math.round(win.store.bestDone) + "%" : "Best for my build"
                    on: !!(win.store && win.store.bestFor)
                    onClicked: win.store.setBest(!win.store.bestFor)
                }
            }
            Flow {
                width: parent.width
                spacing: 5
                HeadText { height: 26; verticalAlignment: Text.AlignVCenter; text: "I OWN"; rightPadding: 6 }
                Repeater {
                    model: win.tab === "instilling" && win.store && win.store.data ? win.store.data.emotions : []
                    delegate: Rectangle {
                        id: emotion
                        required property string modelData
                        required property int index
                        readonly property bool on: win.store.own.indexOf(index) >= 0
                        width: emotionRow.width + 14
                        height: 26
                        color: on ? Theme.tint(0.14) : "transparent"
                        border.color: on ? Theme.accent() : Theme.edge
                        Row {
                            id: emotionRow
                            anchors.centerIn: parent
                            spacing: 5
                            ItemPicture { anchors.verticalCenter: parent.verticalCenter; store: win.pictures; url: win.store.icon(emotion.modelData); box: 20 }
                            HeadText { anchors.verticalCenter: parent.verticalCenter; text: RK.emotionShort(emotion.modelData).toUpperCase(); font.pixelSize: 11; font.letterSpacing: 1; color: emotion.on ? Theme.accent() : Theme.muted() }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.store.toggleOwn(emotion.index) }
                        Accessible.role: Accessible.CheckBox
                        Accessible.name: modelData
                        Accessible.checked: on
                    }
                }
            }
            Row {
                width: parent.width
                height: win.pageHeight - 78
                spacing: 16
                Item {
                    width: parent.width - 336
                    height: parent.height
                    clip: true
                    NoteText {
                        width: parent.width
                        visible: !!win.store && win.store.found.list.length === 0
                        text: win.store && win.store.bestBusy ? "Trying every passive in your build. This takes a few seconds." : win.store && win.store.bestFor && !win.store.engineReady ? "Starting the planner's engine…" : "No passive like that can be instilled."
                    }
                    WheelScroll { flick: notableList; step: 120 }
                    ListView {
                        id: notableList
                        anchors.fill: parent
                        interactive: false
                        boundsBehavior: Flickable.StopAtBounds
                        spacing: 6
                        model: win.tab === "instilling" && win.store ? win.store.found.list : []
                        delegate: Rectangle {
                            id: notable
                            required property var modelData
                            readonly property bool on: !!win.store.picking && win.store.picking.at === modelData.at
                            readonly property var cost: win.store.data ? RK.emotionCost(win.store.data, modelData.e, win.store.prices) : null
                            readonly property var shownCost: cost === null ? null : win.store.money(cost)
                            width: notableList.width
                            height: Math.max(notableText.height, notableSide.height) + 18
                            color: on ? Theme.tint(0.08) : Theme.card()
                            border.color: on ? Theme.accent() : "transparent"
                            Column {
                                id: notableText
                                x: 42
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 162
                                spacing: 2
                                NoteText { width: parent.width; text: notable.modelData.n; font.pixelSize: 14; font.weight: Font.DemiBold; color: notable.on ? Theme.accent() : Theme.text() }
                                NoteText { width: parent.width; text: notable.modelData.x.join("\n") }
                            }
                            Column {
                                id: notableSide
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: 104
                                spacing: 3
                                Money { anchors.right: parent.right; visible: !!notable.shownCost; store: win.pictures; amount: notable.shownCost ? win.amount(notable.shownCost.amount) : ""; currency: notable.shownCost ? notable.shownCost.currency : "" }
                                NumberText { width: parent.width; visible: notable.modelData.gain > 0; horizontalAlignment: Text.AlignRight; wrapMode: Text.WordWrap; font.pixelSize: 13; color: Theme.accentLight(); text: notable.modelData.gain > 0 ? win.gains(win.store.bestDelta[notable.modelData.n]) : "" }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.store.chosen = notable.modelData.n }
                            Item {
                                id: starBox
                                readonly property bool on: win.store.kept.indexOf(notable.modelData.n) >= 0
                                width: 40
                                height: parent.height
                                HudIcon { anchors.centerIn: parent; name: "star"; size: 18; lineWidth: starBox.on ? 3 : 2; color: starBox.on ? "#f2c46b" : starArea.containsMouse ? Theme.text() : Theme.dim() }
                                MouseArea { id: starArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.store.keep(notable.modelData.n) }
                                Accessible.role: Accessible.CheckBox
                                Accessible.checked: starBox.on
                                Accessible.name: "Remember " + notable.modelData.n
                            }
                        }
                    }
                }
                // Scrolls once a few passives are remembered.
                Item {
                    width: 320
                    height: parent.height
                    Flickable {
                        id: instillFlick
                        anchors.fill: parent
                        contentHeight: instillSide.implicitHeight
                        clip: true
                        interactive: false
                        boundsBehavior: Flickable.StopAtBounds
                        Column {
                            id: instillSide
                            width: 320
                            spacing: 10
                            visible: !!win.store && (!!win.store.picking || win.store.keptList.length > 0)
                            HeadText { visible: !!win.store && !!win.store.picking; text: "PUT THESE INTO THE AMULET, IN THIS ORDER"; width: parent.width; wrapMode: Text.WordWrap }
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 8
                                Repeater {
                                    model: win.store && win.store.picking ? win.store.picking.e : []
                                    delegate: Column {
                                        id: step
                                        required property var modelData
                                        required property int index
                                        readonly property string name: win.store.data.emotions[modelData]
                                        width: 100
                                        spacing: 5
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 58; height: 58
                                            color: "#1b1a20"
                                            border.color: "#2f2d36"
                                            ItemPicture { anchors.centerIn: parent; store: win.pictures; url: win.store.icon(step.name); box: 48 }
                                        }
                                        NoteText { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: step.name; color: Theme.text() }
                                        NumberText { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: String(step.index + 1); color: Theme.accent() }
                                    }
                                }
                            }
                            HeadText { visible: !!win.store && win.store.keptList.length > 0; topPadding: 6; text: "REMEMBERED" }
                            Repeater {
                                model: win.tab === "instilling" && win.store ? win.store.keptList : []
                                delegate: Rectangle {
                                    id: keptRow
                                    required property var modelData
                                    readonly property var cost: win.store.data ? RK.emotionCost(win.store.data, modelData.e, win.store.prices) : null
                                    readonly property var shownCost: cost === null ? null : win.store.money(cost)
                                    width: 320
                                    height: 52
                                    color: keptArea.containsMouse || win.store.chosen === modelData.n ? Qt.rgba(1, 1, 1, 0.1) : Theme.card()
                                    MouseArea { id: keptArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.store.query = ""; win.store.own = []; win.store.chosen = keptRow.modelData.n } }
                                    NoteText { x: 10; y: 5; width: parent.width - 130; elide: Text.ElideRight; wrapMode: Text.NoWrap; text: keptRow.modelData.n; color: Theme.text(); font.weight: Font.DemiBold }
                                    Row {
                                        x: 10; y: 25
                                        spacing: 4
                                        Repeater { model: keptRow.modelData.e; delegate: ItemPicture { required property var modelData; store: win.pictures; url: win.store.icon(win.store.data.emotions[modelData]); box: 22 } }
                                    }
                                    Money { anchors.right: parent.right; anchors.rightMargin: 34; anchors.verticalCenter: parent.verticalCenter; visible: !!keptRow.shownCost; store: win.pictures; amount: keptRow.shownCost ? win.amount(keptRow.shownCost.amount) : ""; currency: keptRow.shownCost ? keptRow.shownCost.currency : "" }
                                    Item {
                                        anchors.right: parent.right
                                        width: 30; height: parent.height
                                        HudIcon { anchors.centerIn: parent; name: "close"; size: 12; color: Theme.muted() }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.store.keep(keptRow.modelData.n) }
                                        Accessible.role: Accessible.Button
                                        Accessible.name: "Forget " + keptRow.modelData.n
                                    }
                                }
                            }
                            NoteText { width: parent.width; text: "Put the amulet and the three emotions into the game's instilling window, 1 first. The passive then counts as if you had taken it on the tree." }
                            NoteText { width: parent.width; color: Theme.muted(); text: "You can also start from what you own: pick up to three emotions above and see which passives they give." }
                            NoteText { width: parent.width; visible: !!win.store && (win.store.pricesOff || win.store.pricesError !== ""); color: Theme.dim(); text: win.store && win.store.pricesOff ? "poe.ninja's prices are switched off in the settings." : "No prices: " + (win.store ? win.store.pricesError : "") }
                            NoteText { width: parent.width; color: Theme.dim(); font.pixelSize: 10; text: win.store && win.store.data ? win.store.found.total + " passives · recipes from " + win.store.data.source + ", prices from poe.ninja" : "" }
                        }
                    }
                    WheelScroll { anchors.fill: parent; flick: instillFlick; step: 60 }
                }
            }
        }

        // ------------------------------------------------- Rune rewards
        Column {
            width: parent.width
            spacing: 10
            visible: win.tab === "runes"
            NoteText { width: parent.width; text: "Type what the remnant offers, separated by commas. A few letters are enough: \"seske, vision, founda\"." }
            FindField {
                width: parent.width
                placeholder: "What is offered?"
                text: win.store ? win.store.runeQuery : ""
                onEdited: (t) => win.store.runeQuery = t
            }
            Item {
                width: parent.width
                height: win.pageHeight - 64
                clip: true
                NoteText { visible: !!win.store && win.store.offered.list.length === 0; text: "No rune, soul core or idol is called that." }
                WheelScroll { flick: runeList; step: 120 }
                ListView {
                    id: runeList
                    anchors.fill: parent
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    spacing: 6
                    model: win.tab === "runes" && win.store ? win.store.offered.list : []
                    delegate: Rectangle {
                        id: rune
                        required property var modelData
                        required property int index
                        /// The dearest of what was typed.
                        readonly property bool on: index === 0 && !!modelData.price && win.store.runeQuery.trim() !== ""
                        readonly property var cost: modelData.price ? win.store.money(modelData.price.divine) : null
                        width: runeList.width
                        height: Math.max(56, runeText.height + 16)
                        color: Theme.card()
                        border.color: on ? Theme.accent() : "transparent"
                        Rectangle {
                            id: runePicture
                            x: 9
                            anchors.verticalCenter: parent.verticalCenter
                            width: 42; height: 42
                            color: "#1b1a20"
                            border.color: "#2f2d36"
                            ItemPicture { anchors.centerIn: parent; store: win.pictures; url: win.store.icon(rune.modelData.name); box: 36 }
                        }
                        Column {
                            id: runeText
                            anchors.left: runePicture.right
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 290
                            spacing: 1
                            NoteText { width: parent.width; text: rune.modelData.name; font.pixelSize: 14; font.weight: Font.DemiBold; color: rune.on ? Theme.accentLight() : Theme.text() }
                            NoteText { width: parent.width; text: rune.modelData.kind + " · " + rune.modelData.lines.join("; "); maximumLineCount: 3; elide: Text.ElideRight }
                        }
                        Row {
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 12
                            Money { anchors.verticalCenter: parent.verticalCenter; visible: !!rune.cost; store: win.pictures; amount: rune.cost ? win.amount(rune.cost.amount) : ""; currency: rune.cost ? rune.cost.currency : ""; color: rune.on ? Theme.accentLight() : Theme.text(); size: 18 }
                            NoteText { anchors.verticalCenter: parent.verticalCenter; visible: !rune.cost; text: "no price"; color: Theme.dim() }
                            HeadText { anchors.verticalCenter: parent.verticalCenter; visible: rune.on; text: "TAKE THIS"; color: Theme.accent() }
                        }
                    }
                }
            }
            NoteText { width: parent.width; color: Theme.dim(); font.pixelSize: 10; text: !win.store ? "" : win.store.pricesOff ? "poe.ninja's prices are switched off in the settings." : win.store.pricesError !== "" ? "No prices: " + win.store.pricesError : "Prices from poe.ninja, asked at most every 30 minutes" }
        }
    }

    function amount(n) { return n >= 100 ? String(Math.round(n)) : n >= 10 ? String(Math.round(n * 10) / 10) : n >= 1 ? String(Math.round(n * 100) / 100) : String(Number(n.toPrecision(2))) }
    function gains(d) {
        if (!d || !store || !store.planner) return ""
        return store.planner.changes(d, 2).filter(function (x) { return x.up }).map(function (x) { return x.text }).join("\n")
    }
}
