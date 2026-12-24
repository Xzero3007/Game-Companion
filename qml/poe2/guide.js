.pragma library
// The crafting helper's GUIDE (MN, 2026-12-20: explanations in the window,
// in plain words, with pictures; "so vollkommen wie möglich"): every
// crafting system of Path of Exile 2 1.0, one topic each.
//
// A topic: { id, title, lead, blocks }. A block is one of
//   { h: "heading" }
//   { p: "text" }
//   { note: "small print" }
//   { recipe: [...] }  a row of pictures: an item's English name, "+", ">"
//                      (gives), "|" (or), or "#Text" for a state in a box
//   { rows: [[item name, "text"], ...] }  a picture with what it does
//
// Sources: the game's item texts and recipe list (poe2db.tw), the rules
// (the Fextralife wiki), the mod pools (Path of Building Community). What
// is not confirmed says so.

var TOPICS = [
{ id: "words", title: "The words", lead: "Crafting means changing which mods are on an item, with things you use up.", blocks: [
    { rows: [
        ["", "Prefix and suffix: every mod is one or the other. A Rare holds 3 prefixes and 3 suffixes, a jewel 2 and 2. A full side takes no more, even if the other has room."],
        ["", "Tier: the same mod comes weak or strong. T1 is the best."],
        ["", "Item level: decides which tiers can roll at all. The best tiers need a high item level."],
        ["", "Implicit: the property of the base, above the line. It is not one of the six mods."],
        ["", "Enchantment: an extra line that corruption can add. Not one of the six either."],
        ["", "Fractured: a mod locked on the item. No orb removes or changes it."],
        ["", "Corrupted: the item can never be crafted again."],
        ["", "There is no way back: no orb makes an item blank again. A good blank base is worth keeping."]
    ] }
] },
{ id: "ladder", title: "From white to yellow", lead: "The basic way. Each orb is one step, and the mods that come are random.", blocks: [
    { recipe: ["#Normal · 0 mods", ">", "Orb of Transmutation", ">", "#Magic · 1 mod", ">", "Orb of Augmentation", ">", "#Magic · 2 mods"] },
    { recipe: ["#Magic · 2 mods", ">", "Regal Orb", ">", "#Rare · 3 mods", ">", "Exalted Orb", ">", "#Rare · up to 6"] },
    { rows: [
        ["Orb of Transmutation", "Makes a Normal item Magic with 1 mod."],
        ["Orb of Augmentation", "Adds the second mod to a Magic item."],
        ["Regal Orb", "Makes a Magic item Rare and adds 1 mod. The two old mods stay."],
        ["Exalted Orb", "Adds 1 mod to a Rare item, up to 6."],
        ["Orb of Alchemy", "Shortcut: Normal or Magic straight to Rare with 4 random mods. Old mods are lost."],
        ["Chaos Orb", "Removes 1 random mod and adds 1 new random one. It can hit a good mod."],
        ["Orb of Annulment", "Removes 1 random mod. Makes room, but can take your best one."],
        ["Divine Orb", "Rerolls only the numbers inside each mod's range."],
        ["Orb of Chance", "Makes a Normal item a Unique of that base, or destroys it."],
        ["Mirror of Kalandra", "Makes a copy of an item."]
    ] }
] },
{ id: "tiers", title: "Greater and Perfect orbs", lead: "The same orbs, without the weak results.", blocks: [
    { recipe: ["Exalted Orb", "Greater Exalted Orb", "Perfect Exalted Orb"] },
    { p: "Transmutation, Augmentation, Regal, Chaos and Exalted come in three kinds. They do the same thing; Greater and Perfect only allow mods from a minimum level: 35 and 50 (44 and 70 for Transmutation and Augmentation). On an endgame item no roll is wasted on a small mod." }
] },
{ id: "omens", title: "Omens", lead: "An omen in your inventory, switched on, changes what your next orb does. Then it is used up.", blocks: [
    { rows: [
        ["", "Sinistral: prefixes only. Dextral: suffixes only. Greater: twice. Homogenising: a mod of the same kind as one on the item."]
    ] },
    { h: "Example: remove a suffix for sure" },
    { recipe: ["Omen of Dextral Annulment", "+", "Orb of Annulment", ">", "#1 suffix removed, prefixes safe"] },
    { h: "All crafting omens" },
    { rows: [
        ["Omen of Sinistral Exaltation", "Sinistral / Dextral Exaltation: the next Exalted Orb adds a prefix / a suffix."],
        ["Omen of Greater Exaltation", "Greater Exaltation: the next Exalted Orb adds 2 mods."],
        ["Omen of Homogenising Exaltation", "Homogenising Exaltation: the next Exalted Orb adds a mod of the same kind as one already there."],
        ["Omen of Catalysing Exaltation", "Catalysing Exaltation: the next Exalted Orb uses up the catalyst quality to make that kind of mod more likely."],
        ["Omen of Sinistral Annulment", "Sinistral / Dextral Annulment: the next Orb of Annulment removes a prefix / a suffix."],
        ["Omen of Greater Annulment", "Greater Annulment: removes 2 mods."],
        ["Omen of Light", "Light: the next Orb of Annulment removes only a desecrated mod."],
        ["Omen of Sinistral Erasure", "Sinistral / Dextral Erasure: the next Chaos Orb swaps a prefix / a suffix."],
        ["Omen of Whittling", "Whittling: the next Chaos Orb removes the mod with the lowest level."],
        ["Omen of Sinistral Coronation", "Sinistral / Dextral / Homogenising Coronation: the same for the Regal Orb."],
        ["Omen of Sinistral Alchemy", "Sinistral / Dextral Alchemy: the next Orb of Alchemy fills the prefixes / the suffixes."],
        ["Omen of Sinistral Crystallisation", "Sinistral / Dextral Crystallisation: the next Perfect Essence or Alloy removes a prefix / a suffix."],
        ["Omen of the Blessed", "The Blessed: the next Divine Orb rerolls only implicits."],
        ["Omen of Sanctification", "Sanctification: the next Divine Orb on a Rare sanctifies it: every mod's value is multiplied by a random 78% to 122%, and after that the item can no longer be instilled and most crafting no longer works on it (poe2db). Only for an item that is finished."],
        ["Omen of Chance", "Chance: the next Orb of Chance does not destroy the item."],
        ["Omen of the Ancients", "The Ancients: the next Orb of Chance gives a random Unique of the item class."],
        ["Omen of Corruption", "Corruption: the next Vaal Orb always changes something."]
    ] }
] },
{ id: "essences", title: "Essences", lead: "An essence adds one certain mod instead of a random one. Which one depends on the item class.", blocks: [
    { h: "Lesser, plain, Greater: Magic becomes Rare" },
    { recipe: ["#Magic", "+", "Greater Essence of Flames", ">", "#Rare with fire damage for sure"] },
    { p: "The three grades give the same mod, stronger each time." },
    { h: "Perfect: swap a mod on a Rare" },
    { recipe: ["#Rare", "+", "Perfect Essence of Flames", ">", "#1 random mod gone, the essence's mod added"] },
    { p: "Perfect Essences often give mods nothing else gives. As a random mod has to go, add a Crystallisation omen so only the side with the bad mod is hit." },
    { rows: [
        ["Essence of Insanity", "Insanity, Horror, Hysteria, Delirium, the Abyss: rare essences with mods of their own (Horror: 60% increased effect of socketed items on gloves or boots)."],
        ["Runic Alloy", "Alloys (Runic, Adaptive, Protective, Expansive, Swift, Cyclonic, Prismatic): work like Perfect Essences, with mods around Runic Ward."]
    ] }
] },
{ id: "desecration", title: "Desecration", lead: "A bone adds a hidden mod to a Rare. At the Well of Souls you reveal it: three offers, you take one. Your other mods are safe.", blocks: [
    { recipe: ["#Rare", "+", "Ancient Jawbone", ">", "#Hidden mod", ">", "#Well of Souls: pick 1 of 3"] },
    { rows: [
        ["Ancient Jawbone", "Jawbone: weapons and quivers."],
        ["Ancient Rib", "Rib: armour."],
        ["Ancient Collarbone", "Collarbone: amulets, rings, belts."],
        ["Preserved Cranium", "Preserved Cranium: jewels."],
        ["Altered Collarbone", "Altered Collarbone: jewellery, with a chance for otherworldly mods."]
    ] },
    { p: "Gnawed bones work up to item level 64, Preserved are the plain ones, Ancient give mods of level 40 or more only." },
    { rows: [
        ["Omen of Abyssal Echoes", "Abyssal Echoes: reroll the three offers once."],
        ["Omen of Sinistral Necromancy", "Sinistral / Dextral Necromancy: the hidden mod is a prefix / a suffix."],
        ["Omen of the Sovereign", "The Sovereign, the Liege, the Blackblooded: on weapons and jewellery a mod of Ulaman, Amanamu or Kurgal is among the three."],
        ["Omen of Putrefaction", "Putrefaction: replaces all mods by up to 6 hidden ones and corrupts the item."]
    ] }
] },
{ id: "sockets", title: "Sockets and runes", lead: "What sits in a socket gives the item a fixed property on top of its six mods.", blocks: [
    { recipe: ["#No socket", "+", "Artificer's Orb", ">", "#1 socket", "+", "Glacial Rune", ">", "#The rune's property"] },
    { p: "Body armour and two-handed weapons hold 2 sockets, the rest 1; corruption can add one. A new rune over an old one destroys the old." },
    { rows: [
        ["Glacial Rune", "Runes: the same rune gives another property per item class."],
        ["Hayoxi's Soul Core of Heatproofing", "Soul Cores (Trial of Chaos): stronger, special properties, often one per item."],
        ["Idol of Sirrius", "Idols: one per item."],
        ["Amanamu's Gaze", "Abyssal Eyes: for helmet, body armour, gloves, boots; one per item."],
        ["Serle's Triumph", "Serle's Triumph: no property, but one more suffix is allowed. It stays bound in its socket."],
        ["Legacy of Mjölner", "Legacy runes: carry a Unique's special property (Reforging Bench: Aldur's Legacy and that Unique)."],
        ["Orb of Extraction", "Orb of Extraction: destroys the item and gives back what was socketed, except bound ones."]
    ] }
] },
{ id: "quality", title: "Quality", lead: "Improves an item's base values up to 20%. Cheap, changes no mod. Do it before corrupting.", blocks: [
    { rows: [
        ["Blacksmith's Whetstone", "Martial weapons."],
        ["Arcanist's Etcher", "Wands, staves, sceptres."],
        ["Armourer's Scrap", "Armour."],
        ["Flesh Catalyst", "Catalysts (Breach): rings, amulets and jewels. Each strengthens one kind of mod; a new one replaces the old."],
        ["Vaal Blacksmith's Infuser", "Vaal Infusers: up to 10% over the maximum, with a chance to corrupt the item."]
    ] }
] },
{ id: "corruption", title: "Corruption, once and twice", lead: "A Vaal Orb changes the item at random and corrupts it. Always the last step.", blocks: [
    { recipe: ["#Finished item", "+", "Vaal Orb", ">", "#Corrupted"] },
    { rows: [
        ["", "Nothing: only the mark Corrupted."],
        ["", "An enchantment: a strong extra line."],
        ["", "A socket more than the item class allows."],
        ["", "Up to half of the mods rerolled: this can ruin the item."]
    ] },
    { h: "Twice corrupted" },
    { recipe: ["#Corrupted", "+", "Architect's Orb", ">", "#Twice Corrupted", "|", "#Destroyed"] },
    { p: "An Architect's Orb changes a corrupted item once more, or destroys it. That is where items with two enchantments come from." },
    { rows: [
        ["Omen of Corruption", "Omen of Corruption: the Vaal Orb always changes something."],
        ["Yaomac's Orb of Sacrifice", "Orbs of Sacrifice (Yaomac: weapons, Kopec: armour, Kamasa: jewellery, Yugul: jewels): upgrade an enchantment on a Rare and remove a random mod."],
        ["Essence of Insanity", "Essence of Insanity on a belt: on corruption the item gains two enchantments."],
        ["Vaal Cultivation Orb", "Vaal Cultivation Orb: replaces up to 2 mods on a corrupted Vaal Unique."]
    ] },
    { note: "The outcomes are from the Fextralife wiki; their odds are not public." }
] },
{ id: "locking", title: "Lock a mod, look ahead", lead: "", blocks: [
    { rows: [
        ["Fracturing Orb", "Fracturing Orb: locks one random mod of a Rare with at least 4 mods. It survives every Chaos Orb and Annulment."],
        ["Hinekora's Lock", "Hinekora's Lock: the item shows what the next orb would give. Very expensive."]
    ] }
] },
{ id: "bench", title: "Reforging Bench", lead: "An anvil: what you put in is gone, something new comes out. Unlocked in Act 3 (Mektul the Forgemaster).", blocks: [
    { h: "Three of a kind give one new" },
    { recipe: ["Sapphire", "+", "Sapphire", "+", "Sapphire", ">", "#A new Sapphire, unidentified"] },
    { p: "Three items of the same base and rarity (Magic or Rare, not corrupted) give one with all mods rolled anew. The lowest item level of the three counts. Three of the same Unique give a fresh copy, like a Divine Orb." },
    { h: "Three different jewels give a mixed one" },
    { recipe: ["Ruby", "+", "Emerald", "+", "Sapphire", ">", "Diamond"] },
    { p: "A Diamond can roll the mods of all three colours. The same works for Time-Lost jewels, and Jade, Amber and Lapis Amulet give a Pearlescent Amulet." },
    { h: "Three small give one bigger" },
    { recipe: ["Lesser Desert Rune", ">", "Desert Rune", ">", "Greater Desert Rune"] },
    { recipe: ["Lesser Essence of Flames", ">", "Essence of Flames", ">", "Greater Essence of Flames"] },
    { recipe: ["Diluted Liquid Ire", ">", "Diluted Liquid Guilt", ">", "Diluted Liquid Greed", ">", "Liquid Paranoia", ">", "Liquid Envy"] },
    { p: "Three runes, essences, Liquid Emotions or Waystones of one kind give one of the next grade. Three catalysts, soul cores, relics or Magic tablets give a random other one." },
    { h: "Recipes" },
    { recipe: ["Aldur's Legacy", "+", "Mjölner", ">", "Legacy of Mjölner"] },
    { recipe: ["Berek's Grip", "+", "Berek's Pass", "+", "Berek's Respite", ">", "The Taming"] },
    { p: "Aldur's Legacy and a Unique give a rune with that Unique's property (73 of them). 60 Breach Rings give a Grasping Mail; Origin Spark and Origin Cradle give an Origin Core." }
] },
{ id: "league", title: "Forgemarks and Bloodvials", lead: "New in Conquerors of Wraeclast: replace the mods you choose on one Rare. The new mods are fractured.", blocks: [
    { recipe: ["#Mark the mods to go", ">", "#Reforging Bench", ">", "#New mods, fractured"] },
    { p: "The bench takes an item for this once only: mark everything that should go first." },
    { rows: [
        ["Crimson Iron", "Crimson, Sanguine, Sovereign Iron: Forgemark, Greater, Perfect for weapons and quivers."],
        ["Scarlet Hide", "Scarlet, Incurable, Undying Hide: for armour and belts."],
        ["Vermilion Gold", "Vermilion, Auric, Eternal Gold: for amulets and rings."],
        ["Raw Bloodstone", "Raw Bloodstone: for jewels."],
        ["Sanguar Resin", "Sanguar Resin, Thread, Oil: an Upgrading Forgemark. The marked mod stays and rises a tier."],
        ["Bloodvial of Komaki", "Bloodvials (Komaki: weapons, Eldra: armour, Rithva: amulets and rings, Sevira: amulets and belts): mark one suffix; it becomes a mod \"of Blood\" that nothing else gives. In the pool these rows say BLOODMARK."]
    ] },
    { note: "The plain Forgemark works on Rares up to item level 64. What Greater and Perfect do better is not confirmed here." }
] },
{ id: "jewels", title: "Jewels", lead: "Jewels go into the passive tree. A Rare jewel holds 2 prefixes and 2 suffixes. The ladder of orbs works as on any item.", blocks: [
    { recipe: ["Ruby", "Emerald", "Sapphire", ">", "Diamond"] },
    { p: "The colour decides what can roll: each has its own mods, a Diamond has them all." },
    { h: "Liquid Emotions put a certain mod on a jewel" },
    { recipe: ["Sapphire", "+", "Liquid Envy", ">", "#1 random mod gone, Spell Damage added"] },
    { rows: [
        ["Diluted Liquid Ire", "Ire: Armour (Ruby), Energy Shield (Sapphire), Evasion (Emerald)."],
        ["Diluted Liquid Guilt", "Guilt: Fire, Cold, Lightning Damage."],
        ["Diluted Liquid Greed", "Greed: Physical, Chaos, Elemental Damage."],
        ["Liquid Paranoia", "Paranoia: Attack Damage, Cast Speed, Attack Speed."],
        ["Liquid Envy", "Envy: mana costs as life costs, Spell Damage, Cooldown Recovery."],
        ["Liquid Disgust", "Disgust: Life Regeneration, mana on kill, life on kill."],
        ["Liquid Despair", "Despair: Rage on melee hit, Skill Effect Duration, magnitude of ailments."],
        ["Concentrated Liquid Fear", "Fear: Critical Damage Bonus."],
        ["Concentrated Liquid Suffering", "Suffering: maximum Rage, Area of Effect, Movement Speed."],
        ["Concentrated Liquid Isolation", "Isolation: +1% to a maximum resistance."],
        ["Potent Liquid Contempt", "Potent Liquid Contempt: one more prefix or suffix is allowed, fractured."],
        ["Potent Liquid Ferocity", "Potent Liquid Ferocity: 40 to 60% increased effect of the other side's mods."],
        ["Preserved Cranium", "Preserved Cranium: desecration for jewels."]
    ] },
    { note: "Each line names the mod for Ruby, Sapphire, Emerald in that order." }
] },
{ id: "more", title: "What else there is", lead: "", blocks: [
    { rows: [
        ["Diluted Liquid Ire", "Anoint an amulet: three Liquid Emotions give it a notable passive."],
        ["Omen of Recombination", "Recombinator (Expedition, Gwennen): two items of one class, you choose mods of both for a new item. The more you choose, the lower the chance; a miss destroys both."],
        ["Breach Ring", "Genesis Tree (Breach): makes Breach jewellery and catalysts."],
        ["Artificer's Orb", "Salvage Bench: turns items with quality or sockets into whetstones, scraps, etchers and Artificer's shards."]
    ] }
] }
]

/// Every item name the guide shows a picture of.
function names() {
    var out = [], seen = {}
    var add = function (n) { if (n && /^[A-Z]/.test(n) && !seen[n]) { seen[n] = true; out.push(n) } }
    for (var t = 0; t < TOPICS.length; t++) for (var b = 0; b < TOPICS[t].blocks.length; b++) {
        var bl = TOPICS[t].blocks[b]
        if (bl.recipe) for (var r = 0; r < bl.recipe.length; r++) add(bl.recipe[r])
        if (bl.rows) for (var w = 0; w < bl.rows.length; w++) add(bl.rows[w][0])
    }
    return out
}
