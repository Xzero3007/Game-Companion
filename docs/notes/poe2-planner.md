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
