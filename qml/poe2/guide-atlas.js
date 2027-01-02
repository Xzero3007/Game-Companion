.pragma library
// The GUIDE's pages on the Atlas (1.0). How a page is built: guidekit.js.
// Facts: the game's texts (poe2db.tw), Maxroll's guides for 1.0. What is
// not confirmed says so (`unsure`).

var TOPICS = [
{ id: "atlas", title: "The Atlas: how to start", pic: "@mapdevice", lead: "After the campaign comes the endgame: the Atlas, an endless world map. Each dot on it is a map. You open it with a Waystone, clear it, and the dots beside it open up.", blocks: [
    { video: [["J8eQQMGDiXo", "What to do after the campaign: quick Atlas guide", "GhazzyTV", "11:26", "en"], ["4IK3r139YRI", "Endgame guide for beginners", "Lowepe", "8:05", "de"], ["Q2S9Kqtg538", "Endgame guide: what to do first", "Rhykker", "32:44", "en"]] },
    { h: "The way in" },
    { steps: [
        ["Finish the campaign and the three interludes", "You are about level 65 then. Talk to Doryani in the Ziggurat: he opens the map device."],
        ["Go to the Precursor Tower", "It lies north-west of the start. Do this first: it uncovers a big area and with it the Precursor Fortress."],
        ["Work through the Fortress", "Its maps with an icon have an Ancient modifier. Use the Precursor Relay at their end: each gives a point for the Atlas tree."],
        ["Two gates, two vaults", "East and West Gate (tier 5), then the East and West Vault of Enigmas (tier 10). They give what you need for the next step."],
        ["Arbiter of Ash", "He waits in the Burning Monolith, in the middle of the Fortress. Beat him and the inner part opens."],
        ["Arbiter of Divinity", "Two halls (tier 15) give you an Origin Spark and an Origin Cradle. In the Origin Tower they become an Origin Core, and with it you reach him."]
    ], scene: { h: 210, nodes: [[2, 50, "@ziggurat", "Ziggurat", [0]], [17, 50, "@beacon", "Tower", [1]], [32, 50, "@passive", "Fortress", [2]], [47, 18, "@vault", "West vault", [3]], [47, 82, "@vault", "East vault", [3]], [66, 50, "@ash", "Arbiter of Ash", [4]], [83, 18, "Origin Spark", "Spark", [5]], [83, 82, "Origin Cradle", "Cradle", [5]], [97, 50, "@divinity", "Divinity", [5]]], links: [[0, 1], [1, 2], [2, 3], [2, 4], [3, 5], [4, 5], [5, 6], [5, 7], [6, 8], [7, 8]] } },
    { h: "Where the other things are, seen from the start" },
    { compass: [["N", "@temple", "Atziri's Temple"], ["NW", "@beacon", "Tower and Fortress"], ["W", "@ritual", "Ritual: Caer Tarth"], ["SW", "@delirium", "Delirium: The Withered Willow"], ["S", "@breach", "Breach: the Monastery"], ["SE", "@expedition", "Expedition: Kingsmarch"], ["E", "@abyss", "Abyss: Well of Souls. Castles: The Last Bastion"]] },
    { h: "What the signs on the map mean" },
    { cards: [
        ["@mapboss", "Map boss", "A map with a normal boss."], ["@powerboss", "Powerful Map Boss", "Much harder, better loot, and very often a Waystone one tier higher."],
        ["@corruption", "Corruption", "A corrupted area with its own extra rule."], ["@nexus", "Corrupted Nexus", "The source of the corruption, with a strong boss."],
        ["@irradiated", "Irradiated", "Monsters are one level higher."], ["@unique", "Unique map", "A special place with its own rewards."],
        ["@trader", "Wandering Trader", "May offer you something powerful."], ["@hideout", "Hideout", "Clear it and you can live there."],
        ["@conquer", "Army battle", "Belongs to the castles."]
    ] },
    { h: "Tips that save time" },
    { rows: [
        ["@checkpoint", "Checkpoints", "When all are lit and the map is done, what is left shows on the minimap."],
        ["@rare", "The goal", "A map counts as done when its boss is dead. The rest is for loot."],
        ["@grave", "Dangerous extras last", "Kill the map boss first, then do Breach, Ritual and the like. If you die there, the map still counts."]
    ] },
    { go: [["waystones", "Waystones"], ["tablets", "Tablets"], ["atlastree", "The Atlas tree"], ["dying", "What happens when you die"]] }
] },
{ id: "waystones", title: "Waystones", pic: "Waystone (Tier 15)", lead: "A Waystone is the key to one map. Its tier decides how strong the monsters are, its mods how dangerous and how rewarding the map is.", blocks: [
    { recipe: ["Waystone (Tier 1)", "+", "@mapdevice", ">", "#One map"] },
    { h: "The tiers" },
    { rows: [
        ["Waystone (Tier 1)", "Tier 1 to 5, white", "Tier 1 is an area of level 65. Each tier is one level more."],
        ["Waystone (Tier 10)", "Tier 6 to 10, yellow", "From here many bigger things open, such as Grand Expeditions (tier 6)."],
        ["Waystone (Tier 15)", "Tier 11 to 15, red", "Tier 15 is level 79."],
        ["Waystone (Tier 16)", "Tier 16", "Only one way: corrupt a tier 15 with a Vaal Orb and be lucky."]
    ] },
    { h: "How to get higher ones" },
    { steps: [
        ["Hunt Powerful Map Bosses", "Only they can drop a Waystone of a higher tier than the map. Use your best Waystones there, and cheap ones on the way to them."],
        ["Three become one", "Three Waystones of one tier give one of the next tier at the Reforging Bench."],
        ["Buy from Doryani", "He sells Waystones for gold and has new ones each time you gain a level."],
        ["Put mods on them", "More mods mean a better chance that Waystones drop."]
    ], scene: { h: 160, nodes: [[10, 50, "@powerboss", "Powerful boss", [0]], [37, 50, "Waystone (Tier 11)", "3 of a tier", [1]], [64, 50, "@ziggurat", "Doryani", [2]], [90, 50, "Exalted Orb", "Mods", [3]]], links: [[0, 1], [1, 2], [2, 3]] } },
    { h: "Mods: more loot, fewer lives" },
    { recipe: ["Waystone (Tier 15)", "+", "Orb of Alchemy", ">", "#Rare, 4 mods", "+", "Exalted Orb", ">", "#up to 6 mods"] },
    { p: "Each mod makes the map harder and raises the loot. And each mod takes away a try: with all 6 mods you have only one. If your character is not that sturdy, stop at 5 or less." },
    { rows: [
        ["Liquid Paranoia", "Emotions on a Waystone", "The emotions from Delirium can be put on a Waystone as well. Paranoia brings more rare monsters, which drop most of the currency."],
        ["Vaal Orb", "Corrupting", "May raise it to tier 16, change all mods, or do nothing. After that it cannot be changed."]
    ] },
    { go: [["win:poe2.waystones", "Open the Waystones window: mark the mods your build should avoid"]] },
    { video: [["wFBfYx3lyLA", "How to reach tier 15 Waystones fast", "CyclonDefinitiv", "7:23", "en"], ["ZC_5ysCZ9QY", "Do this in your first 10 maps", "RyxexGaming", "9:37", "en"]] }
] },
{ id: "tablets", title: "Tablets and towers", pic: "@beacon", lead: "A Tablet adds something to your map: a Breach, a Ritual, a stronger boss. You put it into the map device together with the Waystone.", blocks: [
    { recipe: ["Waystone (Tier 15)", "+", "Breach Tablet", ">", "#Map with a Breach"] },
    { h: "All kinds" },
    { cards: [
        ["Breach Tablet", "Breach", "Adds a Breach."], ["Abyss Tablet", "Abyss", "Adds Abysses."], ["Ritual Tablet", "Ritual", "Adds ritual altars."],
        ["Delirium Tablet", "Delirium", "Adds the mirror."], ["Expedition Tablet", "Expedition", "Adds an Expedition."], ["Temple Tablet", "Temple", "Adds Vaal Beacons for Atziri's Temple."],
        ["Overseer Tablet", "Overseer", "Makes the map boss stronger and richer. Good for higher Waystones."], ["Irradiated Tablet", "Irradiated", "Monsters are one level higher."]
    ] },
    { h: "How they work" },
    { rows: [
        ["Overseer Tablet", "Ten uses", "A normal Tablet lasts for 10 maps. Unique ones for 1 to 5."],
        ["Orb of Augmentation", "They can be crafted", "Like a Waystone, with orbs. Making one Rare with up to 4 mods needs a node of the Atlas tree."],
        ["@chest", "They bring new ones", "The more you use, the more you find of the same kind. Don't hoard them."]
    ] },
    { h: "Precursor Towers" },
    { steps: [
        ["Find a tower on the Atlas", "Towers are maps of their own."],
        ["Beat its boss", "It waits at the end."],
        ["Light the beacon", "Use the Precursor Beacon behind the boss. Without that the tower does not count."],
        ["Look around", "A big piece of the Atlas is uncovered, and you get a Tablet."]
    ], scene: { h: 150, nodes: [[10, 50, "@mapdevice", "Tower map", [0]], [37, 50, "@mapboss", "Boss", [1]], [64, 50, "@beacon", "Beacon", [2]], [90, 50, "Overseer Tablet", "Tablet", [3]]], links: [[0, 1], [1, 2], [2, 3]] } },
    { video: [["t2a4OzRNWlc", "How to juice maps: 9 ways ranked", "exilebrief", "8:15", "en"], ["Lx6ns3JOLbI", "Farming Tablets for fun and profit", "Bedzy", "8:52", "en"]] }
] },
{ id: "atlastree", title: "The Atlas tree", pic: "@passive", lead: "A passive tree, not for your character but for your maps: more Waystones, more monsters, better loot. Open it with Ctrl+U or from the Atlas.", blocks: [
    { h: "Where the points come from" },
    { rows: [
        ["@passive", "The main tree: 75 points", "From maps with an icon in the Precursor Fortress and from quest goals. You can take every node, and there are more points than you need, so you may skip maps."],
        ["@abyss", "Abyss, Breach, Ritual, Delirium", "Each has a tree of its own. Its first points come from that mechanic's quest, later ones from beating its boss again."],
        ["@expedition", "Expedition", "Has no tree of its own."]
    ] },
    { h: "Some nodes ask you to choose" },
    { p: "Since 1.0 several nodes offer more than one version, for example whether maps with a powerful boss get an extra Essence, a Summoning Circle or a Rogue Exile. Nodes that make maps harder are a choice too: you don't have to take the danger." },
    { rows: [["@quest", "A good start", "The nodes Pathkeepers and Atop the World bring more Waystones from tier 6 on."]] },
    { video: [["pBubAUiroKs", "Atlas tree simply explained: get these 16 points first", "Chrix1848", "11:11", "en"], ["-0t1IxGOc60", "Everything about Atlas progression in 1.0", "cArn_", "25:55", "en"]] },
    { unsure: ["How many points the boss fights give differs between sources for Delirium (2 or 3 each time). The patch notes for 1.0 say 3 for the league bosses."] }
] },
{ id: "masters", title: "Masters of the Atlas", pic: "@npc", lead: "Three people on the Atlas help you: Doryani, Hilda and Jado. Each has 12 abilities, of which you switch on up to 4. Only one master counts at a time, and you may change any time for free.", blocks: [
    { h: "Click a master" },
    { pick: [
        ["Doryani", "@nexus", "Opens with your first Corrupted Nexus. His quest: three Nexuses, then the Immured Fury. He makes maps safer, or much harder and richer.", [
            ["@portal", "Stitch the Flesh", "One more revival in your maps, up to 6. The best one to begin with."],
            ["Waystone (Tier 15)", "Improved Calibration", "25% more effect of the prefixes or of the suffixes of your Waystones."],
            ["@irradiated", "Disengaged Safeties", "Your maps are irradiated: monsters one level higher."],
            ["@bi_forest", "Remnants of Greatness", "Map bosses may guard a Terraformer, which changes the kind of landscape of maps nearby."],
            ["@ash", "Head of the Snake", "Pinnacle bosses: 25% chance of one more unique, but no revival there."]]],
        ["Hilda", "@powerboss", "Her campsite lies a little south-west of the start. Her quest: four Great Beasts, marked map bosses. She is about strong monsters.", [
            ["@powerboss", "Mighty Prey", "25% chance that a map boss becomes a Powerful Map Boss. Good for higher Waystones."],
            ["@rare", "Breeding Season", "15% more rare monsters, with more mods."],
            ["@wisp", "Will of the Draíocht", "Azmeri Spirits leave rare monsters alone and go for unique ones."],
            ["@exile", "Dangerous Game", "Rogue Exiles may flee to the next map and come back with better gear."],
            ["Breach Tablet", "Ancient Inscriptions", "Tablets work better for each kind you use in the map."]]],
        ["Jado", "@unique", "Opens with an Anomaly Map near the start, the Sealed Vault. His quest: the four Anomaly Maps. He is about uniques and surprises.", [
            ["@chestunique", "In The Wrong Hands", "Powerful Map Bosses drop one more unique item."],
            ["@strongbox", "Trove Seekers", "Strongboxes are twice as likely to be unique ones, and there are more rare chests."],
            ["Vaal Orb", "Unexpected Missions", "Corrupted Waystones get one more mod, and open a random map."],
            ["@shrine", "Long Days", "20% more chance of extra content in maps."],
            ["Uncut Support Gem", "Untold Histories", "More Lineage Supports."]]]
    ] },
    { h: "How to get all 12" },
    { p: "The abilities lie in four rows of three. Each part of the master's quest opens one more row." },
    { video: [["VZKnYzzQH0M", "Where the three masters are", "ChibaTTV", "4:41", "pt", "Just watch where they stand"], ["sTSKfizpjaE", "Doryani's quest and +1 revival", "TheBugWarrior", "2:36", "en", "Made for 0.5"]] },
    { unsure: ["One guide says 3 abilities at a time, poe2db says 4. The game shows your own number."] }
] },
{ id: "citadels", title: "Citadels and the Burning Monolith", pic: "@citadel", lead: "Three kinds of big fortresses on the far Atlas. Each has one boss and drops one of the three Crisis Fragments. Together they open the fight against the Arbiter of Ash.", blocks: [
    { recipe: ["Ancient Crisis Fragment", "+", "Faded Crisis Fragment", "+", "Weathered Crisis Fragment", ">", "@ash"] },
    { h: "How to spot them in the fog" },
    { cards: [
        ["@bi_desert", "Copper Citadel", "Orange flickering beam. Green metal tents in the desert. Boss: Jamanra. Drops the Faded Crisis Fragment."],
        ["@bi_forest", "Iron Citadel", "Blue beam. Black walled town in forest and grassland. Boss: Count Geonor. Drops the Weathered Crisis Fragment."],
        ["@vault", "Stone Citadel", "Red beam. Big stepped pyramid. Boss: Doryani. Drops the Ancient Crisis Fragment."],
        ["Origin Spark", "Patriarch and Matriarch Halls", "Smooth orange beam. A square and a round building. Give Origin Spark and Origin Cradle."]
    ] },
    { h: "How to find many" },
    { rows: [
        ["@beacon", "Towers", "They uncover the most."],
        ["@bi_water", "One direction", "Go one way, along coasts and lakes, and don't come back over the same ground."],
        ["@conquer", "Castle hopping", "Start again beside a far castle of your faction."],
        ["Waystone (Tier 15)", "Waystone Drop Chance", "On the Waystone it also raises how many fragments drop. On Tablets it no longer does since 1.0."]
    ] },
    { note: "A citadel needs a good tier 15 Waystone. You can only try as often as the map allows, so go in prepared. Patriarch and Matriarch Halls cannot be repeated after a death that used up your tries." },
    { go: [["hunting", "Castle hopping"], ["bosses", "All big bosses and how to reach them"]] },
    { video: [["qqDN9NQLjg8", "How to unlock and beat the Arbiter of Ash", "TheBugWarrior", "5:22", "en", "Made for 0.5"]] }
] },
{ id: "nexus", title: "Corruption and Cleansed maps", pic: "@nexus", lead: "Red spots on the Atlas are corrupted. In their middle sits a Corrupted Nexus. Beat its boss and the whole area is cleansed, and then maps there can drop Fracturing Orbs.", blocks: [
    { steps: [
        ["Find the red area", "Its maps carry the corruption sign and an extra rule each."],
        ["Work towards the middle", "The Nexus is the dot with the big red sign. Your Waystone needs at least 4 mods there."],
        ["Kill the source", "A strong corrupted boss."],
        ["Run the Cleansed maps", "The maps around it are now cleansed. Their monsters are strange and strong, and they can drop Fracturing Orbs."]
    ], scene: { h: 170, nodes: [[10, 50, "@corruption", "Corrupted", [0]], [37, 50, "@nexus", "Nexus", [1, 2]], [64, 22, "@cleansed", "Cleansed", [3]], [64, 78, "@cleansed", "Cleansed", [3]], [90, 50, "Fracturing Orb", "Orb", [3]]], links: [[0, 1], [1, 2], [1, 3], [2, 4], [3, 4]] } },
    { h: "What you get" },
    { rows: [
        ["Fracturing Orb", "Fracturing Orb", "Locks one random mod of a Rare item with at least four mods for good. Very much wanted."],
        ["@unique", "Uniques of the Nexus", "The Gnashing Sash (belt), Death Articulated (gloves), Bursting Decay (ring). All cost you life every second and give a lot for it."],
        ["@nexus", "Doryani", "Your first Nexus opens his abilities on the Atlas."]
    ] },
    { go: [["masters", "Masters of the Atlas"], ["locking", "What fracturing does"]] },
    { video: [["3UTMooWHPpM", "Fracturing Orbs in Cleansed maps (1.0)", "Recoil Mojo", "1:43", "en"], ["tLnS0IXObz4", "Fracturing Orb farming guide (1.0)", "Anvil", "6:41", "en"]] }
] },
{ id: "anomaly", title: "Anomaly Maps", pic: "@vault", lead: "Four strange maps that each want something from you before they open up. Their bosses drop Lineage Supports, and Jado wants all four.", blocks: [
    { h: "Click a map" },
    { pick: [
        ["Sealed Vault", "@vault", "A Vaal vault. Jado's quest begins here.", [["Idol of Estazunti", "How to open it", "Find a Vessel of Estazunti in one of the maps connected to it and use it."]]],
        ["The Jade Isles", "@jade", "Karui islands.", [["@beacon", "How to open it", "A maelstrom blocks the way. Find a Karui Beacon in a map nearby and light it."]]],
        ["Sacred Reservoir", "@reservoir", "A Maraketh place full of time magic.", [["@checkpoint", "How to open it", "A sandstorm blocks the way. Find three Temporal Tethers in maps nearby and use them."]]],
        ["Derelict Mansion", "@mansion", "An old Ezomyte house.", [["@wisp", "How to open it", "Find the Draíocht hengestones, a ring of standing stones, in maps nearby and use them."]]]
    ] },
    { rows: [
        ["@quest", "Look on the Atlas", "Hover the map there: it says what is needed. The maps nearby that hold it have to be cleared first."],
        ["@grave", "Be careful", "Since 1.0 these four can be failed: once your tries are used up, they are gone."],
        ["Uncut Support Gem", "Loot", "Their bosses are Deadly and may drop a Lineage Support of their own."]
    ] },
    { video: [["wvpAOyGpbc0", "Sacred Reservoir, step by step", "KpShamino", "6:09", "en", "Made for 0.5"], ["kxzDD9t8s9c", "Derelict Mansion, step by step", "KpShamino", "5:06", "en", "Made for 0.5"], ["n61nQYiMqz8", "The Jade Isles in one minute", "How To BOZ", "1:14", "en"]] },
    { unsure: ["What to do inside each map is not described here: only how to open it. The videos show it."] }
] },
{ id: "extras", title: "Shrines, strongboxes, exiles and more", pic: "@strongbox", lead: "Small things that can wait in any map. The game calls them extra content. Each has its own sign.", blocks: [
    { h: "Click one" },
    { pick: [
        ["Shrine", "@shrine", "Kill the monsters that worship it, then touch it. You take its power for a while.", [["Omen of Answered Prayers", "Tip", "This omen gives the next shrine one more effect."]]],
        ["Strongbox", "@strongbox", "A locked chest. Opening it lets packs of monsters loose, and when they are dead it opens.", [["Orb of Alchemy", "Craft it first", "You can use orbs on it before you open it: more danger, more loot."], ["Cryptic Key", "Cryptic Key", "Lets you open one strongbox a second time."], ["@chestunique", "Unique strongboxes", "Rare, with special loot."]]],
        ["Essence", "@essence", "A monster frozen in crystal. Free it and kill it, and it drops the essences you see beside it.", [["Vaal Orb", "Corrupt it", "A Vaal Orb on the crystal changes the essences, sometimes into the strong corrupted ones."]]],
        ["Azmeri Spirit", "@wisp", "A light that flees from you. Chase it past monsters: each one it touches grows stronger. It then possesses a rare or unique monster, and that one drops more.", [["Omen of the Hunt", "Tip", "The more monsters it touched before, the better the loot."], ["Rite of Passage", "Loot", "Idols, and the charm Rite of Passage."]]],
        ["Rogue Exile", "@exile", "An enemy built like a player, with real skills. Kill them and you get the gear they wear.", [["@grave", "Careful", "If they kill you they leave, with everything."]]],
        ["Summoning Circle", "@circle", "A ring of stones. Use it and a boss appears.", [["@mapboss", "Several circles", "If a map holds more than one, runes let you use the same circle again."]]],
        ["Bosses", "@powerboss", "Three strengths.", [["@mapboss", "Map boss", "The normal one."], ["@powerboss", "Powerful", "Better loot, Waystones of a higher tier."], ["@citadel", "Deadly", "Only in certain maps. They drop special items, such as keys to the big bosses."]]]
    ] },
    { video: [["0AlRthUIbn8", "Azmeri Spirits and strongboxes (1.0)", "The_Benderr", "42:12", "en"], ["zCxBUAogp0w", "Summoning Circles", "MrkoVe", "9:47", "en"]] }
] },
{ id: "special", title: "Special places and keys", pic: "Twilight Reliquary Key", lead: "Places on the Atlas that work differently from a normal map.", blocks: [
    { rows: [
        ["@hideout", "Hideouts", "A map that can become your home once you have cleared it. Some hold a Corrupted Precursor Beacon."],
        ["@cbeacon", "Corrupted Precursor Beacon", "Put extra rules on one map and its neighbours. When the last of them is done, a chest with a special reward appears."],
        ["Twilight Reliquary Key", "Reliquary Keys", "Open the Reliquary Vault, a Vaal vault with a sure reward. Each key says what is inside. They come from the big bosses and a unique strongbox."],
        ["@unique", "Unique maps", "Such as Untainted Paradise with a lot of experience, or Moment of Zen with one free unique item. Tablets and the like add nothing there."],
        ["@bi_mountain", "Cities", "Faridun (desert), Ezomyte (forest and grass) and Vaal cities hold the citadels. Abandoned cities are full of undead and chests; invaded ones have 15 extra packs of another people."],
        ["@exile", "Rogue Exile Hunting Ground", "Two more Rogue Exiles and five packs of rare beasts."],
        ["@fury", "Immured Fury", "The last boss of Doryani's quest."],
        ["@passive", "Place of the Chosen", "Behind the Origin Tower. Each time a player of level 100 is sacrificed there, everyone in the league can fetch one passive point."]
    ] },
    { video: [["Q3L2bV5RlHE", "Endgame: everything you need to know (1.0)", "Mobalytics", "10:17", "en"]] },
    { unsure: ["Place of the Chosen and Moment of Zen come from players' pages, not from the game's texts."] }
] }
]
