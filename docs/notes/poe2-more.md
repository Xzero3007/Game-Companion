# Path of Exile 2: looking things up, over the game, builds, class look

Built 2026-12-23 after the design canvas NDScNox8VppB4MNdxPTLA3 (ideas from
9SKY Overlay, GPL-3.0-only: only ideas, except `value.ts`, see poe2.md). MN
said yes to all of it ("Ja, mit Spickzetteln"), out are the trade window,
the speedrun timer and drawing over the game.

**Shared.** `HeadText`, `NoteText`, `NumberText`, `WindowTabs`, `FindField`
are the small QML parts of these windows. Never name an id `left`, `right`,
`top`...: inside a delegate `left.width` is the Item's own anchor line, so
the width was 0 and a Column laid nothing out (the roadmap's lists stood on
top of each other). The game row's further buttons are
`Main.poe2Extras` / `togglePoe2(id)`.

**Reference window** (`ReferenceStore/Window`, `referencekit.js`; plugin
`poe2.reference`, button "Refs"): the abyssal lords' mods per item class
(from craft.json), instilling (958 passives with their three emotions, by
name, effect or the emotions owned; priced by poe.ninja), rune rewards (a
few letters per rune, the dearest first). With a kept build the engine says
what each line brings (`lines`, `anoint`; about 7 s for all passives, only
on "Best for my build"). Data: `data/poe2/reference.json`, built by
`tools/poe2-reference/build.py` from a saved poe2db.tw page and PoB's quest
data. Demos `reference`, `reference,instilling`, `reference,runes`.

