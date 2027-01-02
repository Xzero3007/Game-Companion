# Game Companion: instructions for Claude

Read this first in every session on this repo. It holds the rules and an
index; the details of each part are in `docs/notes/` (see "Where things are").

## The person

- Writes in **German**: answer in German. Everything that gets built is in
  **English**: UI texts, README, code comments, commit messages, issues.
- Uses Arch with KDE Plasma on Wayland. Two monitors: the main one (Qt's
  primary screen) with the game and the meter, and an Acer X34A (DP-1, at
  0,0, left of it) with Brave. Every part stays on KDE's primary screen
  (0.4.5: Qt's primaryScreen on KWin is the first output KWin announced, not
  KDE's primary, found on real KWin 6.8; `NativeWindow::kdePrimary` reads
  `~/.config/kwinoutputconfig.json`: the "setups" entry whose enabled
  outputs equal the connected ones, its output with the lowest priority,
  1-based there, mapped by outputIndex to "outputs"[i].connectorName =
  QScreen::name(); Settings → Display "Show on" overrides it, settings
  `screen`; a layer surface's output is fixed when it is made, so `place`
  hides a visible window, sets the new screen and shows it again (0.4.7); `NativeWindow::screen`; `place` gives each window that screen's origin
  plus its place, else Qt moves it to the screen at that point: 0.4.1 drew
  on the Acer). Check with an offscreen `configfile` of two screens,
  `GC_SCREEN=<name>` (the offscreen platform makes the one at 0,0 primary)
  and `GC_DEBUG_SCREENS=1` (prints each window's screen and place).
- Wants results and a short, plain explanation of what changed and what to
  do, not a log of the work.

## Hard rules

- **As light as possible** (the person, 2026-11-12): the overlay runs over
  a game and must never make it or the desktop stutter. Nothing redraws
  while idle (no running animations, timers only while needed); every part
  is its own small overlay surface (never one window over the whole
  screen); a video redraws only its own surface; background work (mpv,
  curl) stays out of the UI thread. Before a release, measure the load
  (idle and with a stream): CPU of the app and its mpv, and that idle
  frames are zero.

- **Write down the plan before changing anything**, in plain words, and wait
  for the person's yes. They decide; don't take features away on your own.
- **Colours:** white, grey, gold, red, purple; blue is allowed too (the
  person, 2026-11-13: no aversion to blue; chat names keep their own
  colours). Accent gold `#e0a526` stays the accent for controls: a control
  shows its state in the accent (`Theme.accent()`), never in a fixed colour;
  while PoE 2 runs the class look may give it the ascendancy's colour (MN,
  2026-12-23; switch in Settings → Plugins). Values the game
  colours stay so. Item grades in the game's colours with a colour dot:
  Rare green `#7fdc9a`, Legend blue `#4fa8ff`, Unique gold `#f2c46b`.
