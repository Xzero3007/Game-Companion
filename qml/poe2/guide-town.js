.pragma library
// The GUIDE's pages on town, trade and playing together (1.0). How a page
// is built: guidekit.js. Facts: the game's texts (poe2db.tw), Maxroll's
// guides for 1.0. What is not confirmed says so (`unsure`).

var TOPICS = [
{ id: "gold", title: "Gold and the people in town", pic: "@gold", lead: "Gold cannot be traded with other players. You need it for everything the game itself sells you.", blocks: [
    { h: "What gold is good for" },
    { cards: [["@merchant", "Buying", "From traders, also Waystones from Doryani. They have new goods when you gain a level."], ["@passive", "Passive points back", "At the Hooded One or Doryani."], ["@gembench", "Gems back", "Turn a cut gem into an uncut one."], ["@stash", "Trade fees", "The Currency Exchange and buying from players cost gold."], ["@t_guardsword", "Troops", "You hire the army for the castles with it."]] },
    { h: "Who does what" },
    { rows: [
        ["@npc", "The Hooded One", "Identifies items, gives back passive points, turns gems back."],
        ["@npc", "Alva", "Currency Exchange."], ["@npc", "Ange", "Your shop for other players, from act 4."], ["@npc", "Doryani", "Map device, Waystones, and the same services in the endgame."], ["@npc", "Varric", "The castles and your army."]
    ] },
    { h: "Turn finds into materials" },
    { recipe: ["#Magic or Rare item you don't need", ">", "@anvil", ">", "Regal Orb"] },
    { p: "Besides selling, you can disenchant Magic, Rare and Unique items for pieces of orbs, and put items with quality or sockets on the Salvage Bench." },
    { video: [["niZY_dUq3tg", "12 things I wish I knew before playing", "Zizaran", "13:14", "en"], ["8wZsP_IvgvQ", "You're picking up the wrong items (1.0)", "P4wnyhof", "19:47", "en"]] }
] },
{ id: "exchange", title: "Currency Exchange", pic: "Divine Orb", lead: "The quickest way to change one currency into another, or to buy and sell runes, omens, essences, catalysts, boss keys and gems. You need not talk to anyone.", blocks: [
    { steps: [
        ["Open it", "At Alva."],
        ["I want, I have", "Choose both sides. The search box at the bottom finds things quickly."],
        ["Set the ratio", "The game shows what others ask. Take the best one shown if you want it at once; ask a bit more if you can wait."],
        ["Pay and wait", "You pay gold for it, more for rarer things. When someone fits, your goods lie ready."]
    ], scene: { h: 180, nodes: [[10, 50, "@npc", "Alva", [0]], [37, 22, "Exalted Orb", "I have", [1]], [37, 78, "Divine Orb", "I want", [1]], [64, 50, "@gold", "Ratio and fee", [2, 3]], [90, 50, "@chestcur", "Done", [3]]], links: [[0, 1], [0, 2], [1, 3], [2, 3], [3, 4]] } },
    { rows: [["@stash", "What can't be sold here", "Gear, uniques, jewels, Waystones, Tablets, Baryas, Ultimatums, Logbooks. Those go through a shop with Ange."], ["@gold", "Prices", "Before you set a ratio, look at RATES in Price Check: prices of poe.ninja and how they moved."]] },
    { go: [["win:poe2.price", "Open Price Check"], ["trading", "Sell gear: Ange and the trade site"]] },
    { video: [["xJ6qaR8YjkI", "How to use the Currency Exchange", "Wilucco", "4:33", "en", "Made for an earlier version"]] }
] },
{ id: "trading", title: "Buying and selling gear", pic: "@stash", lead: "Since a while you need not be online to sell. You put the item into a shop tab with a price, and others come and take it.", blocks: [
    { h: "Selling" },
    { steps: [
        ["Get Ange", "You meet her in act 4. Invite her to your hideout. You need a hideout for it."],
        ["Put the item in the tab", "Her shop is called Merchant's Tab. It costs points in the game's shop; some older Premium tabs can be changed into one."],
        ["Set the price", "One currency per item. Look twice: whoever clicks first may buy it at that price."],
        ["Fetch the money", "A sign over Ange says it is sold. Your currency lies in the Earnings tab."]
    ], scene: { h: 150, nodes: [[10, 50, "@npc", "Ange", [0]], [37, 50, "@stash", "Shop tab", [1]], [64, 50, "Divine Orb", "Price", [2]], [90, 50, "@chestcur", "Earnings", [3]]], links: [[0, 1], [1, 2], [2, 3]] } },
    { h: "Buying" },
    { rows: [
        ["@waypoint", "In the game or on the trade site", "Search the item. Secure Item takes you to the seller's hideout, where the item has a purple frame."],
        ["@gold", "Gold on top", "You also pay gold for each purchase. The seller does not get it."],
        ["@ally", "Trading by hand", "You can still meet: invite, open the trade window, and hover every item before you accept."],
        ["Exalted Orb", "Usual prices", "Small things in Exalted Orbs, big ones in Divine Orbs."]
    ] },
    { h: "Find a fair price" },
    { p: "Hover the item in the game and press Ctrl+C: Price Check shows the cheapest offers with the same mods." },
    { go: [["win:poe2.price", "Open Price Check"], ["stash", "Stash tabs"]] },
    { video: [["w68oq3Lwhqk", "Trading explained in 4 minutes (1.0)", "RyxexGaming", "3:44", "en"], ["1UzFQkMp7os", "Easy guide to the Merchant's Tab", "EODGamerz", "9:33", "en", "Made for an earlier version"]] }
] },
{ id: "stash", title: "Stash tabs", pic: "@stash", lead: "Your stash is shared by all your characters. Everyone has four tabs; special ones can be bought.", blocks: [
    { h: "Quick hands" },
    { rows: [
        ["@stash", "Ctrl + click", "Moves an item into the stash or out of it."], ["@stash", "Ctrl + Shift + click", "The same, but into the tab you see, whatever its affinity."], ["@stash", "Shift + click", "Takes a part of a stack."],
        ["@quest", "Affinity", "Right-click a tab and choose what it is for, such as currency. Then Ctrl + click sorts by itself."],
        ["@book", "Search", "Type wands, level: 19 or tier: 15 into the search box: what fits lights up."]
    ] },
    { h: "Which special tabs help most" },
    { cards: [["Exalted Orb", "Currency", "The first one to get."], ["Waystone (Tier 15)", "Maps", "For thousands of Waystones."], ["Divine Orb", "Merchant's Tab", "To sell to others."], ["Breachstone", "Fragments", "Boss keys, Tablets, Baryas, Ultimatums."], ["Iron Rune", "Augments", "Runes, soul cores, idols."], ["Simulacrum Splinter", "League tabs", "Breach, Expedition, Abyss, Delirium, Ritual: only for what you play most."]] },
    { go: [["win:poe2.waystones", "Open Waystones: a search text for your map tab"]] },
    { video: [["9DgAIiACS3o", "Which stash tabs should you buy? (1.0)", "Fubgun", "7:23", "en"], ["jfVlsg-gO1c", "Affinities explained", "EODGamerz", "4:02", "en", "Made for an earlier version"]] }
] },
{ id: "filter", title: "Loot filter", pic: "@book", lead: "In maps hundreds of things drop. A loot filter hides what is worth nothing and makes the good things big, coloured and loud.", blocks: [
    { steps: [
        ["Take a ready one", "NeverSink's filter is the one most players use. Follow it on the game's website, then it stays up to date."],
        ["Switch it on", "Options, Game, Item Filter: choose it."],
        ["Stricter with time", "Start soft, and take a stricter one when too much is shown."],
        ["Make it yours", "If you miss an item or don't want to see it, use the Filter window here: it shows which rule decides, and lets you set your own."]
    ] },
    { rows: [["@quest", "Alt", "Shows hidden items as well, as long as you hold it."]] },
    { go: [["win:poe2.filter", "Open the Loot Filter helper"]] },
    { video: [["P_TbhuZsM94", "A loot filter in one minute", "NeverSink", "3:10", "en"], ["5u7JonYewQQ", "The best filter setup for beginners (1.0)", "LoatheBurger", "6:40", "en"]] }
] },
{ id: "hideout", title: "Hideouts", pic: "@hideout", lead: "A place of your own, with stash, map device, traders and benches close together.", blocks: [
    { steps: [
        ["The first one", "Comes with the quest Hostile Takeover."],
        ["More of them", "Some maps on the Atlas have the hideout sign. Clear one, and you can live there."],
        ["Invite people", "Talk to someone in town and ask them to your hideout: Ange, Alva, Doryani and others."],
        ["Put up the benches", "Decorate: place the map device beside the stash, and the Reforging Bench, the Salvage Bench and so on around it."]
    ], scene: { h: 150, nodes: [[10, 50, "@quest", "Quest", [0]], [37, 50, "@hideout", "Hideout", [0, 1]], [64, 50, "@npc", "People", [2]], [90, 50, "@reforge", "Benches", [3]]], links: [[0, 1], [1, 2], [2, 3]] } },
    { rows: [["@portal", "Go there", "Type /hideout, or use the button at a waypoint."]] },
    { video: [["27IWrVeCEO0", "Hideouts, a simple guide", "Solaired", "17:40", "en"]] }
] },
{ id: "dying", title: "What happens when you die", pic: "@grave", lead: "In the campaign: almost nothing. In maps: you lose a try and some experience.", blocks: [
    { h: "Where? Click one" },
    { pick: [
        ["Campaign", "@checkpoint", "You stand up at the last checkpoint.", [["@rare", "Monsters", "They are back in the area. Bosses start anew."]]],
        ["Map", "@mapdevice", "You lose one of your tries, and experience.", [["Waystone (Tier 15)", "How many tries", "The more mods on the Waystone, the fewer. With 6 mods only one."], ["@grave", "No try left", "The map is over and its extra content is gone. You can run it again with a new Waystone, except the four Anomaly Maps and the two Halls."]]],
        ["Map boss", "@mapboss", "You can try the boss again with the tries that are left.", [["@portal", "Leaving", "During the boss fight you cannot go out and in again."]]],
        ["Big bosses", "@divinity", "For Sevira and the Arbiter of Divinity the tries have no limit.", [["@passive", "Experience", "With the Arbiter of Divinity you neither lose nor gain any."]]],
        ["Trials", "@sekhemas", "One life. Dead means the trial is over.", [["@c_shade", "Also over", "Without Honour (Sekhemas) or with 7 Ruin (Chaos)."]]]
    ] },
    { h: "What helps" },
    { rows: [["@nexus", "Stitch the Flesh", "Doryani's ability: one more try in every map."], ["Omen of Amelioration", "Omen of Amelioration", "You lose much less experience with your next death."], ["@quest", "Level up first", "Just after a new level there is no experience to lose: the time for dangerous things."]] },
    { go: [["defences", "Why you die: defences"], ["masters", "Masters of the Atlas"]] },
    { unsure: ["How much experience a death costs: I found no number for 1.0."] }
] },
{ id: "party", title: "Playing together", pic: "@ally", lead: "Up to six players, across PC, Mac and consoles. At one PlayStation, Xbox or PC even two on one screen.", blocks: [
    { rows: [
        ["@ally", "More players", "Monsters get more life with each player, and more drops."],
        ["@waypoint", "Across platforms", "You keep your characters on every platform, with the same account."],
        ["@you", "Two on one screen", "Log in as always, then the second player logs in with a second controller, as a guest or with their own account."],
        ["@mapdevice", "Whose map", "The one who opens the map counts as its owner: their Atlas tree counts, and their Atlas moves on."],
        ["@rune", "Expedition's lasting rewards", "Everyone who was there and has not had it yet gets it."]
    ] },
    { video: [["4G-ChTMDQj8", "Co-op: 5 things to sort out before you start (1.0)", "Alex Gamer HQ", "4:46", "en"], ["fNfVJtZL-ks", "The party system", "Scyushi", "4:09", "en", "Made for an earlier version"]] },
    { unsure: ["How the loot is shared is set by the group's leader; I have no text of the game for 1.0 on it."] }
] },
{ id: "challenges", title: "The league's eight challenges", pic: "@crown", lead: "Goals for the league. Each finished one gives something to look at, and a piece of a totem for your hideout.", blocks: [
    { rows: [
        ["@battle", "The General", "Win the five army missions of the campaign: Ogham Prison, Arid Reservoir, Azak Village, Raider Village, Heretical Temple."],
        ["@quest", "The Collector", "Fetch the lasting rewards at 14 places of the campaign."],
        ["@ascend", "The Ascendent", "All 8 ascendancy points."],
        ["@passive", "The Master", "Reach level 90."],
        ["@conquer", "The Commander", "Build your stronghold up completely."],
        ["Sovereign Iron", "The Forgemaster", "Use 12 different forging materials."],
        ["@mapdevice", "The Wayfarer", "Three of: 5 maps of a Rite of the Nameless, a Simulacrum, a Hive Fortress, a boss of the Abyssal Depths, a Grand Expedition, the Architect in Atziri's Temple."],
        ["Sevira's First Signet", "The Reaper", "Beat Sevira and the three warlords."]
    ] },
    { go: [["stronghold", "Build up your stronghold"], ["ascendancy", "All 8 ascendancy points"], ["win:poe2.roadmap", "Open the Roadmap: the places of the campaign"]] },
    { video: [["tl1H7oY6yZU", "Challenge guide and tips (1.0)", "MrJim", "5:56", "en"]] }
] }
]
