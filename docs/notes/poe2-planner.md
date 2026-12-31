# Path of Exile 2: the planner's tree, compare and pictures

MN's feedback of 2026-12-23, asked for point by point.

## Numbers as on poe.ninja

- The campaign's permanent rewards (PoB's quest settings) were never set, so
  resistances, spirit and life were too low. A build that sets none gets them
  by its level (`QUESTS` in src/pob_engine.lua); CONFIG → Quest Rewards shows
  each with what it gives. One that offers a choice is a guess until the
  person picks.
- Chaos Inoculation: chaos resistance shows as 100% (`statOf`,
  `summary.inoculated`).
- Free points: weapon set points come on top, so the free ones are the
  allowed minus the taken ones, less the largest set's (`retree`).

## The tree

- `PassiveTree.qml`: two canvases, the tree and the marks over it. Pictures
  are PoB's own (`src/tree_art.rs`: BC1/BC7 textures turned into sheets, kept
  in ~/.cache/game-companion/poe2/tree/<commit>-<i>.png). Without them the
  points are plain dots.
- Colours: taken lines light gold, weapon set I red, II green (MN: clearer
  than in the game), the best next points violet and numbered, search results
  ringed in white. Bent lines carry their centre and radius (links of five).
- `NodeTip.qml`: name, lines, taken or not, the liquid emotions, which other
  build has it, and what a click changes. It takes no mouse input.
- "WHAT SHOULD I TAKE NEXT?" is the old heatmap: off until picked.

## Several builds

- `CompareStore.qml`: the tabs (own build first, settings `plannerMine`), the
  ones laid over it with a colour each (`plannerOver`, four at most), read
  with the engine's `peek { file }` from their files without opening them.
- One map (MN: "Eine Karte A"): the open build stays gold; a way all share is
  not drawn again. Only where another build goes elsewhere is its colour, with
  a red or green core for a weapon set, striped where several go
  (`PassiveTree.layers`, each with `ids` and `sets`). "Grey what all share"
  is variant B as a switch. "Side by side": a second tree that follows the
  first (`looked`/`look`), what both share in grey.
- "My way to <build>" (`waykit.js` `way`): steps that end at a notable,
  keystone or socket, the nearest first, numbered in cyan, red crosses on
  what is given back; at the end the engine's `asif` says what it brings.
- `CompareNumbers.qml` under the tree and on top of COMPARE: DPS, EHP, life,
  resistances, ailments, stronger/weaker in words. Another build's numbers:
  the engine's `measure` (the open build's fields set aside and put back,
  its undo with them), one build after the other, kept until it changes.
- `PlannerCompare.qml` (COMPARE): skills, gear and notables side by side; one
  click takes a gem, a skill or a piece over, Undo gives it back.

- `TreeLook.qml` (MN, 2026-12-23: "zu fett"): line width (`treeLines`, 55 % of
  what was first built) and step number size (`treeNumbers`, 80 %), beside the
  tree, in STRONGER and in Settings → Plugins → Path of Exile 2. Numbers never
  lie on each other: `placeNumbers` in `waykit.js`, a thin line leads back to a
  point its number could not sit at.

## MY BUILD, and what is judged by it

- `src/pob_judge.lua` (loaded after pob_engine.lua, shares its locals through
  `gc_parts`): `facts()` reads skill, damage, crits, flasks, ailments and
  every gear, gem and point line; `NEEDS` says per line what it needs
  (judged yes/no/part, with the reason), `ADVICE` per CONFIG switch on/off/you
  and why. It goes by the wording, PoB gives the numbers. A new pattern goes
  into these two tables.
- Example that started it: mana flask points beside Lavianga's Spirits
  ("cannot be Used but applies its Effect constantly") do nothing.
- `PlannerMine.qml` (MY BUILD): what was found, corrected there; what only the
  person knows (fights, moving, hit); the taken points that do nothing (red
  "!" in the tree). Answers per build in the settings' `plannerProfile`, sent
  with `profile` on load. Points locked by a right click: `plannerLocked`.
