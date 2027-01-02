# Game Companion

One overlay for every game on Linux (Arch, KDE Plasma, Wayland), so one
screen is enough. It sits above the game; locked, every click goes through
to the game.

![The overlay, unlocked, with the radio playing](docs/screenshot-radio.png)

## What it does now

- **An overlay on KDE's overlay layer** (layer-shell): above games in
  fullscreen, borderless or windowed mode. Not inside Gamescope (Steam Deck
  mode), where no other overlay can show.
- **One lock.** Locked (as it starts), every click goes to the game and only
  the lock button in the bar takes clicks. Unlocked (the lock in the bar shows gold),
  panels move by their header and their buttons work; the overlay only takes
  the keyboard when you click into it.
- **Global shortcuts through KDE**, suggested as:
  - `Alt+Q`: lock or unlock the overlay
  - `Alt+Y`: hide or show the hub (pinned things stay)
  - `Alt+B`, `Alt+N`: Brave or Legcord over the game
  - four **game keys**, `Alt+X`, `Alt+C`, `Alt+V` and `Alt+M`: what they do
    depends on the running game and is chosen per game under Settings →
    Shortcuts. As they come: Alt+X opens the **ring** round the mouse, on the
    desktop and in every game: the running game's windows in the inner ring,
    Game Companion's own parts in the outer one (which parts, is chosen there
    too). In PoE 2, Alt+C brings the item you last copied (Ctrl+Alt+C in the
    game) into the crafting helper and Alt+V shows the cheat sheets; in AION 2,
    Alt+M shows the overlay map.

  Plasma asks once to confirm them. Change them in System Settings →
  Keyboard → Shortcuts → Game Companion.
- **The bar** at the top centre (the "Edge HUD" design): the name, Games,
  Radio, TV, lock, settings, hide. Under it, a smaller **game row** with the
  running game's buttons (AION 2: DPS, Map, Market, Chars, Timers), shown only while
  it has any; its pin keeps it on screen while the hub is hidden.
- **Timers** (AION 2, the Event Timers plugin reworked): the field bosses
  with when they come back, as the game tells it when you open a map, and
  the fixed events (Shugo Festival, Dimensional Invasion, Spacetime Rift,
  Artifact Siege, the Abyss's scheduled bosses, resets, Odyle energy) in
  your server's time. A bell on a row sets an alert: a banner over the game,
  a sound made in the app, and the desktop's voice if wanted. Settings →
  Plugins → AION 2 → Event Timers → SETTINGS: the sources (Aion 2 Timers is
  off until switched on), the server time, how long before, the sound.
- **Overlay map** (AION 2): a small map that follows you over the game, as
  the old meter's. Right-click MAP in the game row or press its game key (`Alt+M`).
  Unlocked, its title strip picks S, M, L or XL and closes it, it moves by
  the strip, the corner sizes it and the wheel zooms; locked, only the map
  shows and clicks go to the game. Settings → Plugins → AION 2 → Map →
  OVERLAY: opacity (the marks stay solid), mark size, the Map's layers or
  its own, hidden in dungeons, arenas or the Abyss, and three kept places
  (a right-click keeps where it is now).
- **Pet Finder** (AION 2): the Map's PETS tab. Every pet's level (0 to 3)
  and the souls it still needs, as the game says at login and with every
  soul (kept per server; start the app before logging in), its portrait and
  genus, how far its nearest spawn point is, and a click shows where its
  souls drop (monster, level, chance, region, chests). ★ makes a pet a
  favourite the map follows (with the pet you are farming); "Show on map"
  shows that monster's spawn points and the way there (Kibelisk or
  walking). The overlay map has a line for the pet you farm (souls and how
  far), off in Settings → Plugins → AION 2 → Map → OVERLAY.
- **Panels remember where they were left and their size**: unlocked, the
  gold corner at a panel's bottom right makes it wider or narrower (the
  radio's list also taller); a double-click on it gives back its own size.
- **Display** (Settings → Display): one opacity for the bar and all panels,
  from solid down to 5 % (under half, text gets a dark outline); for the
  bar and the player row under it (panels stay as designed), the
  brightness of the white and grey text and of the gold, 100 down to
  40 %; the bar's size, 100 down to 60 % (with the player row). Opacity,
  text and gold each have three presets, P1 to P3: a click uses one, holding it or a right click keeps
  the current value there. Unlocked, the bar moves sideways when dragged
  by its name or its slanted ends; "Center bar" puts it back.
