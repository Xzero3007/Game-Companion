.pragma library
.import "guide-castles.js" as Castles
.import "guide-atlas.js" as Atlas
.import "guide-leagues.js" as Leagues
.import "guide-trials.js" as Trials
.import "guide-character.js" as Character
.import "guide-town.js" as Town
.import "guide.js" as Crafting

// The GUIDE window's contents (MN, 2027-01-02: every system of Path of
// Exile 2 explained in the app, with pictures, steps and something to click).
// The pages are in guide*.js; here they are put in groups, found and searched.
//
// A page: { id, title, pic, lead, blocks }. A picture is an item's English
// name (the price check's kit knows its address) or "@id" for one shipped in
// assets/poe2/guide. A block is one of
//   { h }, { p }, { note }          a heading, a text, small print
//   { recipe: [...] }               pictures in a row: an item, "+", ">", "|",
//                                   or "#Text" for a state in a box
//   { rows: [[pic, "text"]] }       or [pic, "Name", "text"]
//   { cards: [[pic, "Name", "text"]] }  the same, side by side
//   { steps: [["Title", "text"]], scene: { h, nodes, links } }
//                                   numbered steps; a node [x %, y %, pic,
//                                   label, [its steps]] lights up with them
//   { pick: [["Label", pic, "lead", rows]] }  one of several, on a click
//   { grid: [["FRONT", pic, ...], ["BACK", ...]] }  a line-up of troops
//   { compass: [["NW", pic, "text"]] }
//   { shot, note }                  a picture from the game with its caption
//   { waves: 7 }                    the Simulacrum's shards to try out
//   { video: [[YouTube id, title, channel, length, language, note, start s]] }
//   { go: [[page or "win:" and a window of PoE 2, "text"]] }
//   { unsure: ["..."] }             what is not confirmed

var GROUPS = [
    { id: "castles", title: "Castles", about: "New in this league", topics: Castles.TOPICS },
    { id: "atlas", title: "Atlas and maps", about: "After the campaign", topics: Atlas.TOPICS },
    { id: "leagues", title: "League mechanics", about: "What you meet in maps", topics: Leagues.TOPICS },
    { id: "trials", title: "Trials and bosses", about: "Ascendancy, keys, last enemies", topics: Trials.TOPICS },
    { id: "character", title: "Your character", about: "Skills, tree, defences", topics: Character.TOPICS },
    { id: "town", title: "Town and trade", about: "Gold, trading, stash, playing together", topics: Town.TOPICS },
    { id: "crafting", title: "Crafting", about: "Making items better", topics: Crafting.TOPICS }
]

/// The page with this id, or null.
function topic(id) {
    for (var g = 0; g < GROUPS.length; g++) for (var t = 0; t < GROUPS[g].topics.length; t++)
        if (GROUPS[g].topics[t].id === id) return GROUPS[g].topics[t]
    return null
}
/// The id of the group a page is in ("" for none).
function groupOf(id) {
    for (var g = 0; g < GROUPS.length; g++) for (var t = 0; t < GROUPS[g].topics.length; t++)
        if (GROUPS[g].topics[t].id === id) return GROUPS[g].id
    return ""
}
/// The page before (-1) or after (1) this one, or null.
function beside(id, step) {
    var all = []
    for (var g = 0; g < GROUPS.length; g++) all = all.concat(GROUPS[g].topics)
    for (var i = 0; i < all.length; i++) if (all[i].id === id) return all[i + step] || null
    return null
}

/// Calls `pic(name)` for every picture and `text(words)` for every text of a
/// block.
function walk(block, pic, text) {
    var rows = function (list) { for (var i = 0; i < list.length; i++) { pic(list[i][0]); for (var k = 1; k < list[i].length; k++) text(list[i][k]) } }
    var i
    if (block.h) text(block.h)
    if (block.p) text(block.p)
    if (block.note) text(block.note)
    if (block.recipe) for (i = 0; i < block.recipe.length; i++) {
        var part = block.recipe[i]
        if (part.charAt(0) === "#") text(part.slice(1))
        else if (part !== "+" && part !== ">" && part !== "|") pic(part)
    }
    if (block.rows) rows(block.rows)
    if (block.cards) rows(block.cards)
    if (block.steps) for (i = 0; i < block.steps.length; i++) { text(block.steps[i][0]); text(block.steps[i][1]) }
    if (block.scene) for (i = 0; i < block.scene.nodes.length; i++) pic(block.scene.nodes[i][2])
    if (block.pick) for (i = 0; i < block.pick.length; i++) { text(block.pick[i][0]); pic(block.pick[i][1]); text(block.pick[i][2]); rows(block.pick[i][3] || []) }
    if (block.grid) for (i = 0; i < block.grid.length; i++) for (var n = 1; n < block.grid[i].length; n++) pic(block.grid[i][n])
    if (block.compass) for (i = 0; i < block.compass.length; i++) { pic(block.compass[i][1]); text(block.compass[i][2]) }
    if (block.unsure) for (i = 0; i < block.unsure.length; i++) text(block.unsure[i])
}

