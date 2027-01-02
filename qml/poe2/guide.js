.pragma library
// The GUIDE's pages on crafting (MN, 2026-12-20: explanations in the window,
// in plain words, with pictures; "so vollkommen wie möglich"; 2027-01-02:
// moved from the crafting helper into the GUIDE window): every crafting
// system of Path of Exile 2 1.0, one topic each.
//
// A topic: { id, title, pic, lead, blocks } (guidekit.js lists all kinds of
// blocks). Here mostly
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

// Items poe.ninja did not list for the league (2026-12-27).
var GONE = " Not traded in Conquerors of Wraeclast (poe.ninja, 2026-12-27): probably no longer in the game."

var TOPICS = [
{ id: "words", title: "The words", pic: "Chaos Orb", lead: "Crafting means changing which mods are on an item, with things you use up.", blocks: [
    { rows: [
        ["Regal Orb", "Prefix and suffix: every mod is one or the other. A Rare holds 3 prefixes and 3 suffixes, a jewel 2 and 2. A full side takes no more, even if the other has room."],
        ["Perfect Exalted Orb", "Tier: the same mod comes weak or strong. T1 is the best."],
        ["@r_armoury", "Item level: decides which tiers can roll at all. The best tiers need a high item level."],
        ["Solar Amulet", "Implicit: the property of the base, above the line. It is not one of the six mods."],
        ["Architect's Orb", "Enchantment: an extra line that corruption can add. Not one of the six either."],
        ["Fracturing Orb", "Fractured: a mod locked on the item. No orb removes or changes it."],
        ["Vaal Orb", "Corrupted: the item can never be crafted again."],
        ["@grave", "There is no way back: no orb makes an item blank again. A good blank base is worth keeping."]
    ] },
    { video: [["klx06RTceM8", "Crafting for beginners", "Raxxanterax", "46:32", "en"], ["n48O_AezCoM", "The crafting guide to start with", "Scorpius", "15:58", "en"]] }
] },
{ id: "ladder", title: "From white to yellow", pic: "Orb of Transmutation", lead: "The basic way. Each orb is one step, and the mods that come are random.", blocks: [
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
    ] },
    { video: [["tZzZnRM63Fc", "Don't waste your orbs (1.0)", "P4wnyhof", "32:12", "en"], ["6EEIA3cx250", "Crafting basics, part 1", "Lowepe", "15:16", "de"]] }
] },
{ id: "tiers", title: "Greater and Perfect orbs", pic: "Perfect Exalted Orb", lead: "The same orbs, without the weak results.", blocks: [
    { recipe: ["Exalted Orb", "Greater Exalted Orb", "Perfect Exalted Orb"] },
    { p: "Transmutation, Augmentation, Regal, Chaos and Exalted come in three kinds. They do the same thing; Greater and Perfect only allow mods from a minimum level: 35 and 50 (44 and 70 for Transmutation and Augmentation). On an endgame item no roll is wasted on a small mod." },
    { video: [["NZ6UtvVlL1o", "How to make strong endgame gear (1.0)", "Woolyo", "17:41", "de"]] }
] },
{ id: "omens", title: "Omens", pic: "Omen of Whittling", lead: "An omen in your inventory, switched on, changes what your next orb does. Then it is used up.", blocks: [
    { rows: [
        ["Omen of Dextral Erasure", "Sinistral: prefixes only. Dextral: suffixes only. Greater: twice. Homogenising: a mod of the same kind as one on the item."]
    ] },
    { h: "Example: remove a suffix for sure" },
    { recipe: ["Omen of Dextral Annulment", "+", "Orb of Annulment", ">", "#1 suffix removed, prefixes safe"] },
    { h: "All crafting omens" },
    { rows: [
        ["Omen of Sinistral Exaltation", "Sinistral / Dextral Exaltation: the next Exalted Orb adds a prefix / a suffix."],
        ["Omen of Greater Exaltation", "Greater Exaltation: the next Exalted Orb adds 2 mods."],
        ["Omen of Homogenising Exaltation", "Homogenising Exaltation: the next Exalted Orb adds a mod of the same kind as one already there. For: more of one kind, such as a second spell mod." + GONE],
        ["Omen of Catalysing Exaltation", "Catalysing Exaltation: the next Exalted Orb uses up the catalyst quality to make that kind of mod more likely. For: rings and amulets, after catalysts of the kind you want."],
        ["Omen of Sinistral Annulment", "Sinistral / Dextral Annulment: the next Orb of Annulment removes a prefix / a suffix."],
        ["Omen of Greater Annulment", "Greater Annulment: removes 2 mods. For: clearing two bad mods at once, with more risk." + GONE],
        ["Omen of Light", "Light: the next Orb of Annulment removes only a desecrated mod."],
        ["Omen of Sinistral Erasure", "Sinistral / Dextral Erasure: the next Chaos Orb swaps a prefix / a suffix."],
        ["Omen of Whittling", "Whittling: the next Chaos Orb removes the mod with the lowest level."],
        ["Omen of Sinistral Coronation", "Sinistral / Dextral / Homogenising Coronation: the same for the Regal Orb, when it makes the item Rare." + GONE],
        ["Omen of Sinistral Alchemy", "Sinistral / Dextral Alchemy: the next Orb of Alchemy fills the prefixes / the suffixes. For: a quick start with one side full." + GONE],
        ["Omen of Sinistral Crystallisation", "Sinistral / Dextral Crystallisation: the next Perfect Essence or Alloy removes a prefix / a suffix. For: keeping your good side safe. Not needed when the side the new mod goes on is full: then it takes one of that side anyway."],
        ["Omen of the Blessed", "The Blessed: the next Divine Orb rerolls only the implicits (the lines above the mods). For: a better implicit without touching the mods."],
        ["Omen of Sanctification", "Sanctification: the next Divine Orb on a Rare sanctifies it: every mod's value is multiplied by a random 78% to 122%, and after that the item can no longer be instilled and most crafting no longer works on it (poe2db). Only for an item that is finished."],
        ["Omen of Chance", "Chance: the next Orb of Chance does not destroy the item."],
        ["Omen of the Ancients", "The Ancients: the next Orb of Chance gives a random Unique of the item class."],
        ["Omen of Corruption", "Corruption: the next Vaal Orb always changes something." + GONE]
    ] },
    { video: [["GBpfARWgrHk", "Everything about crafting, from beginner to master", "Medieval Marty", "24:11", "en"]] }
] },
{ id: "essences", title: "Essences", pic: "@essence", lead: "An essence adds one certain mod instead of a random one. Which one depends on the item class.", blocks: [
    { h: "Lesser, plain, Greater: Magic becomes Rare" },
    { recipe: ["#Magic", "+", "Greater Essence of Flames", ">", "#Rare with fire damage for sure"] },
    { p: "The three grades give the same mod, stronger each time." },
    { h: "Perfect: swap a mod on a Rare" },
    { recipe: ["#Rare", "+", "Perfect Essence of Flames", ">", "#1 random mod gone, the essence's mod added"] },
    { p: "Perfect Essences often give mods nothing else gives. As a random mod has to go, add a Crystallisation omen so only the side with the bad mod is hit." },
    { rows: [
        ["Essence of Insanity", "Insanity, Horror, Hysteria, Delirium, the Abyss: rare essences with mods of their own (Horror: 60% increased effect of socketed items on gloves or boots)."],
        ["Transcendent Alloy", "Alloys work like Perfect Essences on a Rare: one mod goes, a fixed one comes. Their mods are crafted. See the topic Alloys."]
    ] },
    { video: [["GBpfARWgrHk", "Everything about crafting, from beginner to master", "Medieval Marty", "24:11", "en"]] }
] },
{ id: "alloys", title: "Alloys and crafted mods", pic: "Runic Alloy", lead: "An alloy (Verisium) takes one random mod off a Rare and puts a fixed mod on instead. Which mod depends on the item class.", blocks: [
    { recipe: ["#Rare", "+", "Transcendent Alloy", ">", "#1 mod gone, Extra Cold + Cast Speed on a staff"] },
    { p: "If the side the new mod goes on is full, the alloy has to take one mod of that side, and the other side is safe without an omen. If there is room, a Crystallisation omen keeps it to one side." },
    { h: "Only one crafted mod, two with Astrid's Creativity" },
    { p: "Essences and alloys give crafted mods, and an item holds one. The rune Astrid's Creativity in a socket allows a second. So an essence mod and an alloy mod on one item need it." },
    { recipe: ["#Magic staff +4 levels", ">", "Greater Essence of Sorcery", ">", "Perfect Exalted Orb", ">", "Astrid's Creativity", ">", "Transcendent Alloy", ">", "Preserved Jawbone"] },
    { note: "A caster staff, as in the Mobalytics caster staff guide: essence (more Spell Damage), the suffixes filled (Dextral and Greater Exaltation), the rune, the alloy on the full suffixes (the prefixes stay), a bone for the last prefix with Omen of Abyssal Echoes. The crafter also shows the other order: the alloy first, with Dextral Crystallisation." },
    { rows: [
        ["Astrid's Creativity", "Astrid's Creativity: a rune that allows one more crafted mod. One per item, it stays bound in its socket. For: an essence mod and an alloy mod together."],
        ["Runic Alloy", "Runic: Runic Ward on rings, amulets, belts (more ward, faster recharge)."],
        ["Adaptive Alloy", "Adaptive: staves and wands get Extra Fire while missing Runic Ward, sceptres Puppet Master stacks, gloves Attack Speed while missing ward."],
        ["Protective Alloy", "Protective: weapons get maximum Runic Ward, shields ward on block, belts ward when a charm is used."],
        ["Expansive Alloy", "Expansive: Presence area (body armour), Mana Cost Efficiency (helmet), remnant range (gloves), temporary minions (boots)."],
        ["Swift Alloy", "Swift: Cast Speed on gloves, Attack Speed on rings, totem placement speed on shields and foci."],
        ["Cyclonic Alloy", "Cyclonic: Skill Effect Duration (boots), ailment duration (gloves), Archon duration (helmet), less slowing (body armour)."],
        ["Prismatic Alloy", "Prismatic: elemental penetration (gloves), Exposure effect (staves, wands, foci), ailment magnitude (martial weapons), minion ailments (sceptres)."],
        ["Mystic Alloy", "Mystic: +1 Elemental Infusion (caster weapons), Spirit (boots), spell area (helmet), attack area (gloves), chain (quivers)."],
        ["Sovereign Alloy", "Sovereign: stronger socketed runes and cores (weapons), Runic Ward (armour), stronger resistance mods (jewellery, belts)."],
        ["Celestial Alloy", "Celestial: +1 to spell levels with mana (staves, wands), accuracy with crit chance (martial weapons)."],
        ["Transcendent Alloy", "Transcendent: Extra Cold with Cast Speed (staves, foci, wands), physical damage with attributes (martial weapons)."],
        ["The Runebinder's Alloy", "The Runebinder's: one special mod for staves, wands, sceptres, crossbows and bows (Nature's Archon, elemental skill limit, Puppet Master, Ballista limit, Mark effect)."],
        ["The Runefather's Alloy", "The Runefather's: one special mod for maces, quarterstaves, spears and talismans (Glory, Tempest Bells, weapon range, lightning that ignites)."]
    ] },
    { note: "Which alloy gives which mod: the game's item texts; the mods' numbers: Path of Building Community." },
    { video: [["4CswK7P6aQs", "The new crafting currency in 1.0", "GhazzyTV", "11:26", "en"]] }
] },
{ id: "desecration", title: "Desecration", pic: "Ancient Rib", lead: "A bone adds a hidden mod to a Rare. At the Well of Souls you reveal it: three offers, you take one. Your other mods are safe.", blocks: [
    { recipe: ["#Rare", "+", "Ancient Jawbone", ">", "#Hidden mod", ">", "#Well of Souls: pick 1 of 3"] },
    { rows: [
        ["Ancient Jawbone", "Jawbone: weapons and quivers."],
        ["Ancient Rib", "Rib: armour."],
        ["Ancient Collarbone", "Collarbone: amulets, rings, belts."],
        ["Preserved Cranium", "Preserved Cranium: the bone for Rare jewels."],
        ["Altered Collarbone", "Altered Collarbone: like a Collarbone for amulets, rings and belts, with a chance for otherworldly mods that the other bones do not offer."]
    ] },
    { p: "Gnawed bones work up to item level 64, Preserved are the plain ones, Ancient give mods of level 40 or more only." },
    { rows: [
        ["Omen of Abyssal Echoes", "Abyssal Echoes: when none of the three offers fits, roll them once more. For: two looks for one bone (for example a first offer of 30% cold, the second 60% lightning)."],
        ["Omen of Sinistral Necromancy", "Sinistral / Dextral Necromancy: the hidden mod is a prefix / a suffix."],
        ["Omen of the Sovereign", "The Sovereign, the Liege, the Blackblooded: on weapons and jewellery a mod of Ulaman, Amanamu or Kurgal is among the three."],
        ["Omen of Putrefaction", "Putrefaction: replaces all mods by up to 6 hidden ones and corrupts the item. For: a gamble on a cheap item only; nothing can be crafted afterwards."]
    ] },
    { video: [["H71cXCgp0x4", "Desecration, from beginner to endgame", "RichExile", "17:42", "en"], ["v8RpvqO9i1o", "The Well of Souls", "SpookyFairy", "3:06", "en"]] }
] },
{ id: "sockets", title: "Sockets and runes", pic: "Iron Rune", lead: "What sits in a socket gives the item a fixed property on top of its six mods.", blocks: [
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
    ] },
    { video: [["gMGvYr0I52s", "Sockets and runes from zero", "ARPG Explained", "10:05", "en"]] }
] },
{ id: "quality", title: "Quality", pic: "Blacksmith's Whetstone", lead: "Improves an item's base values up to 20%. Cheap, changes no mod. Do it before corrupting.", blocks: [
    { rows: [
        ["Blacksmith's Whetstone", "Martial weapons."],
        ["Arcanist's Etcher", "Wands, staves, sceptres."],
        ["Armourer's Scrap", "Armour."],
        ["Flesh Catalyst", "Catalysts (Breach): rings, amulets and jewels. Each strengthens one kind of mod; a new one replaces the old."],
        ["Vaal Blacksmith's Infuser", "Vaal Infusers (Armourer's: armour, Blacksmith's: martial weapons, Arcanist's: wands, staves, sceptres, Catalysing: rings and amulets): on an item already at 20%, up to 10% more, but it can corrupt the item. For: the very last step."],
        ["Refined Flesh Catalyst", "Refined catalysts: the same as catalysts, for jewels."]
    ] }
] },
{ id: "corruption", title: "Corruption, once and twice", pic: "Vaal Orb", lead: "A Vaal Orb changes the item at random and corrupts it. Always the last step.", blocks: [
    { recipe: ["#Finished item", "+", "Vaal Orb", ">", "#Corrupted"] },
    { rows: [
        ["@grave", "Nothing: only the mark Corrupted."],
        ["@crown", "An enchantment: a strong extra line."],
        ["@r_socket", "A socket more than the item class allows."],
        ["Chaos Orb", "Up to half of the mods rerolled: this can ruin the item."]
    ] },
    { h: "Twice corrupted" },
    { recipe: ["#Corrupted", "+", "Architect's Orb", ">", "#Twice Corrupted", "|", "#Destroyed"] },
    { p: "An Architect's Orb changes a corrupted item once more, or destroys it. That is where items with two enchantments come from." },
    { rows: [
        ["Omen of Corruption", "Omen of Corruption: the Vaal Orb always changes something." + GONE],
        ["Yaomac's Orb of Sacrifice", "Orbs of Sacrifice (Yaomac: weapons and quivers, Kopec: armour, Kamasa: amulets, rings, belts, Yugul: jewels): on a corrupted Rare, make its corruption enchantment stronger; the price is one random mod. For: a finished, corrupted item whose enchantment is worth more than a mod."],
        ["Essence of Insanity", "Essence of Insanity on a belt: on corruption the item gains two enchantments."],
        ["Vaal Cultivation Orb", "Vaal Cultivation Orb: replaces up to 2 mods on a corrupted Vaal Unique."]
    ] },
    { note: "The outcomes are from the Fextralife wiki; their odds are not public." },
    { video: [["z4aA0vN5e7Q", "The four outcomes of a Vaal Orb (1.0)", "Recoil Mojo", "1:31", "en"]] }
] },
{ id: "locking", title: "Lock a mod, look ahead", pic: "Fracturing Orb", lead: "", blocks: [
    { rows: [
        ["Fracturing Orb", "Fracturing Orb: locks one random mod of a Rare with at least 4 mods. It survives every Chaos Orb and Annulment."],
        ["Hinekora's Lock", "Hinekora's Lock: the item shows what the next orb would give before you use it; any change to the item ends that. For: a very expensive item where one wrong roll hurts. Costs a lot itself."]
    ] },
    { video: [["KYKA98PN7YE", "How to use Fracturing Orbs", "How To BOZ", "1:11", "en"]] }
] },
{ id: "bench", title: "Reforging Bench", pic: "@reforge", lead: "An anvil: what you put in is gone, something new comes out. Unlocked in Act 3 (Mektul the Forgemaster).", blocks: [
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
    { p: "Aldur's Legacy and a Unique give a rune with that Unique's property (73 of them). 60 Breach Rings give a Grasping Mail; Origin Spark and Origin Cradle give an Origin Core." },
    { video: [["XUHLIUOSWig", "How to use the Reforging Bench", "FuryandAlan", "1:08", "en"]] }
] },
{ id: "league", title: "Forgemarks and Bloodvials", pic: "Sovereign Iron", lead: "New in Conquerors of Wraeclast: replace the mods you choose on one Rare. The new mods are fractured.", blocks: [
    { recipe: ["#Mark the mods to go", ">", "#Reforging Bench", ">", "#New mods, fractured"] },
    { p: "The bench takes an item for this once only: mark everything that should go first." },
    { rows: [
        ["Crimson Iron", "Crimson, Sanguine, Sovereign Iron: Forgemark, Greater, Perfect for weapons and quivers."],
        ["Scarlet Hide", "Scarlet, Incurable, Undying Hide: for armour and belts."],
        ["Vermilion Gold", "Vermilion, Auric, Eternal Gold: for amulets and rings."],
        ["Raw Bloodstone", "Raw Bloodstone: for jewels."],
        ["Sanguar Resin", "Sanguar Resin, Thread, Oil: an Upgrading Forgemark. The marked mod stays and rises one tier at the bench. For: a mod you want that came one tier too low."],
        ["Bloodvial of Komaki", "Bloodvials (Komaki: weapons, Eldra: armour, Rithva: amulets and rings, Sevira: amulets and belts): mark one suffix; it becomes a mod \"of Blood\" that nothing else gives. In the pool these rows say BLOODMARK."]
    ] },
    { note: "The plain Forgemark works on Rares up to item level 64. What Greater and Perfect do better is not confirmed here." },
    { video: [["skjyytStznc", "Forgemarks and Bloodmarks for beginners", "LilBotQ", "6:55", "en"]] }
] },
{ id: "jewels", title: "Jewels", pic: "Diamond", lead: "Jewels go into the passive tree. A Rare jewel holds 2 prefixes and 2 suffixes. The ladder of orbs works as on any item.", blocks: [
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
        ["Potent Liquid Melancholy", "Potent Liquid Melancholy: a jewel mod that works while the other two colours are socketed in your tree (Debilitate, Exposure …)."],
        ["Ancient Liquid Envy", "Ancient Liquid Emotions: the same mods for Time-Lost jewels (with \"in radius\" wording)."],
        ["Preserved Cranium", "Preserved Cranium: desecration for jewels."]
    ] },
    { note: "Each line names the mod for Ruby, Sapphire, Emerald in that order. Liquid Emotions remove a random mod and add theirs as a crafted mod: one crafted mod per jewel." },
    { video: [["7L9vNqEvr4s", "How to craft very strong jewels", "Conner Converse", "10:13", "en"]] }
] },
{ id: "vaalcraft", title: "Vaal currencies", pic: "@temple", lead: "The Vaal currencies of the temple: most work on corrupted items, so they come after crafting.", blocks: [
    { rows: [
        ["Architect's Orb", "Architect's Orb: changes a corrupted item once more, or destroys it. For: a second enchantment on a finished item, as a gamble."],
        ["Yaomac's Orb of Sacrifice", "Orbs of Sacrifice: make the enchantment of a corrupted Rare stronger and remove a random mod (Yaomac: weapons, Kopec: armour, Kamasa: jewellery, Yugul: jewels)."],
        ["Vaal Siphoner", "Vaal Siphoner: on corrupted Rare jewellery it adds a kill count; when it is reached, one random mod is taken away and the others' numbers grow. For: a ring or amulet whose other mods matter more."],
        ["Vaal Cultivation Orb", "Vaal Cultivation Orb: replaces up to 2 mods on a corrupted Vaal Unique; other Uniques become a corrupted Unique of the same kind."],
        ["Crystallised Corruption", "Crystallised Corruption: changes a corrupted skill gem at random, or destroys it."],
        ["Core Destabiliser", "Core Destabiliser: changes a Soul Core at random, or destroys it."],
        ["Ancient Infuser", "Ancient Infuser: changes a Tablet at random and corrupts it."],
        ["Vaal Armourer's Infuser", "Vaal Infusers: quality over 20%, up to 10% more, with a chance to corrupt the item (see Quality)."],
        ["Orb of Extraction", "Orb of Extraction: destroys the item and gives back what was socketed, except bound runes like Serle's Triumph and Astrid's Creativity."],
        ["Guatelitzi's Thesis", "Theses (Guatelitzi's, Citaqualotl's, Jiquani's, Quipolatl's): strong Soul Cores, one per item (\"Ancient Augment\"), a different property per slot."]
    ] }
] },
{ id: "more", title: "What else there is", pic: "Mirror of Kalandra", lead: "", blocks: [
    { rows: [
        ["Diluted Liquid Ire", "Anoint an amulet: three Liquid Emotions give it a notable passive."],
        ["Omen of Recombination", "Recombinator (Expedition, Gwennen): two items of one class, you choose mods of both for a new item. The more you choose, the lower the chance; a miss destroys both."],
        ["Breach Ring", "Genesis Tree (Breach): makes Breach jewellery and catalysts."],
        ["Artificer's Orb", "Salvage Bench: turns items with quality or sockets into whetstones, scraps, etchers and Artificer's shards. Ten Artificer's Shards make an Artificer's Orb; ten shards of Chance, Regal or Transmutation make that orb."],
        ["Blazing Flux", "Fluxes (Expedition): Blazing, Chilling, Crackling turn a random resistance mod into fire, cold or lightning resistance; Void Flux into chaos resistance. For: fixing your resistances without a new roll."],
        ["Perfect Flux", "Perfect Flux: the skills an item grants (your staff's Freezing Shards) go to level 20. Thaumaturgic Flux: by its name, to the level it names (not confirmed here)."],
        ["Verisium", "Verisium Anvil (Verisium, Exceptional Verisium, Starlit Ores, the Crests): changes equipment or Uniques, or forges a new Unique. The alloys come from the same league."],
        ["Gemcutter's Prism", "Gems: Gemcutter's Prism adds gem quality; Lesser, Greater and Perfect Jeweller's Orbs give a skill gem 3, 4 or 5 support sockets."],
        ["@batidol", "Idols: socketed like runes, one per item; Carved idols (Cunning, Majesty, Mischief, Tenacity) are \"Ancient Augments\", one per item."]
    ] }
] }
]
