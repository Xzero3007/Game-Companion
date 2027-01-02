import QtQuick
import QtQuick.Shapes
import GameCompanion
import GameCompanion.Video
import "theme.js" as Theme
import "drag.js" as Drag
import "playerkeys.js" as PK

// A video over the game: Twitch's, YouTube's or the Jellyfin server's, each
// in its own window.
// Unlocked, the pointer on it shows its bars (name, pin, quality, close;
// pause, volume, time line); it moves by dragging and changes size by the
// corner. Locked, it takes no clicks: they go to the game.
Item {
    id: win
    /// "twitch", "youtube" or "jellyfin": the player's slot, remembered under "video-<slot>".
    property string slot
    readonly property string panelId: "video-" + slot
    readonly property bool jelly: slot === "jellyfin"
    /// A Jellyfin music track: its album's cover shows, and the album plays on.
    readonly property bool music: jelly && !!item && !!item.item && item.item.type === "Audio"
    readonly property string label: slot === "twitch" ? "Twitch" : jelly ? "Jellyfin" : "YouTube"
    /// What plays: { kind, id, name, title } (Jellyfin: and `item`, the
    /// panel's item, and `start`, where to begin).
    property var item: null
    readonly property bool active: item !== null
    readonly property bool pinned: Companion.pins.indexOf('"' + panelId + '"') >= 0
    /// Where it starts: bottom left (Twitch) or bottom right (YouTube).
    property bool rightSide: slot === "youtube"
    property string quality: jelly ? Jellyfin.quality : Streams.quality
    /// Sound only: no picture, so its window goes when the hub hides.
    readonly property bool soundOnly: quality === "audio"
    /// Sound only: no picture, so the window is a slim player strip (its
    /// bars, always shown) as the radio's row is (MN, 2026-11-16: the last
    /// picture stood still in a big window). Lists and notes open above it.
    readonly property bool compact: soundOnly && active && !fullScreen
    readonly property int compactHeight: 2 + 34 + 16 + 38
    /// The window's height with a picture, kept while it is a strip.
    property real fullHeight: 243
    onCompactChanged: {
        if (!placed) return
        if (compact) {
            fullHeight = height
            y = y + height - compactHeight
            height = compactHeight
        } else {
            y = Math.max(0, y - (fullHeight - height))
            height = fullHeight
        }
    }
    /// Something opens over the strip: its surface grows upwards meanwhile.
    readonly property bool overStrip: compact && (anyPicker || skipNote.length > 0 || nextNote.length > 0 || (jelly && !!jfSegment && !Companion.locked))
    readonly property real overRoom: 400
    // A strip near the screen's top has no room above it: lists and notes
    // open below it then (MN, 0.8.63: the bar docked at the top, nothing opened).
    readonly property bool stripDown: compact && y < overRoom
    function overY(h) { return stripDown ? height + 4 : -h - 4 }
    function overMargin(h) { return stripDown ? -h - 4 : height + 4 }
    /// 0 to 100, as the bars show it.
    property int volume: Streams.volume
    /// How much of the video shows (0.5 to 1), kept for each window.
    property real videoOpacity: Streams.opacityOf(slot) / 100
    // A layout was loaded: its opacity for this window.
    Connections {
        target: Companion
        function onLayoutRevisionChanged() { win.videoOpacity = Streams.opacityOf(win.slot) / 100 }
    }
    function setOpacity(o) {
        videoOpacity = Math.max(0.5, Math.min(1, Math.round(o * 10) / 10))
        Streams.saveOpacity(slot, Math.round(videoOpacity * 100))
    }
    // Jellyfin: the file as it is, or the server's conversion down to a height.
    readonly property var qualities: jelly ? [
        { id: "original", name: "ORIGINAL" }, { id: "1080", name: "1080P" }, { id: "720", name: "720P" },
        { id: "480", name: "480P" }, { id: "360", name: "360P" }, { id: "audio", name: "SOUND ONLY" }
    ] : [
        { id: "best", name: "SOURCE" }, { id: "1080", name: "1080P" }, { id: "720", name: "720P" },
        { id: "480", name: "480P" }, { id: "360", name: "360P" }, { id: "audio", name: "SOUND ONLY" }
    ]
    readonly property var opacities: [
        { id: "100", name: "100 %" }, { id: "90", name: "90 %" }, { id: "80", name: "80 %" },
        { id: "70", name: "70 %" }, { id: "60", name: "60 %" }, { id: "50", name: "50 %" }
    ]
    function qualityName(q) {
        for (const o of qualities) if (o.id === q) return o.name
        return q + "P"
    }
    property string via: ""
    signal areaChanged

    width: 432
    height: 243
    onXChanged: areaChanged()
    onYChanged: areaChanged()
    onWidthChanged: areaChanged()
    onHeightChanged: areaChanged()
    onVisibleChanged: areaChanged()

    readonly property bool paused: video.paused
    readonly property bool playing: video.state === "playing" || video.state === "buffering" || video.state === "loading"
    readonly property string playState: !active ? "idle" : video.state

    // ---------- YouTube: where it stopped, playlists ----------
    /// Seekable: YouTube, Jellyfin, Twitch's past broadcasts and clips.
    readonly property bool seekable: !!item && (item.kind === "file" || item.kind === "youtube" || item.kind === "twitchvod" || item.kind === "twitchclip" || jelly)
    /// The YouTube video's details as the lists have them.
    /// The playing item's link to share (empty: none, as for Jellyfin).
    function shareLink(at) { return item ? Streams.shareLink(item.kind || "", item.id || "", at || 0) : "" }
    function videoJson() {
        if (!item) return ""
        const v = item.video || {}
        return JSON.stringify({ id: item.id, title: v.title || item.title || video.title || "", channel: v.channel || item.name || "",
                                channelId: v.channelId || "", duration: video.duration || v.duration || 0, published: v.published || "" })
    }
    // save: written now and the marks follow (pause, end, close, switch);
    // else kept in memory (every 10 s while it plays).
    function keepPosition(save) {
        if (item && item.kind === "youtube" && video.position > 0) Library.record(videoJson(), video.position, video.duration, save !== false)
        // Its length, known now, into the stored feeds (once per video).
        if (item && item.kind === "youtube" && video.duration > 0 && !item.live && lengthTold !== item.id) {
            lengthTold = item.id
            Streams.learnLength(item.id, video.duration)
        }
    }
    property string lengthTold: ""
    Timer {
        // Every 10 seconds while a YouTube video plays: where it is (to go on later).
        interval: 10000
        repeat: true
        running: win.active && !!win.item && win.item.kind === "youtube" && video.state === "playing" && !video.paused
        onTriggered: win.keepPosition(false)
    }
    /// What comes next: in a playlist played through (`through`), or in
    /// the list the video was started from; null at the list's end.
    readonly property var nextInQueue: upNext.length > 0 ? upNext[0] : null
    /// What follows, as { at, v } (up to 50): the player's UP NEXT.
    readonly property var upNext: {
        if (!item || item.kind !== "youtube" || !item.queue) return []
        const q = item.queue
        // Looped, the list starts again after its end (a list of one: itself).
        if (item.loop && q.length === 1) return [{ at: 0, v: q[0] }]
        const last = item.loop ? q.length - 1 : q.length - 1 - item.index
        const out = []
        for (let k = 1; k <= last && out.length < 50; k++) {
            const i = (item.index + k) % q.length
            out.push({ at: i, v: q[i] })
        }
        return out
    }
    /// The YouTube video at a place in the list it came from.
    function queued(at) {
        const v = item.queue[at]
        return { kind: "youtube", id: v.id, title: v.title, name: v.channel, video: v, queue: item.queue, index: at,
                 through: !!item.through, loop: !!item.loop, playlist: item.playlist || "" }
    }
    function playAt(at) {
        if (!item || !item.queue || at < 0 || at >= item.queue.length) return
        play(queued(at))
    }
    function playNext() {
        const n = nextInQueue
        if (n) playAt(n.at)
    }
    /// The end of a video, a stream or an episode: what follows, or the
    /// window closes if Settings says so ("Close the player when nothing
    /// follows").
    function nothingFollows() {
        // Not inside the player's own signal: closing lets the player go.
        if (Streams.closeAtEnd && video.state === "ended") Qt.callLater(win.closeIfEnded)
    }
    function closeIfEnded() {
        if (Streams.closeAtEnd && active && video.state === "ended" && nextNote.length === 0) stop()
    }
    Connections {
        target: !win.jelly ? video : null
        // YouTube holds the stream back for an ad: as the visionOS player,
        // try the players without a TV one at once; later steps just wait.
        function onHeldUntilChanged() {
            if (video.heldUntil <= 0 || !win.item || win.item.kind !== "youtube") return
            Companion.log("video", "youtube held back " + Math.round((video.heldUntil - Date.now()) / 1000) + " s as " + win.playerNames[win.playerStep])
            if (win.playerStep === 0 && win.nextPlayer()) win.load(Math.max(0, video.position))
        }
        function onStateChanged() {
            // YouTube's bot check: the background looks at YouTube rest.
            if (video.state === "failed" && win.item && win.item.kind === "youtube" && (video.why || "").indexOf("not a bot") >= 0)
                Streams.botCheck()
            // YouTube as the visionOS player failed: once more with yt-dlp's
            // own choice of players (it may have to wait for YouTube then).
            if (video.state === "failed" && win.item && win.item.kind === "youtube" && win.nextPlayer()) {
                win.load(win.seekable ? Math.max(0, video.position) : 0)
                return
            }
            if (video.state !== "ended" || !win.item) return
            if (win.item.kind === "youtube") {
                Library.record(win.videoJson(), video.duration, video.duration, true)
                const n = win.nextInQueue
                // A playlist played through goes on at once; from any other
                // list, AUTOPLAY first says what comes and waits 5 s.
                if (n && win.item.through) win.playNext()
                else if (n && Streams.autoplay) {
                    win.nextItem = win.queued(n.at)
                    win.nextNote = "NEXT: " + (n.v.title || "")
                    nextTimer.restart()
                } else {
                    win.nothingFollows()
                }
            } else {
                win.nothingFollows()
            }
        }
        function onPausedChanged() { if (video.paused) win.keepPosition(true) }
    }

    /// How smoothly it played, into the app's log (codec, size, hardware
    /// decoder, dropped and late frames; no titles or addresses).
    function logStats() {
        if (!item || typeof video.playStats !== "function") return
        const s = video.playStats()
        if (s) Companion.log("video", label + " " + item.kind + ": " + s)
    }
    function play(what) {
        logStats()
        if (jelly && item && jf.started) jfStopped()
        keepPosition()
        item = what
        if (what.kind === "twitch") quality = Streams.qualityFor(what.id) || Streams.quality
        else if (!jelly) quality = Streams.quality
        tries = 0
        playerStep = 0
        silentLoads = 0
        segments = []
        skipped = ({})
        skipNote = ""
        nextNote = ""
        nextTimer.stop()
        if (jelly) {
            jf = { source: "", session: "", transcode: false, tracks: null, started: false, audioIndex: -1, subIndex: -2 }
            jfSegs = []
            jfSegment = null
            jfSkipped = ({})
            load(what.start || 0)
            return
        }
        load(what.kind === "youtube" ? Library.resumeAt(what.id) || what.start || 0 : 0)
        if (what.kind === "youtube") Streams.loadSegments(slot, what.id)
    }
    function load(start) {
        if (!item) return
        if (jelly) {
            // The server's file and tracks first (prepared), then mpv.
            failure = ""
            pendingStart = start || 0
            preparing = true
            Jellyfin.prepare(slot, item.id, quality, jf.audioIndex >= 0 ? jf.audioIndex : -1)
            return
        }
        const src = JSON.parse(Streams.source(slot, item.kind, item.id, quality))
        if (src.error) {
            failure = src.error
            return
        }
        failure = ""
        via = src.via
        video.volume = mpvVolume(volume)
        // YouTube: yt-dlp asks as the visionOS player first. YouTube places
        // an ad for its TV players and serves their stream only once the ad
        // would have run (mpv 0.41 got 403 and stalled; MN, 0.8.36); the
        // visionOS player got none.
        // yt-dlp's own choice takes tv_samsung first, which YouTube holds
        // back for an ad (MN, 2026-11-21: the ad wait came back), so the
        // next step leaves the TV players out; only the last lets yt-dlp
        // choose freely (and wait).
        video.ytdlOptions = item.kind === "youtube" ? playerOptions[playerStep] : ""
        if (item.kind === "youtube") Companion.log("video", "youtube as " + playerNames[playerStep])
        moved = false
        noPictureFor = 0
        soundSeen = false
        noSoundFor = 0
        video.play(src.url, src.format, start || 0)
    }
    // Screenshots (GC_DEMO=jellyvideo): an episode with its tracks, in its intro.
    function demo() {
        item = { kind: "jellyfin", id: "0".repeat(32), title: "Episode title", name: "Series name · S2 E5", item: null, start: 0 }
        jf = { source: "", session: "", transcode: false, started: false, audioIndex: 1, subIndex: -1,
               tracks: { audio: [{ index: 1, ord: 1, label: "English - AAC - Stereo" }, { index: 2, ord: 2, label: "Deutsch - AC3 - 5.1" }],
                         subs: [{ index: 3, ord: 1, external: false, format: "srt", label: "English" }] } }
        jfSegment = { kind: "intro", start: 0, end: 60 }
    }
    // Development only (GC_TEST_VIDEO): a local file, to check the drawing.
    function playFile(path) {
        item = { kind: "file", id: path, name: "test", title: path }
        video.play(path, "", 0)
    }
    function stop() {
        logStats()
        if (jelly && jf.started) jfStopped()
        keepPosition()
        nextTimer.stop()
        nextNote = ""
        video.stop()
        Streams.stopSource(slot)
        item = null
        failure = ""
    }
    function togglePause() {
        if (video.state === "ended" || video.state === "failed" || video.state === "idle") load(jelly && video.state !== "ended" ? jf.last || 0 : 0)
        else video.paused = !video.paused
    }
    function setVolume(v) {
        volume = Math.max(0, Math.min(100, v))
        video.volume = mpvVolume(volume)
        Streams.saveVolume(volume)
    }
    // mpv's volume is cubic: the bar works like a browser's. Settings →
    // Streams "Video loudness" adds its dB on top (mpv's volume is the cube
    // root of the gain: +6 dB is 100 × 10^(6/60) ≈ 126).
    function mpvVolume(v) { return 100 * Math.cbrt(v / 100) * Math.pow(10, Streams.videoBoost / 60) }
    readonly property int boost: Streams.videoBoost
    onBoostChanged: if (video) video.volume = mpvVolume(volume)
    // Stuck: the time stands still for 4 seconds while it should play (20
    // while it loads, 65 for YouTube, none while YouTube holds it back): a
    // fresh address from yt-dlp (or Streamlink), at the same spot. Three
    // tries in a row, then it says so.
    property real lastPosition: -1
    property int stillFor: 0
    property int tries: 0
    property int goodFor: 0
    property bool reconnecting: false
    // Whether the video moved on since it was (re)loaded: until then it may
    // still be opening (mpv opens YouTube's separate streams after it says
    // "loaded", and ffmpeg knocks again while YouTube holds them back).
    property bool moved: false
    // YouTube: which player yt-dlp asks as (plan 2026-12-06: visionOS, then
    // android_vr, then web_embedded; no web players, no TV players, never
    // yt-dlp's own choice); a failure or a stall moves on a step. MpvVideo
    // adds force-ipv4.
    property int playerStep: 0
    readonly property var playerOptions: [
        "extractor-args=youtube:player_client=visionos",
        "extractor-args=youtube:player_client=android_vr",
        "extractor-args=youtube:player_client=web_embedded"
    ]
    readonly property var playerNames: ["visionos", "android_vr", "web_embedded"]
    function nextPlayer() {
        if (playerStep >= playerOptions.length - 1) return false
        playerStep++
        return true
    }
    // YouTube serves a video only once its ad would have run; mpv waits that
    // long (it says so, video.heldUntil) and the watchdog waits with it.
    property real nowMs: 0
    /// Seconds a YouTube video played with sound and no picture.
    property int noPictureFor: 0
    // YouTube plays on but without its sound: the sound is a stream of its
    // own, and when it doesn't open mpv plays the picture alone and says
    // nothing (MN, 2026-12-19: some videos start silent, loading again
    // helps). Looked at each second until sound was there once; after 3 s
    // without, loaded again at the same spot, the second time as the next
    // player; then left alone (a video without any sound).
    property bool soundSeen: false
    property int noSoundFor: 0
    property int silentLoads: 0
    function checkSound() {
        if (typeof video.hasSound !== "function" || video.hasSound()) {
            soundSeen = true
            if (silentLoads > 0) Companion.log("video", "youtube: sound is there after loading again")
            return
        }
        if (++noSoundFor < 3) return
        if (silentLoads >= 2) {
            soundSeen = true
            Companion.log("video", "youtube: still no sound after loading twice, left as it is")
            return
        }
        silentLoads++
        if (silentLoads === 2) nextPlayer()
        Companion.log("video", "youtube: plays without sound, loading again (" + silentLoads + " of 2)")
        load(Math.max(0, video.position))
    }
    readonly property int heldFor: video.heldUntil > 0 ? Math.max(0, Math.ceil((video.heldUntil - nowMs) / 1000)) : 0
    Timer {
        interval: 1000
        repeat: true
        // Not while Spectacle's selection holds the picture still: no
        // position comes then, and that is no stall.
        running: win.active && win.item.kind !== "file" && !video.paused && !Apps.screenshot && video.frozen !== true
            && (video.state === "playing" || video.state === "buffering" || video.state === "loading")
        onRunningChanged: { win.stillFor = 0; win.lastPosition = video.position; win.nowMs = Date.now() }
        onTriggered: {
            win.nowMs = Date.now()
            if (video.state === "loading" && win.heldFor > 0) {
                win.stillFor = 0
                return
            }
            if (Math.abs(video.position - win.lastPosition) > 0.05 && video.state !== "loading") {
                // A natural step (not the jump to where it resumes).
                const step = video.position - win.lastPosition
                if (win.lastPosition >= 0 && step > 0 && step < 3) win.moved = true
                win.lastPosition = video.position
                win.stillFor = 0
                win.reconnecting = false
                if (++win.goodFor >= 30) win.tries = 0
                // YouTube plays on but only its sound: the visionOS player's
                // video part didn't open (MN, 0.8.40: sound, no picture;
                // Twitch fine). Again as the next player.
                const tube = win.item && win.item.kind === "youtube"
                if (tube && win.playerStep < win.playerOptions.length - 1 && win.moved && video.drawable && !video.hasPicture) {
                    if (++win.noPictureFor >= 3) {
                        win.nextPlayer()
                        win.load(Math.max(0, video.position))
                    }
                } else {
                    win.noPictureFor = 0
                    if (tube && win.moved && !win.soundSeen) win.checkSound()
                }
                return
            }
            win.goodFor = 0
            win.stillFor++
            // Loading: an mpv older than 0.42 doesn't wait for YouTube by
            // itself, ffmpeg knocks again for up to about a minute instead.
            const youtube = win.item && win.item.kind === "youtube"
            const opening = video.state === "loading" || !win.moved
            if (win.stillFor >= (opening ? (youtube ? 65 : 20) : 4)) win.reconnect()
        }
    }
    function reconnect() {
        stillFor = 0
        if (tries >= 3) {
            reconnecting = false
            // mpv's or yt-dlp's last word says why, where it said one.
            failure = "Stuck: it played no further after three new tries. Play starts it again."
                + (video.why ? " (" + video.why + ")" : "")
            video.stop()
            return
        }
        tries++
        reconnecting = true
        // A YouTube video stuck: the next try asks as the next players.
        if (item && item.kind === "youtube") nextPlayer()
        const at = seekable ? Math.max(0, video.position) : 0
        load(at)
    }

    // ---------- Jellyfin ----------
    // What plays on the server: its file and play session, the tracks, the
    // parts to skip; the server hears what plays and how far.
    property var jf: ({})
    property real pendingStart: 0
    property bool preparing: false
    property var jfSegs: []
    property var jfSegment: null
    property var jfSkipped: ({})
    property string nextNote: ""
    property var nextItem: null
    readonly property var skipNames: ({ intro: "SKIP INTRO", recap: "SKIP RECAP", credits: "SKIP CREDITS", preview: "SKIP PREVIEW" })
    Connections {
        target: Jellyfin
        enabled: win.jelly
        function onPrepared(slot, id, answer) {
            if (slot !== win.slot || !win.item || win.item.id !== id) return
            win.preparing = false
            const a = JSON.parse(answer)
            if (a.error) { win.failure = a.error; return }
            const keep = win.jf
            win.jf = { source: a.source, session: a.session, transcode: a.transcode, tracks: a.tracks, started: false,
                       audioIndex: keep.audioIndex >= 0 ? keep.audioIndex : a.tracks.audioIndex,
                       subIndex: keep.subIndex !== undefined && keep.subIndex > -2 ? keep.subIndex : a.tracks.subIndex,
                       last: win.pendingStart }
            video.volume = win.mpvVolume(win.volume)
            video.play(a.url, "", win.pendingStart, a.header)
        }
        function onSegmentsLoaded(slot, id, list) {
            if (slot !== win.slot || !win.item || win.item.id !== id) return
            win.jfSegs = JSON.parse(list)
        }
        function onNextFound(slot, after, next) {
            if (slot !== win.slot || !win.item || win.item.id !== after) return
            const now = win.nextNow
            win.nextNow = false
            if (now && next.length === 0) { win.say("NOTHING FOLLOWS"); return }
            // No next episode or track after the end: nothing follows.
            if (next.length === 0) { win.nothingFollows(); return }
            const it = JSON.parse(next)
            // Asked for by its key: at once.
            if (now) {
                win.play({ kind: "jellyfin", id: it.id, title: it.name, name: it.sub, item: it, start: 0 })
                return
            }
            // The album's next (or previous) track: at once.
            if (it.type === "Audio") {
                win.play({ kind: "jellyfin", id: it.id, title: it.name, name: it.sub, item: it, start: 0 })
                return
            }
            win.nextItem = { kind: "jellyfin", id: it.id, title: it.name, name: it.sub, item: it, start: 0 }
            win.nextNote = "NEXT: " + (it.code ? it.code + " · " : "") + it.name
            nextTimer.restart()
        }
    }
    Timer {
        id: nextTimer
        interval: 5000
        onTriggered: {
            const it = win.nextItem
            win.nextNote = ""
            win.nextItem = null
            if (it) win.play(it)
        }
    }
    function jfReport(kind) {
        if (!jelly || !item) return
        Jellyfin.report(kind, JSON.stringify({ item: item.id, source: jf.source || "", session: jf.session || "",
                                               position: jf.last || 0, paused: video.paused, transcode: !!jf.transcode }))
    }
    function jfStopped() {
        const j = jf
        j.started = false
        jf = j
        jfReport("stopped")
        listsAgain.restart()
    }
    // Continue watching and Next up as the server has them now.
    Timer {
        id: listsAgain
        interval: 1200
        onTriggered: if (Jellyfin.view === "continue" || Jellyfin.view === "nextup") Jellyfin.load(Jellyfin.view, "")
    }
    // Tracks as chosen: the file's own straight in mpv; with the server's
    // conversion, sound comes in the stream and subtitles from the server.
    function jfApplyTracks() {
        const t = jf.tracks
        if (!t) return
        if (!jf.transcode) {
            const a = t.audio.find((x) => x.index === jf.audioIndex)
            if (a) video.setTrack("audio", a.ord)
        }
        const s = t.subs.find((x) => x.index === jf.subIndex)
        if (!s) video.setTrack("subtitle", 0)
        else if (!s.external && !jf.transcode) video.setTrack("subtitle", s.ord)
        else if (s.format) {
            const u = JSON.parse(Jellyfin.subtitle(item.id, jf.source, s.index, s.format))
            if (u.url) video.addSubtitle(u.url)
        }
    }
    function chooseAudio(index) {
        const j = jf
        j.audioIndex = index
        jf = j
        if (jf.transcode) load(video.position)
        else jfApplyTracks()
    }
    function chooseSubtitle(index) {
        const j = jf
        j.subIndex = index
        jf = j
        jfApplyTracks()
    }
    function jfSkip() {
        const seg = jfSegment
        if (!seg) return
        const done = jfSkipped
        done[seg.start] = true
        jfSkipped = done
        jfSegment = null
        video.seek(seg.end, false)
    }
    Timer {
        // Every 10 seconds while it plays: how far (Continue watching).
        interval: 10000
        repeat: true
        running: win.jelly && win.active && !!win.jf.started && !video.paused
        onTriggered: win.jfReport("progress")
    }
    Connections {
        target: win.jelly ? video : null
        function onStateChanged() {
            if (video.state === "playing" && !win.jf.started) {
                const j = win.jf
                j.started = true
                win.jf = j
                win.jfApplyTracks()
                win.jfReport("start")
            } else if (video.state === "ended" && win.jf.started) {
                const j = win.jf
                j.last = video.duration || j.last
                win.jf = j
                win.jfStopped()
                const it = win.item.item
                if (Jellyfin.autoNext && it && it.type === "Episode" && it.seriesId) Jellyfin.findNext(win.slot, it.seriesId, win.item.id)
                else if (it && it.type === "Audio" && it.albumId) Jellyfin.findTrack(win.slot, it.albumId, win.item.id, 1)
                else win.nothingFollows()
            }
        }
        function onPausedChanged() { if (win.jf.started) win.jfReport("progress") }
        function onPositionChanged() {
            const at = video.position
            if (at > 0) { const j = win.jf; j.last = at }
            let seg = null
            for (const s of win.jfSegs) if (at >= s.start && at < s.end - 1) { seg = s; break }
            if (seg !== win.jfSegment) {
                win.jfSegment = seg
                if (seg && Jellyfin.autoSkip && !win.jfSkipped[seg.start]) win.jfSkip()
            }
        }
    }

    // SponsorBlock (when on in Settings): its parts marked on the time line,
    // those set to skip jumped over, with a moment to go back.
    property var segments: []
    property var skipped: ({})
    property var lastSkip: null
    property string skipNote: ""
    readonly property var segmentNames: ({
        sponsor: "Sponsor", selfpromo: "Self-promotion", interaction: "Interaction reminder", intro: "Intro",
        outro: "Outro", preview: "Preview", filler: "Filler", music_offtopic: "Non-music part"
    })
    function segmentColor(c) {
        return ({ sponsor: "#5fcf7a", selfpromo: "#e8d44d", interaction: "#c4a8f0", intro: "#a9a6b2",
                  outro: "#6f6b78", preview: "#e07a3c", filler: "#9b6be8", music_offtopic: "#f2c46b" })[c] || Theme.muted()
    }
    Connections {
        target: Streams
        function onSegmentsLoaded(slot, id, list) {
            if (slot !== win.slot || !win.item || win.item.id !== id) return
            win.segments = JSON.parse(list)
            win.skipped = ({})
        }
    }
    Connections {
        target: video
        function onPositionChanged() {
            const at = video.position
            for (let i = 0; i < win.segments.length; i++) {
                const seg = win.segments[i]
                if (seg.mode !== "skip" || win.skipped[i]) continue
                if (at >= seg.start && at < seg.end - 0.5) {
                    const done = win.skipped
                    done[i] = true
                    win.skipped = done
                    win.lastSkip = seg
                    win.skipNote = "SKIPPED: " + (win.segmentNames[seg.category] || seg.category).toUpperCase()
                    skipNoteTimer.restart()
                    video.seek(seg.end, false)
                    return
                }
            }
        }
    }
    Timer { id: skipNoteTimer; interval: 6000; onTriggered: win.skipNote = "" }

    // Full screen: over everything, the game and the panels; Esc or the
    // button leaves it. Where it was is kept.
    property bool fullScreen: false
    property rect before
    function toggleFullScreen() {
        if (!parent) return
        if (!fullScreen) {
            before = Qt.rect(x, y, width, height)
            fullScreen = true
            fitScreen()
        } else {
            fullScreen = false
            x = before.x; y = before.y; width = before.width; height = before.height
        }
    }
    function fitScreen() { x = 0; y = 0; width = parent.width; height = parent.height }
    onActiveChanged: if (!active && fullScreen) toggleFullScreen()
    Shortcut {
        sequence: "Escape"
        enabled: win.fullScreen && !Companion.locked
        onActivated: win.toggleFullScreen()
    }

    // Full screen: the pointer hides after it stood still for a while
    // (Settings → Streams → Videos, 10 s by default; MN, 2026-11-18), the
    // bars with it; any move brings both back. One single-shot timer, only
    // while full screen and the pointer stands.
    readonly property var keyPrefs: PK.prefs(Streams.player)
    property bool pointerIdle: false
    readonly property bool hidesPointer: fullScreen && active && keyPrefs.hide_pointer > 0 && !Companion.locked
    onHidesPointerChanged: { pointerIdle = false; if (hidesPointer) idleTimer.restart(); else idleTimer.stop() }
    property point pointerAt: Qt.point(-1, -1)
    function pointerMoved(at) {
        if (!hidesPointer) return
        if (Math.abs(at.x - pointerAt.x) < 2 && Math.abs(at.y - pointerAt.y) < 2) return
        pointerAt = at
        pointerIdle = false
        idleTimer.restart()
    }
    Timer {
        id: idleTimer
        interval: Math.max(1, win.keyPrefs.hide_pointer) * 1000
        onTriggered: {
            if (!win.hidesPointer) return
            // A list open stays usable: the pointer waits for it.
            if (win.anyPicker) restart()
            else win.pointerIdle = true
        }
    }

    // The player's keys (MN, 2026-11-18): after a click into the window
    // (the surface takes keys then) and in full screen. Changed in Settings
    // → Streams → Videos; playerkeys.js holds the list.
    readonly property bool keysOn: keyPrefs.keys && active && !Companion.locked
    property bool muted: false
    /// A key asked for the next episode: it plays at once when found.
    property bool nextNow: false
    Repeater {
        model: PK.ACTIONS
        delegate: Item {
            required property var modelData
            Shortcut {
                sequences: PK.keysOf(win.keyPrefs, modelData.id)
                enabled: win.keysOn
                onActivated: win.keyAction(modelData.id)
            }
        }
    }
    // 0 to 9: to 0 % to 90 % (fixed).
    Repeater {
        model: 10
        delegate: Item {
            required property int index
            Shortcut {
                sequence: String(index)
                enabled: win.keysOn
                onActivated: win.seekTo(win.video.duration * index / 10)
            }
        }
    }
    function keyAction(id) {
        const p = keyPrefs
        switch (id) {
        case "pause": {
            const wasPlaying = playing && !video.paused
            togglePause()
            say(wasPlaying ? "PAUSED" : "PLAY")
            break
        }
        case "back": seekBy(-p.seek_step); break
        case "forward": seekBy(p.seek_step); break
        case "backLong": seekBy(-10); break
        case "forwardLong": seekBy(10); break
        case "volumeUp": case "volumeDown":
            muted = false
            setVolume(volume + (id === "volumeUp" ? p.volume_step : -p.volume_step))
            say("VOLUME " + volume + " %")
            break
        case "mute": muted = !muted; say(muted ? "MUTED" : "SOUND ON"); break
        case "fullScreen": toggleFullScreen(); break
        case "start": seekTo(0); break
        case "end": seekTo(video.duration - 1); break
        case "chapterBack": case "chapterNext": chapterStep(id === "chapterNext" ? 1 : -1); break
        case "slower": case "faster": {
            if (!seekable) break
            const list = PK.SPEEDS
            let at = 0
            for (let i = 0; i < list.length; i++) if (list[i] <= video.speed + 0.01) at = i
            at = Math.max(0, Math.min(list.length - 1, at + (id === "faster" ? 1 : -1)))
            video.speed = list[at]
            say(list[at] + "×")
            break
        }
        case "normalSpeed": if (seekable) { video.speed = 1; say("1×") } break
        case "next": nextByKey(); break
        case "previous": previousByKey(); break
        case "skip": skipByKey(); break
        case "subtitles": cycleTrack(subtitlePicker, (i) => chooseSubtitle(i), "SUBTITLES"); break
        case "audio": cycleTrack(audioPicker, (i) => chooseAudio(i), "SOUND"); break
        case "chat": if (slot === "twitch") Streams.saveChatOpen(!Streams.chatOpen); break
        case "info": peekTimer.restart(); break
        }
    }
    function seekBy(d) {
        if (!seekable || video.duration <= 0) return
        video.seek(d, true)
        say((d < 0 ? "− " : "+ ") + Math.abs(d) + " s")
    }
    function seekTo(t) {
        if (!seekable || video.duration <= 0) return
        video.seek(Math.max(0, Math.min(video.duration, t)), false)
        say(clock(Math.max(0, t)) + " / " + clock(video.duration))
    }
    function chapterStep(step) {
        const c = video.chapters
        if (!seekable || c.length < 2) return
        let at = -1
        c.forEach((x, i) => { if (x.time <= video.position) at = i })
        // Back a few seconds into a chapter: its start first, as players do.
        let to = step > 0 ? at + 1 : (at >= 0 && video.position - c[at].time > 3 ? at : at - 1)
        to = Math.max(0, Math.min(c.length - 1, to))
        if (step > 0 && to === at) return
        video.seek(c[to].time, false)
        say(c[to].title || "CHAPTER " + (to + 1))
    }
    function nextByKey() {
        if (nextItem) {
            const it = nextItem
            nextTimer.stop(); nextNote = ""; nextItem = null
            play(it)
        } else if (nextInQueue) {
            playNext()
        } else if (music && item.item.albumId) {
            Jellyfin.findTrack(slot, item.item.albumId, item.id, 1)
        } else if (jelly && item && item.item && item.item.type === "Episode" && item.item.seriesId) {
            nextNow = true
            Jellyfin.findNext(slot, item.item.seriesId, item.id)
        } else {
            say("NOTHING FOLLOWS")
        }
    }
    function previousByKey() {
        if (music && item.item.albumId) Jellyfin.findTrack(slot, item.item.albumId, item.id, -1)
        else if (item && item.kind === "youtube" && item.queue && item.index > 0) playAt(item.index - 1)
        else if (seekable && video.duration > 0) seekTo(0)
    }
    function skipByKey() {
        if (jelly && jfSegment) { jfSkip(); return }
        // The SponsorBlock part it is in now (also one only marked).
        const at = video.position
        for (let i = 0; i < segments.length; i++) {
            const seg = segments[i]
            if (at >= seg.start && at < seg.end - 0.5) {
                video.seek(seg.end, false)
                say("SKIPPED: " + (segmentNames[seg.category] || seg.category).toUpperCase())
                return
            }
        }
    }
    function cycleTrack(picker, choose, label) {
        const o = picker.options
        if (!jelly || o.length < 2) return
        let at = o.findIndex((x) => x.id === picker.current)
        at = (at + 1) % o.length
        choose(Number(o[at].id))
        say(label + ": " + o[at].name)
    }
    // "I": the bars for a moment.
    Timer { id: peekTimer; interval: 3000 }
    // What a key did, a moment in the window's top centre.
    property string osd: ""
    function say(text) { osd = text; osdTimer.restart() }
    Timer { id: osdTimer; interval: 1200; onTriggered: win.osd = "" }
    Rectangle {
        visible: win.osd.length > 0 && !win.compact
        z: 40
        anchors.horizontalCenter: parent.horizontalCenter
        y: win.showBars ? 48 : 14
        width: osdText.implicitWidth + 24
        height: 30
        color: Qt.rgba(12 / 255, 12 / 255, 15 / 255, 0.85)
        Text {
            id: osdText
            style: Theme.textStyle(); styleColor: Theme.shadow
            anchors.centerIn: parent
            text: win.osd
            color: Theme.text()
            font.family: Theme.display
            font.pixelSize: 14
            font.weight: Font.Bold
            font.letterSpacing: 1.5
        }
    }

    function setQuality(q) {
        if (jelly) Jellyfin.saveQuality(q)
        else Streams.saveQuality(q)
        quality = q
        if (item && item.kind === "twitch") Streams.saveChannelQuality(item.id, q)
        const at = seekable ? video.position : 0
        load(at)
    }

    property string failure: ""
    Connections {
        target: Streams
        function onSourceFailed(slot, why) { if (slot === win.slot) win.failure = why }
    }

    // Placed like a panel: where it was left and its size.
    property bool placed: false
    function place() {
        if (placed || !parent || parent.width <= 0 || parent.height <= 0) return
        const saved = Companion.placeOf(panelId)
        if (saved.length > 0) {
            const p = JSON.parse(saved)
            if (p.w > 0) width = Math.max(240, Math.min(p.w, parent.width))
            if (p.grow > 0) height = Math.max(135, Math.min(p.grow, parent.height))
            x = p.x
            y = p.y
        } else {
            x = jelly ? (parent.width - width) / 2 : rightSide ? parent.width - width - 40 : 40
            y = parent.height - height - 120
        }
        x = Math.max(0, Math.min(x, parent.width - width))
        y = Math.max(0, Math.min(y, parent.height - 40))
        if (compact) {
            fullHeight = height
            y = y + height - compactHeight
            height = compactHeight
        }
        placed = true
    }
    // Another screen (Settings → Display "Show on"): stay on it.
    function keepOnScreen() {
        if (!placed || fullScreen || !parent || parent.width <= 0) return
        width = Math.min(width, parent.width)
        height = Math.min(height, parent.height)
        x = Math.max(0, Math.min(x, parent.width - width))
        y = Math.max(0, Math.min(y, parent.height - 40))
    }
    Component.onCompleted: {
        place()
        // Screenshots: GC_DEMO=video,quality or video,opacity opens that list.
        if (nativeWindow.demo.indexOf("quality") >= 0) qualityPicker.open = true
        if (nativeWindow.demo.indexOf("opacity") >= 0) opacityPicker.open = true
        if (nativeWindow.demo.indexOf("fullscreen") >= 0) Qt.callLater(toggleFullScreen)
        if (nativeWindow.demo.indexOf("sponsor") >= 0) {
            segments = [{ category: "sponsor", start: 1, end: 2.5, mode: "skip" }, { category: "outro", start: 6.5, end: 8, mode: "show" }]
            lastSkip = segments[0]
            skipNote = "SKIPPED: SPONSOR"
        }
    }
    onParentChanged: place()
    Connections {
        target: win.parent
        function onWidthChanged() { win.place(); win.keepOnScreen(); if (win.fullScreen) win.fitScreen() }
        function onHeightChanged() { win.place(); win.keepOnScreen(); if (win.fullScreen) win.fitScreen() }
    }
    Connections {
        target: Companion
        function onLayoutRevisionChanged() { win.placed = false; win.place() }
    }
    function remember() {
        // A strip keeps the place and size it has with a picture.
        if (compact) Companion.savePlace(panelId, x, Math.max(0, y - (fullHeight - height)), width, fullHeight)
        else Companion.savePlace(panelId, x, y, width, height)
    }

    // The picture on its own (HDR) surface under the window: the window
    // stays see-through over it (MN, 2026-11-18, "Weg C").
    /// An HDR video on the HDR surface (PQ described): the bar says "HDR".
    readonly property bool hdrShown: !!video.hdrState && video.hdrState.indexOf("hdr (") === 0
    /// An HDR video, whichever way it is drawn.
    readonly property bool hdrSource: !!video.sourceHdr
    // A YouTube video shown in HDR is noted for the lists' HDR badges.
    onHdrShownChanged: if (hdrShown && item && item.kind === "youtube" && item.id) Streams.noteHdr(item.id)
    readonly property bool hdrSurface: {
        const v = videoLoader.item
        return !!v && v.visible && (v.hdrState.indexOf("sdr") === 0 || v.hdrState.indexOf("hdr") === 0)
    }
    Rectangle {
        anchors.fill: parent
        visible: !win.hdrSurface
        color: "#0e0d11"
        opacity: win.videoOpacity
    }
    // The player exists only while something plays: closed, mpv and all
    // its video memory (decoder, frames) are let go.
    Loader {
        id: videoLoader
        anchors.fill: parent
        active: win.active
        sourceComponent: Component {
            MpvVideo {
                opacity: win.videoOpacity
                visible: drawable && !win.compact
                // Still while it is dragged or resized (the sound plays on;
                // a picture redrawn with every move made the move stutter,
                // MN 0.8.49), and while Spectacle's selection lies over the
                // frozen screen (Print).
                frozen: Apps.screenshot || (!!win.Window.window && (win.Window.window.settling === true || win.Window.window.held === true))
                hwdec: Streams.hwdec
                levelling: Streams.evenLoudness
                // Jellyfin: the home network's server, nothing else.
                local: win.jelly
                muted: win.muted
                audioName: "Game Companion · " + (win.jelly ? "Jellyfin" : win.slot === "twitch" ? "Twitch" : "YouTube")
                // Per source (Settings → Streams → Videos → HDR). Only at
                // full opacity: the HDR surface's own opacity (the
                // compositor's alpha modifier) wasn't honoured on MN's KWin
                // (2026-11-25, the video stayed solid), so a see-through
                // video is drawn by Qt, as before 0.8.75. Back at 100 %,
                // HDR returns with the next video.
                hdr: win.videoOpacity >= 0.995 && win.keyPrefs.hdr && (win.jelly ? win.keyPrefs.hdr_jellyfin : win.slot === "twitch" ? win.keyPrefs.hdr_twitch : win.keyPrefs.hdr_youtube)
                onHdrStateChanged: Companion.log("video", "hdr " + hdrState + (hdrInfo ? " · " + hdrInfo : ""))
                onHdrNote: (line) => Companion.log("video", "hdr mpv " + line)
                onReloadNeeded: (at) => {
                    if (!win.item) return
                    if (win.item.kind === "file") play(win.item.id, "", at)
                    else win.load(win.seekable ? at : 0)
                }
            }
        }
    }
    // A music track: its album's cover over the (empty or tiny) picture.
    Rectangle {
        anchors.fill: parent
        visible: win.music && !win.compact
        color: "#0e0d11"
        opacity: win.videoOpacity
        Image {
            anchors.fill: parent
            anchors.margins: 12
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            source: win.music ? (win.item.item.picture || "") : ""
        }
    }
    readonly property var video: videoLoader.item || idleVideo
    QtObject {
        id: idleVideo
        property string state: "idle"
        property string hdrState: ""
        property bool sourceHdr: false
        property string error: ""
        property string title: ""
        property bool paused: false
        property bool muted: false
        property real volume: 0
        property real position: 0
        property real duration: 0
        property bool drawable: true
        property var chapters: []
        property real speed: 1
        property real heldUntil: 0
        property string why: ""
        property string ytdlOptions: ""
        property bool hasPicture: true
        function hasSound() { return true }
        function play(url, format, start, header) { return false }
        function setTrack(kind, id) {}
        function addSubtitle(url) {}
        function stop() {}
        function seek(seconds, relative) {}
    }
    // Where frames can't be drawn (screenshots), or while it loads.
    Text { style: Theme.textStyle(); styleColor: Theme.shadow;
        anchors.centerIn: parent
        visible: !win.compact && (!video.drawable || win.preparing || win.playState === "loading" || win.reconnecting || win.playState === "failed" || win.failure.length > 0)
        width: parent.width - 40
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: win.failure.length > 0 ? win.failure
            : win.playState === "failed" ? "Doesn't play: " + video.error
            : win.playState === "loading" && win.heldFor > 0 ? "YouTube holds it back for its ad · starts in " + win.heldFor + " s"
            : win.reconnecting ? "RECONNECTING…"
            : win.playState === "loading" || win.preparing ? "LOADING…"
            : win.label.toUpperCase() + " VIDEO"
        color: win.failure.length > 0 || win.playState === "failed" ? Theme.red : "#5b5866"
        font.family: Theme.display
        font.pixelSize: 13
        font.weight: Font.Bold
        font.letterSpacing: 3
    }

    // The pointer anywhere on the window, its buttons too, keeps the bars;
    // they go a moment after it leaves (no flicker between the buttons).
    HoverHandler {
        id: pointerOn
        enabled: !Companion.locked
        // Any move over the window, its buttons too: the pointer is back.
        // (Qt sends hover again with every frame while a video plays, at
        // the same place: only a real move counts.)
        onPointChanged: win.pointerMoved(point.scenePosition)
    }
    readonly property bool anyPicker: qualityPicker.open || opacityPicker.open || audioPicker.open || subtitlePicker.open
        || speedPicker.open || chapterPicker.open || playlistPicker.open || sharePicker.open || upNextPicker.open || newListBox.visible
    readonly property bool barsWanted: (pointerOn.hovered && !pointerIdle) || anyPicker || peekTimer.running
    onBarsWantedChanged: if (!barsWanted) barsLinger.restart()
    Timer { id: barsLinger; interval: 700 }

    // Dragging, and a double click pauses (unlocked only; locked, nothing
    // here takes the pointer).
    MoveArea {
        id: hover
        anchors.fill: parent
        enabled: !Companion.locked
        hoverEnabled: true
        target: win
        moves: !win.fullScreen
        cursorShape: win.pointerIdle ? Qt.BlankCursor : pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onReleased: if (!win.fullScreen) win.remember()
        onDoubleClicked: win.togglePause()
        // The wheel: louder and quieter by the volume step (MN, 2026-11-18).
        // A notch is 120; a touchpad's small steps add up to one.
        property real wheelSum: 0
        onWheel: (w) => {
            if (!win.keyPrefs.wheel_volume || !win.active) { w.accepted = false; return }
            wheelSum += w.angleDelta.y
            const notches = Math.trunc(wheelSum / 120)
            if (notches === 0) return
            wheelSum -= notches * 120
            win.muted = false
            win.setVolume(win.volume + notches * win.keyPrefs.volume_step)
            win.say("VOLUME " + win.volume + " %")
        }
    }
    // The picture inside the grab frame (MN, 2026-12-30): a click pauses or
    // plays on, a double click on the left third goes back, on the right
    // third on (each further quick click adds a step), in the middle full
    // screen. The pause waits for the double click time, so a double click
    // never stops the picture for a moment. Round it a frame as wide as the
    // top bar moves the window (the bars' free spots too); full screen has
    // no frame. Locked, nothing here takes the pointer.
    readonly property int grabFrame: 34
    readonly property bool tightTop: width < 600
    MouseArea {
        id: picture
        enabled: !Companion.locked && !win.compact
        anchors.fill: parent
        anchors.leftMargin: win.fullScreen ? 0 : win.grabFrame
        anchors.rightMargin: win.fullScreen ? 0 : win.grabFrame
        anchors.topMargin: win.fullScreen && !win.showBars ? 0 : 36
        anchors.bottomMargin: win.fullScreen && !win.showBars ? 0 : 38 + 28
        cursorShape: win.pointerIdle ? Qt.BlankCursor : Qt.ArrowCursor
        property string streak: ""
        property int streakSum: 0
        // 10 s, as the bar's « 10 / 10 » and the sketch MN said yes to
        // (the keys keep their own step from Settings).
        readonly property int step: 10
        // A click that only closes an open menu neither pauses nor jumps
        // (QA, 0.8.159).
        property bool closedMenu: false
        onPressed: {
            closedMenu = win.anyPicker
            if (closedMenu) win.closePickers()
        }
        function third(x) { return x < width / 3 ? "back" : x > width * 2 / 3 ? "on" : "middle" }
        function jump(side) {
            if (!win.seekable || video.duration <= 0) return
            if (streak !== side) streakSum = 0
            streak = side
            streakSum += step
            video.seek(side === "back" ? -step : step, true)
            jumpNote.text = side === "back" ? "« " + streakSum + " s" : streakSum + " s »"
            jumpNote.side = side
            streakTimer.restart()
        }
        onClicked: (m) => {
            if (closedMenu) return
            const side = third(m.x)
            // Within a run of jumps a single click jumps again.
            if (streakTimer.running && side === streak) { tapTimer.stop(); jump(side); return }
            tapTimer.restart()
        }
        onDoubleClicked: (m) => {
            tapTimer.stop()
            if (closedMenu) return
            const side = third(m.x)
            if (side === "middle") win.toggleFullScreen()
            else jump(side)
        }
        Timer {
            id: tapTimer
            interval: Qt.styleHints.mouseDoubleClickInterval
            onTriggered: {
                const wasPlaying = win.playing && !video.paused
                win.togglePause()
                win.say(wasPlaying ? "PAUSED" : "PLAY")
            }
        }
        Timer { id: streakTimer; interval: 700; onTriggered: { picture.streak = ""; picture.streakSum = 0 } }
    }
    // How far a run of double clicks went, on its side.
    Rectangle {
        id: jumpBox
        visible: streakTimer.running && jumpNote.text.length > 0 && !win.compact
        z: 40
        anchors.verticalCenter: parent.verticalCenter
        x: jumpNote.side === "back" ? parent.width * 0.14 : parent.width * 0.86 - width
        width: jumpNote.implicitWidth + 36
        height: 48
        radius: 24
        color: Qt.rgba(0, 0, 0, 0.55)
        Text {
            id: jumpNote
            property string side: ""
            style: Theme.textStyle(); styleColor: Theme.shadow
            anchors.centerIn: parent
            color: Theme.text()
            font.family: Theme.display
            font.pixelSize: 20
            font.weight: Font.Bold
        }
    }
    readonly property bool showBars: compact || (!Companion.locked && (barsWanted || barsLinger.running || nativeWindow.demo.indexOf("video") >= 0))
    onShowBarsChanged: if (!showBars) closePickers()
    function openUpNext() { closePickers(); upNextPicker.open = true }
    function openShare() { closePickers(); sharePicker.open = true }
    function openNewList() { closePickers(); newListBox.start(videoJson()) }
    function closePickers() {
        qualityPicker.open = false; opacityPicker.open = false; audioPicker.open = false; subtitlePicker.open = false
        speedPicker.open = false; chapterPicker.open = false; playlistPicker.open = false; sharePicker.open = false; upNextPicker.open = false; if (newListBox.visible) newListBox.done(false)
    }
    /// The chapter at a time ("" none).
    function chapterAt(t) {
        let name = ""
        for (const c of video.chapters) if (c.time <= t) name = c.title || ""
        return name
    }

    // Top bar: name, pin, quality, close.
    Rectangle {
        visible: win.showBars
        anchors.top: parent.top
        anchors.topMargin: 2
        width: parent.width
        height: 34
        color: Qt.rgba(12 / 255, 12 / 255, 15 / 255, 0.85)
        Row {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.right: topButtons.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 7
                height: 7
                color: win.playState === "playing" ? Theme.red : win.playState === "failed" ? Theme.red : Theme.dim()
            }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                anchors.verticalCenter: parent.verticalCenter
                text: win.label.toUpperCase()
                color: Theme.accent()
                font.family: Theme.display
                font.pixelSize: 12
                font.weight: Font.Bold
                font.letterSpacing: 1.5
            }
            // HDR at a glance (MN, 2026-11-18): gold "HDR" while an HDR video
            // shows in HDR, grey "SDR" while an HDR video shows without it.
            Rectangle {
                id: hdrBadge
                visible: win.hdrShown || win.hdrSource
                anchors.verticalCenter: parent.verticalCenter
                width: hdrText.implicitWidth + 10
                height: 16
                color: "transparent"
                border.width: 1
                border.color: win.hdrShown ? Theme.accent() : Theme.dim()
                Text {
                    id: hdrText
                    anchors.centerIn: parent
                    text: win.hdrShown ? "HDR" : "SDR"
                    color: win.hdrShown ? Theme.accent() : Theme.dim()
                    font.family: Theme.display
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 1
                }
            }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 90 - (hdrBadge.visible ? hdrBadge.width + 8 : 0)
                elide: Text.ElideRight
                text: win.item ? (win.item.kind === "twitch" ? win.item.name + (win.item.game ? " · " + win.item.game : "")
                    : win.item.kind === "twitchvod" || win.item.kind === "twitchclip" ? [win.item.name, win.item.title].filter((t) => t).join(" · ")
                    : win.jelly ? [win.item.title, win.item.name].filter((t) => t).join(" · ")
                    : (win.item.title || video.title)) : ""
                color: Theme.textSoft()
                font.family: Theme.body
                font.pixelSize: 12
            }
        }
        Row {
            id: topButtons
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: pinRow.implicitWidth + 16
                height: 26
                color: win.pinned ? Theme.tint(0.16) : "transparent"
                Row {
                    id: pinRow
                    anchors.centerIn: parent
                    spacing: 4
                    HudIcon { anchors.verticalCenter: parent.verticalCenter; name: "pin"; size: 12; filled: win.pinned; color: win.pinned ? Theme.accent() : Theme.muted() }
                    Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !win.tightTop || win.shareLink(0).length === 0
                        text: win.pinned ? "PINNED" : "PIN"
                        color: win.pinned ? Theme.accent() : Theme.muted()
                        font.family: Theme.display
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        font.letterSpacing: 1.5
                    }
                }
                PressArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Companion.togglePin(win.panelId)
                }
                Accessible.role: Accessible.CheckBox
                Accessible.name: win.pinned ? "Pinned: stays when the hub is hidden" : "Pin: stay when the hub is hidden"
            }
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: qualityText.implicitWidth + 14
                height: 26
                Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                    id: qualityText
                    anchors.centerIn: parent
                    text: win.qualityName(win.quality) + " ▾"
                    color: qualityPicker.open ? Theme.accent() : qualityMouse.containsMouse ? Theme.text() : Theme.muted()
                    font.family: Theme.display
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    font.letterSpacing: 1
                }
                PressArea {
                    id: qualityMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { const o = !qualityPicker.open; win.closePickers(); qualityPicker.open = o }
                }
                Accessible.role: Accessible.ComboBox
                Accessible.name: "Quality: " + win.qualityName(win.quality)
            }
            TrackButton {
                visible: video.chapters.length > 1
                text: "CHAPTERS"
                picker: chapterPicker
            }
            IconButton {
                visible: !!win.item && win.item.kind === "youtube"
                anchors.verticalCenter: parent.verticalCenter
                readonly property bool on: Library.revision >= 0 && !!win.item && JSON.parse(Library.mark(win.item.id)).quick
                icon: "bookmark"
                iconSize: 13
                filled: on
                color: on ? Theme.accent() : Theme.muted()
                tip: on ? "Remove from the bookmark list" : "Bookmark"
                onClicked: Library.toggleQuick(win.videoJson())
            }
            IconButton {
                visible: !!win.item && win.item.kind === "youtube"
                anchors.verticalCenter: parent.verticalCenter
                readonly property bool on: !!description.video
                icon: "info"
                iconSize: 14
                color: on ? Theme.accent() : Theme.muted()
                tip: on ? "Hide the description" : "Description"
                onClicked: on ? description.close() : description.show({ id: win.item.id, title: win.item.title || "", channel: win.item.name || "" })
            }
            TrackButton {
                visible: !!win.item && win.item.kind === "youtube"
                text: "PLAYLIST"
                picker: playlistPicker
            }
            TrackButton {
                visible: win.shareLink(0).length > 0
                // Narrow, an arrow and no PIN word leave the title its room.
                text: win.tightTop ? "↗" : "SHARE"
                picker: sharePicker
            }
            TrackButton {
                visible: win.jelly && !!win.jf.tracks && win.jf.tracks.audio.length > 1
                text: "SOUND"
                picker: audioPicker
            }
            TrackButton {
                visible: win.jelly && !!win.jf.tracks && win.jf.tracks.subs.length > 0
                text: "SUBS"
                picker: subtitlePicker
            }
            IconButton {
                visible: !!win.item && win.item.kind === "twitch"
                anchors.verticalCenter: parent.verticalCenter
                icon: "chat"
                iconSize: 13
                filled: Streams.chatOpen
                color: Streams.chatOpen ? Theme.accent() : Theme.muted()
                tip: Streams.chatOpen ? "Hide the chat" : "Show the chat"
                onClicked: Streams.saveChatOpen(!Streams.chatOpen)
            }
            IconButton {
                visible: !win.compact
                anchors.verticalCenter: parent.verticalCenter
                icon: win.fullScreen ? "shrink" : "expand"
                iconSize: 13
                color: win.fullScreen ? Theme.accent() : Theme.muted()
                tip: win.fullScreen ? "Leave full screen (Esc)" : "Full screen"
                onClicked: win.toggleFullScreen()
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: "close"
                iconSize: 12
                color: Theme.muted()
                tip: "Close the video"
                onClicked: win.stop()
            }
        }
    }

    // Bottom bar: pause, volume, time line, opacity, the size corner.
    Rectangle {
        id: bottomBar
        visible: win.showBars
        anchors.bottom: parent.bottom
        width: parent.width
        height: 38
        color: Qt.rgba(12 / 255, 12 / 255, 15 / 255, 0.85)
        Row {
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: win.playing && !video.paused ? "pause" : "play"
                filled: !(win.playing && !video.paused)
                tip: win.playing && !video.paused ? "Pause" : "Play"
                onClicked: win.togglePause()
            }
            VolumeBar {
                anchors.verticalCenter: parent.verticalCenter
                compact: true
                step: win.keyPrefs.volume_step
                value: win.volume
                onStepped: (d) => win.setVolume(win.volume + d)
                onPicked: (v) => win.setVolume(v)
            }
            IconButton {
                visible: win.music && !!win.item.item.albumId
                anchors.verticalCenter: parent.verticalCenter
                icon: "prev"
                iconSize: 13
                color: Theme.text()
                tip: "Previous track"
                onClicked: Jellyfin.findTrack(win.slot, win.item.item.albumId, win.item.id, -1)
            }
            IconButton {
                visible: win.music && !!win.item.item.albumId
                anchors.verticalCenter: parent.verticalCenter
                icon: "next"
                iconSize: 13
                color: Theme.text()
                tip: "Next track"
                onClicked: Jellyfin.findTrack(win.slot, win.item.item.albumId, win.item.id, 1)
            }
            // Narrow, UP NEXT takes their room (the time line still jumps).
            SeekButton { back: true; visible: !win.music && video.duration > 0 && (win.upNext.length === 0 || win.width >= 560) }
            SeekButton { back: false; visible: !win.music && video.duration > 0 && (win.upNext.length === 0 || win.width >= 560) }
            IconButton {
                id: nextButton
                visible: !!win.nextInQueue
                anchors.verticalCenter: parent.verticalCenter
                icon: "next"
                iconSize: 13
                color: Theme.text()
                tip: win.nextInQueue ? "Next: " + win.nextInQueue.v.title : ""
                onClicked: win.playNext()
            }
            // The next videos of the list it came from; a click plays one.
            TrackButton {
                id: upNextButton
                visible: win.upNext.length > 0
                text: "UP NEXT"
                picker: upNextPicker
            }
            // YouTube: the next video follows by itself at the end (also the
            // first row of UP NEXT, where the bar has no room for it).
            Item {
                id: autoplayButton
                // From 640 px; narrower, UP NEXT's header has it.
                visible: win.upNext.length > 0 && !win.item.through && win.width >= 640
                anchors.verticalCenter: parent.verticalCenter
                width: autoRow.implicitWidth + 12
                height: 26
                Row {
                    id: autoRow
                    anchors.centerIn: parent
                    spacing: 5
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6
                        height: 6
                        color: Streams.autoplay ? Theme.accent() : Theme.dim()
                    }
                    Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                        anchors.verticalCenter: parent.verticalCenter
                        text: "AUTOPLAY"
                        color: Streams.autoplay ? Theme.accent() : autoMouse.containsMouse ? Theme.text() : Theme.muted()
                        font.family: Theme.display
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                    }
                }
                PressArea {
                    id: autoMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Streams.saveAutoplay(!Streams.autoplay)
                }
                Accessible.role: Accessible.CheckBox
                Accessible.checked: Streams.autoplay
                Accessible.name: "Autoplay: the next video follows at the end"
            }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                anchors.verticalCenter: parent.verticalCenter
                // Small, the time line's own label says it.
                visible: video.duration > 0 && win.width >= (win.upNext.length > 0 ? 760 : 470)
                text: win.clock(timeLine.dragging ? timeLine.at : video.position) + " / " + win.clock(video.duration)
                color: timeLine.dragging ? Theme.accent() : Theme.muted()
                font.family: Theme.body
                font.pixelSize: 11
            }
        }
        Item {
            // Narrow, with UP NEXT beside the time buttons, there is no room for it.
            visible: win.seekable && video.duration > 0 && (win.upNext.length === 0 || win.width >= 520)
            anchors.right: opacityItem.left
            anchors.verticalCenter: parent.verticalCenter
            width: speedText.implicitWidth + 12
            height: 26
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                id: speedText
                anchors.centerIn: parent
                text: (Math.round(video.speed * 100) / 100) + "× ▾"
                color: speedPicker.open || Math.abs(video.speed - 1) > 0.01 ? Theme.accent() : speedMouse.containsMouse ? Theme.text() : Theme.muted()
                font.family: Theme.display
                font.pixelSize: 12
                font.weight: Font.Bold
            }
            PressArea {
                id: speedMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { const o = !speedPicker.open; win.closePickers(); speedPicker.open = o }
            }
            Accessible.role: Accessible.ComboBox
            Accessible.name: "Speed: " + speedText.text
        }
        Item {
            id: opacityItem
            anchors.right: parent.right
            anchors.rightMargin: 22
            anchors.verticalCenter: parent.verticalCenter
            width: opacityText.implicitWidth + 12
            height: 26
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                id: opacityText
                anchors.centerIn: parent
                text: "◐ " + Math.round(win.videoOpacity * 100) + " % ▾"
                color: opacityPicker.open ? Theme.accent() : opacityMouse.containsMouse ? Theme.text() : Theme.muted()
                font.family: Theme.display
                font.pixelSize: 12
                font.weight: Font.Bold
            }
            PressArea {
                id: opacityMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                // A list of 100 to 50 %; the wheel steps by 10 too.
                onClicked: { const o = !opacityPicker.open; win.closePickers(); opacityPicker.open = o }
                onWheel: (w) => win.setOpacity(win.videoOpacity + (w.angleDelta.y > 0 ? 0.1 : -0.1))
            }
            Accessible.role: Accessible.ComboBox
            Accessible.name: "How much of the video shows: " + opacityText.text
        }
    }
    // The time line over the bottom bar: a click jumps, dragging shows
    // where to and jumps on letting go.
    Item {
        id: timeLine
        visible: win.showBars && video.duration > 0
        anchors.bottom: bottomBar.top
        width: parent.width
        height: 16
        readonly property bool dragging: seekMouse.pressed
        readonly property bool hot: seekMouse.containsMouse || dragging
        property real at: 0
        function timeAt(px) { return video.duration * Math.max(0, Math.min(1, px / width)) }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            // Taller to hit (MN, 2026-12-30): 10 px, 14 under the pointer.
            height: timeLine.hot ? 14 : 10
            color: Qt.rgba(58 / 255, 56 / 255, 66 / 255, 0.9)
            Rectangle {
                width: video.duration > 0 ? parent.width * (timeLine.dragging ? timeLine.at : video.position) / video.duration : 0
                height: parent.height
                color: Theme.accent()
            }
            // Chapters: a thin gap where each begins.
            Repeater {
                model: video.duration > 0 ? video.chapters : []
                delegate: Rectangle {
                    required property var modelData
                    visible: modelData.time > 0
                    x: parent.width * modelData.time / video.duration - 1
                    width: 2
                    height: parent.height
                    color: "#0c0c0f"
                    z: 2
                }
            }
            Repeater {
                model: video.duration > 0 ? win.segments : []
                delegate: Rectangle {
                    required property var modelData
                    x: parent.width * modelData.start / video.duration
                    width: Math.max(2, parent.width * (modelData.end - modelData.start) / video.duration)
                    height: parent.height
                    color: win.segmentColor(modelData.category)
                    opacity: 0.9
                }
            }
        }
        Rectangle {
            visible: timeLine.hot
            x: Math.max(0, Math.min(parent.width - width, (video.duration > 0 ? parent.width * (timeLine.dragging ? timeLine.at : video.position) / video.duration : 0) - width / 2))
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -3
            width: 4
            height: 14
            color: Theme.accentLight()
        }
        // The time under the pointer.
        Rectangle {
            visible: seekMouse.containsMouse || timeLine.dragging
            x: Math.max(0, Math.min(parent.width - width, seekMouse.mouseX - width / 2))
            y: -height - 4
            width: hoverTime.implicitWidth + 10
            height: hoverTime.implicitHeight + 4
            color: Qt.rgba(12 / 255, 12 / 255, 15 / 255, 0.9)
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                id: hoverTime
                anchors.centerIn: parent
                text: { const t = timeLine.timeAt(seekMouse.mouseX); const c = win.chapterAt(t); return win.clock(t) + (c ? " · " + c : "") }
                color: Theme.text()
                font.family: Theme.body
                font.pixelSize: 11
            }
        }
        MouseArea {
            id: seekMouse
            anchors.fill: parent
            // Hit 28 px high; in the strip the top bar sits right above.
            anchors.topMargin: win.compact ? 0 : -12
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            preventStealing: true
            onPressed: (m) => timeLine.at = timeLine.timeAt(m.x)
            onPositionChanged: (m) => { if (pressed) timeLine.at = timeLine.timeAt(m.x) }
            onReleased: (m) => video.seek(timeLine.timeAt(m.x), false)
        }
        Accessible.role: Accessible.Slider
        Accessible.name: "Time line"
    }

    component TrackButton: Item {
        property string text
        property Item picker
        anchors.verticalCenter: parent.verticalCenter
        width: trackText.implicitWidth + 14
        height: 26
        Text { style: Theme.textStyle(); styleColor: Theme.shadow;
            id: trackText
            anchors.centerIn: parent
            text: parent.text.length > 0 ? parent.text + " ▾" : "▾"
            color: parent.picker.open ? Theme.accent() : trackMouse.containsMouse ? Theme.text() : Theme.muted()
            font.family: Theme.display
            font.pixelSize: 12
            font.weight: Font.Bold
            font.letterSpacing: 1
        }
        PressArea {
            id: trackMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { const o = !parent.picker.open; win.closePickers(); parent.picker.open = o }
        }
        Accessible.role: Accessible.ComboBox
        Accessible.name: text === "SOUND" ? "Sound track" : text === "PLAYLIST" ? "Add to playlist" : text === "SHARE" ? "Share link" : text === "SUBS" ? "Subtitles"
            : picker === upNextPicker ? "Up next" : text
    }

    component SeekButton: Item {
        property bool back
        anchors.verticalCenter: parent.verticalCenter
        visible: video.duration > 0
        width: seekRow.implicitWidth + 10
        height: 26
        Row {
            id: seekRow
            anchors.centerIn: parent
            spacing: 3
            HudIcon {
                visible: back
                anchors.verticalCenter: parent.verticalCenter
                name: "rewind"
                size: 13
                lineWidth: 2.2
                color: seekButtonMouse.containsMouse ? Theme.accent() : Theme.text()
            }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                anchors.verticalCenter: parent.verticalCenter
                text: "10"
                color: seekButtonMouse.containsMouse ? Theme.accent() : Theme.text()
                font.family: Theme.display
                font.pixelSize: 12
                font.weight: Font.Bold
            }
            HudIcon {
                visible: !back
                anchors.verticalCenter: parent.verticalCenter
                name: "forwardWind"
                size: 13
                lineWidth: 2.2
                color: seekButtonMouse.containsMouse ? Theme.accent() : Theme.text()
            }
        }
        PressArea {
            id: seekButtonMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: video.seek(back ? -10 : 10, true)
        }
        Accessible.role: Accessible.Button
        Accessible.name: back ? "Back 10 seconds" : "On 10 seconds"
    }

    // What SponsorBlock skipped, with a way back (unlocked).
    Rectangle {
        visible: win.skipNote.length > 0
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.bottom: parent.bottom
        anchors.bottomMargin: win.compact ? win.overMargin(height) : win.showBars ? 62 : 12
        width: skipRow.implicitWidth + 20
        height: 30
        color: Qt.rgba(12 / 255, 12 / 255, 15 / 255, 0.9)
        Rectangle { width: 2; height: parent.height; color: win.lastSkip ? win.segmentColor(win.lastSkip.category) : Theme.accent() }
        Row {
            id: skipRow
            anchors.centerIn: parent
            spacing: 12
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                anchors.verticalCenter: parent.verticalCenter
                text: win.skipNote
                color: Theme.text()
                font.family: Theme.display
                font.pixelSize: 12
                font.weight: Font.Bold
                font.letterSpacing: 1
            }
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                visible: !Companion.locked
                anchors.verticalCenter: parent.verticalCenter
                text: "UNDO"
                color: undoMouse.containsMouse ? Theme.accentLight() : Theme.accent()
                font.family: Theme.display
                font.pixelSize: 12
                font.weight: Font.Bold
                font.letterSpacing: 1
                PressArea {
                    id: undoMouse
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (win.lastSkip) video.seek(win.lastSkip.start, false)
                        win.skipNote = ""
                    }
                }
                Accessible.role: Accessible.Button
                Accessible.name: "Play the skipped part"
            }
        }
    }

    // The lists: quality under the top bar, opacity over the bottom bar.
    Picker {
        id: qualityPicker
        anchors.right: parent.right
        anchors.rightMargin: 36
        y: win.compact ? win.overY(height) : 36
        maxHeight: win.compact ? win.overRoom - 8 : win.height - 40
        options: win.qualities
        current: win.quality
        onChosen: (id) => win.setQuality(id)
    }
    Picker {
        id: chapterPicker
        anchors.right: parent.right
        anchors.rightMargin: 36
        y: win.compact ? win.overY(height) : 36
        width: Math.min(300, win.width - 48)
        maxHeight: win.compact ? win.overRoom - 8 : win.height - 80
        options: video.chapters.map((c, i) => ({ id: String(i), name: win.clock(c.time) + "  " + (c.title || "Chapter " + (i + 1)) }))
        current: { let at = -1; video.chapters.forEach((c, i) => { if (c.time <= video.position) at = i }); return String(at) }
        onChosen: (id) => video.seek(video.chapters[Number(id)].time, false)
    }
    // The video into one of the playlists or out (✓ = in it), or a new one.
    Picker {
        id: playlistPicker
        anchors.right: parent.right
        anchors.rightMargin: 36
        y: win.compact ? win.overY(height) : 36
        width: Math.min(260, win.width - 48)
        maxHeight: win.compact ? win.overRoom - 8 : win.height - 80
        options: {
            if (!open || !win.item || win.item.kind !== "youtube" || Library.revision < 0) return []
            const lists = JSON.parse(Library.mark(win.item.id)).lists
            return JSON.parse(Library.playlists).map((p) => ({ id: "to:" + p.id, name: (lists.indexOf(p.id) >= 0 ? "✓ " : "") + p.name }))
                .concat([{ id: "new", name: "+ New playlist" }])
        }
        onChosen: (id) => {
            if (!win.item) return
            const json = win.videoJson()
            // Named first (MN, 2027-01-01: no generic "Playlist 17").
            if (id === "new") { newListBox.start(json) }
            else if (id.indexOf("to:") === 0) {
                const pid = id.slice(3)
                if (JSON.parse(Library.mark(win.item.id)).lists.indexOf(pid) >= 0) Library.removeFrom(pid, win.item.id)
                else Library.addTo(pid, json)
            }
        }
    }
    // A new playlist's name, then the video goes in: Enter makes it, Esc
    // or a click beside leaves it.
    Rectangle {
        id: newListBox
        property string video: ""
        function start(json) { video = json; newListName.text = ""; visible = true; newListName.forceActiveFocus() }
        function done(make) {
            const name = newListName.text.trim()
            if (make && name && video) {
                const pid = Library.create(name)
                if (pid) { Library.addTo(pid, video); win.say("ADDED TO " + name.toUpperCase()) }
            }
            visible = false
            video = ""
        }
        visible: false
        // Hidden, an item keeps the keys; only disabled it lets them go.
        // Without this the player's keys were dead once the box had been
        // open (MN, 2027-01-01, 0.8.166).
        enabled: visible
        z: 31
        anchors.right: parent.right
        anchors.rightMargin: 36
        y: win.compact ? win.overY(height) : 36
        width: Math.min(300, win.width - 48)
        height: 72
        color: Theme.menu()
        border.color: Theme.divider
        Rectangle {
            x: 10; y: 10
            width: parent.width - 20
            height: 28
            color: "#1b1a20"
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: newListName.activeFocus ? Theme.accent() : Theme.edge }
            TextInput {
                id: newListName
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.text()
                selectionColor: Theme.accent()
                selectedTextColor: "#0c0c0f"
                font.family: Theme.body
                font.pixelSize: 13
                maximumLength: 80
                clip: true
                onAccepted: newListBox.done(true)
                Keys.onEscapePressed: newListBox.done(false)
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: newListName.text.length === 0
                    text: "Name of the new playlist"
                    color: Theme.dim()
                    font: newListName.font
                }
                Accessible.name: "Name of the new playlist"
            }
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 10
            y: 44
            spacing: 14
            Repeater {
                model: [{ id: "cancel", name: "CANCEL" }, { id: "make", name: "CREATE" }]
                delegate: Text {
                    required property var modelData
                    text: modelData.name
                    color: modelData.id === "make" && newListName.text.trim().length === 0 ? Theme.dim() : modelData.id === "make" ? Theme.accent() : Theme.muted()
                    font.family: Theme.display
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    font.letterSpacing: 1
                    PressArea {
                        target: null
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: newListBox.done(parent.modelData.id === "make")
                    }
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.name
                }
            }
        }
    }
    // SHARE: the link on the clipboard, nothing sent (MN, 2026-12-30).
    // At this point: YouTube and Twitch recordings only.
    Picker {
        id: sharePicker
        anchors.right: parent.right
        anchors.rightMargin: 36
        y: win.compact ? win.overY(height) : 36
        width: Math.min(260, win.width - 48)
        maxHeight: win.compact ? win.overRoom - 8 : win.height - 80
        options: {
            if (!open) return []
            let o = [{ id: "link", name: "Copy link" }]
            const at = Math.floor(video.position)
            if (at >= 1 && win.shareLink(at) !== win.shareLink(0)) o.push({ id: "at", name: "Copy link at " + win.clock(at) })
            o.push({ id: "title", name: "Copy title and link" })
            return o
        }
        onChosen: (id) => {
            const link = win.shareLink(id === "at" ? video.position : 0)
            if (!link) return
            if (id === "title") {
                const v = (win.item && win.item.video) || {}
                const title = v.title || (win.item && win.item.title) || video.title || ""
                const who = v.channel || (win.item && win.item.name) || ""
                nativeWindow.copyText((title ? title + (who && who !== title ? " – " + who : "") + "\n" : "") + link)
            } else nativeWindow.copyText(link)
            win.say("LINK COPIED")
        }
    }
    // UP NEXT: the videos that follow as tiles (picture, length, title,
    // channel and date, as in the lists), scrolled by the wheel; a click
    // plays one. AUTOPLAY's switch in its header (MN, 0.8.51).
    // The playing video's description, over the picture's right side.
    VideoDescription {
        id: description
        z: 30
        times: true
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.top: parent.top
        anchors.topMargin: 36
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40
        width: Math.min(380, win.width - 8)
        onSeekTo: (seconds) => win.seekTo(seconds)
        onPlayVideo: (id) => win.play({ kind: "youtube", id: id, title: "", name: "" })
    }
    // Another video plays: its own description, not the last one's.
    Connections {
        target: win
        function onItemChanged() { if (description.video && (!win.item || win.item.id !== description.video.id)) description.close() }
    }
    Rectangle {
        id: upNextPicker
        property bool open: false
        visible: open && win.upNext.length > 0
        z: 30
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.bottom: parent.bottom
        anchors.bottomMargin: win.compact ? win.overMargin(height) : 40
        width: Math.min(380, win.width - 8)
        height: Math.min(upNextHead.height + upNextView.contentHeight + 2, win.compact ? win.overRoom - 8 : win.height - 80)
        color: Theme.menu()
        border.color: Theme.divider
        // Clicks and the wheel stay here (not the video's drag below).
        MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true }
        Item {
            id: upNextHead
            x: 1
            y: 1
            width: parent.width - 2
            height: 32
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: "UP NEXT · " + win.upNext.length
                color: Theme.text()
                font.family: Theme.display
                font.pixelSize: 12
                font.weight: Font.Bold
                font.letterSpacing: 1.5
            }
            Item {
                visible: !!win.item && !win.item.through
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: headAuto.implicitWidth + 12
                height: 26
                Row {
                    id: headAuto
                    anchors.centerIn: parent
                    spacing: 5
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6
                        height: 6
                        color: Streams.autoplay ? Theme.accent() : Theme.dim()
                    }
                    Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                        anchors.verticalCenter: parent.verticalCenter
                        text: "AUTOPLAY " + (Streams.autoplay ? "ON" : "OFF")
                        color: Streams.autoplay ? Theme.accent() : headAutoMouse.containsMouse ? Theme.text() : Theme.muted()
                        font.family: Theme.display
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                    }
                }
                PressArea {
                    id: headAutoMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Streams.saveAutoplay(!Streams.autoplay)
                }
                Accessible.role: Accessible.CheckBox
                Accessible.checked: Streams.autoplay
                Accessible.name: "Autoplay: the next video follows at the end"
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.divider }
        }
        ListView {
            id: upNextView
            x: 1
            anchors.top: upNextHead.bottom
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1
            width: parent.width - 2
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: upNextPicker.open ? win.upNext : []
            delegate: Item {
                id: nextRow
                required property var modelData
                required property int index
                readonly property var v: modelData.v
                width: upNextView.width
                // The whole title shows (MN): the row grows with it.
                height: Math.max(66, nextText.implicitHeight + 12)
                Rectangle {
                    anchors.fill: parent
                    color: nextMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                }
                Rectangle {
                    id: nextThumb
                    x: 8
                    y: 6
                    width: 96
                    height: 54
                    color: "#1f1e25"
                    clip: true
                    Image {
                        anchors.fill: parent
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 192
                        source: nextRow.v.picture || ""
                    }
                    // HDR, as on the lists' pictures (MN, 2026-11-19).
                    Rectangle {
                        visible: !nextRow.v.live && Streams.hdrRevision >= 0 && Streams.hdrOf(nextRow.v.id || "") === "hdr"
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.margins: 3
                        width: nextHdr.implicitWidth + 8
                        height: nextHdr.implicitHeight + 2
                        color: Theme.accent()
                        Text {
                            id: nextHdr
                            anchors.centerIn: parent
                            text: "HDR"
                            color: "#0c0c0f"
                            font.family: Theme.display
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 1
                        }
                    }
                    Rectangle {
                        visible: nextRow.v.duration > 0
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 3
                        width: lengthText.implicitWidth + 6
                        height: lengthText.implicitHeight + 2
                        color: Qt.rgba(0, 0, 0, 0.75)
                        Text {
                            id: lengthText
                            anchors.centerIn: parent
                            text: win.clock(nextRow.v.duration)
                            color: "#ffffff"
                            font.family: Theme.body
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }
                }
                Column {
                    id: nextText
                    anchors.left: nextThumb.right
                    anchors.leftMargin: 10
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    y: Math.max(6, (66 - implicitHeight) / 2)
                    spacing: 3
                    Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                        width: parent.width
                        text: nextRow.v.title || nextRow.v.id
                        color: Theme.text()
                        font.family: Theme.body
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                    }
                    Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                        width: parent.width
                        text: [nextRow.v.channel || "", win.agoText(nextRow.v.published, nextRow.v.rough)].filter((t) => t).join(" · ")
                        color: Theme.muted()
                        font.family: Theme.body
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
                PressArea {
                    id: nextMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: (m) => {
                        // Right: its link on the clipboard (MN, 2026-12-30).
                        if (m.button === Qt.RightButton) {
                            const link = Streams.shareLink("youtube", nextRow.v.id || "", 0)
                            if (link) { nativeWindow.copyText(link); win.say("LINK COPIED") }
                            return
                        }
                        // Taken first: playing replaces the list, and this
                        // row with it (0.8.51's list lost the click so).
                        const at = nextRow.modelData.at
                        const player = win
                        const list = upNextPicker
                        list.open = false
                        player.playAt(at)
                    }
                }
                Accessible.role: Accessible.Button
                Accessible.name: "Play " + (nextRow.v.title || "")
            }
        }
        WheelScroll { flick: upNextView }
    }
    Picker {
        id: speedPicker
        anchors.right: parent.right
        anchors.rightMargin: 90
        anchors.bottom: parent.bottom
        anchors.bottomMargin: win.compact ? win.overMargin(height) : 40
        width: 90
        maxHeight: win.compact ? win.overRoom - 8 : win.height - 80
        options: [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2].map((v) => ({ id: String(v), name: v + "×" }))
        current: String(Math.round(video.speed * 100) / 100)
        onChosen: (id) => video.speed = Number(id)
    }
    Picker {
        id: audioPicker
        anchors.right: parent.right
        anchors.rightMargin: 36
        y: win.compact ? win.overY(height) : 36
        width: 220
        maxHeight: win.compact ? win.overRoom - 8 : win.height - 40
        options: win.jf.tracks ? win.jf.tracks.audio.map((a) => ({ id: String(a.index), name: a.label })) : []
        current: String(win.jf.audioIndex)
        onChosen: (id) => win.chooseAudio(Number(id))
    }
    Picker {
        id: subtitlePicker
        anchors.right: parent.right
        anchors.rightMargin: 36
        y: win.compact ? win.overY(height) : 36
        width: 220
        maxHeight: win.compact ? win.overRoom - 8 : win.height - 40
        options: win.jf.tracks ? [{ id: "-1", name: "Off" }].concat(win.jf.tracks.subs
            .filter((s) => !(s.external || win.jf.transcode) || s.format)
            .map((s) => ({ id: String(s.index), name: s.label }))) : []
        current: String(win.jf.subIndex)
        onChosen: (id) => win.chooseSubtitle(Number(id))
    }

    // Jellyfin: skip the intro or the credits (by itself when set so), and
    // what plays next.
    Rectangle {
        visible: win.jelly && !!win.jfSegment && !Companion.locked
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.bottom: parent.bottom
        anchors.bottomMargin: win.compact ? win.overMargin(height) : win.showBars ? 64 : 14
        width: skipText.implicitWidth + 28
        height: 34
        // No gold frame on a video (MN): the gold label is enough.
        color: skipMouse.containsMouse ? Theme.tint(0.25) : Qt.rgba(12 / 255, 12 / 255, 15 / 255, 0.85)
        Text { style: Theme.textStyle(); styleColor: Theme.shadow;
            id: skipText
            anchors.centerIn: parent
            text: win.jfSegment ? (win.skipNames[win.jfSegment.kind] || "SKIP") : ""
            color: Theme.accent()
            font.family: Theme.display
            font.pixelSize: 13
            font.weight: Font.Bold
            font.letterSpacing: 1.5
        }
        PressArea {
            id: skipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: win.jfSkip()
        }
        Accessible.role: Accessible.Button
        Accessible.name: skipText.text
    }
    Rectangle {
        visible: win.nextNote.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        // Over the picture, or above a strip.
        y: win.compact ? win.overY(height) : (parent.height - height) / 2
        width: Math.min(parent.width - 40, nextColumn.implicitWidth + 32)
        height: nextColumn.implicitHeight + 24
        color: Qt.rgba(12 / 255, 12 / 255, 15 / 255, 0.9)
        Column {
            id: nextColumn
            anchors.centerIn: parent
            width: parent.width - 32
            spacing: 8
            Text { style: Theme.textStyle(); styleColor: Theme.shadow;
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: win.nextNote
                color: Theme.text()
                font.family: Theme.display
                font.pixelSize: 13
                font.weight: Font.Bold
                font.letterSpacing: 1
            }
            Row {
                visible: !Companion.locked
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                TextButton { text: "Play now"; onClicked: { nextTimer.stop(); nextTimer.triggered() } }
                TextButton { text: "Cancel"; onClicked: { nextTimer.stop(); win.nextNote = "" } }
            }
        }
    }

    Picker {
        id: opacityPicker
        anchors.right: parent.right
        anchors.rightMargin: 22
        anchors.bottom: bottomBar.top
        anchors.bottomMargin: win.compact ? win.overMargin(height) - bottomBar.height : 6
        maxHeight: win.compact ? win.overRoom - 8 : win.height - 48
        options: win.opacities
        current: String(Math.round(win.videoOpacity * 100))
        onChosen: (id) => win.setOpacity(Number(id) / 100)
    }

    /// When a video came out, as the lists say it.
    function agoText(iso, rough) {
        if (!iso) return ""
        const t = Date.parse(iso)
        const sec = (Date.now() - t) / 1000
        if (!(sec >= 0)) return ""
        if (sec < 3600) return Math.max(1, Math.round(sec / 60)) + " min ago"
        if (sec < 86400) return Math.round(sec / 3600) + " h ago"
        const d = Math.round(sec / 86400)
        if (d < 7) return d === 1 ? "yesterday" : d + " days ago"
        if (rough) {
            const plural = (n, w) => n + " " + w + (n === 1 ? "" : "s") + " ago"
            return d < 30 ? plural(Math.round(d / 7), "week") : d < 365 ? plural(Math.round(d / 30), "month") : plural(Math.round(d / 365), "year")
        }
        const date = new Date(t)
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return date.getDate() + " " + months[date.getMonth()] + (date.getFullYear() === new Date().getFullYear() ? "" : " " + date.getFullYear())
    }
    function clock(s) {
        s = Math.max(0, Math.floor(s))
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60), sec = s % 60
        const two = (n) => (n < 10 ? "0" : "") + n
        return h > 0 ? h + ":" + two(m) + ":" + two(sec) : m + ":" + two(sec)
    }

    // The size corner (unlocked, with the bars while the pointer is on the
    // video): 16:9 kept. No gold edge otherwise (MN: it was in the way
    // while watching).
    Item {
        visible: !Companion.locked && !win.fullScreen && (win.showBars || sizeMouse.pressed)
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 18
        height: 18
        Shape {
            anchors.fill: parent
            ShapePath {
                strokeColor: "transparent"
                fillColor: Theme.accent()
                startX: 18; startY: 4
                PathLine { x: 18; y: 18 }
                PathLine { x: 4; y: 18 }
                PathLine { x: 18; y: 4 }
            }
        }
        MouseArea {
            id: sizeMouse
            anchors.fill: parent
            anchors.margins: -4
            cursorShape: Qt.SizeFDiagCursor
            property point start
            property real startWidth
            // The window holds the whole screen while resizing (Surface.held).
            property var dragState: ({})
            function hold(on) { if (on) Drag.begin(Window.window); else Drag.end(Window.window) }
            onPressed: (m) => { start = mapToItem(win.parent, m.x, m.y); startWidth = win.width; dragState = {}; hold(true) }
            onPositionChanged: (m) => {
                if (!pressed || !Drag.steady(Window.window)) return
                const p = Drag.fix(Window.window, mapToItem(win.parent, m.x, m.y), start, dragState)
                const room = win.parent ? Math.min(win.parent.width - win.x, (win.parent.height - win.y) * 16 / 9) : 1920
                win.width = Math.max(240, Math.min(startWidth + p.x - start.x, room))
                // A strip keeps its height; the picture's comes back 16:9.
                if (win.compact) win.fullHeight = Math.round(win.width * 9 / 16)
                else win.height = Math.round(win.width * 9 / 16)
            }
            onReleased: { win.remember(); hold(false) }
            onCanceled: hold(false)
        }
        Accessible.role: Accessible.Grip
        Accessible.name: "Resize the video"
    }
}
