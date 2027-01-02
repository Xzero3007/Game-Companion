import QtQuick
import GameCompanion
import "theme.js" as Theme
import "plugins.js" as Plugins
import "gamekeys.js" as GameKeys
import "aion2"
import "poe2"

// The overlay: every part (the bar, the player row, each panel, each
// video) in a small window of its own on the overlay layer (Surface), as
// big as the part; the rest of the screen is the game's. Locked, only the
// lock button takes clicks. Parts are placed in screen coordinates.
// The root is no Item (see Overlay.qml).
Overlay {
    id: root
    readonly property real width: nativeWindow.screenWidth
    readonly property real height: nativeWindow.screenHeight

    property bool settingsOpen: false
    property bool radioOpen: false
    property bool streamsOpen: false
    property bool soundOpen: false
    property bool soundRowOpen: false
    property bool gamesOpen: false
    property bool dpsOpen: false
    property bool mapOpen: false
    property bool marketOpen: false
    property bool charactersOpen: false
    property bool scheduleOpen: false
    property bool bossOpen: false
    property bool lootOpen: false
    property bool armoryOpen: false
    property bool sessionOpen: false
    /// The person closed the DPS panel: it stays closed when AION 2 starts.
    property bool dpsClosed: false
    /// The game id AION 2 runs under (its module stops when that one ends).
    property string aionId: ""
    function aionStarted(id) {
        aionId = id
        // The package and its meter can be switched off (Settings → Plugins).
        if (!Plugins.loads(plugins, "aion2")) return
        if (!["aion2.dps", "aion2.map", "aion2.market", "aion2.characters", "aion2.timers", "aion2.boss", "aion2.inventory", "aion2.closet", "aion2.shugo", "aion2.armory"].some((id) => Plugins.choice(plugins, id).on)) return
        Aion2.start()
        if (!dpsClosed && Plugins.inBar(plugins, "aion2.dps")) dpsOpen = true
    }
    readonly property var plugins: JSON.parse(Companion.plugins)
    /// The AION 2 package and its Map are switched on (Settings → Plugins).
    readonly property bool mapUsable: Plugins.loads(plugins, "aion2") && Plugins.choice(plugins, "aion2.map").on
    readonly property var keys: JSON.parse(Companion.shortcuts)
    readonly property var pins: JSON.parse(Companion.pins)

    // On screen: with the hub, or pinned while it is hidden.
    function onScreen(id) { return Companion.shown || pins.indexOf(id) >= 0 || rowShown.indexOf(id) >= 0 }

    // Panels opened from the pinned game row while the hub is hidden: they
    // show although they are not pinned, until the hub is shown or hidden
    // again (MN: with the bar hidden, the row's buttons opened nothing).
    property var rowShown: []
    function fromRow(id, open) {
        if (onScreen(id)) return !open
        rowShown = rowShown.concat([id])
        return true
    }
    Connections {
        target: Companion
        function onShownChanged() { root.rowShown = [] }
    }

    function keyOf(id) {
        for (const k of keys) if (k.id === id) return k.key
        return ""
    }

    // Layouts: which panels are open (Settings itself is not part of one).
    function openPanels() {
        const ids = []
        if (gamesOpen) ids.push("games")
        if (dpsOpen) ids.push("dps")
        if (mapOpen) ids.push("map")
        if (marketOpen) ids.push("market")
        if (charactersOpen) ids.push("characters")
        if (scheduleOpen) ids.push("schedule")
        if (bossOpen) ids.push("boss")
        if (lootOpen) ids.push("loot")
        if (armoryOpen) ids.push("armory")
        if (sessionOpen) ids.push("poe2-session")
        if (radioOpen) ids.push("radio")
        if (streamsOpen) ids.push("streams")
        if (soundOpen) ids.push("sound")
        if (soundRowOpen) ids.push("sound-row")
        return ids
    }
    function openFrom(ids) {
        gamesOpen = ids.indexOf("games") >= 0
        dpsOpen = ids.indexOf("dps") >= 0
        mapOpen = ids.indexOf("map") >= 0
        marketOpen = ids.indexOf("market") >= 0
        charactersOpen = ids.indexOf("characters") >= 0
        scheduleOpen = ids.indexOf("schedule") >= 0
        bossOpen = ids.indexOf("boss") >= 0
        lootOpen = ids.indexOf("loot") >= 0
        armoryOpen = ids.indexOf("armory") >= 0
        sessionOpen = ids.indexOf("poe2-session") >= 0
        radioOpen = ids.indexOf("radio") >= 0
        streamsOpen = ids.indexOf("streams") >= 0
        soundOpen = ids.indexOf("sound") >= 0
        soundRowOpen = ids.indexOf("sound-row") >= 0
    }

    // The open panels are kept, so an update or a restart brings back what
    // was open (MN: the DPS panel came back after every update, because
    // "closed by hand" was only remembered while the app ran).
    property bool keepsOpen: false
    readonly property string openState: JSON.stringify(openPanels()) + (dpsClosed ? "1" : "0")
    onOpenStateChanged: if (keepsOpen) keepOpen.restart()
    Timer {
        id: keepOpen
        interval: 500
        onTriggered: Companion.saveOpenPanels(JSON.stringify(root.openPanels()), root.dpsClosed)
    }
    function restoreOpen() {
        if (nativeWindow.demo.length > 0) return
        try {
            const kept = Companion.openPanels()
            if (kept.length > 0) {
                const k = JSON.parse(kept)
                openFrom(k.open || [])
                // The DPS panel opens when AION 2 starts, not with the app.
                if (!Aion2.active) dpsOpen = false
                dpsClosed = k.dpsClosed === true
            }
        } catch (e) { }
        // The desktop's layout, when there is one (a game that runs loads
        // its own over it).
        const desktop = Companion.loadDesktop()
        if (desktop.length > 0) {
            openFrom(JSON.parse(desktop))
            if (!Aion2.active) dpsOpen = false
        }
        keepsOpen = true
    }

    /// A YouTube video from Brave or the command line (src/browser_link.rs):
    /// plays in the YouTube player, shown even while the hub is hidden.
    function playFromBrave() {
        const id = Companion.takeVideo()
        if (id.length === 0) return
        Companion.log("brave", "playing a YouTube link")
        playYoutube(id, "", "", 0)
    }
    /// Plays a YouTube video over the game, also while the hub is hidden.
    function playYoutube(id, title, channel, start) {
        if (!onScreen(youtubeVideo.panelId)) rowShown = rowShown.concat([youtubeVideo.panelId])
        youtubeVideo.play({ kind: "youtube", id: id, title: title, name: channel, start: start })
    }

    Component.onCompleted: {
        restoreOpen()
        TvSync.begin()
        Qt.callLater(playFromBrave)
        const demo = nativeWindow.demo.split(",")
        if (demo.indexOf("unlocked") >= 0 && Companion.locked) Companion.toggleLocked()
        if (demo.indexOf("settings") >= 0) settingsOpen = true
        if (demo.indexOf("radio") >= 0) radioOpen = true
        if (demo.indexOf("sound") >= 0) soundOpen = true
        if (demo.indexOf("soundrow") >= 0) soundRowOpen = true
        // "ingames": the made-up library with a game running, panel closed.
        if (demo.indexOf("games") >= 0 && demo.indexOf("ingames") < 0) gamesOpen = true
        if (demo.indexOf("dps") >= 0) dpsOpen = true
        if (demo.indexOf("map") >= 0) mapOpen = true
        if (demo.indexOf("market") >= 0) marketOpen = true
        if (demo.indexOf("chars") >= 0) charactersOpen = true
        if (demo.indexOf("schedule") >= 0) scheduleOpen = true
        if (demo.indexOf("alert") >= 0) alertBanner.show("Bodyguard Teegant", "Verteron", Date.now() + 5 * 60000 + 30000)
        if (demo.indexOf("boss") >= 0) bossOpen = true
        if (demo.indexOf("armory") >= 0) armoryOpen = true
        if (demo.indexOf("loot") >= 0) lootOpen = demo.indexOf("shop") < 0 || demo.indexOf("panel") >= 0
        if (demo.indexOf("session") >= 0 && demo.indexOf("price") < 0) sessionOpen = true
        if (Games.runningKnown === "aion2") aionStarted(Games.running)
        if (demo.indexOf("gameform") >= 0) games.editing = {}
        if (demo.indexOf("games") >= 0) games.demo(demo)
        if (demo.indexOf("nowelcome") >= 0 && Companion.welcome) Companion.closeWelcome()
        if (demo.indexOf("streams") >= 0) streamsOpen = true
        if (demo.indexOf("video") >= 0) twitchVideo.item = { kind: "twitch", id: "streamer_one", name: "streamer_one", game: "AION 2", title: "" }
        if (demo.indexOf("jellyvideo") >= 0) jellyfinVideo.demo()
        if (demo.indexOf("upnext") >= 0) {
            // The YouTube player started from a list: NEXT, UP NEXT, AUTOPLAY.
            const q = [1, 2, 3, 4, 5, 6, 7].map((n) => ({ id: "demovideo0" + n, title: ["Patch notes explained", "Season start guide: everything you need to know before the new league begins, with all builds and tips", "Top 10 builds",
                "Boss guide: Ludra", "Crafting for beginners", "Market tips", "Weekly news"][n - 1], channel: "Channel " + n,
                duration: 300 + n * 97, published: new Date(Date.now() - n * 7 * 3600000).toISOString() }))
            youtubeVideo.item = { kind: "youtube", id: q[0].id, title: q[0].title, name: q[0].channel, video: q[0], queue: q, index: 0, through: false, loop: false, playlist: "" }
            if (demo.indexOf("upnextlist") >= 0) Qt.callLater(youtubeVideo.openUpNext)
            if (demo.indexOf("sharemenu") >= 0) Qt.callLater(youtubeVideo.openShare)
            if (demo.indexOf("newlist") >= 0) Qt.callLater(youtubeVideo.openNewList)
            if (demo.indexOf("nextnote") >= 0) { youtubeVideo.nextItem = youtubeVideo.queued(1); youtubeVideo.nextNote = "NEXT: " + q[1].title }
        }
        if (nativeWindow.testVideo.length > 0) Qt.callLater(() => twitchVideo.playFile(nativeWindow.testVideo))
        if (demo.indexOf("hidden") >= 0 && Companion.shown) Companion.toggleShown()
        Streams.begin()
        Apps.begin(); VoiceChat.begin()
        // The sound module: channels, mic chain, stream mix (only if on).
        Sound.begin(); Sound.setGame(Games.running)
        if (demo.indexOf("appmenu") >= 0) bar.menuFor = "brave"
    }


    Connections {
        target: Companion
        function onShownChanged() { if (!Companion.shown) hubHint.flash() }
        // From the tray's menu (the hub is shown already).
        function onSettingsRequested() { root.settingsOpen = true }
        function onGamesRequested() { root.gamesOpen = true }
        function onGameRequested(id) { Games.launch(id) }
        function onVideoRequested() { root.playFromBrave() }
        // Alt+B and Alt+N: Brave and Legcord over the game. The game keys:
        // what the person chose for the running game (gamekeys.js).
        function onShortcutPressed(id) {
            if (id === "brave" || id === "legcord") Apps.toggle(id, nativeWindow.screenName)
            else if (GameKeys.isGameKey(id)) root.doGameKey(GameKeys.actionOf(root.gameKeys, root.keysOf, id))
        }
        function onUpdatesRequested() {
            root.settingsOpen = true
            settings.tab = "general"
            Updates.check()
        }
    }

    // TV sync with the person's own server: syncs by itself (if set up),
    // a little after a list changed here, and puts in what another device
    // changed.
    Connections {
        target: TvSync
        function onSynced(streams, library) {
            if (streams) Streams.reloadLists()
            if (library) Library.refresh()
        }
    }
    Connections {
        target: Library
        function onRevisionChanged() { TvSync.syncSoon() }
    }
    Connections {
        target: Streams
        function onChannelsChanged() { TvSync.syncSoon() }
        function onFavouritesChanged() { TvSync.syncSoon() }
        function onFiltersChanged() { TvSync.syncSoon() }
        function onSponsorblockChanged() { TvSync.syncSoon() }
        function onTrendCustomChanged() { TvSync.syncSoon() }
        function onVideoLanguagesChanged() { TvSync.syncSoon() }
        function onTwitchFilterChanged() { TvSync.syncSoon() }
    }

    // A game started: its preset search in Streams, and what the user
    // picked for its start (show the hub, start the radio).
    // Shown because a game started: hidden again when it ends.
    property bool shownForGame: false
    Connections {
        target: Companion
        function onShownChanged() { if (!Companion.shown) root.shownForGame = false }
    }
    Connections {
        target: Games
        function onStopped(id) {
            Sound.setGame("")
            // Brave and Legcord back where and how they were.
            Apps.gameStopped()
            if (id === root.aionId && Aion2.active) {
                Aion2.stop()
                root.aionId = ""
                // The DPS panel came with the game and goes with it (MN: it
                // stayed, "NO GAME RUNNING", with its tab in the bar). Not
                // "closed by hand": it opens again with the next start.
                root.dpsOpen = false
            }
            if (root.shownForGame && Companion.shown) Companion.toggleShown()
            root.shownForGame = false
            // Its layout ends: the desktop's layout or the arrangement from
            // before it comes back.
            const back = Companion.backFromGame()
            if (back.length > 0) root.openFrom(JSON.parse(back))
        }
        function onStarted(id) {
            Sound.setGame(id)
            Apps.gameStarted(Games.runningKnown)
            // AION 2's module reads while the game runs.
            if (Games.runningKnown === "aion2") root.aionStarted(id)
            // Built-in games no launcher lists (known:…) are not in the library.
            const g = JSON.parse(Games.library).find((x) => x.id === id)
                || { name: Games.runningName, twitch: Games.twitchPreset, youtube: Games.youtubePreset, showOnStart: true, radioOnStart: false }
            // A game without its own search looks for its name (MN, 2026-11-23:
            // a new game left the last one's search standing).
            Streams.changeGame(g.name, g.twitch || g.name, g.youtube || g.name)
            if (Companion.showOnGame && g.showOnStart && !Companion.shown) { Companion.toggleShown(); root.shownForGame = true }
            // Built-in games no launcher lists have their layout too.
            const layout = Games.layoutOf(id)
            if (layout.length > 0 && JSON.parse(Companion.layouts).indexOf(layout) >= 0) {
                Companion.keepBeforeGame(id, JSON.stringify(root.openPanels()))
                const open = Companion.loadLayout(layout)
                if (open.length > 0) root.openFrom(JSON.parse(open))
            }
            if (g.radioOnStart) {
                // The last station, unless something plays already.
                const recent = JSON.parse(Radio.recent)
                if (Radio.status === "paused") Radio.togglePause()
                else if (Radio.status === "idle" && recent.length > 0) Radio.play(recent[0])
            }
        }
    }


    // Screenshots (GC_SCREENSHOT): every part in one window, grabbed whole.
    Window {
        visible: nativeWindow.screenshotMode
        width: root.width
        height: root.height
        color: "transparent"
        title: "Game Companion screenshot"
        Item {
            id: shotScene
            anchors.fill: parent
            Component.onCompleted: nativeWindow.shotScene = shotScene
        }
    }

    // Screenshots only (GC_DEMO=backdrop): a stand-in for the game
    // (GC_DEMO=backdrop,bright: a light sky, the hardest ground for text).
    Surface {
        wanted: nativeWindow.demo.indexOf("backdrop") >= 0
        clickable: false
        stack: -1
        part: Rectangle {
            width: root.width
            height: root.height
            color: "#262a2e"
            gradient: nativeWindow.demo.indexOf("bright") >= 0 ? sky : null
            Gradient {
                id: sky
                GradientStop { position: 0; color: "#c9d2dc" }
                GradientStop { position: 0.6; color: "#e9edf1" }
                GradientStop { position: 1; color: "#8f9fb2" }
            }
            Text {
                anchors.centerIn: parent
                text: "GAME VIEW"
                color: "#4c5157"
                font.pixelSize: 22
                font.weight: Font.DemiBold
                font.letterSpacing: 6
            }
        }
    }

    Surface {
        wanted: Companion.shown
        stack: 5
        lockItem: bar.lockButton
        extra: bar.menuShown ? Qt.rect(0, 0, bar.width, bar.menuBottom)
            : bar.tipShown ? Qt.rect(0, 0, bar.width, bar.height + 40) : Qt.rect(0, 0, 0, 0)
        part: HudBar {
            id: bar
            // Sideways where the user left it, never off the screen.
            transformOrigin: Item.TopLeft
            scale: Companion.barScale
            readonly property real shownWidth: width * scale
            x: Math.max(0, Math.min(root.width - shownWidth, (root.width - shownWidth) / 2 + Companion.barOffset + dragShift))
            y: 0
            settingsOpen: root.settingsOpen
            radioOpen: root.radioOpen
            gamesOpen: root.gamesOpen
            onGamesClicked: root.gamesOpen = !root.gamesOpen
            gameName: Games.runningName
            gameHasModule: Games.runningKnown.length > 0
            streamsOpen: root.streamsOpen
            onStreamsClicked: root.streamsOpen = !root.streamsOpen
            soundOpen: root.soundOpen
            soundRowOpen: root.soundRowOpen
            onSoundClicked: root.soundOpen = !root.soundOpen
            onSoundRightClicked: root.soundRowOpen = !root.soundRowOpen
            onSettingsClicked: root.settingsOpen = !root.settingsOpen
            onUpdateClicked: { root.settingsOpen = true; Updates.install() }
            onRadioClicked: root.radioOpen = !root.radioOpen
            onHideClicked: Companion.toggleShown()
            keys: root.keys
            onAppSettingsClicked: { root.settingsOpen = true; settings.tab = "apps" }
            onDropped: {
                Companion.saveBarOffset(x - (root.width - shownWidth) / 2)
                dragShift = 0
            }
        }
    }

    // The running game's row under the bar: its module's buttons. It can be
    // pinned, and then stays at the top while the hub is hidden.
    Surface {
        wanted: gameRow.active && root.onScreen("game-row")
        stack: 5
        part: GameRow {
            id: gameRow
            transformOrigin: Item.TopLeft
            scale: Companion.barScale
            readonly property bool onScreen: active && root.onScreen("game-row")
            x: Math.max(0, Math.min(root.width - width * scale, bar.x + (bar.shownWidth - width * scale) / 2))
            y: Companion.shown ? bar.height * bar.scale : 0
            gameName: Games.runningName.length > 0 ? Games.runningName : (priceStore.shown || craftStore.shown || waystoneStore.shown || plannerStore.shown || sessionStore.demoOn || root.poe2Extras.length > 0 ? "Path of Exile 2" : "AION 2")
            dpsShown: (Aion2.active && Plugins.inBar(root.plugins, "aion2.dps")) || root.dpsOpen
            dpsOpen: root.dpsOpen
            onDpsClicked: { root.dpsOpen = root.fromRow("dps", root.dpsOpen); root.dpsClosed = !root.dpsOpen }
            mapShown: (Aion2.active && Plugins.inBar(root.plugins, "aion2.map")) || root.mapOpen
            mapOpen: root.mapOpen
            onMapClicked: root.mapOpen = root.fromRow("map", root.mapOpen)
            overlayOn: mapPanel.settings.overlay.on
            onMapOverlayClicked: mapPanel.toggleOverlay()
            marketShown: (Aion2.active && Plugins.inBar(root.plugins, "aion2.market")) || root.marketOpen
            marketOpen: root.marketOpen
            onMarketClicked: root.marketOpen = root.fromRow("market", root.marketOpen)
            charactersShown: (Aion2.active && Plugins.inBar(root.plugins, "aion2.characters")) || root.charactersOpen || characterStore.demo
            charactersOpen: root.charactersOpen
            onCharactersClicked: root.charactersOpen = root.fromRow("characters", root.charactersOpen)
            scheduleShown: (Aion2.active && Plugins.inBar(root.plugins, "aion2.timers")) || root.scheduleOpen || timerStore.demo
            scheduleOpen: root.scheduleOpen
            onScheduleClicked: root.scheduleOpen = root.fromRow("schedule", root.scheduleOpen)
            bossShown: (Aion2.active && Plugins.inBar(root.plugins, "aion2.boss")) || root.bossOpen
            bossOpen: root.bossOpen
            onBossClicked: root.bossOpen = root.fromRow("boss", root.bossOpen)
            lootShown: (Aion2.active && root.lootInBar) || root.lootOpen || lootStore.demo
            lootOpen: root.lootOpen
            onLootClicked: root.lootOpen = root.fromRow("loot", root.lootOpen)
            farmOn: lootStore.farmWanted && (root.lootOn("aion2.inventory") || lootStore.demo)
            onLootRightClicked: lootStore.toggleFarm()
            armoryShown: (Aion2.active && Plugins.inBar(root.plugins, "aion2.armory")) || root.armoryOpen || armoryStore.demo
            armoryOpen: root.armoryOpen
            onArmoryClicked: root.armoryOpen = root.fromRow("armory", root.armoryOpen)
            priceShown: (Games.runningKnown === "poe2" && Plugins.inBar(root.plugins, "poe2.price")) || priceStore.shown
            priceOpen: priceStore.shown
            onPriceClicked: if (priceStore.shown) priceStore.close(); else priceStore.shown = true
            craftShown: (Games.runningKnown === "poe2" && Plugins.inBar(root.plugins, "poe2.craft")) || craftStore.shown
            craftOpen: craftStore.shown
            onCraftClicked: craftStore.shown = !craftStore.shown
            waystonesShown: (Games.runningKnown === "poe2" && Plugins.inBar(root.plugins, "poe2.waystones")) || waystoneStore.shown
            waystonesOpen: waystoneStore.shown
            onWaystonesClicked: waystoneStore.shown = !waystoneStore.shown
            plannerShown: (Games.runningKnown === "poe2" && Plugins.inBar(root.plugins, "poe2.planner")) || plannerStore.shown
            plannerOpen: plannerStore.shown
            onPlannerClicked: plannerStore.shown = !plannerStore.shown
            extras: root.poe2Extras
            onExtraClicked: (id) => root.togglePoe2(id)
            sessionShown: (sessionStore.on && Plugins.inBar(root.plugins, "poe2.session")) || root.sessionOpen || sessionStore.demoOn
            sessionOpen: root.sessionOpen
            onSessionClicked: root.sessionOpen = root.fromRow("poe2-session", root.sessionOpen)
            sessionWindowOn: sessionStore.windowWanted
            onSessionRightClicked: sessionStore.setPref("window", sessionStore.prefs.window === false)
        }
    }

    // Videos sit under the panels, over the game; full screen, the video's
    // window covers the screen. Sound only, a video goes with the hub as the
    // radio does, pinned or not (MN, 2026-11-16: a black window stayed).
    Surface {
        wanted: twitchVideo.active && (twitchVideo.soundOnly ? Companion.shown : root.onScreen(twitchVideo.panelId))
        stack: twitchVideo.fullScreen ? 100 : 2
        extra: twitchVideo.overStrip ? Qt.rect(0, twitchVideo.stripDown ? 0 : -twitchVideo.overRoom, twitchVideo.width, twitchVideo.height + twitchVideo.overRoom) : Qt.rect(0, 0, 0, 0)
        part: VideoWindow { id: twitchVideo; slot: "twitch" }
    }
    Surface {
        wanted: youtubeVideo.active && (youtubeVideo.soundOnly ? Companion.shown : root.onScreen(youtubeVideo.panelId))
        stack: youtubeVideo.fullScreen ? 100 : 2
        extra: youtubeVideo.overStrip ? Qt.rect(0, youtubeVideo.stripDown ? 0 : -youtubeVideo.overRoom, youtubeVideo.width, youtubeVideo.height + youtubeVideo.overRoom) : Qt.rect(0, 0, 0, 0)
        part: VideoWindow { id: youtubeVideo; slot: "youtube" }
    }
    Surface {
        wanted: jellyfinVideo.active && (jellyfinVideo.soundOnly ? Companion.shown : root.onScreen(jellyfinVideo.panelId))
        stack: jellyfinVideo.fullScreen ? 100 : 2
        extra: jellyfinVideo.overStrip ? Qt.rect(0, jellyfinVideo.stripDown ? 0 : -jellyfinVideo.overRoom, jellyfinVideo.width, jellyfinVideo.height + jellyfinVideo.overRoom) : Qt.rect(0, 0, 0, 0)
        part: VideoWindow { id: jellyfinVideo; slot: "jellyfin" }
    }

    // The Twitch chat, beside the Twitch video.
    Surface {
        id: chatSurface
        wanted: Streams.chatOpen && twitchVideo.active && twitchVideo.item.kind === "twitch" && root.onScreen("chat")
        stack: 3
        part: ChatPanel {
            video: twitchVideo
            running: chatSurface.wanted
            onCloseClicked: Streams.saveChatOpen(false)
        }
    }

    Surface {
        wanted: playerRow.active && root.onScreen("player-row")
        stack: 5
        part: PlayerRow {
            id: playerRow
            videos: [twitchVideo, youtubeVideo, jellyfinVideo]
            // Under the bar (and the game's row), as big as it, following it sideways.
            transformOrigin: Item.TopLeft
            scale: Companion.barScale
            x: Math.max(0, Math.min(root.width - width * scale, bar.x + (bar.shownWidth - width * scale) / 2))
            y: (gameRow.onScreen ? gameRow.y + gameRow.height * gameRow.scale : Companion.shown ? bar.height * bar.scale : 0) + (gameRow.onScreen ? 2 : 0)
        }
    }

    // The sound's quick row, under the player row (right click on SOUND).
    readonly property bool soundRowShown: root.soundRowOpen && root.onScreen("sound-row")
    Surface {
        wanted: root.soundRowShown
        stack: 5
        part: SoundRow {
            id: soundRow
            transformOrigin: Item.TopLeft
            scale: Companion.barScale
            x: Math.max(0, Math.min(root.width - width * scale, bar.x + (bar.shownWidth - width * scale) / 2))
            y: hubHint.playerRowShown ? playerRow.y + playerRow.height * playerRow.scale + 2
                : gameRow.onScreen ? gameRow.y + gameRow.height * gameRow.scale + 2
                : Companion.shown ? bar.height * bar.scale : 0
            onCloseClicked: root.soundRowOpen = false
        }
    }
    // The mic's meter runs only while the MIC tab or the quick row shows.
    readonly property bool soundChannelMeters: root.soundOpen && root.onScreen("sound") && soundPanel.channelMetersWanted
    onSoundChannelMetersChanged: Sound.setChannelMeters(soundChannelMeters)
    readonly property bool soundMeter: (root.soundRowShown && soundRow.micOn) || (root.soundOpen && root.onScreen("sound") && soundPanel.meterWanted)
    onSoundMeterChanged: Sound.setMeter(soundMeter)

    Surface {
        wanted: hubHint.opacity > 0
        clickable: false
        stack: 6
        part: HubHint {
            id: hubHint
            x: (root.width - width) / 2
            y: root.soundRowShown ? soundRow.y + soundRow.height * soundRow.scale + 6
                : playerRowShown ? playerRow.y + playerRow.height * playerRow.scale + 6
                : gameRow.onScreen ? gameRow.y + gameRow.height * gameRow.scale + 6 : 6
            readonly property bool playerRowShown: playerRow.active && root.onScreen("player-row")
            key: root.keyOf("toggle")
        }
    }

    // What became of PLAY, under the bar and its rows.
    Surface {
        wanted: startNote.shown
        clickable: false
        stack: 6
        part: StartNote {
            id: startNote
            // Follows the bar sideways, like the rows under it.
            x: Math.round(Companion.shown ? Math.max(0, Math.min(root.width - width, bar.x + (bar.shownWidth - width) / 2)) : (root.width - width) / 2)
            // hubHint's own place knows the rows, not the bar alone: it shows with the hub hidden.
            readonly property real underBar: Math.max(hubHint.y + (hubHint.opacity > 0 ? hubHint.height + 6 : 0),
                        Companion.shown ? bar.height * bar.scale + 6 : 0, alertBanner.shown ? alertBanner.y + alertBanner.height + 6 : 0)
            // PoE 2's session strip lies there as long as nobody moved it: under it then.
            readonly property bool onSession: sessionStore.windowWanted && sessionWindow.y < underBar + height && sessionWindow.y + sessionWindow.height * sessionWindow.scale > underBar
                && sessionWindow.x < x + width && sessionWindow.x + sessionWindow.width * sessionWindow.scale > x
            y: onSession ? sessionWindow.y + sessionWindow.height * sessionWindow.scale + 6 : underBar
        }
    }

    Surface {
        wanted: Companion.welcome && Companion.shown
        stack: 3
        part: WelcomePanel {
            id: welcome
            defaultX: 24
            defaultY: 120
        }
    }

    Surface {
        wanted: root.gamesOpen && root.onScreen("games")
        stack: 3
        part: GamesPanel {
            id: games
            onScreen: root.gamesOpen && root.onScreen("games")
            defaultX: Math.max(24, (root.width - width) / 2)
            defaultY: 120
            onCloseClicked: root.gamesOpen = false
        }
    }

    Surface {
        wanted: root.dpsOpen && root.onScreen("dps")
        stack: 3
        part: DpsPanel {
            // At the right edge: the welcome and the radio start at the left.
            defaultX: Math.max(24, root.width - width - 24)
            defaultY: 120
            onCloseClicked: { root.dpsOpen = false; root.dpsClosed = true }
        }
    }

    Surface {
        wanted: root.mapOpen && root.onScreen("map")
        stack: 3
        part: MapPanel {
            id: mapPanel
            defaultX: Math.max(24, (root.width - width) / 2)
            defaultY: 140
            overlayItem: mapOverlay
            onCloseClicked: root.mapOpen = false
        }
    }

    // The overlay map: follows you over the game, with the hub or without.
    Surface {
        id: overlaySurface
        wanted: mapOverlay.wanted && root.mapUsable && (Aion2.active || mapOverlay.demo)
        stack: 2
        part: MapOverlay {
            id: mapOverlay
            source: mapPanel
            demo: nativeWindow.demo.split(",").indexOf("overlay") >= 0
            shown: overlaySurface.wanted
        }
    }

    Surface {
        wanted: root.marketOpen && root.onScreen("market")
        stack: 3
        part: MarketPanel {
            onShowOnMap: (name) => { root.mapOpen = true; Qt.callLater(() => mapPanel.focusGather(name)) }
            defaultX: Math.max(24, (root.width - width) / 2 + 40)
            defaultY: 160
            onCloseClicked: root.marketOpen = false
        }
    }

    // Every character the game showed, kept while the app runs (the
    // Characters panel and later areas read it).
    CharacterStore { id: characterStore }

    Surface {
        wanted: root.charactersOpen && root.onScreen("characters")
        stack: 3
        part: CharactersPanel {
            store: characterStore
            armory: armoryStore
            defaultX: Math.max(24, (root.width - width) / 2 - 40)
            defaultY: 150
            onCloseClicked: root.charactersOpen = false
        }
    }

    // PoE 2's price check (Exiled Exchange 2 rebuilt): looks at items
    // copied in the game while PoE 2 runs; its window shows over the game,
    // with the hub or without, and takes clicks also while locked.
    readonly property bool priceUsable: Plugins.loads(plugins, "poe2") && Plugins.choice(plugins, "poe2.price").on
    PriceStore {
        id: priceStore
        craft: craftStore
        waystones: waystoneStore
        demo: nativeWindow.demo
        on: root.priceUsable && Games.runningKnown === "poe2"
        // The planner compares a copied item with the worn one while it shows.
        quiet: filterStore.shown || (plannerStore.reading)
        alsoWatch: plannerStore.reading || (filterStore.on && filterStore.shown) || craftStore.on || (waystoneStore.on && waystoneStore.shown) || (plannerStore.shown && Games.runningKnown === "poe2")
    }
    Surface {
        wanted: priceStore.shown
        stack: 5
        lockItem: priceWindow
        part: PriceWindow {
            id: priceWindow
            store: priceStore
            session: sessionStore
            planner: plannerStore
            follow: followStore
            look: classLook
            defaultX: Math.max(24, root.width - width - 80)
            defaultY: 160
            onCloseClicked: priceStore.close()
        }
    }

    // PoE 2's crafting helper: the Craft key (Alt+C) or its bar button
    // brings the last item copied in the game into its window; a copy
    // alone opens only the price check (MN, 2026-12-12).
    CraftStore {
        id: craftStore
        demo: nativeWindow.demo
        rates: sessionStore
        on: Plugins.loads(root.plugins, "poe2") && Plugins.choice(root.plugins, "poe2.craft").on && Games.runningKnown === "poe2"
    }
    Surface {
        wanted: craftStore.shown
        stack: 5
        lockItem: craftWindow
        part: CraftWindow {
            id: craftWindow
            store: craftStore
            pictures: priceStore
            defaultX: Math.max(24, (root.width - width) / 2)
            defaultY: 140
            hasGuide: guideStore.on || nativeWindow.demo !== ""
            onGuideWanted: guideStore.open("words")
            onCloseClicked: craftStore.shown = false
        }
    }

    // PoE 2's waystone checker: the mods to want and avoid, the stash
    // search text, and a waystone copied in the game checked against it.
    WaystoneStore {
        id: waystoneStore
        demo: nativeWindow.demo
        on: Plugins.loads(root.plugins, "poe2") && Plugins.choice(root.plugins, "poe2.waystones").on && Games.runningKnown === "poe2"
    }
    Surface {
        wanted: waystoneStore.shown
        stack: 5
        lockItem: waystoneWindow
        part: WaystoneWindow {
            id: waystoneWindow
            store: waystoneStore
            defaultX: Math.max(24, (root.width - width) / 2)
            defaultY: 140
            onCloseClicked: waystoneStore.shown = false
        }
    }

    // PoE 2's build planner: Path of Building's own engine in a child
    // process while the planner shows (or the crafting helper shows with a
    // kept build, for its "fits build").
    PlannerStore {
        id: plannerStore
        demo: nativeWindow.demo
        craft: Plugins.choice(root.plugins, "poe2.planner").on ? craftStore : null
        enabled: Plugins.loads(root.plugins, "poe2") && Plugins.choice(root.plugins, "poe2.planner").on
        asking: referenceStore.needsEngine
        // The trade search for a slot's offers goes through the price check's kit.
        price: priceStore
        // GEAR MATH's catalyst prices: poe.ninja's league and rates.
        rates: sessionStore
    }
    Surface {
        wanted: plannerStore.shown
        stack: 5
        lockItem: plannerWindow
        part: PlannerWindow {
            id: plannerWindow
            store: plannerStore
            follow: followStore
            pictures: priceStore
            defaultX: Math.max(24, (root.width - width) / 2)
            defaultY: 140
            onCloseClicked: plannerStore.shown = false
        }
    }

    // Builds taken over from the sites, the one followed, and the class
    // look that comes with it.
    FollowStore {
        id: followStore
        demo: nativeWindow.demo
        planner: plannerStore
        road: roadStore
    }
    ClassLook {
        id: classLook
        demo: nativeWindow.demo
        on: Plugins.loads(root.plugins, "poe2") && Games.runningKnown === "poe2"
        follow: followStore
    }

    // PoE 2's loot filter helper.
    FilterStore {
        id: filterStore
        demo: nativeWindow.demo
        on: root.poe2On("poe2.filter")
        craft: craftStore
    }
    Surface {
        wanted: filterStore.shown
        stack: 5
        lockItem: filterWindow
        part: FilterWindow {
            id: filterWindow
            store: filterStore
            pictures: priceStore
            defaultX: Math.max(24, (root.width - width) / 2)
            defaultY: 140
            onCloseClicked: filterStore.shown = false
        }
    }

    // PoE 2's cheat sheets (Alt+V).
    SheetsStore {
        id: sheetsStore
        demo: nativeWindow.demo
        on: root.poe2On("poe2.sheets")
        road: roadStore
        waystones: waystoneStore
    }
    Surface {
        wanted: sheetsStore.shown
        stack: 5
        lockItem: sheetsWindow
        part: SheetsWindow {
            id: sheetsWindow
            store: sheetsStore
            defaultX: 60
            defaultY: 160
            onCloseClicked: sheetsStore.shown = false
        }
    }

    // PoE 2's GUIDE: every system explained, crafting too.
    GuideStore {
        id: guideStore
        demo: nativeWindow.demo
        on: root.poe2On("poe2.guide")
    }
    Surface {
        wanted: guideStore.shown
        stack: 5
        lockItem: guideWindow
        part: GuideWindow {
            id: guideWindow
            store: guideStore
            pictures: priceStore
            off: ["poe2.price", "poe2.planner", "poe2.waystones", "poe2.reference", "poe2.roadmap", "poe2.sheets", "poe2.filter"].filter((id) => !Plugins.choice(root.plugins, id).on)
            defaultX: Math.max(24, (root.width - width) / 2)
            defaultY: 110
            onCloseClicked: guideStore.shown = false
            onPlay: (id, title, channel, start) => root.playYoutube(id, title, channel, start)
            onOpenWindow: (id) => root.showPoe2(id)
        }
    }

    // The ring round the mouse (its game key, Alt+X), on the desktop and in
    // every game: the running game's windows inside, Game Companion's
    // outside. KWin says once where the mouse is; without an answer in
    // 300 ms (or with the mouse on another screen) it opens in the middle.
    property bool ringOpen: false
    /// GC_DEMO=ring: PoE 2's; ring,ring-desktop: without a game;
    /// ring,ring-aion2.
    readonly property bool ringDemo: nativeWindow.demo.split(",").indexOf("ring") >= 0
    readonly property string ringGame: !ringDemo ? keysOf : nativeWindow.demo.indexOf("ring-desktop") >= 0 ? "other" : nativeWindow.demo.indexOf("ring-aion2") >= 0 ? "aion2" : "poe2"
    Timer { running: root.ringDemo; interval: 500; onTriggered: root.toggleRing() }
    property bool ringAsked: false
    property point ringAt: Qt.point(0, 0)
    function toggleRing() {
        if (ringOpen) { ringOpen = false; return }
        if (ringAsked) return
        ringAsked = true
        if (Apps.askPointer(nativeWindow.screenName)) ringLate.restart()
        else openRing(-1, -1)
    }
    function openRing(x, y) {
        if (!ringAsked) return
        ringAsked = false
        ringLate.stop()
        ringAt = Qt.point(x < 0 ? root.width / 2 : x, y < 0 ? root.height / 2 : y)
        ring.away()
        ringOpen = true
    }
    Timer { id: ringLate; interval: 300; onTriggered: root.openRing(-1, -1) }
    Connections {
        target: Apps
        function onPointer(x, y) { root.openRing(x, y) }
    }
    Surface {
        wanted: root.ringOpen
        stack: 8
        lockItem: ring
        part: HudRing {
            id: ring
            x: Math.round(Math.max(0, Math.min(root.width - width, root.ringAt.x - width / 2)))
            y: Math.round(Math.max(0, Math.min(root.height - height, root.ringAt.y - height / 2)))
            inside: root.ringOpen ? root.ringParts("inside") : []
            outside: root.ringOpen ? root.ringParts("outside") : []
            onClosed: root.ringOpen = false
            onPicked: (id) => { root.ringOpen = false; root.pickFromRing(id) }
        }
    }
    /// What a ring shows: chosen for the game, its plugin on.
    function ringParts(which) {
        const chosen = GameKeys.ringChosen(gameKeys, ringGame, which)
        if (which === "inside" && !Plugins.loads(plugins, ringGame)) return []
        const open = { "poe2.price": priceStore.shown, "poe2.craft": craftStore.shown, "poe2.planner": plannerStore.shown, "poe2.waystones": waystoneStore.shown,
            "poe2.session": sessionOpen, "poe2.roadmap": roadStore.shown, "poe2.sheets": sheetsStore.shown, "poe2.reference": referenceStore.shown, "poe2.filter": filterStore.shown, "poe2.guide": guideStore.shown,
            "aion2.dps": dpsOpen, "aion2.map": mapOpen, "aion2.overlay": mapPanel.settings.overlay.on, "aion2.market": marketOpen, "aion2.characters": charactersOpen,
            "aion2.timers": scheduleOpen, "aion2.boss": bossOpen, "aion2.loot": lootOpen, "aion2.armory": armoryOpen,
            "games": Companion.shown && gamesOpen, "radio": Companion.shown && radioOpen, "streams": Companion.shown && streamsOpen, "sound": Companion.shown && soundOpen, "settings": Companion.shown && settingsOpen, "lock": !Companion.locked }
        const label = { "lock": Companion.locked ? "Unlock" : "Lock", "hide": Companion.shown ? "Hide hub" : "Show hub" }
        return GameKeys.ringAll(ringGame, which)
            .filter((p) => chosen.indexOf(p.id) >= 0 && (!GameKeys.pluginOf(p.id) || Plugins.choice(plugins, GameKeys.pluginOf(p.id)).on))
            .map((p) => ({ id: p.id, label: label[p.id] || p.label, icon: p.id === "lock" && !Companion.locked ? "unlock" : p.icon, open: open[p.id] === true }))
    }
    /// A part of the ring, or a game key's action. A panel of the hub that
    /// is opened while the hub is hidden brings the hub with it.
    function pickFromRing(id) {
        if (id === "brave" || id === "legcord") Apps.toggle(id, nativeWindow.screenName)
        else if (id === "lock") Companion.toggleLocked()
        else if (id === "hide") Companion.toggleShown()
        else doGameKey(id)
    }

    // Reading the worn gear into the planner's build, a small window
    // beside the game's inventory.
    Surface {
        wanted: plannerStore.reading
        stack: 5
        lockItem: gearReader
        part: GearReader {
            id: gearReader
            store: plannerStore
            defaultX: 60
            defaultY: 160
            onCloseClicked: plannerStore.stopReading()
        }
    }

    // PoE 2's Reference window: the Well of Souls, instilling, rune rewards.
    ReferenceStore {
        id: referenceStore
        demo: nativeWindow.demo
        on: root.poe2On("poe2.reference")
        craft: craftStore
        price: priceStore
        planner: plannerStore
    }
    Surface {
        wanted: referenceStore.shown
        stack: 5
        lockItem: referenceWindow
        part: ReferenceWindow {
            id: referenceWindow
            store: referenceStore
            pictures: priceStore
            defaultX: Math.max(24, (root.width - width) / 2)
            defaultY: 140
            onCloseClicked: referenceStore.shown = false
        }
    }

    // PoE 2's campaign roadmap: the window, and the strip while playing.
    RoadStore {
        id: roadStore
        demo: nativeWindow.demo
        on: root.poe2On("poe2.roadmap")
        planner: plannerStore
    }
    Surface {
        wanted: roadStore.shown
        stack: 5
        lockItem: roadWindow
        part: RoadWindow {
            follow: followStore
            id: roadWindow
            store: roadStore
            defaultX: Math.max(24, (root.width - width) / 2)
            defaultY: 140
            onCloseClicked: roadStore.shown = false
        }
    }
    Surface {
        wanted: roadStore.stripWanted
        stack: 4
        part: RoadStrip {
            follow: followStore
            store: roadStore
            defaultX: 24
            defaultY: Math.max(120, root.height * 0.32)
        }
    }

    /// Whether one of PoE 2's plugins is on and the game runs.
    function poe2On(id) { return Plugins.loads(plugins, "poe2") && Plugins.choice(plugins, id).on && Games.runningKnown === "poe2" }
    /// The buttons of PoE 2's windows without a place of their own in the row.
    readonly property var poe2Extras: {
        const all = [
            { id: "poe2.guide", icon: "info", label: "Guide", tip: "the GUIDE (every system of the game explained with pictures, crafting too)", open: guideStore.shown },
            { id: "poe2.reference", icon: "book", label: "Refs", tip: "the Reference window (Well of Souls, instilling, rune rewards)", open: referenceStore.shown },
            { id: "poe2.roadmap", icon: "map", label: "Road", tip: "the campaign roadmap (what to do now, act by act)", open: roadStore.shown },
            { id: "poe2.sheets", icon: "bookmark", label: "Sheets", tip: "the cheat sheets (resistances, rewards, waystones, your own notes)", open: sheetsStore.shown },
            { id: "poe2.filter", icon: "eye", label: "Filter", tip: "the loot filter helper (why an item shows, and your own rule for it)", open: filterStore.shown }
        ]
        const runs = Games.runningKnown === "poe2"
        return all.filter((e) => e.open || (runs && Plugins.inBar(root.plugins, e.id)))
    }
    readonly property var gameKeys: { try { return JSON.parse(Companion.gameKeys) } catch (e) { return {} } }
    /// Whose game keys count now.
    readonly property string keysOf: GameKeys.gameOf(Games.runningKnown, Games.running)
    /// Does what a game key stands for in the running game.
    function doGameKey(action) {
        const hidden = !Companion.shown
        const hub = ["radio", "streams", "sound", "games", "settings"].indexOf(action) >= 0
        if (action === "radio") radioOpen = hidden || !radioOpen
        else if (action === "streams") streamsOpen = hidden || !streamsOpen
        else if (action === "sound") soundOpen = hidden || !soundOpen
        else if (action === "games") gamesOpen = hidden || !gamesOpen
        else if (action === "settings") settingsOpen = hidden || !settingsOpen
        if (hub) { if (hidden) Companion.toggleShown(); return }
        if (action === "ring") toggleRing()
        // The last item copied in PoE 2 goes to the crafting helper (the
        // copy itself opened the price check: it closes).
        else if (action === "poe2.take") {
            if (!craftStore.on) return
            if (priceStore.shown) priceStore.close()
            craftStore.take()
        }
        else if (action === "aion2.overlay") { if (mapUsable) mapPanel.toggleOverlay() }
        else if (action.indexOf("aion2.") === 0) {
            if (!Aion2.active) return
            const id = action.slice(6)
            if (!Plugins.choice(plugins, id === "loot" ? "aion2.inventory" : action).on) return
            if (id === "dps") { dpsOpen = fromRow("dps", dpsOpen); dpsClosed = !dpsOpen }
            else if (id === "map") mapOpen = fromRow("map", mapOpen)
            else if (id === "market") marketOpen = fromRow("market", marketOpen)
            else if (id === "characters") charactersOpen = fromRow("characters", charactersOpen)
            else if (id === "timers") scheduleOpen = fromRow("schedule", scheduleOpen)
            else if (id === "boss") bossOpen = fromRow("boss", bossOpen)
            else if (id === "loot") lootOpen = fromRow("loot", lootOpen)
            else if (id === "armory") armoryOpen = fromRow("armory", armoryOpen)
        }
        else if (poe2On(action)) togglePoe2(action)
    }
    /// Opens a PoE 2 window the GUIDE leads to (stays open if it is).
    function showPoe2(id) {
        const store = { "poe2.price": priceStore, "poe2.planner": plannerStore, "poe2.waystones": waystoneStore, "poe2.reference": referenceStore,
            "poe2.roadmap": roadStore, "poe2.sheets": sheetsStore, "poe2.filter": filterStore }[id]
        if (store && !store.shown && poe2On(id)) togglePoe2(id)
    }
    /// Opens or closes a PoE 2 window by its plugin's id (the row, the ring).
    function togglePoe2(id) {
        if (id === "poe2.reference") referenceStore.shown = !referenceStore.shown
        else if (id === "poe2.roadmap") roadStore.shown = !roadStore.shown
        else if (id === "poe2.sheets") sheetsStore.shown = !sheetsStore.shown
        else if (id === "poe2.filter") filterStore.shown = !filterStore.shown
        else if (id === "poe2.guide") guideStore.shown = !guideStore.shown
        else if (id === "poe2.price") { if (priceStore.shown) priceStore.close(); else priceStore.shown = true }
        else if (id === "poe2.craft") craftStore.shown = !craftStore.shown
        else if (id === "poe2.planner") plannerStore.shown = !plannerStore.shown
        else if (id === "poe2.waystones") waystoneStore.shown = !waystoneStore.shown
        else if (id === "poe2.session") sessionOpen = !sessionOpen
        else if (id === "radio") radioOpen = !radioOpen
    }

    // PoE 2's session tracker: follows the game's log while PoE 2 runs;
    // its panel and the small window over the game.
    SessionStore {
        id: sessionStore
        // The roadmap reads the same log, also with the session tracker off.
        alsoFollow: roadStore.on
        price: priceStore
        demo: nativeWindow.demo
        on: Plugins.loads(root.plugins, "poe2") && Plugins.choice(root.plugins, "poe2.session").on && Games.runningKnown === "poe2"
    }
    Surface {
        wanted: root.sessionOpen && root.onScreen("poe2-session")
        stack: 3
        part: SessionPanel {
            store: sessionStore
            defaultX: Math.max(24, root.width - width - 80)
            defaultY: 160
            onCloseClicked: root.sessionOpen = false
        }
    }
    Surface {
        wanted: sessionStore.windowWanted
        stack: 4
        part: SessionWindow {
            id: sessionWindow
            store: sessionStore
            defaultX: Math.max(24, (root.width - width) / 2)
            defaultY: 96
        }
    }

    // The Schedule's memory and alerts (bosses the game told, fixed times).
    TimerStore {
        id: timerStore
        characters: characterStore
        onAlerted: (name, where, start) => alertBanner.show(name, where, start)
    }

    Surface {
        wanted: root.scheduleOpen && root.onScreen("schedule")
        stack: 3
        part: SchedulePanel {
            store: timerStore
            defaultX: Math.max(24, (root.width - width) / 2 + 60)
            defaultY: 170
            onCloseClicked: root.scheduleOpen = false
            onShowOnMap: (id, name) => { if (!root.mapUsable) return; root.mapOpen = true; Qt.callLater(() => mapPanel.focusBoss(id, name)) }
        }
    }

    // Who is in the Legcord voice channel and who talks: with the hub or
    // without, like the game's own HUD (Settings → Apps → Legcord).
    Surface {
        wanted: voiceOverlay.wanted
        stack: 2
        part: VoiceOverlay { id: voiceOverlay }
    }

    // The HDR test (Settings → Streams → Videos): its surface only while open.
    property bool hdrTestOpen: nativeWindow.demo.indexOf("hdrtest") >= 0
    Surface {
        wanted: root.hdrTestOpen
        stack: 7
        part: HdrTestWindow {
            shown: root.hdrTestOpen
            x: (root.width - width) / 2
            y: Math.max(8, (root.height - height) / 2)
            onCloseClicked: root.hdrTestOpen = false
        }
    }

    // An alert over the game: with the hub or without, never in the way
    // for long (20 s, or a click).
    Surface {
        wanted: alertBanner.shown
        stack: 6
        part: AlertBanner {
            id: alertBanner
            store: timerStore
            x: (root.width - width) / 2
            y: Companion.shown ? bar.height * bar.scale + 52 : 8
        }
    }

    // The Boss area: its rules run while the app runs (they only work
    // while AION 2 runs and something is heard).
    BossBrain { id: bossBrain }
    readonly property bool bossUsable: Plugins.loads(plugins, "aion2") && Plugins.choice(plugins, "aion2.boss").on

    Surface {
        wanted: root.bossOpen && root.onScreen("boss")
        stack: 3
        part: BossPanel {
            brain: bossBrain
            defaultX: Math.max(24, (root.width - width) / 2 + 20)
            defaultY: 150
            onCloseClicked: root.bossOpen = false
        }
    }
    // Your sheet over the game in a boss fight, the cheat sheet in its
    // dungeon: with the hub or without.
    Surface {
        wanted: bossOverlay.wanted && root.bossUsable && (Aion2.active || bossBrain.previewDungeon !== "" || bossBrain.demo.indexOf("bossfight") >= 0 || bossBrain.demo.indexOf("ludra") >= 0)
        stack: 2
        part: BossOverlay { id: bossOverlay; brain: bossBrain }
    }
    // The big call: only while a call runs.
    Surface {
        wanted: bossCall.wanted && root.bossUsable
        stack: 6
        part: BossCall { id: bossCall; brain: bossBrain }
    }

    // LOOT (Inventory, Closet, Shugo Cards): learns while the app runs;
    // prices are the Market's, asked only while LOOT or the shop window shows.
    function lootOn(id) { return Plugins.loads(plugins, "aion2") && Plugins.choice(plugins, id).on }
    readonly property bool lootInBar: ["aion2.inventory", "aion2.closet", "aion2.shugo"].some((id) => Plugins.inBar(plugins, id))
    PriceBook {
        id: priceBook
        demo: lootStore.demo
        wanted: root.lootOpen || lootStore.windowWanted || root.armoryOpen
        gameServer: {
            try { const e = JSON.parse(Aion2.fight).extras; if (e && e.server) return e.server } catch (x) { }
            return lootStore.character && lootStore.character.serverId ? lootStore.character.serverId : 0
        }
    }
    LootStore { id: lootStore; book: priceBook }

    // The app ends without its windows being taken down (the Wayland
    // connection broke at logout): write what waits to be written.
    Connections {
        target: nativeWindow
        function onEnding() {
            if (!lootStore.demo) lootStore.flush()
            sessionStore.flush()
        }
    }

    // The Armory: characters from NC's official pages and the builds they
    // aim at; it notes the game's own numbers while the app runs.
    ArmoryStore { id: armoryStore; book: priceBook; on: root.lootOn("aion2.armory") }

    Surface {
        wanted: root.armoryOpen && root.onScreen("armory")
        stack: 3
        part: ArmoryPanel {
            store: armoryStore
            characters: characterStore
            defaultX: Math.max(24, (root.width - width) / 2)
            defaultY: 140
            onCloseClicked: root.armoryOpen = false
        }
    }

    Surface {
        wanted: root.lootOpen && root.onScreen("loot")
        stack: 3
        part: LootPanel {
            store: lootStore
            book: priceBook
            itemsOn: root.lootOn("aion2.inventory") || lootStore.demo
            closetOn: root.lootOn("aion2.closet") || lootStore.demo
            cardsOn: root.lootOn("aion2.shugo") || lootStore.demo
            defaultX: Math.max(24, (root.width - width) / 2 + 20)
            defaultY: 170
            onCloseClicked: root.lootOpen = false
        }
    }
    // The Closet's window at the Black Cloud shop: takes the mouse while it
    // shows, also locked (its list scrolls).
    Surface {
        id: closetSurface
        wanted: lootStore.windowWanted && (root.lootOn("aion2.closet") || lootStore.demo) && (Aion2.active || lootStore.demo)
        stack: 4
        lockItem: closetWindow
        part: ClosetWindow {
            id: closetWindow
            store: lootStore
            book: priceBook
            defaultX: Math.max(24, root.width - width - 60)
            defaultY: 220
            onCloseClicked: lootStore.dismiss()
        }
    }

    // The farm window: opens by itself while you farm (open world or a
    // dungeon); click-through while locked.
    Surface {
        wanted: lootStore.farmWanted && (root.lootOn("aion2.inventory") || lootStore.demo) && (Aion2.active || lootStore.demo)
        stack: 4
        part: FarmWindow {
            store: lootStore
            defaultX: Math.max(24, root.width - width - 60)
            defaultY: 120
            onCloseClicked: lootStore.dismissFarm()
        }
    }

    Surface {
        wanted: root.radioOpen && root.onScreen("radio")
        stack: 3
        part: RadioPanel {
            id: radio
            defaultX: 24
            defaultY: 120
            onCloseClicked: root.radioOpen = false
        }
    }

    Surface {
        wanted: root.soundOpen && root.onScreen("sound")
        stack: 3
        part: SoundPanel {
            id: soundPanel
            defaultX: Math.max(24, (root.width - width) / 2)
            defaultY: 140
            onCloseClicked: root.soundOpen = false
        }
    }

    Surface {
        wanted: root.streamsOpen && root.onScreen("streams")
        stack: 3
        part: StreamsPanel {
            id: streams
            defaultX: 520
            defaultY: 120
            playingTwitch: twitchVideo.item ? twitchVideo.item.id : ""
            playingYoutube: youtubeVideo.item && youtubeVideo.item.kind === "youtube" ? youtubeVideo.item.id : ""
            playingJellyfin: jellyfinVideo.item ? jellyfinVideo.item.id : ""
            onCloseClicked: root.streamsOpen = false
            onPlayRequested: (what) => (what.kind.indexOf("twitch") === 0 ? twitchVideo : what.kind === "jellyfin" ? jellyfinVideo : youtubeVideo).play(what)
        }
    }

    Surface {
        wanted: root.settingsOpen && Companion.shown
        stack: 4
        part: SettingsPanel {
            id: settings
            pinnable: false
            mapSource: mapPanel
            timerStore: timerStore
            priceStore: priceStore
            defaultX: root.width - width - 24
            defaultY: 120
            onCloseClicked: root.settingsOpen = false
            onHdrTestRequested: root.hdrTestOpen = true
            onSaveLayoutRequested: (name) => Companion.saveLayout(name, JSON.stringify(root.openPanels()))
            onLoadLayoutRequested: (name) => {
                const open = Companion.loadLayout(name)
                if (open.length > 0) root.openFrom(JSON.parse(open))
            }
        }
    }

}