- **Design: direction B "Edge HUD"** (the person's choice, 2026-11-12): bar
  docked top centre with slanted ends and a thin gold line under it; 56 px
  bar buttons with the icon and a capitals label under it (Rajdhani 700),
  active = gold icon and 2 px gold underline; player row as a slanted strip
  under the bar (square status dots, bar-style volume); panels with square
  corners, no gold line on top (MN, 2026-11-14: removed everywhere),
  capitals headers, underline tabs; panel ground
  by the chosen look (`TONES` in qml/theme.js: neutral, slate, warm; MN,
  2026-12-23; Settings → Display) with the opacity setting; body text Inter. Purple
  `#9b6be8` / `#c4a8f0` tags the game module.
- **Nothing is sent without the person's yes.** No account, no pop-ups, no
  links out. Allowed so far (for the coming modules): the radio stations'
  streams (listening only); Twitch's public API, with Streamlink and the
  person's twitch.tv token (to Twitch only); YouTube's feeds and search
  through yt-dlp; Twitch's and YouTube's thumbnails; videos through mpv; the
  person's Jellyfin server, home network only (no server data in the repo);
  FreeTube's subscriptions file, read only; the update check (this repo's
  own GitHub releases only, the person, 2026-11-12); SponsorBlock
  (sponsor.ajay.app, hash-prefix lookup only, off until switched on; the
  person, 2026-11-12); FreeTube's settings file for its SponsorBlock
  choices, read only; FreeTube's playlists, history and profiles (groups),
  read only, taken over once by hand (Settings → Streams → YouTube); Twitch
  chat over IRC (irc.chat.twitch.tv:6697, TLS; anonymous to read, the
  person's twitch.tv token to write; the person, 2026-11-13); chat emotes
  from 7TV (7tv.io, cdn.7tv.app) and BTTV (api.betterttv.net,
  cdn.betterttv.net), asked with the channel's public Twitch id only. The AION 2 Market's prices (Clicktrough's hourly copy on
  raw.githubusercontent.com/Xzero3007/A2Tools-DPS-Meter_Clicktrough/market-data/
  and aion2.exchange's API, read only) and the game's item icons from
  assets.playnccdn.com, kept on disk (the person, 2026-11-13; src/market.rs); Aion 2 Timers' field boss feed
  (www.aion2timers.com/api/fieldboss.php?action=feed&server=<region-name>,
  read only, off until switched on, every 5 min while the Schedule is open
  or 15 while a boss alert waits; src/aion2timers.rs; the person,
  2026-11-13); the Armory's NC character pages (aion2.plaync.com,
  api-search.plaync.com, profileimg.plaync.com; read only, no account;
  src/armory.rs `allowed`; MN, 2026-11-13). The Legcord voice overlay
  (MN, 2026-11-14) opens no connection at all: its Legcord plugin talks to
  Game Companion over a Unix socket; avatars are fetched by Legcord itself
  (its session, cdn.discordapp.com, as it does anyway). The PoE 2 price check (MN, 2026-11-15:
  "bau ee2 nach"): www.pathofexile.com/api/trade2/ only (search, fetch,
  exchange, data; src/poe2.rs `allowed`), asked when an item is checked;
  "Trade site ↗" opens the same search on www.pathofexile.com/trade2/
  (search or exchange pages only, `trade_page_ok`) in the person's own
  browser through xdg-open, only on a click (MN, 2026-11-15: "es muss nur
  aufgehen wenn ich da was anklicken kann"). poe.ninja's PoE 2 economy
  (poe.ninja/poe2/api/economy/ only: leagues, exchange, stash; GET, no
  cookies; `ninja_allowed`), the league's currency overview once in 30
  minutes when an item is checked, on by default, off under Settings →
  Plugins → PoE 2 "poe.ninja prices" (MN, 2026-11-15: "standartmäßig an
  kann man aber auch aus klicken"); the same exchange overview for
  essences, omens and abyssal bones (types Essences, Ritual, Abyss) once in
  30 minutes while the crafting helper shows an item (MN, 2026-12-12);
  the same currency overview, within the same 30 minutes, when the price
  check's RATES page is opened (MN, 2026-12-21: "einen Reiter mit
  Währungsumrechnungen und Verläufen"); the exchange overview "Breach" (the catalysts' prices) once in 30
  minutes while the planner's GEAR MATH shows (MN, 2026-12-27, "Ja, so
  bauen" on a plan with catalyst prices from poe.ninja).
  The same exchange overview "Verisium" (the alloys) and "Runes" (Serle's
  Triumph, Astrid's Creativity) once in 30 minutes while the crafting
  helper shows an item (MN, 2026-12-27, "Ja, Alloy-Preise abfragen").
  PoE 2 item pictures (MN, 2026-12-20: "Bilder von allen items ...
  lokal abgelegt"): web.poecdn.com/gen/image/ only (`poe2::icon_name`),
  each fetched once when first shown and kept in
  ~/.cache/game-companion/poe2/icons, never asked again.
  The planner's "Find offers" (MN, 2026-12-13, "Ja, so bauen": offers of
  the trade site "nur auf Klick"): the same trade API (search and fetch)
  with Path of Building's weighted search for one slot, sent only when
  "Find offers" is pressed there, with poe.ninja's currency overview (the
  same 30 minutes); "Trade site ↗" opens that search's page in the browser
  only on a click. poeprices.info: not until it
  knows PoE 2 (MN chose so, 2026-11-15; EE2 itself switched it off).
  Proton downloads (MN, 2026-11-16, "ja"; plan in the project folder
  `proton-download/plan.md`): api.github.com's release lists of
  GloriousEggroll/proton-ge-custom and CachyOS/proton-cachyos only, their
  release files from github.com/<repo>/releases/download/ (the redirect
  checked first: objects.githubusercontent.com or
  release-assets.githubusercontent.com only; `proton_get::download_ok`,
  `redirect_ok`), asked when the Proton overview opens (at most every 6 h)
  or on its ↻; "Release ↗" opens the release page in the browser only on a
  click (`release_page_ok`).
  The radio's station search (MN, 2026-12-08, "Ja, so bauen"):
  de1/de2/fi1/nl1/at1.api.radio-browser.info, only when Search is pressed
  (`radio::SEARCH_SERVERS`); found and added stations play exactly their
  own stream address (`radio::is_allowed`).
  A video's description (MN, 2026-12-15, "klickbare links die in meinen
  browser also brave führen"): read through yt-dlp when its "i" is
  clicked; a link in it opens in the person's browser through xdg-open
  only on a click (`streams::link_ok`, `open_link`); the app itself
  fetches nothing from a link.
  The PoE 2 windows of 2026-12-23 (MN, "Ja, mit Spickzetteln"): poe.ninja's
  exchange overview also for runes, soul cores, idols, liquid emotions and
  uncut gems, within the same 30 minutes, when a window that shows them
  opens; a build link the person copied, loaded once on a click
  (`poe2_files::code_address`: maxroll.gg/poe2/api/pob/, pobb.in/pob/,
  poe.ninja/poe2/pob/raw/); "Open ↗" opens poe.ninja's, Mobalytics' and
  Maxroll's build pages in the browser only on a click (`site_ok`); Path of
  Building's ten class pictures from raw.githubusercontent.com, each fetched
  once (`fetch_art`); the passive tree's pictures (9 files, about 20 MB)
  from the same place at the pinned PoB commit, fetched once when TREE or
  STRONGER first shows them (`src/tree_art.rs`; MN, 2026-12-23: the tree
  "wie im Spiel"). The loot filter helper writes the person's own filter
  file, a copy kept first (the one exception to "game modules only read",
  with the shader cache: MN, 2026-12-30, a Steam game's shader caches in
  Steam's folder, the game's folder and its prefix are removed, only on a
  click and a yes, never while the game runs; `src/shader_cache.rs`).
  A build's own page (MN, 2026-12-24; 2026-12-27: the Brave extension
  reads and presses nothing for builds, the person copies the code there):
  the planner opens it in the browser only on a click ("Open its page",
  "Update from its page", `poe2_files::build_page_ok`) and then looks at
  the local clipboard for a copied code for up to 10 minutes.
  The TV sync (MN, 2026-11-29): the person's own `gc-tv-sync` server,
  home network or Tailscale only (`src/tv_sync.rs` `ip_ok`/`name_ok`), off
  until a server and key are given; the server itself connects nowhere,
  except (MN, 2026-11-29, Android-Handy-APP-Hub#26) api.github.com for the
  private phone apps' releases (repo Xzero3007/Android-Handy-APP-Hub, tags
  tv-latest, micik-latest, kartal-latest, MN 2026-12-07, and
  gadgetbridge-latest, MN 2026-12-08; also the newest release of the public
  repo Xzero3007/wo-bin-ich-, MN 2027-01-01) and their files from
  objects.githubusercontent.com or release-assets.githubusercontent.com,
  only with MN's read-only token set (`crates/tv-sync/src/apps.rs`).
  The PoE 2 planner stands alone and replaces Path of Building (MN,
  2026-12-12: "ich will pob deinstallieren ... die app soll aber nicht auf
  andere ordner zugreifen"): PoB's engine and data come packaged with Game
  Companion, builds are kept in its own folder
  (`~/.local/share/game-companion/poe2/builds`, `pob_engine::builds_dir`),
  and it reads no other program's folders, PoB's least of all.
  Brave Origin, Legcord and Rusty Path of Building are the
  person's own programs. Before saying something is done, grep for hosts and
  links: `grep -rnoE "https?://[a-z0-9.-]+" src cpp qml`.
- **Game modules only read** (like the AION 2 meter): never send anything to
  a game or its operator, never inject anything into a game (anti-cheat).
- **Packet captures** (`packets_*.txt` and anything worked out from them)
  never go in a repo, online, or anywhere public. Network analysis belongs in
  the private repo `Xzero3007/A2Tools-Clicktrough-Notes`.
- Never push to or open anything on `taengu/*` repos.
- Take data only where its licence allows it, and credit it as text.
- One project per repo. The Clicktrough meter stays in its own repos until
  the AION 2 module replaces it (plan step 5).
- Commit as `Claude <noreply@anthropic.com>` on `main` (or a branch and PR
  when the person wants to review first); end commit messages with the
  session's attribution lines.


## Working lean (MN, 2026-11-16)

Safety and quality come first; within that, spend as little time, build
minutes and usage as possible.

- Read this file, then only the note of the part you work on (table below)
  and the "Now" part of `docs/HANDOFF.md`. Don't read every note or the whole
  history.
- Collect changes: push a branch only when a step is done and green locally
  (`cargo test`, clippy, the checks of that part). No pushes of single small
  fixes, at night least of all.
- Open a pull request as a **draft**: GitHub builds nothing for drafts. Mark
  it ready when the step is finished and green locally; then the Arch check
  runs (tests and clippy on Arch with layer-shell-qt). Every later push to a
  ready pull request runs it again, so gather fixes into one push.
- Changes to text only (`*.md`, `docs/`, `mockups/`) start no build.
- Beta and stable stay as they are: full package, QA on the Arch bench
  before a beta goes out. Never skip or weaken a test to save minutes.
- New knowledge goes into the matching note in `docs/notes/`; here only
  rules and index lines. Keep this file short (under about 250 lines).
- A copy of the docs as they were before this split (2026-11-16) is kept in
  the project folder `archive/2026-11-16-vor-verschlankung/`.

## Plan

The agreed plan (steps 1 to 5, Plex later) and its decisions:
`docs/notes/plan.md`. Where each step stands: `docs/HANDOFF.md`.

## Where things are

Each note holds what earlier sessions learnt about that part, word for word
as it stood here before 2026-11-16. Read the one you need before changing
that part.

| Part | Note | Covers |
| --- | --- | --- |
| Overlay core | `docs/notes/overlay.md` | one surface per part (layer shell, drag, input regions, screenshots), `Companion`, shortcuts, display settings and `Theme`, settings file, hub hidden, panels and layouts (per game, Desktop), `WheelScroll`, `HudIcon` |
| Lifecycle | `docs/notes/lifecycle.md` | one copy at a time, ending cleanly (signals, KWin timeouts, logout, children), the app's log, updates and channels |
| Radio | `docs/notes/radio.md` | mpv child, station hosts, dead stations |
| Streams | `docs/notes/streams.md` | Twitch, YouTube (feeds, library, lengths, dates, sorting), video player (`MpvVideo`, watchdog, ads, freezing while dragged, HDR surface), Twitch chat, hwdec, loudness, video timing, xvfb checks |
| Jellyfin | `docs/notes/jellyfin.md` | home network only, account, pictures, playback, music, the fake server |
| Brave, Legcord, voice | `docs/notes/apps.md` | KWin watcher and scripts, full-screen handling, the Legcord voice overlay plugin |
| Sound | `docs/notes/sound.md` | channels, mic chain, echo canceller, ducking, front child, panel, meters, sound log, bench without hardware |
| AION 2 | `docs/notes/aion2.md` | parser crate and capture helper, Pet Finder, Schedule, Boss area, LOOT, Armory |
| Games and Proton | `docs/notes/games.md` | Get Proton (GE-Proton, Proton-CachyOS: release lists, checksums, install for Steam and Heroic, Steam restart); game detection, the Games tab and the launch option checker are described in `docs/history.md` ("step 4") |
| TV sync | `docs/notes/tv-sync.md` | sync server `gc-tv-sync` (crates/tv-sync), record format, the app's sync with it, the spec shared with the phone app |
| Path of Exile 2 | `docs/notes/poe2.md` | price check (EE2 kit in QuickJS, trade API, poe.ninja), session tracker, crafting helper, build planner (PoB's engine in a child process, own builds, editing), Path of Building, Qt JIT off |
| PoE 2: planner's tree, compare, pictures | `docs/notes/poe2-planner.md` | the tree as in the game, tooltip, search, builds laid over each other, COMPARE, STRONGER's three pictures, CONFIG explained, campaign rewards, GEAR MATH (mod tags, Affinities, catalysts) |
| PoE 2: GUIDE | `docs/notes/poe2-guide.md` | the window that explains every system (62 pages with pictures, click parts, videos; crafting too), how a page is written, its pictures, facts and their sources |
| PoE 2: look-up, over the game, builds | `docs/notes/poe2-more.md` | Reference window, roadmap, cheat sheets, ring, loot filter helper, builds found and followed, class look |

## Checking a change

```bash
cargo test && cargo clippy --all-targets -- -D warnings
```

Screenshots without a desktop (see README): `QT_QPA_PLATFORM=offscreen`
(add `:configfile=screen.json` with a `screens` list for a 1600×900 screen),
`QT_QUICK_BACKEND=software`, `GC_NO_SHORTCUTS=1`, `GC_DEMO=...`,
`GC_SCREENSHOT=file.png`. The offscreen platform has no input regions; the
real click-through can only be checked on KDE Wayland by the person.

The sandbox is Ubuntu with Qt 6.4 and no layer-shell-qt 6: build there with
`--no-default-features`. The GitHub workflow builds on Arch with
layer-shell-qt, so it checks the layer-shell code. QML must work on Qt 6.4
for local checks (e.g. `Shape.preferredRendererType` is 6.6+).

## Known pitfalls

- `pkill -f <pattern>` also kills the shell running it: use `pkill -x`.
- GitHub starts scheduled workflows late (every 4 to 5 hours in practice).
- Wayland lets no app place or embed another app's window; only KWin
  scripts or rules can.
