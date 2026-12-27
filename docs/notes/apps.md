# Brave, Legcord and the Legcord voice overlay

Moved word for word from CLAUDE.md (2026-11-16); read it before working on this part.

- Brave and Legcord (`src/apps.rs`, `src/apps_object.rs`, the `Apps`
  singleton; HudBar's `AppButton` and menu, Settings → Apps): a watcher
  KWin script (loaded over `org.kde.KWin /Scripting`, name
  `game-companion-apps`, only signals, no timer) reports the apps' windows
  and every focus change by `callDBus` to this process's own unique bus
  name (object `/io/github/xzero3007/GameCompanion/Apps`; calls from
  anyone but KWin's owner are ignored); each action is a one-off script
  (`command_script`: loaded, run, says "Done", unloaded) run on the
  `apps-kwin` worker thread. Every load ends with `/Scripting start`:
  KWin numbers a new script by how many it holds, so after another script
  went the number's D-Bus path can be another script's, and `run` there
  never ran ours (MN, 0.8.37: watcher loaded, no windows reported, every
  press started Brave again; `arch-test/apps/holes.sh`). With no window
  known, a press first asks KWin (`scan_body`, `look_then_start`) and loads
  the watcher again if it missed one; so does a game start. Show: unminimise, keepAbove, opacity, place
  on the overlay's screen (`nativeWindow.screenName`, place relative to it,
  kept when moved by hand), focus. Hide: minimise, focus back to the last
  other window. KWin 6.8 (Arch bench, 2026-11-14): a real full-screen game
  with the focus lies over keep-above windows (ActiveLayer); a borderless
  game window does not, and Proton marks a "borderless" game as full screen
  too (MN, 2026-11-14). So while an app is shown, the game's window on its
  screen loses its full-screen mark (`unfull_body`: same size, no border;
  again when the game asks for it, the watcher's `full` event, at most 5
  times per show) and gets it back when no app is shown (`refull_body`,
  `Runtime.unfull`, also on game end and quit). Settings → Apps "Stay over
  a full-screen game" (settings `apps_over_full`, default on); off, a
  full-screen game taking the focus minimises the apps on its screen. Game ended or app quits: each moved window back
  as it was (`Before`); `apps::quit` (main, after Qt) also closes what Game
  Companion started (SIGTERM, SIGKILL after 3 s) unless "Close it when Game
  Companion quits" is off; one the person started is never closed. Windows
  match by app id or class prefix (`brave`, `legcord`; Chromium site apps
  left out). `GC_DEMO=apps[,appmenu][,settings,appsettings]`. Check on the
  Arch bench: `arch-test/apps/` (stand-in windows, `test.sh`).
- Legcord voice overlay (MN, 2026-11-14; mockups and plan in the project
  folder `legcord-voice-plan.md`, `mockups/legcord-voice/`; N1 is the
  default, N2 to N5 are choices): `legcord/game-companion-voice/` is a
  Legcord plugin (Legcord 1.3's own plugin system, folder
  `~/.config/legcord/plugins/game-companion-voice`, switched on by the
  person in Legcord: in 1.3.1 its Plugins page shows only after Settings →
  Advanced → "Show experimental plugin menu"; "Extended plugin abilities"
  is not needed). Its renderer part reads Discord's stores by name
  through Legcord's built-in Shelter (`shelter.flux.storesFlat`:
  SelectedChannelStore, VoiceStateStore, SpeakingStore, UserStore,
  ChannelStore, GuildMemberStore; reports what it misses as `check`), and
  its main part gets that through a DevTools binding `gcVoice` (fallback: a
  console line tagged `\u0001gcvoice `). It hands it to Game Companion over
  `$XDG_RUNTIME_DIR/game-companion-voice.sock`. Legcord cancels WebSockets
  to localhost (except 1211, 1112, 6888) and its strict CSP leaves
  127.0.0.1 out, so there is no TCP. `src/voice_overlay.rs`: socket
  (peer uid checked), JSON lines `hello`/`check`/`state`/`picture`,
  avatars written as PNG to `$XDG_RUNTIME_DIR/game-companion-voice/`,
  shown by file URL (Qt's Image took no `data:` URL); plugin files built
  in (`include_str!`), "Install plugin" writes them, every start refreshes
  an installed copy. `src/voice_object.rs`: the `VoiceChat` singleton
  (`state`, `pictures`, `prefs` = settings `voice`). `qml/VoiceOverlay.qml`:
  its own surface, with the hub or without, no ground by default, moved
  while unlocked; one single-shot timer only while a talk mark fades
  ("Stays after talking"). `GC_DEMO=voice`. Check end to end: Electron 44
  with Legcord's loader and a made-up Discord page (project folder
  `mockups/legcord-voice/e2e/`).

## YouTube links from Brave (MN, 2026-12-06; replaces LibRedirect + FreeTube)

