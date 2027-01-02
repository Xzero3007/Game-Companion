import QtQuick
import ".."
import "../theme.js" as Theme
import "guidekit.js" as GK

// The GUIDE (MN, 2027-01-02: "wirklich alles bebildert"): every system of
// Path of Exile 2, crafting too. On the left a search and the groups, on the
// right the start page with a tile for each page, or the chosen page. A
// video plays in Game Companion's YouTube window. Nothing animates.
Panel {
    id: win
    closesLocked: true
    focus: true
    Keys.onEscapePressed: closeClicked()
    panelId: "poe2-guide"
    title: "Guide"
    tag: "PoE 2"
    width: 980
    minWidth: 860
    maxWidth: 1400
    stretchy: true
    minGrow: -260
    maxGrow: 800
    pinnable: false

    property var store: null
    /// The price store: its kit knows the items' pictures.
    property var pictures: null
    property var icons: ({})
    /// PoE 2's windows that are switched off: no button leads there.
    property var off: []
    property bool asked: false
    readonly property string topic: store ? store.topic : ""
    readonly property var page: topic ? GK.topic(topic) : null
    readonly property var found: store ? GK.search(store.query) : []
    readonly property bool searching: !!store && store.query.trim().length > 0
    readonly property real tall: Math.max(300, 640 + win.grow)
    /// The open group on the left.
    property string group: GK.groupOf(topic)
    onTopicChanged: { group = GK.groupOf(topic); flick.contentY = 0 }

    signal play(string id, string title, string channel, int start)
    signal openWindow(string id)
    function go(where) { if (where.indexOf("win:") === 0) openWindow(where.slice(4)); else store.go(where) }

    function load() {
        if (asked || !pictures || !store || !store.shown) return
        asked = true
        pictures.kit("icons", [GK.names()]).then(function (m) { if (m) win.icons = m }, function () { win.asked = false })
    }
    onPicturesChanged: load()
    Component.onCompleted: load()
    Connections { target: win.store; function onShownChanged() { win.load() } }

    Item {
        width: parent.width
        height: win.tall

        // Search, and the groups with their pages.
        Column {
            id: side
            width: 234
            spacing: 8
            FindField {
                id: find
                width: parent.width
                placeholder: "Find anything"
                text: win.store ? win.store.query : ""
                onEdited: (t) => win.store.query = t
                onAccepted: if (win.found.length > 0) win.store.go(win.found[0].id)
            }
            Item {
                width: parent.width
                height: win.tall - find.height - 8
                clip: true
                WheelScroll { flick: navFlick; step: 90 }
                Flickable {
                    id: navFlick
                    anchors.fill: parent
                    contentHeight: nav.height
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: nav
                        width: parent.width
                        // What the search found.
                        NoteText { visible: win.searching; width: parent.width; bottomPadding: 6; color: Theme.muted(); text: win.found.length === 0 ? "Nothing found. Try one word of it." : win.found.length === 1 ? "1 page" : win.found.length + " pages" }
                        Repeater {
                            model: win.searching ? win.found : []
                            delegate: Rectangle {
                                id: hit
                                required property var modelData
                                readonly property bool on: win.topic === modelData.id
                                width: nav.width
                                height: hitText.implicitHeight + 14
                                color: on ? Theme.tint(0.1) : hitMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
                                Rectangle { width: 2; height: parent.height; color: Theme.accent(); visible: hit.on }
                                Column {
                                    id: hitText
                                    x: 10; y: 7
                                    width: parent.width - 16
                                    NoteText { width: parent.width; color: hit.on ? Theme.accent() : Theme.text(); font.pixelSize: 13; font.weight: Font.DemiBold; text: hit.modelData.title }
                                    NoteText { width: parent.width; maximumLineCount: 2; elide: Text.ElideRight; color: Theme.muted(); text: hit.modelData.line }
                                }
                                PressArea { id: hitMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.store.go(hit.modelData.id) }
                            }
                        }
                        Repeater {
                            model: win.searching ? [] : [{ id: "", title: "Start page", topics: [] }].concat(GK.GROUPS)
                            delegate: Column {
                                id: part
                                required property var modelData
                                readonly property bool open: modelData.id !== "" && win.group === modelData.id
                                readonly property bool here: modelData.id === "" ? win.topic === "" : open && win.topic !== ""
                                width: nav.width
                                Rectangle {
                                    width: parent.width
                                    height: 36
                                    color: partMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
                                    HeadText { x: 10; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 14; color: part.here ? Theme.accent() : Theme.text(); text: part.modelData.title.toUpperCase() }
                                    HudIcon { visible: part.modelData.id !== ""; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; name: part.open ? "up" : "chevron"; size: 12; color: Theme.dim() }
                                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                                    PressArea { id: partMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (part.modelData.id === "") win.store.go(""); else win.group = part.open ? "" : part.modelData.id }
                                    Accessible.role: Accessible.Button
                                    Accessible.name: part.modelData.title
                                }
                                Repeater {
                                    model: part.open ? part.modelData.topics : []
                                    delegate: Rectangle {
                                        id: entry
                                        required property var modelData
                                        readonly property bool on: win.topic === modelData.id
                                        width: nav.width
                                        height: Math.max(32, entryText.implicitHeight + 12)
                                        color: on ? Theme.tint(0.1) : entryMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
                                        Rectangle { width: 2; height: parent.height; color: Theme.accent(); visible: entry.on }
                                        GuidePicture { x: 10; anchors.verticalCenter: parent.verticalCenter; box: 22; name: entry.modelData.pic; store: win.pictures; icons: win.icons }
                                        NoteText { id: entryText; x: 40; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - 6; font.pixelSize: 13; color: entry.on ? Theme.accent() : Theme.textSoft(); text: entry.modelData.title }
                                        PressArea { id: entryMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.store.go(entry.modelData.id) }
                                        Accessible.role: Accessible.Button
                                        Accessible.name: entry.modelData.title
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        Rectangle { x: side.width + 12; width: 1; height: parent.height; color: Theme.divider }

        // The page.
        Item {
            id: frame
            x: side.width + 26
            width: parent.width - x
            height: parent.height
            clip: true
            WheelScroll { flick: flick }
            Flickable {
                id: flick
                anchors.fill: parent
                contentHeight: content.height + 20
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                // GC_DEMO=guide=simulacrum+600
                Timer { running: !!win.store && !!win.store.asked && !!win.store.asked[2]; interval: 400; onTriggered: flick.contentY = Number(win.store.asked[2]) }
                Column {
                    id: content
                    width: frame.width - 14
                    spacing: 10

                    // The start page: a tile for every page.
                    Repeater {
                        model: win.page || !win.store || !win.store.shown ? [] : GK.GROUPS
                        delegate: Column {
                            id: shelf
                            required property var modelData
                            required property int index
                            width: content.width
                            spacing: 8
                            Row {
                                topPadding: shelf.index > 0 ? 10 : 0
                                spacing: 10
                                HeadText { id: shelfName; color: Theme.accent(); font.pixelSize: 17; text: shelf.modelData.title.toUpperCase() }
                                NoteText { anchors.baseline: shelfName.baseline; color: Theme.muted(); text: shelf.modelData.about }
                            }
                            Flow {
                                width: parent.width
                                spacing: 6
                                Repeater {
                                    model: shelf.modelData.topics
                                    delegate: Rectangle {
                                        id: tile
                                        required property var modelData
                                        readonly property int across: Math.max(3, Math.floor(content.width / 112))
                                        width: Math.floor((content.width - 6 * (across - 1)) / across)
                                        height: 112
                                        color: tileMouse.containsMouse ? Theme.tint(0.12) : Qt.rgba(1, 1, 1, 0.045)
                                        border.color: tileMouse.containsMouse ? Theme.accent() : Theme.divider
                                        GuidePicture { anchors.horizontalCenter: parent.horizontalCenter; y: 12; box: 50; name: tile.modelData.pic; store: win.pictures; icons: win.icons }
                                        Item {
                                            y: 64
                                            width: parent.width
                                            height: 44
                                            NoteText { anchors.centerIn: parent; width: parent.width - 10; horizontalAlignment: Text.AlignHCenter; maximumLineCount: 3; elide: Text.ElideRight; color: Theme.text(); font.pixelSize: 12; lineHeight: 0.95; text: tile.modelData.title }
                                        }
                                        PressArea { id: tileMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.store.go(tile.modelData.id) }
                                        Accessible.role: Accessible.Button
                                        Accessible.name: tile.modelData.title
                                    }
                                }
                            }
                        }
                    }

                    // The chosen page.
                    Row {
                        visible: win.page !== null
                        spacing: 16
                        GuidePicture { id: pagePic; box: 64; name: win.page ? win.page.pic : ""; store: win.pictures; icons: win.icons }
                        Column {
                            width: content.width - (pagePic.has ? 80 : 0)
                            spacing: 4
                            HeadText { width: parent.width; wrapMode: Text.WordWrap; color: Theme.text(); font.pixelSize: 24; text: win.page ? win.page.title.toUpperCase() : "" }
                            NoteText { width: parent.width; visible: text !== ""; color: Theme.text(); font.pixelSize: 15; text: win.page ? win.page.lead : "" }
                        }
                    }
                    Repeater {
                        model: win.page && win.store.shown ? win.page.blocks : []
                        delegate: GuideBlock {
                            required property var modelData
                            width: content.width
                            data_: modelData
                            off: win.off
                            store: win.pictures
                            icons: win.icons
                            onGo: (where) => win.go(where)
                            onPlay: (id, title, channel, start) => win.play(id, title, channel, start)
                        }
                    }
                    // Back, and the pages beside this one.
                    Row {
                        visible: win.page !== null
                        topPadding: 10
                        spacing: 8
                        readonly property var next: GK.beside(win.topic, 1)
                        TextButton { visible: !!win.store && win.store.before.length > 0; height: 32; text: "\u2190 Back"; onClicked: win.store.back() }
                        TextButton { visible: win.topic !== ""; height: 32; text: "Start page"; onClicked: win.store.go("") }
                        TextButton { visible: parent.next !== null; height: 32; text: parent.next ? "Next: " + parent.next.title + " \u2192" : ""; onClicked: win.store.go(parent.next.id) }
                    }
                    NoteText { width: parent.width; topPadding: 6; color: Theme.dim(); font.pixelSize: 11; text: "Facts: the game's own texts (poe2db.tw), Maxroll's guides, the patch notes; crafting also the Fextralife wiki and Path of Building Community (MIT). Pictures: Grinding Gear Games. Videos play in the YouTube window here." }
                }
            }
        }
    }
}