- **Light on the game.** Every part (the bar, the player row, each panel,
  each video) is a small window of its own on KDE's overlay layer, just as
  big as the part: nothing covers the rest of the screen, a playing video
  redraws only its own area, and nothing redraws while idle.
- **Layouts** (Settings → Layouts): save the arrangement under a name (which
  panels are open, where, how big, what is pinned, the opacity, the text
  and gold brightness, the bar's place and size), load it
  again with one click, rename or delete it.
- **Hide the hub, keep what you pin.** `Alt+Y` (or the eye in the bar)
  hides the bar and the panels; anything pinned (the pin in a panel's header,
  or at the end of the player row) stays on screen.
- **Radio** (the bar's Radio button): 115 stations by country and genre,
  favourites, recent, search, Best FM first. A station that doesn't play
  from your connection is greyed and listed last next time; "Hide not
  playing" leaves those out. Played by your **mpv** in the
  background, so it plays on with the panel closed or the hub hidden. Only
  the stations' own stream servers are played (a built-in list, checked
  before every address). The station list comes from the Clicktrough Radio
  plugin (`Xzero3007/A2Tools-Clicktrough-Plugins`, GPL-3.0); refresh it with
  `node dev/stations-from-plugin.mjs <plugins/radio/stations.js>` (then add again
  the hand edits: the Techno genre and its two stations, SomaFM under USA,
  the four 181.FM stations).
- **Player row** under the bar while the radio plays: state, pause, volume
  as one bar (− and + step by 5, a click on the bar sets it, the wheel
  steps), stop.
- **Streams** (the bar's TV button): **Twitch** (the game's category, the
  channels you follow once signed in, your favorites with the star, all
  live, a search) and **YouTube** (the game's newest videos, your
  subscriptions from FreeTube's file and channels you keep with the star,
  one channel's videos, a search; a pasted link plays at once). The game's
  preset comes first under its purple tag (AION 2 until game detection;
  CHANGE sets another). Following shows every channel you follow, the live
  ones first. Every list shows as tiles side by side (two to four a row, as
  wide as the panel is) or as rows; the arrows, the mouse's side buttons and
  Alt+Left / Alt+Right go back and forth through tabs, lists, searches and
  channels. Subscriptions load several channels at once, show while they
  come, and are kept 15 minutes (the refresh button asks again). Moved over from the Clicktrough meter's Streams
  plugin (`Xzero3007/A2Tools-Clicktrough-Plugins`, GPL-3.0).
- **YouTube, your own library** (in place of FreeTube): playlists (search,
  sort, play through, shuffle, loop; the bookmark fills "Watch later" or
  the playlist you choose), subscriptions in groups, history with a
  progress line on each video and "continue where you stopped", Trending
  (Gaming and Football: Europe, national teams, Süper Lig, Bundesliga,
  Premier League, Ligue 1, Serie A, LaLiga; the search words can be
  changed), Shorts left out (switchable), channels and words left out,
  search filters (order, upload date, length). FreeTube's subscriptions,
  groups, playlists and history are taken over once in Settings → Streams
  → YouTube; all of it stays on your computer (`youtube.json`).
- **Twitch, beyond live** (in place of Streamlink Twitch GUI): categories,
  past broadcasts and clips of a channel, filters (language, reruns,
  order), the quality kept per channel, and live notes for followed and
  favourite channels (off by default; a red count, no pop-up).
- **Twitch chat** beside the Twitch video (the speech bubble on it): moves,
  pins and goes see-through like a panel; signed in to Twitch you can write
  in it. Emotes from Twitch, 7TV and BTTV show as still pictures (7TV's
  need `qt6-imageformats`); names keep their colours.
- **Videos over the game**: a click plays it in Twitch's, YouTube's or
  Jellyfin's own window (all at once if you like), drawn by your **libmpv** into the
  overlay. Locked, clicks go through it; unlocked, the pointer on it shows
  its bars (pin, quality from a list: source, 1080p to 360p or sound only;
  full screen (Esc leaves it); close; pause, 10 seconds back and on, a time
  line to click or drag, volume, opacity from a list, 100 to 50 % in steps
  of 10, kept for each window), it moves by dragging and grows by the corner (16:9).
  Pinned, it stays while the hub is hidden. The player row gets a part for
  each video. Twitch plays through **Streamlink** when installed (no ad
  breaks; signed in, Turbo or a subscription means no ads at all), else
  through yt-dlp; YouTube through yt-dlp. A video that doesn't play says
  why in yt-dlp's or mpv's words, with a hint where one is known.
  When the time stands still for 4 seconds while it should play (after a
  jump, a quality change, a stalled connection), it gets a fresh address
  and goes on at the same spot ("Reconnecting…").
- **What Streams sends**: Twitch's public API (gql.twitch.tv, fixed
  queries; your twitch.tv token only for the followed channels, to Twitch
  alone, kept in `~/.config/game-companion/twitch.json`, readable by you
  only), YouTube's channel feeds, YouTube's search and the videos through
  yt-dlp, and the thumbnails of static-cdn.jtvnw.net, i.ytimg.com and
  yt3.ggpht.com (the app's image loader refuses every other host), and
  SponsorBlock (sponsor.ajay.app) when switched on in Settings → Streams,
  asked with only the first four characters of the video id's SHA-256;
  Twitch's chat (irc.chat.twitch.tv, your token only when you write) and
  the emotes of 7TV (7tv.io, cdn.7tv.app) and BTTV (api.betterttv.net,
  cdn.betterttv.net), asked with the channel's public id;
  and your own Jellyfin server in your home network. Nothing else.
- **Jellyfin, your own server, in your home network only.** Sign in once
  (Settings → Streams → Jellyfin, or the Streams panel's Jellyfin tab) with
  the server's address, your name and password: only a home network's
  address is taken (192.168.x.x, 10.x.x.x, 172.16-31.x.x, localhost,
  fe80::/fc00:: or a name like `nas.local` that leads only to such
  addresses); anything else is refused before it is tried. The password is
  never kept; the server's key is, in `~/.config/game-companion/jellyfin.json`,
  readable by you only. Every request goes through curl with the checked
  address pinned, no proxy, no redirects and no `~/.curlrc`; the key goes in
  a header on stdin, never in an address or the process list. The tab
  shows Continue, Next up, your libraries (films, shows, seasons; more as
  you scroll) and a search, with the server's pictures (fetched by the app,
  kept in memory only) and how far each one is watched; a check mark marks
  it watched or not. It plays in its own video window: the file as it is
  (ORIGINAL) or the server's conversion down to 1080p to 360p, from where
  you left it, with its sound tracks and subtitles (also the server's own
  subtitle files), SKIP INTRO / SKIP CREDITS where the server knows them
  (Media Segments or the Intro Skipper plugin; by themselves if you like),
  and the next episode of a show after five seconds. mpv plays it without
  yt-dlp, without scripts and without a proxy. Your server hears what plays
  and how far every 10 seconds, so Continue watching is right in every
  Jellyfin app. Sign out tells the server to forget the key and deletes it
  here. Ported from the Clicktrough meter (patch 0053) and its Streams plugin.
- **Hardware decoding** (Settings → Streams → Videos, on by default): the
  graphics card unpacks videos (less work for the processor, a few hundred
  MB of video memory for a stream); off, the processor does it.
- **SponsorBlock** (off until switched on): the parts of YouTube videos
  viewers flagged are marked on the time line in their colour; each
  category skips, shows or is off (FreeTube's choices can be taken over).
  A skip says so, with UNDO. Segments: SponsorBlock, CC BY-NC-SA 4.0.
- **Updates from its own releases.** At the start, every 20 minutes and with
  Settings → General → Check for updates, it reads `latest.json` of this
  repo's latest GitHub release. A newer one shows a gold **Update** button in
  the bar: it downloads the package, checks its SHA-256, installs it (through
  pkexec, without a password by the package's own root script, which checks
  the checksum again itself; with the password if that is missing) and starts
  again. Only a copy installed by pacman updates itself this way.
- **Tray icon** (a gold gamepad in KDE's panel while the app runs; Settings
  → General → Tray icon switches it off): a click shows or hides the hub;
  the right-click menu has Games (start a game from there: favorites
  first, then the five played last, then all installed games; hidden ones
  stay out), Show/Hide hub, Lock/Unlock, Settings, Check for updates and
  Quit. A StatusNotifierItem over local D-Bus, no polling.
- **Start with the desktop** (Settings → General): Off, Hidden (only the
  tray icon until a game starts) or Visible (the hub at once); "Show the
  hub when a game starts" can be switched off. One copy runs at a time:
  starting it again while it runs brings the hub forward.
- **Missing game covers** (Settings → General → Download missing covers,
  on by default): a game in the Games panel without a cover on disk gets
  one, once, from Steam's (shared.akamai.steamstatic.com,
  cdn.cloudflare.steamstatic.com), Epic's (cdn1.epicgames.com,
  cdn1/cdn2.unrealengine.com) or GOG's (images.gog-statics.com,
  images-1 to images-4.gog-statics.com, images.gog.com) image servers;
  only the game's id in the picture address is sent (no account, no
  library list). One at a time, https only, no redirects, 5 MB at most,
  JPEG/PNG/WebP only; kept in `~/.cache/game-companion/covers`, a missing
  one asked for again at most once a week. `GC_NO_COVER_DOWNLOADS=1`
  turns it off.
