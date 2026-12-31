# Path of Exile 2

Moved word for word from CLAUDE.md (2026-11-16); read it before working on this part.

- PoE 2 price check (MN 2026-11-15, Exiled Exchange 2 rebuilt because
  EE2 was unreliable on KDE Wayland): `tools/poe2-ee2/build.mjs <EE2
  checkout>` makes `qml/poe2/ee2kit.js` (EE2's parser, filters and trade
  code for Qt's ES2016: shims, polyfills, look-behind patch, named groups
  through `__gcMatch`/`__gcExec`, no setInterval) and `data/poe2/` (en, de;
  installed to /usr/share/game-companion/poe2, `GC_POE2_DATA`). Rebuild it
  when EE2 brings a new league's data (last: EE2 1.0.104, 2026-12-25;
  before: 0.16.5, 0.8.96; its stats.ndjson now holds groups
  `{resolve, stats}`, indexed per stat in `shims/indexes.ts` as EE2's
  make-index-files.mjs does; Babel from `GC_BABEL_DIR`, EE2's renderer
  needs `npm install --ignore-scripts`). Leagues, the trade site's
  items/stats and poe.ninja come live, no rebuild for those. `src/poe2.rs`:
  trade requests (one at a time, 429 respected, cookie jar in
  $XDG_RUNTIME_DIR) and the XFixes clipboard watcher on XWayland (the
  person's own Ctrl+C in the game; nothing is sent to the game).
  `qml/poe2/PriceStore.qml` + `PriceWindow.qml`, plugin `poe2.price`, only
  while PoE 2 runs. The kit does **not** run in Qt's JavaScript (Arch's Qt
  6.12 crashed in it, JIT and interpreter; MN 0.8.44, reproduced by QA):
  `src/poe2_kit.rs` runs it in QuickJS (rquickjs) in a child process
  (`/proc/self/exe --poe2-kit`, JSON lines on stdin/stdout,
  PR_SET_PDEATHSIG from the Qt thread, ends when stdin closes or the
  parent goes, `poe2_kit::stop` on quit); `PriceStore.kit(fn, args)` gives
  a promise; if the child dies only the price check starts again
  (`kitGone`). GC_DEMO=price answers inside the child (`DEMO`). The kit is
  still built without array iterators (Babel pass in build.mjs). Tests:
  `cargo test poe2_kit` (an item, a search, EE2's 27 samples in QuickJS).
  Tests: `node tools/poe2-ee2/test/run.js`, the ignored
  `copied_items_are_seen` under xvfb-run with xclip. `GC_DEMO=price[,results|,gloves]`,
  `settings,poe2prefs`, `price,results,listing` (a listing's item shown),
  `price,currency` (the exchange with poe.ninja's price). A click on a
  listing shows its item under the row (`ListedItem.qml`, the kit's
  `item` from EE2's DisplayItem: values, requirements, enchants, runes,
  implicits, mods with tiers, in the trade site's colours; MN, 2026-11-15).
  poe.ninja (`tools/poe2-ee2/ninja.ts`): the exchange's Currency overview
  (`core.rates.exalted` = ex per divine, `lines[].primaryValue` in divines,
  ids = the trade site's currency ids, `items[]` the names; shape from MN's
  copy, Runes of Aldur); each listing's `norm` (in ex, from one divine up in
  div), a currency item's `ninja` (div, ex, 7-day change) in the view and
  the result. Layout like the game (MN, 2026-11-15): with the
  advanced copy (Ctrl+C with Alt held) the kit's `view().mods` (from the
  item text's `{ … }` headers, matched to EE2's mods by name and tier)
  make the groups IMPLICIT · ENCHANT · RUNES, PREFIXES, SUFFIXES (each
  line with the tier's range in brackets, its tier, the stat line that
  searches for it, or "in the totals"/"in the item's values"); without it
  EE2's stat lines in VALUES, LINES, TOTALS. Min/max per line
  (`RangeField`, typed only; the wheel over it scrolls the list, MN
  2026-12-23: it changed the price by accident). EE2's settings in `PriceSettings.qml`
  (window ⚙ and Settings → Plugins → PoE 2), kept in settings.poe2,
  handed to the kit by `setPrefs`. The league is chosen there too (its
  list asked only while PoE 2 runs and the settings show; QA, 0.8.65; MN,
  0.8.55: the window's dropdown opened under the chips). A saved league
  the site no longer lists (it ended) becomes the list's third entry, else
  its first, as EE2's load() does, and is saved (0.8.97, QA after 1.0).
  `setStat`'s
  bound "keep" leaves it as it is (QML's `undefined` arrives as null
  through JSON and cleared the other bound). `tradeLink` adds
  `disabled: false` to every filter group (the site showed Equipment
  Filters unticked). Dropdowns at a panel's end open past its surface:
  use a list that opens in place (the session's "Add currency"). The clipboard watcher connects again by
  itself when XWayland's connection ends; `Poe2.watchError` shows in the
  window (0.8.44, MN: Ctrl+C did nothing). EE2's leagues come unencoded
  ("Runes of Aldur"): `encode_address` before `allowed`.
  A focus change is no copy (MN 2026-12-17: the price check opened on
  every Alt+Tab into the game): when an X window gets focus and a Wayland
  client (Klipper too) holds the clipboard, KWin's XWayland bridge takes
  the X CLIPBOARD with the same text, which XFixes reports like a copy.
  `hear_clipboard` skips an owner that belongs to the window manager's X
  client (`_NET_SUPPORTING_WM_CHECK`'s window, same id base:
  `same_client`); a copy in the game is owned by Wine's own client. Test:
  `xvfb-run cargo test --no-default-features focus_is_no_copy -- --ignored`
  (not yet seen on real KWin).
  The game as a native Wayland window (MN 2026-12-26: Ctrl+C did nothing
  with `PROTON_ENABLE_WAYLAND=1`): its copies never reach the XWayland
  watcher. `src/clip_wayland.rs` hears them through the desktop's data
  control (ext, else wlr), log line "copy seen (Wayland)". It reads nothing
  while the game shows an X window (`game_in_xwayland`: title "Path of
  Exile 2", not Steam's own) and the text the clipboard held at the start is
  no copy; `first_heard` drops a copy the other watcher has just heard.
  Test in a real desktop: `wayland_copies_are_seen` (ignored), run inside
  `XWAYLAND_NO_GLAMOR=1 dbus-run-session kwin_wayland --virtual --xwayland
  --exit-with-session "<test binary> wayland_copies --ignored"` with
  wl-clipboard (Ubuntu's KWin 5.27: copy the binary to another folder under
  the same name when its capability stops it) or headless sway; both passed.
  Quitting the game is no copy (MN 2026-12-29: a search, once another
  window, opened when the game was quit): the game owned the clipboard, it
  closes, the clipboard is empty, and KDE's Klipper ("Prevent empty
  clipboard", default on) gives back its last entry, the item copied last.
  The game is still "running" for up to 3 s (poll, Proton's shutdown), so
  the watcher read it as a copy. Klipper marks that offer with
  `application/x-kde-onlyReplaceEmpty` (plasma-workspace
  klipper/systemclipboard.cpp; KWin's seat.cpp checks it too):
  `clip_wayland::REFILL`, skipped, log "clipboard given back by the
  clipboard manager". Test: `refill_is_not_heard` (ignored) in headless
  sway 1.9 (`WLR_BACKENDS=headless WLR_RENDERER=pixman sway -c conf` with
  `exec <test binary> refill_is_not_heard --ignored`); fails without the fix.
  Unidentified uniques (MN 2026-12-20): the game's text names only the
  base ("Diamond"), which several uniques share. As EE2's
  UnidentifiedResolver does, `check` collects the uniques of that base
  (`uniquesOf`, variants once); one is taken at once, several come as the
  view's `choices` (tiles "WHICH ONE IS IT?" over the filters, two in a row), no
  search at once until `identify(refName)` names it (`chosen`), then it is
  searched by name, base and "Unidentified". `GC_DEMO=price,unid[,chosen]`.
  Newer uniques than the data (MN 2026-12-25: Pale Sovereign's Demand was
  not among the Diamonds): `uniquesOf` adds the trade site's own uniques of
  that base (`tradeUniques`, filled from data/items, which is loaded
  anyway), without a picture. `tools/poe2-ee2/uniques.json` names the 16
  uniques EE2 1.0.104 lacks or lists without a name (nameless records are
  dropped by build.mjs). EE2's own "not" lines (a crossbow search leaves
  out the Trarthan Cannon) are kept out of the window and the estimate
  (`nots`) and put into each request. 1.0's waystone text starts its values
  with "Monster Level", which 0.16.5 did not read (no tier, no values).
  Item pictures (MN 2026-12-20, "lokal abgelegt wie in aion2"): the kit's
  view, its `choices` and a listing's `item` carry `icon`, the game's
  picture address (EE2's items.ndjson has 2157 different ones; the trade
  site's listings name theirs). `Poe2.icon(url)` gives the kept file's URL
  or "" and fetches it once on a thread (`poe2::fetch_icon`: curl, PNG up
  to 1 MB, one at a time, asked again after 10 minutes if it did not
  come; `GC_NO_ICON_DOWNLOADS=1` fetches none), `iconReady` raises
  `PriceStore.iconsRevision`. Kept as `<hash>-<Name>.png` in
  ~/.cache/game-companion/poe2/icons (`icon_name` checks the address:
  host, three plain parts, `.png`, %20 only). `ItemPicture.qml` takes no
  room until its picture is there. Settings → PoE 2 "Item pictures" shows
  count and size and removes them. The sandbox cannot reach the host: for
  screenshots put PNGs under those names into the cache folder. Not yet
  shown: pictures in the crafting helper and the planner.
  Wanted mods (MN 2026-12-20; plan in the project folder
  poe2-search/plan.md): "+ Add a mod this base can have" opens
  `ModPicker.qml`, the base's pool from the crafting data
  (`PriceStore.possible` = craftkit's `pool(data, view.base, ilvl,
  { blood: true })`: the pool, essence-only mods, the Abyssal Lords' and
  the Bloodmarks; neither the game nor the trade site narrows mods down
  to a base). A row adds its mod as a must-have (group WANTED) or into "AT
  LEAST N OF THESE" (`PriceStore.want` → the kit's `addStat` with the
  trade site's stat number from PoB's `tradeHashes`, `h` in craft.json;
  kind "desecrated" for a lord's mod; `removeStat`, `setAny`,
  `setAnyMin`). The kit's `request()` takes the "any" mods out of EE2's
  "and" group into a trade group of type "count" (min N). A mod of two
  lines adds both stats as must-haves, only its first as a choice. The
  start value is the lowest of the tier two under the best the item level
  reaches (`ModPicker.startTier`, `craftkit.searchLine`). craft.json now
  also holds the jewels' pool (ModJewel.lua), `blood`, `corrupted` and
  `sockets` (tools/poe2-craft/build.py). `GC_DEMO=price,gloves,want`
  (`,pick` the list open, `,tall` a tall window for screenshots). Not yet
  checked against the real trade site: that Bloodmarks are "explicit"
  there. Uniques get no list.
  PoE 2 session tracker (MN 2026-11-15, plugin `poe2.session`; no network):
  `src/poe2_log.rs` reads the game's own `logs/Client.txt` while PoE 2
  runs (from its end; only area, level-up, own death and AFK lines, never
  chat or whispers), `Poe2Log.heard`; rules in `qml/poe2/sessionkit.js`
  (`node tools/poe2-session-test.js`), `SessionStore.qml`,
  `SessionPanel.qml`, `SessionWindow.qml`; new session after 30 min / 1 h
  of pause or at midnight. `GC_DEMO=session`. Details: docs/HANDOFF.md.
  Loot by hand (part 2): currency with − / + or a copied stack and items
  by the price check's "+ Session", worth from poe.ninja's exchange
  overview (`SessionStore.needRates`, only while the session holds loot,
  30 min; the price check's "poe.ninja prices" switch). PoE 2 has no stash
  API (GGG: PoE 1 only); never read the game's memory.
  PoE 2 crafting helper (MN 2026-12-12, plugin `poe2.craft`; plan and
  designs in the project folder: poe2-craft-plan.md, mockups/poe2-craft/
  craft.png and guide.png). MN after the first beta: a list of currencies
  is no helper, "it must help and make crafting easier", with essences,
  desecration, omens, and its own key. So: a copy (Ctrl+Alt+C, the
  person's own key) opens only the price check; the Craft key (shortcut
  `poe2-craft`, Alt+C, KDE's shortcuts) or the bar button CRAFT brings the
  last copy (`CraftStore.lastCopy`, memory only; the watcher runs for the
  plugin too, `PriceStore.alsoWatch`) into the window and closes the price
  check. Data: `tools/poe2-craft/build.py <PoB-PoE2 checkout> "<label>"`
  makes `data/poe2/craft.json` from PoB's `src/Data/ModItem.lua`,
  `Bases/*.lua` and `Essence.lua` (`essences`: name, `r` 1 = works on a
  Rare (Perfect and the corrupted ones: removes a random mod, then adds
  its own), `m` class → mod id; `essenceMods`: essence mods no pool
  holds) and `ModVeiled.lua` (`desecrated`: the Abyssal Lords' mods, the
  ones tagged ulaman_mod, amanamu_mod, kurgal_mod; `d` names the lord);
  rerun for a new league. The checkout was PoB's `dev` branch (76a451c,
  2026-12-12): release v0.25.0 (master, what tools/pob2/fetch.sh pins for
  the planner) still had the item data from before the game's 1.0 (other
  life ranges, 48 old base names; EE2 0.16.5's items know the dev names,
  none of the old ones). Check that again before building from a tag. PoB's PoE 2 weights are only 0/1 (GGG
  does not publish them): every tier that can roll counts the same, the
  window says chances and costs are estimates. Rules in
  `qml/poe2/craftkit.js` (`node tools/poe2-craft-test.js`): parse the
  advanced copy (English), pool per base (first weight key the base has
  decides; essence-only groups `only`, never rolled), match the item's
  mods by line shape, then bracket range, tier, affix; T1 = highest
  level. Group key "p:"/"s:" + PoB's `group`. Mods on the item are red and
  locked (MN); wants per base in settings.poe2 `craft`. `route()` gives
  the verdict on the start (good, ok, poor, bad: item level too low for a
  wanted tier, mods in the way, capped tiers; a better base named) and the
  steps, one NOW: Magic (transmutation), second mod (augmentation), Rare
  (an essence with a wanted mod, else regal), remove what is in the way
  (annulment with the side's omen; a Perfect essence as the other way),
  fill (exalted with Sinistral = prefix / Dextral = suffix omen; Greater
  35, Perfect 50 picked by price per hit), the last missing mod by a bone
  (Gnawed up to item level 64, Preserved, Ancient = mod level 40+; rib
  armour, jawbone weapons, collarbone jewellery; Necromancy omens; 1 of 3:
  1-(1-p)^3), finish. The Abyssal Lords' mods are rows of their own (key
  "p:"/"s:" + group + "@" + lord, `lord`, `only`: no orb rolls them, item
  level 65): the route gets them by the bone at the end, with the lord's
  omen (Sovereign = Ulaman, Liege = Amanamu, Blackblooded = Kurgal;
  weapons and jewellery only, so not with a rib) and the chance 1 in that
  lord's mods on the side; one desecrated mod per item, so an old one
  goes first (Omen of Light + annulment). A desecrated mod on the item
  ("{ Desecrated Prefix Modifier" or a line ending "(desecrated)") is
  matched to the lords' rows first. `pool()` orders by hand: Qt's sort()
  is not stable and mixed the rows.
  Costs with average rolls (a miss is annulled again). `changes()` says
  what the last copy did (`CraftStore.read` leaves the same copy read
  again alone, else a key pressed twice wiped it; QA saw two reads per
  Alt+C on 0.8.100). Prices: the session store's currency rates plus
  `CraftStore.needExtra` (poe.ninja exchange overview types Essences,
  Ritual = omens, Abyss = bones; poe.ninja is not reachable from the
  sandbox, the names are the ones DanielATaborda/PO2API's README lists for
  this endpoint: Currency, Fragments, Abyss, UncutGems,
  LineageSupportGems, Essences, SoulCores, Idols, Runes, Ritual,
  Expedition, Delirium, Breach, Verisium; a failing one only leaves its
  prices out, is logged and asked again after 4 minutes). A copy in
  another language says so (`other_language`): the mod data is English. `CraftStore.fits` (the build planner):
  { group key: { score 0..1, why } } shows "FITS BUILD".
  `GC_DEMO=craft` (`craft,step`: copied again after a hit; `craft,lord`:
  an amulet that wants a mod of Ulaman).
  Path of Building is the third app (`pob`, `AppDef.args` "poe2",
  `AppDef.game` "poe2"; bar button while PoE 2 or PoB runs).
  Qt's JavaScript runs without its JIT (`main.rs` sets
  `QV4_FORCE_INTERPRETER=1`, `GC_JIT=1` keeps it): Arch's Qt 6.12 JIT
  crashed in the kit every run (QA 2026-11-15), Qt 6.12.0 from PySide did
  not; the interpreter cost no more CPU in the demos. Run Qt 6.12 in the
  sandbox from a PySide6-Essentials venv (`LD_LIBRARY_PATH`,
  `QT_PLUGIN_PATH`, `QML_IMPORT_PATH` to its `Qt/` folders): the app built
  on 6.4 runs on it.

## Build planner (stage 1; MN, 2026-12-12)

Plan and stages: project folder `poe2-planner/plan.md`. Like SolvedExile:
Path of Building Community (PoE 2)'s own engine computes every number,
Game Companion only draws.

- `src/pob_engine.rs`: `/proc/self/exe --pob-engine`, a child with its own
  LuaJIT (mlua, vendored; PoB writes `x += 1`, which old LuaJIT such as
  Ubuntu's 2.1.1703 refuses), JSON lines like the price check's kit,
  PR_SET_PDEATHSIG from the Qt thread, ends when stdin closes;
  `pob_engine::stop` when nothing needs it and on quit. About 340 MB while
  it runs, 0 % CPU idle, 4 to 6 s to start (debug build).
- `src/pob_engine.lua`: PoB's HeadlessWrapper done our way: its print goes
  to the log, lua-utf8 is `string`, no lcurl, every io write refused,
  os.execute/io.popen gone, relative paths read from PoB's src (the
  process's current folder stays), `arg = {}` (Main.lua reads it), `#`
  first lines skipped. Calls: hello, load (code or XML), summary, code,
  tree (nodes with group centre and orbit, links), power (PoB's own
  PowerBuilder/PathPowerBuilder; `depth` 10 or 0 = whole tree; FullDPS
  falls back to CombinedDPS), node (path or dependants added/removed via
  the misc calculator), fit (crafting: `new("Item"):Item(text)` plus one
  mod at the middle of its range, `repSlotName`/`repItem`; slot from the
  item class).
- PoB's data: `tools/pob2/fetch.sh` (pinned tag and commit, sparse
  blob-less clone of github.com: Lua, src/Data, every TreeData/*/tree.lua;
  no images) into target/pob2; the package installs it to
  /usr/share/game-companion/pob2 (`GC_POB_DATA` overrides). A new PoB
  release: change TAG/COMMIT, `cargo test pob_engine`.
- Test build: tests/pob2-build.txt (made by tests/pob2-build.lua and .py).
- QML: `PlannerStore.qml` (engine calls, the kept build in settings.poe2.planner,
  "fits build" for the crafting helper: open groups' best reachable tier,
  score = DPS gain + EHP gain relative to the build, against the best
  group, shown from 5 %), `PlannerWindow.qml`, `PassiveTree.qml` (Canvas,
  paints only on change; a drag moves the picture, it is drawn again on
  release). Plugin `poe2.planner`, bar button PLAN while PoE 2 runs.
  `GC_DEMO=planner` (the test build), `craft,plannerfit` (the crafting
  helper with FITS BUILD).

## Build planner, stage 2: my character (MN, 2026-12-12)

MN: "ich muss in erster linie meinen charakter sehen". Then (2026-12-12,
21:47 UTC, firm): "du baust doch eine version von pob nach. ich will pob
deinstallieren ... die app soll aber nicht auf andere ordner zugreifen".
So the planner stands alone: PoB's engine and data come packaged
(`/usr/share/game-companion/pob2`), builds live in Game Companion's own
folder, and nothing of Path of Building's (its data, its saved builds) is
read from the person's disk. A first version of this stage listed Rusty
Path of Building's `Builds` folder; that was taken out before it shipped.
Loading straight from the account needs an own GGG registration (GGG
decides; mail to oauth@grindinggear.com, sent by MN; a new connection, to
be put before MN first). Plan: project folder `poe2-planner/plan.md`
"Part 2" (editing, stage 3 optimiser, stage 4 build adviser).

- The planner's builds: `pob_engine::builds_dir` =
  `$XDG_DATA_HOME/game-companion/poe2/builds` (`~/.local/share/...`;
  `$GC_POB_BUILDS` for checks and demos), one PoB XML per build, so a
  build stays readable by any Path of Building. `list_builds` (walks 4
  folders deep, 300 builds at most, reads each file's first 4 KB for
  class, ascendancy and level; newest first), `read_build` (the name from
  the list; canonical path must stay inside the folder; 8 MB at most),
  `save_build` (name through `build_name`: no path signs, no leading dots,
  80 characters; a free name "Name (2)" unless it replaces; a build in a
  folder made by hand is saved back there; written as `.<name>.part` and
  renamed), `delete_build` (inside the folder only).
  All run in the engine's child (`gc_builds`, `gc_read_build`,
  `gc_save_build`, `gc_delete_build`), so no file is touched on the UI
  thread.
- A build comes in once as a pasted code (BUILDS, "Add a build from a
  code", with an optional name): `load { code }`, then `save { name }`
  (PoB's `build:SaveDB("code")` gives the XML) and settings.poe2.planner
  becomes `{ file }`. A `{ code }` kept by 0.8.101 is taken into the
  folder the same way at the first start. Every change made in the
  planner (`changed`: main skill, a worn item) is saved over the open
  build at once (`save { name, replace }`); demos save nothing.
- `wear { slot, item }`: the copied item's text through PoB's
  `new("Item")`, allowed only where `compare` showed it (a shown slot
  `IsItemValidForSlot` allows, a jewel socket only when taken), then
  `AddItem`, `SetSelItemId`, `PopulateSlots`.
- Engine calls: `builds`; `load { file }`; `items` (PoB's `orderedSlots`:
  slots that hold something, the ten main ones also when empty, jewel
  sockets only when taken; `slot.shown` tells the other weapon sets and
  the third ring slot; lines through `itemLib.applyRange`, colour codes
  out; a line with `modLine.extra` is one PoB could not read:
  `uncounted`; "without it" = misc calculator with `repSlotName` and no
  `repItem`; flasks and charms only say whether PoB has them switched
  on); `skills` (each group's gems, `gemData == nil` = PoB does not know
  the gem; each group's damage through the calculator's
  `{ mainSocketGroup = i }`, `CalcsTab:GetMiscCalculator` is cached per
  output so changing `build.mainSocketGroup` and asking again gives the
  old numbers); `main { group }` (sets `build.mainSocketGroup`, in the
  planner only); `compare { item }` (every shown slot
  `IsItemValidForSlot` allows, each with the worn piece's name and the
  change; PoB reads the game's copy text, the advanced one too).
- `PlannerStore.qml`: `tab` (character, tree, builds), `kept` is
  `{ file }` in settings.poe2.planner (`source` = the open build's name);
  `load(code, name)`, `loadFile`, `saveNow`, `remove` (the open build
  closes), `wear(slot)`; the tree's shape and the heatmap are asked only
  when TREE shows; `changes(delta)` makes the short gain and loss texts
  (DPS and EHP in percent of the build). The clipboard watcher also runs
  while the planner shows and PoE 2 runs (`alsoWatch`).
- Test character: tests/pob2-builds/Stormweaver test.xml, made by
  tests/pob2-character.lua (a gem PoB does not know is in it on purpose).
  `GC_DEMO=planner` loads it (the child gets `GC_POB_BUILDS`),
  `planner-tree`, `planner-builds`, `planner-copy`, `planner-wear`.
- PoB is pinned to its release v0.27.0 (commit fe64d19,
  `tools/pob2/fetch.sh`; before 2026-12-23 a dev commit, because v0.25.0
  lacked the 1.0 gems and items). In it Shadowstep is a unique's skill
  (Nightwalker), not a gem. A gem PoB does not know shows red
  and counts nothing. With PoB uninstalled, newer game data reaches the
  person only with a Game Companion release; fetching it in the app would
  be a new connection (MN's yes first).
- Editing (tree points, class, level, skills and supports, taking items
  off, a new character): stage 2b below.

## Build planner, stage 2b: edit in the planner (MN, 2026-12-12)

So that nothing needs Path of Building any more ("ich will pob
deinstallieren"). Everything goes through PoB's own functions, the way its
own windows do it.

- Tree: `take { id, attribute }` (PoB's `spec:AllocNode` with the node's
  path, `DeallocNode` with what depends on it; `allocMode` 0 unless a
  set is asked for, see "settings, weapon sets, item text" below; `attribute` sets
  `spec.attributeIndex` for the attribute points on the way; a click that
  changes nothing is an error), `attribute { id, attribute }`
  (`SwitchAttributeNode` + `BuildAllDependsAndPaths`), `level`, `classes`
  (with `connected` = `IsClassConnected`), `class { class, ascendancy }`
  (`SelectClass` gives back what the new class cannot reach),
  `new { class, ascendancy, level }` (`main:SetMode("BUILD", false, "")`).
  `node` also tells `path` (the points a click would take or give back)
  and `reach`. The summary has `points` (main tree), `ascPoints`,
  `setPoints` (weapon sets: the fullest set), `allowed` (level - 1 + the
  quest points of PoB's act table up to that level + ExtraPoints), `attrs`
  (id: attribute of each taken attribute point), `undo`, `redo`.
- Skills: `gems { text, support, group, price, most }` (not from items or
  the tree; for a group only the supports
  `calcLib.canGrantedEffectSupportActiveSkill` allows for one of
  `group.displaySkillList`; `price`: each put into the group's gem list
  for one calculation with `{ mainSocketGroup = group }`, sorted by the
  gain in CombinedDPS: 221 supports for Arc in 0.6 s; `used` tells where a
  support sits already, a support goes once on a character in PoE 2, said
  but not forbidden), `addgem { group?, gem }` (the gem's id in
  `data.gems`; level through `ProcessGemLevel`: what the character's level
  allows), `dropgem` (the group goes with its last gem), `setgem { level,
  quality, on }`, `dropgroup`; groups an item or the tree grants cannot be
  changed. Items: `unwear { slot }`.
- Undo: PoB keeps an undo list for each of the tree, the skills and the
  items; the glue notes the order (`history`, `future`, `did(part)`), so
  `undo { redo }` goes back through all of them. At `load` all three lists
  are reset: PoB notes the items' first state before the tree is read, and
  an undo to it would take the jewels out of their sockets.
- QML: `edited(b)` is the one place after any change (saved at once,
  `details()` only while CHARACTER shows, else `detailsStale`; the heatmap
  700 ms later through `heatLater`, so clicks in a row are not held up by
  it; the copied item compared again; the picker's list asked again).
  `PassiveTree.qml`: `picked`, `switched` (right click), `preview` (rings:
  white = would be taken, red = given back), `attrs` (attribute points in
  red, green, blue), `fitKey` (the view is fitted once per build and
  class, a click leaves the picture where it is). `PlannerWindow.qml`:
  `editing` (take off, gem buttons, "Add a support", "Add a skill"), the
  picker takes the gear's place while open, Undo and Redo in the header,
  `ClassPick`, `Field`, `MiniButton`.
- Memory: `power` and `load` end with a full `collectgarbage()`; without
  it Lua's heap swung between 230 and 600 MB over a few tree changes,
  with it it stays near 130 MB (engine RSS with the tree open 650 to
  420 MB). `mem { collect }` tells the heap for checks.
- Demos: `planner-take` (Eldritch Battery, four points), `planner-pick`,
  `planner-new`. Test: `pob_engine_edits_the_build`; it and
  `pob_engine_shows_the_character` take `ONE_FOLDER`, the tests' builds
  folder is one for the whole process.
- What was "not yet" here until 2026-12-13 (weapon-set points, the choice
  of a multiple-choice passive, gem quality, an item's text, config) is in
  "Build planner: settings, weapon sets, item text" below.

## Build planner, stage 3: stronger (MN, 2026-12-13, "Ja, so bauen")

"Der rechner muss durchrechnen wie ich am stärksten werde, welche items
ich brauche": the tab STRONGER (`PlannerStronger.qml`), one button, one
list "DO THIS NEXT". Goal `damage` (FullDPS, else CombinedDPS), `defence`
(PoB's TotalEHP) or `both`; a change's `worth` is the gain in percent of
what the build has (for both: the mean of the two).

- `retree { goal, points, attribute }`: a better tree with the same
  points, greedy, each move computed by PoB. Per round: the ends that
  could go (an allocated point whose `depends` are at most three plain
  points; no ascendancy, weapon-set or jewel-holding points) and the
  points near the tree (`path` up to four) are priced with the misc
  calculator (`removeNodes`/`addNodes`); the ten best additions are tried
  with the six cheapest ends for real, and the best move is made on the
  spec itself (`DeallocNode`, `allocate`), so paths are PoB's own for the
  next round. Free points are spent first and cost nothing of `points`
  (how many may be given back). A move must not break what the gear and
  gems need (Str/Dex/Int against ReqStr/..., unreserved mana, spirit and
  life, movement speed), and the side the goal does not look at may drop
  by a fiftieth at most (`tooDear`). At the end the spec is put back
  (`CreateUndoState`/`RestoreUndoState`): the result is a proposal
  (`steps`, `alloc`, `delta`, `worth`). `applytree` makes it the tree (one
  undo step) while the tree is still the one it was worked out for.
  Speed: a point's worth is kept between rounds while its path is the
  same, the thirty best are priced anew each round and all every fourth
  (13 s instead of 23 for the test build's 31 free points and 10 moves).
  Memory: a full collection every 200 calculations (`tidy`), else the
  engine grew from 300 to 700 MB.
- `resupport`: per skill that deals damage (the main one first, then by
  damage): what each support there brings (taken out for one
  calculation), every fitting support the character does not use yet and
  its level allows put in, and the best ordinary one as `idea` (`room`:
  fewer than five supports; `swap`: in place of the weakest, tried for
  real; `rare`: a better lineage support, named beside it). A support
  proposed for one skill is not proposed for the next. `swapgem { group,
  gem, index }` puts it in (index 0: added).
- `slotmods { slot, goal, status, maxPrice, currency }`: PoB's own
  `TradeQueryGenerator` run headless (its mod list for the trade site is
  packaged: Data/QueryMods.lua; `StartQuery`, then `OnFrame` until its
  coroutine ends; its console notes silenced): each mod the slot's item
  kind can roll, at a middle roll on an empty item, sorted by PoB's
  weighted gain; `mods` (text with the value, `worth`), `ideal` (the four
  best different explicit mods on the worn base against the worn piece)
  and `query` (PoB's weighted search as the trade site takes it: category,
  non-unique, level, status, the weights, best sum first).
- `offers { slot, goal, bodies }`: the trade site's fetch answers read by
  PoB's own `TradeQueryRequests:FetchResultBlock` (its queued call is
  answered with what the app fetched; PoB itself has no network here),
  each item tried in the slot: `delta`, `worth`, the PoB text for `wear`.
- The search itself goes through the price check's kit, so both share
  one set of rate limits: `plannerOffers(query, league, count)` in
  `tools/poe2-ee2/entry.ts` (search; once more without the lowest sum when
  nothing reaches it; up to 20 listings fetched in tens; each price in
  divine orbs from poe.ninja's table where known; the search's page for
  "Trade site ↗"). A second search while the limits are used up is
  refused ("Retry after N seconds"). Only "Find offers" on a slot sends
  anything (CLAUDE.md, hard rules).
- Rebuilding the kit: an EE2 0.16.5 checkout at `../work/ee2` (relative
  to the repo) gives `qml/poe2/ee2kit.js` byte for byte (another place
  only changes path comments); checked before `plannerOffers` was added.
- QML: `PlannerStore.workOut()` runs retree, resupport and slotmods for
  the ten worn slots one after the other (`plan`, `planBusy`, `planStep`);
  a change of the build marks the plan `planStale` (the take-over buttons
  go dim until it is worked out again); `findOffers(slot)`, `offers`,
  `wearOffer` ("Try it on": the piece is worn in the planner, undo takes
  it off; nothing is bought). `GC_DEMO=planner-stronger` works it out for
  the test character, `planner-offers` also asks the helmet's offers (the
  kit answers with made-up listings: `DEMO_OFFERS` in `src/poe2_kit.rs`).
- Tests: `pob_engine_gets_stronger` (23 s), `planner_offers_in_quickjs`
  (5 s: it waits for the search limit once).

## Build planner, stage 4: the adviser (MN, 2026-12-12 20:37 UTC; built 2026-12-13)

MN: "ich will dass der build planner mir hilft beim planen eines
ungewöhnlichen builds ... die möglichkeiten aufzeigen, die grenzen nennen
und damit sind nicht grenzen genannt wie 'skill x y sind aber in der
ascendency der neuen klassen' ... es sollen synergien erkannt werden".
He plays a Stormweaver, wants the Shadow's Shade and Stealth mechanics and
uses the new traps. The tab ADVISER (`PlannerAdviser.qml`):

- The map is made from PoB's data at run time (nothing is kept in the
  repo, so it follows the data pin): `MECHANICS` in `pob_engine.lua` only
  names 32 mechanics with their words and, where PoB's `SkillType` has
  them, the flags that say a skill makes it (CreatesShades, GrantsStealth,
  ThrowsTrap, GeneratesRemnants, GeneratesInfusion, ...), uses it up
  (ConsumesInfusion, SkillConsumesShock, ...) or goes with it
  (DoesNotBreakStealth). Any other word works too (`idea { word }`).
- A thing's role (`makes`, `uses`, `scales`, `with`, `also`): the flags
  first; else the wording of the game's own line (`roleOf`): the verb
  nearest before the word in its clause ("while in Stealth" uses, "enter
  Stealth" makes), a modifier ("15% increased Shade duration", "+1 to
  Shade Limit") scales, then a using verb after it. It is a sorting aid,
  not a truth: the line itself is always shown. A support is `makes` only
  when its line says so outside "Supports Skills which ..."; passives
  that only name the word count as `scales`.
- Texts: a gem's description by sentence and its stat lines from PoB's
  `describeStats` at the level the character could use (`gemLines`);
  passives' `sd`; uniques from `data.uniques` (not `generated`, variant
  and source lines dropped). Skills only a passive grants ("Grants Skill:
  X") show with that passive.
- Real limits (`gemLimits`): the weapon a skill asks for against what is
  held in both sets ("Your second weapon set is free for one"), the
  highest gem level the character's level allows against the highest its
  attributes carry (`calcLib.getGemStatRequirement`), Spirit. Never the
  class: passives of other ascendancies and of tree parts with no way to
  them (`foreign`) are hidden and only counted ("Other ascendancies: n").
- Ties (`ties`, "TIES IN WITH YOUR BUILD"): an entry whose lines also name
  another listed mechanic the character already makes, uses or has
  passives for ("Collect all Remnants in your Presence when Stealth
  breaks" with a build whose Orb of Storms makes Remnants).
- `idea` prices each usable skill as the main skill of the build as it
  is, without supports (one calculation each; `quick`: no Full DPS
  roll-up, no EHP). `tryskill` puts one in as a group of its own for the
  call (`withSkill`; nothing of the build changes): up to five supports
  the character has free, greedy, each tried in PoB (lineage supports
  left out); damage against the main skill's; `carry`: what the skill and
  the main skill each lose without the tree and without each worn piece;
  `helps`: taken notables that carry it; `nodes`: the mechanic's passives
  within 12 points priced with their way; `why`: the limits in words (an
  attack hits with the weapon's damage: a wand has none and PoB counts
  bare hands; attack against spell; other damage kind; attributes;
  cooldown; mana). `full`: the number at the level the character's level
  allows, were the attributes there.
- Honest marks: `computed` is false where PoB has no damage for a skill
  (Shadowstep): "Path of Building computes no damage for this skill". On
  2026-12-13 PoB's dev data has the traps as plain attacks: no "Trap
  Damage" passive changes their number, and the tab says so ("None of the
  n nearest passives ... changes this skill's number").
- `addskill` puts a tried skill in with its supports (one undo step);
  `brief` gives the character and the open map as plain text ("Copy as
  text": clipboard only, nothing is sent).
- QML: `PlannerStore.mechanics`, `idea`, `trials` (by gem), `askIdea`,
  `trySkill`, `putIn`, `copyBrief`; a change of the build asks the list
  and the open map anew when the tab shows. Demos: `planner-adviser`
  (Shades), `planner-ties` (Stealth), `planner-try` (Infusions, Snap
  tried). Test: `pob_engine_advises` (10 s).
- Speed on the test character: `mechanics` 0.7 s the first time (it
  reads every gem's text once), `idea` 0.4 s, `tryskill` about 1.3 s; the
  engine's peak stays near 320 MB.

## Build planner: settings, weapon sets, item text (2026-12-13)

The last things Path of Building was still needed for (MN, 2026-12-13:
"wenn ich zurück komme will ich das der gesamte planner ... fertig ist").

- CONFIG tab (`PlannerConfig.qml`): `config` lists PoB's own settings
  (`require("Modules.ConfigOptions")`, the list its Config tab is built
  from) that `build.configTab.varControls[var]:IsShown()` shows for this
  build (81 of 576 for the test character), by PoB's sections; each
  `{ var, kind: check | number | list, label, group (a skill's heading,
  "Arc"), tip, value, usual (PoB's placeholder for an empty number),
  choices, changed }`. A label-only entry of the list (a skill's heading)
  has no var: its control is the section's `varControlList` entry at the
  same place. A quest reward's label gets who gives it, its `note` what it
  gives. `setconfig { var, value }` (a list's value is the choice's place)
  or `{ reset, section }` writes `configSets[activeConfigSetId].input`,
  then `UpdateControls()`, `BuildModList()`, and is the undo part "config"
  (`build.configTab` has PoB's undo; `new` resets it). The reply is the
  summary with `config` in it. PoB's `text` settings (Custom Modifiers)
  are left out. The settings are saved with the build (PoB's XML).
- Weapon sets. `summary.sets { count, active, used [I, II, III], allowed,
  nodes { id: set } }`; `points` now counts a weapon set point as PoB
  does (points of no set + the fullest set). `take { id, set }` sets
  `spec.allocMode` for the click: PoB's rules, a keystone or jewel socket
  counts for the whole character (refused with a set, and with a way over
  set points: `treeTab.viewer:IsConnectedToWeaponSetNodes`), an ascendancy
  point always. `node { id, set }` prices a point as that set's (the way
  from `GetEffectiveAllocationPath` under that mode, `allocMode` set on
  its nodes for the one calculation and taken back). `setgroup { group,
  set }` says which set a skill is used in (`group.set1..3`; refused for a
  weapon's own skill, a `forcedBoth` one, or where
  `IsSocketGroupWeaponSetValid` says no); `skills` tells `set` and
  `setFixed`. `weaponset { set }` holds another set
  (`itemsTab.activeItemSet.weaponSet`, an items undo step): `items` then
  shows that set's slots, empty too. In the tree a set's points are
  ringed (I purple, II blue, III white; `PassiveTree.sets`).
- A passive with a choice (15 in the 1.0 tree, all in ascendancies, none
  in Stormweaver): `summary.variants [{ id, name, chosen, options [{ name,
  sd }] }]` for the taken ones, `variant { id, option }`
  (`SwitchVariantNode`, `BuildAllDependsAndPaths`). The one passive with
  option nodes of its own (Master at Arms) needs nothing: its options are
  points.
- An item's text: `itemtext { slot }` is PoB's own text of the piece
  (`item:BuildRaw()`, colour codes out), `wear { slot, item, replace }`
  wears the changed or pasted text and takes the old piece out of the
  build (`DeleteItem`). The editor is over the gear like the gem picker
  (`PlannerStore.itemEdit`). Taken jewel sockets show empty too.
- Gem quality: `setgem { quality }` was there since stage 2b; the skills'
  edit view has its buttons now (0, −, +, 20).
- Demos: `planner-config`, `planner-sets`, `planner-itemtext`,
  `planner-edit`. Test: `pob_engine_settings_and_weapon_sets` (9 s).

**Crafter: choice groups, one more slot, Bloodmarks, GUIDE** (MN,
2026-12-20). A wanted mod is a must or "one of" (the chip on its row,
`CraftStore.setAny`; prefs `craftAny`: `{ base: { keys, min } }`):
`craftkit.state(p, item, wants, fits, any)` counts the choice in
`target.any` (`of`, `want`, `done`), and `sidesOf` puts one stand-in per
owed mod into `missing` with the side's other open ones as `alts` (an
essence's mod first), so the route's steps and odds stay as they were;
`names` words them "2 of A, B or C". `short` (no room beside the musts)
makes the verdict bad. Four wanted suffixes on a weapon or armour are no
dead end: the route adds "Socket Serle's Triumph" (one more suffix; `caps`
per side); on a jewel Potent Liquid Contempt gives one more prefix or
suffix for a slot of the other side. `parseItem` reads "+1 Prefix/Suffix
Modifier allowed" from the copy (`item.plus`). The pool carries the
league's Bloodmarks (`pool(…, { blood: true })`, rows `blood` = the
people): the route takes them out of the fill and ends with a "Bloodmark"
step (the people's Bloodvial, `VIALS`, on a spare suffix, then the
Reforging Bench; odds: the wanted tiers among that people's mods of
Blood). The GUIDE (chips Craft / Guide, `CraftGuide.qml`, content
`guide.js`: 14 topics, blocks h / p / note / recipe / rows) shows every
crafting system in plain words with the game's pictures: the names go to
the kit's `icons(names)` once, the pictures through `Poe2.icon` (kept on
disk, no new host). The six league materials have no picture in EE2
0.16.5's data and show their names. Demos: `GC_DEMO=craft,group`,
`craft,guide`, `craft,guide=bench` (pictures need a first run that fetches
them, then `GC_SCREENSHOT_DELAY=9000`). German illustrated versions for
MN: project folder `poe2-guides/`. Not confirmed anywhere: corruption odds, what Greater and Perfect Forgemarks
do better, whether one reforge takes several Bloodmarks.

**Crafter: the route is a proposal** (MN, 2026-12-20: "dein Weg ist ein
Weg, aber ich möchte anders weiter machen", removing a mod can be too
dear and the helper was a dead end then). `route(…, choice)`: `choice.skip`
{ step id: true } leaves a step out (state "skipped", the next open step
leads), `choice.way` { step id: way } takes another way. Every open step
has an `id` (magic, augment, rare, extra, undes, remove-p, remove-s, fill,
bone, blood, finish) and "Skip this step"; a skipped one shows "Take this
step again". Skipping remove-p / remove-s keeps that side's mods and gives
up the wanted ones that do not fit beside them (the step says which); the
route goes on with the rest. The remove step has the ways Annulment
(default), Chaos Orb (with the Erasure omen of the side) and, where an
essence gives a wanted mod of that side, Essence (with the Crystallisation
omen). `CraftStore.choice` holds it for the item in the window (not kept
on disk; a new base or Clear starts afresh). Demos `craft,skip`,
`craft,chaos`.

**The search from nothing** (MN, 2026-12-20, step 5 of the item search; `qml/poe2/BasePicker.qml`): NEW SEARCH in the price check's league row opens the list of bases: kind, its sorts (Armour, Energy Shield …), a name filter, each base with the game's picture (a `ListView`, so only rows in sight ask for theirs), item level and sockets "from", and the corruption (not, corrupted, twice corrupted, either). "Search this base" calls the kit's `blank(spec, league)`: it writes the text of a Rare of that base without mods and reads it like a copied item, so everything after is the price check as it is (the base's possible mods, MUST / ONE OF, SEARCH, Trade site). Nothing is asked of the trade site before SEARCH (`atOnce` is false for it). `blankFilters` puts the corruption into the request itself (EE2 only knows the copied item's own): `misc_filters.corrupted` true/false or `twice_corrupted` true (the filter id is EE2's, `pathofexile-trade.ts`; not tried against the real site from the sandbox), and `type` = the base, or none with "Any <kind>" (`setExact`). The list holds only bases EE2's data knows (`bases(names)`, one pass over the items: a lookup per name took 20 s in QuickJS): 1512 of craft.json's 1797 with EE2 0.16.5; the game's 1.0 bases (claws, traps …) come with newer EE2 data. Demos: `GC_DEMO=price,new` (the list), `price,blank` (a Vile Robe with wanted mods).

**Everything in the search from nothing** (MN, 2026-12-27: Heart of the Well was not to be found; "das soll meine Suche im Allgemeinen ersetzen, also muss ich alles finden können"). Above the kinds NEW SEARCH has sections: Bases (as before), Uniques (by their base's kind), Gems (skill, support, meta), Currency (currency, omens, runes and cores, uncut gems), Maps and keys (waystones, fragments, tablets, pinnacle and vault keys), Flasks and more (flasks, charms, relics). The name field looks through all of them and the bases at once. The kit's `catalog()` lists them in one pass over the items (about 2370 rows of { name, kind, icon, ns, cat, base }, 0.1 s under node; asked once, when a section other than Bases is first opened or a name is typed: `PriceStore.loadCatalog`); quest items are left out. A chosen row is opened by `find(row, league)`: it writes the text the game would copy for it (a unique with its base, "Rarity: Gem", "Rarity: Currency" with a stack size, or a plain item for waystones, tablets, flasks, charms and relics) and hands it to `check`, so it is priced exactly as a copied one (uniques and stackables search at once; gems and waystones show their filters first). Only a base still opens empty for wanted mods. Line breaks in a name are taken out before the text is made. The kit test reads every row once and fails on any that is not read as itself. The values header says "AT 20% QUALITY" only for gear now (a waystone's said so too). Demos: `GC_DEMO=price,new,uniques`, `price,new,coins`, `price,new,seek` (the name "heart"), `price,find` (Heart of the Well opened). Rebuilding the kit now needs an EE2 1.0.104 checkout; Babel can come from another checkout's `renderer` through `GC_BABEL_DIR`.

**Mod tags in the item search** (MN, 2026-12-27: "bei Gegenstände suchen brauche ich ebenfalls die Tags, ebenfalls colour coded, damit ich zum Beispiel den Gürtel tauschen kann": his Affinity jewel counts Cold tags, 7 of 7). Every mod row of the price check shows its tags as chips in the shared colours (`qml/poe2/tags.js`, `ModTag.qml`, owned by the GEAR MATH work; see poe2-planner.md): the checked item's own rows (`PriceStore.tagsOf`) and each row of the list of possible mods (`ModPicker`). Where the tags come from: an advanced copy names them itself (EE2's `mod.info.tags`, passed on as `mods[].tags`); else by the line's trade stat number (`stats[].hash`, new in the view) from the crafting data's `k` (PoB's modTags): the checked base's pool first (`poolTags`), then the tags every mod with that stat shares (`tagIndex`). Only explicit, desecrated, fractured and added lines are looked up by number. Above the list "ONLY WITH TAG": every tag a mod of this base has, a click narrows the list to it (`PriceStore.onlyTag`, kept while the window lives; the line under it counts the other side's mods with that tag), and lights that tag on the item's own rows. Gaps: 317 of PoB's 1904 pool mods and most Bloodmark mods have no modTags, so no chips there. Demo: `GC_DEMO=price,belt,pick,coldtag`.

**The list of possible mods by source** (MN, 2026-12-27: "ja die im Crafter auch hier bei der Suche", "die Unterteilungen oben und die Hinterlegungen ebenso"; the crafter's MOD POOL, proposal C). `ModPicker` uses the crafting kit's `SOURCES` and `sourceOf`: beside PREFIXES / SUFFIXES the chips All, ROLLS, ESSENCE, DESECRATION, BLOODMARK with counts (`PriceStore.onlySource`; a source with no mod on this side is not shown); the list is in sections by source with a heading in the source's colour, and a row that is not a plain roll has the source's frame and a faint ground of it (essence blue, desecration green, Bloodmark red) and says where it comes from ("also from Greater Essence of …", "only by desecration · Ulaman"). One section per source: the lords are named on the rows (the old headings "ABYSS · ULAMAN" came twice). The same list serves a checked item and a search from nothing. The tag filter works within it. `BasePicker` names a Quarterstaff as its own kind (the crafting data files it under Staff with the sort "Warstaff") and the jewel sort "Timeless" as Time-Lost. Bases without a picture: EE2 1.0.104's data has no picture for about a third of the gear bases ("%NOT_FOUND%", 400 of 1179 in ten kinds); the row then stays empty. Demos: `GC_DEMO=price,belt,pick,sfx,tall`, with `onlydes`.

**Fractured listings, "Not fractured", augment sockets** (MN, 2026-12-27: a listed Gelid Staff's dead mod was "of Blood (≥65, Fractured)" on the trade site, the opened listing only said S1; "das muss angezeigt werden"). build.mjs patches EE2's `parseModBlock` so each listed mod line carries `affix` (the mod's name), `level` and `fractured` (`gcModNote`: EE2's types do not name the site's field, so the mod's details are searched for "fractur"; could not be read from the real site in the sandbox, which answers 403) and the listing `fracturedItem` (the item's own `fractured`). `shownItem` gives each line a `mark` (Fractured, Desecrated, Mutated, Unrevealed, Enchant, Rune, by its block or its own flag); `ListedItem` writes mark, name with "(≥level)" and tier on the right, a fractured line in the fractured colour, and the opened listing says "Fractured: the marked mod can never be changed or removed"; the row says "FRACTURED ·" in red like SANCTIFIED. The chip "Not fractured" (`noFract`, `fractFilter`: `misc_filters.fractured_item = false`, EE2's id) is there where "Not sanctified" is and on unless the checked item is fractured itself. The augment sockets chip is always there for gear that can have sockets (`socketsOk`: not jewellery, jewels, quivers, traps) and walks any, 1+, 2+, 3+ on clicks (`stepSockets`, view filter `step`; EE2's `rune_sockets.min`). Demo: `GC_DEMO=price,gloves,results,listing` (the second listing has a fractured mod).

**Both, Corruption, Other; the socket row (MN, 2026-12-27).** The list of
possible mods has a third side "Both" (each row then says Prefix or Suffix)
and two sources of its own beside the crafting kit's (`ModPicker.sources`):
CORRUPTION, the implicits a Vaal Orb may give the base
(`CK.corruptionsOf`, trade numbers from `craft.json` "corrupted" `h`),
searched as the trade site's kind "enchant" (`addStat` kind; wanting one
sets the corruption chip of a search from nothing to Corrupted), and OTHER,
mods without a trade number, shown dimmed without buttons instead of being
dropped. Alloys join as a source once the crafter's data has them
(`noteOf` already names the alloy). The augment sockets are no chip any
more but a row under the chips: Any, 1+ … up to what the kind can have
(`mostSockets`: body armour 6, two-handed 3, else 2) and two fields for the
lowest and highest count (`setSockets`, the highest written into
`equipment_filters.rune_sockets.max` by `socketFilter`). That the trade
site counts every socket of the item there is not checked against the real
site.

**NEW SEARCH in areas (MN, 2026-12-27, design in the project folder's
artifact "Bereiche").** `BasePicker.areas`: Equipment (Weapons with the
rows One hand, Two hand, Ranged; Off-hand; Armour; Jewellery; Jewels) and
the rest (Gems, Currency, Runes, Maps, Flasks); for equipment SHOW chooses
Bases, Uniques or Both. The kit's catalogue has the finer kinds for it
(`finerKind`: essences, catalysts, liquid emotions and abyssal bones by
name, runes, soul cores and idols in their own section "runes", uncut gems
under the gems). A shield's kind (Buckler, Targe, Crest Shield) follows
from its defence (`shieldNames`). The crafter's base choice shows the
equipment areas only. A change handler there must not read a binding that
depends on the changed property (`needCatalog` reads the raw choices): the
handler can run before the binding has followed.

**Choice groups, exact lines, catalyst quality, a tidy request (MN,
2026-12-30, who still had to use the trade site).** Any stat line, the
item's own too, can go into choice group A, B or C (`setGroup`, chip "One
of", then "A → B", "B → C", "C → Must"); each group asks for at least N of its
lines (`setGroupMin`) and is written as one trade "count" group: the
request is made from the must-haves alone and each group's lines are
written by EE2 on their own (`request`), no matching by id any more.
Before, only mods added from the list could be in the one group. A mod EE2
only counts in a total or in the values has a tick box as well:
`searchExact` adds its own line (the mod's stat id, the item's value as the
least) and the row then behaves like any other. With a catalyst the copy
writes the roll before the quality ("— 35% Increased" in the mod's
header); the row shows the value the item has (+4, 32%) and says the roll
beside it. Lines and groups that are switched off are no longer sent
(`tidy`): they stood on the trade site's page as greyed lines. A mod of
two lines (an alloy's) shows its first line in its row and the others
right under it, each with its own tick box. A line the trade site has no
number for no longer stops the search (`request` leaves it out). Demos:
`price,amulet`, `price,amulet,groups`, `price,mast` (items shaped as MN's).
The socket row is preset with every socket of the item (EE2 presets the
ones free for another augment, so a staff of three with a socket-bound
rune read 2). A row from the advanced copy shows only the tags its header
names (`tagsOf`), never those of another mod with the same words.

**A search without a base (MN, 2026-12-28).** With a kind chosen and no
base, the picker's button reads "Search any <kind>": the first listed base
of that kind and defence stands in (`BasePicker.standIn`) for the list of
possible mods, and the search is opened with `exact: false`, so any base
of the kind is found. The trade request does not narrow by the defence
(Energy Shield only): a wanted defence line does that.

**Runeforged and base values (MN, 2026-12-28).** The picker leaves
Runeforged and Runemastered bases out of the list unless "No Runeforged"
is switched to "With Runeforged" (they are bases of their own names; a
search for any base of a kind cannot leave them out on the trade site as
far as known, so `PriceStore.withoutRuneforged` drops those offers from
what is shown, by the name of their base, and the line under the list
says how many were hidden; the prices' statistics still count them). Base values (Armour, Evasion, Energy Shield; for weapons
total, physical and elemental DPS) can be typed in the picker and in the
search from nothing (`valueFields`, `setBaseValue`, written into
`equipment_filters` ar/ev/es/dps/pdps/edps by `valueFilter`).

**Base pictures learnt from listings** (MN's picture of 2026-12-27: Abyssal Cuirass, Adorned Coat, Ancient Mail without a symbol). EE2 1.0.104's data has no picture for about a third of the gear bases. A listing shows its item's picture (web.poecdn.com/gen/image/, the allowed host), so after a search `PriceStore.learnIcons` keeps base -> address for every listed item that is no unique and whose base has no picture yet (pref `baseIcons`; the listing's `base` is the trade item's `baseType`, patched into EE2's result by build.mjs). The base list and the header of a search from nothing use it where the data has none. No connection of its own: only what a search brought anyway, and the picture file is fetched once like every other.

## Waystone checker (MN, 2026-12-20, "ja bau")

Plan: project folder `poe2-waystones/plan.md`. Plugin `poe2.waystones`, bar
button MAPS while PoE 2 runs. Each mod row has MUST (gold: a term of its
own), SHOULD (light gold: all SHOULD mods are one `"a|b"` term, one is
enough) and ✕ (red: in the `"!a|b"` term); only the buttons change a mod
(MN, 2026-12-21: the old click cycle want → avoid with one switch "All of
them / At least one" made wanted mods by mistake and his waystone vanished;
"ich muss einstellen können was must und was should ist"). Old choices
(`want` + `wantAll`) are read as must or should (`normal`). The chip IN
SEARCH lists every mod in the search; under the search text the window says
in plain words what it asks (`describe`). A pure "nice to have" cannot be
in a stash search (it only highlights or not). Out comes the stash search text (COPY; MN pastes it
with Ctrl+V into the waystone stash). Tier from/to, at least pack size, item
rarity, waystone drops, magic and rare monsters, corrupted any/yes/no, the
search box limit (250 by the guides of May 2026; no official note found).
Starts: "Stormweaver (energy shield)" (MN plays one), "Safe for any build",
"Juiced"; own presets saved by name (settings.poe2 `waystones`).

- Data: `tools/poe2-waystones/build.py <saved poe2db.tw/us/Waystones page>`
  makes `data/poe2/waystones.json` (tables "Waystones Mods" and "Desecrated
  Waystone Mods"; tiers with the same text are one mod; the grey bonus lines
  poe2db adds, which the game folds into the waystone's own values, are
  `bonus`). The app opens no connection for it. Credit in the window.
- Rules in `qml/poe2/waystonekit.js` (`node tools/poe2-waystones-test.js`):
  each mod's piece is its shortest text (4 letters at least) that no other
  waystone line and no fixed waystone text holds; a piece across a space
  costs 3 more and needs 2 letters each side ("ed c" was found in the random
  name "Blasted Control"). "Area contains # additional Abysses" is wholly a
  line of another mod: its piece finds that one too (`alsoIn`). Avoid =
  one `"!a|b"` term, want all = one term each, want any = `"a|b"`; values
  as `"ze: \+(…)%"` (`atLeast`), tier as `"tier (15|16)\)"`. The stash
  search ignores case. Unchecked in the game: whether `\)` and `\d` are
  taken (the guides use `\d`).
- Ctrl+C on a waystone while the window shows: the price check stays shut
  (`PriceStore.waystones.takes`), the checker runs the same terms over the
  copy's shown text (advanced headers and ranges taken out) and marks each
  line.
- "Doesn't fit": `advice` from traits (energy shield, elemental damage,
  crit, curses, regen, mana, cooldown, minions). With a build in the planner
  the traits come from `settings.poe2.plannerBrief` (stats and gem names,
  written by `PlannerStore.keepBrief` when the build or skills change; no
  engine start for the checker), else the person ticks them.
  `GC_DEMO=waystones`.

**Rarity and a base for the crafter** (MN, 2026-12-20, after beta 0.8.116): a click on the price check's rarity chip walks Not unique, Normal, Magic, Rare (the kit's `setRarity("next")`; uniques keep theirs): a Magic item found Rares, and crafting bases are sold Normal. The crafter's CHOOSE A BASE opens the same `BasePicker` with `forCraft` (every base of craft.json, also those EE2 does not know; no sockets or corruption) and starts on a Normal item of it (`CraftStore.startOn`, the text the game would copy); FIND THIS BASE TO BUY opens the crafter's base in the price check as a new search for Normal ones (`blank` with `rarity`), asked only on SEARCH. The crafting data is read in `onViewChanged`, not inside `possible` (binding loop, QA 0.8.116). Demos: `GC_DEMO=craft,base`, `craft,onbase`.

**Bases EE2's data lacks** (MN, 2026-12-20: Elaborate Sandals showed no Energy Shield to search): EE2 0.16.5's items miss 284 of the game's 1.0 bases; EE2 then knows such a base only by name from the trade site's list, without kind, so no value lines (Energy Shield, Armour, Evasion, damage) were made. `tools/poe2-ee2/build.mjs` now appends every base of `craft.json` that the items lack (all but the Fishing Rod) to `data/poe2/<lang>/items.ndjson` as a plain craftable item with its kind (shields by name: Buckler, Targe, CrestShield, else Shield), tags, no picture and no base values. So craft.json must be built before the kit. With it NEW SEARCH lists those bases too. The VALUES header says that defences and damage count as at 20% quality (EE2 and the trade site compare so: 128 Energy Shield at 0% reads 153).

**Conversions and the RATES page** (MN, 2026-12-21): every listing carries `conv`, its price in the other two of chaos, exalted and divine (`ninja.ts` `inAll`; `norm` stays for the session tracker), shown on a second line under a trade listing ("≈ 199 ex · 0.41 div") and beside a bulk rate. RATES in the price check's league row opens `RatesView.qml`: the three in each other, a calculator (amount and one of the three), and every currency of poe.ninja's overview with its worth in ex, chaos and div, its change and its last days as bars (`sparkline.data`: change in percent since the first day; plain rectangles, nothing animates). The kit's `rates(league)` uses the same request and the same 30 minutes as a check (`Ninja.load`); it is asked when the page opens. `{ off: true }` when poe.ninja's prices are switched off. Not seen from the sandbox: poe.ninja's real answer (the host is not allowed here), so whether `sparkline.data` comes with it; without it the bars stay empty and the change still shows. Demo: `GC_DEMO=price,rates` (made-up numbers). Prices carry the game's picture of their currency (`Money.qml`, MN 2026-12-21: "überall auch die Bilder nutzen"; `PriceStore.coins`, the kit's `icons` by name, kept on disk like every item picture), with the short name beside it. The crafter too: each item a step uses with its picture (`CraftWindow.useIcons`, asked by name as the route changes), a later step's items small under its title, costs with the Exalted Orb's picture, and a pool row's essence beside its source line.

**The price check at a glance** (MN, 2026-12-23: design "A: alles auf einen Blick", canvas NDScNox8VppB4MNdxPTLA3; ideas from 9SKY Overlay, evaluation in the project folder `9sky-ideen/auswertung.md`). `PriceWorth.qml` stands on top of the window's list; after a search the searched lines fold under "SEARCHED LINES · x OF y" (`PriceWindow.linesOpen`), six sellers show (a chip shows all), and SEARCH / Trade site stay under the list.
- **Estimate** (`tools/poe2-ee2/value.ts`, adapted from 9SKY's `src/trade.mjs`, GPL-3.0-only): one price per seller (the person's own listing left out), bait left out (`bait` on a listing: under 40% of the next five's middle, or a small currency under the main ones; at most a third of the sellers; an instant buyout older than an hour is no bait), the middle of the five cheapest, the average without the outer quarters, "ask": cheapest listing of the last 3 days and the upper middle. In chaos when more than half of at least 3 sellers ask chaos. Without poe.ninja's rates only the most common currency counts. `result.value`.
- **Wider searches** (`ladder`, entry.ts): a Rare or Magic with under 3 sellers is searched again on its own, at most four more times: its strongest lines at 80% of the roll, without the weakest at 70%, only the two strongest, and only if nobody was found the bare base. `least` marks a minimum (shown as "+", "do not sell it cheap"). Skill levels, Spirit and movement speed are never lowered (`isKeyLine`). A unique gets one more search, "Any copy". Not for a search from nothing or with wanted mods added. The ticks and minimums stay as they are (copies are searched). "Retry after N seconds" up to 12 s is waited out once; longer ends the ladder ("limit reached"). The first search still starts as before: at once for uniques, on SEARCH for rares.
- **The similar items** (MN, 2026-12-24: "ich muss die gegenstände sehen können mit denen verglichen wird ... so wie die direkten treffer"): the wider search the estimate stands on keeps its listings (`Found.results`); the result carries `similar` ({ text, lines, total, listed }, listed shaped as `listed`, bait marked), and the window lists them under "SIMILAR ITEMS IT WAS PRICED FROM" with the same rows as the direct sellers (`ListingRow`, ids prefixed `similar:`), six first, then "All N similar". For a unique it is "Every copy". Demo: `GC_DEMO=price,gloves,results,least[,listing]`.
- **Rolls and weapons**: `view.rolls` (each rolled line's place in its range, only from the advanced copy, Alt held), `view.weapon` (damage per second, also at 20% quality), `view.lower` / `lowerAll()` ("Search 15% lower", offered when nobody sells one).
- **Wear it or sell it**: `PlannerStore.judge` asks the engine's `compare` for `PriceStore.wearText` (gear, English client text), `verdict.js` picks the best slot and the word: wear (sum of damage and effective hit pool at least +1%, neither under -5%), mixed "YOUR CALL", even, sell. The planner need not be open: with a kept build the engine starts for the first item and stays 10 minutes after the last (`warm`, one single-shot timer; it waits on stdin, no load); it runs at nice 10. Off: Settings → PoE 2 → "Wear or sell". "Wear in planner" wears it in the kept build (undo there). Since 2026-12-30 (MN: "SELL IT" stood there with no damage line; the new amulet had more cast speed and one skill level less, the main skill's figure did not move): `compare` gives each slot `skills` (every enabled group with an active gem takes its turn as main skill, `calcFunc({ mainSocketGroup = i, repSlotName, repItem }, false, nil, true)`, before and after; groups are matched by name because a tried-on weapon rebuilds the list; one plain pass at the end puts the build's own list back) and `affinities` (`pob_gear.lua` `E.affinityChange`: Affinity counts before and after). `verdict.js`: a skill losing more than 5% rules "wear" out, one gaining 2% rules "sell" out; "sell" only where damage was calculated and moved (`damage`: changed / same / none), a lost Affinity step never gives "wear" or "no change". `PriceWorth.qml` always shows DAMAGE, SKILL BY SKILL: the skills that move, "No change: ...", or "Damage: not calculated". Not checkable here: the figures in the game's skill window (MN's amulets, in the game: DPS 75,520 against 76,554, hit 36,048 against 32,076) need his real build; the bench build has other skills. Demo: `GC_DEMO=price,rosary,planner-verdict`.
- `relativeDate` is only a text, so build.mjs patches `indexedAt` into EE2's listings.
- Tests: `node tools/poe2-ee2/test/run.js` (a made-up market), `node tools/poe2-verdict-test.js`. Demos: README. Not seen from the sandbox: the real trade site's answers (403 here), so how often its limits end the ladder.

**Sanctified items** (MN, 2026-12-24: bought a Sanctified amulet and could not instil it). Only a Rare can be Sanctified (a Divine Orb under an Omen of Sanctification multiplies each mod by 78% to 122%); after that it can no longer be instilled and most crafting no longer works on it (poe2db.tw/us/Sanctified_Items; "Item is Sanctified" in the game). A checked Sanctified item shows a red SANCTIFIED box under its name; a Sanctified listing says "SANCTIFIED ·" in red on its row and in its opened item (EE2 tags it with colour 8732). The search leaves them out with the trade site's own filter `misc_filters.sanctified = false` (EE2's id; EE2 itself set it only for Normal/Magic/Rare checks and not for corrupted ones nor "Not unique" searches): the chip "Not sanctified" for gear that is no unique and for the search from nothing, on unless the checked item is Sanctified itself (`noSanct`, `sanctOk`, `sanctFilter` in entry.ts; also in the value estimate's wider search). Demo: `GC_DEMO=price,sanctified,results`.

**Crafter: ways to pick, a card per step** (MN, 2026-12-27: "wieso ist
mein crafting helfer nicht so aufgebaut wie du das oben im visual gezeigt
hast?", "der crafting helfer muss alle diese wege kennen und ich muss
aussuchen können"; MN chose "B zuerst, dann A" of the proposals in the
project folder, mockups/poe2-craft/vorschlag-a/b/c.png). The window has
ROUTE and MOD POOL (a new item without a target opens on the pool). ROUTE
shows every way side by side (`CraftWays.qml`: a try, tries, all in all,
what it risks of the mods you keep, the item after each step as small
boxes, the loop in a gold frame) until one is picked (`CraftStore.setRoute`,
`choice.route`; "Compare ways" brings it back), then that way as cards
(`CraftCards.qml`, `CraftCard.qml`, `CraftSlot.qml`): the item now, one
card per step with its prefixes and suffixes after it, a click shows the
step's text, items and prices, other ways and Skip below. `craftkit.route`
wraps the old route (`orbRoute`, way "orbs") and adds `ways`: "lock" (fill
every slot, Forgemarks on all but one mod of the side, the Reforging Bench
once, then a loop: desecrate with the side's Necromancy omen and a bone,
after a miss a Perfect Essence of that side, which must take the miss
because the side is full; Eternal/Undying/Sovereign when a fixed lower tier
of the target's group could block it), "breach-first" (jewellery, only
with "One level higher": Essence of the Breach with the side's
Crystallisation omen while a slot of the other side is free; misses then
need the Erasure omen and a Chaos Orb, the item's one crafted mod being the
Breach) and "fracture" (Fracturing Orb on a wanted mod, then Chaos Orbs
with the side's Erasure omen). `choice.finish` "breach" ends every way
with the Breach (+20% quality cap, catalysts to 34%). The remove step has
a "Chaos + Whittling" way where the lowest-level mod is one in the way.
Every step carries `slots` (`addCards`: each step's `fx` applied to the
item, then `settle`), `out.start` is the item now, `riskOf` reads the
cards for a wanted mod marked "maybe". An Exalted Orb needs no side omen
when only one side has room (MN). The default way is the cheapest whose
prices are all known (Forgemark prices are not on poe.ninja's lists we
ask, so "lock" is picked by hand). `parseItem` marks crafted mods. Perfect
Essence of the Infinite is not in PoB's Essence.lua: `MORE_ESSENCES`
(poe2db.tw). Not tested in the game: that a Perfect Essence must take a
mod of its own side when that side is full; that the Breach with the
omen spares the other side. Tries in a loop are counted per copy that
changed the item (`CraftStore.tries`). Demos: `GC_DEMO=craft,amulet`
(MN's amulet, the ways), `craft,amulet,cards` (the lock way as cards),
`craft,amulet,breach`, `craft,cards` (the gloves' route as cards).

Card view layout (QA, beta 0.8.138): the chosen card's explanation sits to
the right of the cards (330 px), not under them, so it shows at the window's
first size without scrolling; the cards scroll sideways when they do not fit
and follow the shown card (`strip.follow`). The box legend is one line under
them.

**Crafter: a real item rebuilt, the sweep** (MN, 2026-12-30: "sie kann
meinen stab noch immer nicht richtig nachbilden", "wie oft willst du mir
noch kommen mit die app hat eine zeile nicht richtig gelesen"). What was
wrong and is fixed in `craftkit.js`:

- Read from the item (the kit of Exiled Exchange 2 has the game's words):
  `Sanctified` (`item.sanctified`: nothing changes it any more; the route
  is one card "Finished", CHANGE A MOD is off, and `sanctifiedNote` says
  which numbers stand outside their tier and what they were before:
  Sanctify multiplies each mod by 78 to 122 %), `Twice Corrupted`,
  `Mirrored`/`Unmodifiable` (`item.locked`), a desecrated mod not yet
  revealed (`item.unrevealed`, the route's first card is the reveal), the
  rune lines (`item.runes`, `runeNames`), and " — Unscalable Value" behind
  a line (MN's amulet: the Breach's +20% quality was not matched). A mod
  matched to an alloy's or an essence-only group counts as crafted even
  when the copy does not mark it.
- From a Normal base the plan is counted (`planned`, `room`, `randomMod`,
  `rolled`, `landed`, `recount`): a side whose slots are all planned takes
  only a wanted mod from a transmutation, augmentation or regal; a side
  with room, or one an alloy takes a mod from, takes any. An alloy on an
  item that holds only wanted mods gets a step "Add any <side> for the
  alloy to take" first. MN's staff comes out as he made it: magic with +4,
  any suffix, essence, Astrid's Creativity, alloy, exalts, bone (ids
  `magic, augment, rare, astrid, alloy, fill, bone, finish`; with
  `way.alloy = "last"` the alloy after the fill).
- The removals are a loop (`remove-p`, `remove-p-2` …) and book what they
  leave (`dropJunk`, `swapFx`): a Chaos Orb's new mod is counted where it
  fits, and the Chaos way is not offered where it could only bring the next
  mod in the way. Whittling is not offered after a step that took a mod
  away (which one is left is not known). One alloy a side can come last.
- A fractured mod you do not want holds its slot (`sd[t].fixed`): the
  verdict is bad when the wanted ones do not fit beside it. A crafted mod
  you do not want goes first (`uncraft`) when a crafted mod is to come:
  whether the game lets an alloy be used at the crafted limit could not be
  checked. The fix-and-loop way is not offered beside a crafted mod on the
  other side (its reset is an essence).
- A mod only a Perfect essence or the Essence of the Breach gives (`only`
  with a rare essence, `rareOnly`) comes like an alloy's: its essence
  removes a random mod and adds it (step id `alloy`, `row.eat`,
  `row.eatKind`). QA, 2026-12-31: the route filled "+20% to Maximum
  Quality" by an Exalted Orb.
- The item's values as the game shows them (`shownLines`, `hasShown`,
  `hasNote` on a state row; CraftRow): a catalyst's quality ("Quality
  (Caster Modifiers): +35%") raises the mods whose header tags name its
  kind, not a line marked "Unscalable Value". Worked out (roll × quality,
  rounded down) and said so beside the value: "+4 to Level of all Spell
  Skills (rolled 3, worked out with the 35% caster quality)". Demo
  `craft,rosary,alloy`.
- "Craft it again" (CraftWindow, `CraftStore.rebuild`): a copied Rare
  becomes the target (every mod at its tier) on an empty base of the same
  kind; the runes and the Sanctification are named on the last card
  (`choice.like`, `likeText`).
- The test's sweep (`tools/poe2-craft-test.js`, last block): random bases,
  targets, starts (also Rares with a fractured, desecrated or crafted mod),
  every way and three sets of step choices; each card must be possible in
  the game (slots of a side, crafted limit, one desecrated mod, the last
  card shows every wanted mod). The code of 0.8.151 failed it about 1,170
  times in 2,350 routes. Extend the sweep when a new step or way comes.
- Open: the sweep runs with no step skipped. After "Skip this step" the
  later cards still show the plan as if the step had been done (skip
  `astrid` and two crafted mods stay on the cards; skip a removal's second
  round and a side shows one mod too many): about 70 to 700 illegal cards
  in 2,650 routes, depending on the step. The next copy of the item plans
  anew from what is really on it.
- Not checked against the game: the real Ctrl+Alt+C text of a Sanctified
  item (the fixture `tools/poe2-items/staff-wrath-mast.txt` is typed from
  MN's picture with EE2's grammar), how the game rounds a Sanctified value,
  and the alloy at the crafted limit.

## CHANGE A MOD (MN, 2026-12-27)

The crafter's tab "Change a mod" (`CraftChange.qml`, kit `modWays`,
`modStep`, `modPreview`, `levelsOf`): tap a mod of the copied item, see every
way to remove, swap or better it, safest first (ways that may hit a mod
marked KEEP go last). Each mod shows tier and level: Whittling and the
Greater/Perfect Chaos Orbs go by the level (the item level its tier needs,
PoB's data), not the tier, which counts only among mods of one kind; MN read
T3 as lower than T5. A tie of levels makes Whittling "1 in n", never sure.
"Plan this" puts the way first in the route as step `change`
(`choice.change = { lines, way, keep }`), skippable; with no target it is the
whole route. Desecrated mods: Omen of Light + Annulment; no second
desecration. Demo `craft,sword` (and `craft,sword,plan`); test item
`tools/poe2-items/sword-desecrated-cold.txt`.

## MOD POOL by source (MN, 2026-12-27, proposal C)

A second filter row "COMES BY" (`CraftWindow.source`): all, ROLLS, ESSENCE,
DESECRATION, BLOODMARK (kit `SOURCES`, `sourceOf`: lord or desecrated on the
item → des, blood → blood, any essence → ess), with counts, and CORRUPTION
(`corruptionsOf`: craft.json's corrupted implicits for the base, a list of
its own, read only). The pool is in sections (ON YOUR ITEM, then by source)
with headings in the source's colour; rows have frames: essence blue
#4fa8ff, desecration green #7fdc9a, Bloodmark red #e0524a (MN's colours; the
headings keep Bloodmark apart from the red of mods on the item). Mods on the
item get a frame only when desecrated. Demos `craft,cap`, `craft,cap,des`,
`craft,cap,corr`.

Costs in the crafter (MN, 2026-12-27: "keine Ahnung was 4000 exalted
sind"): `CraftWindow.amount` gives "N ex · N div · N c" by poe.ninja's
rates (`CraftStore.exOf("Divine Orb")`, `exOf("Chaos Orb")`); way buttons
show ex and div only (`CraftCards.shortAmount`), cards and CHANGE A MOD put
div and chaos on a second line.
