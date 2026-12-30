import QtQuick
import GameCompanion
import "theme.js" as Theme

// A line under the bar after PLAY (MN, 2026-12-30: a launcher works in the
// background first, and nothing showed that the app had done something):
// Steam was asked, waiting for the game, it runs, or it did not come.
// Shown with the hub or without, never takes clicks. Its timers run only
// while a start is under way.
Rectangle {
    id: note
    property string text: ""
    property bool bad: false
    readonly property bool shown: text.length > 0
    /// The start being followed.
    property string gameId: ""
    property string gameName: ""
    property string launcherName: ""
    property bool updating: false

    width: row.implicitWidth + 28
    height: 32
    color: Theme.panel(0.95)
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: note.bad ? Theme.red : Theme.accent() }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 10
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; color: note.bad ? Theme.red : Theme.accent() }
        Text { style: Theme.textStyle(); styleColor: Theme.shadow
            text: note.text
            color: Theme.text()
            font.family: Theme.body
            font.pixelSize: 13
        }
    }
    Accessible.role: Accessible.StaticText
    Accessible.name: text

    function say(line, forMs, isBad) {
        text = line
        bad = isBad === true
        if (forMs > 0) { away.interval = forMs; away.restart() } else away.stop()
    }
    function launched(id, name, launcher, what) {
        soon.stop()
        late.stop()
        gameId = ""
        launcherName = launcher === "steam" ? "Steam" : launcher === "lutris" ? "Lutris" : launcher === "heroic" ? "Heroic" : ""
        gameName = name
        updating = what === "update"
        if (what === "failed") { say(name + " could not be started.", 8000, true); return }
        if (what === "install") { say("Opening the install of " + name + (launcherName ? " in " + launcherName : "") + "…", 6000); return }
        say(launcherName ? "Asking " + launcherName + " to start " + name + "…" : "Starting " + name + "…", 0)
        if (Games.starting !== id) { away.interval = 5000; away.restart(); return }
        gameId = id
        soon.restart()
        late.restart()
    }
    Timer {
        id: soon
        interval: 3000
        onTriggered: note.say(note.updating ? "Steam loads the update first, then " + note.gameName + " starts…" : "Waiting for " + note.gameName + " to appear…", 0)
    }
    // Two minutes without the game: said, and PLAY is back.
    Timer {
        id: late
        interval: 120000
        onTriggered: {
            const line = note.updating ? "Steam is still loading the update for " + note.gameName + "."
                : note.gameName + " has not started yet." + (note.launcherName ? " Look for a " + note.launcherName + " window." : "")
            note.gameId = ""
            note.say(line, 15000)
            Games.stopWaiting()
        }
    }
    Timer { id: away; onTriggered: note.text = "" }
    Connections {
        target: Games
        function onLaunching(id, name, launcher, what) { note.launched(id, name, launcher, what) }
        function onStarted(id) {
            if (note.gameId !== id) return
            note.gameId = ""
            soon.stop()
            late.stop()
            note.say(note.gameName + " is running.", 5000)
        }
        // Stopped by a click on STARTING.
        function onStartingChanged() {
            if (Games.starting === "" && note.gameId !== "" && Games.running !== note.gameId) {
                note.gameId = ""
                soon.stop()
                late.stop()
                note.text = ""
            }
        }
    }
}
