.pragma library
// A mod tag's colour (MN, 2026-12-27: "die tags bekommen farben"). One
// table for every place that shows tags: the planner's GEAR MATH and
// CHARACTER, the price check's item search. Elements in the game's own
// colours (Fire red, Cold blue, Lightning yellow, Chaos purple, Physical
// grey); resistances like their element; Life red, Mana blue, Energy
// Shield light blue; the rest grey. Tags come as the game writes them
// ("Energy Shield", "Cold Resistance") or as PoB keeps them
// ("energy_shield", "cold_resistance"): both work. Tags that only say
// where a mod comes from ("..._mod") are not shown at all (`shown`).

var TINTS = {
    "fire": "#ec6a55", "fire resistance": "#ec6a55",
    "cold": "#62b4ff", "cold resistance": "#62b4ff",
    "lightning": "#f2d14b", "lightning resistance": "#f2d14b",
    "chaos": "#c39cf2", "chaos resistance": "#c39cf2",
    "physical": "#cfcfcf",
    "elemental": "#b4b4ff", "elemental resistance": "#b4b4ff", "elemental damage": "#b4b4ff",
    "resistance": "#b4b4ff",
    "damage": "#ececec",
    "attack": "#e58c8c",
    "caster": "#a98cf0", "caster damage": "#a98cf0",
    "life": "#e05a5a",
    "mana": "#5b8cff",
    "energy shield": "#93c8ff",
    "defences": "#b0b0b0", "armour": "#b0b0b0", "evasion": "#b0b0b0",
    "minion": "#c4a8f0",
    "ailment": "#d7a0e0"
}
var OTHER = "#9a98a2"

function key(tag) { return String(tag || "").toLowerCase().replace(/_/g, " ").trim() }
/// The tag's colour.
function tint(tag) { return TINTS[key(tag)] || OTHER }
/// Whether a tag is shown: "..._mod" tags only say where a mod comes from.
function shown(tag) { return !/_mod$/.test(String(tag || "")) }
/// A tag as the game writes it: "energy_shield" → "Energy Shield".
function label(tag) {
    return key(tag).replace(/\b[a-z]/g, function (c) { return c.toUpperCase() })
}
