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
- Over the tree: a coloured line beside the gold one means both have it; only
  points the open build lacks get rings.
- `PlannerCompare.qml` (COMPARE): skills, gear and notables side by side; one
  click takes a gem, a skill or a piece over, Undo gives it back.

## STRONGER and CONFIG

- `StepPane.qml`, `GemRow.qml`: each proposal as three pictures, now, do this,
  result. A tree proposal goes step by step (`retree` steps carry `delta`).
- CONFIG: each setting says what it asks (`ASKS`, else PoB's note) and what it
  brings (`configworth { section }`); the ones that change nothing are folded
  away.
- The adviser also lists skills only a unique grants (`wornWith`), with the
  unique named.

## Looking at it without a game

`GC_POB_BUILDS=<folder>` with several builds; `GC_DEMO`: `planner-tree`,
`tree-find=<words>`, `tree-best=<stat>`, `tree-on=<id>`, `planner-compare`,
`over=<file>` (more than once), `over-focus=theirs`. The kit's pictures need
some 20 s in a debug build.