- **Turn off** in Settings → General (or Quit in the tray menu) closes the
  whole app, with the radio.
- **PoE 2 price check** (while Path of Exile 2 runs, plugin "Price Check"):
  press Ctrl+C over an item in the game and a window shows what it sells
  for on the official trade site, with Exiled Exchange 2's filters (its
  parser, built in; nothing needs to be installed or kept running). Path of
  Building 2 (Rusty Path of Building) gets a bar button like Brave and Legcord.
- **More for PoE 2**, each a plugin of its own: "Guide" (every system of the
  game explained with pictures, steps to click and videos: castles, the Atlas,
  league mechanics, trials, bosses, character, trading, crafting; with a
  search), "Reference" (what the Well of
  Souls offers, instilling, rune rewards), "Roadmap" (the campaign act by
  act, following the game's log), "Sheets" (cheat sheets and your own notes,
  Alt+V), "Loot Filter" (why an item shows, and your own rule for it; a copy
  of the filter is kept first). Alt+X opens the ring with these windows in it. The planner's BUILDS tab takes over builds you copy on poe.ninja,
  Mobalytics or Maxroll and tells you the next step on the way to the one you
  follow; with it the overlay takes on your class's colour and picture (off
  under Settings, Plugins).
- **PoE 2 build planner** (plugin "Planner", PLAN in the game row): shows
  your character and stands alone, Path of Building need not be installed.
  BUILDS keeps your builds in Game Companion's own folder
  (`~/.local/share/game-companion/poe2/builds`); a build comes in once as
  a pasted code (from Path of Building or a build site) and what you change
  in the planner is saved at once. CHARACTER has the gear with what the
  build loses without each piece, the skills with their supports and damage
  (a click makes one the main skill), and an item copied in the game
  (Ctrl+C) against the worn one, with "Wear" to put it on. "Edit" lets
  you take items off, add and remove skills and supports (the supports that
  work with a skill are listed with what each adds to its damage, the best
  first), set gem levels and quality, and say which weapon set a skill is
  used in. "Change its text" on a piece opens the item's text: change a
  line, or paste an item copied in the game, and wear it; "Put an item
  here" does the same for an empty slot. "Set I / Set II" beside GEAR holds
  the other weapon set. On TREE a click takes a point or gives it
  back, a right click turns an attribute point; level, class and ascendancy
  are changed beside it. "Points go to" makes the next clicks take points
  of one weapon set (ringed in the tree; they count only while that set is
  held), and a taken passive that has a choice shows its choices there.
  The tree looks as in the game, with a tooltip at each point, a search by
  words, and on request the points that would bring the most. Your saved
  builds are tabs at the top: tick others to lay their trees over yours in
  their colours, and COMPARE puts skills, gems, gear and notable passives
  side by side, each to take over with a click.
  CONFIG has what Path of Building assumes about the fight: the enemy (a
  boss or not, its resistances), what is up in combat (charges, a shocked
  or frozen enemy, your buffs), each skill's own switches and the
  campaign's quest rewards; only what the build can use is listed, and
  the numbers follow each change. Undo and Redo cover all of it.
  GEAR MATH shows what the game counts but its item window does not: the
  tags at each mod of your gear, the Affinities of a worn jewel (which
  pieces count and by which mod, which steps are on, what a swap would
  cost), other counts of items your build uses, and what each catalyst
  does to a ring, an amulet or a jewel, worn or just copied (Ctrl+Alt+C),
  with the lines it raises and what that brings your build; catalyst
  prices from poe.ninja. BUILDS also starts
  a new character or duplicates the open build. TREE has the passive tree and a heatmap of what each point would
  bring, with the best next points and what a hovered point changes.
  STRONGER works out what to do next, for damage, toughness or both: a
  better tree with the same points ("Take this tree"), the best support
  for each skill, and for each slot the mods that would bring most. "Find
  offers" on a slot asks the trade site for pieces with those mods (Path
  of Building's weighted search) and tries each listing in your build;
  "Try it on" wears one in the planner, "Trade site ↗" opens the search in
  your browser. Only "Find offers" sends anything.
  ADVISER helps plan a build around a mechanic: pick one (Shades, Stealth,
  Traps, Remnants, Infusions, ...) or type any word, and you get its map
  from the game's data: the skills, supports, passives and uniques that
  make it, use it or make it stronger, each with what your character
  would need for it (weapon, attributes, Spirit, the way to a passive;
  never just "that is another class's"), and what ties in with mechanics
  your build already has. "Try in my build" puts a skill into your build
  for a moment: its damage with the best supports you have free, against
  your main skill's, what of your tree and gear carries over to it, and
  what limits it, in words; "Put it in my build" keeps it (undo takes it
  out). Where Path of Building computes no damage for a skill, it says
  so. "Copy as text" puts your character and the open map on the
  clipboard to talk an idea through elsewhere; nothing is sent. Path
  of Building Community's own engine computes every number, on this
  computer, in a child process that runs only while the planner (or the
  crafting helper with a kept build) is open. The kept build tells the
  crafting helper which mods fit it ("FITS BUILD"). No network, except
  the trade site when you press "Find offers".
