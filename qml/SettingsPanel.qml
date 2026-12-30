import QtQuick
import GameCompanion
import "theme.js" as Theme
import "plugins.js" as Plugins
import "gamekeys.js" as GameKeys
import "aion2/timekit.js" as TK
import "playerkeys.js" as PK
import "poe2"

// Settings: how solid the panels are, the shortcuts, and what this is.
Panel {
    id: settings
    panelId: "settings"
    title: "Settings"
    width: 540

    property string tab: nativeWindow.demo.indexOf("display") >= 0 ? "display"
        : nativeWindow.demo.indexOf("timers") >= 0 || nativeWindow.demo.indexOf("poe2prefs") >= 0 ? "plugins"
        : nativeWindow.demo.indexOf("sponsor") >= 0 || nativeWindow.demo.indexOf("jellyfin") >= 0 || nativeWindow.demo.indexOf("hwdec") >= 0
        || nativeWindow.demo.indexOf("ytsettings") >= 0 || nativeWindow.demo.indexOf("tvsync") >= 0 ? "streams" : "general"
    property var keys: JSON.parse(Companion.shortcuts)
    /// What the game keys do in each game (gamekeys.js).
    readonly property var gameKeys: { try { return JSON.parse(Companion.gameKeys) } catch (e) { return {} } }
    readonly property var layouts: JSON.parse(Companion.layouts)
    /// The layout being renamed ("" for none).
    property string renaming: ""
    property string layoutMessage: ""
    /// The layout whose games are being picked ("" for none).
    property string pickingGames: ""
    /// Every game a layout can be tied to: [{id, name, layout}].
    readonly property var layoutGames: JSON.parse(Games.layoutGames)
    /// What a layout can load for: the desktop (no game), then the games.
    readonly property var layoutTargets: [{ id: "desktop", name: "Desktop", layout: Companion.desktopLayout }].concat(layoutGames)
    minWidth: 400
    /// The Map panel: the overlay map's settings are kept in its own.
    property var mapSource: null
    /// The Schedule's store (its settings fold out under Event Timers).
    property var timerStore: null
    property var priceStore: null
    function keyOf(id) {
        for (const k of keys) if (k.id === id) return k.key
        return ""
    }
    /// Room for the pages: 520 px plus what the corner added (it pulls
    /// both ways now; MN, 2026-11-18: the panel reached the screen's bottom,
    /// couldn't be pushed up and the corner only made it wider), wherever it
    /// stands (Panel.bodyRoom). Longer pages scroll inside.
    stretchy: true
    minGrow: -320
    maxGrow: 1200
    bodyBase: 520 + tabRow.height + 25
    readonly property real room: Math.max(200, bodyRoom - tabRow.height - 25)
    onTabChanged: scroller.contentY = 0
    signal saveLayoutRequested(string name)
    signal hdrTestRequested
    signal loadLayoutRequested(string name)
    Component.onCompleted: {
        for (const t of ["display", "layouts", "streams-settings", "shortcuts", "about", "plugins"]) if (nativeWindow.demo.indexOf(t) >= 0) tab = t.replace("-settings", "")
        if (nativeWindow.demo.indexOf("startmenu") >= 0) startChoice.open = true
        if (nativeWindow.demo.indexOf("appsettings") >= 0) tab = "apps"
    }
    // GC_DEMO=settings,ytsettings,mysearches: scrolled to the Trending searches;
    // settings,shortcuts,ringparts: to what the ring holds.
    Timer {
        running: nativeWindow.demo.indexOf("mysearches") >= 0 || nativeWindow.demo.indexOf("ringparts") >= 0
        interval: 300
        onTriggered: scroller.contentY = Math.max(0, scroller.contentHeight - scroller.height)
    }

    ChoiceList {
        id: keyChoices
        parent: settings
        anchors.fill: parent
    }

    Column {
        width: parent.width
        spacing: 12

        // Eight tabs: closer together, and onto a second line if still too wide.
        Flow {
            id: tabRow
            width: parent.width
            spacing: 8
            Tab { name: "general"; label: "General" }
            Tab { name: "plugins"; label: "Plugins" }
            Tab { name: "display"; label: "Display" }
            Tab { name: "layouts"; label: "Layouts" }
            Tab { name: "streams"; label: "Streams" }
            Tab { name: "apps"; label: "Apps" }
            Tab { name: "shortcuts"; label: "Shortcuts" }
            Tab { name: "about"; label: "About" }
        }
        Rectangle { width: parent.width; height: 1; color: Theme.divider; anchors.topMargin: -12 }

        // The pages scroll when they are taller than the room below the
        // panel's place on the screen (Apps grew past it, MN 0.8.29).
        Item {
            width: parent.width
            height: scroller.height
            Flickable {
                id: scroller
                width: parent.width
                height: Math.min(pages.height, settings.room)
                contentHeight: pages.height
                clip: scrolls
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                readonly property bool scrolls: pages.height > height + 1
                Column {
                    id: pages
                    width: scroller.width - (scroller.scrolls ? 12 : 0)
                    spacing: 12

                // Plugins: grouped by package (global, then one per game), each
                // plugin on or off and with its button in the bar or not.
                Column {
                    id: pluginsPage
                    visible: settings.tab === "plugins"
                    width: parent.width
                    spacing: 10
                    readonly property var all: JSON.parse(Companion.plugins)
                    property string packageId: nativeWindow.demo.indexOf("pluginsglobal") >= 0 ? "global" : nativeWindow.demo.indexOf("poe2prefs") >= 0 ? "poe2" : "aion2"
                    readonly property var pack: Plugins.packages.filter((p) => p.id === packageId)[0]

                    Row {
                        spacing: 16
                        Repeater {
                            model: Plugins.packages
                            delegate: Item {
                                required property var modelData
                                readonly property bool chosen: pluginsPage.packageId === modelData.id
                                readonly property bool loaded: modelData.id === "aion2" && Aion2.active
                                width: packRow.implicitWidth
                                height: 26
                                Row {
                                    id: packRow
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 7
                                        height: 7
                                        color: !modelData.game ? Theme.muted() : parent.parent.loaded ? Theme.purple : "transparent"
                                        border.color: modelData.game ? Theme.purple : Theme.muted()
                                    }
                                    Text { style: Theme.textStyle(); styleColor: Theme.shadow
                                        text: modelData.name.toUpperCase()
                                        color: parent.parent.chosen ? Theme.accent() : (packMouse.containsMouse ? Theme.text() : Theme.dim())
                                        font.family: Theme.display
                                        font.pixelSize: 12
                                        font.weight: Font.Bold
                                        font.letterSpacing: 1.5
                                    }
                                }
                                Rectangle { visible: parent.chosen; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.accent() }
                                PressArea {
                                    id: packMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: pluginsPage.packageId = modelData.id
                                }
                                Accessible.role: Accessible.PageTab
                                Accessible.name: modelData.name
                            }
                        }
                    }

                    Hint {
                        text: pluginsPage.pack.about
                            + (pluginsPage.pack.id === "aion2" ? (Aion2.active ? " Running now: loaded." : " Not running: nothing loaded.") : "")
                    }
                    OnOff {
                        visible: pluginsPage.pack.game
                        width: parent.width
                        text: "Load with the game"
                        on: Plugins.loads(pluginsPage.all, pluginsPage.pack.id)
                        onToggled: Companion.setPackage(pluginsPage.pack.id, !Plugins.loads(pluginsPage.all, pluginsPage.pack.id))
                    }
                    OnOff {
                        visible: pluginsPage.pack.id === "poe2"
                        width: parent.width
                        text: "Class look: your ascendancy's colour and picture while the game runs"
                        readonly property bool chosen: { try { return JSON.parse(Poe2.prefs).classLook !== false } catch (e) { return true } }
                        on: chosen
                        onToggled: Poe2.setPref("classLook", JSON.stringify(!chosen))
                    }
                    Text { visible: pluginsPage.pack.id === "poe2"; text: "Passive tree in the planner"; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 13; style: Theme.textStyle(); styleColor: Theme.shadow }
                    TreeLook { visible: pluginsPage.pack.id === "poe2"; width: Math.min(parent.width, 420) }
                    Hint {
                        visible: pluginsPage.pack.plugins.length === 0
                        text: "No plugins in this package yet."
                    }

                    Repeater {
                        model: pluginsPage.pack.plugins
                        delegate: Item {
                            id: plugRow
                            required property var modelData
                            readonly property var p: modelData
                            readonly property var c: Plugins.choice(pluginsPage.all, p.id)
                            readonly property bool usable: !pluginsPage.pack.game || Plugins.loads(pluginsPage.all, pluginsPage.pack.id)
                            width: pluginsPage.width
                            readonly property real headHeight: Math.max(48, plugText.implicitHeight + 16)
                            // The Map's overlay map: its settings fold out under it.
                            readonly property bool hasOverlay: p.id === "aion2.map" && !!settings.mapSource
                            // The Event Timers' sources and alerts fold out the same way.
                            readonly property bool hasTimers: p.id === "aion2.timers" && !!settings.timerStore
                            // The PoE 2 price check's choices (as in its window's ⚙).
                            readonly property bool hasPrice: p.id === "poe2.price" && !!settings.priceStore
                            property bool expanded: (hasOverlay && nativeWindow.demo.indexOf("overlay") >= 0)
                                || (hasTimers && nativeWindow.demo.indexOf("timers") >= 0)
                                || (hasPrice && nativeWindow.demo.indexOf("poe2prefs") >= 0)
                            height: headHeight + (expanded ? overlayBox.height + 12 : 0)
                            opacity: (p.fixed || c.on) && usable ? 1 : 0.55
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.05) }
                            Rectangle {
                                y: 8
                                width: 30
                                height: 30
                                color: pluginsPage.pack.game ? Qt.rgba(155 / 255, 107 / 255, 232 / 255, 0.25) : Qt.rgba(1, 1, 1, 0.08)
                                Text { style: Theme.textStyle(); styleColor: Theme.shadow
                                    anchors.centerIn: parent
                                    text: plugRow.p.short
                                    color: pluginsPage.pack.game ? "#e6dbfa" : Theme.textSoft()
                                    font.family: Theme.display
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                }
                            }
                            Column {
                                id: plugText
                                x: 42
                                y: 8
                                width: parent.width - 42 - controls.width - 10
                                spacing: 2
                                Row {
                                    spacing: 8
                                    Text { style: Theme.textStyle(); styleColor: Theme.shadow
                                        text: plugRow.p.name
                                        color: Theme.text()
                                        font.family: Theme.body
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }
                                    Rectangle {
                                        visible: !plugRow.p.built
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: comingText.implicitWidth + 10
                                        height: 16
                                        color: "transparent"
                                        border.color: Theme.dim()
                                        Text { style: Theme.textStyle(); styleColor: Theme.shadow
                                            id: comingText
                                            anchors.centerIn: parent
                                            text: "COMING"
                                            color: Theme.dim()
                                            font.family: Theme.display
                                            font.pixelSize: 10
                                            font.weight: Font.Bold
                                            font.letterSpacing: 1.2
                                        }
                                    }
                                }
                                Text { style: Theme.textStyle(); styleColor: Theme.shadow
                                    width: parent.width
                                    wrapMode: Text.WordWrap
                                    text: plugRow.p.about
                                    color: Theme.muted()
                                    font.family: Theme.body
                                    font.pixelSize: 12
                                }
                            }
                            Row {
                                id: controls
                                anchors.right: parent.right
                                y: 10
                                spacing: 8
                                SmallToggle {
                                    visible: plugRow.hasTimers || plugRow.hasPrice
                                    width: 92
                                    text: "SETTINGS " + (plugRow.expanded ? "▴" : "▾")
                                    on: plugRow.expanded
                                    tip: plugRow.hasPrice ? "Search range, listings, currency, seller, tiers" : "Where the times come from, and the alerts"
                                    onClicked: plugRow.expanded = !plugRow.expanded
                                }
                                SmallToggle {
                                    visible: plugRow.hasOverlay
                                    width: 92
                                    text: "OVERLAY " + (plugRow.expanded ? "▴" : "▾")
                                    on: plugRow.expanded
                                    tip: "The overlay map's settings"
                                    onClicked: plugRow.expanded = !plugRow.expanded
                                }
                                // Where its button sits: the bar, or none.
                                SmallToggle {
                                    visible: !plugRow.p.fixed
                                    enabled: plugRow.c.on
                                    width: 78
                                    text: plugRow.c.place === "bar" ? "IN ROW" : "HIDDEN"
                                    on: plugRow.c.on && plugRow.c.place === "bar"
                                    tip: "Whether its button shows in the game's row under the bar"
                                    onClicked: Companion.setPlugin(plugRow.p.id, plugRow.c.on, plugRow.c.place === "bar" ? "hidden" : "bar")
                                }
                                SmallToggle {
                                    width: 52
                                    text: plugRow.p.fixed ? "CORE" : plugRow.c.on ? "ON" : "OFF"
                                    on: plugRow.p.fixed || plugRow.c.on
                                    enabled: !plugRow.p.fixed
                                    tip: plugRow.p.fixed ? "Part of Game Companion itself" : "Switch the plugin on or off"
                                    onClicked: Companion.setPlugin(plugRow.p.id, !plugRow.c.on, plugRow.c.place)
                                }
                            }
                            Loader {
                                id: overlayBox
                                active: plugRow.expanded
                                x: 42
                                y: plugRow.headHeight
                                width: plugRow.width - 42
                                height: item ? item.implicitHeight : 0
                                sourceComponent: plugRow.hasTimers ? timersComponent : plugRow.hasPrice ? priceComponent : overlayComponent
                            }
                        }
                    }
                    Hint { text: pluginsPage.pack.game
                        ? "Global plugins sit in their own group and are never mixed with a game's. A plugin marked COMING is still being moved over from the AION 2 meter; your choice is kept for when it arrives."
                        : "Radio and Streams are part of Game Companion and always there." }
                }

                // Apps: Brave and Legcord over the game (their real windows, moved
                // by KWin: Apps).
                Column {
                    id: appsPage
                    visible: settings.tab === "apps"
                    width: parent.width
                    spacing: 10
                    readonly property var state: JSON.parse(Apps.state)
                    Hint { text: "Brave, Legcord and Path of Building stay your own programs, with all their extensions and settings. Their button in the bar (or the shortcut) puts the real window over the game, with the focus, where you left it last time; pressing again minimises it and gives the focus back to the game. Move and resize it by its own edges while it is shown: Game Companion keeps the place. When the game ends, it goes back where and how it was." }
                    OnOff {
                        visible: appsPage.state.available === true
                        width: parent.width
                        text: "Stay over a full-screen game"
                        on: appsPage.state.overFull !== false
                        onToggled: Apps.setOverFull(appsPage.state.overFull === false)
                    }
                    Hint {
                        text: !appsPage.state.available
                            ? "Needs KDE Plasma (KWin) on Wayland: here the buttons only start the programs."
                            : appsPage.state.overFull !== false
                            ? "A game in full screen (Proton marks \"borderless\" as full screen too) would cover every window once you click into it. While an app is shown, the game's window loses its full-screen mark instead: same size, no border, and the app stays on top. Variable refresh rate (VRR) set to \"Automatic\" pauses meanwhile. When the app goes, the game is full screen again."
                            : "A game in full screen covers every window while it has the focus: clicking into it minimises the app. A borderless game window does not, and the app stays over it."
                        color: appsPage.state.available ? Theme.dim() : Theme.red
                    }
                    Repeater {
                        model: ["brave", "legcord", "pob"]
                        delegate: Column {
                            id: appBox
                            required property string modelData
                            readonly property var info: appsPage.state.apps ? appsPage.state.apps[modelData] : ({})
                            width: appsPage.width
                            spacing: 8
                            Item { width: 1; height: 6 }
                            Label { text: appBox.info.name || appBox.modelData }
                            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                text: "Program"
                                color: Theme.textSoft()
                                font.family: Theme.body
                                font.pixelSize: 13
                            }
                            NameField {
                                id: commandField
                                width: parent.width
                                maxLength: 300
                                text: appBox.info.command || ""
                                placeholder: (appBox.info.program || "").length > 0 ? "Found: " + appBox.info.program : "Not found: type the command that starts it"
                                onAccepted: Apps.setCommand(appBox.modelData, text)
                                onActiveFocusChanged: if (!activeFocus) Apps.setCommand(appBox.modelData, text)
                            }
                            Hint { text: "Empty: Game Companion looks for it itself" + ((appBox.info.program || "").length > 0 ? " (now " + appBox.info.program + ")." : ", and found nothing.")
                                + " Enter keeps a command of your own." }
                            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                text: "Opacity over the game"
                                color: Theme.textSoft()
                                font.family: Theme.body
                                font.pixelSize: 13
                            }
                            Level {
                                from: 0.2
                                value: (appBox.info.opacity || 90) / 100
                                onMoved: (v) => Apps.setOpacity(appBox.modelData, Math.round(v * 100))
                            }
                            OnOff {
                                width: parent.width
                                text: appBox.modelData === "pob" ? "Start when Path of Exile 2 starts (not shown)" : "Start when a game starts (not shown)"
                                on: appBox.info.withGame === true
                                onToggled: Apps.setWithGame(appBox.modelData, !appBox.info.withGame)
                            }
                            OnOff {
                                width: parent.width
                                text: "Close it when Game Companion quits"
                                on: appBox.info.closeOnQuit === true
                                onToggled: Apps.setCloseOnQuit(appBox.modelData, !appBox.info.closeOnQuit)
                            }
                            Hint { text: "Only if Game Companion started it. One you started yourself is never closed." }
                            Hint {
                                visible: appBox.modelData === "pob"
                                text: "Path of Building 2 in Rusty Path of Building (found as \"rusty-path-of-building poe2\"). Its button shows in the bar while Path of Exile 2 runs, or while it runs itself."
                            }
                            Row {
                                spacing: 10
                                TextButton {
                                    visible: appBox.info.placed === true
                                    text: "Forget its place"
                                    onClicked: Apps.forgetPlace(appBox.modelData)
                                }
                                Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: appBox.modelData !== "pob" || settings.keyOf(appBox.modelData).length > 0
                                    text: "Shortcut " + (settings.keyOf(appBox.modelData).length > 0 ? settings.keyOf(appBox.modelData).toUpperCase() : "—") + " (Shortcuts tab)"
                                    color: Theme.dim()
                                    font.family: Theme.body
                                    font.pixelSize: 12
                                }
                            }
                        }
                    }
                    // The voice overlay: who is in the Legcord voice channel and who
                    // talks, told by Game Companion's own Legcord plugin.
                    Column {
                        id: vs
                        width: appsPage.width
                        spacing: 8
                        readonly property var st: { try { return JSON.parse(VoiceChat.state) } catch (e) { return ({}) } }
                        readonly property var p: { try { return JSON.parse(VoiceChat.prefs) } catch (e) { return ({}) } }
                        function pref(k, d) { return vs.p[k] !== undefined ? vs.p[k] : d }
                        function set(k, v) { VoiceChat.setPref(k, JSON.stringify(v)) }
                        property string why: ""
                        Item { width: 1; height: 6 }
                        Label { text: "Legcord voice overlay" }
                        Hint { text: "Who is in your voice channel and who is talking, over the game: only each picture and name. A small Legcord plugin reads it in Legcord and tells Game Companion on this PC; nothing goes over the network for it, and nothing is changed in Discord. The pictures come from Legcord, which loads them from Discord anyway." }
                        VoiceLine {
                            label: "Legcord plugin"
                            Text { style: Text.Outline; styleColor: Theme.shadow
                                height: 24
                                verticalAlignment: Text.AlignVCenter
                                textFormat: Text.StyledText
                                readonly property bool needsUpdate: vs.st.connected && (vs.st.ok === false || vs.st.plugin < vs.st.shipped)
                                text: vs.st.connected
                                    ? (needsUpdate ? "<font color='" + Theme.red + "'>NEEDS AN UPDATE</font>" : "<font color='" + Theme.accent() + "'>CONNECTED</font>")
                                      + "<font color='" + Theme.dim() + "'> · version " + vs.st.plugin + (vs.st.legcord ? " · Legcord " + vs.st.legcord : "")
                                      + (vs.st.ok === true ? " · everything found" : vs.st.ok === false ? " · missing: " + (vs.st.missing || []).join(", ") : "") + "</font>"
                                    : vs.st.installed ? "<font color='" + Theme.muted() + "'>INSTALLED</font><font color='" + Theme.dim() + "'> · not connected: switch it on in Legcord (steps below) and restart Legcord</font>"
                                    : "<font color='" + Theme.muted() + "'>NOT INSTALLED</font>"
                                color: Theme.text()
                                font.family: Theme.display
                                font.weight: Font.Bold
                                font.letterSpacing: 1
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                                width: vs.width - 150
                            }
                        }
                        VoiceLine {
                            label: ""
                            Chip { text: vs.st.installed ? "Install again" : "Install plugin"; onClicked: vs.why = VoiceChat.install() }
                            Chip { visible: vs.st.installed === true; text: "Remove"; onClicked: vs.why = VoiceChat.remove() }
                        }
                        Hint {
                            width: parent.width
                            text: vs.why.length > 0 ? vs.why
                                : vs.st.connected ? "Updates of the plugin come with Game Companion's; Legcord takes them at its next start."
                                : "Then in Legcord (1.3 or newer): Settings → Advanced → \"Show experimental plugin menu\" on; then Plugins (under Legcord, on the left) → \"Game Companion voice overlay\" on, and restart Legcord. \"Extended plugin abilities\" is not needed."
                            color: vs.why.length > 0 ? Theme.red : Theme.dim()
                        }
                        VoiceLine {
                            label: "Overlay"
                            Chip { text: vs.pref("on", true) ? "Shown over the game" : "Off"; on: vs.pref("on", true); onClicked: vs.set("on", !vs.pref("on", true)) }
                        }
                        VoiceLine {
                            label: "Show"
                            Chip { text: "Everyone"; on: vs.pref("show", "everyone") === "everyone"; onClicked: vs.set("show", "everyone") }
                            Chip { text: "Only who talks"; on: vs.pref("show", "everyone") === "talking"; onClicked: vs.set("show", "talking") }
                        }
                        VoiceLine {
                            label: "Look"
                            Chip { text: "Column"; on: vs.pref("look", "column") === "column"; onClicked: vs.set("look", "column") }
                            Chip { text: "Pictures only"; on: vs.pref("look", "column") === "pictures"; onClicked: vs.set("look", "pictures") }
                            Chip { text: "Row"; on: vs.pref("look", "column") === "row"; onClicked: vs.set("look", "row") }
                        }
                        VoiceLine {
                            label: "Talking shows as"
                            Chip { text: "Frame"; on: vs.pref("talk", "frame") === "frame"; onClicked: vs.set("talk", "frame") }
                            Chip { text: "Glow"; on: vs.pref("talk", "frame") === "glow"; onClicked: vs.set("talk", "glow") }
                            Chip { text: "Sound bars"; on: vs.pref("talk", "frame") === "bars"; onClicked: vs.set("talk", "bars") }
                        }
                        VoiceLine {
                            label: "Quiet people"
                            Chip { text: "Half seen"; on: vs.pref("quiet", "half") === "half"; onClicked: vs.set("quiet", "half") }
                            Chip { text: "Full"; on: vs.pref("quiet", "half") === "full"; onClicked: vs.set("quiet", "full") }
                        }
                        VoiceLine {
                            label: "Background"
                            HudSlider {
                                width: 150
                                from: 0
                                to: 100
                                value: vs.pref("background", 0)
                                onMoved: (v) => vs.set("background", Math.round(v))
                            }
                            Text { style: Text.Outline; styleColor: Theme.shadow
                                height: 24
                                verticalAlignment: Text.AlignVCenter
                                text: vs.pref("background", 0) + " %" + (vs.pref("background", 0) === 0 ? " (none)" : "")
                                color: Theme.accent()
                                font.family: Theme.body
                                font.pixelSize: 12
                            }
                        }
                        VoiceLine {
                            label: "Stays after talking"
                            Chip { text: "0 s"; on: vs.pref("stay", 1) === 0; onClicked: vs.set("stay", 0) }
                            Chip { text: "1 s"; on: vs.pref("stay", 1) === 1; onClicked: vs.set("stay", 1) }
                            Chip { text: "3 s"; on: vs.pref("stay", 1) === 3; onClicked: vs.set("stay", 3) }
                        }
                        VoiceLine {
                            label: "Order"
                            Chip { text: "Talking first"; on: vs.pref("order", "talking") === "talking"; onClicked: vs.set("order", "talking") }
                            Chip { text: "Joined"; on: vs.pref("order", "talking") === "joined"; onClicked: vs.set("order", "joined") }
                            Chip { text: "A–Z"; on: vs.pref("order", "talking") === "az"; onClicked: vs.set("order", "az") }
                        }
                        VoiceLine {
                            label: "Yourself"
                            Chip { text: "Show"; on: vs.pref("self", true) === true; onClicked: vs.set("self", true) }
                            Chip { text: "Hide"; on: vs.pref("self", true) === false; onClicked: vs.set("self", false) }
                        }
                        VoiceLine {
                            label: "Muted / deafened"
                            Chip { text: "Red icon"; on: vs.pref("muted", "icon") === "icon"; onClicked: vs.set("muted", "icon") }
                            Chip { text: "Leave out"; on: vs.pref("muted", "icon") === "hide"; onClicked: vs.set("muted", "hide") }
                        }
                        VoiceLine {
                            label: "Names"
                            Chip { text: "Show"; on: vs.pref("names", true) === true; onClicked: vs.set("names", true) }
                            Chip { text: "Hide"; on: vs.pref("names", true) === false; onClicked: vs.set("names", false) }
                        }
                        VoiceLine {
                            label: "Size"
                            Chip { text: "S"; on: vs.pref("size", "m") === "s"; onClicked: vs.set("size", "s") }
                            Chip { text: "M"; on: vs.pref("size", "m") === "m"; onClicked: vs.set("size", "m") }
                            Chip { text: "L"; on: vs.pref("size", "m") === "l"; onClicked: vs.set("size", "l") }
                        }
                        VoiceLine {
                            label: "When"
                            Chip { text: "While in voice"; on: vs.pref("when", "voice") === "voice"; onClicked: vs.set("when", "voice") }
                            Chip { text: "Only while a game runs"; on: vs.pref("when", "voice") === "game"; onClicked: vs.set("when", "game") }
                        }
                        Row {
                            spacing: 10
                            TextButton {
                                visible: vs.pref("x", -1) >= 0
                                text: "Forget its place"
                                onClicked: { vs.set("x", -1); vs.set("y", -1) }
                            }
                            Text { style: Text.Outline; styleColor: Theme.shadow
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Unlock the overlay to move it."
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 12
                            }
                        }
                    }
                }

                // General
                Column {
                    visible: settings.tab === "general"
                    width: parent.width
                    spacing: 10

                    Label { text: "Overlay" }
                    Hint { text: nativeWindow.layerShell
                        ? "On KDE's overlay layer: above games in fullscreen, borderless or windowed mode."
                        : "Not on KDE's overlay layer (no Wayland, or built without it): above other windows where the desktop allows it." }

                    Item { width: 1; height: 6 }
                    Label { text: "Start" }
                    Dropdown {
                        id: startChoice
                        width: parent.width
                        z: 30
                        label: "With the desktop"
                        options: [
                            { id: "off", name: "Off" },
                            { id: "hidden", name: Companion.tray ? "Hidden (tray icon only)" : "Hidden" },
                            { id: "visible", name: "Visible (hub shown)" }
                        ]
                        current: Companion.autostartMode
                        onChosen: (id) => Companion.setAutostartTo(id)
                    }
                    Hint { text: Companion.autostartMode === "hidden"
                        ? (Companion.tray
                            ? "Starts when you log in with only the tray icon; the hub shows when a game starts or from the tray."
                            : "Starts hidden when you log in, with no tray icon (it is off below); the hub shows when a game starts, with Alt+Y, or when you start Game Companion again from the application menu.")
                        : Companion.autostartMode === "visible"
                        ? "Starts when you log in with the hub shown."
                        : "Start it yourself from the application menu. Starting it again while it runs brings the hub forward." }
                    OnOff {
                        width: parent.width
                        text: "Show the hub when a game starts"
                        on: Companion.showOnGame
                        onToggled: Companion.setShowOnGameOn(!Companion.showOnGame)
                    }
                    Hint { text: "Hides again when the game ends. Each game's own start options (Games) apply on top." }
                    OnOff {
                        width: parent.width
                        text: "Start unlocked"
                        on: Companion.startUnlocked
                        onToggled: Companion.setStartUnlockedOn(!Companion.startUnlocked)
                    }
                    Hint { text: Companion.startUnlocked
                        ? "Starts unlocked: clicks on the bar and panels go to Game Companion, not to the game, until you lock it with Alt+Q or the lock. From the next start on."
                        : "Starts locked: every click goes to the game until you unlock it with Alt+Q or the lock." }
                    OnOff {
                        width: parent.width
                        text: "Tray icon"
                        on: Companion.tray
                        onToggled: Companion.setTrayOn(!Companion.tray)
                    }
                    Hint { text: "A gold gamepad in the panel while Game Companion runs: a click shows or hides the hub, a right click opens its menu." }

                    Item { width: 1; height: 6 }
                    Label { text: "Games" }
                    OnOff {
                        width: parent.width
                        text: "Download missing covers"
                        on: Games.downloadCovers
                        onToggled: Games.saveDownloadCovers(!Games.downloadCovers)
                    }
                    Hint { text: "From Steam, Epic and GOG image servers; only the game's id is sent. Each cover is fetched once and kept." }

                    Item { width: 1; height: 6 }
                    Label { text: "Updates" }
                    Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: "This is " + Companion.version() + "."
                            + (Updates.latest.length > 0 ? " Latest release: " + Updates.latest + "." : "")
                        color: Theme.textSoft()
                        font.family: Theme.body
                        font.pixelSize: 13
                    }
                    Hint {
                        visible: Updates.message.length > 0
                        text: Updates.message
                        color: Updates.state === "failed" ? Theme.red
                            : Updates.state === "available" || Updates.state === "installing" ? Theme.accent() : Theme.dim()
                    }
                    Row {
                        spacing: 10
                        TextButton {
                            text: Updates.state === "checking" ? "Checking…" : "Check for updates"
                            onClicked: Updates.check()
                        }
                        TextButton {
                            visible: Updates.state === "available"
                            text: "Install update"
                            onClicked: Updates.install()
                        }
                    }
                    OnOff {
                        width: parent.width
                        text: "Beta updates (test builds)"
                        on: Updates.beta
                        onToggled: Updates.setChannel(!Updates.beta)
                    }
                    Hint { text: (Updates.runningBeta ? "This copy is a beta build. " : "")
                        + "Beta builds bring new things first and may break; switching back off installs the latest stable release." }
                    Hint { text: "Looks at Game Companion's own releases on GitHub when it starts and every 20 minutes. Nothing else is sent." }

                    Item { width: 1; height: 6 }
                    Label { text: "Log" }
                    Hint { text: "For finding faults: what Game Companion did, its warnings and, after a crash, where it happened. Kept on this computer only, in " + Companion.logPath() + " (at most about 4 MB). Never holds passwords, tokens, accounts, item or chat texts." }
                    Row {
                        spacing: 10
                        TextButton {
                            text: "Open log folder"
                            onClicked: Companion.openLogFolder()
                        }
                        TextButton {
                            id: copyLog
                            property bool done: false
                            text: done ? "Copied" : "Copy log"
                            onClicked: { nativeWindow.copyText(Companion.logTail(300)); done = true }
                        }
                    }

                    Item { width: 1; height: 6 }
                    Label { text: "Turn off" }
                    Hint { text: "Closes the hub completely, with the radio. Start it again from the application menu." }
                    TextButton {
                        text: "Turn off Game Companion"
                        danger: true
                        onClicked: { Companion.log("app", "quit: Turn off in Settings"); Qt.quit() }
                    }
                }

                // Display
                Column {
                    visible: settings.tab === "display"
                    width: parent.width
                    spacing: 10

                    Label { text: "Screen" }
                    Dropdown {
                        id: screenChoice
                        width: parent.width
                        z: 30
                        label: "Show on"
                        property string picked: Companion.chosenScreen()
                        options: [{ id: "", name: "KDE's primary screen" }].concat(JSON.parse(nativeWindow.screenList))
                        current: picked
                        onChosen: (id) => {
                            picked = id
                            Companion.saveScreen(id)
                            nativeWindow.setPreferredScreen(id)
                        }
                    }
                    Hint { text: "Where the bar and the panels show. Now on " + nativeWindow.screenName + "." }

                    Item { width: 1; height: 6 }
                    Label { text: "Mouse wheel" }
                    Dropdown {
                        width: parent.width
                        z: 29
                        label: "Scroll speed"
                        options: [50, 100, 150, 200, 300, 400, 500].map((p) => ({ id: String(p), name: p + " %" }))
                        current: String(Companion.wheelSpeed)
                        onChosen: (id) => Companion.saveWheelSpeed(parseInt(id))
                    }
                    Hint { text: "How far one notch of the mouse wheel moves a list." }
                    Dropdown {
                        width: parent.width
                        z: 28
                        label: "Volume step"
                        options: [1, 2, 5, 10].map((p) => ({ id: String(p), name: p + " %" }))
                        current: String(PK.prefs(Streams.player).volume_step)
                        onChosen: (id) => {
                            const p = PK.prefs(Streams.player)
                            p.volume_step = parseInt(id)
                            Streams.savePlayer(JSON.stringify(p))
                        }
                    }
                    Hint { text: "One notch of the wheel, − / + and the player's " + PK.shown("Up") + " " + PK.shown("Down") + " keys change every volume by this much." }

                    Item { width: 1; height: 6 }
                    Label { text: "Window colour" }
                    // Each look as a small window of its own colours.
                    Row {
                        id: tones
                        width: parent.width
                        spacing: 8
                        Repeater {
                            model: [{ id: "neutral", name: "Neutral" }, { id: "slate", name: "Slate" }, { id: "warm", name: "Warm" }]
                            delegate: Rectangle {
                                id: look
                                required property var modelData
                                readonly property bool on: Companion.tone === modelData.id
                                width: (tones.width - 2 * tones.spacing) / 3
                                height: 78
                                color: Theme.panel(1, modelData.id)
                                border.width: on ? 2 : 1
                                border.color: on ? Theme.accent() : lookMouse.containsMouse ? Theme.textSoft() : Theme.edge
                                Rectangle {
                                    x: 2; y: 2
                                    width: parent.width - 4; height: 24
                                    color: Theme.headerTint(look.modelData.id)
                                    Text { x: 8; anchors.verticalCenter: parent.verticalCenter; text: look.modelData.name.toUpperCase(); color: look.on ? Theme.accent() : Theme.text(); font.family: Theme.display; font.pixelSize: 12; font.weight: Font.Bold; font.letterSpacing: 1.4 }
                                }
                                Rectangle {
                                    x: 10; y: 34
                                    width: parent.width - 20; height: 34
                                    color: Theme.card(look.modelData.id)
                                    border.color: Theme.divider
                                    Text { x: 8; anchors.verticalCenter: parent.verticalCenter; text: "Text"; color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12 }
                                }
                                PressArea { id: lookMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Companion.saveTone(look.modelData.id) }
                                Accessible.role: Accessible.RadioButton
                                Accessible.name: look.modelData.name
                                Accessible.checked: look.on
                            }
                        }
                    }
                    Hint { text: "The ground of the bar and of every window. Changes at once." }

                    Item { width: 1; height: 6 }
                    Label { text: "Panel opacity" }
                    Level {
                        from: 0.05
                        value: Companion.alpha
                        onChanging: (v) => Companion.alpha = v
                        onMoved: (v) => Companion.saveAlpha(v)
                    }
                    Presets {
                        kind: "alpha"
                        values: JSON.parse(Companion.alphaPresets)
                        current: Companion.alpha
                        onPicked: (v) => Companion.saveAlpha(v)
                    }
                    Hint { text: "How much of the game shows through the bar and the panels. Under half, text gets a dark outline to stay readable." }

                    Item { width: 1; height: 6 }
                    Label { text: "Bar text brightness" }
                    Level {
                        from: 0.4
                        value: Companion.textLevel
                        onChanging: (v) => Companion.textLevel = v
                        onMoved: (v) => Companion.saveTextLevel(v)
                    }
                    Presets {
                        kind: "text"
                        values: JSON.parse(Companion.textPresets)
                        current: Companion.textLevel
                        onPicked: (v) => Companion.saveTextLevel(v)
                    }
                    Hint { text: "Darkens the white and grey text of the bar and the player row. Panels stay as they are." }

                    Item { width: 1; height: 6 }
                    Label { text: "Bar accent brightness" }
                    Level {
                        from: 0.4
                        value: Companion.accentLevel
                        onChanging: (v) => Companion.accentLevel = v
                        onMoved: (v) => Companion.saveAccentLevel(v)
                    }
                    Presets {
                        kind: "accent"
                        values: JSON.parse(Companion.accentPresets)
                        current: Companion.accentLevel
                        onPicked: (v) => Companion.saveAccentLevel(v)
                    }
                    Hint { text: "Darkens the gold of the bar and the player row." }

                    Item { width: 1; height: 6 }
                    Label { text: "Bar size" }
                    Level {
                        from: 0.6
                        value: Companion.barScale
                        onChanging: (v) => Companion.barScale = v
                        onMoved: (v) => Companion.saveBarScale(v)
                    }
                    Hint { text: "Shrinks the bar and the player row under it. Unlocked, drag the bar by its name or its slanted ends to move it sideways." }
                    TextButton {
                        text: "Center bar"
                        onClicked: Companion.saveBarOffset(0)
                    }

                    Hint { text: "P1 to P3: a click uses the value, holding or a right click keeps the current one there." }
                }

                // Layouts
                Column {
                    visible: settings.tab === "layouts"
                    width: parent.width
                    spacing: 10

                    Label { text: "Save this arrangement" }
                    Row {
                        width: parent.width
                        spacing: 10
                        NameField {
                            id: newName
                            width: parent.width - saveButton.width - 10
                            placeholder: "Name, e.g. Raid or Farming"
                            onAccepted: saveButton.clicked()
                        }
                        TextButton {
                            id: saveButton
                            text: "Save"
                            onClicked: {
                                const name = newName.text.trim()
                                if (name.length === 0) { settings.layoutMessage = "Give it a name first."; return }
                                const replaced = settings.layouts.indexOf(name) >= 0
                                settings.saveLayoutRequested(name)
                                settings.layoutMessage = (replaced ? "Replaced " : "Saved ") + "\u201c" + name + "\u201d."
                                newName.text = ""
                            }
                        }
                    }
                    Hint { text: "Keeps which panels are open, where they are, their size, what is pinned, the opacity and how see-through the videos and the chat are. A name that exists is replaced." }
                    Hint {
                        visible: settings.layoutMessage.length > 0
                        text: settings.layoutMessage
                        color: Theme.accent()
                    }

                    Item { width: 1; height: 4 }
                    Label { text: "Saved layouts" }
                    Hint {
                        visible: settings.layouts.length === 0
                        text: "None yet."
                    }
                    Repeater {
                        model: settings.layouts
                        delegate: Column {
                          id: layoutEntry
                          required property string modelData
                          readonly property var games: settings.layoutGames.filter((g) => g.layout === modelData)
                          readonly property bool desktop: Companion.desktopLayout === modelData
                          readonly property bool picking: settings.pickingGames === modelData
                          width: parent.width
                          spacing: 0
                          Item {
                            id: layoutRow
                            readonly property string modelData: layoutEntry.modelData
                            readonly property bool editing: settings.renaming === modelData
                            width: parent.width
                            height: 46
                            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                visible: !layoutRow.editing
                                anchors.left: parent.left
                                anchors.right: rowButtons.left
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight
                                text: layoutRow.modelData
                                color: Theme.text()
                                font.family: Theme.body
                                font.pixelSize: 13
                            }
                            NameField {
                                id: renameField
                                visible: layoutRow.editing
                                anchors.left: parent.left
                                anchors.right: rowButtons.left
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                onVisibleChanged: if (visible) { text = layoutRow.modelData; forceActiveFocus() }
                                onAccepted: renameOk.clicked()
                            }
                            Row {
                                id: rowButtons
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                TextButton {
                                    visible: !layoutRow.editing
                                    text: "Load"
                                    onClicked: {
                                        settings.loadLayoutRequested(layoutRow.modelData)
                                        settings.layoutMessage = "Loaded \u201c" + layoutRow.modelData + "\u201d."
                                    }
                                }
                                TextButton {
                                    visible: !layoutRow.editing
                                    text: layoutEntry.picking ? "Done" : "Games"
                                    onClicked: settings.pickingGames = layoutEntry.picking ? "" : layoutRow.modelData
                                }
                                TextButton {
                                    visible: !layoutRow.editing
                                    text: "Rename"
                                    onClicked: settings.renaming = layoutRow.modelData
                                }
                                TextButton {
                                    id: renameOk
                                    visible: layoutRow.editing
                                    text: "OK"
                                    onClicked: {
                                        const name = renameField.text.trim()
                                        if (name === layoutRow.modelData) { settings.renaming = ""; return }
                                        if (Companion.renameLayout(layoutRow.modelData, name)) {
                                            if (settings.pickingGames === layoutRow.modelData) settings.pickingGames = name
                                            settings.renaming = ""
                                            Games.layoutsChanged()
                                        }
                                        else settings.layoutMessage = name.length === 0 ? "A layout needs a name." : "\u201c" + name + "\u201d exists already."
                                    }
                                }
                                TextButton {
                                    visible: layoutRow.editing
                                    text: "Cancel"
                                    onClicked: settings.renaming = ""
                                }
                                IconButton {
                                    visible: !layoutRow.editing
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "close"
                                    tip: "Delete " + layoutRow.modelData
                                    color: Theme.dim()
                                    hoverColor: Theme.red
                                    onClicked: {
                                        Companion.deleteLayout(layoutRow.modelData)
                                        Games.layoutsChanged()
                                        settings.layoutMessage = "Deleted \u201c" + layoutRow.modelData + "\u201d."
                                    }
                                }
                            }
                          }
                          // Which games load it when they start.
                          Hint {
                            visible: !layoutEntry.picking
                            width: parent.width
                            topPadding: 2
                            bottomPadding: 10
                            text: (layoutEntry.desktop ? "Desktop: loads when Game Companion starts and when a game ends. " : "")
                                + (layoutEntry.games.length > 0
                                    ? "Loads when " + layoutEntry.games.map((g) => g.name).join(", ") + " starts."
                                    : layoutEntry.desktop ? "" : "No game loads it. “Games” picks the ones that do.")
                            color: layoutEntry.games.length > 0 || layoutEntry.desktop ? Theme.textSoft() : Theme.dim()
                          }
                          Flow {
                            visible: layoutEntry.picking
                            width: parent.width
                            spacing: 8
                            topPadding: 4
                            bottomPadding: 10
                            Repeater {
                                model: layoutEntry.picking ? settings.layoutTargets : []
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool on: modelData.layout === layoutEntry.modelData
                                    width: gameChip.implicitWidth + 20
                                    height: 28
                                    color: gameMouse.containsMouse ? Theme.tint(0.12) : "transparent"
                                    border.color: on ? Theme.accent() : Theme.track
                                    Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                        id: gameChip
                                        anchors.centerIn: parent
                                        text: parent.modelData.name
                                            + (!parent.on && parent.modelData.layout.length > 0 ? "  · " + parent.modelData.layout : "")
                                        color: parent.on ? Theme.accent() : Theme.textSoft()
                                        font.family: Theme.body
                                        font.pixelSize: 12
                                    }
                                    PressArea {
                                        id: gameMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const name = parent.on ? "" : layoutEntry.modelData
                                            if (parent.modelData.id === "desktop") Companion.setDesktop(name)
                                            else Games.setLayout(parent.modelData.id, name)
                                        }
                                    }
                                    Accessible.role: Accessible.CheckBox
                                    Accessible.name: modelData.name
                                    Accessible.checked: on
                                }
                            }
                          }
                          Hint {
                            visible: layoutEntry.picking
                            width: parent.width
                            bottomPadding: 10
                            text: settings.layoutGames.length === 0
                                ? "No installed game found yet (Games)."
                                : "Desktop and each game load one layout: picking it here takes it from another."
                          }
                          Rectangle { width: parent.width; height: 1; color: Theme.rowLine }
                        }
                    }
                    Item { width: 1; height: 4 }
                    OnOff {
                        width: parent.width
                        text: "Go back to the earlier arrangement when the game ends"
                        on: Companion.layoutBack
                        onToggled: Companion.setLayoutBackOn(!Companion.layoutBack)
                    }
                    Hint { text: "A game's layout loads when it starts. When it ends, the Desktop layout loads, or without one, what was open before comes back where it was. Layouts keep the video windows' and the chat's see-through too. Changes made during the game are not saved into its layout: save it again under the same name for that." }
                }

                // Streams
                Column {
                    visible: settings.tab === "streams"
                    width: parent.width
                    spacing: 10
                    readonly property var account: JSON.parse(Streams.account)
                    readonly property var game: JSON.parse(Streams.game)
                    onVisibleChanged: if (visible) Streams.refreshAccount()
                    property string part: nativeWindow.demo.indexOf("sponsor") >= 0 ? "sponsorblock"
                        : nativeWindow.demo.indexOf("jellyfin") >= 0 ? "jellyfin"
                        : nativeWindow.demo.indexOf("hwdec") >= 0 ? "videos"
                        : nativeWindow.demo.indexOf("tvsync") >= 0 ? "sync"
                        : nativeWindow.demo.indexOf("ytsettings") >= 0 ? "youtube" : "twitch"

                    Row {
                        spacing: 16
                        Repeater {
                            model: [["twitch", "Twitch"], ["youtube", "YouTube"], ["sponsorblock", "SponsorBlock"], ["jellyfin", "Jellyfin"], ["videos", "Videos"], ["sync", "Sync"]]
                            delegate: Item {
                                required property var modelData
                                readonly property bool chosen: parent.parent.part === modelData[0]
                                width: partText.implicitWidth
                                height: 26
                                Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                    id: partText
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData[1].toUpperCase()
                                    color: parent.chosen ? Theme.accent() : (partMouse.containsMouse ? Theme.text() : Theme.dim())
                                    font.family: Theme.display
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    font.letterSpacing: 1.5
                                }
                                Rectangle { visible: parent.chosen; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.accent() }
                                PressArea {
                                    id: partMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: parent.parent.parent.part = modelData[0]
                                }
                                Accessible.role: Accessible.PageTab
                                Accessible.name: modelData[1]
                            }
                        }
                    }

                    Column {
                    visible: parent.part === "twitch"
                    width: parent.width
                    spacing: 10
                    readonly property var account: parent.account
                    readonly property var game: parent.game
                    Label { text: "Twitch token" }
                    Row {
                        width: parent.width
                        spacing: 8
                        visible: !parent.account.user || parent.account.user === "?"
                        NameField {
                            id: tokenField
                            width: parent.width - showToken.width - signIn.width - 16
                            placeholder: "twitch.tv's auth-token"
                            secret: !showToken.shown
                            maxLength: 80
                            onAccepted: signIn.clicked()
                        }
                        TextButton {
                            id: showToken
                            property bool shown: false
                            text: shown ? "Hide" : "Show"
                            onClicked: shown = !shown
                        }
                        TextButton {
                            id: signIn
                            text: "Sign in"
                            onClicked: { Streams.signIn(tokenField.text); tokenField.text = "" }
                        }
                    }
                    Row {
                        visible: !!parent.account.user && parent.account.user !== "?"
                        spacing: 12
                        Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                            anchors.verticalCenter: parent.verticalCenter
                            text: parent.parent.account.user === "…" ? "Checking with Twitch…" : "Signed in as " + parent.parent.account.user
                            color: Theme.accent()
                            font.family: Theme.body
                            font.pixelSize: 13
                        }
                        TextButton { text: "Sign out"; danger: true; onClicked: Streams.signOut() }
                    }
                    Hint {
                        visible: !!parent.account.error
                        text: parent.account.error || ""
                        color: Theme.red
                    }
                    Hint { text: "For the Following tab, and Twitch without ads with Turbo or a subscription. Sent only to Twitch; kept in its own file on this PC. Find it in your browser on twitch.tv: developer tools → Storage → Cookies → auth-token." }
                    Hint {
                        text: parent.account.streamlink ? "Streamlink is installed: Twitch plays without the ad breaks."
                            : "Streamlink is not installed: Twitch plays through yt-dlp, with its ad breaks (sudo pacman -S streamlink)."
                        color: parent.account.streamlink ? Theme.dim() : Theme.textSoft()
                    }

                    Item { width: 1; height: 4 }
                    Label { text: "Live notes" }
                    OnOff {
                        width: parent.width
                        text: "Tell me when followed or favorite channels go live"
                        on: Streams.alerts
                        onToggled: Streams.switchAlerts(!Streams.alerts)
                    }
                    Hint { text: "Asks Twitch every two minutes while on. A red count shows on the Streams panel's Following tab and the channels show at the top of the list; no pop-up, no sound. Leave one channel out with ⋯ beside it." }

                    Item { width: 1; height: 4 }
                    Label { text: "Chat" }
                    OnOff {
                        width: parent.width
                        text: "Write in chat with this sign-in"
                        on: Streams.chatWrite
                        onToggled: Streams.saveChatWrite(!Streams.chatWrite)
                    }
                    Hint { text: "Show the chat with the speech bubble on the Twitch video. Off, or not signed in, the chat is read only. Emotes come from Twitch, 7TV and BTTV." }

                    Item { width: 1; height: 4 }
                    Label { text: "Preset search for the game" }
                    Hint { text: "Now: " + parent.game.name + " · Twitch category \u201c" + parent.game.twitch + "\u201d · YouTube \u201c" + parent.game.youtube + "\u201d. Change it with CHANGE in the Streams panel; with game detection, each game brings its own." }
                    }

                    Column {
                    visible: parent.part === "youtube"
                    width: parent.width
                    spacing: 10
                    readonly property var filters: JSON.parse(Streams.filters)
                    readonly property var words: JSON.parse(Streams.trendWords)
                    Label { text: "FreeTube" }
                    Row {
                        spacing: 10
                        TextButton {
                            text: Streams.freetubeLive ? "Take over from FreeTube" : "Take over again"
                            onClicked: takeNote.text = Streams.takeFreetube()
                        }
                    }
                    Connections {
                        target: Streams
                        function onFreetubeTaken(note) { takeNote.text = note; Library.refresh() }
                    }
                    Hint {
                        id: takeNote
                        text: Streams.freetubeLive
                            ? "Now FreeTube's subscriptions are read from its file as they are. Taking over copies its subscriptions (with its profiles as groups), playlists, bookmark list and history into Game Companion once; then FreeTube is no longer needed. FreeTube's files are only read."
                            : "Your subscriptions, playlists and history live here now. Taking over again adds what is new in FreeTube (nothing is doubled)."
                    }

                    Item { width: 1; height: 4 }
                    Label { text: "Links from Brave" }
                    OnOff {
                        id: braveLinks
                        width: parent.width
                        text: "Play YouTube links from Brave here"
                        property string error: ""
                        on: Companion.braveLinks()
                        onToggled: {
                            error = Companion.setBraveLinks(!on)
                            on = Companion.braveLinks()
                        }
                    }
                    Hint {
                        visible: braveLinks.error !== ""
                        text: braveLinks.error
                        color: Theme.red
                    }
                    Hint {
                        id: braveHint
                        // Copies the extension where Brave may write (once per opening).
                        readonly property string folder: Companion.braveExtensionDir()
                        text: "YouTube links and Shorts opened in Brave play in the video player here; embedded videos get a \u201cPlay in Game Companion\u201d button. Once, in Brave: brave://extensions → Developer mode on → \u201cLoad unpacked\u201d → the folder " + (folder || "(could not be prepared; see the log)") + ". The extension's button turns it off for a while; Game Companion starts if it is not running. The hand-off stays on this PC."
                    }
                    TextButton {
                        property bool done: false
                        visible: braveHint.folder !== ""
                        text: done ? "Copied" : "Copy folder path"
                        onClicked: { nativeWindow.copyText(braveHint.folder); done = true }
                    }

                    Item { width: 1; height: 4 }
                    Label { text: "yt-dlp" }
                    Hint {
                        text: Streams.ytdlpNote || "Looking at yt-dlp…"
                        Component.onCompleted: Streams.checkYtdlp()
                    }
                    Hint {
                        visible: Streams.ipv6Note !== ""
                        text: Streams.ipv6Note
                    }

                    Item { width: 1; height: 4 }
                    Label { text: "In the lists" }
                    OnOff { width: parent.width; text: "Leave Shorts out"; on: parent.filters.shorts; onToggled: Streams.setHideShorts(!parent.filters.shorts) }
                    OnOff { width: parent.width; text: "Leave watched videos out"; on: parent.filters.watched; onToggled: Streams.setHideWatched(!parent.filters.watched) }
                    OnOff { width: parent.width; text: "Leave Indian content out"; on: parent.filters.indian !== false; onToggled: Streams.setHideIndian(parent.filters.indian === false) }
                    Hint { text: "Videos whose title or channel is written in an Indian script (Hindi, Bengali, Tamil, Telugu and others)." }
                    Row {
                        width: parent.width
                        spacing: 8
                        NameField {
                            id: wordsField
                            width: parent.width - wordsSave.width - 8
                            wrap: true
                            placeholder: "Words whose videos never show, with commas"
                            maxLength: 400
                            text: parent.parent.filters.words.join(", ")
                            onAccepted: wordsSave.clicked()
                        }
                        TextButton { id: wordsSave; text: "Save"; onClicked: Streams.setHiddenWords(wordsField.text) }
                    }
                    Flow {
                        visible: parent.filters.channels.length > 0
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: parent.parent.filters.channels
                            delegate: Chip {
                                required property var modelData
                                text: modelData.name + "  ×"
                                onClicked: Streams.toggleHiddenChannel(modelData.id, modelData.name)
                            }
                        }
                    }
                    Hint { text: parent.filters.channels.length > 0 ? "Hidden channels: a click shows one again. Hide one with ⋯ beside its video." : "Hide a channel with ⋯ beside one of its videos." }

                    Item { width: 1; height: 4 }
                    Label { text: "Video languages" }
                    Flow {
                        width: parent.width
                        spacing: 6
                        readonly property var chosen: JSON.parse(Streams.videoLanguages)
                        Repeater {
                            model: [["de", "German"], ["tr", "Turkish"], ["en", "English"], ["fr", "French"], ["it", "Italian"], ["es", "Spanish"], ["nl", "Dutch"], ["pl", "Polish"]]
                            delegate: Chip {
                                required property var modelData
                                text: modelData[1]
                                on: parent.chosen.indexOf(modelData[0]) >= 0
                                onClicked: Streams.toggleVideoLanguage(modelData[0])
                            }
                        }
                    }
                    Hint { text: "Searches and Trending ask YouTube in these languages, so videos from those countries come first; Gaming, Europe and the national teams also search with each language's word (\u201cgaming deutsch\u201d). None chosen: as YouTube gives it. Takes effect on the next load." }

                    Item { width: 1; height: 4 }
                    Label { text: "Trending: search words" }
                    Repeater {
                        model: [["gaming", "Gaming"], ["europe", "Europe"], ["national", "National teams"], ["tr", "Süper Lig"], ["de", "Bundesliga"],
                                ["en", "Premier League"], ["fr", "Ligue 1"], ["it", "Serie A"], ["es", "LaLiga"], ["bjk", "Beşiktaş"]]
                        delegate: Row {
                            required property var modelData
                            width: parent.width
                            spacing: 8
                            Text { style: Theme.textStyle(); styleColor: Theme.shadow
                                y: 9
                                width: 110
                                wrapMode: Text.WordWrap
                                text: modelData[1]
                                color: Theme.textSoft(); font.family: Theme.body; font.pixelSize: 12 }
                            NameField {
                                id: trendField
                                width: parent.width - 118
                                wrap: true
                                maxLength: 400
                                placeholder: "Search words, with commas (empty: as it came)"
                                text: (JSON.parse(Streams.trendWords)[modelData[0]] || []).join(", ")
                                onAccepted: Streams.changeTrendWords(modelData[0], text)
                            }
                        }
                    }
                    Hint { text: "Each part asks YouTube's search (through yt-dlp) for this week's videos with these words and mixes the answers; Gaming takes this week's most watched. Enter saves a line." }

                    // The person's own searches (MN, 2026-11-26): name, words, delete.
                    Item { width: 1; height: 4 }
                    Label { text: "Trending: my searches" }
                    Repeater {
                        model: JSON.parse(Streams.trendCustom)
                        delegate: Row {
                            id: mine
                            required property var modelData
                            property bool sure: false
                            width: parent.width
                            spacing: 8
                            NameField {
                                width: 110
                                maxLength: 40
                                placeholder: "Name"
                                text: mine.modelData.name
                                onAccepted: Streams.renameTrendSearch(mine.modelData.id, text)
                            }
                            NameField {
                                width: parent.width - 110 - mineDelete.width - 16
                                wrap: true
                                maxLength: 400
                                placeholder: "Search words, with commas"
                                text: (mine.modelData.words || []).join(", ")
                                onAccepted: Streams.changeTrendWords(mine.modelData.id, text)
                            }
                            TextButton {
                                id: mineDelete
                                y: 2
                                danger: true
                                text: mine.sure ? "Sure?" : "Delete"
                                onClicked: mine.sure ? Streams.removeTrendSearch(mine.modelData.id) : (mine.sure = true)
                            }
                        }
                    }
                    Row {
                        width: parent.width
                        spacing: 8
                        NameField {
                            id: newSearchName
                            width: 110
                            maxLength: 40
                            placeholder: "Name"
                            onAccepted: newSearchWords.forceActiveFocus()
                        }
                        NameField {
                            id: newSearchWords
                            width: parent.width - 110 - newSearchAdd.width - 16
                            wrap: true
                            maxLength: 400
                            placeholder: "Search words, with commas"
                            onAccepted: newSearchAdd.clicked()
                        }
                        TextButton {
                            id: newSearchAdd
                            y: 2
                            text: "+ New search"
                            onClicked: {
                                if (Streams.addTrendSearch(newSearchName.text, newSearchWords.text) !== "") {
                                    newSearchName.text = ""
                                    newSearchWords.text = ""
                                }
                            }
                        }
                    }
                    Hint { text: "Your own parts in Trending, searched like the ones above (this week's videos, in your video languages). Enter saves a name or a line; without words the name is the search." }
                    }

                    Column {
                    visible: parent.part === "sponsorblock"
                    width: parent.width
                    spacing: 10
                    Item {
                        id: sbHead
                        width: parent.width
                        height: 26
                        readonly property var sb: JSON.parse(Streams.sponsorblock)
                        property string message: ""
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10
                            Label { text: "SponsorBlock" }
                            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                text: sbHead.sb.enabled ? "ON" : "OFF"
                                color: sbHead.sb.enabled ? Theme.accent() : Theme.dim()
                                font.family: Theme.display
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                font.letterSpacing: 1.5
                            }
                        }
                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            TextButton {
                                text: "Take from FreeTube"
                                onClicked: sbHead.message = Streams.sponsorFromFreetube()
                            }
                            TextButton {
                                text: sbHead.sb.enabled ? "Switch off" : "Switch on"
                                onClicked: Streams.setSponsorEnabled(!sbHead.sb.enabled)
                            }
                        }
                    }
                    Hint { visible: sbHead.message.length > 0; text: sbHead.message; color: Theme.textSoft() }
                    Column {
                        width: parent.width
                        opacity: sbHead.sb.enabled ? 1 : 0.45
                        Repeater {
                            model: [["sponsor", "Sponsor"], ["selfpromo", "Self-promotion"], ["interaction", "Interaction reminder"],
                                    ["intro", "Intro"], ["outro", "Outro"], ["preview", "Preview, recap"],
                                    ["filler", "Filler, jokes"], ["music_offtopic", "Non-music part (music videos)"]]
                            delegate: Item {
                                required property var modelData
                                width: parent.width
                                height: 28
                                readonly property string mode: (sbHead.sb.categories || {})[modelData[0]] || "off"
                                Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData[1]
                                    color: Theme.textSoft()
                                    font.family: Theme.body
                                    font.pixelSize: 12
                                }
                                Row {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 12
                                    Repeater {
                                        model: [["skip", "Skip"], ["show", "Show"], ["off", "Off"]]
                                        delegate: Item {
                                            required property var modelData
                                            readonly property bool chosen: parent.parent.mode === modelData[0]
                                            width: choiceText.implicitWidth
                                            height: 24
                                            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                                id: choiceText
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: modelData[1].toUpperCase()
                                                color: parent.chosen ? Theme.accent() : (choiceMouse.containsMouse ? Theme.text() : Theme.dim())
                                                font.family: Theme.display
                                                font.pixelSize: 12
                                                font.weight: Font.Bold
                                                font.letterSpacing: 1
                                            }
                                            Rectangle { visible: parent.chosen; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.accent() }
                                            PressArea {
                                                id: choiceMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Streams.setSponsorMode(parent.parent.parent.modelData[0], modelData[0])
                                            }
                                            Accessible.role: Accessible.RadioButton
                                            Accessible.name: modelData[1]
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Hint { text: "Skips or marks the parts of YouTube videos that viewers flagged. Asks sponsor.ajay.app with only the first four characters of the video's hash, so it never learns which video plays. Segments: SponsorBlock, CC BY-NC-SA 4.0." }
                    }

                    Column {
                    visible: parent.part === "jellyfin"
                    width: parent.width
                    spacing: 10
                    readonly property var jf: Jellyfin.account.length > 0 ? JSON.parse(Jellyfin.account) : null
                    Label { text: "Jellyfin server" }
                    JellyfinSignIn { visible: !parent.jf; width: parent.width }
                    Item {
                        visible: !!parent.jf
                        width: parent.width
                        height: 34
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                text: parent.parent.parent.jf ? "Signed in as " + parent.parent.parent.jf.user + " on " + parent.parent.parent.jf.serverName : ""
                                color: Theme.accent()
                                font.family: Theme.body
                                font.pixelSize: 13
                            }
                            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                text: parent.parent.parent.jf ? parent.parent.parent.jf.server : ""
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 11
                            }
                        }
                        TextButton { anchors.right: parent.right; text: "Sign out"; danger: true; onClicked: Jellyfin.signOut() }
                    }
                    Hint {
                        visible: !!parent.jf
                        text: "Signing out tells your server to forget this PC's key, and deletes it here."
                    }
                    Item { width: 1; height: 4 }
                    OnOff {
                        width: parent.width
                        text: "Skip intros and credits by themselves"
                        on: Jellyfin.autoSkip
                        onToggled: Jellyfin.saveAutoSkip(!Jellyfin.autoSkip)
                    }
                    OnOff {
                        width: parent.width
                        text: "Play a show's next episode"
                        on: Jellyfin.autoNext
                        onToggled: Jellyfin.saveAutoNext(!Jellyfin.autoNext)
                    }
                    Hint { text: "Only a server in your home network (192.168.x.x, 10.x.x.x, 172.16-31.x.x, localhost, nas.local) is ever asked; anything else is refused before it is tried, and nothing goes through a proxy. Your server learns what plays and how far, so Continue watching is right in every Jellyfin app." }
                    }

                    Column {
                    visible: parent.part === "sync"
                    width: parent.width
                    spacing: 10
                    readonly property var acc: TvSync.account.length > 0 ? JSON.parse(TvSync.account) : null
                    readonly property var last: TvSync.last.length > 0 ? JSON.parse(TvSync.last) : null
                    readonly property bool busy: TvSync.state === "busy"
                    readonly property string problem: busy ? "" : TvSync.state
                    function ago(t) {
                        const s = Math.max(0, Math.round(Date.now() / 1000 - t))
                        return s < 60 ? "just now" : s < 3600 ? Math.round(s / 60) + " min ago" : s < 86400 ? Math.round(s / 3600) + " h ago" : new Date(t * 1000).toLocaleDateString()
                    }
                    Label { text: "Sync server" }
                    Column {
                        visible: !parent.acc
                        width: parent.width
                        spacing: 8
                        NameField { id: syncServer; width: parent.width; placeholder: "Server, e.g. http://unraid.local:8765 or http://100.x.y.z:8765"; maxLength: 200; onAccepted: syncKey.forceActiveFocus() }
                        NameField { id: syncKey; width: parent.width; placeholder: "This PC's device key (gc-tv-sync add-device …)"; secret: true; maxLength: 200; onAccepted: syncGo.clicked() }
                        TextButton {
                            id: syncGo
                            text: parent.parent.busy ? "Connecting…" : "Connect"
                            onClicked: { if (!parent.parent.busy) { TvSync.connectTo(syncServer.text, syncKey.text); syncKey.text = "" } }
                        }
                    }
                    Item {
                        visible: !!parent.acc
                        width: parent.width
                        height: 34
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                text: parent.parent.parent.acc ? "Profile " + parent.parent.parent.acc.profile + " as " + parent.parent.parent.acc.device : ""
                                color: Theme.accent()
                                font.family: Theme.body
                                font.pixelSize: 13
                            }
                            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                text: parent.parent.parent.acc ? parent.parent.parent.acc.server : ""
                                color: Theme.dim()
                                font.family: Theme.body
                                font.pixelSize: 11
                            }
                        }
                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            TextButton { text: parent.parent.parent.busy ? "Syncing…" : "Sync now"; onClicked: TvSync.syncNow() }
                            TextButton { text: "Disconnect"; danger: true; onClicked: TvSync.disconnect() }
                        }
                    }
                    Hint {
                        visible: !!parent.acc && !!parent.last
                        text: parent.last ? "Last sync " + parent.ago(parent.last.at) + (parent.last.sent || parent.last.received ? " · " + parent.last.sent + " sent, " + parent.last.received + " received" : "") : ""
                    }
                    Hint { visible: parent.problem.length > 0; text: parent.problem; color: Theme.red }
                    OnOff {
                        visible: !!parent.acc
                        width: parent.width
                        text: "Sync by itself"
                        on: !!parent.acc && parent.acc.auto
                        onToggled: TvSync.setAuto(!parent.acc.auto)
                    }
                    OnOff {
                        visible: !!parent.acc
                        width: parent.width
                        text: "Share my Twitch follows"
                        on: !!parent.acc && parent.acc.follows
                        onToggled: TvSync.setFollows(!parent.acc.follows)
                    }
                    Hint { text: "Shares YouTube channels and groups, playlists, what you watched and where it stopped, hidden channels and words, and Twitch favorites with your own sync server (gc-tv-sync), so the phone app sees the same. By itself: at the start, 20 s after a change and every 5 minutes. Twitch follows are read from Twitch at most every 6 hours, only while you are signed in there." }
                    Hint { text: "Only a server in your home network or on Tailscale is ever asked; the server itself never asks YouTube or Twitch. The key stays in a file on this PC that only you can read." }
                    }

                    Column {
                    visible: parent.part === "videos"
                    width: parent.width
                    spacing: 10
                    OnOff {
                        width: parent.width
                        text: "Hardware decoding"
                        on: Streams.hwdec
                        onToggled: Streams.saveHwdec(!Streams.hwdec)
                    }
                    Hint { text: "On: the graphics card unpacks the videos. The processor has less to do, and the video takes some video memory (a few hundred MB for a stream). Off: the processor does it, which leaves the video memory to the game but costs processor time. Changes take hold at once." }
                    Item { width: 1; height: 4 }
                    Dropdown {
                        width: parent.width
                        z: 29
                        label: "Video loudness"
                        options: [{ id: "0", name: "Normal" }, { id: "3", name: "+3 dB" }, { id: "6", name: "+6 dB" }, { id: "9", name: "+9 dB" }]
                        current: String(Streams.videoBoost)
                        onChosen: (id) => Streams.saveVideoBoost(parseInt(id))
                    }
                    Hint { text: "Streams and videos are mixed quieter than radio stations: this makes Twitch, YouTube and Jellyfin louder, the radio stays as it is. +6 dB sounds about twice as loud as Normal; very loud videos can distort at +9 dB. Changes take hold at once." }
                    OnOff {
                        width: parent.width
                        text: "Even out loudness"
                        on: Streams.evenLoudness
                        onToggled: Streams.saveEvenLoudness(!Streams.evenLoudness)
                    }
                    Hint { text: "Quiet videos and quiet passages get louder, loud ones softer, as they play: one stream sounds much like the next. Costs mpv a little processor time. Changes take hold at once." }
                    OnOff {
                        width: parent.width
                        text: "Close the player when nothing follows"
                        on: Streams.closeAtEnd
                        onToggled: Streams.saveCloseAtEnd(!Streams.closeAtEnd)
                    }
                    Hint { text: "On: a video window closes by itself at the end of a video, a past broadcast, an episode or a stream, unless something follows (the next in a playlist played through, AUTOPLAY's next video, Jellyfin's next episode). Closing ends its mpv, as the close button does." }
                    // The video player's pointer and keys (MN, 2026-11-18): how long the
                    // pointer waits in full screen, the keys on or off, the steps, and
                    // each key (a click on it, then the new key; Esc stops).
                    Column {
                        id: pk
                        width: parent.width
                        spacing: 10
                        readonly property var prefs: PK.prefs(Streams.player)
                        property string recording: nativeWindow.demo.indexOf("recordkey") >= 0 ? "mute" : ""
                        property string note: ""
                        function save(change) {
                            const p = PK.prefs(Streams.player)
                            change(p)
                            Streams.savePlayer(JSON.stringify(p))
                        }
                        function nameOf(id) {
                            const a = PK.ACTIONS.find((x) => x.id === id)
                            return a ? a.name : ""
                        }
                        function take(seq) {
                            const id = recording
                            const other = PK.takenBy(prefs, seq, id)
                            if (other === "fixed") { note = PK.shown(seq) + " is fixed (0 to 9 jump, Esc leaves full screen)"; return }
                            if (other.length > 0) { note = PK.shown(seq) + " already does: " + nameOf(other); return }
                            recording = ""
                            note = ""
                            save((p) => { p.key_map[id] = [seq] })
                        }
                        Item { width: 1; height: 4 }
                        Label { text: "HDR" }
                        OnOff {
                            width: parent.width
                            text: "HDR video"
                            on: pk.prefs.hdr
                            onToggled: pk.save((p) => { p.hdr = !p.hdr })
                        }
                        OnOff {
                            visible: pk.prefs.hdr
                            width: parent.width
                            text: "    YouTube"
                            on: pk.prefs.hdr_youtube
                            onToggled: pk.save((p) => { p.hdr_youtube = !p.hdr_youtube })
                        }
                        OnOff {
                            visible: pk.prefs.hdr
                            width: parent.width
                            text: "    Jellyfin"
                            on: pk.prefs.hdr_jellyfin
                            onToggled: pk.save((p) => { p.hdr_jellyfin = !p.hdr_jellyfin })
                        }
                        OnOff {
                            visible: pk.prefs.hdr
                            width: parent.width
                            text: "    Twitch"
                            on: pk.prefs.hdr_twitch
                            onToggled: pk.save((p) => { p.hdr_twitch = !p.hdr_twitch })
                        }
                        Hint { text: "The picture lies on a surface of its own under the player window, so an HDR video shows in HDR when HDR is on in KDE's display settings. Where that can't work, the player draws as before by itself. Above: the sources it may come on for. The player's bar shows a gold HDR while an HDR video shows in HDR. Changes take hold in the next video window." }
                        Item {
                            width: parent.width
                            height: 34
                            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                anchors.verticalCenter: parent.verticalCenter
                                text: "HDR test picture"
                                color: Theme.textSoft()
                                font.family: Theme.body
                                font.pixelSize: 13
                            }
                            TextButton { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: "Show"; onClicked: settings.hdrTestRequested() }
                        }
                        Hint { text: "Grey patches from 203 to 1900 nits on an HDR surface of the overlay's own. With HDR on in KDE's display settings, the bright ones glow brighter than the white of the overlay's text; without it they all look alike above 200 nits. The findings go to the log." }
                        Label { text: "Pointer and keys" }
                        Dropdown {
                            width: parent.width
                            z: 28
                            label: "Hide the pointer in full screen after"
                            options: [{ id: "0", name: "Never" }, { id: "3", name: "3 s" }, { id: "5", name: "5 s" },
                                      { id: "10", name: "10 s" }, { id: "20", name: "20 s" }]
                            current: String(pk.prefs.hide_pointer)
                            onChosen: (id) => pk.save((p) => { p.hide_pointer = parseInt(id) })
                        }
                        Hint { text: "In full screen, the pointer and the player's bars go when the mouse stands still this long; moving it brings them back." }
                        OnOff {
                            width: parent.width
                            text: "Player keys"
                            on: pk.prefs.keys
                            onToggled: pk.save((p) => { p.keys = !p.keys })
                        }
                        Hint { text: "The keys work after a click into a video window, and in full screen. While a video window has them, the game gets no keys: a click into the game gives them back." }
                        OnOff {
                            width: parent.width
                            text: "Mouse wheel changes the volume"
                            on: pk.prefs.wheel_volume
                            onToggled: pk.save((p) => { p.wheel_volume = !p.wheel_volume })
                        }
                        Dropdown {
                            visible: pk.prefs.keys
                            width: parent.width
                            z: 27
                            label: "Step for " + PK.shown("Left") + " and " + PK.shown("Right")
                            options: [{ id: "5", name: "5 s" }, { id: "10", name: "10 s" }, { id: "15", name: "15 s" }, { id: "30", name: "30 s" }]
                            current: String(pk.prefs.seek_step)
                            onChosen: (id) => pk.save((p) => { p.seek_step = parseInt(id) })
                        }
                        Hint {
                            visible: pk.prefs.keys || pk.prefs.wheel_volume
                            text: "Volume step (" + pk.prefs.volume_step + " %): Settings → Display, one value for every volume."
                        }
                        // Takes the next key while one is being changed.
                        Item {
                            id: catcher
                            width: 1
                            height: 1
                            focus: pk.recording.length > 0
                            onFocusChanged: if (focus) forceActiveFocus()
                            Keys.onPressed: (e) => {
                                e.accepted = true
                                if (e.key === Qt.Key_Escape) { pk.recording = ""; pk.note = ""; return }
                                const seq = PK.sequenceOf(e.key, e.text, e.modifiers)
                                if (seq.length > 0) pk.take(seq)
                            }
                        }
                        Repeater {
                            model: pk.prefs.keys ? PK.ACTIONS : []
                            delegate: Item {
                                id: keyRow
                                required property var modelData
                                readonly property bool changing: pk.recording === modelData.id
                                readonly property bool changed: !!pk.prefs.key_map[modelData.id]
                                width: pk.width
                                height: 32
                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                                Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - keyBox.width - 12
                                    elide: Text.ElideRight
                                    text: keyRow.modelData.name
                                    color: Theme.textSoft()
                                    font.family: Theme.body
                                    font.pixelSize: 13
                                }
                                Rectangle {
                                    id: keyBox
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(90, keyText.implicitWidth + 20)
                                    height: 24
                                    color: keyMouse.containsMouse ? Theme.tint(0.12) : "transparent"
                                    border.color: keyRow.changing ? Theme.accent() : Theme.track
                                    Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                        id: keyText
                                        anchors.centerIn: parent
                                        text: keyRow.changing ? "PRESS A KEY…" : PK.keysOf(pk.prefs, keyRow.modelData.id).map(PK.shown).join(" / ").toUpperCase()
                                        color: keyRow.changing || keyRow.changed ? Theme.accent() : Theme.text()
                                        font.family: Theme.display
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                        font.letterSpacing: 1
                                    }
                                    PressArea {
                                        id: keyMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            pk.note = ""
                                            pk.recording = keyRow.changing ? "" : keyRow.modelData.id
                                            if (pk.recording.length > 0) catcher.forceActiveFocus()
                                        }
                                    }
                                    Accessible.role: Accessible.Button
                                    Accessible.name: "Change the key for " + keyRow.modelData.name
                                }
                            }
                        }
                        Hint {
                            visible: pk.prefs.keys
                            text: pk.note.length > 0 ? pk.note
                                : pk.recording.length > 0 ? "Press the new key for " + pk.nameOf(pk.recording) + " (Esc: keep the old one)."
                                : "Fixed: 0 to 9 jump to 0 % to 90 %, Esc leaves full screen. A click on a key changes it."
                            color: pk.note.length > 0 ? Theme.red : Theme.dim()
                        }
                        TextButton {
                            visible: pk.prefs.keys && Object.keys(pk.prefs.key_map).length > 0
                            text: "Reset keys"
                            onClicked: { pk.recording = ""; pk.note = ""; pk.save((p) => { p.key_map = {} }) }
                        }
                    }
                    }
                }

                // Shortcuts
                Column {
                    visible: settings.tab === "shortcuts"
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: settings.keys.filter((k) => !GameKeys.isGameKey(k.id))
                        delegate: Item {
                            required property var modelData
                            width: parent.width
                            height: 46
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.rowLine }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 120
                                Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: modelData.description
                                    color: Theme.text()
                                    font.family: Theme.body
                                    font.pixelSize: 13
                                }
                                Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: modelData.state === "bound" ? "Set in KDE"
                                        : modelData.state === "suggested" ? "Suggested, waiting for KDE"
                                        : modelData.state === "nokey" ? "KDE gave it no key: set one in System Settings"
                                        : "No shortcuts: " + modelData.state.replace("unavailable: ", "")
                                    color: modelData.state === "bound" || modelData.state === "suggested" ? Theme.dim() : Theme.red
                                    font.family: Theme.body
                                    font.pixelSize: 11
                                }
                            }
                            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.key.length > 0 ? modelData.key.toUpperCase() : "—"
                                color: Theme.accent()
                                font.family: Theme.display
                                font.pixelSize: 15
                                font.weight: Font.Bold
                                font.letterSpacing: 1
                            }
                        }
                    }
                    GameKeysSettings {
                        width: parent.width
                        keys: settings.keys
                        kept: settings.gameKeys
                        plugins: JSON.parse(Companion.plugins)
                        choices: keyChoices
                        game: nativeWindow.demo.indexOf("keys-aion2") >= 0 ? "aion2" : nativeWindow.demo.indexOf("keys-poe2") >= 0 ? "poe2" : GameKeys.gameOf(Games.runningKnown, Games.running)
                    }
                    Hint { text: "KDE keeps the keys themselves: change them in System Settings → Keyboard → Shortcuts → Game Companion." }
                    Item {
                        width: parent.width
                        height: 40
                        TextButton {
                            anchors.bottom: parent.bottom
                            text: "Open KDE shortcuts"
                            onClicked: Companion.openShortcutSettings()
                        }
                    }
                }

                // About
                Column {
                    visible: settings.tab === "about"
                    width: parent.width
                    spacing: 8
                    Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                        text: "GAME COMPANION " + Companion.version().toUpperCase()
                        color: Theme.accent()
                        font.family: Theme.display
                        font.pixelSize: 16
                        font.weight: Font.Bold
                        font.letterSpacing: 2
                    }
                    Hint { text: "One overlay for every game on Linux. Free software under the GNU GPL 3.0." }
                    Hint { text: "The overlay works without the internet. It goes online only for the radio you play, Twitch and YouTube in Streams, SponsorBlock when you switch it on, and to look for its own updates on GitHub." }
                    Hint { text: "Fonts: Rajdhani by the Indian Type Foundry and Inter by The Inter Project Authors, both under the SIL Open Font License 1.1." }
                }
                }
            }
            WheelScroll { flick: scroller }
            // The bar on the right: shows where the page is, and drags it.
            Rectangle {
                id: track
                visible: scroller.scrolls
                x: parent.width - 4
                width: 4
                height: scroller.height
                color: Theme.trackDark
                Rectangle {
                    id: thumb
                    width: parent.width
                    height: Math.max(30, track.height * scroller.height / Math.max(1, scroller.contentHeight))
                    y: (track.height - height) * scroller.contentY / Math.max(1, scroller.contentHeight - scroller.height)
                    color: thumbDrag.pressed || thumbDrag.containsMouse ? Theme.accent() : Theme.track
                }
                MouseArea {
                    id: thumbDrag
                    x: -6
                    width: track.width + 8
                    height: track.height
                    hoverEnabled: true
                    function scrollTo(my) {
                        const room = scroller.contentHeight - scroller.height
                        const f = (my - thumb.height / 2) / Math.max(1, track.height - thumb.height)
                        scroller.contentY = Math.max(0, Math.min(room, f * room))
                    }
                    onPressed: (m) => scrollTo(m.y)
                    onPositionChanged: (m) => { if (pressed) scrollTo(m.y) }
                }
            }
        }
    }

    // A line of the overlay map's settings: its name, then its choices.
    component VoiceLine: Row {
        property string label
        default property alias content: line.data
        width: parent ? parent.width : 400
        spacing: 10
        Text { style: Text.Outline; styleColor: Theme.shadow
            width: 130
            height: 24
            verticalAlignment: Text.AlignVCenter
            text: parent.label
            color: Theme.muted()
            font.family: Theme.body
            font.pixelSize: 12
        }
        Flow { id: line; width: parent.width - 140; spacing: 6 }
    }

    component OverlayLine: Row {
        property string label
        default property alias content: holder.data
        width: parent ? parent.width : 400
        spacing: 10
        Text { style: Theme.textStyle(); styleColor: Theme.shadow
            width: 92
            height: 24
            verticalAlignment: Text.AlignVCenter
            text: parent.label
            color: Theme.muted()
            font.family: Theme.body
            font.pixelSize: 12
        }
        Flow { id: holder; width: parent.width - 102; spacing: 6 }
    }

    Component { id: overlayComponent; OverlaySettings { map: settings.mapSource } }
    Component { id: timersComponent; ScheduleSettings { store: settings.timerStore } }
    Component { id: priceComponent; PriceSettings { store: settings.priceStore } }

    // The Event Timers' settings (canvas board T3): where the times come
    // from, and how alerts show.
    component ScheduleSettings: Column {
        id: sch
        property var store
        readonly property var p: store.prefs
        spacing: 8
        OverlayLine {
            label: "The game"
            Chip { text: sch.p.game ? "On" : "Off"; on: sch.p.game; onClicked: sch.store.change({ game: !sch.p.game }) }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow
                width: parent.width - 60; wrapMode: Text.WordWrap; topPadding: 4
                text: "boss times when you open a map; read only"; color: Theme.dim(); font.family: Theme.body; font.pixelSize: 12 }
        }
        OverlayLine {
            label: "Fixed times"
            Chip { text: sch.p.fixed ? "On" : "Off"; on: sch.p.fixed; onClicked: sch.store.change({ fixed: !sch.p.fixed }) }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow
                width: parent.width - 60; wrapMode: Text.WordWrap; topPadding: 4
                text: "events and scheduled bosses from the game's tables; offline"; color: Theme.dim(); font.family: Theme.body; font.pixelSize: 12 }
        }
        OverlayLine {
            label: "Aion 2 Timers"
            Chip { text: sch.p.a2t ? "On" : "Off"; on: sch.p.a2t; onClicked: { sch.store.change({ a2t: !sch.p.a2t }); if (sch.store.prefs.a2t) sch.store.refreshFeed(true) } }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow
                width: parent.width - 60; wrapMode: Text.WordWrap
                text: "aion2timers.com (by HomelessGuyNABox) fills in the maps you haven't opened: one request every 5 minutes while the Schedule is open, else every 15 while a boss alert waits. Asks with your server's name only."
                    + (sch.store.serverSlug() ? " (" + sch.store.serverSlug() + ")" : "")
                color: Theme.dim(); font.family: Theme.body; font.pixelSize: 12 }
        }
        OverlayLine {
            label: "Server time"
            Chip { text: "From my server"; on: sch.p.region === "auto"; onClicked: sch.store.change({ region: "auto" }) }
            Repeater {
                model: [1, 2, 3, 4, 5]
                delegate: Chip {
                    required property int modelData
                    text: TK.REGIONS[modelData].name
                    on: sch.p.region !== "auto" && Number(sch.p.region) === modelData
                    onClicked: sch.store.change({ region: modelData })
                }
            }
        }
        OverlayLine {
            label: "Alert"
            Repeater {
                model: [1, 3, 5, 10, 15]
                delegate: Chip {
                    required property int modelData
                    text: modelData + " min before"
                    on: sch.p.lead === modelData
                    onClicked: sch.store.change({ lead: modelData })
                }
            }
            Chip { text: "Also as it starts"; on: sch.p.atStart; onClicked: sch.store.change({ atStart: !sch.p.atStart }) }
        }
        OverlayLine {
            label: "Show"
            Chip { text: "Banner"; on: sch.p.banner; onClicked: sch.store.change({ banner: !sch.p.banner }) }
            Chip { text: "Voice"; on: sch.p.voice; visible: Aion2.canSpeak() || sch.p.voice; onClicked: sch.store.change({ voice: !sch.p.voice }) }
            Chip { text: "Also while AION 2 is closed"; on: sch.p.closed; onClicked: sch.store.change({ closed: !sch.p.closed }) }
        }
        OverlayLine {
            label: "Sound"
            Chip { text: "None"; on: sch.p.sound === "none"; onClicked: sch.store.change({ sound: "none" }) }
            Repeater {
                model: ["chime", "bell", "ping", "gong", "soft"]
                delegate: Chip {
                    required property string modelData
                    text: modelData
                    on: sch.p.sound === modelData
                    onClicked: { sch.store.change({ sound: modelData }); Aion2.chime(modelData, sch.p.volume) }
                }
            }
        }
        OverlayLine {
            label: "Volume"
            HudSlider {
                width: 150
                from: 0
                to: 100
                value: sch.p.volume
                wheel: true
                onMoved: (v) => { sch.store.change({ volume: Math.round(v) }); Aion2.chime(sch.p.sound === "none" ? "chime" : sch.p.sound, Math.round(v)) }
            }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow
                height: 24; verticalAlignment: Text.AlignVCenter
                text: sch.p.volume + " %"; color: Theme.accent(); font.family: Theme.body; font.pixelSize: 12 }
        }
        OverlayLine {
            label: ""
            Chip { text: "Forget this server's boss times"; onClicked: sch.store.forget() }
        }
    }

    // The overlay map's settings (canvas board O2Settings): on, size,
    // opacity, marks, what it shows, where it hides, places 1 to 3.
    component OverlaySettings: Column {
        id: ovs
        property var map
        readonly property var o: map.settings.overlay
        spacing: 8
        OverlayLine {
            label: "Overlay map"
            Chip { text: ovs.o.on ? "Shown over the game" : "Off"; on: ovs.o.on; onClicked: ovs.map.toggleOverlay() }
        }
        OverlayLine {
            label: "Size"
            Repeater {
                model: ["s", "m", "l", "xl"]
                delegate: Chip {
                    required property string modelData
                    text: modelData
                    on: ovs.o.w <= 0 && ovs.o.size === modelData
                    onClicked: ovs.map.changeOverlay({ size: modelData, w: 0, slot: -1 })
                }
            }
        }
        OverlayLine {
            label: "Opacity"
            HudSlider {
                width: 150
                from: 0.1
                to: 1
                value: ovs.o.opacity
                onChanging: (v) => ovs.map.changeOverlay({ opacity: v })
                onMoved: (v) => ovs.map.changeOverlay({ opacity: v })
            }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow
                height: 24
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.StyledText
                text: Math.round(ovs.o.opacity * 100) + " % <font color='" + Theme.dim() + "'>(marks stay solid)</font>"
                color: Theme.accent()
                font.family: Theme.body
                font.pixelSize: 12
            }
        }
        OverlayLine {
            label: "Marks"
            Repeater {
                model: [1, 1.25, 1.5, 1.75]
                delegate: Chip {
                    required property real modelData
                    text: Math.round(modelData * 100) + " %"
                    on: Math.abs(ovs.o.markScale - modelData) < 0.01
                    onClicked: ovs.map.changeOverlay({ markScale: modelData })
                }
            }
        }
        OverlayLine {
            label: "Shows"
            Chip { text: "The Map's layers"; on: !ovs.o.own; onClicked: ovs.map.changeOverlay({ own: false }) }
            Chip { text: "Own choice"; on: ovs.o.own; onClicked: ovs.map.changeOverlay({ own: true }) }
        }
        OverlayLine {
            visible: ovs.o.own
            label: ""
            Repeater {
                model: [["pets", "Pets"], ["monsters", "Monsters"], ["gather", "Gathering"], ["cubes", "Hidden Cubes"], ["monoliths", "Feathers"],
                        ["kibelisks", "Kibelisks"], ["places", "Places"], ["services", "Services"], ["quests", "Quests"], ["npcs", "NPCs"]]
                delegate: Chip {
                    required property var modelData
                    text: modelData[1]
                    on: !!ovs.o.layers[modelData[0]]
                    onClicked: {
                        const l = Object.assign({}, ovs.o.layers)
                        l[modelData[0]] = !l[modelData[0]]
                        ovs.map.changeOverlay({ layers: l })
                    }
                }
            }
        }
        OverlayLine {
            label: "Pets"
            Chip { text: "Line for the pet you farm"; on: ovs.o.farm !== false; onClicked: ovs.map.changeOverlay({ farm: ovs.o.farm === false }) }
        }
        OverlayLine {
            label: "Hide in"
            Repeater {
                model: [["instance", "Dungeons"], ["arena", "Arena"], ["abyss", "Abyss"]]
                delegate: Chip {
                    required property var modelData
                    text: modelData[1]
                    on: !!ovs.o.hideIn[modelData[0]]
                    onClicked: {
                        const h = Object.assign({}, ovs.o.hideIn)
                        h[modelData[0]] = !h[modelData[0]]
                        ovs.map.changeOverlay({ hideIn: h })
                    }
                }
            }
        }
        OverlayLine {
            label: "Places"
            Repeater {
                model: 3
                delegate: Rectangle {
                    id: slotBox
                    required property int index
                    readonly property bool kept: !!ovs.o.slots[index]
                    readonly property bool current: ovs.o.slot === index
                    property bool justKept: false
                    width: 34
                    height: 24
                    color: current ? Theme.tint(0.14) : slotMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                    border.color: current || justKept ? Theme.accent() : Theme.edge
                    opacity: kept || justKept ? 1 : 0.6
                    Text { style: Theme.textStyle(); styleColor: Theme.shadow
                        anchors.centerIn: parent
                        text: slotBox.justKept ? "✓" : String(slotBox.index + 1)
                        color: slotBox.current || slotBox.justKept ? Theme.accent() : Theme.muted()
                        font.family: Theme.display
                        font.pixelSize: 11
                        font.weight: Font.Bold
                    }
                    Timer { id: slotKeptTimer; interval: 900; onTriggered: slotBox.justKept = false }
                    PressArea {
                        id: slotMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: (mouse) => {
                            if (mouse.button === Qt.RightButton) { ovs.map.keepSlot(slotBox.index); slotBox.justKept = true; slotKeptTimer.restart() }
                            else ovs.map.useSlot(slotBox.index)
                        }
                    }
                    Accessible.role: Accessible.Button
                    Accessible.name: "Place " + (index + 1) + " (right-click: keep where it is now)"
                }
            }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow
                height: 24
                verticalAlignment: Text.AlignVCenter
                text: "right-click keeps where it is now"
                color: Theme.dim()
                font.family: Theme.body
                font.pixelSize: 11
            }
        }
        OverlayLine {
            label: "Shortcut"
            Rectangle {
                width: keyText.implicitWidth + 16
                height: 24
                color: "transparent"
                border.color: Theme.edge
                Text { style: Theme.textStyle(); styleColor: Theme.shadow
                    id: keyText
                    anchors.centerIn: parent
                    text: (GameKeys.keyFor(settings.keys, settings.gameKeys, "aion2", "aion2.overlay") || "—").toUpperCase()
                    color: Theme.textSoft()
                    font.family: Theme.display
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.letterSpacing: 1
                }
            }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow
                width: parent.width - keyText.implicitWidth - 24
                topPadding: 4
                wrapMode: Text.WordWrap
                text: "or right-click MAP in the game row. KDE keeps the keys (Shortcuts tab)."
                color: Theme.dim()
                font.family: Theme.body
                font.pixelSize: 11
            }
        }
    }

    // A small framed switch: its text in the accent while on.
    component SmallToggle: Rectangle {
        id: smallToggle
        property string text
        property bool on: false
        property string tip: ""
        signal clicked
        height: 26
        color: smallMouse.containsMouse && enabled ? Theme.tint(0.12) : "transparent"
        border.color: on ? Theme.accent() : Theme.track
        Text { style: Theme.textStyle(); styleColor: Theme.shadow
            anchors.centerIn: parent
            text: smallToggle.text
            color: smallToggle.on ? Theme.accent() : Theme.dim()
            font.family: Theme.display
            font.pixelSize: 11
            font.weight: Font.Bold
            font.letterSpacing: 1.5
        }
        PressArea {
            id: smallMouse
            anchors.fill: parent
            enabled: smallToggle.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: smallToggle.clicked()
        }
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.description: tip
    }

    component Tab: Item {
        property string name
        property string label
        width: tabText.implicitWidth
        height: 32
        readonly property bool current: settings.tab === name
        Text { style: Theme.textStyle(); styleColor: Theme.shadow;
            id: tabText
            anchors.verticalCenter: parent.verticalCenter
            text: parent.label.toUpperCase()
            color: parent.current ? Theme.accent() : (tabMouse.containsMouse ? Theme.text() : Theme.muted())
            font.family: Theme.display
            font.pixelSize: 13
            font.weight: Font.Bold
            font.letterSpacing: 1.5
        }
        Rectangle {
            visible: parent.current
            anchors.bottom: parent.bottom
            width: parent.width
            height: 2
            color: Theme.accent()
        }
        PressArea {
            id: tabMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: settings.tab = parent.name
        }
        Accessible.role: Accessible.PageTab
        Accessible.name: label
    }
    component Label: Text { style: Theme.textStyle(); styleColor: Theme.shadow;
        text: ""
        color: Theme.text()
        font.family: Theme.display
        font.pixelSize: 13
        font.weight: Font.Bold
        font.letterSpacing: 1.5
        Component.onCompleted: text = text.toUpperCase()
    }
    component NameField: Rectangle {
        property alias text: input.text
        property string placeholder: ""
        property bool secret: false
        property int maxLength: 40
        // Long text wraps onto more lines instead of scrolling out of sight.
        property bool wrap: false
        signal accepted
        function forceActiveFocus() { input.forceActiveFocus() }
        height: wrap ? Math.max(34, input.contentHeight + 16) : 34
        color: "#1b1a20"
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: input.activeFocus ? Theme.accent() : Theme.edge }
        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            wrapMode: parent.wrap ? TextInput.WrapAtWordBoundaryOrAnywhere : TextInput.NoWrap
            color: Theme.text()
            selectionColor: Theme.accent()
            selectedTextColor: "#0c0c0f"
            font.family: Theme.body
            font.pixelSize: 13
            maximumLength: parent.maxLength
            echoMode: parent.secret ? TextInput.Password : TextInput.Normal
            clip: true
            onAccepted: parent.accepted()
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                anchors.verticalCenter: parent.verticalCenter
                visible: input.text.length === 0
                text: parent.parent.placeholder
                color: Theme.dim()
                font: input.font
            }
            Accessible.name: parent.placeholder
        }
    }
    // A choice that is on or off: its name, ON/OFF in the accent, a click switches.
    component OnOff: Item {
        id: onOff
        property string text
        property bool on: false
        signal toggled
        height: 30
        Text { style: Theme.textStyle(); styleColor: Theme.shadow;
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 70
            elide: Text.ElideRight
            text: onOff.text
            color: Theme.textSoft()
            font.family: Theme.body
            font.pixelSize: 13
        }
        Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 56
            height: 26
            color: onOffMouse.containsMouse ? Theme.tint(0.12) : "transparent"
            border.color: onOff.on ? Theme.accent() : Theme.track
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                anchors.centerIn: parent
                text: onOff.on ? "ON" : "OFF"
                color: onOff.on ? Theme.accent() : Theme.dim()
                font.family: Theme.display
                font.pixelSize: 12
                font.weight: Font.Bold
                font.letterSpacing: 1.5
            }
        }
        PressArea {
            id: onOffMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: onOff.toggled()
        }
        Accessible.role: Accessible.CheckBox
        Accessible.name: onOff.text
        Accessible.checked: onOff.on
    }
    // A slider from `from` to 100 %, with its value in the accent beside it.
    component Level: Row {
        id: level
        property real from: 0
        property real value: 1
        signal changing(real value)
        signal moved(real value)
        width: parent ? parent.width : 300
        spacing: 12
        HudSlider {
            width: parent.width - 60
            from: level.from
            to: 1
            value: level.value
            onChanging: (v) => level.changing(v)
            onMoved: (v) => level.moved(v)
        }
        Text { style: Theme.textStyle(); styleColor: Theme.shadow;
            text: Math.round(level.value * 100) + " %"
            color: Theme.accent()
            font.family: Theme.display
            font.pixelSize: 15
            font.weight: Font.Bold
        }
    }
    // P1 to P3: a click jumps to the kept value, a long press or a right
    // click keeps the current one. The one matching now is gold.
    component Presets: Row {
        id: presets
        property string kind
        property var values: []
        property real current: 0
        signal picked(real value)
        spacing: 8
        Repeater {
            model: presets.values.length
            delegate: Rectangle {
                id: preset
                required property int index
                readonly property real value: presets.values[index]
                readonly property bool on: Math.abs(value - presets.current) < 0.005
                property bool kept: false
                width: 74
                height: 28
                color: presetMouse.containsMouse ? Theme.tint(0.12) : "transparent"
                border.color: on || kept ? Theme.accent() : Theme.track
                Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                    anchors.centerIn: parent
                    text: preset.kept ? "KEPT" : "P" + (preset.index + 1) + "  " + Math.round(preset.value * 100) + " %"
                    color: preset.on || preset.kept ? Theme.accent() : Theme.muted()
                    font.family: Theme.display
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    font.letterSpacing: 1
                }
                Timer { id: keptTimer; interval: 900; onTriggered: preset.kept = false }
                PressArea {
                    id: presetMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    pressAndHoldInterval: 600
                    property bool held: false
                    function keep() {
                        Companion.savePreset(presets.kind, preset.index, presets.current)
                        preset.kept = true
                        keptTimer.restart()
                    }
                    onPressed: held = false
                    onPressAndHold: { held = true; keep() }
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton) keep()
                        else if (!held) presets.picked(preset.value)
                    }
                }
                Accessible.role: Accessible.Button
                Accessible.name: "Preset " + (index + 1)
            }
        }
    }
    component Hint: Text { style: Theme.textStyle(); styleColor: Theme.shadow;
        width: parent ? parent.width : 300
        wrapMode: Text.WordWrap
        color: Theme.dim()
        font.family: Theme.body
        font.pixelSize: 12
        lineHeight: 1.15
    }
}
