.pragma library
// The GUIDE's pages on the castles of Conquerors of Wraeclast (1.0). How a
// page is built: guidekit.js. Troops and their strengths are the game's own
// texts (poe2db.tw); the course of things also from Maxroll and players'
// videos. What is not confirmed says so (`unsure`).

var TOPICS = [
{ id: "castles", title: "Taking a castle", pic: "@conquer", lead: "Since 1.0 there are more than 100 castles on the Atlas. Three factions fight over them. You take one with an army of your own, and then every player of your faction profits.", blocks: [
    { video: [["F5t722lnsGU", "The whole castle system, fully explained", "GhazzyTV", "21:37", "en", "Troops 10:17, battles 13:02, commanders 16:42, factions 18:26"], ["3WWGTLtwruU", "Beginner's guide to the league: supplies, stronghold, troops, castles", "Lowepe", "11:17", "de"]] },
    { h: "The five steps" },
    { steps: [
        ["Choose a target", "Take an enemy castle that is connected to a castle of your faction. The less Power and the fewer commanders it has, the easier it is. The red shield with the swords at the left of the Atlas opens the list of all castles."],
        ["Beat the guards", "Army battles with crossed swords stand around the castle. Only when all of them are won can you attack the castle itself."],
        ["Break the gate", "Place your troops. One place belongs to the catapult. Stay with it and protect it until the gate falls: the enemies go for it."],
        ["The lord and the throne", "Go in, beat the lord of the castle, then use the throne. The castle is yours only after the throne. Don't dawdle, a time limit runs inside."],
        ["Use the castle", "You now find rarer items, and the Hunting Grounds beside it are open to your whole faction. If someone takes the castle from you, the bonus is gone."]
    ], scene: { h: 190, nodes: [
        [4, 50, "@armyblue", "Your army", [0, 1, 2]], [23, 10, "@battle", "Guards", [1]], [23, 90, "@battle", "Guards", [1]], [42, 50, "@conquer", "The castle", [0, 2]],
        [59, 50, "@castleboss", "Lord", [3]], [75, 50, "@throne", "Throne", [3, 4]], [95, 50, "@chest", "Hunting Grounds", [4]]
    ], links: [[0, 1], [0, 2], [1, 3], [2, 3], [3, 4], [4, 5], [5, 6]] } },
    { h: "What you need first" },
    { cards: [
        ["@quest", "The campaign done", "Talk to Varric, then go east on the Atlas to The Last Bastion. It becomes your own stronghold, and there you choose a faction."],
        ["Sevira's First Signet", "Three lords and Sevira beaten", "That is the quest The Sovereign of Silas. Only after it may you attack castles of other players."],
        ["@t_guardsword", "A big army", "Every troop has a number, its Power. The castle shows how much Power it has. Troops that die are gone and must be replaced."]
    ] },
    { h: "What a castle brings" },
    { cards: [
        ["Sovereign Iron", "The treasury", "Gold, items and forging material. With it you replace one mod of your choice by a new random one, which is then fixed."],
        ["@chestunique", "Rarer items", "A big bonus for you while the castle is yours, a small one for everyone in your faction."],
        ["@batidol", "Hunting Grounds", "Special maps beside the castle with rewarding extra rules. Each can be run once."],
        ["@waypoint", "A shortcut on the Atlas", "You may go on exploring right beside any castle of your faction, however far away it is."]
    ] },
    { h: "Too strong? Mark of Silas" },
    { rows: [["@marksilas", "Mark of Silas", "Use it on an enemy castle: a Bloodmoon drains the Power of its garrison over time. But only one player can attack at a time, so another one may snatch the weakened castle."]] },
    { go: [["army", "Army and battles: who beats whom"], ["stronghold", "Build up your stronghold"], ["hunting", "Hunting Grounds and castle hopping"]] },
    { unsure: [
        "How much Power you need at least. Guides say about two thirds of the castle's. Trust the number in the game.",
        "How big the rarity bonuses are. Guides name 25% for your own castle and 1% for each castle of the faction. The makers gave no numbers.",
        "How long you have inside the castle. There is a time limit, its length is written nowhere."
    ] }
] },
{ id: "stronghold", title: "Your stronghold and factions", pic: "@t_soldier", lead: "The Last Bastion east of the Ziggurat is your base. You build it up with supplies, and it gives you troops.", blocks: [
    { steps: [
        ["Collect supplies", "Every area has small caches of supplies, in the campaign and in maps. Pick them all up."],
        ["Travel to The Last Bastion", "It lies east of the Ziggurat on the Atlas. Talk to Varric and choose one of the three factions."],
        ["Build and upgrade", "Supplies pay for buildings. Each kind of building gives other troops. New troops are ready over time."],
        ["Hire troops", "You hire the troops that are ready with gold. Later you train simple troops into stronger ones."]
    ], scene: { h: 170, nodes: [[10, 50, "@chest", "Supplies", [0]], [37, 50, "@conquer", "The Last Bastion", [1, 2]], [64, 50, "@bench", "Buildings", [2]], [90, 50, "@t_guardsword", "Troops", [3]]], links: [[0, 1], [1, 2], [2, 3]] } },
    { h: "Which faction? Click one" },
    { pick: [
        ["Ezomyte", "@t_knight", "Many archers, and knights that hit the undead twice as hard. That helps against Sevira, whose army is undead.", [
            ["@t_guardarcher", "Archers", "Shoot over the front row."], ["@t_guardsword", "Ezomyte Soldier", "Takes 75% less damage from ranged attacks."], ["@t_knight", "Hedge Knight, Royal Knight", "Double damage against undead."]]],
        ["Maraketh", "@t_faridunheavyinfantry", "They daze enemies, so that those do nothing. Trading posts speed up all troops at once.", [
            ["@t_faridunheavyinfantry", "Faridun Heavy Infantry", "Takes 75% less damage from ranged attacks."], ["@t_faridunbutcher", "Faridun Butcher", "Double damage against humans."], ["@t_faridunplaguebringer", "Faridun Plaguebringer", "Dazes enemies."]]],
        ["Karui", "@t_karuiwarrior", "They can take a lot: a Karui Warrior has 1376 life, an Ezomyte Soldier 512. Jade makes them even stronger.", [
            ["@t_ancestralwarrior", "Ancestral Warrior", "Enemies right beside it cannot block."], ["@t_primalspirit", "Primal Spirit", "Cannot be dazed."], ["@t_spearfisher", "Spearfisher", "Double damage against beasts."]]]
    ] },
    { note: "You can change the faction later, but guides say you lose your buildings, and you are locked in again for 72 hours. Castles that another faction held when you found them stay closed for castle hopping even after the change." },
    { video: [["hv32zMOQE5s", "How to make Conquerors worth it: a strategy", "Lowepe", "20:19", "de"], ["3WWGTLtwruU", "Beginner's guide to the league", "Lowepe", "11:17", "de"]] },
    { unsure: ["What exactly is lost when you change the faction: this comes from guides, not from the game's texts."] }
] },
{ id: "army", title: "Army and battles", pic: "@battle", lead: "Before each battle you place your troops, then you fight beside them. Most battles are decided by which troop stands against which.", blocks: [
    { h: "Who beats whom? Click the enemy" },
    { pick: [
        ["Archers", "@t_guardarcher", "Archers and everything else that shoots.", [
            ["@t_guardsword", "Ezomyte Soldier, Ezomyte Champion (Ezomyte)", "75% less damage from ranged attacks"], ["@t_faridunheavyinfantry", "Faridun Heavy Infantry (Maraketh)", "75% less damage from ranged attacks"],
            ["@t_bonecultistshield", "Lost Men Brute (every faction)", "75% less damage from ranged attacks"], ["@t_gemlingshield", "Gemling Shieldbearer (every faction)", "75% less damage from ranged attacks"]]],
        ["Shields", "@t_faridunheavyinfantry", "Troops that block.", [
            ["@t_ancestralwarrior", "Ancestral Warrior (Karui)", "enemies right beside it cannot block"], ["@t_blackbarkdemolisher", "Blackbark Demolisher (Karui)", "enemies right beside it cannot block"], ["@t_quadrilla", "Quadrilla (every faction)", "enemies right beside it cannot block"]]],
        ["Undead", "@t_soldier", "Also Sevira's army, the Sanguar.", [
            ["@t_knight", "Hedge Knight (Ezomyte)", "double damage against undead"], ["@t_knightupgrade", "Royal Knight (Ezomyte)", "double damage against undead, immune to Unholy Magic"]]],
        ["Humans", "@t_karuiwarrior", "Most troops of the three factions.", [
            ["@t_faridunbutcher", "Faridun Butcher (Maraketh)", "double damage against humans"]]],
        ["Beasts", "@t_chainedchimera", "For example Chained Chimera or Serpent Clan.", [
            ["@t_pictbow", "Cultist Archer (Ezomyte)", "double damage against beasts"], ["@t_faridunspearwoman", "Faridun Spearwoman (Maraketh)", "double damage against beasts"],
            ["@t_tasaliotrawler", "Tasalio Trawler (Karui)", "double damage against beasts"], ["@t_spearfisher", "Spearfisher (Karui)", "double damage against beasts"]]],
        ["Giants", "@t_rhino", "Troops with the sign Gargantuan.", [
            ["@t_savagespear", "Azak Spearfighter (every faction)", "double damage against Gargantuan"]]],
        ["Dazers", "@t_faridunplaguebringer", "They take your troops' action away (Daze).", [
            ["@t_primalspirit", "Primal Spirit (Karui)", "cannot be dazed"], ["@t_ngamahuravager", "Ngamahu Ravager, Devastator (Karui)", "cannot be dazed"]]]
    ] },
    { h: "How to line up" },
    { grid: [["FRONT", "@t_guardsword", "@t_faridunheavyinfantry", "@t_karuiwarrior", "@t_gemlingshield"], ["BACK", "@t_guardarcher", "@t_pictbow", "@t_goblindrummer", "@t_primalspirit"]] },
    { rows: [
        ["@f_block", "Front", "Melee troops that can take a lot."],
        ["@f_beast", "Back", "Archers and casters. They shoot over the front row."],
        ["@battle", "Look first", "Before the battle, look at what stands opposite you in each lane, and put the fitting troop in front of it."],
        ["@you", "Help yourself", "Go into the enemy's back row and kill their strongest fighters."],
        ["@grave", "Lost?", "Since patch 1.0.1 a button starts the battle again with all your troops."]
    ] },
    { video: [["F5t722lnsGU", "Troops and battles in the big castle guide", "GhazzyTV", "21:37", "en", "Starts at the troops, 10:17", 617]] },
    { unsure: ["Who counters whom is the game's own text. Which line-up is best for you is not: the picture above only shows the idea."] }
] },
{ id: "commanders", title: "Commanders run maps for you", pic: "@crown", lead: "Three commanders clear maps with your troops while you do something else, even while you are logged out: Althea, Vandros and Castrian. You free them from the treasuries of the three lords.", blocks: [
    { video: [["4K9ELTXrsdA", "Unlock Althea and farm maps offline", "TheBugWarrior", "4:17", "en", "Also what helps when the black boxes with the shield are missing on the Atlas"]] },
    { h: "How to send one" },
    { steps: [
        ["Open the commander", "Open the Atlas and there the window Conquerors of Wraeclast. Click Command Althea, or one of the others."],
        ["Give troops", "Move troops from your reserve (Reserve Troops) to the commander. Give more than the map asks for: some are lost on the way."],
        ["Click a map, put in a Waystone", "Maps a commander can run show a black box with a shield on the Atlas. Click one and put in a Waystone, and a Tablet if you like. You can queue several maps: they are run one after the other."],
        ["Fetch the loot", "It takes a while and goes on while you are logged out. Then everything lies in the window Spoils of Battle. Take All takes it. The gold stays with the commander."]
    ], scene: { h: 170, nodes: [[10, 50, "@crown", "Commander", [0, 1]], [32, 50, "@t_guardsword", "Troops", [1]], [54, 50, "@mapdevice", "Map", [2]], [66, 18, "Waystone (Tier 15)", "Waystone", [2]], [88, 50, "@chest", "Spoils", [3]]], links: [[0, 1], [1, 2], [3, 2], [2, 4]] } },
    { rows: [
        ["@quest", "They stopped?", "Mostly troops are missing. Give new ones: since patch 1.0.1 they go on by themselves. Or take the Waystone out again."],
        ["@conquer", "Guard a castle", "You can also place a commander in a castle. Then it is harder to take."]
    ] },
    { unsure: [
        "The names of the windows and buttons here come from guides.",
        "How much Power a map takes. A guide names 701 at tier 1 and 1,219 at tier 15; 1.0.1 lowered the need. The map itself shows the number.",
        "What it costs to place a commander in a castle. A guide names 20,000 supplies."
    ] }
] },
{ id: "hunting", title: "Hunting Grounds and castle hopping", pic: "@batidol", lead: "Two things any castle of your faction gives you: special maps beside it, and a place to jump to on the Atlas. The castle need not be your own.", blocks: [
    { h: "Hunting Grounds" },
    { rows: [
        ["@chest", "Special maps", "They lie beside a castle and have rewarding extra rules. Each can be run once."],
        ["@conquer", "Lost and won back", "If your faction loses the castle and takes it again, its maps can be run once more."],
        ["@batidol", "Bat Idol", "Loot of the Hunting Grounds since 1.0.1. Goes into a socket like a rune, from level 50. Boots: while you move you leave blood ground that deals 25% of your maximum life a second as physical damage. Sceptre: your minions leech 8% of their physical attack damage as life."]
    ] },
    { h: "Castle hopping: jump across the Atlas" },
    { p: "Normally you work your way over the Atlas map by map. Beside each castle of your faction you can simply go on, however far away it is. That finds citadels and good maps quickly." },
    { steps: [
        ["Beat Sevira", "Castles of other players only open after the quest The Sovereign of Silas."],
        ["Open the castle list", "On the Atlas, click the red shield with the swords at the left."],
        ["Click a castle of your faction", "The Atlas jumps there."],
        ["Run a map right beside it", "Put in a Waystone. First take a place without swords: that opens the way further out."]
    ], scene: { h: 160, nodes: [[10, 50, "Sevira's First Signet", "Sevira beaten", [0]], [36, 50, "@battle", "Castle list", [1]], [62, 50, "@conquer", "Castle", [2, 3]], [88, 24, "@mapdevice", "New map", [3]], [88, 76, "@citadel", "Citadel", [3]]], links: [[0, 1], [1, 2], [2, 3], [2, 4]] } },
    { video: [["nOypYQp6ZI8", "Castle hopping: from castle to castle", "BawLoch", "17:41", "en", "Starts at this part, 1:55", 115], ["V01Iv5wOrss", "Farming the league's maps with little investment", "Lazy Exile", "12:02", "en"]] },
    { unsure: ["A castle that belonged to another faction when you first saw it cannot be hopped to, even after you changed the faction. That is from a guide, not from the game's texts."] }
] },
{ id: "sevira", title: "Sevira, the league's boss", pic: "Sevira's First Signet", lead: "The quest The Sovereign of Silas leads through the castles of three lords to Sevira. Beating her opens the castles of other players.", blocks: [
    { steps: [
        ["The Last Bastion", "Claim the abandoned castle east of the Ziggurat and win the first mission, Besieged Village."],
        ["Three lords, in any order", "Rathmire Castle with Eldra, Lazarin Castle with Rithva, Morukoa Castle with Laukoto. Each means army battles, then the lord. In the treasuries you free the three commanders."],
        ["The signets", "Each lord leaves one of Sevira's three Signets."],
        ["Sevira's army", "One more army battle, this time against the undead Sanguar. Troops with double damage against undead count most here."],
        ["Sevira herself", "Go through the Sanguar Sanctuary, give the signets to the guardians and fight her."]
    ], scene: { h: 290, nodes: [[8, 50, "@conquer", "Bastion", [0]], [30, 18, "@castleboss", "Eldra", [1]], [30, 50, "@castleboss", "Rithva", [1]], [30, 82, "@castleboss", "Laukoto", [1]], [54, 50, "Sevira's Second Signet", "Signets", [2]], [74, 50, "@t_soldier", "Sanguar", [3]], [93, 50, "@f_bite", "Sevira", [4]]], links: [[0, 1], [0, 2], [0, 3], [1, 4], [2, 4], [3, 4], [4, 5], [5, 6]] } },
    { h: "Good to know" },
    { rows: [
        ["@portal", "As many tries as you like", "Since 1.0.1 you can come back to life without limit in this fight. You can no longer pause it."],
        ["@c_blood", "Corrupted Blood", "Several of her attacks put it on you: damage over time that grows. Step away from her and let it run out."],
        ["@battle", "Again later", "In maps of tier 15 and up the lords can be called again."]
    ] },
    { h: "What she can drop" },
    { rows: [
        ["@unique", "Uniques", "Belmund's Bandolier (belt), Belmund's Bane (dagger), Cradle of Blood (mana flask), Pale Sovereign's Demand (Diamond), Penance (crossbow), Reins of the Lord (amulet), Sable Edge (two hand sword)."],
        ["Bloodvial of Sevira", "Bloodvials", "Put a strong fixed mod on an item. More in Crafting."]
    ] },
    { video: [["JljflOf3qU4", "Sevira: all her attacks shown", "Pootooroo", "12:59", "en"], ["-WH2uwCMFe8", "How to beat Sevira after patch 1.0.1", "50k Points", "2:33", "en"]] },
    { unsure: ["How often each unique drops: poe2db lists them without a chance."] }
] }
]
