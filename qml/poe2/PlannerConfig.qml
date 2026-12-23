import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// The planner's CONFIG tab: what Path of Building assumes about the fight
// (its own Configuration tab; MN, 2026-12-12: the planner replaces Path of
// Building). The enemy (boss or not, its resistances), what is up in combat
// (charges, shocked, frozen, your buffs), each skill's own switches, and
// the campaign's quest rewards. Path of Building lists a setting only when
// the build has something it is about; this shows exactly those. A change
// counts at once (the numbers on the left follow), is kept with the build
// and goes back with Undo.
Item {
    id: page
    property var store: null
    readonly property var config: store ? store.config : null
    readonly property var sections: config ? config.sections : []
    readonly property var section: {
        const name = store ? store.configSection : ""
        for (let i = 0; i < sections.length; i++) if (sections[i].name === name) return sections[i]
        return null
    }
    readonly property var worth: store ? store.configWorth : null
    /// What a setting brings, in short ("+17.5% DPS"), "" for nothing.
    function brings(entry) {
        const d = worth && entry ? worth[entry.var] : null
        return d ? store.changes(d, 3) : []
    }
    /// Whether it is known to change nothing in this build.
    function idle(entry) { return !!worth && !!entry && entry.kind === "check" && worth[entry.var] !== undefined && brings(entry).length === 0 }
    readonly property var idleOnes: section && worth ? section.options.filter(function (o) { return page.idle(o) && !o.changed && !(o.advice && o.advice.says === "on" && o.value !== true) }) : []
    property bool showIdle: false
    onSectionChanged: if (!section) showIdle = false
    /// The open section in two columns of about the same length: those
    /// that change nothing in this build stand apart below.
    readonly property var columns: {
        let list = section ? section.options : []
        if (worth && idleOnes.length > 0) list = list.filter(function (o) { return idleOnes.indexOf(o) < 0 })
        // What to tick or untick first, then what only the person knows.
        const rank = function (o) { const a = o.advice; return !a ? 3 : a.says === "on" ? (o.value === true ? 2 : 0) : a.says === "off" ? (o.value === true ? 0 : 4) : 1 }
        if (list.some(function (o) { return !!o.advice })) list = list.map(function (o, i) { return { o: o, i: i } }).sort(function (a, b) { return rank(a.o) - rank(b.o) || a.i - b.i }).map(function (x) { return x.o })
        const half = Math.ceil(list.length / 2)
        return list.length > 7 ? [list.slice(0, half), list.slice(half)] : [list, []]
    }
    /// The settings whose choices are open, and those whose note shows
    /// (by name).
    property var open: ({})
    property var tips: ({})
    function toggle(name) {
        const o = Object.assign({}, open)
        if (o[name]) delete o[name]; else o[name] = true
        open = o
    }
    function toggleTip(name) {
        const o = Object.assign({}, tips)
        if (o[name]) delete o[name]; else o[name] = true
        tips = o
    }

    component Header: Text {
        color: Theme.text()
        font.family: Theme.display
        font.pixelSize: 11
        font.weight: Font.Bold
        font.letterSpacing: 2
        style: Theme.textStyle(); styleColor: Theme.shadow
    }
    component Note: Text {
        width: parent ? parent.width : 0
        wrapMode: Text.WordWrap
        color: Theme.muted()
        font.family: Theme.body
        font.pixelSize: 11
    }
    // A switch: its box in the accent while on.
    component Box: Rectangle {
        id: box
        property bool on: false
        signal clicked
        width: 18
        height: 18
        color: boxMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
        border.color: on ? Theme.accent() : "#6a6772"
        Rectangle { visible: box.on; anchors.centerIn: parent; width: 10; height: 10; color: Theme.accent() }
        MouseArea {
            id: boxMouse
            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: box.clicked()
        }
    }
    // One setting: its label (a click switches it, opens its choices or
    // goes to its field), "?" for its note, and its switch, number or choice.
    component Setting: Column {
        id: row
        property var entry: null
        property bool firstOfGroup: false
        readonly property bool isOpen: !!entry && !!page.open[entry.var]
        readonly property bool tipOpen: !!entry && !!page.tips[entry.var]
        readonly property bool hasTip: !!entry && entry.tip.length > 0 && entry.tip !== says
        /// In plain words what it asks: ours, else the first line of Path of Building's note.
        readonly property string says: !entry ? "" : entry.asks ? entry.asks : /[:,]$/.test(entry.tip.split("\n")[0]) ? entry.tip : entry.tip.split("\n")[0]
        readonly property var gains: page.brings(entry)
        spacing: 3
        Text {
            visible: row.firstOfGroup
            topPadding: 6
            text: row.entry && row.entry.group ? row.entry.group.toUpperCase() : ""
            color: Theme.muted()
            font.family: Theme.display
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 1.5
        }
        Item {
            width: parent.width
            height: Math.max(30, label.implicitHeight + 10)
            // From the question to its box, so the eye finds which belongs
            // to which (MN, 2026-12-23).
            Rectangle {
                anchors.bottom: parent.bottom
                x: 9
                width: parent.width - 9
                height: 1
                color: labelMouse.containsMouse ? Theme.accent() : "#5a5862"
            }
            Rectangle {
                // Changed from what Path of Building starts with.
                visible: !!row.entry && !!row.entry.changed
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: 12
                color: Theme.accent()
            }
            Text {
                id: label
                anchors.left: parent.left
                anchors.leftMargin: 9
                anchors.right: tipMark.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                wrapMode: Text.WordWrap
                text: row.entry ? row.entry.label : ""
                color: labelMouse.containsMouse ? Theme.text() : row.entry && row.entry.changed ? Theme.text() : Theme.textSoft()
                font.family: Theme.body
                font.pixelSize: 12
                MouseArea {
                    id: labelMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!row.entry) return
                        if (row.entry.kind === "check") page.store.setConfig(row.entry.var, row.entry.value !== true)
                        else if (row.entry.kind === "list") page.toggle(row.entry.var)
                        else numberIn.forceActiveFocus()
                    }
                }
            }
            Text {
                id: tipMark
                anchors.right: control.left
                anchors.rightMargin: row.hasTip ? 10 : 4
                anchors.verticalCenter: parent.verticalCenter
                visible: row.hasTip
                width: row.hasTip ? 14 : 0
                horizontalAlignment: Text.AlignHCenter
                text: "?"
                color: row.tipOpen ? Theme.accent() : (tipMouse.containsMouse ? Theme.text() : Theme.dim())
                font.family: Theme.display
                font.pixelSize: 12
                font.weight: Font.Bold
                MouseArea {
                    id: tipMouse
                    anchors.fill: parent
                    anchors.margins: -5
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.toggleTip(row.entry.var)
                }
                Accessible.role: Accessible.Button
                Accessible.name: "What " + (row.entry ? row.entry.label : "") + " means"
            }
            Item {
                id: control
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: row.entry && row.entry.kind === "check" ? 18 : row.entry && row.entry.kind === "number" ? 74 : Math.min(Math.ceil(choice.implicitWidth), Math.floor(parent.width * 0.5))
                height: 24
                Box {
                    visible: !!row.entry && row.entry.kind === "check"
                    anchors.verticalCenter: parent.verticalCenter
                    on: !!row.entry && row.entry.value === true
                    onClicked: page.store.setConfig(row.entry.var, !on)
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: row.entry ? row.entry.label : ""
                    Accessible.checked: on
                }
                Rectangle {
                    id: number
                    visible: !!row.entry && row.entry.kind === "number"
                    anchors.fill: parent
                    color: "transparent"
                    border.color: numberIn.activeFocus ? Theme.accent() : Theme.edge
                    // Set, not bound: typing would break a binding.
                    readonly property string shownValue: row.entry && row.entry.value !== undefined ? String(row.entry.value) : ""
                    /// What was sent last (Enter and the focus leaving both send).
                    property string sent: shownValue
                    onShownValueChanged: { numberIn.text = shownValue; sent = shownValue }
                    onVisibleChanged: if (!visible) numberIn.focus = false
                    function send() {
                        if (!row.entry || numberIn.text === sent) return
                        sent = numberIn.text
                        const text = numberIn.text.replace(",", ".")
                        if (text === "") page.store.setConfig(row.entry.var, undefined)
                        else if (!isNaN(Number(text))) page.store.setConfig(row.entry.var, Number(text))
                        else numberIn.text = shownValue
                    }
                    TextInput {
                        id: numberIn
                        anchors.fill: parent
                        anchors.leftMargin: 7
                        anchors.rightMargin: 7
                        verticalAlignment: TextInput.AlignVCenter
                        horizontalAlignment: TextInput.AlignRight
                        color: Theme.text()
                        selectionColor: Theme.accent()
                        selectedTextColor: "#0c0c0f"
                        font.family: Theme.body
                        font.pixelSize: 12
                        maximumLength: 8
                        clip: true
                        selectByMouse: true
                        Component.onCompleted: text = number.shownValue
                        onAccepted: { number.send(); focus = false }
                        onActiveFocusChanged: if (!activeFocus) number.send()
                        Text {
                            // What Path of Building takes while the field is empty.
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: numberIn.text.length === 0
                            text: row.entry && row.entry.usual !== undefined ? String(row.entry.usual) : "0"
                            color: Theme.dim()
                            font: numberIn.font
                        }
                        Accessible.name: row.entry ? row.entry.label : ""
                    }
                }
                Chip {
                    id: choice
                    visible: !!row.entry && row.entry.kind === "list"
                    anchors.right: parent.right
                    width: control.width
                    clip: true
                    text: row.entry && row.entry.kind === "list" ? (row.entry.choices[row.entry.value - 1] || "") : ""
                    on: row.isOpen
                    onClicked: page.toggle(row.entry.var)
                    Accessible.name: (row.entry ? row.entry.label : "") + ": " + text
                }
            }
        }
        // What the planner found in the build about it (src/pob_judge.lua).
        Row {
            id: advice
            readonly property var a: row.entry && row.entry.advice ? row.entry.advice : null
            readonly property bool set: !!row.entry && row.entry.value === true
            /// Set the way it advises, or not at all.
            readonly property bool fits: !!a && (a.says === "you" || (a.says === "on") === set)
            visible: !!a
            x: 9
            spacing: 8
            Rectangle {
                width: adviceText.implicitWidth + 14
                height: 19
                color: "transparent"
                border.width: 1
                border.color: adviceText.color
                Text {
                    id: adviceText
                    anchors.centerIn: parent
                    text: !advice.a ? "" : advice.a.says === "you" ? "YOUR CALL" : advice.a.says === "on" ? (advice.set ? "RIGHT: LEAVE IT ON" : "TICK IT") : advice.set ? "BETTER OFF" : "LEAVE IT OFF"
                    color: !advice.a ? Theme.dim() : advice.a.says === "you" ? "#f2c46b" : !advice.fits && advice.set ? "#ff6b5e" : advice.a.says === "on" ? "#7fdc9a" : Theme.muted()
                    font.family: Theme.display
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.letterSpacing: 1
                }
            }
            Text {
                width: row.width - 18 - adviceText.implicitWidth - 24
                wrapMode: Text.WordWrap
                text: advice.a ? advice.a.why : ""
                color: Theme.textSoft()
                font.family: Theme.body
                font.pixelSize: 12
            }
        }
        Text {
            visible: row.says.length > 0
            x: 9
            width: parent.width - 100
            wrapMode: Text.WordWrap
            text: row.says
            color: Theme.dim()
            font.family: Theme.body
            font.pixelSize: 11
        }
        Flow {
            x: 9
            width: parent.width - 100
            spacing: 8
            visible: row.gains.length > 0
            Text { text: row.entry && row.entry.value === true ? "Gives you now:" : "Would give you:"; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 11 }
            Repeater {
                model: row.gains
                delegate: Text {
                    required property var modelData
                    text: modelData.text
                    color: modelData.up ? "#7fdc9a" : "#ff8a7d"
                    font.family: Theme.body
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
            }
        }
        Text {
            visible: !!row.entry && !!row.entry.note
            x: 9
            width: parent.width - 9
            wrapMode: Text.WordWrap
            text: row.entry && row.entry.note ? row.entry.note : ""
            color: "#8888ff"
            font.family: Theme.body
            font.pixelSize: 11
        }
        Flow {
            visible: row.isOpen && !!row.entry && row.entry.kind === "list"
            x: 9
            width: parent.width - 9
            spacing: 5
            Repeater {
                model: row.isOpen && row.entry && row.entry.kind === "list" ? row.entry.choices : []
                delegate: Chip {
                    required property string modelData
                    required property int index
                    width: Math.min(Math.ceil(implicitWidth), row.width - 9)
                    clip: true
                    text: modelData
                    on: row.entry.value === index + 1
                    onClicked: { page.store.setConfig(row.entry.var, index + 1); page.toggle(row.entry.var) }
                }
            }
        }
        Text {
            visible: row.tipOpen && row.hasTip
            x: 9
            width: parent.width - 9
            wrapMode: Text.WordWrap
            text: row.entry ? row.entry.tip : ""
            color: Theme.muted()
            font.family: Theme.body
            font.pixelSize: 11
            bottomPadding: 3
        }
    }

    // The sections.
    Item {
        id: left
        x: 12
        width: 210
        height: parent.height
        Column {
            width: parent.width - 12
            spacing: 6
            Item { width: parent.width; height: 26; Header { anchors.bottom: parent.bottom; text: "THE FIGHT" } }
            Note {
                text: "Your numbers depend on what goes on in a fight, and the planner cannot see your fights. Tick here what is true most of the time. This changes only the planner's numbers on the left, never your game."
            }
            Item { width: 1; height: 4 }
            Repeater {
                model: page.sections
                delegate: Rectangle {
                    id: pick
                    required property var modelData
                    readonly property bool current: !!page.section && page.section.name === modelData.name
                    width: parent.width
                    height: 30
                    color: current ? Theme.tint(0.1) : (pickMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : Theme.card())
                    border.color: current ? Theme.accent() : Theme.divider
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: pick.modelData.name.toUpperCase()
                        color: pick.current ? Theme.accent() : (pickMouse.containsMouse ? Theme.text() : Theme.muted())
                        font.family: Theme.display
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        font.letterSpacing: 1.2
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: pick.modelData.changed > 0 ? pick.modelData.changed + " set" : String(pick.modelData.options.length)
                        color: pick.modelData.changed > 0 ? Theme.accentLight() : Theme.dim()
                        font.family: Theme.body
                        font.pixelSize: 11
                    }
                    MouseArea {
                        id: pickMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (page.store) { page.store.configSection = pick.modelData.name; list.contentY = 0 }
                    }
                    Accessible.role: Accessible.PageTab
                    Accessible.name: modelData.name
                }
            }
            Item { width: 1; height: 4 }
            Note {
                visible: !!page.config
                text: "A coloured bar at the left: not the usual setting, mostly because it came with your build. Not sure? Leave it as it is. \"Recently\" always means the last 4 seconds."
            }
        }
        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.divider }
    }

    // The open section's settings.
    Flickable {
        id: list
        anchors.left: left.right
        anchors.leftMargin: 14
        anchors.right: parent.right
        anchors.rightMargin: 12
        height: parent.height
        contentHeight: body.implicitHeight + 14
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: body
            width: list.width - 8
            spacing: 6
            Item {
                width: parent.width
                height: 26
                Header {
                    anchors.bottom: parent.bottom
                    text: page.section ? page.section.name.toUpperCase() : !page.store || !page.store.build ? "NO BUILD" : "READING THE SETTINGS…"
                }
                TextButton {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    visible: !!page.section && page.section.changed > 0
                    text: "Back to the defaults"
                    height: 22; pixelSize: 10; pad: 8
                    onClicked: page.store.resetConfig(page.section.name)
                }
            }
            Row {
                visible: !!page.store && page.store.advised.length > 0
                spacing: 10
                TextButton {
                    text: page.store ? "Tick the " + (page.store.advised.length === 1 ? "one" : page.store.advised.length) + " I recommend" : ""
                    height: 26; pixelSize: 11; pad: 10
                    onClicked: page.store.followAdvice()
                }
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Read from your build and what you said under MY BUILD. Undo takes it back."; color: Theme.muted(); font.family: Theme.body; font.pixelSize: 12 }
            }
            Note {
                visible: !!page.section && page.section.name === "Quest Rewards"
                text: "The campaign's rewards your character has. Switch off what you have not done yet; pick what you chose where the game gave a choice."
            }
            Note {
                visible: !!page.section && page.section.name === "Enemy Stats"
                text: "An empty field takes Path of Building's own value for that enemy (shown grey)."
            }
            Row {
                width: parent.width
                spacing: 28
                Repeater {
                    model: page.columns
                    delegate: Column {
                        id: side
                        required property var modelData
                        required property int index
                        width: (body.width - 28) / 2
                        spacing: 8
                        Repeater {
                            model: side.modelData
                            delegate: Setting {
                                required property var modelData
                                required property int index
                                width: side.width
                                entry: modelData
                                firstOfGroup: !!modelData.group && (index === 0 || side.modelData[index - 1].group !== modelData.group)
                            }
                        }
                    }
                }
            }
            TextButton {
                visible: page.idleOnes.length > 0
                text: (page.showIdle ? "Hide " : "Show ") + page.idleOnes.length + " that change nothing in your build"
                height: 24; pixelSize: 11; pad: 9
                onClicked: page.showIdle = !page.showIdle
            }
            Repeater {
                model: page.showIdle ? page.idleOnes : []
                delegate: Setting {
                    required property var modelData
                    width: (body.width - 28) / 2
                    entry: modelData
                    opacity: 0.6
                }
            }
            Note {
                visible: !!page.store && page.store.configWorthBusy
                text: "Working out what each one brings you…"
                color: Theme.textSoft()
            }
            Note {
                topPadding: 6
                text: "Every setting and its effect are Path of Building Community's (MIT), computed on this computer."
            }
        }
    }
    WheelScroll { anchors.fill: list; flick: list; step: 90 }
    Rectangle {
        // Shows that the list goes on, and where it is.
        readonly property real over: list.contentHeight - list.height
        visible: over > 1
        x: list.x + list.width + 4
        y: over > 0 ? (list.height - height) * Math.max(0, Math.min(1, list.contentY / over)) : 0
        width: 2
        height: list.contentHeight > 0 ? Math.max(24, list.height * list.height / list.contentHeight) : 0
        color: Qt.rgba(1, 1, 1, 0.2)
    }
}