- **YouTube links from Brave** play in Game Companion's video player:
  turn on Settings → Streams → YouTube → "Play YouTube links from Brave
  here", then load the folder it shows
  (`~/.local/share/game-companion/brave-extension`, a copy Brave may write
  in) once in brave://extensions (Developer mode → "Load unpacked"). Links,
  Shorts and youtu.be links go to the player (the tab goes back or
  closes); embedded videos show a "Play in Game Companion" button. The
  extension's button turns it off and on. Brave hands the video over
  through native messaging; Game Companion starts if it is not running.
- **Nothing else goes online.** The fonts ship with the app, the shortcuts
  are local D-Bus; the only network use is the radio stream you pick, the
  streams you open, your Jellyfin server at home, the update check on
  GitHub, missing game covers from Steam's, Epic's and GOG's image servers,
  and the PoE 2 trade site when you check an item.

## Coming next

1. ~~Core: overlay, lock, shortcuts, bar, settings~~
2. ~~Radio~~, ~~streams (Twitch, YouTube, Jellyfin)~~ with a preset search per game
3. Brave Origin and Legcord (on hold)
4. Game detection: start and close with a game (AION 2, Path of Exile 2),
   and a Games tab that lists the Steam, Lutris and Heroic games and starts them
5. The AION 2 module (first: start the Clicktrough meter with the game)

