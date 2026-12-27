import QtQuick
import GameCompanion
import ".."
import "../theme.js" as Theme

// The planner's BUILDS tab: find a build on the sites and take it over,
// and follow one with your own character (MN, 2026-12-23). The third page,
// your own builds, is the planner window's list.
Item {
    id: view
    property var store: null
    property var follow: null
    /// "Show on the tree".
    signal treeWanted
    readonly property var found: follow ? follow.found : null
    readonly property var f: follow ? follow.follow : null
    readonly property var ahead: follow ? follow.ahead : null

    component Step: Item {
        id: step
        property string icon: "forward"
        property bool on: true
        property string label: ""
        property string text: ""
        property string button: ""
        signal clicked
        width: parent ? parent.width : 0
        height: Math.max(34, stepText.height + 12)
        HudIcon { y: 9; name: step.icon; size: 15; color: step.on ? Theme.accent() : Theme.dim() }
        NoteText { x: 26; y: 8; font.pixelSize: 13; font.weight: Font.DemiBold; color: step.on ? Theme.text() : Theme.muted(); text: step.label }
        NoteText { id: stepText; x: 124; y: 8; width: parent.width - 124 - (gotIt.visible ? gotIt.width + 10 : 0); font.pixelSize: 13; color: step.on ? Theme.textSoft() : Theme.muted(); text: step.text }
        Chip { id: gotIt; visible: step.button !== ""; anchors.right: parent.right; y: 5; text: step.button; onClicked: step.clicked() }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
    }

    WheelScroll { flick: flick }
    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: page.height + 12
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: page
            width: Math.min(flick.width - 12, 720)
            spacing: 12

            // ------------------------------------------------------ Find
            Column {
                width: parent.width
                spacing: 6
                visible: !!view.follow && view.follow.page === "find"
                NoteText { width: parent.width; bottomPadding: 4; font.pixelSize: 13; text: "Look through the sites themselves, in your browser. What you copy or save there comes in here." }
                Repeater {
                    model: view.follow ? view.follow.sites : []
                    delegate: Rectangle {
                        id: site
                        required property var modelData
                        width: page.width
                        height: siteText.height + 20
                        color: Theme.card()
                        Column {
                            id: siteText
                            x: 12
                            y: 10
                            width: parent.width - 130
                            NoteText { font.pixelSize: 15; font.weight: Font.Bold; color: Theme.text(); text: site.modelData.name }
                            NoteText { width: parent.width; font.pixelSize: 13; text: site.modelData.what }
                            NoteText { width: parent.width; color: Theme.muted(); text: site.modelData.how }
                        }
                        TextButton { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: "Open ↗"; height: 32; onClicked: Poe2Files.openSite(site.modelData.url) }
                    }
                }
                Row {
                    topPadding: 8
                    spacing: 8
                    TextButton { text: view.follow && view.follow.busy ? "Reading…" : "Take what I copied"; height: 32; onClicked: if (!view.follow.busy) view.follow.takeCopied(nativeWindow) }
                    TextButton { text: "Build file"; height: 32; onClicked: Poe2Files.pick("build") }
                }
                NoteText { width: parent.width; color: Theme.muted(); text: "A copied link from poe.ninja, Maxroll or pobb.in is opened once to read the build. Nothing about you is sent." }
                NoteText { width: parent.width; visible: text !== ""; color: Theme.red; text: view.follow ? view.follow.error : "" }
                Rectangle {
                    visible: !!view.found
                    width: parent.width
                    height: foundColumn.height + 24
                    color: Theme.tint(0.08)
                    border.color: Theme.accent()
                    Column {
                        id: foundColumn
                        x: 12
                        y: 12
                        width: parent.width - 24
                        spacing: 6
                        HeadText { text: "JUST TAKEN OVER"; color: Theme.accent() }
                        NoteText { width: parent.width; font.pixelSize: 17; font.weight: Font.Bold; color: Theme.text(); text: view.follow ? view.follow.foundName : "" }
                        NoteText { width: parent.width; font.pixelSize: 13; text: !view.found ? "" : (view.found.plan.ascendancy || view.found.plan.class) + " · level " + view.found.plan.level + " · " + view.found.points + " passive points · " + view.found.plan.skills.length + (view.found.plan.skills.length === 1 ? " skill · " : " skills · ") + view.found.plan.gear.length + (view.found.plan.gear.length === 1 ? " item" : " items") }
                        Row {
                            spacing: 14
                            NumberText { color: Theme.accentLight(); text: view.found && view.store ? view.store.brief_(view.found.dps) + " DPS" : "" }
                            NumberText { color: Theme.accentLight(); text: view.found && view.store ? view.store.brief_(view.found.ehp) + " EHP" : "" }
                            NoteText { anchors.verticalCenter: parent.verticalCenter; color: Theme.muted(); text: "computed by the planner" }
                        }
                        NoteText {
                            width: parent.width
                            visible: !!view.follow && view.follow.renewable.length > 0
                            topPadding: 4
                            font.pixelSize: 13
                            text: "Is it the newer state of a build you have? Update puts it in that build's place: same name, your answers, locks and settings stay. Your character stays your character."
                        }
                        Flow {
                            width: parent.width
                            topPadding: 4
                            spacing: 8
                            Repeater {
                                model: view.follow ? view.follow.renewable.slice(0, 3) : []
                                delegate: TextButton {
                                    required property var modelData
                                    readonly property string shortName: modelData.name.length > 26 ? modelData.name.slice(0, 25) + "…" : modelData.name
                                    text: modelData.file === view.follow.mine ? "Update my character (" + shortName + ")" : "Update \u201c" + shortName + "\u201d"
                                    height: 32
                                    onClicked: view.follow.renew(modelData.file)
                                }
                            }
                            TextButton {
                                visible: !!view.follow && view.follow.followRenewable
                                text: "Update the build I follow"
                                height: 32
                                onClicked: view.follow.renewFollow()
                            }
                            TextButton { text: "Follow this build"; height: 32; onClicked: view.follow.startFollowing() }
                            TextButton { text: "Add as a new build"; height: 32; onClicked: view.follow.onlyLook() }
                        }
                    }
                }
            }

            // ---------------------------------------------------- Follow
            Column {
                width: parent.width
                spacing: 12
                visible: !!view.follow && view.follow.page === "follow"
                NoteText { visible: !view.f; width: parent.width; font.pixelSize: 13; text: "You follow no build yet. Find one, take it over and press \"Follow this build\": from then on you see here what to take next, and the price check and roadmap know it too." }
                TextButton { visible: !view.f; text: "Find a build"; height: 32; onClicked: view.follow.page = "find" }
                Column {
                    visible: !!view.f
                    width: parent.width
                    NoteText { width: parent.width; font.pixelSize: 18; font.weight: Font.Bold; color: Theme.text(); text: view.f ? view.f.name : "" }
                    NoteText { width: parent.width; color: Theme.muted(); text: view.f ? "from " + view.f.from + " · you are level " + view.follow.level : "" }
                }
                // No own character yet.
                Column {
                    width: parent.width
                    spacing: 8
                    visible: !!view.f && view.follow.needsOwn
                    NoteText { width: parent.width; font.pixelSize: 13; text: "Now your own character: start it here (level " + (view.follow ? view.follow.level : 1) + "), or open it under My builds. It is measured against the build you follow." }
                    TextButton { text: "Start my character"; height: 32; onClicked: view.follow.startOwn() }
                }
                NoteText { visible: !!view.ahead && view.ahead.other === true; width: parent.width; color: Theme.red; text: view.ahead && view.f ? "Your open build is a " + view.ahead.class + ", the one you follow is a " + view.f.plan.class + ". Open your own character under My builds." : "" }
                Column {
                    width: parent.width
                    spacing: 12
                    visible: !!view.ahead && view.ahead.build && !view.ahead.other && !view.follow.needsOwn
                    Row {
                        width: parent.width
                        spacing: 12
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - there.width - 12
                            height: 6
                            color: Theme.trackDark
                            Rectangle { width: parent.width * (view.follow ? view.follow.percent : 0) / 100; height: parent.height; color: Theme.accent() }
                        }
                        NumberText { id: there; color: Theme.accentLight(); text: (view.follow ? view.follow.percent : 0) + "% there" }
                    }
                    Column {
                        width: parent.width
                        HeadText { bottomPadding: 2; text: "YOUR NEXT STEPS"; color: Theme.accent() }
                        Step {
                            label: "Level"
                            visible: !!view.ahead && view.follow.level > view.ahead.level
                            text: view.ahead ? "You are level " + view.follow.level + ", the planner still says " + view.ahead.level + "." : ""
                            button: "Set it"
                            onClicked: view.store.setLevel(view.follow.level)
                        }
                        Step {
                            label: "Passives"
                            on: !!view.ahead && view.ahead.free > 0 && view.ahead.next.length > 0
                            icon: !!view.ahead && view.ahead.left === 0 ? "check" : on ? "forward" : "minus"
                            text: !view.ahead ? "" : view.ahead.left === 0 ? "All taken." + (view.ahead.ascLeft > 0 ? " Ascendancy: " + view.ahead.ascLeft + " still to take." : "")
                                : view.ahead.free > 0 ? view.ahead.free + (view.ahead.free === 1 ? " point" : " points") + " free, on the way to " + view.follow.names(view.ahead.next, 2) + ": marked on the tree."
                                : "No free point now. Next: " + view.follow.names(view.ahead.next, 2) + "."
                            button: on ? "Took them" : ""
                            onClicked: view.follow.tookPoints()
                        }
                        Repeater {
                            model: view.ahead && view.ahead.skills ? view.ahead.skills.slice(0, 6) : []
                            delegate: Step {
                                required property var modelData
                                label: modelData.support ? "Support" : "Skill"
                                on: modelData.now
                                icon: modelData.now ? "forward" : "minus"
                                text: (modelData.support ? modelData.skill + " still needs " + modelData.name : "Get " + modelData.name) + (modelData.now ? "" : ", from level " + modelData.need)
                                button: modelData.now ? "Got it" : ""
                                onClicked: view.follow.gotGem(modelData)
                            }
                        }
                        Repeater {
                            model: view.ahead && view.ahead.gear ? view.ahead.gear : []
                            delegate: Step {
                                required property var modelData
                                label: modelData.label
                                on: false
                                icon: modelData.same ? "check" : "minus"
                                text: modelData.name + (modelData.base && modelData.base !== modelData.name ? " (" + modelData.base + ")" : "") + (modelData.same ? "" : modelData.have ? ", you wear " + modelData.have : "")
                            }
                        }
                    }
                }
                Column {
                    width: parent.width
                    visible: !!view.f
                    HeadText { bottomPadding: 2; text: "WHAT THIS CHANGES" }
                    Step { label: "Price check"; icon: "price"; text: "Names what this build wears in the slot of the item you copied." }
                    Step { label: "Roadmap"; icon: "map"; text: "Names your next point or gem." }
                    Step { label: "Look"; icon: "eye"; text: "Path of Exile 2's windows take on the picture and colour of " + (view.follow ? view.follow.ascendancy || "your class" : "") + ". Off under Settings, Plugins." }
                }
                // The followed build's own page (MN, 2026-12-24).
                Column {
                    visible: !!view.f
                    width: parent.width
                    spacing: 6
                    readonly property string page: view.f && view.follow ? view.follow.pageOf(view.f.file) : ""
                    Row {
                        spacing: 8
                        TextButton {
                            visible: parent.parent.page !== ""
                            text: view.follow && view.follow.awaiting && view.f && view.follow.awaiting.file === view.f.file ? "Waiting for the copied code…" : "Update from its page"
                            height: 32
                            onClicked: view.follow.openToUpdate(nativeWindow, view.f.file)
                        }
                        TextButton { visible: parent.parent.page !== ""; text: "Open its page ↗"; height: 32; onClicked: view.follow.openPage(view.f.file) }
                        TextButton {
                            text: parent.parent.page !== "" ? "Change page" : "Link its page (copy the address first)"
                            height: 32
                            onClicked: { const why = view.follow.linkPage(nativeWindow, view.f.file); if (why) view.follow.say(why, true) }
                        }
                    }
                    NoteText { width: parent.width; visible: text !== ""; color: view.follow && view.follow.updateFailed ? Theme.red : Theme.textSoft(); text: view.follow ? view.follow.updateNote : "" }
                }
                Row {
                    visible: !!view.f
                    spacing: 8
                    TextButton { text: "Show on the tree"; height: 32; onClicked: view.treeWanted() }
                    TextButton { text: "Stop following"; height: 32; danger: true; onClicked: view.follow.setFollow(null) }
                }
            }
        }
    }
}