- `NodeTip.qml`: a line that does nothing stands on red with "Does not work in
  your build, because" and the reason under it, never struck through (MN has
  to be able to read it); what works gets a green box with what the point by
  itself is worth (`node`'s `own`), then each number before and after a click.
- CONFIG: the advice with its reason beside each switch, the ones to change
  first; "Tick the N I recommend" (`setconfig { on }`, one undo).
- Lua without a rebuild: debug builds read both files from `GC_LUA_DIR=src`.

## STRONGER and CONFIG

- STRONGER: one map with the numbered steps and the list beside it; settings
  at the left (goal, points to move, what may change, what must stay, weapon
  set). `retree` takes `keep`, `notables`, `resists`. Gems and gear:
  `StepPane.qml`, `GemRow.qml` as three pictures, now, do this, result.
- CONFIG: each setting says what it asks (`ASKS`, else PoB's note) and what it
  brings (`configworth { section }`); the ones that change nothing are folded
  away.
- The adviser also lists skills only a unique grants (`wornWith`), with the
  unique named.

## Looking at it without a game

`GC_POB_BUILDS=<folder>` with several builds; `GC_DEMO`: `planner-tree`,
`tree-find=<words>`, `tree-best=<stat>`, `tree-on=<id>`, `planner-compare`,
`planner-mine`, `over=<file>` (more than once), `over-focus=theirs`,
`over-side`, `over-way=<file>`. Test: `node tools/poe2-way-test.js`. The kit's pictures need
some 20 s in a debug build.

## The whole build counts (MN, 2026-12-24)

MN's build lives on freezing and on what skills do together (Frost Wall cast
on the boss with Spell Cascade, then blown up); advice that looked at Firestorm
alone told him to take that out. Since then:

- `skillScan()` in pob_judge.lua computes every skill that hits (as main skill
  in turn): damage, ailments, freeze. `E.counted()`: the main skill, up to
  three with two supports or more (or as ticked in MY BUILD, profile `skills`)
  and the best freezer when the build lives on freezing (profile `freeze`,
  else found: three of cold skills, one that freezes with many hits, one that
  lives on frozen enemies, points and gear that speak of it).
- `goalCalculator`/`damageGain` in pob_engine.lua: a change's worth is the mean
  over those skills and the freeze buildup. A long search (`retree`) computes
  what a change does to the other skills once and keeps the ratio
  (`gcRatios`), else it takes five times as long.
- `resupport`: a support is only called weak when PoB computes all of it
  (`judge.uncounted`: a stat its data has no rule for; Spell Cascade by name,
  PoB counts only its 30% less damage) and freeze, ailments, area and duration
  do not suffer (`KEEP`). A new one must not cost them either, nor use the
  freeze up (`judge.against`).
- `BEYOND`: what PoB's number for a skill leaves out, said in words.
- CONFIG "Is the enemy Frozen?" is never "better off" while a skill can freeze.
- Lines about enemies ("Targets Cursed by you have ...") are not judged by the
  character's own life or energy shield (`theirs`); "You have X" gives X.
- Tooltip: `node` answers `others`, what the point does for the other skills.

## Look first, spend after choosing (MN, 2026-12-24)

- The bar over the tree says what a click does (`PlannerStore.treeTool`): pin
  the point (the start), or spend standard points or a weapon set's. Pins
  (settings `plannerPins`, per build, twelve at most) get a white ring, the way
  there in white and a card beside the tree with cost and gain (`askPins`).
- MY BUILDS: Rename (`rename_build`, never over another build; settings kept by
  file name move along), "Update <own build>" beside "Add as a new build". An
  update keeps the name, the answers in MY BUILD, locks, pins and CONFIG
  (`load { code, keep }`); a code of another class changes nothing.
- `BaseValues.qml`: an item's base values over its lines, everywhere an item
  shows.
- The mark MINE is kept in the settings as soon as it is found (`plannerMine`):
  an updated build is the newest of the list, and a guess would move on.
- Checks by hand: `GC_DEMO=planner,own-builds` with `GC_POB_BUILDS=<copy>` is
  the planner as it really runs (it writes there).
- "Update <own build>" beside the build tabs (MN, 2026-12-24): one click takes
  the copied code or link (`FollowStore.updateCopied`); "Put the old one back"
  brings what the file held before (`save { before }`, `lastRenew`, in memory
  only).

## What the judgement must not miss (MN, 2026-12-24)

- "Archon of the Storm" was called useless: `roleOf` read "Maximum Mana" at the
  line's end as a modifier. Only the words before the mechanic decide now.
- Points an item gives ("Allocates Dominion") are in PoB's
  `mainEnv.grantedPassives`, not in `spec.allocNodes`: use `heldNodes()` for
  what the character has, `allocNodes` only for points spent. A skill an item
  grants may have no `gemData`, only `grantedEffect` (`gemOf`).
- `given`: no giver found but something names the word (`naming`): not sure,
  never "nothing gives it". The tooltip says NOT SURE.
- STRONGER never gives back a point PoB has no number for (`judge.unseen`,
  answered as `kept`): its worth is unknown, not zero.
- PoB computes no Archon buffs at all (its data only names them).
- To check the judgement over the whole tree: run `judgeLine` over every line of
  `spec.nodes` with old and new Lua (`GC_LUA_DIR`) and read the difference.
- What may be called useless (MN, 2026-12-25: Chaos Inoculation and Enhanced
  Barrier stood under "Points that do nothing"): the words only suspect
  (`judgeLine`), the numbers decide. `checker` compares EVERY number of the
  build (main skill and those that count) without the line; `lineMoves` does it
  for one line of a point. "Points that do nothing" lists a point only when all
  its lines are dead both ways and no working point hangs on it; a point that
  works in part is never there, its window marks the dead line. A claim that
  nothing gives a buff needs that no gem, item or notable even names it, as no
  number can show that.
- Traps found by reading all 1300 red lines of the tree with Chaos Inoculation:
  life turned into something else, "against you", "Break x% increased Armour",
  "Contributes to", "Immune to", lines that only grant or name a skill.

## The point's window (MN, 2026-12-25, after the game's own)

- `NodeTip`: the pointer on a point shows only name and lines. Alt
  (`nativeWindow.alt`) shows all: emotions, verdict, and beside it the numbers
  before and after with each skill's damage (`skills` of the engine's `node`).
  Top right the sign that pins, on a pinned one the X.
