.pragma library
// The plugins Game Companion knows, grouped in packages (Settings →
// Plugins). Global plugins work with every game; a game's package loads
// only while that game runs. `built` false: listed so the choice can be
// made, the panel itself is still being moved over from the meter.

var packages = [
    {
        id: "global", name: "Global", game: false,
        about: "Work with every game and without one.",
        plugins: [
            { id: "radio", short: "R", name: "Radio", about: "Internet radio in the background, with the player row.", built: true, fixed: true },
            { id: "streams", short: "TV", name: "Streams", about: "Twitch, YouTube and Jellyfin, with videos over the game.", built: true, fixed: true }
        ]
    },
    {
        id: "aion2", name: "AION 2", game: true,
        about: "Loads only while AION 2 runs. Listens only: nothing is sent to the game.",
        plugins: [
            { id: "aion2.dps", short: "M", name: "DPS Meter", about: "Damage and healing of you and your party, skills (Details) and Battle History.", built: true },
            { id: "aion2.map", short: "MP", name: "Map", about: "The map you are on with your position, spawns, gathering spots, bosses and NPCs; a small map that follows you. Its PETS tab is Pet Finder: your pets' levels, the souls they need and where they drop.", built: true },
            { id: "aion2.market", short: "MK", name: "Market", about: "Your server's market: usual prices, anomalies, materials and what recipes cost.", built: true },
            { id: "aion2.inventory", short: "I", name: "Inventory", about: "LOOT: inventory, storages, the session's drops, farm days and dungeon drop rates.", built: true },
            { id: "aion2.closet", short: "C", name: "Closet", about: "LOOT: the Black Cloud Merchant's skins and pets, the skins you miss, combining; a window at the shop.", built: true },
            { id: "aion2.armory", short: "A", name: "Armory", about: "Your characters as NC's official character pages show them (gear, soul bindings, skills, Daevanion, stats), builds tied to characters with their progress and next steps, upgrade costs, history beside your boss fights. Reads aion2.plaync.com, api-search.plaync.com and profileimg.plaync.com.", built: true },
            { id: "aion2.shugo", short: "S", name: "Shugo Cards", about: "LOOT: what lay behind the cards of each Shugo Festival and Invasion round, and which place pays.", built: true },
            { id: "aion2.timers", short: "T", name: "Event Timers", about: "Field bosses (as the game tells them when you open a map) and the fixed events in your server's time, with alerts before the ones you pick.", built: true },
            { id: "aion2.characters", short: "CH", name: "Characters", about: "Your characters: Odyle energy and when it is full, the content each has left, the day's and week's limits.", built: true },
            { id: "aion2.boss", short: "B", name: "Boss", about: "Boss calls spoken and shown big (what the game shows), your cheat sheets per boss and dungeon (Ludra), boss fights recorded.", built: true }
        ]
    },
    {
        id: "poe2", name: "Path of Exile 2", game: true,
        about: "Loads only while Path of Exile 2 runs. Reads only what you copy: nothing is sent to the game.",
        plugins: [
            { id: "poe2.price", short: "PC", name: "Price Check", about: "Hover an item in the game and press Ctrl+C: Exiled Exchange 2's price check shows the trade site's cheapest listings, with its filters and stat lines to switch. Asks www.pathofexile.com (the trade site's API) only.", built: true },
            { id: "poe2.session", short: "SE", name: "Session", about: "Your play sessions from the game's own log (Client.txt): time in maps, hideout, town and campaign, maps per hour and per map, level-ups and deaths; a new day or a pause of 30 min (or 1 h) starts a new session. A small window over the game shows the running one. Reads only areas, level-ups, your deaths and AFK: never chat or whispers. No network.", built: true },
            { id: "poe2.craft", short: "CR", name: "Craft", about: "A guide through crafting: copy an item in the game (Ctrl+Alt+C), then press the Craft key (Alt+C). Click the mods you want in the pool of everything its base can roll (Path of Building's data); the route says what to use now and why, with essences, omens and desecration, what the last step did, and poe.ninja's prices. Odds are estimates: PoE 2's real roll weights are not public.", built: true },
            { id: "poe2.waystones", short: "WS", name: "Waystones", about: "A waystone checker: click the waystone mods you want and the ones you avoid, set tier, pack size, rarity and more, and copy the search text for your waystone stash (paste it with Ctrl+V). Mods that do not fit your build are marked with why (from the planner's build, or what you tick). A waystone copied in the game (Ctrl+C) while the window is open is checked against your choice. Mods from poe2db.tw, kept with the app: nothing is sent.", built: true },
            { id: "poe2.reference", short: "RE", name: "Reference", about: "What the three abyssal lords can offer at the Well of Souls for every kind of item, how an amulet is instilled with a passive (with what the emotions cost), and which rune a remnant offers is worth taking. With a build in the planner each line shows what it brings you. Recipes from poe2db.tw, prices from poe.ninja.", built: true },
            { id: "poe2.roadmap", short: "RM", name: "Roadmap", about: "The campaign act by act: what gives something for good (passive points, Spirit, resistances), where it is, whether your level fits the area and how your resistances stand. Follows you by the game's own log (areas and level-ups, never chat); a small strip shows the next step while you play.", built: true },
            { id: "poe2.guide", short: "GD", name: "Guide", about: "Every system of the game explained with pictures, steps and something to click: castles, the Atlas, all league mechanics, trials and bosses, skills and defences, trading, and crafting. With a search, and videos that play in the YouTube window. The texts and signs come with the app; items show the game's pictures. Nothing is sent.", built: true },
            { id: "poe2.sheets", short: "SH", name: "Sheets", about: "Cheat sheets on a key (Alt+V): what each act takes off your resistances and what to have by then, what the campaign gives for good, waystones in short with what your build should avoid, and your own notes and pictures.", built: true },
            { id: "poe2.filter", short: "LF", name: "Loot Filter", about: "Copy an item: see whether your loot filter shows it, how, and which line decides it, and set your own rule for it (show, hide, colours, size, sound, map icon) with before and after. A copy of the filter is kept before each change, and the last change can be undone. Writes only your filter file, nothing is sent to the game: you paste /reloaditemfilter yourself.", built: true },
            { id: "poe2.planner", short: "PL", name: "Planner", about: "Your character, without Path of Building installed: builds come in once as a pasted code and are kept in Game Companion's own folder. The gear with what each piece is worth, the skills with their supports, a copied item against the worn one (and put on with a click), and the passive tree with a heatmap of what each point would bring. Everything can be changed here: points (also those of one weapon set), class, level, skills and supports (the fitting supports sorted by what they add), gem quality, items and their text, with undo; new characters too. CONFIG has Path of Building's settings for the fight: the enemy, charges, conditions, quest rewards. STRONGER works out what to do next: a better tree with the same points, the best support for each skill, the mods that would bring most in each slot. ADVISER maps a mechanic of the game (Shades, Traps, Remnants, any word): what makes it, uses it and makes it stronger, what your character would need for each skill, what ties in with your build, and a skill tried in your build with its damage, its best supports and its limits. While a build is kept, the crafting helper marks the mods that fit it. Every number comes from Path of Building Community's own engine, run on this computer. Nothing is sent, except when you press \"Find offers\" on a slot: that asks the trade site for pieces with the slot's best mods.", built: true }
        ]
    }
]

// A plugin's choice from Companion.plugins (parsed): on, and where its
// button sits. Not chosen yet: on, in the bar.
function choice(all, id) {
    var c = all && all.plugins ? all.plugins[id] : undefined
    return { on: c ? c.on !== false : true, place: c && c.place ? c.place : "bar" }
}

// Whether a game's package loads with the game.
function loads(all, id) {
    return !(all && all.packages && all.packages[id] === false)
}

// Whether a plugin's button shows in the bar.
function inBar(all, id) {
    var c = choice(all, id)
    return c.on && c.place === "bar"
}
