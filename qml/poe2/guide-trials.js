.pragma library
// The GUIDE's pages on the trials and the big bosses (1.0). How a page is
// built: guidekit.js. Facts: the game's texts (poe2db.tw), Maxroll's guides
// for 1.0. What is not confirmed says so (`unsure`).

var TOPICS = [
{ id: "ascendancy", title: "Ascendancy: how to get all 8 points", pic: "@ascend", lead: "Your ascendancy is the special part of your class, with its own small tree. You need the trials for it: four steps with two points each.", blocks: [
    { steps: [
        ["Points 1 and 2", "Act 2: Balbala's quest leads to the Trial of the Sekhemas, one floor. Here you choose your ascendancy."],
        ["Points 3 and 4", "Act 3: the quest to the Trial of Chaos, in the Chimeral Wetlands."],
        ["Points 5 and 6", "A Djinn Barya from areas of level 60 and up has 3 floors: finish them. Or an Inscribed Ultimatum with 10 rounds."],
        ["Points 7 and 8", "The hardest. Either all 4 floors of the Sekhemas with Zarokh at the end (Barya from level 75 and up), or the Trialmaster in the Trial of Chaos."]
    ], scene: { h: 150, nodes: [[10, 50, "@sekhemas", "1 + 2", [0]], [37, 50, "@chaos", "3 + 4", [1]], [64, 50, "Djinn Barya", "5 + 6", [2]], [90, 50, "@bossfour", "7 + 8", [3]]], links: [[0, 1], [1, 2], [2, 3]] } },
    { h: "Good to know" },
    { rows: [
        ["@quest", "You may choose the trial", "Any step works in either trial, as long as it goes far enough."],
        ["@ally", "Let someone help", "Other players can go in with you, or carry you through."],
        ["@gold", "Changing your mind", "Single points can be given back for gold. For another ascendancy, give all back, go through a trial as far as you got before, and choose anew at the altar."]
    ] },
    { go: [["sekhemas", "Trial of the Sekhemas"], ["chaos", "Trial of Chaos"]] },
    { video: [["1Z9yGVG2Th4", "All 8 ascendancy points (1.0)", "Recoil Mojo", "2:51", "en"]] },
    { unsure: ["Whether 1.0 brought a third trial. Maxroll still writes that the one in act 4 is not in the game; the league's challenges only count First to Final Trial."] }
] },
{ id: "sekhemas", title: "Trial of the Sekhemas", pic: "@sekhemas", lead: "A walk through many rooms with one special rule: each hit costs Honour. When your Honour is gone, the trial is over, even with full life. So: don't get hit.", blocks: [
    { recipe: ["Djinn Barya", ">", "@sekhemas", ">", "#1 to 4 floors"] },
    { h: "How many floors" },
    { cards: [["@bossone", "1 floor", "Barya from level 24 to 44. Boss: Rattlecage."], ["@bosstwo", "2 floors", "Level 45 to 59. Hadi and Rafiq: kill them at the same time, or the one left is healed and stronger."], ["@bossthree", "3 floors", "Level 60 to 74. Ashar, a scorpion. Keep off the pressure plates."], ["@bossfour", "4 floors", "From level 75. Zarokh, the Temporal."]] },
    { h: "A run" },
    { steps: [
        ["Put in your relics", "Before you begin, lay them on the Relic Altar. They help in the whole run and are not used up."],
        ["Choose your way", "You see a map with rooms. Hover a room: it says what it asks and what it gives. Seven rooms, then a boss."],
        ["Use what you find", "Fountains give Sacred Water. With it you buy boons at the merchant and get Honour back at shrines."],
        ["Beat the boss", "After each floor there is a merchant, and chests for your keys."]
    ], scene: { h: 180, nodes: [[8, 50, "@relicaltar", "Relics", [0]], [28, 20, "@bronzekey", "Key", [1]], [28, 80, "@water", "Water", [1, 2]], [48, 50, "@fountain", "Shrine", [1, 2]], [68, 50, "@merchant", "Merchant", [1, 2]], [90, 50, "@bossone", "Boss", [3]]], links: [[0, 1], [0, 2], [1, 3], [2, 3], [3, 4], [4, 5]] } },
    { h: "The five kinds of rooms. Click one" },
    { pick: [
        ["Chalice", "@c_blood", "Kill all rare monsters.", [["@quest", "Tip", "Click the chalice: it shows where they are. One of the easier rooms."]]],
        ["Ritual", "@portal", "Kill the casters and close their portals.", [["@quest", "Tip", "Large portals are fewer, but stronger enemies come out."]]],
        ["Hourglass", "@c_volatile", "Stay alive until the time is over.", [["@quest", "Tip", "Killing rare enemies shortens the time a lot."]]],
        ["Escape", "@c_heart", "Switch off all Death Crystals in time.", [["@quest", "Tip", "Click one: it shows where the next ones are."]]],
        ["Gauntlet", "@c_laser", "Find the exit through deadly traps.", [["@grave", "Tip", "Mostly the hardest. Avoid it when you can."]]]
    ] },
    { h: "What to choose" },
    { rows: [
        ["@goldkey", "Keys first", "Gold, silver and bronze keys open the chests after each floor. That is where the loot is."],
        ["@merchant", "Merchant", "The best place for boons, your helpers for the run."],
        ["@boon", "Good boons", "Hare Foot (faster), Ornate Dagger (50% more damage), Sanguine Vial (monsters have 30% less life), Silver Tongue (half prices), Black Pearl (weaker traps)."],
        ["@curse", "Bad afflictions", "Myriad Aspersions, Purple Smoke, Fiendish Wings, Blunt Sword, Dark Pit, Deceptive Mirror. Hover the room first: it says which one it gives."],
        ["@pact", "Pledge", "One good and one bad thing. Only when you can live with the bad one."]
    ] },
    { h: "Relics: aim for 75% Honour Resistance" },
    { p: "That is the single most useful thing: you then lose only a quarter of the Honour. Relics drop in the trial and can be crafted up to Magic. They come in sizes of 2, 3 and 4 fields; fill the altar with them." },
    { cards: [["Urn Relic", "Small, 2 fields", "Urn and Seal: Honour, Honour Resistance, speed."], ["Tapestry Relic", "Middle, 3 fields", "Amphora and Tapestry: Honour, seeing more rooms, cheaper merchants."], ["Incense Relic", "Large, 4 fields", "Incense, Vase, Coffer: weaker monsters, more keys."]] },
    { h: "Zarokh's challenges" },
    { p: "Zarokh drops one-time relics. Each makes one run much harder and gives a certain unique at the end." },
    { rows: [
        ["The Last Flame", "The Last Flame", "Your Honour is 1: a single hit ends it. Reward: Temporalis."],
        ["The Burden of Leadership", "The Burden of Leadership", "You don't see what is in the rooms. Reward: Sekhema's Resolve."],
        ["The Changing Seasons", "The Changing Seasons", "No Honour comes back. Reward: Sandstorm Visage."],
        ["The Desperate Alliance", "The Desperate Alliance", "Zarokh deals twice the damage. Reward: Against the Darkness."],
        ["The Remembered Tales", "The Remembered Tales", "No boons. Reward: Blessed Bonds."],
        ["The Peacemaker's Draught", "The Peacemaker's Draught", "Your defences are zero. Reward: one more Barya."]
    ] },
    { rows: [["Time-Lost Diamond", "What only drops here", "Time-Lost Jewels: they make the passives around them stronger."], ["@you", "Stand close", "Enemies within 2 metres take 35% less Honour from you."]] },
    { video: [["JuePPxTSKIc", "Trial of the Sekhemas made easy (1.0)", "Primo Plays Poe", "13:23", "en"], ["_VMo991eyNM", "25 tips to always ascend", "Duvries", "15:20", "es"], ["zgDsFl8sh3k", "The Zarokh fight (1.0)", "Basama", "5:19", "en"]] }
] },
{ id: "chaos", title: "Trial of Chaos", pic: "@chaos", lead: "Round after round in an arena. Before each round you must take one of three drawbacks, and it stays until the end. You may stop after a round and keep your loot; if you fail, it is gone.", blocks: [
    { recipe: ["Inscribed Ultimatum", ">", "@chaos", ">", "#4, 7 or 10 rounds"] },
    { cards: [["Inscribed Ultimatum", "4 rounds", "From areas of level 39 to 59."], ["Inscribed Ultimatum", "7 rounds", "Level 60 to 74."], ["Inscribed Ultimatum", "10 rounds", "From level 75."]] },
    { h: "A run" },
    { steps: [
        ["Choose a drawback", "One of three. It counts for the rest of the run, and taken again it gets stronger."],
        ["Win the round", "Kill everyone, survive the time, walk with the statue, collect soul cores, or kill monsters in the blood circles."],
        ["Boss in round 4, 7 and 10", "Each boss leaves Soul Cores."],
        ["Stop or go on", "After each round you may leave with your loot. After round 10 you may stake currency and do ten more, up to 30 rounds."]
    ], scene: { h: 150, nodes: [[10, 50, "@c_storm", "Drawback", [0]], [37, 50, "@ultaltar", "Round", [1]], [64, 50, "@mapboss", "Boss", [2]], [90, 50, "@wager", "Stop or stake", [3]]], links: [[0, 1], [1, 2], [2, 3]] } },
    { h: "Which drawback? Click a group" },
    { pick: [
        ["Rather take", "@c_blood", "These hurt least.", [
            ["@c_blood", "Blood Globules", "Roll away just before they fall."], ["@c_shield", "Shielding Monsters", "Monsters get some energy shield."], ["@c_fire", "Burning and Shocking Turrets", "Fine with 75% resistance to fire and lightning."],
            ["@c_storm", "Stormcaller Runes", "Leave the rune. Fine with 75% lightning resistance."], ["@c_laser", "Pyramid Beams", "Roll through the beams."], ["@c_prism", "Prismatic Monsters", "Fine with full resistances."]]],
        ["Depends on you", "@c_res", "Look at your character first.", [
            ["@c_res", "Reduced Resistances", "All right at rank 1 or 2, dangerous later."], ["@c_def", "Damaged Defences", "Very bad with energy shield."], ["@c_chaos", "Chaotic Monsters", "Nothing to you with Chaos Inoculation; otherwise you want much chaos resistance."],
            ["@c_toxic", "Toxic Monsters", "Bleeding and poison. Bring fitting charms."], ["@c_heart", "Heart Tethers", "Slow you and make hits on you stronger."], ["@c_crit", "Deadly Monsters", "Big single hits become more common."], ["@c_omni", "Vaal Omnitect", "Stands in the middle and shoots. Bad with bosses."]]],
        ["Never", "@c_shade", "These end most runs.", [
            ["@c_recover", "Reduced Recovery", "Life, mana and energy shield come back slowly."], ["@c_stone", "Petrification Statues", "Turned to stone among monsters you are dead."], ["@c_doom", "Impending Doom", "Rings that explode with huge physical damage."],
            ["@c_volatile", "Volatile Fiends", "Exploding balls that follow you."], ["@c_shade", "Stalking Shade, rank 2 and 3", "It now shoots too. After 7 Ruin the run has failed. Rank 1 is easy."]]]
    ] },
    { h: "The Trialmaster" },
    { recipe: ["Cowardly Fate", "+", "Deadly Fate", "+", "Victorious Fate", ">", "#The Trialmaster"] },
    { p: "The bosses of 10-round runs can drop three Fates: Uxmal the Cowardly, Bahlak the Deadly, Chetza the Victorious. With all three you open the locked door after a 10-round run and fight the Trialmaster. That also counts for your last two ascendancy points." },
    { h: "What only drops here" },
    { rows: [
        ["Soul Core of Tacati", "Soul Cores", "Go into sockets like runes."], ["Glimpse of Chaos", "Uniques of the Trialmaster", "Glimpse of Chaos, Zerphi's Genesis, Mahuxotl's Machination; very rarely Hateforge and The Adorned."], ["Vaal Orb", "Vaal Orbs", "A common reward."]
    ] },
    { video: [["sr1wHty8Co4", "The only Trial of Chaos guide you need (1.0)", "Jazzarus", "21:59", "en"], ["1PlOiza5tNg", "Why you should farm Trials of Chaos (1.0)", "TheMidTierGamer", "9:51", "en"], ["WzBXDDZWvuU", "The Trialmaster fight (1.0)", "Basama", "2:01", "en"]] },
    { unsure: ["Rather take, depends and never come from a guide and fit most characters, not every one."] }
] },
{ id: "bosses", title: "All big bosses and how to reach them", pic: "@divinity", lead: "Pinnacle bosses are the last enemies of each system. Each needs its own key. Click one to see the way.", blocks: [
    { pick: [
        ["Arbiter of Ash", "@ash", "In the Burning Monolith, level 74.", [["Ancient Crisis Fragment", "Key", "One Crisis Fragment from each of the three citadels. The first time the quest gives them to you."]]],
        ["Arbiter of Divinity", "@divinity", "In the Origin Tower, level 79. The hardest of all. You can come back to life without limit, and you lose no experience.", [["Origin Core", "Key", "Origin Spark and Origin Cradle from the Patriarch and Matriarch Halls, put together in the tower."], ["@unique", "Can drop", "Decree of Loyalty, Acuity and Flight, Opportunity, The Ordained, Immaculate Adherence."]]],
        ["Sevira", "Sevira's First Signet", "In the Sanguar Sanctuary. The boss of the league.", [["Sevira's Second Signet", "Key", "The three signets from the castles of Eldra, Rithva and Laukoto."]]],
        ["Kulemak", "@abyss", "In the Black Cathedral under the Well of Souls.", [["Kulemak's Invitation", "Key", "From Vandroth or Tasgul in the Abyssal Depths."], ["Grip of Kulemak", "Can drop", "Grip of Kulemak, Undying Hate, Darkness Enthroned, The Unborn Lich."]]],
        ["Xesht", "@breachboss", "In the Twisted Domain behind the Genesis Tree.", [["Breachlord Sac", "Key", "From Tul and Esh in the Hive Colony of a Breach Stronghold."], ["Hand of Wisdom and Action", "Can drop", "Hand of Wisdom and Action, Xoph's Blood, Choir of the Storm, Skin of the Loyal, Beyond Reach, The Pandemonius, Controlled Metamorphosis."]]],
        ["The Bodach", "@ritual", "At Caer Tarth.", [["Call of the Shadows", "Key", "From the maps of a Rite of the Nameless."], ["@unique", "Can drop", "Vestige of Darkness, Forgotten Warden, Sylvan's Effigy, Liminal Coil, Periphery."]]],
        ["Tangmazu", "@eye", "At The Withered Willow.", [["Raven's Reflection", "Key", "After the last wave of a Simulacrum."], ["@unique", "Can drop", "Veilpiercer, Sadist's Mercy, The Auspex, Horror's Flight, The Raven's Flock, Split Personality."]]],
        ["The Aberration", "@ex_boss", "In the crater off Kingsmarch.", [["The Triskelion Reforged", "Key", "The Shattered Triskelion from Olroth, put together at the Verisium Anvil."]]],
        ["Atziri", "@r_atziri", "At the top of the Vaal temple.", [["@r_access", "Key", "Connect the Royal Access Chamber with hers and clear it."]]],
        ["Zarokh", "@bossfour", "Fourth floor of the Trial of the Sekhemas.", [["Djinn Barya", "Key", "A Barya from areas of level 75 and up."]]],
        ["Trialmaster", "@wager", "After a 10-round Trial of Chaos.", [["Victorious Fate", "Key", "The three Fates: Cowardly, Deadly and Victorious."]]]
    ] },
    { h: "Before you go in" },
    { rows: [
        ["@c_shield", "Resistances", "75% fire, cold and lightning; chaos as high as you can."],
        ["@flasks", "Flasks and charms", "A charm against freezing or stunning fits most of these fights."],
        ["@gold", "Or sell the key", "The keys are wanted. If a boss is too hard, sell his key and come back later."]
    ] },
    { go: [["win:poe2.price", "Open Price Check: what a key is worth"]] },
    { video: [["2swpMpAiPC8", "Arbiter of Divinity: every ability", "PhazePlays", "7:17", "en", "Made for 0.5"], ["CqJky769T94", "How to get the Origin Core", "TranePanos", "10:21", "en", "Made for 0.5"], ["tbVDLVHheHk", "The Vessel of Kulemak (1.0)", "Shadow Banned", "5:14", "en"], ["jWZATw8vhAU", "The Bodach (1.0)", "Basama", "4:33", "en"]] }
] }
]