- `PointTip` fills it for the planner's own tree: one follows the pointer
  (`store.nodeInfo`), one stays with the pinned point (`PassiveTree.heldNode`,
  `store.heldInfo`, asked anew after every change).
- Alt reaches a layer surface only once it has the keyboard, so after a click
  into the planner; the hint "ALT Inspect" shows only then. A plain click on a
  point pins its window too and works always (while points are spent: a middle
  click). Esc, X or the same click again closes it.

## GEAR MATH (MN, 2026-12-27)

Checked in the game (MN, 2026-12-30; his pictures in the project folder,
"image 2026-12-30 23.08.43 UTC.png" and the ones before it): MN took off
one piece at a time and watched the cold skills' levels (Greater Glacial
step 7 is +1 to Level of all Cold Skills). Exactly seven pieces counted:
helmet, gloves, boots, belt, both rings and the old amulet (+33% Cold
Resistance). Taking off the staff changed no cold level: neither its
Alloy line ("Gain #% of Elemental Damage as Extra Cold Damage", no tags in
the game's data) nor its socketed "Gain 18% of Damage as Extra Cold
Damage" counts. So rune and socket lines do not count either, as in PoB
(implicit and explicit lines only). The body armour (no Cold mod) changed
nothing. The app had shown "8 of 7": the Alloy line had borrowed a unique
mod's Cold tag (fixed in PR 359). The way to check a count against the
game: take one counted piece off and see whether a cold skill loses a level.

A line's tags are its mod's, not its words' (review of PR 359 on MN's
wish, 2026-12-30). The Alloy fix was one case of a class: 536 lines of mods
without tags share their words with tagged mods (amulet "+# to Spirit" had
"Defences" from another mod, the Alloy's "increased Cast Speed" line had
Caster and Speed). PoB's `modTags` are the game's: 483 mods of amulets,
staves, body armours and gloves compared with poe2db.tw's mod data, the
only differences PoB's `resource`, `defences`, `bleed`, `poison` (no
Affinity tags; poe2db does not list them at all, so whether the game
shows "Defences" on Spirit is open). A mod without tags there has none in
the game. So in `pob_gear.lua`:
- `gameTags(mod)` drops PoB's marks of origin (`MARKERS`); `agree(lists)`
  gives what several possible mods share (sure) and what only some carry
  (maybe); `possible(item, mod)`: rolls on this base, or rolls nowhere (an
  Alloy's, an essence's mod).