**Roadmap** (`RoadStore/Window/Strip`, `roadkit.js`; `poe2.roadmap`): the
campaign's 96 areas and 27 lasting rewards, followed by the game's log
(areas, level-ups; the session tracker's watcher, never chat). Resistances
come from the planner's brief minus the act's penalty (`RD.PENALTY`, PoB's
list). The strip shows only in campaign areas. Demos `roadmap`,
`roadmap-strip`.

**Uncut gems, worn gear, worth holding.** `GemWorth.qml` in the price check
(engine `uncut`); "Read my gear" in the planner opens `GearReader.qml`:
every Ctrl+C goes into the build's slot, the price check stays shut
(`PriceStore.quiet`); `HoldingView.qml` is the RATES page's second tab
(`ninja.ts` `holding`: the week's change against how much is traded).
Demos `gear`, `price,rates,holding`.

**Cheat sheets** (`SheetsStore/Window`; `poe2.sheets`, key Alt+V, shortcut
`poe2-sheets`): resistances per act, lasting rewards, waystones in short
with the mods the build should avoid (the waystone checker's advice), own
notes and pictures (`~/.local/share/game-companion/poe2/session/sheets.json`,
pictures in `.../poe2/sheets`). A copied picture is read from the Wayland
clipboard only on the button, which works only unlocked (only the surface
with the keyboard may read it). Demos `sheets`, `sheets-rewards`,
`sheets-waystones`, `sheets-notes`.

**Ring** (`qml/HudRing.qml`; key Alt+X, shortcut `poe2-ring`; since the evening
of 2026-12-23 on the desktop and in every game, MN: the game's windows in the
inner ring, Game Companion's in the outer one, without a game's module one ring;
parts per game in `gamekeys.js` `INSIDE`/`OUTSIDE`, chosen in Settings →
Shortcuts): Wayland tells no app where the mouse is outside its own windows, so
`Apps.askPointer` runs a one-off KWin script (`apps::pointer_body`,
`workspace.cursorPos`, read only); its answer places the ring, after 300 ms
without one it opens in the middle of the screen. One surface of up to 612 px, no
animation, takes clicks also while locked, gone after a click. Demo `ring`.
Not testable offscreen: the pointer's place (needs KWin).

**Loot filter helper** (`src/poe2_filter.rs`, `FilterStore/Window`,
`filterkit.js`; `poe2.filter`): while its window shows, Ctrl+C goes to it.
`explain` reads the filter as the game does (first block that fits,
`Continue`), taking the item as it lay on the ground (unidentified, area
level = item level); a condition a copied item cannot answer is named
("may decide first"). Own rules stand on top of the file between two marks,
each with a `# gc {json}` line so it can be replaced or removed; bases come
before whole classes. Before every write a copy goes to
`~/.local/share/game-companion/poe2/filters/<name>-<hash>/` (the first one
stays for good, 30 more), and undo works only while nothing else changed
the file. A filter followed on the website (`OnlineFilters`) is never
written: a copy "<name> (Game Companion).filter" gets the rule. This is the
only file of the game ever written. The filters are looked for in each Steam
library's prefix (compatdata/2694490) and ~/Games; `GC_POE2_FILTERS=<dir>`
for tests. `/reloaditemfilter` is only put on the clipboard. Demo `filter`.
Unchecked in the real game: the `item_filter=` line in
poe2_production_Config.ini.

**Builds found and followed** (`FollowStore`, `PlannerBuilds.qml`, the
planner's BUILDS tab: Find / Follow / My builds). The sites open in the
browser on a click (`poe2_files::site_ok`); taken over is what the person
copied (a PoB code, or a link of maxroll.gg, pobb.in or poe.ninja, whose raw
code is loaded once: `code_address`) or a build file (`.build`, the game's
own Build Planner format that Mobalytics offers) picked in the desktop's
file dialog (XDG portal). A code copied in Brave does not come through the
XWayland watcher (KWin owns that clipboard), so a button reads it. Engine
commands: `look` (a build is examined, the open one put back; undo starts
anew), `keep`, `ahead` (own character against the followed plan), `takeall`.
`fromGuide` reads a `.build`: points by `stringId`, gems by `gameId`. The
followed plan is kept in `.../poe2/session/follow.json`; the price check
names what the build wears in the slot, the roadmap its next point or gem.
"Update <name>" puts what was copied in the place of one of the person's own
builds of that class, theirs first, whichever is open (`FollowStore.renewable`,
`PlannerStore.renew`; since 2026-12-24, before only the open one, and the other
button always made a second build). Demos `planner-find`, `planner-follow`.

**Class look** (`ClassLook.qml`, `LookHeader.qml`, `data/poe2/looks.json`
from `tools/poe2-looks/build.py`): while PoE 2 runs, the accent is the
ascendancy's (`Companion.classAccent`, read by `Theme.accent()`,
`accentLight()`, `tint(alpha)`: functions since then), and the price check
carries the class's picture. The pictures are Path of Building's
(`background-<class>.webp`, 300 to 600 KB), fetched once from its GitHub at
a fixed commit and kept in `~/.cache/game-companion/poe2/classes`. Off under
Settings → Plugins → Path of Exile 2 "Class look". Demo
`price,gloves,results,look=Stormweaver`.

**A build's page, your character fixed** (MN, 2026-12-24; copy flow
2026-12-27). Each build may keep its page (settings `plannerPages`, by
file, moves on rename), set by "Link its page" (a copied address,
`poe2_files::build_page_ok`). My builds, the Follow page and the tabs' row
offer "Update from its page" and "Open its page" (`Poe2Files.openBuildPage`,
xdg-open, only on the click). Update (`FollowStore.openToUpdate`) opens the
page and waits up to 10 minutes for a Path of Building code in the
clipboard that differs from the one there before (looked at every 1.5 s,
on this PC only; on Wayland the planner sees a new clipboard only once it
has the focus again, so the note says to click back into it). Then the
tabs' row asks "Code copied: update X (my character)?" (`offer`, Update /
Not now); Update renews that file in place: `planner.renew(code, file,
notMine)`, a followed build through `keep { replace }` and `setFollow`.
The character (`plannerMine`) opens whenever the planner starts and
changes only by "Make this my character" (asked twice); an update never
marks it (it did, and MN's mark moved while comparing). `renew` first
compares the code with the file (`look` and `peek`): under 60 % of the
points alike it is held back (`renewDoubt`, "Update anyway" / "Leave it";
MN's own build was overwritten with a copied code of another character).
Tabs: MY CHARACTER first, FOLLOWING second. Check: `GC_DEMO=planner,
own-builds,copy-update` shows the offer for the character.
