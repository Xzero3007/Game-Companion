import QtQuick
import ".."
import "../theme.js" as Theme

// The planner's builds as tabs under its head: the person's own first. A
// click opens one; the square lays it over the open one in its colour (in
// the tree, and beside it under COMPARE).
Flow {
    id: tabs
    property var store: null
    signal picked(string file)
    /// Update the own build with what was copied; the build before again.
    property bool busy: false
    property var last: null
    signal updateAsked
    signal backAsked
    signal keepAsked
    /// The character's own page (kept with it), and what its last update
    /// from there did.
    property string page: ""
    property string note: ""
    property bool noteFailed: false
    signal pageAsked
    signal mineAsked(string file)
    /// "Make this my character" asks once more (MN, 2026-12-24: the mark
    /// must not move by a stray click).
    property string sure: ""
    spacing: 6
    Repeater {
        model: tabs.store ? tabs.store.tabs : []
        delegate: Rectangle {
            id: tab
            required property var modelData
            readonly property color tint: modelData.open ? "#fbe9a9" : modelData.tint ? modelData.tint : "#6a6772"
            width: Math.min(name.implicitWidth, 240) + (box.visible ? 26 : 0) + (own.visible ? own.width + 8 : 0) + (followed.visible ? followed.width + 8 : 0) + 24
            height: 30
            color: modelData.open ? Qt.rgba(1, 1, 1, 0.1) : area.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : Theme.card()
            border.color: modelData.open || modelData.tint ? tint : Theme.divider
            Rectangle { width: parent.width; height: 2; color: tab.tint; visible: tab.modelData.open || !!tab.modelData.tint }
            PressArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (!tab.modelData.open) tabs.picked(tab.modelData.file) }
            Accessible.role: Accessible.PageTab
            Accessible.name: modelData.name + (modelData.mine ? ", my character" : modelData.followed ? ", the build I follow" : "")
            Rectangle {
                id: box
                visible: !tab.modelData.open
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 16; height: 16
                color: "transparent"
                border.width: 2
                border.color: tab.modelData.tint ? tab.tint : boxArea.containsMouse ? Theme.text() : "#6a6772"
                Rectangle { visible: !!tab.modelData.tint; anchors.centerIn: parent; width: 8; height: 8; color: tab.tint }
                PressArea { id: boxArea; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tabs.store.toggle(tab.modelData.file) }
                Accessible.role: Accessible.CheckBox
                Accessible.checked: !!tab.modelData.tint
                Accessible.name: "Lay " + tab.modelData.name + " over the open build"
            }
            Row {
                x: 12 + (box.visible ? 24 : 0)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Rectangle {
                    id: own
                    visible: tab.modelData.mine
                    anchors.verticalCenter: parent.verticalCenter
                    width: ownText.implicitWidth + 10
                    height: 16
                    color: "#fbe9a9"
                    Text { id: ownText; anchors.centerIn: parent; text: "MY CHARACTER"; color: "#14110a"; font.family: Theme.display; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1 }
                }
                Rectangle {
                    id: followed
                    visible: !!tab.modelData.followed
                    anchors.verticalCenter: parent.verticalCenter
                    width: followedText.implicitWidth + 10
                    height: 16
                    color: "#c4a8f0"
                    Text { id: followedText; anchors.centerIn: parent; text: "FOLLOWING"; color: "#14110a"; font.family: Theme.display; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1 }
                }
                Text {
                    id: name
                    width: Math.min(implicitWidth, 240)
                    elide: Text.ElideRight
                    text: tab.modelData.name
                    color: tab.modelData.open ? Theme.text() : tab.modelData.tint ? tab.tint : Theme.textSoft()
                    font.family: Theme.body
                    font.pixelSize: 13
                    font.weight: tab.modelData.open ? Font.DemiBold : Font.Normal
                }
            }
        }
    }
    TextButton {
        readonly property string open: tabs.store ? tabs.store.open : ""
        readonly property bool asking: open !== "" && tabs.sure === open
        visible: !!tabs.store && open !== "" && open !== tabs.store.mine
        text: asking ? "Really make \u201c" + tabs.store.nameOf(open) + "\u201d my character?" : "Make this my character"
        height: 30; pixelSize: 11; pad: 10
        onClicked: {
            if (asking) { tabs.sure = ""; tabs.mineAsked(open) }
            else tabs.sure = open
        }
        onOpenChanged: tabs.sure = ""
    }
    TextButton {
        readonly property string own: tabs.store ? tabs.store.nameOf(tabs.store.mine) : ""
        visible: own !== ""
        text: tabs.busy ? "Reading…" : tabs.page !== "" ? "Update my character (opens its page to copy the code)" : "Update my character from the copied code"
        height: 30; pixelSize: 11; pad: 10
        onClicked: if (!tabs.busy) tabs.updateAsked()
        Accessible.name: tabs.page !== "" ? "Update " + own + ": open its page, copy its code there" : "Update " + own + " with the build you copied"
    }
    TextButton {
        visible: tabs.page !== "" && !!tabs.store && tabs.store.mine !== ""
        text: "Open its page ↗"
        height: 30; pixelSize: 11; pad: 10
        onClicked: tabs.pageAsked()
        Accessible.name: "Open the page of " + (tabs.store ? tabs.store.nameOf(tabs.store.mine) : "") + " in the browser"
    }
    Text {
        visible: tabs.note !== "" && !tabs.last && !tabs.doubt
        // Whole, on a row of its own when long (a long note was cut off,
        // MN 2026-12-27).
        height: Math.max(30, implicitHeight)
        width: Math.min(implicitWidth, tabs.width)
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.WordWrap
        text: tabs.note
        color: tabs.noteFailed ? Theme.red : Theme.textSoft()
        font.family: Theme.body
        font.pixelSize: 12
    }
    /// An update held back: it looks like another build.
    property var doubt: null
    signal anywayAsked
    signal dropAsked
    /// Waiting for a code copied on a build's page (FollowStore.awaiting).
    property bool waiting: false
    signal stopAsked
    /// A code was copied after a build's page was opened: { file, role, code, where }.
    property var offer: null
    signal offerTaken
    signal offerDropped
    TextButton {
        visible: tabs.waiting && !tabs.offer
        text: "Stop waiting"
        height: 30; pixelSize: 11; pad: 10
        onClicked: tabs.stopAsked()
    }
    Row {
        visible: !!tabs.offer && !tabs.doubt
        height: 30
        spacing: 8
        readonly property string who: tabs.offer && tabs.store ? "\u201c" + tabs.store.nameOf(tabs.offer.file) + "\u201d" + (tabs.offer.role === "mine" ? " (my character)" : tabs.offer.role === "follow" ? " (the build I follow)" : "") : ""
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Code copied: update " + parent.who + " with it?"
            color: Theme.text()
            font.family: Theme.body
            font.pixelSize: 13
        }
        TextButton { text: "Update"; height: 30; pixelSize: 11; pad: 10; onClicked: tabs.offerTaken(); Accessible.name: "Update " + parent.who + " with the copied code" }
        TextButton { text: "Not now"; height: 30; pixelSize: 11; pad: 10; onClicked: tabs.offerDropped() }
    }
    Row {
        visible: !!tabs.doubt
        height: 30
        spacing: 8
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: tabs.doubt ? "Not updated: that looks like another build (only " + tabs.doubt.same + "% of the points alike, level " + tabs.doubt.was + " → " + tabs.doubt.level + ")." : ""
            color: Theme.red
            font.family: Theme.body
            font.pixelSize: 13
        }
        TextButton { text: "Update anyway"; height: 30; pixelSize: 11; pad: 10; danger: true; onClicked: tabs.anywayAsked() }
        TextButton { text: "Leave it"; height: 30; pixelSize: 11; pad: 10; onClicked: tabs.dropAsked() }
    }
    // Just updated: said, with the way back (someone else's build copied).
    Row {
        visible: !!tabs.last
        height: 30
        spacing: 8
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: tabs.last ? "Updated: level " + (tabs.last.from > 0 && tabs.last.from !== tabs.last.to ? tabs.last.from + " → " : "") + tabs.last.to : ""
            color: "#7fdc9a"
            font.family: Theme.body
            font.pixelSize: 13
        }
        TextButton { text: "Put the old one back"; height: 30; pixelSize: 11; pad: 10; onClicked: tabs.backAsked() }
        TextButton { text: "×"; width: 26; height: 30; pad: 0; onClicked: tabs.keepAsked(); Accessible.name: "Keep the update" }
    }
}