- `tagsFor` (words only) is for implicit lines, uniques and lines outside
  the item's pool (the lists in `SPECIAL` order, a desecrated line's
  first). `settle(item)` then gives each explicit line of a rare or magic
  item the tags of the mod `tierInfo` takes it for (`id`, `sure` when the
  build names it or its other line can only be its own), weighed against
  every other mod that could write the line as it stands (range fits, its
  other lines on the item, possible on the base); a line only one mod can
  have written claims that mod's other lines where their numbers fit too
  (`claims`). Up to three passes, since tags decide whether a catalyst
  raised a line.
- Maybe-tags are never in `modTags` (PoB does not count them): `gcMaybe`
  on the line, `maybe` in `linesOut`/`lineInfo` ("?" chips, `ModTag.unsure`),
  `unsure` in `affinityOut` (section NOT CERTAIN: not counted, not called
  free) and in a copied item's Affinity changes. What a piece carries for
  sure on one line is no question on another.
- The game's copy with Alt (`gcHeaders`: a line starting "{ ") is taken as
  written: nothing filled, "Increased" (the header's catalyst part) is no
  tag, a mod its header gives no tags has none (`gcNone`, kept in the
  build as `{tags:untagged}` by `rawOf`).
- MN's staff is sanctified (57% Cast Speed where the Alloy's mod gives 39
  to 47, 66% Extra Lightning where the tier gives 49 to 54). On a
  sanctified item (`item.sanctified`, PoB reads the "Sanctified" line)
  numbers say nothing about the mod: `settle` ignores ranges there, tiers
  or sizes of one mod count as one in `claims`, and `whyNoTier` says
  "sanctified" in place of "two mods?". `tierInfo` shows no tier read from a
  sanctified value unless the build names the mod (QA, 0.8.163: mana on
  kill stood as T2 28 to 35 where the game says T1 36 to 45, lowered;
  "+5 to Level of all Spell Skills" as "does not roll here" where it is
  T1 rolled 4). The same line on an item that is
  not sanctified keeps its "?". Test `pob_engine_counts_affinity_pieces_as_the_game`
  on `tests/pob2-builds/MN gear *.xml` (QA's rebuild of his gear from his
  pictures): 7 of 7 with the old amulet, 6 with the new, 8 with Cold on the
  body, the same pieces as in the game.

MN: "wo siehst du denn die cold tags? bau mir auch einen rechner für so
außergewöhnliche dinge ein", then "eine übersicht welche catalysten was
bringen ... anhand von einem gescannten ring oder amulet durchrechnen".
Plan in the project folder `poe2-rechner/plan.md`.

- `src/pob_gear.lua` (third file, after pob_judge.lua; shares `gc_parts`
  as `gc_gear`). PoB counts an Affinity ("Grants Greater Glacial
  Affinity", `data.affinities`) by `modLine.modTags` of each equipped
  item in the held weapon set (CalcSetup, `AffinityItem<tag>`), but a
  copy without Alt or a build from a code has no tags: every Affinity
  counted 0. `fill` gives an untagged line the tags of its mod (all of
  `data.itemMods` and `data.modJewel` by the line's shape; mods that can
  roll on the base first, single-line mods before hybrids, tags that all
  candidates share, "..._mod" origins left out). It runs after each
  `ParseRaw` while a build is open and on load (`afterLoad`). Filled lines
  carry `gcTags` and are **not written** by `BuildRaw`: read back with
  tags and a catalyst, PoB would raise them again (48% Cold Damage at 20%
  Cold quality became 57%). The advanced copy's own tags (`{ ... — Tag }`)
  PoB reads itself.
- Catalysts: PoB's own rule (Classes/Item.lua: quality `(100+q)/100` on
  lines with the catalyst's tag, read when the item is parsed). A line the
  game raised (text already raised, tags filled later) goes back to its
  own value (`unscaled`, rounded to the nearest) before the item is read
  again with another catalyst at the item's maximum quality (20 plus
  "+X% to Maximum Quality"). Each option's numbers come from `calcFunc`
  with the new item in the slot.