/// Every item the pages show a picture of (shipped pictures left out).
function names() {
    var out = [], seen = {}
    var add = function (n) { if (n && n.charAt(0) !== "@" && !seen[n]) { seen[n] = true; out.push(n) } }
    for (var g = 0; g < GROUPS.length; g++) for (var t = 0; t < GROUPS[g].topics.length; t++) {
        var page = GROUPS[g].topics[t]
        add(page.pic)
        for (var b = 0; b < page.blocks.length; b++) walk(page.blocks[b], add, function () { })
    }
    return out
}

/// The pages that have every word of `query`: [{ id, title, pic, line }], the
/// ones with it in the title first. `line` is the text it was found in.
function search(query) {
    var words = String(query).toLowerCase().split(/\s+/).filter(function (w) { return w.length > 0 })
    if (words.length === 0) return []
    var has = function (text) { var t = text.toLowerCase(); return words.every(function (w) { return t.indexOf(w) >= 0 }) }
    var out = []
    for (var g = 0; g < GROUPS.length; g++) for (var t = 0; t < GROUPS[g].topics.length; t++) {
        var page = GROUPS[g].topics[t]
        var texts = [page.title, page.lead], names = []
        for (var b = 0; b < page.blocks.length; b++) walk(page.blocks[b],
            function (n) { if (n && n.charAt(0) !== "@") names.push(n) }, function (x) { texts.push(x) })
        var all = texts.concat(names)
        if (!has(all.join(" "))) continue
        var line = ""
        for (var i = 1; i < all.length && line === ""; i++) if (has(all[i])) line = all[i]
        for (i = 1; i < all.length && line === ""; i++) if (all[i].toLowerCase().indexOf(words[0]) >= 0) line = all[i]
        out.push({ id: page.id, title: page.title, pic: page.pic, line: line, rank: has(page.title) ? 0 : line.length > 0 && has(line) ? 1 : 2 })
    }
    return out.sort(function (a, b) { return a.rank - b.rank })
}

var LANGUAGES = { de: "German", es: "Spanish", pt: "Portuguese" }
/// What stands under a video's title.
function videoLine(v) {
    var parts = [v[2]]
    if (v[3]) parts.push(v[3])
    if (LANGUAGES[v[4]]) parts.push("in " + LANGUAGES[v[4]])
    if (v[5]) parts.push(v[5])
    return parts.join(" · ")
}

/// Where a drawing's places go on a board `width` wide: { height, at: [[x, y]] }
/// (the middle of each picture, 52 px, its label under it). The highest
/// place is at the top, the lowest at the bottom.
function board(scene, width) {
    var low = 100, high = 0, under = 56, i, n = scene ? scene.nodes : []
    for (i = 0; i < n.length; i++) { low = Math.min(low, n[i][1]); high = Math.max(high, n[i][1]); if (n[i][3].length > 15) under = 71 }
    var height = n.length === 0 ? 0 : high > low ? scene.h + 24 : 38 + under
    var at = []
    for (i = 0; i < n.length; i++) at.push([56 + (width - 112) * n[i][0] / 100, high > low ? 38 + (height - 38 - under) * (n[i][1] - low) / (high - low) : 38])
    return { height: height, at: at }
}

/// The Simulacrum's shards: what the choices before waves 2 to 7 ("a", "p",
/// "e" or "") add to wave `wave` (1 to 7).
function wave(choices, wave) {
    var n = { a: 0, p: 0, e: 0 }
    for (var i = 0; i < wave - 1; i++) if (n[choices[i]] !== undefined) n[choices[i]]++
    return n
}
