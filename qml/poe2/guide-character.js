.pragma library
// The GUIDE's pages on the character (1.0). How a page is built:
// guidekit.js. Facts: the game's texts (poe2db.tw), Maxroll's guides for
// 1.0. What is not confirmed says so (`unsure`).

var TOPICS = [
{ id: "gems", title: "Skills and support gems", pic: "Uncut Skill Gem", lead: "Your skills are gems. You find them uncut and choose yourself what they become. Any class can use any skill, if it has the attributes and the weapon.", blocks: [
    { recipe: ["Uncut Skill Gem", ">", "#You choose a skill", "+", "Uncut Support Gem", ">", "#A stronger skill"] },
    { h: "Three kinds of uncut gems" },
    { cards: [["Uncut Skill Gem", "Skill", "An attack or a spell you use. Level 1 to 20."], ["Uncut Spirit Gem", "Spirit", "Something that is always on: an aura, a minion. Level 4 to 20."], ["Uncut Support Gem", "Support", "Goes into a skill and changes it. Level 1 to 5."]] },
    { h: "More sockets for supports" },
    { recipe: ["#2", ">", "Lesser Jeweller's Orb", ">", "#3", ">", "Greater Jeweller's Orb", ">", "#4", ">", "Perfect Jeweller's Orb", ">", "#5"] },
    { h: "Good to know" },
    { rows: [
        ["@skillgem", "Nine gems", "You can use up to nine skill and spirit gems together."],
        ["Uncut Skill Gem", "Raising the level", "Use a higher uncut gem on the same skill. Needs more attributes too."],
        ["Gemcutter's Prism", "Quality", "Up to 20%. Each skill says what quality does for it."],
        ["@gembench", "Changed your mind?", "The Hooded One, or Doryani in the endgame, turns a gem back into an uncut one of the same level for gold. Careful: sockets you added with Jeweller's Orbs are lost."],
        ["Ruby", "Each support costs attributes", "Every support you use asks for about 5 more of its attribute: strength, dexterity or intelligence."],
        ["Uhtred's Augury", "Lineage Supports", "Special, very strong supports from bosses and maps. Only one copy of each at a time."],
        ["Vaal Orb", "Level 21", "Corrupting a gem can raise or lower its level, its quality or its sockets."]
    ] },
    { go: [["spirit", "Spirit and meta gems"], ["win:poe2.planner", "Open the Planner: which supports add most to your skills"]] },
    { video: [["lG0o-KRRp6k", "Gems and skills explained (1.0)", "Ky", "17:39", "en"], ["1krGo_O0XYc", "Skill gems: supports, spirit and the socket trap", "Lootstock Guides", "5:55", "en"]] }
] },
{ id: "spirit", title: "Spirit and meta gems", pic: "Uncut Spirit Gem", lead: "Spirit is how much can be switched on for good: auras, heralds, lasting minions, meta gems. Each holds back a part of your Spirit as long as it is on.", blocks: [
    { h: "Where Spirit comes from" },
    { cards: [["@quest", "The campaign: 100", "From certain bosses. See which you still miss in the Roadmap."], ["Rattling Sceptre", "A sceptre", "Brings a lot, and a skill of its own."], ["Solar Amulet", "Amulet and body armour", "Can have Spirit as a mod."]] },
    { h: "What it is used for. Click one" },
    { pick: [
        ["Buffs", "Herald of Ice", "Always on, without doing anything.", [["Herald of Ice", "Example", "The heralds: Ash, Ice, Thunder. They do something each time you kill in a certain way."]]],
        ["Minions", "Uncut Spirit Gem", "Lasting helpers such as skeletons. They come back after a while when they die.", [["Uncut Spirit Gem", "More of them", "Each further one costs more Spirit."]]],
        ["Meta gems", "Cast on Critical", "A gem into which you put another skill. When its condition is met often enough, it uses that skill for you.", [["Cast on Critical", "Example", "Cast on Critical collects energy with each critical hit and then casts the spell in it."], ["@grave", "Not possible", "A meta gem inside another meta gem."]]]
    ] },
    { rows: [["@c_heart", "Two weapon sets", "If one set has less Spirit, things are switched off when you change. You can lock a weapon to both sets."]] },
    { go: [["win:poe2.roadmap", "Open the Roadmap: where the campaign gives Spirit"]] },
    { video: [["-mp_VUhB3bU", "Spirit explained", "Kitten Paw Tutorials", "8:10", "en", "Made for an earlier version"], ["FN4oNxr50MQ", "How to use meta gems", "Oxford King", "18:42", "en", "Made for an earlier version"]] }
] },
{ id: "tree", title: "Passive tree and weapon sets", pic: "@passive", lead: "One big tree for all classes; only the starting point differs. You get a point with each level and some from quests.", blocks: [
    { h: "Kinds of nodes" },
    { cards: [["@armyblue", "Small", "A little of something, often +5 to an attribute."], ["@armyyellow", "Notable", "Bigger, with a name. Plan your way from one to the next."], ["@crown", "Keystone", "Changes a rule of the game: a strong gain and a strong loss. Read it twice."], ["Diamond", "Jewel socket", "Here you put in a jewel."]] },
    { h: "Two weapon sets, two trees" },
    { steps: [
        ["Get the points", "24 of your points are weapon set points. They come from the campaign."],
        ["Spend them twice", "Each such point can be set differently for weapon set 1 and set 2."],
        ["Give skills a set", "In the skill window you say with which set a skill is used. The game then changes weapon and tree by itself."],
        ["An example", "Set 1 for clearing with wide hits, set 2 for bosses with single hard ones."]
    ], scene: { h: 160, nodes: [[10, 50, "@passive", "24 points", [0]], [40, 22, "@armyblue", "Set 1: packs", [1, 2, 3]], [40, 78, "@armyyellow", "Set 2: boss", [1, 2, 3]], [72, 22, "@rare", "Packs", [3]], [72, 78, "@mapboss", "Boss", [3]]], links: [[0, 1], [0, 2], [1, 3], [2, 4]] } },
    { note: "Jewels do not work in sockets you reached with weapon set points." },
    { h: "Undo a point" },
    { rows: [["@gold", "For gold", "The Hooded One in town, or Doryani in the endgame. It costs more with your level. Attribute nodes cost half."]] },
    { go: [["win:poe2.planner", "Open the Planner: try points without paying"], ["jewels", "Jewels"]] },
    { video: [["cGYGv6JVCCM", "How to use all 24 weapon set points (1.0)", "Scorpius", "10:18", "en"], ["g_PvO_Fg_hk", "The passive tree explained", "Lolcohol", "22:36", "en"]] }
] },
{ id: "flasks", title: "Flasks and charms", pic: "@flasks", lead: "Flasks fill life and mana when you press them. Charms work by themselves the moment something bad happens to you.", blocks: [
    { h: "Which charm against what" },
    { cards: [
        ["Thawing Charm", "Thawing", "Against being frozen. The one most players want first."], ["Staunching Charm", "Staunching", "Against bleeding."], ["Antidote Charm", "Antidote", "Against poison."],
        ["Dousing Charm", "Dousing", "Against burning."], ["Grounding Charm", "Grounding", "Against shock."], ["Stone Charm", "Stone", "Against stuns."],
        ["Silver Charm", "Silver", "Against being slowed."], ["Ruby Charm", "Ruby, Sapphire, Topaz, Amethyst", "Against a hit of fire, cold, lightning or chaos."], ["Golden Charm", "Golden", "Works when you kill a rare or unique enemy: its items are 15% rarer."]
    ] },
    { h: "How they fill up" },
    { rows: [
        ["@rare", "By killing", "Strong enemies give more. In a long boss fight without other monsters they run dry."],
        ["@checkpoint", "Wells and checkpoints", "Fill both at once."],
        ["Banded Wombgift", "Charm slots", "They come from your belt, at most 3."],
        ["Orb of Augmentation", "Make them better", "Use an Orb of Transmutation and an Orb of Augmentation on your flasks and charms: cheap and worth it."],
        ["Ultimate Life Flask", "Renew your life flask", "While you level, a new one every few levels is one of the best upgrades there is."]
    ] },
    { video: [["aMrUMHoZUjA", "Charms and flasks explained (1.0)", "Lootstock Guides", "5:41", "en"]] },
] },
{ id: "defences", title: "Defences: why you die", pic: "@c_shield", lead: "First resistances, then life or energy shield, then one of the three defences. Most sudden deaths come from a gap in the first line.", blocks: [
    { h: "1. Resistances" },
    { rows: [
        ["@c_prism", "75% fire, cold, lightning", "75% is the normal limit, and maps expect it. From 50% to 75% the damage is halved once more: 100 becomes 50, and then 25."],
        ["@quest", "Each act takes some away", "The campaign lowers them by 10% per act. The Sheets window has the table."],
        ["@c_chaos", "Chaos", "Useful from tier 6 on: 40 to 50%. Chaos damage takes away twice as much energy shield."]
    ] },
    { h: "2. The defences. Click one" },
    { pick: [
        ["Armour", "@armyyellow", "Makes physical hits smaller. Very good against many small hits, weak against a single huge one.", [["@c_def", "Comes with", "Strength gear."], ["@grave", "Does not help against", "Bleeding, poison and other damage over time."]]],
        ["Evasion", "@armygreen", "A chance that a hit misses you altogether.", [["@c_light", "Comes with", "Dexterity gear."], ["@grave", "Does not help against", "Things with a red glow, and damage over time. And when you are hit, you are hit in full."]]],
        ["Energy shield", "@armyblue", "A second life pool over your life. It fills again by itself when you are not hit for a moment.", [["@pool", "Comes with", "Intelligence gear."], ["@grave", "Does not help against", "Bleeding and poison: they go past it. Chaos damage counts double."]]],
        ["Block", "@f_block", "Stops a hit completely. You still feel the stun of it.", [["@f_block", "Comes with", "Shields. The chance normally ends at 50%."], ["@grave", "Cannot be blocked", "Attacks of bosses that glow red with a sound."]]],
        ["Deflect", "@c_laser", "A chance to take 40% off a hit.", [["@armygreen", "Comes with", "Mostly evasion gear."]]],
        ["Runic Ward", "@verisium", "Catches the hit that would have killed you.", [["Verisium", "Comes with", "Gear strengthened at the Verisium Anvil."]]]
    ] },
    { h: "3. When you die, look here" },
    { p: "Since 1.0 the game has a Death Recap: it shows what killed you. Fire, cold or lightning? Raise that resistance. Frozen or stunned before? A charm. One huge hit? More life, and roll." },
    { go: [["win:poe2.sheets", "Open Sheets: resistances act by act"], ["flasks", "Charms"], ["ailments", "Ailments"]] },
    { video: [["-Y7Yn8JvAhs", "Resistances explained", "Knottykuma", "4:45", "en"], ["c96HtCWtpWM", "Armour, evasion, energy shield: what each stops (1.0)", "Recoil Mojo", "1:38", "en"], ["NoNey3LASOA", "Why you still get one-shot (1.0)", "Vice Versa", "4:36", "en"]] }
] },
{ id: "ailments", title: "Ailments and stun", pic: "@c_toxic", lead: "Each kind of damage leaves something behind. On enemies it helps you, on you it kills.", blocks: [
    { h: "Click one" },
    { pick: [
        ["Ignite", "@c_fire", "Fire. Burns on for a while, 20% of the hit.", [["Dousing Charm", "Protect yourself", "Dousing Charm, fire resistance."]]],
        ["Chill and Freeze", "@bi_water", "Cold. Chill makes slow. Enough cold freezes: nothing moves any more, 4 seconds on enemies, 2 on you.", [["Thawing Charm", "Protect yourself", "Thawing Charm, cold resistance. The most dangerous of all."]]],
        ["Shock", "@c_light", "Lightning. Whoever is shocked takes 20% more damage.", [["Grounding Charm", "Protect yourself", "Grounding Charm, lightning resistance. You hardly notice it, and then one hit kills you."]]],
        ["Electrocute", "@f_steady", "Lightning, but only with certain skills. Interrupts the enemy for 5 seconds.", [["@c_light", "For you", "As good as a freeze, for lightning characters."]]],
        ["Bleeding", "@c_blood", "Physical. Damage over time, double while you move.", [["Staunching Charm", "Protect yourself", "Staunching Charm. Stand still for a moment if you can."]]],
        ["Poison", "@c_toxic", "Physical and chaos. Your life globe turns green.", [["Antidote Charm", "Protect yourself", "Antidote Charm, chaos resistance."]]],
        ["Stun", "@f_daze", "Hits fill a bar under the enemy. When it is full, the enemy is heavily stunned and helpless for some seconds.", [["@mapboss", "With bosses", "The moment to use your strongest skill."], ["Stone Charm", "Protect yourself", "Stone Charm, stun threshold, more life."]]],
        ["Pin", "@c_heart", "Nails an enemy to the spot for 3 seconds. It cannot walk or evade.", [["@rare", "With rare and unique ones", "It can be used up one or two times more before it ends."]]]
    ] },
    { video: [["s51y3RJQmPI", "All 14 ailments explained", "Spud the King", "31:36", "en", "Made for an earlier version"], ["AjBhd80-ZX0", "How chill and freeze work (1.0)", "PoE2 Explained", "2:25", "en"]] }
] },
{ id: "moving", title: "Rolling and sprinting", pic: "@you", lead: "The dodge roll is your best defence, and it costs nothing. But it does not help against everything.", blocks: [
    { h: "The roll" },
    { cards: [["@f_steady", "Avoids", "Blows and projectiles that would hit you during the roll."], ["@c_doom", "Does not avoid", "Areas on the ground. You must be out of them, the roll is only the way there."], ["@c_shade", "Red glow", "Such attacks of bosses cannot be blocked or evaded. Get away."]] },
    { h: "Sprinting" },
    { steps: [
        ["Keep the key held", "Hold the roll key after the roll: you sprint, 50% faster."],
        ["Only when it is clear", "Good for long ways."],
        ["One hit and you fall", "If you are hit while sprinting you fall over and lie there for a moment. Among monsters that is mostly the end."]
    ], scene: { h: 140, nodes: [[12, 50, "@you", "Roll", [0]], [45, 50, "@bi_grass", "Sprint", [0, 1]], [78, 50, "@grave", "Hit: you fall", [2]]], links: [[0, 1], [1, 2]] } },
    { rows: [["@checkpoint", "Checkpoints", "Jump between those you have lit, also in maps: no need to walk back."], ["@waypoint", "Movement speed", "On boots it makes the roll quicker too."]] }
] },
{ id: "campaign", title: "What the campaign gives for good", pic: "@quest", lead: "Many side bosses and quests give something that stays: passive points, Spirit, life, resistances. Don't leave them out.", blocks: [
    { cards: [["@passive", "24 weapon set points", "For the two trees of your weapon sets."], ["Uncut Spirit Gem", "100 Spirit", "For auras and minions."], ["@c_prism", "Resistances", "A few percent each, for fire, cold and lightning."], ["@c_heart", "Life and more", "Some you choose yourself."]] },
    { p: "Where each one is, act by act, and which you already have: that is what the Roadmap shows. It follows you by the game's own log." },
    { go: [["win:poe2.roadmap", "Open the Roadmap"], ["win:poe2.sheets", "Open Sheets: all rewards in a list"]] },
    { video: [["0UIz-LHcjks", "Level faster and make the campaign easier (1.0)", "CHRIX", "19:51", "en"], ["OUAYuTEdAbM", "10 things I wish I knew (1.0)", "Mobalytics", "21:38", "en"]] }
] }
]
