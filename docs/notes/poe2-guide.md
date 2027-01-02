# PoE 2: the GUIDE window

MN, 2027-01-02: a separate area that explains **every** system of the game,
"wirklich alles bebildert", in the way of the Simulacrum page (pictures,
steps, something to click, what is not confirmed at the end); all texts in
English; the crafter's guide moves in; videos linked. MN could not find the
old guide behind Craft → Guide, so it has its own button GUIDE in the PoE 2
row (plugin `poe2.guide`, also in the ring and as a game key's action).

## Parts

- `GuideStore.qml`: which page shows, back, the search text. `GuideWindow.qml`:
  search and groups on the left, the start page (a tile per page) or a page.
- `guidekit.js`: the seven groups, `topic`, `beside`, `search`, `names`,
  `board` (where a drawing's places go) and the list of block kinds (read its
  head before writing a page). The pages: `guide-castles.js`,
  `guide-atlas.js`, `guide-leagues.js`, `guide-trials.js`,
  `guide-character.js`, `guide-town.js`, and `guide.js` (crafting).
- `GuideBlock.qml` draws one block; the bigger kinds have their own file:
  `GuideSteps` (steps with a drawing that lights up), `GuidePick`,
  `GuideCards`, `GuideRows`, `GuideWaves` (the Simulacrum's shards to try).
- `GuidePicture.qml`: a picture is an item's English name (the price check's
  kit and `Poe2.icon`, as everywhere) or `"@id"`, a file in
  `assets/poe2/guide`, shipped with the app (build.rs takes the whole folder).
- Videos play in the YouTube window (`Main.playYoutube`): no link out, no
  new host. A video's entry may start at a second (kept places win).
- `go` leads to another page or `win:<plugin id>`; buttons to windows that
  are switched off are left out (`GuideWindow.off`).

## Writing a page

- Short, plain words: MN does not know many of the game's terms. Explain a
  term the first time. Every row, card and place has a picture.
- Never a number that is not confirmed: put it under `unsure`. No advice on
  MN's own gear.
- A QML id must not have the name of a property it uses (`id: cards` with
  `property var cards` left every card empty; `deck` now).
- `node tools/poe2-guide-test.js` checks: every picture exists, every shipped
  picture is used, links lead somewhere, video entries are complete, each
  step lights up something, nothing in a drawing lies on anything else (at
  the window's own and its smallest width).
- Demos: `GC_DEMO=guide`, `guide=simulacrum`, `guide=simulacrum+600` (that
  far down); the first run fetches the item pictures, so
  `GC_SCREENSHOT_DELAY=9000`.

## Facts and pictures

- Looked up on 2027-01-02 for 1.0.1: the game's texts on poe2db.tw (league,
  castles, keywords, map content), the 1.0 patch notes, Maxroll's guides.
  Crafting: see `poe2.md`. Where they disagree the page says so.
- Shipped pictures: the game's map signs, temple rooms, trial mods, troop
  portraits and medallions (Grinding Gear Games, from cdn.poe2db.tw), 72 to
  80 px; credited at the foot of every page. The Simulacrum pictures are cut
  from MN's own screenshot.
- After a league change: castles (`guide-castles.js`), the first video of
  each page and "Made for 0.5" notes are what ages first. Each video id was
  checked with YouTube's oembed answer.