## Build and install (Arch)

```bash
git clone https://github.com/Xzero3007/Game-Companion.git
cd Game-Companion/packaging/arch
makepkg -si
```

Then start **Game Companion** from the application menu, or `game-companion`.
Each push to `main` also builds the package on GitHub and publishes it as a
release (with `latest.json`, the update check's manifest). Installing a
release package (`sudo pacman -U game-companion-*.pkg.tar.zst`) works too;
after that the app updates itself.

Needs: `qt6-base`, `qt6-declarative`, `qt6-wayland`, `layer-shell-qt`,
`qt6-svg`, `xdg-desktop-portal`, `polkit`, `curl`; `mpv` for the radio and the videos, `yt-dlp` for YouTube, `streamlink` for Twitch without ad breaks (and to build: `rust`, `clang`,
`base-devel`).

### Development

```bash
cargo run                          # on KDE Wayland
cargo test
cargo build --no-default-features  # without layer-shell-qt (not above fullscreen games)
```

Screenshots without a desktop (the backdrop stands in for a game):

```bash
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software GC_NO_SHORTCUTS=1 \
GC_DEMO=backdrop,unlocked,settings GC_SCREENSHOT=shot.png cargo run --no-default-features
```

`GC_DEMO` takes `backdrop`, `unlocked`, `settings`, `shortcuts`, `about`,
`games,shaders` (a game's SHADER CACHE, with `ask`, `run`, `done`, `fail`, `sep` (Keep separate pressed), `separate` (the game keeps its own driver cache)), `radio`, `radio-playing`, `radio-find` (the station search with made-up results), `hidden`, `streams` (with `yt-playlists`,
`yt-history`, `yt-trending`, `tw-categories`, `news`, `groups`, `description`), `video`,
`upnext` (with `upnextlist`, `nextnote`, `sharemenu`, `newlist`),
`chat`, `ytsettings`, `startmenu` (the start choice open), `dps`, `boss`
(with `bossfight`, `ludra`, `sheets`, `fights`, `voice`, `preview`).
`craft` (the PoE 2 crafting helper; `craft,step`: the item copied again after a hit;
`craft,lord`: an amulet that wants a mod of the Abyssal Lords),
`planner` (the PoE 2 build planner with the test character of
tests/pob2-builds; needs `tools/pob2/fetch.sh` first; `planner-tree` and
`planner-builds` open those tabs, `planner-copy` adds a copied ring,
`planner-wear` puts it on, `planner-take` takes a keystone in the tree,
`planner-pick` opens the supports for the first skill, `planner-new` the
new character form, `planner-stronger` works out what to do next,
`planner-offers` also shows made-up trade offers for the helmet,
`planner-adviser` opens the adviser's map of Shades, `planner-ties` that
of Stealth, `planner-try` tries a skill in the build, `planner-config`
opens the settings with a shocked enemy, `planner-sets` takes a point for
weapon set II, `planner-itemtext` opens the main hand's text,
`planner-edit` shows the gear and skills with their edit buttons,
`planner-math` opens GEAR MATH on a test copy of MN's gear (with
`math-tags`, `math-grid`, `math-character`, `math-amulet`, `math-overview`); a demo
saves nothing and sends nothing) and `craft,plannerfit`. The price check's
views: `price,gloves,results,planner-verdict` (wear or sell, beside the test
character), `price,unique,results` (a unique's rolls),
`price,gloves,results,least` (only similar items are sold; `listing` opens one),
`price,nohits,results` (nobody sells one), `price,rates,holding`. More of
PoE 2: `reference` (with `instilling`, `runes`), `roadmap`, `roadmap-strip`,
`gear`, `sheets` (`sheets-rewards`, `sheets-waystones`, `sheets-notes`),
`ring` (with `ring-desktop`, `ring-aion2`), `filter`, `planner-find`, `planner-follow`, and `look=Stormweaver`
beside another one for the class look.
`GC_NO_TRAY=1` starts without the tray icon.

## How it is built

Qt 6 / QML for the interface, Rust for the logic, joined by
[CXX-Qt](https://github.com/KDAB/cxx-qt).

| Path | What |
|---|---|
| `src/companion.rs` | The overlay's state for QML: lock, shown, opacity, places, shortcuts |
| `src/settings.rs` | `~/.config/game-companion/settings.json` |
| `src/shortcuts.rs` | Global shortcuts through the GlobalShortcuts portal |
| `src/library.rs`, `src/library_object.rs` | YouTube playlists and history (`Library` singleton) |
| `src/emotes.rs`, `cpp/twitchchat.cpp` | Twitch chat and its 7TV/BTTV emotes |
| `src/tray.rs` | The tray icon and its menu (StatusNotifierItem, ksni) |
| `src/instance.rs` | One copy at a time; a second start asks the running one to show |
| `src/radio.rs`, `src/radio_object.rs` | Stations, the radio's network guard, the mpv player, the `Radio` QML singleton |
| `data/stations.json` | The station list |
| `src/poe2.rs`, `src/poe2_object.rs`, `qml/poe2/` | PoE 2 price check: trade requests, the clipboard watcher, the window |
| `cpp/native.cpp` | The Qt app; each part's window on KDE's overlay layer, its place and where it takes clicks |
| `qml/Surface.qml` | One part of the overlay in a window of its own, as big as the part |
| `qml/` | The interface (Edge HUD design, colours in `qml/theme.js`) |
| `packaging/` | Desktop file and the Arch package |

## Licence

PoE 2 price check: the item parser, filters and trade requests
(`qml/poe2/ee2kit.js`, built by `tools/poe2-ee2/build.mjs`) and the item and
stat data (`data/poe2/`) come from Exiled Exchange 2
(`Kvan7/Exiled-Exchange-2`, MIT, a fork of Awakened PoE Trade by Alexander
Drozdov); see `NOTICE-ExiledExchange2.txt`. Prices are asked from the
official trade site (www.pathofexile.com) only. The value estimate
(`tools/poe2-ee2/value.ts`, part of `ee2kit.js`) is adapted from 9SKY Overlay
(`berkayerdinc/9sky-overlay`, GPL-3.0-only); that part is GPL-3.0-only.

PoE 2 crafting helper: the mod pool (`data/poe2/craft.json`, built by
`tools/poe2-craft/build.py`) comes from Path of Building Community (PoE 2)
(`PathOfBuildingCommunity/PathOfBuilding-PoE2`, MIT; item data (c) Grinding
Gear Games); see `NOTICE-PathOfBuilding.txt`. The PoE 2 build planner runs
Path of Building Community (PoE 2)'s engine and data unchanged (fetched by
`tools/pob2/fetch.sh`, installed to `/usr/share/game-companion/pob2`).

GPL-3.0-or-later (see `LICENSE`). Parts are adapted from the Clicktrough
meter (`Xzero3007/A2Tools-DPS-Meter_Clicktrough`, GPL-3.0).

PoE 2 reference data: instilling recipes and the campaign's areas and lasting
rewards (`data/poe2/reference.json`) come from poe2db.tw and Path of Building
Community; the class pictures are Path of Building's, loaded from its GitHub
once and kept on this computer (art (c) Grinding Gear Games). The ideas for the
Reference window, roadmap, ring and cheat sheets come from 9SKY Overlay.
The GUIDE's pictures (`assets/poe2/guide`: map signs, temple rooms, trial mods,
troop portraits) are the game's, (c) Grinding Gear Games, by way of poe2db.tw;
its facts come from the game's texts there, the patch notes and Maxroll's
guides, in our own words.

