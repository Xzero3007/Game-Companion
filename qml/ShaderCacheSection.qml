import QtQuick
import GameCompanion
import "theme.js" as Theme

// SHADER CACHE in a Steam game's LAUNCH tab (MN, 2026-12-30): how much the
// game's shader caches take, when the game was last updated and when they
// were last emptied here, and two buttons: "Clear game shaders" (only the
// game's own store) and "Clear all shader caches" (the game's, Steam's and
// vkd3d's). Asked first, locked while the game runs, a bar while it works,
// then a line that says whether it worked. Reads once when shown and after
// a clear; the bar follows Games.shaderProgress (no animation).
Column {
    id: section
    required property var game

    /// Games.shaderCache's answer (null while it loads).
    property var info: null
    /// The kinds the asked or running clear empties ([] = none asked).
    property var asked: []
    property bool clearing: false
    /// How far the running clear is (0 to 1).
    property real progress: 0
    property string result: ""
    property bool failed: false

    /// Opened from the game's CLEAR SHADERS badge: scrolled here.
    property bool jump: false
    /// After a clear: back to the list, or start the game.
    /// PROTON_LOCAL_SHADER_CACHE=1 (the LAUNCH tab knows): "" not offered
    /// (no such suggestion for this game's Proton), "offer", "pending" (in
    /// the options field, not saved yet), "on" (saved).
    property string separate: ""
    /// Asks the LAUNCH tab to put PROTON_LOCAL_SHADER_CACHE=1 into its field.
    signal separateClicked
    signal backToGames
    signal playClicked

    readonly property var allKinds: ["game", "steam", "translation"]
    function bytesOf(kinds) {
        return info ? info.items.filter((i) => kinds.indexOf(i.kind) >= 0).reduce((sum, i) => sum + i.bytes, 0) : 0
    }
    function countOf(kinds) {
        return info ? info.items.filter((i) => kinds.indexOf(i.kind) >= 0).length : 0
    }
    readonly property real gameBytes: bytesOf(["game"])
    readonly property real allBytes: bytesOf(allKinds)
    /// The game keeps a store of its own we know (Path of Exile 1 and 2).
    readonly property bool hasOwn: info !== null && info.ownStore === true
    readonly property bool asking: asked.length > 0 && !clearing
    readonly property bool running: Games.running === game.id
    readonly property string busy: {
        const why = running ? "Close the game first" : (info ? info.busy : "")
        return why === "Close the game first" ? "Close " + game.name + " first" : why
    }
    readonly property bool updatedSince: info !== null && info.updated > 0 && info.cleared > 0 && info.updated > info.cleared

    visible: info !== null && info.supported === true
    width: parent ? parent.width : 0
    spacing: 6

    Requests { id: req }
    Connections {
        target: Games
        enabled: section.clearing
        function onShaderProgress(part) { section.progress = part }
    }

    function load() {
        req.ask(Games.shaderCache(game.id), (a) => section.info = a)
    }
    Component.onCompleted: load()
    // What appears below the buttons (the question, the bar, the result)
    // is the last of the tab: scrolled into view when it appears.
    // (After the Column has laid itself out again: a moment later.)
    onAskingChanged: revealTimer.restart()
    onClearingChanged: revealTimer.restart()
    onResultChanged: revealTimer.restart()
    // (The options above change height once checked: again a bit later.)
    onSeparateChanged: { revealTimer.restart(); revealLater.restart() }
    Timer { id: revealLater; interval: 600; onTriggered: section.reveal() }
    Timer { id: revealTimer; interval: 50; onTriggered: section.reveal() }
    function reveal() {
        let f = parent
        while (f && f.contentHeight === undefined) f = f.parent
        if (!f || !f.contentItem) return
        const bottom = mapToItem(f.contentItem, 0, height).y
        if (bottom > f.contentY + f.height) f.contentY = Math.min(bottom - f.height, Math.max(0, f.contentHeight - f.height))
    }
    onRunningChanged: if (!running) load()
    // The parts above fill in one after another as their answers come: it
    // keeps coming into view for the first two seconds.
    Timer {
        property int left: 14
        interval: 150
        repeat: true
        running: section.jump && left > 0
        onTriggered: { left -= 1; section.reveal() }
    }

    function size(n) {
        if (n >= 1073741824) return (n / 1073741824).toFixed(1) + " GB"
        if (n >= 1048576) return Math.round(n / 1048576) + " MB"
        if (n >= 1024) return Math.round(n / 1024) + " KB"
        return n > 0 ? n + " bytes" : "nothing"
    }
    function day(seconds) {
        return seconds > 0 ? new Date(seconds * 1000).toLocaleDateString(Qt.locale(), Locale.ShortFormat) : ""
    }
    /// Screenshots: shows a state without clearing anything.
    function demo(state) {
        if (state === "ask") asked = ["game"]
        else if (state === "sep") separateClicked()
        else if (state === "run") { asked = allKinds; clearing = true; progress = 0.42 }
        else if (state === "done") { failed = false; result = "Done: 1.6 GB cleared. The game builds its shaders again, so it may stutter more at first." }
        else if (state === "fail") { failed = true; result = "Cleared 1.2 GB, but 1 place could not be removed: ~/.local/share/Steam/steamapps/shadercache/2694490: Permission denied (os error 13)" }
    }
    function ask(kinds) {
        result = ""
        asked = kinds
    }
    function clear() {
        clearing = true
        progress = 0
        result = ""
        const kinds = asked
        const started = Date.now()
        req.ask(Games.clearShaderCache(game.id, JSON.stringify(kinds)), (a) => {
            // The bar shows at least a moment, so a quick clear is seen.
            doneTimer.answer = a
            doneTimer.interval = Math.max(1, 700 - (Date.now() - started))
            doneTimer.start()
        })
    }
    Timer {
        id: doneTimer
        property var answer: null
        onTriggered: {
            const a = answer
            section.progress = 1
            section.clearing = false
            section.asked = []
            if (!a) {
                section.failed = true
                section.result = "No answer: nothing was cleared."
            } else if (a.error !== "") {
                section.failed = true
                section.result = "Not cleared: " + a.error + "."
            } else if (a.failed.length > 0) {
                section.failed = true
                section.result = "Cleared " + section.size(a.freed) + ", but " + a.failed.length + (a.failed.length === 1 ? " place" : " places") + " could not be removed: " + a.failed[0]
            } else {
                section.failed = false
                section.result = "Done: " + section.size(a.freed) + " cleared. The game builds its shaders again, so it may stutter more at first."
            }
            section.load()
        }
    }

    Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.07) }
    Item { width: 1; height: 6 }
    Text { style: Theme.textStyle(); styleColor: Theme.shadow
        text: "SHADER CACHE"
        color: Theme.muted()
        font.family: Theme.display
        font.pixelSize: 12
        font.weight: Font.Bold
        font.letterSpacing: 1.5
    }
    Column {
        width: parent.width
        spacing: 2
        Text { style: Theme.textStyle(); styleColor: Theme.shadow
            width: parent.width
            wrapMode: Text.WordWrap
            text: {
                if (!section.info) return ""
                if (section.countOf(section.allKinds) === 0) return "No shader cache on disk."
                let line = section.size(section.allBytes) + " on disk"
                if (section.hasOwn) line += ", of it " + section.size(section.gameBytes) + " the game's own"
                return line
            }
            color: Theme.text()
            font.family: Theme.body
            font.pixelSize: 13
        }
        Text { style: Theme.textStyle(); styleColor: Theme.shadow
            width: parent.width
            wrapMode: Text.WordWrap
            visible: text.length > 0
            text: {
                if (!section.info) return ""
                const parts = []
                if (section.info.updated > 0) parts.push("Game updated " + section.day(section.info.updated))
                parts.push(section.info.cleared > 0 ? "cleared " + section.day(section.info.cleared) : "never cleared here")
                return parts.join(", ")
            }
            color: Theme.textSoft()
            font.family: Theme.body
            font.pixelSize: 12
        }
        Row {
            visible: section.updatedSince
            spacing: 6
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 6; height: 6; color: Theme.accent() }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow
                text: "Updated since the last clear"
                color: Theme.accentLight()
                font.family: Theme.body
                font.pixelSize: 12
            }
        }
    }
    // NVIDIA's own shaders for this game (MN, 2026-12-30): in the cache all
    // games share, unless the game keeps its own (Steam's pre-caching or
    // PROTON_LOCAL_SHADER_CACHE=1); only its own is cleared above.
    Text { style: Theme.textStyle(); styleColor: Theme.shadow
        width: parent.width
        wrapMode: Text.WordWrap
        visible: text.length > 0
        text: {
            if (!section.info) return ""
            if (section.info.ownDriverCache || section.separate === "on")
                return "The graphics driver keeps this game's shaders apart, in Steam's cache: \"Clear all shader caches\" clears them too."
            if (!(section.info.shared > 0)) return ""
            return "The graphics driver keeps this game's finished shaders in NVIDIA's cache that all games share ("
                + section.size(section.info.shared) + "). The buttons leave it alone."
        }
        color: Theme.textSoft()
        font.family: Theme.body
        font.pixelSize: 12
    }
    Row {
        visible: section.info !== null && !section.info.ownDriverCache && (section.separate === "offer" || section.separate === "pending")
        width: parent.width
        spacing: 10
        TextButton {
            id: separateButton
            visible: section.separate === "offer"
            height: 32
            text: "Keep this game's shaders separate"
            onClicked: section.separateClicked()
        }
        Text { style: Theme.textStyle(); styleColor: Theme.shadow
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - (separateButton.visible ? separateButton.width + 10 : 0)
            wrapMode: Text.WordWrap
            text: section.separate === "pending"
                ? "PROTON_LOCAL_SHADER_CACHE=1 is in the launch options above: press SAVE. The next start builds the shaders once."
                : "Adds PROTON_LOCAL_SHADER_CACHE=1: a cache of its own in Steam's folder, which the buttons can clear."
            color: section.separate === "pending" ? Theme.accentLight() : Theme.textSoft()
            font.family: Theme.body
            font.pixelSize: 12
        }
    }
    // CLEAR SHADERS in the Games tab after an update stays until a clear
    // (MN, 2026-12-30: on for PoE 2, switchable for any game).
    Item {
        id: hintCheck
        property bool checked: Games.shaderHint(section.game.id)
        width: parent.width
        height: 26
        Rectangle {
            id: hintBox
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            color: hintCheck.checked ? Theme.accent() : "transparent"
            border.color: hintCheck.checked ? Theme.accent() : Theme.track
            HudIcon {
                anchors.centerIn: parent
                visible: hintCheck.checked
                name: "check"
                size: 13
                lineWidth: 2.4
                color: "#121116"
            }
        }
        Text { style: Theme.textStyle(); styleColor: Theme.shadow
            anchors.left: hintBox.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: "After an update, show CLEAR SHADERS in Games until the shaders are cleared"
            color: Theme.textSoft()
            font.family: Theme.body
            font.pixelSize: 12
        }
        PressArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                hintCheck.checked = !hintCheck.checked
                Games.setShaderHint(section.game.id, hintCheck.checked)
            }
        }
        Accessible.role: Accessible.CheckBox
        Accessible.name: "Show CLEAR SHADERS after an update until cleared"
        Accessible.checked: checked
    }
    Item { width: 1; height: 2 }
    // The two buttons.
    Flow {
        visible: !section.asking && !section.clearing
        width: parent.width
        spacing: 8
        TextButton {
            visible: section.hasOwn
            height: 32
            enabled: section.busy === "" && section.countOf(["game"]) > 0
            opacity: enabled ? 1 : 0.5
            text: "Clear game shaders · " + section.size(section.gameBytes)
            onClicked: section.ask(["game"])
        }
        TextButton {
            height: 32
            enabled: section.busy === "" && section.countOf(section.allKinds) > 0
            opacity: enabled ? 1 : 0.5
            text: "Clear all shader caches · " + section.size(section.allBytes)
            onClicked: section.ask(section.allKinds)
        }
    }
    // Why they are locked.
    Text { style: Theme.textStyle(); styleColor: Theme.shadow
        visible: section.busy !== "" && !section.asking && !section.clearing
        width: parent.width
        wrapMode: Text.WordWrap
        text: section.busy + "."
        color: Theme.textSoft()
        font.family: Theme.body
        font.pixelSize: 12
    }
    // Asked first.
    Column {
        visible: section.asking
        width: parent.width
        spacing: 8
        Text { style: Theme.textStyle(); styleColor: Theme.shadow
            width: parent.width
            wrapMode: Text.WordWrap
            text: {
                const own = section.asked.length === 1
                return "Remove " + section.size(section.bytesOf(section.asked)) + (own ? " of the game's own shaders" : " of shader cache (the game's, Steam's and vkd3d's)")
                    + "? Settings and saves stay. The game builds its shaders again, so it may stutter more at first."
            }
            color: Theme.text()
            font.family: Theme.body
            font.pixelSize: 12
        }
        Row {
            spacing: 8
            TextButton {
                text: "Clear"
                danger: true
                enabled: section.busy === ""
                opacity: enabled ? 1 : 0.5
                onClicked: section.clear()
            }
            TextButton { text: "Keep"; onClicked: section.asked = [] }
        }
    }
    // While it works: a bar that runs only now.
    Column {
        visible: section.clearing
        width: parent.width
        spacing: 6
        Text { style: Theme.textStyle(); styleColor: Theme.shadow
            text: (section.asked.length === 1 ? "Clearing the game's shaders… " : "Clearing all shader caches… ") + Math.round(section.progress * 100) + " %"
            color: Theme.text()
            font.family: Theme.body
            font.pixelSize: 12
        }
        Rectangle {
            id: track
            width: parent.width
            height: 4
            color: Qt.rgba(1, 1, 1, 0.08)
            Rectangle {
                width: track.width * section.progress
                height: parent.height
                color: Theme.accent()
            }
        }
    }
    // Whether it worked: framed gold, or red when something failed.
    Rectangle {
        visible: section.result.length > 0 && !section.clearing
        width: parent.width
        height: resultText.implicitHeight + 16
        color: "#121116"
        border.width: 1
        border.color: section.failed ? Theme.red : Theme.accent()
        Text { style: Theme.textStyle(); styleColor: Theme.shadow
            id: resultText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            wrapMode: Text.WordWrap
            text: section.result
            color: section.failed ? Theme.red : Theme.text()
            font.family: Theme.body
            font.pixelSize: 12
        }
    }
    // The way on: the list of games again, or straight into the game.
    Row {
        visible: section.result.length > 0 && !section.clearing && !section.asking
        topPadding: 4
        spacing: 8
        TextButton { visible: !section.failed && !section.running; text: "Play"; onClicked: section.playClicked() }
        TextButton { text: "Back to games"; onClicked: section.backToGames() }
    }
}
