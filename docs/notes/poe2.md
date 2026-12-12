# Path of Exile 2

Moved word for word from CLAUDE.md (2026-11-16); read it before working on this part.

- PoE 2 price check (MN 2026-11-15, Exiled Exchange 2 rebuilt because
  EE2 was unreliable on KDE Wayland): `tools/poe2-ee2/build.mjs <EE2
  checkout>` makes `qml/poe2/ee2kit.js` (EE2's parser, filters and trade
  code for Qt's ES2016: shims, polyfills, look-behind patch, named groups
  through `__gcMatch`/`__gcExec`, no setInterval) and `data/poe2/` (en, de;
  installed to /usr/share/game-companion/poe2, `GC_POE2_DATA`). Rebuild it
  when EE2 brings a new league's data (last: EE2 0.16.5, PoE 2 1.0,
  Conquerors of Wraeclast, 0.8.96; its stats.ndjson now holds groups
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
  (`RangeField`, wheel works locked). EE2's settings in `PriceSettings.qml`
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
  holds); rerun for a new league. PoB's PoE 2 weights are only 0/1 (GGG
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
  1-(1-p)^3; the Abyssal Lords' own mods are not in PoB's data), finish.
  Costs with average rolls (a miss is annulled again). `changes()` says
  what the last copy did (`CraftStore.read` leaves the same copy read
  again alone, else a key pressed twice wiped it; QA saw two reads per
  Alt+C on 0.8.100). Prices: the session store's currency rates plus
  `CraftStore.needExtra` (poe.ninja exchange overview types Essences,
  Ritual = omens, Abyss = bones; the type names were not checked against
  the live API from the sandbox: a failing one only leaves its prices
  out and is logged). `CraftStore.fits` (the build planner):
  { group key: { score 0..1, why } } shows "FITS BUILD".
  `GC_DEMO=craft` (`craft,step`: copied again after a hit).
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
- QML: `PlannerStore.qml` (engine calls, kept code in settings.poe2.planner,
  "fits build" for the crafting helper: open groups' best reachable tier,
  score = DPS gain + EHP gain relative to the build, against the best
  group, shown from 5 %), `PlannerWindow.qml`, `PassiveTree.qml` (Canvas,
  paints only on change; a drag moves the picture, it is drawn again on
  release). Plugin `poe2.planner`, bar button PLAN while PoE 2 runs.
  `GC_DEMO=planner` (the test build), `craft,plannerfit` (the crafting
  helper with FITS BUILD).