AION 2 pictures: the class symbols and the Odyle symbol (`assets/aion2/`)
come from the A2Tools DPS Meter (`taengu/A2Tools-DPS-Meter`, GPL-3.0) and
show the game's own symbols (AION 2 by NCSOFT); skill pictures are loaded
from the game's icon server and kept on this computer.

AION 2 Timers: the fixed event times and the field bosses' names
(`qml/aion2/schedule.js`) come from A2 Tools' Event Timers plugin
(`taengu/A2Tools-Plugins`, GPL-3.0), made there from the game's own tables;
rebuilt by `tools/aion2-schedule-import.py`. Boss times from Aion 2 Timers
(aion2timers.com, by HomelessGuyNABox), when switched on, are read from its
public feed, rarely and kept.

Armory: the gear, enhance and Amplify tables, soul binding pools and stat
descriptions (`crates/aion2/data/armory/data.json`) come from the
Clicktrough Armory plugin, which took them from Aion2Data and questlog.gg's
item database, and counted the strongest players' picks from Shugo.GG's
leaderboard (see `crates/aion2/data/armory/NOTICE-*.txt`);
characters are read from NC's official character pages, builds from
questlog.gg through a bookmark that saves a file (nothing is sent).

Fonts: Rajdhani by the Indian Type Foundry and Inter by The Inter Project
Authors, both under the SIL Open Font License 1.1 (`assets/fonts/OFL-*.txt`).

Launch option data: contains information from the ProtonDB data export
(github.com/bdefore/protondb-data), made available under the Open Database
License (ODbL) 1.0; the derived `data/protondb.json.gz` is likewise under the
ODbL 1.0 (see `NOTICE-ProtonDB.txt`, made by `tools/protondb-extract.py`).
What the launch option checker knows (`data/launch-options.json`) is written
from the Proton, GE-Proton, proton-cachyos, vkd3d-proton, DXVK, DXVK-NVAPI and
Mesa documentation and the CachyOS wiki; each entry names its source.
