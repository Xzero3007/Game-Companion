# Handoff: where the work stands

Read CLAUDE.md first, then this. Update "Now" after every finished step,
so a new session carries on from here; details of each step go to
`docs/history.md` (newest at the end, as before).

## Channels

- `main` = stable. Only what the person accepted lands there. Every push
  publishes release `v{version}-{run}` (latest).
- `beta` = test builds. Every push publishes pre-release
  `v{version}-beta-{run}` and points the rolling release `beta-channel`
  (asset `latest.json`) at it. The app's Settings → General → "Beta updates"
  switches channel (`settings.beta_updates`, `Updates.beta`,
  `Updates.setChannel`); `GC_CHANNEL=beta` at build time marks a beta build
  (`updater::running_beta`). The root script accepts the latest stable or
  the newest beta build. Going back to stable installs stable's latest even
  if its build number is lower.
- When the person says a beta is good: a pull request "Stable X (#N)"
  into `main` carrying beta's tree (`git merge -s ours` of main into a
  branch from beta), squash-merged; bump nothing extra. (Until 2026-11-17
  this line said "merge beta into main, fast forward if possible", which
  was no longer how it was done.)
- Milestones: a branch `milestone/<name>` at each working step on beta
  (`git branch milestone/x && git push origin milestone/x`; tag pushes are
  refused by this environment's git proxy), so a broken step can be reset
  without losing the rest.


## Now (2026-11-18)

- 0.8.169 beta (2027-01-02): #376 PR 376: PoE 2 GUIDE window, every system explained, the crafter's guide moved into it.
- On the branch `claude/project-thread-mokw42` (2027-01-02), for the next beta: the PoE 2 GUIDE window (`docs/notes/poe2-guide.md`), every system explained; the crafter's guide moved there.
- 0.8.168 beta (2027-01-02): #373 PR 373: YouTube search names its filters, Show all videos, the fitting channel above the videos.
- 0.8.167 beta (2027-01-01): #370 PR 370: player keys work again after a name box was open.
- 0.8.166 beta (2027-01-01): #368 PR 368: a new playlist asks for its name first, right click on a playlist.
- 0.8.165 beta (2026-12-31): #362 PR 362: a sanctified item's tiers are not read from its numbers.
- 0.8.164 beta (2026-12-31): #361 PR 361: crafter reads sanctified items, route from an empty base by the game's rules, Craft it again.
- 0.8.163 beta (2026-12-31): #359 PR 359: GEAR MATH counts by the mod's own tags, unsure tags marked, wear or sell with damage per skill.
- 0.8.162 beta (2026-12-31): #360 PR 360: price check with choice groups, exact lines in TOTALS, real values under quality.
- gc-tv-sync 0.3.0 (2026-12-30): update keys, container locked down, image build pinned (`docs/notes/tv-sync.md`). MN must enter the new Extra Parameters by hand.
- 0.8.161 beta (2026-12-30): #356 PR 356: YouTube subscriptions catch up on channels that did not answer.
- 0.8.160 beta (2026-12-30): #354 PR 354: double click jumps 10 s, a click that closes a menu does not pause.
- 0.8.159 beta (2026-12-30): #352 PR 352: video window playlist menu, click pauses, double click jumps, grab frame, share links.
- 0.8.158 beta (2026-12-30): #350 Shader row: NVIDIA cache size, separate shaders option, badge stays until cleared.
- 0.8.157 beta (2026-12-30): #348 Game start and update hints: findings of the bench.
- 0.8.156 beta (2026-12-30): #346 Press feedback, game start shown, update hints and shader cache.
- 0.8.155 beta (2026-12-29): #344 PoE 2: a clipboard given back by the clipboard manager is not a copy.
- 0.8.154 beta (2026-12-29): #340 Sound log: the game's own PipeWire stream is followed too.
- 0.8.153 beta (2026-12-29): #341 Settings: Start unlocked.
- 0.8.152 beta (2026-12-29): #338 Sound log: what the running game's streams do.
- 0.8.151 beta (2026-12-28): #332 PoE 2: poe.ninja's currency overview asked once, not twice.
- 0.8.150 beta (2026-12-28): #334 PoE 2 price check: No Runeforged chip, base value fields, at-least-N buttons beside the heading.
- 0.8.149 beta (2026-12-28): #334 PoE 2 price check: NEW SEARCH without choosing a base.
- 0.8.148 beta (2026-12-27): #326 PoE 2 price check: mods by source, corruption and other chips, augment sockets, NEW SEARCH in ten areas.
- 0.8.147 beta (2026-12-27): #328 PoE 2 crafter: alloys, Astrid's Creativity, crafted-mod limit, temple guide.
- 0.8.146 beta (2026-12-27): #327 Planner: a long red line under the title wraps.
- 0.8.145 beta (2026-12-27): #324 PoE 2 planner: a tier or a reason at every explicit mod line.
- 0.8.144 beta (2026-12-27): #322 Brave extension back to YouTube links only; planner offers the copied code.
- 0.8.143 beta (2026-12-27): #319 PoE 2 price check: search from nothing finds everything; mod tags in colours.
- 0.8.142 beta (2026-12-27): #320 PoE 2 planner: tiers, ranges and coloured tags at every mod; GEAR MATH overview.
- 0.8.141 beta (2026-12-27): #316 PoE 2 crafter: mod pool by where a mod comes from, costs in ex, div and chaos.
- 0.8.140 beta (2026-12-27): #313 PoE 2 crafter: step text beside the cards, Change a mod.
- 0.8.139 beta (2026-12-27): #311 PoE 2 planner: GEAR MATH (mod tags, Affinities, catalysts).
- 0.8.138 beta (2026-12-27): #310 PoE 2 crafter: every way side by side, then the chosen way as cards.
- 0.8.137 beta (2026-12-26): #308 GAMES and Settings can be moved up again: a panel's height never depends on its place.
- 0.8.136 beta (2026-12-26): #306 PoE 2: Ctrl+C is heard from a game running as a Wayland window.
- 0.8.135 beta (2026-12-25): #300 PoE 2 price check: the missing uniques, data from Exiled Exchange 2 1.0.104.
- 0.8.134 beta (2026-12-25): #303 PoE 2 planner: a point's window keeps off its own point.
- 0.8.133 beta (2026-12-25): #301 PoE 2 planner: only certain verdicts, a point's window as in the game.
- 0.8.132 beta (2026-12-24): #298 PoE 2 price check lists the similar items its estimate comes from.
- 0.8.131 beta (2026-12-24): #295 PoE 2 planner: buffs and points from items judged right, tooltips can be held.
- 0.8.130 beta (2026-12-24): #292 Brave builds: poe.ninja's code field, only the planner's own requests are answered.
- 0.8.129 beta (2026-12-24): #293 A YouTube link plays when it starts Game Companion again.
- 0.8.128 beta (2026-12-24): #290 PoE 2: builds from Brave into the planner; the own character stays fixed.
- 0.8.127 beta (2026-12-24): #287 PoE 2 price check: Sanctified items are marked and left out of the search.
- 0.8.126 beta (2026-12-24): #286 PoE 2 planner: advice on the whole build, pins in the tree, update and rename builds, base values; dropdowns take clicks again.
- 0.8.125 beta (2026-12-23): #284 Price check: the wheel over a number field scrolls the list, values are typed only.
- 0.8.124 beta (2026-12-23): #282 PoE 2 planner rework: tree as in the game, builds compared, STRONGER, CONFIG, window colours.
- 0.8.123 beta (2026-12-23): #280 Ring in every game and on the desktop, game keys per game, Update my character.
- 0.8.122 beta (2026-12-23): #278 PoE 2: price check at a glance, Reference, roadmap, sheets, ring, loot filter helper, builds to follow, class look.
- 0.8.121 beta (2026-12-21): #276 PoE 2 waystones: MUST, SHOULD and keep out per mod, IN SEARCH list.
- 0.8.120 beta (2026-12-21): #274 PoE 2: every price in chaos, exalted and divine with the currencies' pictures, RATES page, pictures in the crafter.
- 0.8.119 beta (2026-12-20): #272 PoE 2 price check: the game's 1.0 bases EE2 lacks (value lines for Elaborate Sandals and 283 more).
- 0.8.118 beta (2026-12-20): #268 PoE 2: rarity chip in the price check, CHOOSE A BASE and FIND THIS BASE TO BUY in the crafter.
- 0.8.117 beta (2026-12-20): #269 PoE 2: waystone checker with stash search text.
- 0.8.116 beta (2026-12-20): #266 PoE 2: wanted mods in the price check (Must / One of), NEW SEARCH from nothing; crafter: choice groups, one more slot, Bloodmarks, GUIDE, skip a step.
- 0.8.115 beta (2026-12-20): #264 PoE 2: item pictures, fetched once and kept on disk.
- 0.8.114 beta (2026-12-20): #262 PoE 2: an unidentified unique asks which one it is.
- 0.8.113 beta (2026-12-19): #259 YouTube: a video that plays without its sound loads again by itself.
- 0.8.112 beta (2026-12-17): #257 PoE 2: a focus change is no copy (the price check opened on Alt+Tab).
- 0.8.111 beta (2026-12-15): #255 YouTube search: a word of eleven letters is searched, not played.
- 0.8.110 beta (2026-12-15): #252 Tray menu: a Games submenu that starts a game.
- 0.8.109 beta (2026-12-15): #250 Launch suggestion "Larger sound buffer" (PULSE_LATENCY_MSEC=60), recommended for Path of Exile 2.
- 0.8.108 beta (2026-12-15): #249 Streams: a video's description with links that open.
- 0.8.107 beta (2026-12-13): #247 PoE 2 planner stage 5: CONFIG tab, weapon sets, an item's text, gem quality, a passive's choice.
- 0.8.106 beta (2026-12-13): #245 PoE 2 planner stage 4: ADVISER tab (a mechanic's map, a skill tried in the build, real limits).
- 0.8.105 beta (2026-12-13): #242 PoE 2 planner stage 3: STRONGER tab (a better tree, supports, gear, trade offers on a click), PoB data from its 1.0 dev commit.
- 0.8.104 beta (2026-12-13): #240 PoE 2 windows close with x while locked, and with Esc; with #241 the crafting helper knows the Abyssal Lords' mods.
- 0.8.103 beta (2026-12-12): #238 PoE 2 planner stage 2b: edit the build in the planner (tree points, level, class, skills and supports, undo); text cursors no longer blink.
- 0.8.102 beta (2026-12-12): #236 PoE 2 build planner stage 2 (own build library, wear a copied item), with PR 235 keeping Legcord on our mic over updates.
- 0.8.101 beta (2026-12-12): #229 PoE 2 build planner stage 1 (Path of Building's own engine), with #232 keeping the crafting helper's "Since your last copy".
- PoE 2 build planner, the gaps closed (branch `claude/project-thread-cdv7u6`, 2026-12-13; MN: "der gesamte planner ... fertig"): tab CONFIG (`PlannerConfig.qml`; PoB's settings that matter for the build: enemy, charges, conditions, skill switches, quest rewards; `config`, `setconfig`, undo part "config"), weapon sets (points of one set in the tree `take { set }`, a skill's set `setgroup`, the held set `weaponset`), a passive's choice (`variant`), an item's text changed or pasted and worn (`itemtext`, `wear { replace }`), gem quality buttons. Test `pob_engine_settings_and_weapon_sets`; demos `planner-config`, `planner-sets`, `planner-itemtext`, `planner-edit`. Not checked: Arch Qt, real KWin, typing into the text field on real KWin. Details in `docs/notes/poe2.md`.
- PoE 2 build planner stage 4 "adviser" (branch `claude/project-thread-cdv7u6`, 2026-12-13; MN: "alles abarbeiten", built without putting it before him first): tab ADVISER (`PlannerAdviser.qml`): a mechanic's map from PoB's data (`mechanics`, `idea`: what makes it, uses it, makes it stronger; each skill's real limits; ties with the build's own mechanics), a skill tried in the build (`tryskill`: supports, damage against the main skill, what of tree and gear carries over, limits in words), `addskill`, and `brief` (the character and the map as text for the clipboard). Notes: docs/notes/poe2.md "stage 4". Next: the gaps of 2b (weapon-set points, gem quality, PoB's config, pasted item text).
- PoE 2 build planner stage 3 "stronger" (branch `claude/project-thread-cdv7u6`, 2026-12-13; MN: "Ja, so bauen", then "alles abarbeiten"): tab STRONGER with one list "do this next": a better tree with the same points (`retree`/`applytree`), the best support per skill (`resupport`/`swapgem`), per slot the mods that bring most (`slotmods`, PoB's own TradeQueryGenerator) and, only on "Find offers", the trade site's listings tried in the build (`plannerOffers` in the price check's kit, `offers`). PoB's data pinned to its dev branch of 2026-12-12 (1.0 gems and items). Notes: docs/notes/poe2.md "stage 3". Next: stage 4 (build adviser), then the gaps of 2b (weapon-set points, gem quality, PoB's config, pasted item text).
- PoE 2 build planner stage 2b "edit in the planner" (branch `claude/project-thread-cdv7u6`, 2026-12-12): tree points by click (attribute points, undo), level, class and ascendancy, new character, duplicate, skills and supports (picker with the fitting supports priced), gem level, take off items, one undo for all. Next: stage 3 (optimiser), put before MN first. Notes: docs/notes/poe2.md "Build planner, stage 2b".
- PoE 2 build planner stage 2 "my character" (branch `claude/project-thread-cdv7u6`, 2026-12-12): the planner stands alone (MN: PoB gets uninstalled, no reading of other programs' folders): own build library in `~/.local/share/game-companion/poe2/builds` (a pasted code is kept there, changes are saved at once), CHARACTER tab (gear with "without it", skills, main skill by click, copied item against the worn one with "Wear"), TREE, BUILDS. Next: editing in the planner (tree points, skills and supports, take off items, new character), so nothing needs PoB any more. Stages 3 (optimiser) and 4 (build adviser) follow: project folder `poe2-planner/plan.md` "Part 2". Notes: docs/notes/poe2.md "Build planner, stage 2".
- PoE 2 build planner stage 1 (branch `claude/project-thread-cdv7u6`, 2026-12-12, draft PR): PoB's own engine in a child process, paste a code, numbers, tree, heatmap, best next points, "fits build" in the crafting helper. Notes: docs/notes/poe2.md "Build planner".
- 0.8.100 beta (2026-12-12): #230 PoE 2 crafting helper stage 2: guided route, essences, omens, desecration, own key Alt+C.
- 0.8.99 beta (2026-12-12): #225 one APPS row per program and channel, with #227 putting back streams WirePlumber moved back.
- 0.8.98 beta (2026-12-12): #224 PoE 2 crafting helper.
- 0.8.95 beta (2026-12-08): #219 radio station search (radio-browser.info).
- 0.8.94 beta (2026-12-06): #216 Brave Origin finds the YouTube hand-off too.
- 0.8.93 beta (2026-12-06): #214 Brave loads the extension from the user's own copy.
- 0.8.92 beta (2026-12-06): #212 YouTube links from Brave play in Game Companion.
- YouTube links from Brave (branch `claude/project-thread-a6smel`, 2026-12-06, draft PR against beta): own Brave extension + native messaging host, replaces LibRedirect and FreeTube. Details: docs/notes/apps.md.
- 0.8.91 beta (2026-12-06): #210 YouTube over IPv4 with fixed players and a lengths file, HDR badges only from playing; #209 tv-sync home check (from main).
- 0.8.90 beta (2026-11-29): #207 Sound: clean up the others' voices in Legcord (rnnoise on CHAT).
- Clean up the others' voices (branch `claude/project-thread-vupfww`, 2026-11-29): rnnoise on the CHAT channel with a Strength, APPS tab; for the next beta. Details: docs/notes/sound.md.
- YouTube without the bot check (branch `claude/project-thread-74xvgc`,
  2026-12-06): IPv4 only, players visionos → android_vr → web_embedded,
  a lengths file asked only for shown tiles, no single-video dates,
  Trending one search at a time. Details: docs/notes/streams.md (top).
- 0.8.89 beta (2026-11-29): #201 TV sync shares the Streams settings too; profiles and an admin page on the sync server; #202 no download or look outlives the app (helpers start through `ending::spawn`, refused once quitting began).
- 0.8.88 beta (2026-11-29): #199 TV sync with the person's own server (off until set up).
- TV sync (branch `claude/project-thread-oq9dhi`, 2026-11-29, not in a beta yet): the `gc-tv-sync` server (crates/tv-sync, Docker for Unraid) and Settings → Streams → Sync; spec shared with the phone app in Xzero3007/Android-Handy-APP-Hub PR #13. Details: docs/notes/tv-sync.md.
- 0.8.87 beta (2026-11-26): #197 Trending: a Beşiktaş part and own searches.
- 0.8.86 beta (2026-11-25): #195 video see-through again under KWin (no HDR surface below 100 %), gold dot on LOOT and SESSION.
- 0.8.85 beta (2026-11-23): #193 YouTube lengths from the videos and streams tabs, LIVE/UPCOMING marks, up to 300 channels a run.
- 0.8.84 beta (2026-11-23): #191 Streams shows the game's tab and preset only while a game runs; a game without its own search looks for its name.
- 0.8.83 beta (2026-11-23): #189 YouTube: views from the feeds, lengths kept and fetched one channel at a time, growing bot-check pause, yt-dlp note in Settings.
- 0.8.82 beta (2026-11-22): #187 YouTube's bot check said plainly; background yt-dlp looks (also the HDR looks) rest for 30 min.
- 0.8.81 beta (2026-11-21): #184 ChatMix notches and right click reset; mouse wheel on every volume, one central volume step; #185 YouTube falls back to players without a TV one before waiting for an ad.
- 0.8.80 beta (2026-11-20): #182 ChatMix: centre mark, readout, double click to the middle; volume bars show what is heard.
- 0.8.79 beta (2026-11-20): #180 HDR badges on video pictures in the YouTube and Jellyfin lists.
- 0.8.78 beta (2026-11-18): #178 HDR video hands its frames to the compositor as buffers of its own (dmabuf, else shm, 10 bit; no egl-wayland).
- 0.8.77 beta (2026-11-18): #176 HDR video draws through its own frame buffer (NVIDIA black picture); Twitch reloads after a fall back; HDR/SDR badge; HDR per source; bar wheel step.
- 0.8.76 beta (2026-11-18): #174 HDR video: fall back when the picture stays black; Settings height.
- 0.8.75 beta (2026-11-18): #172 HDR video on a subsurface of its own.
- 0.8.74 beta (2026-11-18): #170 Video: the mouse wheel changes the volume.
- 0.8.73 beta (2026-11-18): #168 Video player: keys and a pointer that hides in full screen.
- 0.8.78 on MN's RTX 4090: HDR works (dmabuf XB30, 10 bit, picture seen).
- Branch claude/project-thread-188og6 (2026-11-19): HDR badges on video pictures (YouTube looked at once per video with yt-dlp, kept; Jellyfin from MediaStreams). Draft PR, waiting for MN's yes to the plan.
- 0.8.72 beta (2026-11-17): #166 Get Proton: readable title row and build names in the overview.
- 0.8.71 beta (2026-11-17): #164 Get Proton: full names, newest first, notes for every installed version.
- Stable is 0.8.69 (PR #160, MN's yes after own test); beta is 0.8.70
  (Get Proton, #161 via #163), waiting for MN's test.
- The live list of wishes, decisions and bugs is the project folder's
  `game-companion/BACKLOG.md` (kept by the backlog thread); open points
  noted on older steps are in `docs/history.md` ("Open", "Next").
- Working lean since 2026-11-16: draft pull requests build nothing, text
  changes start no build, notes per part in `docs/notes/` (CLAUDE.md).
- Next big topics: making Game Companion public (plan doc in the release
  thread).

## Testing

- Headless KWin 5.27 in the Ubuntu sandbox, with real frames, screenshots
  and injected clicks: /mnt/project-files/game-companion/kwin-test/
  (README: layer-shell-qt 6.0 patched for Qt 6.4). The DPS click bug did
  not show there after a growing live fight (0.7.3 and 0.7.4, locked and
  unlocked). MN plays in borderless fullscreen (always; do not ask again).
- Sandbox: Ubuntu, Qt 6.4, offscreen/xvfb (see CLAUDE.md).
- Real KWin: a separate thread on the environment "internet" (Arch
  mirrors allowed) builds an Arch chroot with KWin 6 and tests there; its
  scripts go to /mnt/project-files/game-companion/arch-test/.
- Before a release: idle CPU 0 ticks (scratchpad cpu.sh pattern: utime +
  stime from /proc/<pid>/stat over 10 s).


## History

Every step so far, with branches, decisions and open points: `docs/history.md`.
