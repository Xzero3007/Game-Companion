.pragma library

// The PoE 2 waystone checker's rules (MN, 2026-12-20: "a page where I click
// the mods I want and the mods I don't, and a regex comes out for my
// waystone stash"; plan poe2-waystones/plan.md in the project folder).
// The mods come from poe2db.tw (data/poe2/waystones.json,
// tools/poe2-waystones/build.py). The game's stash search matches the
// text the game shows, case ignored: each "quoted" term must match, a term
// that starts with ! must not, | is "or". Every mod gets the shortest piece
// of its text that no other waystone line holds, so the terms stay short
// (the search box takes 250 characters, by the guides of 2026). A waystone
// copied in the game (Ctrl+C, nothing is sent to the game) is checked by
// running the same terms over its text. No Qt here: tested by
// tools/poe2-waystones-test.js. Index loops only (Qt's JavaScript crashed in
// array iterators, 0.8.43).

/// The stash search box's limit (guides, May 2026; settable in the window).
var LIMIT = 250

/// The waystone's own values (the lines above the item level) that a
/// minimum can be set for: key, the label the game shows, the window's name.
var VALUES = [
    ["pack", "Pack Size", "Pack size"],
    ["rarity", "Item Rarity", "Item rarity"],
    ["drop", "Waystone Drop Chance", "Waystone drops"],
    ["magic", "Magic Monsters", "Magic monsters"],
    ["rare", "Rare Monsters", "Rare monsters"]
]

// Text every waystone shows besides its mods: a mod's piece must not be in it.
var FIXED = [
    "Item Class: Waystones", "Rarity: Normal", "Rarity: Magic", "Rarity: Rare", "Waystone (Tier #)",
    "Revives Available: # (augmented)", "Pack Size: +#% (augmented)", "Magic Monsters: +#% (augmented)",
    "Rare Monsters: +#% (augmented)", "Waystone Drop Chance: +#% (augmented)", "Item Rarity: +#% (augmented)",
    "Monster Rarity: +#% (augmented)", "Monster Effectiveness: +#% (augmented)", "Item Level: #",
    "Can be used in a Map Device, allowing you to enter a Map. Waystones can only be used once.",
    "Corrupted", "Unidentified", "Unscalable Value"
]

// The shortest piece: four letters (three hit a rare waystone's random
// name, such as "ure" in "Torture", too often).
var MIN_PIECE = 4

function lower(s) { return String(s || "").toLowerCase() }