- `gearmath { item }`: pieces (held set) with tagged lines, other sets,
  jewels, affinities (steps on/off, `counted` = PoB has a rule, pieces
  that count and by which line, `loses`, `spare`, untagged pieces), other
  counts the build's lines use (corrupted, rarity, resistance mods), and a
  copied item with its catalysts and, where it fits, what it changes in
  the Affinities and the numbers per catalyst. `catalysts`: the 13.
- Catalyst prices: poe.ninja's exchange overview type `Breach` (the
  catalysts are there, not under Currency), asked while GEAR MATH shows,
  30 minutes (`needCatalystPrices`).
- Test: `pob_engine_does_gear_math` with MN's gear of 2026-12-27
  (`tests/pob2-gear/`, typed from his pictures) and his jewel. Demo:
  `planner-math` (build "Gear math test" with the Gold Ring copied),
  `math-tags`, `math-amulet`, `math-overview`.
- Open: whether the game counts weapon set II for Affinities (PoB counts
  only the held set; the tab says so).

### Round 2 (MN, 2026-12-27 15:14 to 15:20, on 0.8.139)

MN: "die tags und neben die lines die t stufe die range und mach noch
linien zu den lines die zusammen gehören", "die tags bekommen farben. die
lines bekommen trennlinien ... links muss eine aufschlüsselung an tags und
dem jeweiligen gear geben ... was ich austauschen kann und wo ich aufpassen
muss".

- Tiers and ranges: `tierInfo(item)` in pob_gear.lua. A rare's or magic
  item's explicit line is matched by shape and numbers against its pool
  (`item.affixes`, indexed once per pool) at its own value (a raised line
  goes back by the catalyst's quality first, `ownText`). Tier = rank by
  level among the pool's mods of the same group and type that can roll on
  the base (`GetModSpawnWeight > 0`). Mods PoB's build names
  (prefixes/suffixes) win. A mod of two lines counts only when both lines
  are there, and is taken over two single mods only when the item would
  otherwise have more than 3 prefixes or suffixes (1 on magic; "Can have N
  additional Crafted Modifier" adds N): a guess, said as one bracket. A
  unique's line shows the range in its own text.
- `itemView` (pob_engine.lua) calls `judge.lineInfo` (set by pob_gear.lua):
  every item card gets `tags`, `tier`, `tiers`, `range`, `mod` per line.
  `gc_parts` is cleared by pob_judge.lua, so use `judge`, not `gc_parts`.
- QML: `qml/poe2/ModLines.qml` draws lines with tier/range on the right,
  tag chips under them, a thin line between, a gold bracket for one mod's
  lines (moved next to each other). `qml/poe2/ModTag.qml` + `tags.js` are
  the shared chip and colour table, also used by the price check's item
  search (thread "Item-Suche und Bilder", PR #319); `Tags.shown` hides
  "_mod" origins and PoB's compound tags (cold_resistance, drop, ...).
- GEAR MATH left: Affinity cards (an empty one folded), each counted piece
  with every line that carries the tag and "KEEP COLD" (no spare: swapping
  it for a piece without the tag loses a step; two lines only protect
  against crafting one away) or "SPARE"; "FREE TO SWAP" for pieces without
  it; then `tagTable` (every tag × worn piece), counts, the gear by
  ModLines. Demos `math-grid`, `math-character`.
- Catalyst on it now: compared at its own quality; max quality is at least
  the current one (MN's build from a code lacked "+20% to Maximum Quality",
  so his Sibilant amulet showed "+4 → 3, -13% DPS" at 20%).
- The tab row goes under the title when the window is too narrow
  (`head.twoRows`); BuildTabs' note wraps instead of being cut.
