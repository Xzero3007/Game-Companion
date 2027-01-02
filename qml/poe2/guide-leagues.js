.pragma library
// The GUIDE's pages on the league mechanics in maps (1.0). How a page is
// built: guidekit.js. Facts: the game's texts (poe2db.tw), Maxroll's guides
// for 1.0, the patch notes. What is not confirmed says so (`unsure`).

var TOPICS = [
{ id: "abyss", title: "Abyss", pic: "@abyss", lead: "Green glowing cracks in the ground. Kill what stands at them, and the same kind of monsters climbs out again, stronger and richer.", blocks: [
    { steps: [
        ["Kill the monsters at the cracks", "What you kill here decides what comes out: normal ones bring normal ones, rare ones bring rare ones."],
        ["Follow the crack to the pit", "The cracks close one after the other and lead to a pit."],
        ["Clear the pit", "Kill everything that climbs out. Then the pit closes and a chest, the Abyssal Trove, appears."],
        ["Maybe go deeper", "The last pit of a map can open a way down into the Abyssal Depths: many rare monsters with Abyssal mods, one level higher than the map, and valuable chests at the end."]
    ], scene: { h: 170, nodes: [[10, 50, "@abysscrack", "Crack", [0, 1]], [32, 50, "@abysscrack", "Crack", [0, 1]], [54, 50, "@abysspit", "Pit", [2]], [76, 20, "@abysschest", "Trove", [2]], [90, 70, "@depths", "Depths", [3]]], links: [[0, 1], [1, 2], [2, 3], [2, 4]] } },
    { h: "Good neighbours of a crack" },
    { cards: [
        ["@rare", "Rare monster", "Comes back as a rare Abyssal one that keeps its mods."], ["@exile", "Rogue Exile", "Comes back Lichborn. Can drop the jewel Heart of the Well."],
        ["@essence", "Essence", "Drops one more essence."], ["@mapboss", "Map boss", "Calls a huge Abyssal creature."]
    ] },
    { h: "The quest and the big boss" },
    { steps: [
        ["Well of Souls", "After your first Abyss it shows up east of the start on the Atlas."],
        ["Follow the great cracks", "They run over the Atlas from the Well. The maps on them give points for the Abyss tree."],
        ["Two commanders", "At the ends wait Vandroth and Tasgul in the Abyssal Depths. They drop Kulemak's Invitation."],
        ["Vessel of Kulemak", "Use the invitation at the Well of Souls. After the win you choose: take the finger and go, or steal a lich's power, up to three times. Each makes the boss harder and adds a mod to the ring Grip of Kulemak."]
    ], scene: { h: 150, nodes: [[10, 50, "@well", "Well of Souls", [0]], [37, 50, "@abyss", "Maps", [1]], [64, 50, "Kulemak's Invitation", "Invitation", [2]], [90, 50, "Grip of Kulemak", "Kulemak", [3]]], links: [[0, 1], [1, 2], [2, 3]] } },
    { h: "What only drops here" },
    { rows: [
        ["Ancient Rib", "Bones", "For Desecration: jawbone for weapons, rib for armour, collarbone for jewellery, cranium for jewels."],
        ["Omen of Light", "Omens", "Omen of Light, of Abyssal Echoes and others that steer Desecration. Some are worth a lot."],
        ["Amanamu's Gaze", "Eyes", "Amanamu's, Kurgal's and Ulaman's Gaze go into sockets."],
        ["Undying Hate", "Uniques", "The Unborn Lich, Darkness Enthroned, Undying Hate, Grip of Kulemak, Heart of the Well."]
    ] },
    { go: [["desecration", "How Desecration works"], ["win:poe2.reference", "Open Reference: what the three lords can offer"]] },
    { video: [["pEXjL27LtC8", "The only Abyss guide you need", "Spud the King", "20:32", "en"], ["tbVDLVHheHk", "The Vessel of Kulemak", "Shadow Banned", "5:14", "en"]] }
] },
{ id: "breach", title: "Breach", pic: "@breach", lead: "A glowing hand on the ground. Touch it and another world breaks through, full of monsters, for a short time. There are two kinds.", blocks: [
    { h: "Click the kind" },
    { pick: [
        ["Unstable Breach", "@breachhand", "A hand. You race against the clock.", [
            ["@breachhand", "1. Run over the hand", "The Breach opens and grows."], ["@rare", "2. Kill, kill, kill", "Each kill gives more time. Fill the bar before the time is over, and the Breach is stabilised."],
            ["@breachboss", "3. Kill the rare ones", "They come when it is stable. When they are dead it closes and you get your loot."], ["@bi_grass", "Tip", "Wide open maps are best: walls leave less room for monsters."]]],
        ["Breach Hive", "@breachboss", "A nest. You defend Ailith in the middle.", [
            ["@breachhand", "1. Break the walls", "Run through the walls around Ailith before you begin."], ["@npc", "2. Start", "She closes the Breach."], ["@rare", "3. Hold out", "Waves of monsters run to the middle. When all are beaten you get your loot."]]]
    ] },
    { h: "The quest" },
    { steps: [
        ["The Monastery of the Keepers", "South of the start on the Atlas. Here stands the Genesis Tree."],
        ["Five Breaches", "Ailith asks for five. Then she gives you a Breachstone."],
        ["The Stronghold", "The Breachstone uncovers a Breach Stronghold on the Atlas. Its maps give points for the Breach tree."],
        ["Tul and Esh", "In the Hive Colony in its middle. They leave a Breachlord Sac."],
        ["Xesht", "Behind the Genesis Tree a hidden way leads to the Dreamer. Put the Sac in, and fight Xesht, We That Are One."]
    ], scene: { h: 150, nodes: [[8, 50, "@tree", "Monastery", [0]], [30, 50, "@breach", "5 Breaches", [1]], [51, 50, "Breachstone", "Stronghold", [2]], [72, 50, "Breachlord Sac", "Tul and Esh", [3]], [92, 50, "@breachboss", "Xesht", [4]]], links: [[0, 1], [1, 2], [2, 3], [3, 4]] } },
    { h: "Later, again and again" },
    { recipe: ["#300", "Breach Splinter", ">", "Revelatory Wombgift", ">", "Breachstone", ">", "#New Stronghold"] },
    { h: "What only drops here" },
    { rows: [
        ["Flesh Catalyst", "Catalysts", "Raise the quality of rings and amulets and with it certain mods. Refined ones do that for jewels."],
        ["Lavish Wombgift", "Wombgifts and Hiveblood", "For the Genesis Tree."],
        ["Breach Ring", "Breach Rings", "60 of them buy a Grasping Mail, a body armour that can roll ring mods. First bring the Head of Vruun to Ailith."]
    ] },
    { go: [["genesis", "The Genesis Tree"], ["quality", "Quality and catalysts"]] },
    { video: [["7F7ba_05P94", "Breach farm and Atlas tree guide (1.0)", "ronarray", "12:18", "en"], ["8xSbegCB9zU", "Breach and Hiveblood farming (1.0)", "DEADRABB1T", "26:16", "en"]] }
] },
{ id: "genesis", title: "The Genesis Tree", pic: "@tree", lead: "A tree in the Monastery of the Keepers that grows items for you. Breaches give you what it needs: Hiveblood and Wombgifts.", blocks: [
    { recipe: ["Signet Wombgift", "+", "#Hiveblood", ">", "@tree", ">", "#A ring"] },
    { h: "Which Wombgift gives what" },
    { cards: [
        ["Signet Wombgift", "Signet", "Rings."], ["Ornate Wombgift", "Ornate", "Amulets."], ["Banded Wombgift", "Banded", "Belts."],
        ["Lavish Wombgift", "Lavish", "Currency and catalysts."], ["Revelatory Wombgift", "Revelatory", "Breachstones."]
    ] },
    { h: "How to use it" },
    { steps: [
        ["Collect", "Hiveblood comes from every Breach monster, Wombgifts from finished Breaches. You can hold at most 100,000 Hiveblood, so spend it in time."],
        ["Hatch", "Put a Wombgift into the tree and pay with Hiveblood."],
        ["Let the branch grow", "Rings, amulets, belts and currency each have a branch with a small passive tree of its own. The more you hatch, the more points you have there."],
        ["Choose points", "They make certain mods more likely on what you hatch. That way the tree becomes a way of crafting."]
    ], scene: { h: 150, nodes: [[10, 50, "@breach", "Breach", [0]], [37, 50, "Ornate Wombgift", "Wombgift", [0, 1]], [64, 50, "@tree", "Genesis Tree", [1, 2, 3]], [90, 50, "Solar Amulet", "Item", [3]]], links: [[0, 1], [1, 2], [2, 3]] } },
    { video: [["wRlVmm532y0", "Printing rings with the Genesis Tree (1.0)", "SaVeQ", "26:29", "en"], ["HWAgQ7YK_p8", "Farm Breach and max the tree", "Togee", "3:52", "en"]] },
    { unsure: ["Which points are best right now: that depends on prices and changes all the time."] }
] },
{ id: "ritual", title: "Ritual", pic: "@ritual", lead: "Three or four altars in a map. At each the monsters you killed there come back to life. Killing them again earns Tribute, and with Tribute you buy omens and uniques.", blocks: [
    { steps: [
        ["Clear around the altar", "First kill everything near it: those monsters are the ones that come back."],
        ["Start the altar", "You are locked in the circle until all are dead again."],
        ["Do the other altars", "Finish all of them: each gives Tribute for the same list."],
        ["Shop", "Open the list with V or the sign on the screen and spend your Tribute before you leave. It is lost with the map."]
    ], scene: { h: 160, nodes: [[10, 50, "@rare", "Clear", [0]], [37, 22, "@r_rune", "Altar 1", [1]], [50, 78, "@r_rune", "Altar 2", [2]], [64, 22, "@r_rune", "Altar 3", [2]], [90, 50, "Omen of Whittling", "Shop", [3]]], links: [[0, 1], [1, 2], [2, 3], [3, 4]] } },
    { h: "What to do with Tribute" },
    { cards: [
        ["Omen of Whittling", "Take", "Buy the item."], ["Omen of Refreshment", "Defer", "Pay a part now. It surely comes back in a later ritual and is cheaper then. For things you can't afford yet."],
        ["Chaos Orb", "Reroll", "New items in the list."], ["An Audience with the King", "Offer the rest", "Give what is left to the King in the Mists. When the bar is full you get An Audience with the King."]
    ] },
    { note: "Keep 1000 to 1500 Tribute after your last reroll. Then you can still defer something very expensive when it turns up." },
    { h: "From the King to the Bodach" },
    { steps: [
        ["Caer Tarth", "West of the start on the Atlas. Talk to Aoife there."],
        ["King in the Mists", "With An Audience with the King in your bag, a hidden place shows up on the Atlas: the Crux of Nothingness. He drops the Head of the King."],
        ["Rite of the Nameless", "Put the head on the effigy in Caer Tarth and click a row of maps: a start and 5 more. For those you pick what shall be in the shop, even a Divine Orb. Choose a place from which 6 open maps lie in a row."],
        ["Call of the Shadows", "Each of these maps drops one."],
        ["The Bodach", "With them you fight the last boss at Caer Tarth."]
    ], scene: { h: 150, nodes: [[8, 50, "@ritual", "Caer Tarth", [0]], [30, 50, "An Audience with the King", "The King", [1]], [51, 50, "Head of the King", "Rite", [2]], [72, 50, "Call of the Shadows", "6 maps", [3]], [92, 50, "@f_undead", "The Bodach", [4]]], links: [[0, 1], [1, 2], [2, 3], [3, 4]] } },
    { h: "In the fight with the King" },
    { rows: [["@c_stone", "Be still, or move", "He says which: in one rite you must not move much, in the other you must not stand. Otherwise you are stunned."], ["@c_doom", "Red glow", "A slam you cannot evade. Step away."]] },
    { video: [["spiM_J9R7Nk", "Full Ritual guide (1.0)", "Medieval Marty", "19:58", "en"], ["f1AnoIrCGnI", "The Rite of the Nameless, slowly explained", "StarGazr44", "11:55", "en", "Made for 0.5"], ["jWZATw8vhAU", "The Bodach fight (1.0)", "Basama", "4:33", "en"]] }
] },
{ id: "delirium", title: "Delirium", pic: "@delirium", lead: "A mirror stands near the start of the map. Walk through it, and fog rolls over the map. In the fog the monsters are stronger and drop more.", blocks: [
    { steps: [
        ["Go through the mirror", "The fog begins there and moves slowly on through the map."],
        ["Stay in the fog", "Outside it for more than 4 seconds and it is over. So move on all the time, don't turn back for loot."],
        ["Break the mirrors", "Small broken mirrors stand in the fog. When you come near they burst and let out more monsters."],
        ["Reach the map boss", "The bar at the bottom shows how far it is and what waits on the way."]
    ], scene: { h: 160, nodes: [[10, 50, "@mirror", "Mirror", [0]], [32, 50, "@you", "You", [1]], [54, 24, "@s_purple", "Rare monsters", [2]], [54, 78, "@s_blue", "Shards", [2]], [76, 50, "@s_orange", "Extra boss", [3]], [93, 50, "@mapboss", "Map boss", [3]]], links: [[0, 1], [1, 2], [1, 3], [2, 4], [3, 4], [4, 5]] } },
    { h: "The signs on the bar" },
    { cards: [
        ["@s_purple", "Purple or blue", "More rare monsters."], ["@s_orange", "Orange", "A boss: Kosis or Omniphobia."], ["@s_red", "Red", "The Loathsome Mire, a small place of its own. Follow the blood to an amulet with two instilled passives."]
    ] },
    { h: "The quest" },
    { steps: [
        ["The Withered Willow", "South-west of the start, beside a very foggy area."],
        ["Clear the foggy maps", "Kill their bosses while the fog is running. Each gives a point for the Delirium tree, and the whole area gets foggier."],
        ["Up to 100%", "Then one of the maps becomes the Simulacrum of Delusion."],
        ["Simulacrum", "Seven waves. The last one leaves Raven's Reflection."],
        ["Tangmazu", "Put the Reflection into the mirror at The Withered Willow and fight The Raven Trickster."]
    ], scene: { h: 150, nodes: [[8, 50, "@delirium", "The Willow", [0]], [30, 50, "@mirror", "Foggy maps", [1, 2]], [51, 50, "Simulacrum", "Simulacrum", [3]], [72, 50, "Raven's Reflection", "Reflection", [3, 4]], [92, 50, "@eye", "Tangmazu", [4]]], links: [[0, 1], [1, 2], [2, 3], [3, 4]] } },
    { h: "New fog after the quest" },
    { rows: [
        ["@grandmirror", "Grand Mirror", "A map boss killed in the fog may call one on a map nearby. Type Grand Mirror into the Atlas search, run that map in the fog, and choose where the new foggy area shall be."],
        ["Simulacrum Splinter", "300 Splinters", "Make a Simulacrum, for a map with 100% fog or more. They drop once you have the Atlas node Is this about me... or you?"]
    ] },
    { h: "What only drops here" },
    { rows: [
        ["Concentrated Liquid Isolation", "Liquid emotions", "Three of them put a passive on your amulet, at the bench in The Withered Willow. They also go on Waystones and jewels. Three of one kind make one of the next at the Reforging Bench."]
    ] },
    { go: [["simulacrum", "The Simulacrum and its three shards"], ["win:poe2.reference", "Open Reference: which emotions give which passive"], ["jewels", "Emotions on jewels"]] },
    { video: [["si15r5Y4PGs", "How Delirium actually works (1.0)", "LLSPEEDLL", "7:07", "en"], ["s2Z4MaxKlCE", "Why you get no splinters (1.0)", "exilebrief", "8:04", "en"]] }
] },
{ id: "simulacrum", title: "Simulacrum: the three shards", pic: "Simulacrum", lead: "Seven waves of monsters in the fog. Before each wave from the second on you choose one of three shards, and the choice counts for all waves that are left.", blocks: [
    { shot: "sim_hero", note: "Before wave 2 of 7. The three shards also show on the minimap." },
    { h: "The three shards" },
    { pick: [
        ["Apex Predators", "@sim_apex", "More bosses: each wave that is left gets one more boss.", [["@kosis", "Good if", "you kill single strong enemies fast."], ["@grave", "Better not if", "bosses live long with you. Then several soon stand there at once."]]],
        ["Pure Emotions", "@sim_pure", "More monsters: each wave that is left gets extra packs.", [["@rare", "Good if", "you clear packs fast. Guides call it the standard choice for most characters."], ["@grave", "Better not if", "you get surrounded easily."]]],
        ["Escalating Threats", "@sim_esc", "Harder rules: the area gets one more modifier, like a map mod. Mostly more danger and more loot.", [["@c_def", "Good if", "your character can take a lot. Guides say: rather late."], ["@grave", "Better not if", "it is already close."]]]
    ] },
    { h: "Try it: how your choices add up" },
    { p: "Click a shard before each wave. The signs show what works on that wave. An early choice counts more often than a late one." },
    { waves: 7 },
    { note: "Simplified: it assumes that the same shard adds up when taken more than once. The game only says that each choice counts for all waves that are left." },
    { h: "First pick up, then start" },
    { shot: "sim_warn", note: "When you start the next wave, everything still on the ground is destroyed. A stash stands there in the break: pick up, put away, choose a shard, start." },
    { h: "How it goes" },
    { steps: [
        ["Get in", "It appears on the Atlas when the fog there reaches 100%. Or you put 300 splinters together and use the Simulacrum on a map with at least 100% fog."],
        ["Unlock the shards", "You only get the choice with the Delirium node You can't just wake up from this one."],
        ["Survive seven waves", "The fog rises from 100% to 200%, so each wave is harder. Each also has its own random drawbacks."],
        ["Take Raven's Reflection", "It comes after the last wave. Bring it to the mirror in The Withered Willow: there waits Tangmazu, the last boss of Delirium."]
    ], scene: { h: 150, nodes: [[10, 50, "Simulacrum", "Get in", [0]], [37, 50, "@s_purple", "Shards", [1]], [64, 50, "@rare", "7 waves", [2]], [90, 50, "Raven's Reflection", "Reflection", [3]]], links: [[0, 1], [1, 2], [2, 3]] } },
    { note: "Later: the node Are you sure you want to do that? gives a 20% chance that you may take several shards at once." },
    { h: "The two bosses in the waves" },
    { rows: [
        ["@kosis", "Kosis, The Revelation", "The more dangerous one. Watch for the beam from his belly: step out to the side at once, it can kill you. The later the wave, the more likely he comes."],
        ["@s_orange", "Omniphobia, Fear Manifest", "Comes close and hits hard. Keep away or roll out of the blows. Has no loot list of its own."]
    ] },
    { h: "What Kosis can drop" },
    { cards: [["Assailum", "Assailum", "Helmet"], ["Perfidy", "Perfidy", "Body armour"], ["Collapsing Horizon", "Collapsing Horizon", "Quarterstaff"], ["Strugglescream", "Strugglescream", "Amulet"], ["Megalomaniac", "Megalomaniac", "Jewel"], ["Melting Maelstrom", "Melting Maelstrom", "Mana flask"]] },
    { video: [["P1j7ka2-3T0", "Are Simulacrums worth doing?", "OnesInTheChat", "15:49", "en", "Made for 0.5"], ["si15r5Y4PGs", "How Delirium actually works (1.0)", "LLSPEEDLL", "7:07", "en"]] },
    { unsure: [
        "How often you may die. Guides contradict each other. Take it that a death is expensive.",
        "How much more loot each shard brings. I found no numbers.",
        "The advice good if comes from guides and from thinking, not from the game. What the shards do is the game's text.",
        "Older guides speak of 15 waves. That is over: there are 7."
    ] }
] },
{ id: "expedition", title: "Expedition", pic: "@expedition", lead: "You dig up the past with explosives. You decide what you dig up, and with it how dangerous and how rewarding it gets.", blocks: [
    { h: "What lies in the ground" },
    { cards: [
        ["@redflag", "Red flags", "Buried Runic Monsters. Strong, and they drop a lot."], ["@rune", "Floating stones", "Remnants: pick a reward, then fight for it. The most valuable part."], ["@ex_chest", "Signs", "Chests. Take them when they are on the way."]
    ] },
    { steps: [
        ["Look around first", "Click the Remnants: each offers several rewards. Choose the one you want most."],
        ["Lay your explosives", "Click the sign left of your skills. Place them in a line, each within the circle of the one before. You can take the last one back."],
        ["Press the detonator", "It mostly stands in the middle, beside the trader. The explosions run along your line."],
        ["Fight", "What the explosions hit climbs out. Each rune on a Remnant is one more wave of monsters."],
        ["Collect", "Open the chests and click the button under the runes to get what you chose."]
    ], scene: { h: 170, nodes: [[8, 50, "@ex_det", "Detonator", [2]], [28, 50, "@ex_bomb", "1", [1, 2]], [46, 30, "@ex_bomb", "2", [1, 2]], [46, 82, "@redflag", "Runic monsters", [3]], [66, 50, "@rune", "Remnant", [0, 3]], [88, 50, "@ex_chest", "Loot", [4]]], links: [[0, 1], [1, 2], [1, 3], [2, 4], [4, 5]] } },
    { h: "Remnants: what to look for" },
    { rows: [
        ["@rune", "More runes, better loot", "A Remnant has 3 to 10 runes. Many runes mean better offers, and more waves."],
        ["@remnant", "A purple rune", "One rune is set from the start. Purple mostly means better loot."],
        ["@passive", "Once per character", "A few Remnants give something for good: +1 passive point, +10 Spirit or +5% to elemental resistances. Always take those."]
    ] },
    { h: "The sea and its bosses" },
    { steps: [
        ["Ruins of Kingsmarch", "On the coast south-east of the start. Talk to everyone with a sign."],
        ["Use a Logbook", "An Expedition Logbook uncovers a piece of the ocean, with maps that always have an Expedition."],
        ["Grand Expeditions", "Places with jagged edges, from tier 6. One huge dig with 15 explosives."],
        ["Olroth", "The bosses Medved, Vorana, Uhtred and Olroth lie on the sea. Olroth leaves the Shattered Triskelion."],
        ["The Aberration", "Put the Triskelion together at the Verisium Anvil, talk to Makoru, and fight the giant spider in the crater."]
    ], scene: { h: 150, nodes: [[8, 50, "@expedition", "Kingsmarch", [0]], [30, 50, "Expedition Logbook", "Logbook", [1]], [51, 50, "@bi_water", "Ocean", [2]], [72, 50, "Shattered Triskelion", "Olroth", [3]], [92, 50, "The Triskelion Reforged", "Aberration", [4]]], links: [[0, 1], [1, 2], [2, 3], [3, 4]] } },
    { go: [["runeforge", "Verisium, runes and Ward"], ["win:poe2.reference", "Open Reference: which rune rewards are worth it"], ["alloys", "Alloys"]] },
    { video: [["LWTuJyAirXg", "Ultimate Expedition guide for 1.0", "Palsteron", "35:54", "en"], ["xzfxFLZ2pCQ", "Complete Expedition guide (1.0)", "Mobalytics", "12:19", "en"], ["3JXWFKU9_sU", "Don't touch this rune: for beginners (1.0)", "9SKY", "10:49", "en"]] }
] },
{ id: "runeforge", title: "Verisium, Ward and Kalguuran skills", pic: "@verisium", lead: "Expedition brings a metal called Verisium. At the Verisium Anvil you make runes, strengthen items with Ward and get a new kind of skill.", blocks: [
    { h: "What the anvil does" },
    { cards: [
        ["Verisium", "Ward on items", "Adds Runic Ward to a piece of gear."], ["Exceptional Verisium", "Stronger uniques", "Some uniques can be reforged: weak low-level weapons become far stronger, Kalguuran uniques change their mods."],
        ["Iron Rune", "Runes", "Recipes make special runes that go into sockets."], ["The Triskelion Reforged", "The Triskelion", "The key to The Aberration is put together here."]
    ] },
    { h: "Runic Ward, your last line of defence" },
    { rows: [
        ["@c_shield", "What it does", "If a hit would kill you, you stay at 1 life and the Ward takes the rest. Only when the Ward is gone as well do you die."],
        ["@pool", "It comes back", "5% of it each second, by itself."],
        ["@sekhemas", "Careful", "In the Trial of the Sekhemas damage to Ward also costs Honour since 1.0."]
    ] },
    { h: "Kalguuran skills" },
    { p: "More than 40 skills that cost Ward instead of mana and need no attributes, for example Repulsion or Triskelion Cascade. You find them with Remnants and recipes. They cannot be turned back into an uncut gem." },
    { h: "How to unlock it" },
    { p: "The anvil comes with the quest The Runeseeker in act 4. In the endgame it is at your hideout and at the Ruins of Kingsmarch." },
    { video: [["bG7lyNDmT88", "Runic Ward, Verisium and Remnants for beginners", "TheBugWarrior", "3:36", "en", "Made for 0.5"], ["ByPzHERkdjg", "Unlock the Verisium Anvil in act 4 (1.0)", "Recoil Mojo", "1:42", "en"], ["CaENpzQjnX8", "Easy guide to Runeforging", "EODGamerz", "11:31", "en", "Made for 0.5"]] },
    { unsure: ["Where exactly the anvil stands in the endgame. The quest in act 4 is from a video on 1.0."] }
] },
{ id: "temple", title: "Atziri's Temple", pic: "@temple", lead: "You build a Vaal temple out of rooms and then fight through it. Each room makes the temple more dangerous and more rewarding. At the top waits Queen Atziri.", blocks: [
    { steps: [
        ["Charge crystals", "Vaal Beacons stand in maps. Kill the monsters around them. Six crystals open the temple."],
        ["Place rooms", "In the Vaal Ruins you stand before the console with the plan. You get room cards and put them down so that they connect."],
        ["Go in", "Fight through your rooms. Some hold benches and chests."],
        ["Architect", "Beat the Architect and you may place one of the special rooms with a sure reward."],
        ["Atziri", "Connect the Royal Access Chamber with her chamber at the top. Clear it, and her door opens."]
    ], scene: { h: 180, nodes: [[8, 50, "@temple", "6 crystals", [0]], [28, 50, "@r_garrison", "Garrison", [1, 2]], [46, 50, "@r_spy", "Spymaster", [1, 2]], [64, 50, "@r_architect", "Architect", [3]], [64, 12, "@r_unique", "Special room", [3]], [80, 50, "@r_access", "Access", [4]], [95, 50, "@r_atziri", "Atziri", [4]]], links: [[0, 1], [1, 2], [2, 3], [3, 4], [3, 5], [5, 6]] } },
    { h: "The rooms. Click a group" },
    { pick: [
        ["More monsters", "@r_garrison", "They make monsters more and stronger, and that means loot.", [
            ["@r_garrison", "Garrison", "More packs of normal monsters, and stronger ones."], ["@r_commander", "Commander", "Stronger rare monsters."], ["@r_armoury", "Armoury", "Stronger humans."], ["@r_legion", "Legion Barracks", "What a Garrison becomes beside a Spymaster."]]],
        ["More loot", "@r_vault", "They raise what drops.", [
            ["@r_vault", "Treasure Vault", "Rarer items in chests."], ["@r_alchemy", "Alchemy Lab", "Rarer items from monsters."], ["@r_smithy", "Smithy", "Better chests. Doubles an Armoury beside it."], ["@r_synth", "Synthflesh Lab", "More experience."]]],
        ["Helpers", "@r_spy", "They make other rooms work better.", [
            ["@r_spy", "Spymaster", "Strengthens special rooms. Best chance of the medallions that lock a room."], ["@r_golem", "Golem Works", "Strengthens Garrisons, Commanders, Armouries and Smithies."], ["@r_thaum", "Thaumaturge", "Strengthens Corruption Chambers, Treasure Vaults and Sacrificial Chambers."], ["@r_corrupt", "Corruption Chamber", "Rare monsters may have one more mod."], ["@r_sacrifice", "Sacrificial Chamber", "Gives cards that destroy the last room of a chain and improve the one beside it."]]],
        ["Special rooms", "@r_unique", "After the Architect. Used once, each with a sure reward.", [
            ["@r_currency", "Kishara's Vault", "Currency."], ["@r_gem", "Vault of Reverence", "A Lineage Support."], ["@r_socket", "Jiquani's Vault", "A rune."], ["@r_tablet", "Tablet Research Vault", "Tablets."], ["@r_unique", "Ancient Reliquary Vault", "A unique item."], ["@r_extract", "Extraction Chamber", "Destroys an item and gives its runes back."]]]
    ] },
    { h: "Medallions" },
    { cards: [
        ["@medlock", "Juatalotli", "Locks a room: it is not destroyed. The most important one."], ["@medup", "Quipolatl", "Raises a room by one tier, up to 3."], ["@medrest", "Hayoxi", "New offers of special rooms."],
        ["@medreroll", "Puhuarte", "New room cards."], ["@medbonus", "Uromoti", "One more random room card."], ["@medextra", "Estazunti", "One more special room."], ["@medmod", "Zantipi", "One more mod on the temple."]
    ] },
    { h: "Why it falls apart" },
    { p: "After each visit some rooms are destroyed, and many more when you beat the Architect or Atziri. Players therefore build one long chain, a snake, and put a lock on its last room: that keeps the whole chain." },
    { video: [["XrggPPkeynk", "Farming Atziri in the temple (1.0)", "Master T", "32:25", "en"], ["jzp3uLdcPn8", "Atziri rush, quick guide (1.0)", "LastOfManny", "6:13", "en"], ["fP1NJslx07w", "The temple for beginners", "Medieval Marty", "28:12", "en", "Made for an earlier version"]] },
    { unsure: ["The effects of rooms and medallions come from a guide that is marked as archived. The names and signs are the game's. Hold Alt over a room in the console: it says what improves it."] }
] }
]