/// A line's text parts without its numbers, lower case.
function parts(line) {
    const out = []
    const bits = lower(line).split(/[#+\-]+|\d+/)
    for (let i = 0; i < bits.length; i++) {
        const b = bits[i].replace(/^[\s%]+|[\s%]+$/g, "")
        if (b) out.push(b)
    }
    return out
}

/// Whether a piece is safe in the stash search without escaping.
function plain(p) { return /^[a-z][a-z',]*[a-z]$/.test(p) || /^[a-z]{2}[a-z ',]*[a-z]{2}$/.test(p) && !/ [a-z]? /.test(p) && !/(^|[^a-z])[a-z] |[^a-z][a-z]$| [a-z]($|[^a-z])/.test(p) }

/// Works out each mod's piece (its shortest text found in no other line)
/// and returns the data with `piece` set; called once when the data loads.
function prepare(data) {
    const mods = data.mods
    const others = function (skip) {
        const all = []
        for (let i = 0; i < FIXED.length; i++) all.push(lower(FIXED[i]))
        for (let i = 0; i < mods.length; i++) {
            if (i === skip) continue
            for (let k = 0; k < mods[i].lines.length; k++) all.push(lower(mods[i].lines[k]))
        }
        return all
    }
    // A piece across a space costs three letters more and needs two letters
    // on each side: a rare waystone's random name is two words, and "ed c"
    // (increased Critical) was found in "Blasted Control".
    const cost = function (p) { return p.length + (p.indexOf(" ") >= 0 ? 3 : 0) }
    const pick = function (m, rest) {
        let best = ""
        // The first line names the mod; later lines only if it has none.
        for (let l = 0; l < m.lines.length && !best; l++) {
            const ps = parts(m.lines[l])
            for (let p = 0; p < ps.length; p++) {
                const text = ps[p]
                for (let len = MIN_PIECE; len <= text.length; len++) {
                    if (best && len > cost(best)) break
                    for (let at = 0; at + len <= text.length; at++) {
                        const cand = text.substr(at, len)
                        if (!plain(cand)) continue
                        if (best && cost(cand) >= cost(best)) continue
                        let clash = false
                        for (let r = 0; r < rest.length && !clash; r++) if (rest[r].indexOf(cand) >= 0) clash = true
                        if (!clash) best = cand
                    }
                }
            }
        }
        return best
    }
    for (let i = 0; i < mods.length; i++) {
        const m = mods[i]
        m.text = m.lines.join(" / ")
        m.piece = pick(m, others(i))
        m.alsoIn = []
        if (m.piece) continue
        // Its whole text is a line of another mod too ("Area contains #
        // additional Abysses"): a piece that leaves out only those lines,
        // and the other mods it also finds are named.
        const own = {}
        for (let k = 0; k < m.lines.length; k++) own[lower(m.lines[k])] = true
        const rest = others(i)
        const kept = []
        for (let r = 0; r < rest.length; r++) if (!own[rest[r]]) kept.push(rest[r])
        m.piece = pick(m, kept)
        for (let j = 0; j < mods.length; j++) {
            if (j === i || !m.piece) continue
            for (let k = 0; k < mods[j].lines.length; k++) if (lower(mods[j].lines[k]).indexOf(m.piece) >= 0) { m.alsoIn.push(mods[j].id); break }
        }
    }
    data.byId = {}
    for (let i = 0; i < mods.length; i++) data.byId[mods[i].id] = mods[i]
    return data
}

/// A pattern for whole numbers of at least `n` (up to three digits).
function atLeast(n) {
    n = Math.max(0, Math.floor(n))
    const s = String(n)
    const alts = []
    for (let i = 0; i < s.length; i++) {
        const d = Number(s[i])
        const last = i === s.length - 1
        const from = last ? d : d + 1
        if (from > 9) continue
        const set = from === 9 ? "9" : from === 0 ? "\\d" : "[" + from + "-9]"
        let tail = ""
        for (let k = i + 1; k < s.length; k++) tail += "\\d"
        alts.push(s.substr(0, i) + set + tail)
    }
    // Longer numbers, up to three digits.
    for (let l = s.length + 1; l <= 3; l++) {
        let more = "[1-9]"
        for (let k = 1; k < l; k++) more += "\\d"
        alts.push(more)
    }
    return alts.length === 1 ? alts[0] : "(" + alts.join("|") + ")"
}

/// A value's label piece: the shortest end of "<label>: +" no other line has.
function valuePiece(label) {
    const whole = lower(label) + ": +"
    const corpus = []
    for (let i = 0; i < FIXED.length; i++) if (lower(FIXED[i]).indexOf(lower(label) + ":") !== 0) corpus.push(lower(FIXED[i]).replace("#", ""))
    for (let len = 4; len <= whole.length; len++) {
        const cand = whole.substr(whole.length - len)
        if (cand[0] === " ") continue
        let clash = false
        for (let r = 0; r < corpus.length && !clash; r++) if (corpus[r].indexOf(cand) >= 0) clash = true
        if (!clash) return cand
    }
    return whole
}

/// A choice in today's shape: { must: { id: true }, should: { id: true },
/// avoid: { id: true }, … }. Until 0.8.120 wanted mods were `want` with
/// one switch `wantAll` (MN, 2026-12-21: "ich muss einstellen können was
/// must und was should ist"); those become must (all) or should (one of).
function normal(sel) {
    sel = sel || {}
    if (!sel.want) return sel
    const out = JSON.parse(JSON.stringify(sel))
    const into = sel.wantAll ? "must" : "should"
    out.must = out.must || {}
    out.should = out.should || {}
    for (const id in sel.want) if (sel.want[id]) out[into][id] = true
    delete out.want
    delete out.wantAll
    return out
}

/// A mod's state in a choice: "must", "should", "avoid" or "".
function stateOf(sel, id) {
    return sel.must && sel.must[id] ? "must" : sel.should && sel.should[id] ? "should" : sel.avoid && sel.avoid[id] ? "avoid" : ""
}

/// The stash search text for a choice:
/// sel = { must: { id: true }, should: { id: true }, avoid: { id: true },
///         tierMin, tierMax, min: { pack: N, … }, corrupted: "any"|"yes"|"no" }.
/// Every must mod is a term of its own; the should mods are one "a|b"
/// term (one of them is enough); the avoided ones one "!a|b" term.
/// Returns { text, length, over, terms: [{ text, why }] }.
function regex(data, sel, limit) {
    sel = normal(sel)
    const terms = []
    const must = []
    const should = []
    const avoid = []
    for (let i = 0; i < data.mods.length; i++) {
        const m = data.mods[i]
        if (!m.piece) continue
        const st = stateOf(sel, m.id)
        if (st === "must") must.push(m.piece)
        else if (st === "should") should.push(m.piece)
        else if (st === "avoid") avoid.push(m.piece)
    }
    if (sel.corrupted === "no") avoid.push("corrupted")
    if (avoid.length) terms.push({ text: "\"!" + avoid.join("|") + "\"", why: "none of " + avoid.length })
    for (let i = 0; i < must.length; i++) terms.push({ text: "\"" + must[i] + "\"", why: "has" })
    if (should.length) terms.push({ text: "\"" + should.join("|") + "\"", why: "one of " + should.length })
    if (sel.corrupted === "yes") terms.push({ text: "\"corrupted\"", why: "corrupted" })
    const lo = Math.max(1, Math.floor(sel.tierMin || 1))
    const hi = Math.min(16, Math.floor(sel.tierMax || 16))
    if (lo > 1 || hi < 16) {
        const tiers = []
        for (let t = lo; t <= hi; t++) tiers.push(String(t))
        terms.push({ text: "\"tier (" + tiers.join("|") + ")\\)\"", why: "tier " + lo + "–" + hi })
    }
    for (let v = 0; v < VALUES.length; v++) {
        const n = sel.min ? Number(sel.min[VALUES[v][0]]) || 0 : 0
        if (n <= 0) continue
        terms.push({ text: "\"" + valuePiece(VALUES[v][1]).replace("+", "\\+") + atLeast(n) + "%\"", why: VALUES[v][2] + " ≥ " + n + "%" })
    }
    const list = []
    for (let i = 0; i < terms.length; i++) list.push(terms[i].text)
    const text = list.join(" ")
    const max = limit > 0 ? limit : LIMIT
    return { text: text, length: text.length, over: text.length > max, limit: max, terms: terms }
}

/// A mod's short name for plain words: its first line, numbers as "x".
function nameOf(m) { return m.lines[0].replace(/[+]?#/g, "x") }

/// What a choice asks of a waystone, in plain words (MN, 2026-12-21:
/// a waystone without a wanted mod was hidden and he could not see why):
/// [{ kind: "avoid"|"want"|"other", text }].
function describe(data, sel) {
    sel = normal(sel)
    const lists = { must: [], should: [], avoid: [] }
    for (let i = 0; i < data.mods.length; i++) {
        const st = stateOf(sel, data.mods[i].id)
        if (st) lists[st].push(nameOf(data.mods[i]))
    }
    const out = []
    if (lists.avoid.length) out.push({ kind: "avoid", text: "Hides waystones with any of: " + lists.avoid.join("; ") })
    if (lists.must.length) out.push({ kind: "must", text: "Must have " + (lists.must.length > 1 ? "all of: " : "") + lists.must.join("; ") })
    if (lists.should.length === 1) out.push({ kind: "should", text: "Must have (the only SHOULD): " + lists.should[0] })
    else if (lists.should.length) out.push({ kind: "should", text: "At least one of: " + lists.should.join("; ") })
    const lo = Math.max(1, Math.floor(sel.tierMin || 1))
    const hi = Math.min(16, Math.floor(sel.tierMax || 16))
    if (lo > 1 || hi < 16) out.push({ kind: "other", text: "Tier " + lo + " to " + hi })
    for (let v = 0; v < VALUES.length; v++) {
        const n = sel.min ? Number(sel.min[VALUES[v][0]]) || 0 : 0
        if (n > 0) out.push({ kind: "other", text: VALUES[v][2] + " at least " + n + "%" })
    }
    if (sel.corrupted === "yes") out.push({ kind: "other", text: "Corrupted only" })
    if (sel.corrupted === "no") out.push({ kind: "other", text: "Not corrupted" })
    return out
}

/// The text the stash search sees of a copied waystone: without the
/// advanced copy's headers, ranges and notes.
function shownText(text) {
    const lines = String(text || "").replace(/\r/g, "").split("\n")
    const out = []
    for (let i = 0; i < lines.length; i++) {
        let l = lines[i]
        if (/^\{.*\}$/.test(l.trim()) || l === "--------") continue
        l = l.replace(/\((-?\d+(\.\d+)?)-(-?\d+(\.\d+)?)\)/g, "").replace(/ — Unscalable Value$/, "")
        out.push(l)
    }
    return out.join("\n")
}

/// Runs one quoted term of the search over a text, as the stash does.
function termMatches(term, text) {
    let t = String(term)
    if (t[0] === "\"" && t[t.length - 1] === "\"") t = t.substr(1, t.length - 2)
    let not = false
    if (t[0] === "!") { not = true; t = t.substr(1) }
    let hit
    try { hit = new RegExp(t, "i").test(text) } catch (e) { return false }
    return not ? !hit : hit
}

/// Reads a copied waystone: null if it is none.
function parseWaystone(text) {
    const s = String(text || "").replace(/\r/g, "")
    if (!/^Item Class: Waystones/m.test(s)) return null
    const it = { tier: 0, rarity: "", values: {}, corrupted: /^Corrupted$/m.test(s), lines: [], text: shownText(s), name: "" }
    const r = /^Rarity: (\w+)/m.exec(s)
    if (r) it.rarity = r[1]
    const t = /Waystone \(Tier (\d+)\)/.exec(s)
    if (t) it.tier = Number(t[1])
    for (let v = 0; v < VALUES.length; v++) {
        const m = new RegExp("^" + VALUES[v][1] + ": \\+?(-?\\d+)%", "m").exec(s)
        if (m) it.values[VALUES[v][0]] = Number(m[1])
    }
    const head = s.split("\n")
    for (let i = 0; i < head.length; i++) if (/^Rarity:/.test(head[i])) { it.name = (head[i + 1] || "").trim(); break }
    // The mod lines: the block after the item level, up to the flavour text.
    const blocks = s.split("--------")
    let after = false
    for (let b = 0; b < blocks.length; b++) {
        const block = blocks[b].trim()
        if (/^Item Level:/m.test(block)) { after = true; continue }
        if (!after || !block) continue
        if (/^Can be used in a Map Device/.test(block) || /^Corrupted$/.test(block) || /^Unidentified$/.test(block)) continue
        const ls = shownText(block).split("\n")
        for (let i = 0; i < ls.length; i++) if (ls[i].trim()) it.lines.push(ls[i].trim())
        break
    }
    return it
}

/// Which mod a shown line belongs to (its piece is in it), or null.
function modOf(data, line) {
    const l = lower(line)
    let shared = null
    for (let i = 0; i < data.mods.length; i++) {
        const m = data.mods[i]
        if (!m.piece || l.indexOf(m.piece) < 0) continue
        if (m.alsoIn.length === 0) return m
        if (!shared) shared = m
    }
    return shared
}

/// Checks a copied waystone against a choice: { fits, rows: [{ line, id,
/// state: "want"|"avoid"|"" , bad }], missing: [wanted ids not there],
/// failed: [the search terms it fails, with why] }. `advice` marks what
/// does not fit the build.
function check(data, sel, item, advice, limit) {
    sel = normal(sel)
    const rows = []
    const there = {}
    for (let i = 0; i < item.lines.length; i++) {
        const m = modOf(data, item.lines[i])
        if (m) there[m.id] = true
        rows.push({ line: item.lines[i], id: m ? m.id : "",
                    state: m ? stateOf(sel, m.id) : "",
                    bad: m && advice && advice[m.id] ? advice[m.id] : null })
    }
    const missing = []
    for (const id in (sel.must || {})) if (sel.must[id] && !there[id]) missing.push(id)
    // The should mods: one of them is enough, so they are missing only all together.
    let anyShould = false
    let shouldCount = 0
    for (const id in (sel.should || {})) if (sel.should[id]) { shouldCount++; if (there[id]) anyShould = true }
    if (shouldCount > 0 && !anyShould) for (const id in sel.should) if (sel.should[id]) missing.push(id)
    const r = regex(data, sel, limit)
    const failed = []
    for (let i = 0; i < r.terms.length; i++) if (!termMatches(r.terms[i].text, item.text)) failed.push(r.terms[i])
    return { fits: failed.length === 0, rows: rows, missing: missing, failed: failed }
}

// ---------------------------------------------------------------- the build

/// What a build is like, for the advice: { es, elemental, crit, curses,
/// regen, mana, cooldown, minions } (all bool). Read from
/// the build planner's brief, or set by hand in the window.
var TRAITS = [
    ["es", "Energy shield"], ["elemental", "Elemental damage"], ["crit", "Critical hits"],
    ["curses", "Uses curses"], ["regen", "Life regeneration"], ["mana", "Spells cost mana"],
    ["cooldown", "Cooldown skills"], ["minions", "Minions"]
]

/// Builds the traits from the planner's brief: { stats: { key: value },
/// gems: [names], ascendancy, cls }.
function traitsOf(brief) {
    const t = {}
    if (!brief || !brief.stats) return t
    const s = brief.stats
    const life = Number(s.Life) || 0
    const es = Number(s.EnergyShield) || 0
    t.es = es > 0 && es >= life * 0.5
    t.crit = (Number(s.CritChance) || 0) >= 25
    t.regen = life > 0 && (Number(s.LifeRegenRecovery) || 0) >= life * 0.03
    const gems = (brief.gems || []).join("|")
    t.curses = /Despair|Enfeeble|Vulnerability|Elemental Weakness|Temporal Chains|Conductivity|Flammability|Hypothermia|Punishment|Curse/.test(gems)
    t.elemental = /Stormweaver|Elementalist|Chronomancer/.test(brief.ascendancy || "") || /Spark|Arc\b|Lightning|Frost|Ice |Ice$|Cold|Fire|Flame|Comet|Storm|Snap|Incinerate|Freezing|Glacial|Shock|Thunder|Volt|Frozen|Galvanic|Eye of Winter|Solar|Ember|Orb of Storms/.test(gems)
    t.mana = /Sorceress|Witch/.test(brief.cls || "") || (Number(s.Mana) || 0) > life
    t.minions = /Skeleton|Raise|Zombie|Minion|Spectre|Golem/.test(gems)
    return t
}

/// What does not fit: { id: { level: "bad"|"warn", why } }. Some mods are
/// hard on every build; the traits add the build's own.
function advice(data, traits, stats) {
    traits = traits || {}
    stats = stats || {}
    const out = {}
    const res = []
    if (stats.FireResist !== undefined) res.push("fire " + Math.round(stats.FireResist), "cold " + Math.round(stats.ColdResist), "lightning " + Math.round(stats.LightningResist))
    const rules = [
        [/less Recovery Rate of Life and Energy Shield/, traits.es || traits.regen ? "bad" : "warn", traits.es ? "Your energy shield recovers slower" : traits.regen ? "Your life regeneration is lower" : "Life and energy shield recover slower"],
        [/maximum Player Resistances/, "bad", "Lower maximum resistances: elemental hits get through" + (res.length ? " (yours: " + res.join(", ") + ")" : "")],
        [/Cursed with Elemental Weakness/, "bad", "Lowers your elemental resistances all map long"],
        [/Monster Elemental Resistances/, traits.elemental ? "bad" : "", "Your elemental damage does less"],
        [/increased Ailment Threshold/, traits.elemental ? "bad" : "", "Shock, chill and freeze build up slower on monsters"],
        [/Monster Damage Penetrates/, "warn", "Elemental hits ignore part of your resistances"],
        [/reduced Extra Damage from Critical Hits/, traits.crit ? "bad" : "", "Your critical hits do less"],
        [/less effect of Curses on Monsters/, traits.curses ? "bad" : "", "Your curses are weaker"],
        [/less Cooldown Recovery Rate/, traits.cooldown ? "bad" : "", "Your cooldown skills come back slower"],
        [/Cursed with Temporal Chains/, "warn", "Slower casting, moving and recovery"],
        [/Cursed with Enfeeble/, "warn", "You deal less damage"],
        [/reduced Flask Charges/, "warn", "Fewer flask charges"],
        [/Mana Siphoning Ground/, traits.mana || traits.es ? "bad" : "warn", "The ground drains your mana"],
        [/deal no damage for/, "bad", "You deal no damage 3 seconds out of 10"],
        [/less Movement and Skill Speed for each time/, "bad", "Every skill you use slows you"],
        [/Marked for Death/, "warn", "After a rare or unique dies you take more damage"],
        [/Extra Chaos/, stats.ChaosResist !== undefined && stats.ChaosResist < 0 ? "bad" : "", "Your chaos resistance is " + Math.round(stats.ChaosResist || 0) + "%"],
        [/Monsters gain .* Extra maximum Energy Shield/, traits.elemental ? "warn" : "", "Monsters take longer to kill"]
    ]
    for (let i = 0; i < data.mods.length; i++) {
        const m = data.mods[i]
        for (let r = 0; r < rules.length; r++) {
            if (!rules[r][1] || !rules[r][0].test(m.text)) continue
            out[m.id] = { level: rules[r][1], why: rules[r][2] }
            break
        }
    }
    return out
}

/// The ids advice calls "bad": what "Avoid what does not fit" ticks.
function badIds(adv) {
    const out = {}
    for (const id in adv) if (adv[id].level === "bad") out[id] = true
    return out
}

/// Ready choices to start from (MN, 2026-12-20: "settings that can fit";
/// he plays a Stormweaver with energy shield).
function starters(data) {
    const find = function (re) {
        const out = {}
        for (let i = 0; i < data.mods.length; i++) if (re.test(data.mods[i].text)) out[data.mods[i].id] = true
        return out
    }
    return [
        { name: "Stormweaver (energy shield)", traits: { es: true, elemental: true, mana: true },
          sel: { must: {}, should: {}, corrupted: "any", min: {},
                 avoid: find(/less Recovery Rate|maximum Player Resistances|Elemental Weakness|Monster Elemental Resistances|Ailment Threshold|Mana Siphoning|deal no damage for|less Movement and Skill Speed for each/) } },
        { name: "Safe for any build", traits: {},
          sel: { must: {}, should: {}, corrupted: "any", min: {},
                 avoid: find(/less Recovery Rate|maximum Player Resistances|Elemental Weakness|deal no damage for|less Movement and Skill Speed for each/) } },
        { name: "Juiced (more loot)", traits: {},
          sel: { must: {}, should: {}, avoid: {}, corrupted: "any", min: { pack: 30, rarity: 30 } } }
    ]
}
