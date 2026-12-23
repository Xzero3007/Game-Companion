import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// The campaign roadmap's window (MN, 2026-12-23): act by act what gives
// something for good, the areas in order with what waits in each, and the
// build's resistances against what the act takes off. Nothing animates.
Panel {
    id: win
    closesLocked: true
    focus: true
    Keys.onEscapePressed: closeClicked()
    panelId: "poe2-roadmap"
    title: "Roadmap"
    tag: "PoE 2"
    width: 800
    minWidth: 660
    maxWidth: 1200
    stretchy: true
    minGrow: -120
    maxGrow: 500
    pinnable: false

    property var store: null
    /// The followed build's store (its next step), or null.
    property var follow: null
    readonly property var n: store ? store.now : null
    readonly property bool hereNow: !!store && store.act === store.hereAct
    readonly property int pageHeight: Math.max(260, 460 + win.grow)

    Column {
        width: parent.width
        spacing: 12
        WindowTabs {
            tabs: [["1", "Act 1"], ["2", "Act 2"], ["3", "Act 3"], ["4", "Act 4"], ["5", "Act 5"], ["6", "Act 6"]]
            current: win.store ? String(win.store.act) : "1"
            onPicked: (id) => { win.store.pickedAct = Number(id) === win.store.hereAct ? 0 : Number(id) }
        }
        NoteText { width: parent.width; visible: text !== ""; text: win.store ? win.store.error : ""; color: Theme.red }
        Row {
            width: parent.width
            spacing: 26
            // What to do, the act's resistances, what there is for good.
            Item {
                width: (parent.width - 26) * 0.54
                height: win.pageHeight
                clip: true
                WheelScroll { flick: leftFlick }
                Flickable {
                    id: leftFlick
                    anchors.fill: parent
                    contentHeight: todo.height
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: todo
                        width: parent.width
                        spacing: 9
                        HeadText { visible: win.hereNow; text: win.n && win.n.passed ? "YOU PASSED THIS" : "DO THIS NOW"; color: Theme.accent() }
                        NumberText { visible: win.hereNow; width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 22; text: win.n ? win.n.title : "" }
                        NoteText {
                            width: parent.width
                            visible: win.hereNow && text !== ""
                            font.pixelSize: 13
                            text: !win.n ? "" : win.n.then ? "Then: " + win.n.then.title + ", in " + win.n.then.zone + "." : win.n.task ? "In " + win.n.zone + "." + (win.n.gives ? " For good: " + win.n.gives : "") : ""
                        }
                        Row {
                            spacing: 8
                            visible: win.hereNow
                            TextButton { visible: !!win.n && !!win.n.task; text: "Done, next"; height: 30; onClicked: win.store.next() }
                            NoteText { anchors.verticalCenter: parent.verticalCenter; visible: !!win.store && win.store.state.level > 0; text: win.store ? "Level " + win.store.state.level + (win.store.pace ? ", " + win.store.pace : "") : "" }
                        }
                        NoteText { visible: text !== ""; width: parent.width; font.pixelSize: 13; color: Theme.accentLight(); text: win.follow && win.follow.hint ? "Your build: " + win.follow.hint : "" }
                        NoteText { visible: !!win.store && !win.store.here && !win.store.demoOn; width: parent.width; color: Theme.muted(); text: "The game's log names the area you are in: enter one and the roadmap follows. It never reads chat." }

                        HeadText { topPadding: 6; text: "RESISTANCES FOR ACT " + (win.store ? win.store.act : 1) }
                        NoteText {
                            width: parent.width
                            text: {
                                const a = win.store ? win.store.act : 1
                                const p = (a - 1) * 10
                                return (p > 0 ? "By now the campaign has taken " + p + "% off fire, cold and lightning. " : "Act 1 takes nothing off. ") + (win.store && win.store.resistances.length ? "Yours, from the planner:" : "Load your build in the planner to see yours here.")
                            }
                        }
                        Column {
                            width: parent.width
                            Repeater {
                                model: win.store ? win.store.resistances : []
                                delegate: Item {
                                    id: res
                                    required property var modelData
                                    width: todo.width
                                    height: 28
                                    NoteText { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 13; text: res.modelData.name }
                                    NoteText { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 70; color: Theme.muted(); text: res.modelData.fine ? "fine" : "too low" }
                                    NumberText { anchors.right: parent.right; anchors.rightMargin: 86; anchors.verticalCenter: parent.verticalCenter; text: res.modelData.value + "%"; color: res.modelData.fine ? Theme.accentLight() : Theme.red }
                                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                                }
                            }
                        }

                        HeadText { topPadding: 6; text: "FOR GOOD IN THIS ACT" }
                        Column {
                            width: parent.width
                            Repeater {
                                model: win.store ? win.store.tasks : []
                                delegate: Item {
                                    id: task
                                    required property var modelData
                                    width: todo.width
                                    height: taskText.height + 12
                                    Rectangle {
                                        id: box
                                        y: 8
                                        width: 14; height: 14
                                        color: "transparent"
                                        border.color: task.modelData.done ? Theme.accent() : Theme.muted()
                                        HudIcon { anchors.centerIn: parent; visible: task.modelData.done; name: "check"; size: 12; lineWidth: 3; color: Theme.accent() }
                                    }
                                    Column {
                                        id: taskText
                                        x: 24
                                        y: 6
                                        width: parent.width - 24
                                        NoteText { width: parent.width; color: task.modelData.done ? Theme.muted() : Theme.text(); text: task.modelData.what + " (" + task.modelData.zone + ")" }
                                        NoteText { width: parent.width; visible: task.modelData.gives !== ""; color: task.modelData.done ? Theme.dim() : Theme.accentLight(); text: task.modelData.gives }
                                    }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.store.tick(task.modelData.id, !task.modelData.done) }
                                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                                    Accessible.role: Accessible.CheckBox
                                    Accessible.name: modelData.what
                                    Accessible.checked: modelData.done
                                }
                            }
                        }
                    }
                }
            }
            // The areas in order.
            Item {
                width: (parent.width - 26) * 0.46
                height: win.pageHeight
                clip: true
                WheelScroll { flick: zoneFlick }
                Flickable {
                    id: zoneFlick
                    anchors.fill: parent
                    contentHeight: zoneColumn.height
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: zoneColumn
                        width: parent.width
                        HeadText { bottomPadding: 6; text: "AREAS" }
                        Repeater {
                            model: win.store ? win.store.zones : []
                            delegate: Item {
                                id: zone
                                required property var modelData
                                readonly property bool here: modelData.state === "here"
                                width: zoneColumn.width
                                height: 27
                                HudIcon { anchors.verticalCenter: parent.verticalCenter; name: zone.modelData.state === "done" ? "check" : zone.here ? "forward" : "minus"; size: 13; color: zone.modelData.state === "ahead" ? Theme.dim() : Theme.accent() }
                                NoteText {
                                    x: 22
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 22 - 52 - word.width - 8
                                    wrapMode: Text.NoWrap
                                    elide: Text.ElideRight
                                    font.pixelSize: 13
                                    font.weight: zone.here ? Font.DemiBold : Font.Normal
                                    color: zone.here ? Theme.accent() : zone.modelData.state === "done" ? Theme.muted() : Theme.textSoft()
                                    text: zone.modelData.n + (zone.modelData.side ? "  (side)" : "")
                                }
                                NoteText {
                                    id: word
                                    anchors.right: parent.right
                                    anchors.rightMargin: 52
                                    anchors.verticalCenter: parent.verticalCenter
                                    wrapMode: Text.NoWrap
                                    text: zone.modelData.word
                                    color: zone.modelData.open ? (zone.modelData.state === "done" ? Theme.red : Theme.accentLight()) : Theme.dim()
                                    font.strikeout: zone.modelData.all > 0 && !zone.modelData.open
                                }
                                NoteText { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; color: Theme.muted(); text: "Lv " + zone.modelData.l }
                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                            }
                        }
                        NoteText { width: parent.width; topPadding: 8; color: Theme.dim(); font.pixelSize: 11; text: "Red: you went on without it. Side areas need no visit." }
                    }
                }
            }
        }
        Item {
            width: parent.width
            height: 26
            Row {
                spacing: 8
                Chip { text: "Strip over the game"; on: !!win.store && win.store.strip; onClicked: win.store.setStrip(!win.store.strip) }
                Chip { text: win.sure ? "Sure? Everything is unticked" : "New character"; onClicked: { if (win.sure) { win.store.startOver(); win.sure = false } else win.sure = true } }
            }
            NoteText { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 10; color: Theme.dim(); text: "Data: poe2db.tw and Path of Building" }
        }
    }
    property bool sure: false
    onVisibleChanged: sure = false
}