- Plan: project folder `youtube-redirect/plan.md` (MN: "Ja, so bauen").
- `browser/brave-extension`: Manifest V3, installed to
  `/usr/share/game-companion/brave-extension`; Brave loads the user's copy
  in `~/.local/share/game-companion/brave-extension` (unpacked, once).
  Not the shipped folder: Chromium writes its rule index `_metadata` into an
  unpacked extension and fails with "Internal error while parsing rules"
  where it cannot (QA, 0.8.92), and refuses an extension that ships
  `_metadata` ("Cannot load extension with file or directory name
  _metadata", MN, 0.8.92: it was committed by mistake). `extension_dir`
  syncs the copy (changed files only, gone files removed, `_metadata`
  never copied, dropped when anything changed) when Settings opens and at
  start while the switch is on; `_metadata` is gitignored and removed in
  the PKGBUILD. Its
  id `dnpaojfplahphdfbdhmjbkfjdeajgmld` is fixed by the public key in
  manifest.json (the private key was thrown away: it is never packed);
  `browser_link::EXTENSION_ID` and a test keep both in step.
- `rules.json` (declarativeNetRequest): main-frame watch, shorts, live and
  youtu.be links go to `open.html?v=<id>`, embed iframes (youtube.com and
  youtube-nocookie.com) to `embed.html?v=<id>`. Patterns use `[-\w]+`, not
  `{11}`: case-blind `{11}` exceeds Chromium's 2 KB regex limit
  (isRegexSupported: memoryLimitExceeded, and the rule silently does
  nothing). Each pattern ends in `.*`, else the rest of the URL is appended
  to the substitution. The pages check the id.
- `open.html` acts only as a top frame (framed by a site it does nothing),
  hands over, then `history.back()` or closes its tab; on failure it says
  why and offers "Watch on YouTube instead" (a session allow rule for that
  one video). `embed.html` plays only on a click. `youtube.js` (youtube.com
  only) turns clicks on video links into full loads, as YouTube moves
  within the page otherwise. The button toggles the ruleset (`off` in
  storage, badge OFF).
- Hand-over: native messaging host `io.github.xzero3007.game_companion`;
  its file goes to `NativeMessagingHosts/` in every folder of
  `~/.config/BraveSoftware/` (Brave-Browser always; Beta, Nightly and Brave
  Origin's own profile where present: MN uses Brave Origin, and 0.8.93
  wrote Brave-Browser only, so Brave said "host not found") from Settings →
  Streams → YouTube, and again at every start while on; "path" is the app itself. Brave starts it with
  `chrome-extension://…/` as argument (`browser_link::is_host_call`): no
  Qt, reads one length-prefixed JSON (`{"open": id}`), sends
  `open <id>\n` on the instance socket, else starts
  `game-companion --open <id>` in its own process group, answers, ends.
- App: `instance::Request::Open`; the id waits in `browser_link` PENDING
  (latest wins) until QML's `playFromBrave` takes it (`Companion.takeVideo`,
  signal `videoRequested`, also once at start); the YouTube player shows
  through `rowShown` while the hub is hidden.
- Checked end to end in the sandbox: Playwright's Chromium with the
  extension loaded and the host file in its profile, the debug app
  offscreen (project folder `youtube-redirect/e2e/`): link, new-tab link
  (closed), shorts, embed click; app running and not running (started with
  --open, ended with exit code 0); not set up (error and fallback). Brave's
  own host folder is still to be confirmed on the Arch bench or by MN.

## PoE 2 builds from Brave (MN, 2026-12-24)

- Plan: project folder `game-companion/browser-builds/plan.md` (MN: "liest
  sich gut"; poe2perfect, github.com/ReSenpai/poe2perfect, hides
  Mobalytics' PoB box; not forked: its NOTICE wants another name, and the
  store copy keeps its updates).
- The same extension (1.1.0) on `mobalytics.gg` and `poe.ninja/poe2/`:
  `builds-page.js` runs in the page's world (`world: MAIN`, document_start)
  and only listens: `pobCode` in the site's own fetch answers, what the
  site copies (poe.ninja's Path of Building button), and, only while
  `builds.js` sets `data-gc-catch` on `<html>`, the build file the page
  saves (Blob kept by `URL.createObjectURL`, `a[download]` click left out
  of the downloads). It tells `builds.js` by `gc-build:*` events.
  `builds.js` (isolated world) shows the button bottom right on a build's
  page (closed shadow root): "Send to Game Companion" sends the page's
  code, else the caught `.build`; on Mobalytics the code comes from the
  `__PRELOADED_STATE__` script of the page as loaded (moved within the
  site: it asks for a reload). `#gc-update=<token>` in the address (the
  planner's "Update from its page") is taken at document_start and taken
  out of the address; then it runs by itself (retries 18 s while the page
  loads) and the worker closes the tab once the host took it, but only
  for a token the planner issued (QA, 0.8.128: a link with any token made
  the page send and close): the planner writes it to
  `$XDG_RUNTIME_DIR/game-companion-build-ask` while it waits
  (`Companion.setBuildAsk`), the extension asks `{"asked": token}` first,
  and the host's answer to a build says `asked`. A download link of
  another origin is never fetched while catching.
- Host: `{"build": {page, name, code | file, ask}}` checked by
  `browser_link::clean_build` (page `poe2_files::build_page_ok`, code
  `is_code`, file a JSON object up to 3 MB, ask 16 to 32 hex), left in
  `$XDG_RUNTIME_DIR/game-companion-build.json` (0600, latest wins), "build"
  on the instance socket (`Request::Build`, `Companion.buildArrived`,
  `takeBuild`, checked again). Not running: it waits for the next start.
- poe.ninja (MN's screenshot, 2026-12-24): the code stands in a field under
  "Import code for Path of Building" with icon-only buttons; `codeOnPage`
  reads fields first. MN's test 2026-12-27 on beta 0.8.130 (1.1.2) still
  found no code there, so 1.1.3 searches tolerantly (code anywhere in a field
  or textbox, open shadow roots) and then reads poe.ninja's own
  `/poe2/pob/raw/<id>` for the page's `pob2://poeninja/<id>` link (the
  address Path of Building turns that link into, BuildSiteTools.lua); for
  MN's page that is `profile/code/<account>/<league>/<name>`. The page's exact address shape and its button were not
  known from the sandbox (the sites answer 403): `build_page_ok` takes any
  `poe2/builds|profile/…/character/<name>[/…]` page; check on MN's PC.
- Check: Playwright's Chromium with the extension and the debug app as
  host, made-up pages through `ctx.route` (project folder
  `game-companion/browser-builds/e2e/builds-e2e.js`, 13 checks).
