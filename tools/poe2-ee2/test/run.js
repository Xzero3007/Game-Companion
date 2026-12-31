// Checks qml/poe2/ee2kit.js: every sample item (EE2's own test items,
// specs/Parser/items.ts, MIT) is read and gets filters, and a search runs
// against made-up trade answers. Runs under node:
//   node tools/poe2-ee2/test/run.js
// and the same code under Qt's JavaScript (see test/v4.qml).
"use strict";
// Known to fail with the shipped data: a Tablet base newer than the data, and
// Mirage Archer, which left the game with PoE 2 1.0
// (EE2 1.0.104 data; EE2 tests only its sections).
var EXPECTED = ["TwoLineOneImplicitItem", "MetaSkillGem"]
function run(EE2, host, items, log, done) {
    var answers = []
    // The trade site's real limit headers (several windows per rule).
    var limits = function (n) { return { "x-rate-limit-policy": "trade-search-request-limit", "x-rate-limit-rules": "Ip", "x-rate-limit-ip": "8:1:60,15:2:300,60:300:1800", "x-rate-limit-ip-state": n + ":1:0," + n + ":2:0," + n + ":300:0" } }
    var searches = 0
    // A made-up market for the estimate: { search(query), item(id) }.
    var market = null
    // poe.ninja's currency overview, shaped as its answer (made-up prices).
    var ninja = { core: { items: [], rates: { exalted: 500, chaos: 7 }, primary: "divine", secondary: "chaos" },
        lines: [{ id: "divine", primaryValue: 1 }, { id: "exalted", primaryValue: 0.002, sparkline: { totalChange: 5.5, data: [] } },
            { id: "chaos", primaryValue: 0.14, sparkline: { totalChange: 30, data: [0, 10, 20, null, 30] } }, { id: "annul", primaryValue: 0.4, sparkline: { totalChange: -2.5, data: [] } }],
        items: [{ id: "divine", name: "Divine Orb" }, { id: "exalted", name: "Exalted Orb" }, { id: "chaos", name: "Chaos Orb" }, { id: "annul", name: "Orb of Annulment" }] }
    host.request = function (url, method, body) {
        answers.push(url)
        if (url.indexOf("https://poe.ninja/poe2/api/economy/exchange/current/overview?league=Standard&type=Currency") === 0) return Promise.resolve({ status: 200, headers: {}, body: JSON.stringify(ninja) })
        if (url.indexOf("/data/leagues") >= 0) return Promise.resolve({ status: 200, headers: {}, body: JSON.stringify({ result: [{ id: "Standard", text: "Standard" }, { id: "Hardcore", text: "Hardcore" }, { id: "Rise of the Abyssal", text: "Rise of the Abyssal" }] }) })
        // The trade site's lists in their real size, made from the shipped data,
        // with a Diamond newer than the data (made up).
        if (url.indexOf("/data/items") >= 0) return Promise.resolve({ status: 200, headers: {}, body: JSON.stringify({ result: siteItems() }) })
        if (url.indexOf("/data/stats") >= 0) return Promise.resolve({ status: 200, headers: {}, body: JSON.stringify({ result: siteStats() }) })
        if (market && url.indexOf("/search/") >= 0) return Promise.resolve({ status: 200, headers: {}, body: JSON.stringify(market.search(JSON.parse(body).query)) })
        if (market && url.indexOf("/fetch/") >= 0) return Promise.resolve({ status: 200, headers: {}, body: JSON.stringify({ result: url.split("/fetch/")[1].split("?")[0].split(",").map(market.item) }) })
        if (url.indexOf("/search/") >= 0) return Promise.resolve({ status: 200, headers: limits(++searches), body: JSON.stringify({ id: "q1", total: 2, result: ["a", "b"] }) })
        if (url.indexOf("/fetch/") >= 0) return Promise.resolve({ status: 200, headers: { "x-rate-limit-rules": "Ip", "x-rate-limit-ip": "12:4:10,16:12:300", "x-rate-limit-ip-state": "1:4:0,1:12:0" }, body: JSON.stringify({ result: [listing("a", 3, "exalted", "Seller1"), listing("b", 1, "divine", "Seller2")] }) })
        if (url.indexOf("/exchange/") >= 0) return Promise.resolve({ status: 200, headers: {}, body: JSON.stringify({ id: "x1", total: 1, result: { r1: { id: "r1", listing: { indexed: new Date().toISOString(), account: { name: "Bulk1", lastCharacterName: "B", online: { league: "Standard" } }, offers: [{ exchange: { currency: "exalted", amount: 3 }, item: { currency: "x", amount: 1, stock: 20 } }] } } } }) })
        return Promise.resolve({ status: 404, headers: {}, body: "{}" })
    }
    EE2.setup(host)
    function listing(id, amount, currency, account) {
        return { id: id, gone: false, listing: { indexed: new Date(Date.now() - 3600000).toISOString(), price: { type: "~price", amount: amount, currency: currency }, account: { name: account, lastCharacterName: account + "C", online: { league: "Standard" } } }, item: { ilvl: 80, frameType: 2, rarity: "Rare", name: "Gale Song", typeLine: "Test", baseType: "Rider Bow", identified: true, properties: [], requirements: [{ name: "Level", values: [["51", 0]], displayMode: 0 }, { name: "Dex", values: [["103", 1]], displayMode: 1 }], implicitMods: ["+57 to Accuracy Rating"], explicitMods: [{ description: "+32 to Spirit", hash: "h1", mods: [{ tier: "P2" }] }, { description: "15% increased Light Radius", hash: "h2", mods: id === "b" ? [{ tier: "S5", name: "of Blood", level: 65, fractured: true }] : [{ tier: "S5" }] }], extended: { mods: {}, hashes: {} } } }
    }
    function records(file) { return host.readData("en/" + file).split("\n").filter(function (l) { return l }).map(function (l) { return JSON.parse(l) }) }
    function siteItems() {
        var entries = records("items.ndjson").map(function (o) {
            return o.namespace === "UNIQUE" ? { type: o.unique.base, text: o.refName + " " + o.unique.base, name: o.refName, flags: { unique: true } } : { type: o.refName }
        })
        entries.push({ type: "Diamond", text: "Brand New Diamond Diamond", name: "Brand New Diamond", flags: { unique: true } })
        return [{ id: "all", label: "All", entries: entries }]
    }
    function siteStats() {
        var kinds = {}
        records("stats.ndjson").forEach(function (o) {
            (o.stats || [o]).forEach(function (st) {
                var ids = (st.trade && st.trade.ids) || {}
                Object.keys(ids).forEach(function (k) { ids[k].forEach(function (id) { (kinds[k] = kinds[k] || []).push({ id: id, text: st.matchers[0].string, type: k }) }) })
            })
        })
        return Object.keys(kinds).map(function (k) { return { id: k, label: k, entries: kinds[k] } })
    }
    var names = Object.keys(items), failed = [], i = 0
    function next() {
        if (i >= names.length) return finish()
        var name = names[i++]
        EE2.check(items[name], "Standard").then(function (v) {
            if ((!v || v.error) && EXPECTED.indexOf(name) < 0) failed.push(name + ": " + (v ? v.error : "nothing"))
            next()
        }, function (e) { failed.push(name + ": " + e + (e && e.stack ? " " + e.stack.split("\n")[0] : "")); next() })
    }
    function finish() {
        log("read " + (names.length - failed.length) + " of " + names.length + " items")
        failed.forEach(function (f) { log("  FAILED " + f) })
        EE2.check(items.RareItem, "Standard").then(function (v) {
            log("rare: " + v.name + " · " + v.rarity + " · api " + v.api + " · " + v.stats.length + " stats · filters " + v.filters.map(function (f) { return f.key }).join(","))
            v.stats.forEach(function (s) { log("   " + (s.disabled ? "[ ]" : "[x]") + " " + s.text + (s.min !== null ? " min " + s.min : "")) })
            // The advanced copy's mods: prefixes and suffixes with tiers and ranges.
            var mods = v.mods || []
            log("mods: " + mods.map(function (m) { return m.group + (m.tier !== null ? " T" + m.tier : "") + " " + m.lines.map(function (l) { return l.text }).join(" / ") + (m.filter !== null ? " [" + m.filter + "]" : m.folded ? " (" + m.folded + ")" : "") }).join("; "))
            if (!mods.some(function (m) { return m.group === "prefix" }) || !mods.some(function (m) { return m.group === "suffix" })) failed.push("mods: no prefixes or suffixes")
            if (!mods.some(function (m) { return m.filter !== null })) failed.push("mods: none tied to a stat line")
            EE2.setStat(0, false)
            return EE2.search(function () { })
        }).then(function (r) {
            log("search: " + (r.error ? "error " + r.error : r.total + " total, " + r.listed.map(function (l) { return l.amount + " " + l.currency + " " + l.account + " " + l.age }).join("; ")))
            if (r.error) failed.push("search: " + r.error)
            // Each listing carries its item as the trade site shows it.
            var shown = r.listed && r.listed[0] && r.listed[0].item
            log("listed item: " + JSON.stringify(shown))
            var lines = shown ? [].concat.apply([], shown.blocks.map(function (b) { return b.lines })) : []
            if (!shown || shown.title.join(" ") !== "Gale Song Test") failed.push("listed item: title")
            if (r.listed[0].base !== "Rider Bow") failed.push("listed item: its base is missing")
            if (!lines.some(function (l) { return l.text === "+32 to Spirit" && l.tier === "P2" })) failed.push("listed item: explicit with tier")
            if (!lines.some(function (l) { return l.text.indexOf("Item Level: 80") === 0 })) failed.push("listed item: item level")
            // A fractured mod is said on the listing and on its line (MN, 2026-12-27).
            var fb = r.listed.filter(function (l) { return l.account === "Seller2" })[0]
            var fl = fb && fb.item ? [].concat.apply([], fb.item.blocks.map(function (b) { return b.lines })).filter(function (l) { return l.text === "15% increased Light Radius" })[0] : null
            if (!fb || !fb.fractured || !fl || !fl.fractured || fl.mark !== "Fractured" || fl.affix !== "of Blood" || fl.level !== 65) failed.push("listed item: the fractured mod is not marked " + JSON.stringify(fl))
            if (r.listed[0].fractured || lines.some(function (l) { return l.fractured })) failed.push("listed item: marked fractured without one")
            if (!lines.some(function (l) { return l.text === "+57 to Accuracy Rating" })) failed.push("listed item: implicit")
            // poe.ninja: 3 ex stays, 1 divine stays; nothing to convert. A chaos price would.
            var t = EE2.ninjaRead("Standard", JSON.stringify(ninja))
            log("ninja: " + t.exalted + " ex per div, annul " + t.byId.annul.div + " div")
            if (!r.listed.every(function (l) { return l.norm === null })) failed.push("ninja: converted a price in its own currency")
            var n1 = EE2.ninjaNorm(t, 4, "chaos"), n2 = EE2.ninjaNorm(t, 600, "exalted"), n3 = EE2.ninjaNorm(t, 2, "mirror")
            log("ninja: 4 chaos = " + JSON.stringify(n1) + ", 600 ex = " + JSON.stringify(n2))
            if (!n1 || n1.currency !== "exalted" || Math.abs(n1.amount - 280) > 0.01) failed.push("ninja: 4 chaos")
            if (!n2 || n2.currency !== "divine" || Math.abs(n2.amount - 1.2) > 0.01) failed.push("ninja: 600 ex")
            if (n3 !== null) failed.push("ninja: an unknown currency")
            // Again after the limits' windows passed (their handles leave the stack).
            return new Promise(function (res) { host.timer(4000, res) }).then(function () { return EE2.check(items.UniqueItem, "Standard") }).then(function () { return EE2.search(function () { }) })
        }).then(function (r) {
            log("search again: " + (r.error ? "error " + r.error : r.total + " total"))
            if (r.error) failed.push("search: " + r.error)
            var link = EE2.tradeLink()
            log("trade link: " + link.slice(0, 90) + "…")
            var q = link.split("?q=")[1]
            if (link.indexOf("https://www.pathofexile.com/trade2/search/poe2/Standard?q=") !== 0 || !q || !JSON.parse(decodeURIComponent(q)).query)
                failed.push("trade link: " + link.slice(0, 120))
            return EE2.check("Item Class: Stackable Currency\nRarity: Currency\nOrb of Annulment\n--------\nStack Size: 3/20\n--------\nRemoves a random modifier from an item\n--------\nRight click this item then left click a magic or rare item to apply it.\n", "Standard")
        }).then(function (v) {
            log("annul: " + v.name + " · api " + v.api + " · ninja " + JSON.stringify(v.ninja))
            if (!v.ninja || v.ninja.div !== 0.4 || v.ninja.exalted !== 200 || v.ninja.change !== -2.5) failed.push("ninja: no price for Orb of Annulment")
            return EE2.search(function () { })
        }).then(function (r) {
            log("annul search: " + JSON.stringify(r).slice(0, 400))
            if (!r.ninja) failed.push("ninja: not in the exchange's result")
            return EE2.check(items.UncutSkillGem, "Standard")
        }).then(function (v) {
            log("gem: " + v.name + " · api " + v.api)
            return EE2.search(function () { })
        }).then(function (r) {
            log("gem search: " + JSON.stringify(r).slice(0, 300))
            log("gem trade link: " + EE2.tradeLink())
            if (EE2.tradeLink().indexOf("https://www.pathofexile.com/trade2/exchange/poe2/Standard") !== 0) failed.push("gem trade link")
            // A saved league the site no longer lists falls back to its third
            // entry (the challenge league), as EE2 does.
            return EE2.leagues("Runes of Aldur")
        }).then(function (l) {
            log("ended league: " + l.selected)
            if (l.selected !== "Rise of the Abyssal") failed.push("ended league")
            // An unidentified unique: the game names only the base, which
            // several uniques share; the chosen one is searched by name.
            return EE2.check("Item Class: Jewels\nRarity: Unique\nDiamond\n--------\nItem Level: 76\n--------\nUnidentified\n--------\nCorrupted\n--------\nPlace into an allocated Jewel Socket on the Passive Skill Tree. Right click to remove from the Socket.\n", "Standard")
        }).then(function (v) {
            log("unidentified: " + v.name + " · at once " + v.atOnce + " · " + v.choices.map(function (c) { return c.name }).join(", "))
            if (v.choices.length < 2 || v.chosen !== "" || v.atOnce) failed.push("unidentified: no choice of uniques")
            if (!v.choices.some(function (c) { return c.refName === "Megalomaniac" })) failed.push("unidentified: Megalomaniac not offered")
            // PoE 2 1.0's Diamond is in the data (MN, 2026-12-25); one only the
            // trade site knows is offered too, and searched by its name.
            var names = v.choices.map(function (c) { return c.refName })
            if (names.indexOf("Pale Sovereign's Demand") < 0) failed.push("unidentified: Pale Sovereign's Demand not offered")
            if (names.some(function (n, k) { return !n || names.indexOf(n) !== k })) failed.push("unidentified: a choice without a name or twice")
            var fresh = EE2.identify("Brand New Diamond")
            var fq = JSON.parse(decodeURIComponent(EE2.tradeLink().split("?q=")[1])).query
            if (fresh.chosen !== "Brand New Diamond" || fq.name !== "Brand New Diamond" || fq.type !== "Diamond") failed.push("unidentified: the trade site's new unique")
            var w = EE2.identify("Megalomaniac")
            log("identified: " + w.name + " · " + w.baseType + " · at once " + w.atOnce + " · " + w.filters.map(function (f) { return f.key }).join(","))
            if (w.chosen !== "Megalomaniac" || w.name !== "Megalomaniac" || w.baseType !== "Diamond" || !w.atOnce || !w.unidentified) failed.push("unidentified: not identified")
            var q = JSON.parse(decodeURIComponent(EE2.tradeLink().split("?q=")[1])).query
            if (q.name !== "Megalomaniac" || q.type !== "Diamond" || q.filters.misc_filters.filters.identified.option !== "false") failed.push("unidentified: query " + JSON.stringify(q))
            if (EE2.identify("No Such Unique").chosen !== "Megalomaniac") failed.push("unidentified: an unknown name changed the choice")
            // A base only one unique has is that unique at once.
            return EE2.check("Item Class: Jewels\nRarity: Unique\nTime-Lost Diamond\n--------\nItem Level: 76\n--------\nUnidentified\n", "Standard")
        }).then(function (v) {
            log("one unique: " + (v.error || v.name + " · " + v.choices.length + " choices · at once " + v.atOnce))
            if (v.error || v.name === "Time-Lost Diamond" || v.choices.length !== 0 || !v.atOnce) failed.push("unidentified: a base with one unique")
            return EE2.check("Item Class: Rings\nRarity: Unique\nRing\n--------\nItem Level: 76\n--------\nUnidentified\n", "Standard")
        }).then(function (v) {
            log("unidentified ring: " + (v.error || v.choices.map(function (c) { return c.name }).join(", ")))
            if (v.error || v.choices.length < 3 || v.choices.some(function (c) { return !c.name })) failed.push("unidentified: uniques EE2 lists without a name")
            // The crafting guide's pictures, by English name.
            return EE2.icons(["Ruby", "Exalted Orb", "Omen of Whittling", "No Such Item"]).then(function (m) {
                log("icons: " + Object.keys(m).filter(function (k) { return m[k] }).join(", "))
                if (!/^https:\/\/web\.poecdn\.com\/gen\/image\//.test(m["Ruby"]) || !m["Exalted Orb"] || !m["Omen of Whittling"] || m["No Such Item"] !== "") failed.push("icons: " + JSON.stringify(m))
            })
        }).then(function () {
            // The rates page: every currency in chaos, exalted and divine, with its days.
            return EE2.rates("Standard")
        }).then(function (t) {
            var c = t && t.list ? t.list.filter(function (x) { return x.id === "chaos" })[0] : null
            log("rates: " + (t.error || t.list.map(function (x) { return x.id }).join(",") + " · 1 div = " + t.exalted + " ex = " + t.chaos + " chaos"))
            if (!c || t.list[0].id !== "divine" || Math.abs(c.exalted - 70) > 0.001 || Math.abs(c.chaos - 0.98) > 0.001 || c.spark.join(",") !== "0,10,20,30" || c.name !== "Chaos Orb" || !/^https:/.test(c.icon)) failed.push("rates: " + JSON.stringify(c))
            var all = EE2.ninjaAll(EE2.ninjaRead("Standard", JSON.stringify(ninja)), 15, "chaos")
            if (all.length !== 2 || all[0].currency !== "exalted" || Math.abs(all[0].amount - 1050) > 0.01 || all[1].currency !== "divine" || Math.abs(all[1].amount - 2.1) > 0.001) failed.push("rates: 15 chaos in the other two " + JSON.stringify(all))
        }).then(function () {
            // A base only the crafting data knows (added to the items at build
            // time): read with its kind, and its Energy Shield can be searched.
            return EE2.check("Item Class: Boots\nRarity: Rare\nDusk Spur\nElaborate Sandals\n--------\nEnergy Shield: 128 (augmented)\n--------\nItem Level: 83\n--------\n{ Prefix Modifier \"Unassailable\" (Tier: 1) \u2014 Defences }\n100(92-100)% increased Energy Shield\n", "Standard")
        }).then(function (v) {
            var es = v.error ? null : v.stats.filter(function (x) { return x.group === "properties" && /Energy Shield/.test(x.text) })[0]
            log("added base: " + (v.error || v.base + " · " + v.category + " · " + (es ? es.text + " " + es.value : "no value line")))
            if (v.error || v.category !== "Boots" || !es || es.hidden || !(es.value >= 128)) failed.push("added base: Elaborate Sandals without its Energy Shield")
        }).then(function () {
            // The rarity searched: a click walks Not unique, Normal, Magic, Rare.
            return EE2.check(items.MagicItem, "Standard")
        }).then(function (v) {
            var q = function () { return JSON.parse(decodeURIComponent(EE2.tradeLink().split("?q=")[1])).query.filters.type_filters.filters.rarity.option }
            var f = v.filters.filter(function (x) { return x.key === "rarity" })[0]
            var seen = [q()]
            for (var n = 0; n < 4; n++) { EE2.setRarity("next"); seen.push(q()) }
            log("rarity: " + seen.join(" > "))
            if (!f || !f.cycle || seen.join(",") !== "nonunique,normal,magic,rare,nonunique") failed.push("rarity: " + seen.join(","))
            if (EE2.setRarity("magic").filters.filter(function (x) { return x.key === "rarity" })[0].label !== "Magic") failed.push("rarity: label")
            // A catalyst's quality (MN, 2026-12-30): the copy writes the roll
            // before it, the row shows what the item has and says the roll.
            return EE2.check("Item Class: Amulets\nRarity: Rare\nWrath Rosary\nGold Amulet\n--------\nQuality (Caster Modifiers): +35% (augmented)\n--------\nRequires: Level 52\n--------\nItem Level: 80\n--------\n{ Implicit Modifier }\n12(12-20)% increased Rarity of Items found (implicit)\n--------\n{ Prefix Modifier \"Lunar\" (Tier: 2) — Defences }\n+44(43-46) to Spirit\n{ Suffix Modifier \"of the Sorcerer\" (Tier: 1) — Caster, Gem — 35% Increased }\n+3 to Level of all Spell Skills\n{ Suffix Modifier \"of Legerdemain\" (Tier: 1) — Caster, Speed — 35% Increased }\n24(21-24)% increased Cast Speed\n", "Standard")
        }).then(function (v) {
            var lvl = (v.mods || []).filter(function (m) { return /Spell Skills/.test(m.lines[0].text) })[0]
            var cast = (v.mods || []).filter(function (m) { return /Cast Speed/.test(m.lines[0].text) })[0]
            var spirit = (v.mods || []).filter(function (m) { return /Spirit/.test(m.lines[0].text) })[0]
            log("catalyst: " + (v.error || (lvl ? lvl.lines[0].text + " (" + lvl.note + ")" : "no level row") + " · " + (cast ? cast.lines[0].text + " (" + cast.note + ")" : "no cast row")))
            if (!lvl || lvl.lines[0].text !== "+4 to Level of all Spell Skills" || lvl.note !== "3 before the 35% quality") failed.push("catalyst: the spell level row " + JSON.stringify(lvl))
            if (!cast || cast.lines[0].text !== "32% increased Cast Speed" || cast.note !== "24 before the 35% quality") failed.push("catalyst: the cast speed row " + JSON.stringify(cast))
            if (!spirit || spirit.note !== "" || spirit.lines[0].text !== "+44 to Spirit") failed.push("catalyst: a mod without the quality changed " + JSON.stringify(spirit))
            return EE2.check("Item Class: Staves\nRarity: Rare\nWrath Mast\nGelid Staff\n--------\nRequires: Level 63\n--------\nSockets: S S S \n--------\nItem Level: 82\n--------\nCan have 1 additional Crafted Modifier (rune)\nGain 18% of Damage as Extra Cold Damage (rune)\n+1 to Level of all Spell Skills (rune)\n--------\n{ Prefix Modifier \"Magister's\" (Tier: 1) — Caster, Gem }\n+5(4) to Level of all Spell Skills\n", "Standard")
        }).then(function (v) {
            // Three sockets, one with a socket-bound rune: the trade site counts all three.
            log("sockets of a staff with a socket-bound rune: " + JSON.stringify(v.sockets))
            if (!v.sockets || (v.sockets.min !== null && v.sockets.min !== 3)) failed.push("sockets: three sockets read as " + JSON.stringify(v.sockets))
            EE2.setSockets("keep", "keep")
            // A mod counted in a total is searchable as its own line too
            // (MN, 2026-12-30: no mod of the item may be barred).
            return EE2.check("Item Class: Amulets\nRarity: Rare\nWrath Rosary\nGold Amulet\n--------\nRequires: Level 52\n--------\nItem Level: 80\n--------\n{ Implicit Modifier }\n12(12-20)% increased Rarity of Items found (implicit)\n--------\n{ Prefix Modifier \"Lunar\" (Tier: 2) — Defences }\n+44(43-46) to Spirit\n{ Suffix Modifier \"of the Genius\" (Tier: 3) — Attribute }\n+25(25-27) to Intelligence\n", "Standard")
        }).then(function (v) {
            var int = (v.mods || []).filter(function (m) { return /Intelligence/.test(m.lines[0].text) })[0]
            log("exact: " + (int ? "folded " + int.folded + ", exact " + int.exact + ", filter " + int.filter : "no Intelligence row"))
            if (!int || int.filter !== null || int.folded !== "totals" || !int.exact) { failed.push("exact: the Intelligence row " + JSON.stringify(int)); return v }
            var n = v.stats.length
            var w = EE2.searchExact(int.at)
            var row = w.mods[int.at], st = row.filter !== null ? w.stats[row.filter] : null
            var ids = JSON.parse(decodeURIComponent(EE2.tradeLink().split("?q=")[1])).query.stats[0].filters.filter(function (f) { return !f.disabled }).map(function (f) { return f.id + ":" + (f.value ? f.value.min : "") })
            log("exact: " + (st ? st.text + " min " + st.min + " group " + st.group + " tier " + st.tier : "no line") + " · " + ids.join(", "))
            if (w.stats.length !== n + 1 || !st || st.disabled || st.min !== 25 || st.group !== "suffix" || row.exact) failed.push("exact: the line of its own " + JSON.stringify(st))
            if (!ids.some(function (x) { return /^explicit\.stat_\d+:25$/.test(x) })) failed.push("exact: not in the query " + ids.join())
            if (EE2.searchExact(int.at).stats.length !== n + 1) failed.push("exact: added twice")
            return EE2.check(items.UniqueItem, "Standard")
        }).then(function (v) {
            var f = v.filters.filter(function (x) { return x.key === "rarity" })[0]
            if (f && f.cycle) failed.push("rarity: a unique's can be changed")
        }).then(function () {
            // Mod tags (MN, 2026-12-27): an advanced copy's mods carry the
            // tags the game names, and every stat its trade number.
            return EE2.check(items.RareWithImplicit, "Standard")
        }).then(function (v) {
            var tagged = (v.mods || []).filter(function (m) { return m.tags && m.tags.length > 0 })
            var imp = (v.mods || []).filter(function (m) { return m.group === "fixed" })[0]
            log("tags: " + tagged.length + " of " + (v.mods || []).length + " mods tagged, implicit " + (imp ? imp.tags.join("/") : "none"))
            if (!imp || imp.tags.indexOf("Resistance") < 0 || tagged.length < 2) failed.push("tags: the advanced copy's tags are missing")
            if (v.stats.some(function (s) { return (s.tag === "explicit" || s.tag === "implicit") && !(s.hash > 0) })) failed.push("tags: a stat without its number")
            // The search from nothing beyond bases: every unique, gem,
            // currency and map item is listed, and each one is read as if it
            // had been copied (MN, 2026-12-27: Heart of the Well was missing).
            return EE2.catalog()
        }).then(function (c) {
            var all = [].concat(c.unique, c.gem, c.currency, c.runes, c.maps, c.other)
            var hw = c.unique.filter(function (r) { return r.name === "Heart of the Well" })[0]
            log("catalogue: " + ["unique", "gem", "currency", "runes", "maps", "other"].map(function (k) { return k + " " + c[k].length }).join(", "))
            if (!hw || hw.kind !== "Jewel" || hw.base !== "Diamond" || !/^https:\/\/web\.poecdn\.com\/gen\/image\//.test(hw.icon)) failed.push("catalogue: Heart of the Well " + JSON.stringify(hw))
            if (c.unique.length < 500 || c.gem.length < 1000 || c.currency.length < 300 || c.runes.length < 300 || c.maps.length < 70 || c.other.length < 30) failed.push("catalogue: too few entries")
            if (!c.currency.some(function (r) { return r.name === "Divine Orb" && r.kind === "Orbs and more" }) || !c.currency.some(function (r) { return r.name === "Essence of Battle" && r.kind === "Essences" }) || !c.currency.some(function (r) { return r.name === "Ancient Jawbone" && r.kind === "Abyssal bones" }) || !c.runes.some(function (r) { return r.name === "Adept Rune" && r.kind === "Runes" }) || !c.runes.some(function (r) { return r.name === "Bear Idol" && r.kind === "Idols" }) || !c.gem.some(function (r) { return r.kind === "Uncut gems" }) || !c.maps.some(function (r) { return r.kind === "Waystones" }) || !c.gem.some(function (r) { return r.kind === "Support gems" })) failed.push("catalogue: kinds")
            if (all.some(function (r) { return r.icon !== "" && !/^https:\/\/web\.poecdn\.com\/gen\/image\//.test(r.icon) })) failed.push("catalogue: a picture from another place")
            var bad = [], i = 0
            var step = function () {
                if (i >= all.length) return bad
                var r = all[i++]
                return EE2.find(r, "Standard").then(function (v) {
                    if (!v || v.error || v.refName !== r.name) bad.push(r.name + ": " + (v ? v.error || v.refName : "nothing"))
                    else if (r.name === "Heart of the Well" && (v.rarity !== "Unique" || !v.atOnce || v.api !== "trade" || JSON.parse(decodeURIComponent(EE2.tradeLink().split("?q=")[1])).query.name !== "Heart of the Well")) bad.push("Heart of the Well: not searched as the unique")
                    else if (r.name === "Divine Orb" && !v.atOnce) bad.push("Divine Orb: not searched at once")
                    return step()
                })
            }
            return step()
        }).then(function (bad) {
            if (bad.length) failed.push("catalogue: " + bad.length + " not read, " + bad.slice(0, 5).join("; "))
            return EE2.find({ name: "Divine Orb\nRarity: Unique", ns: "ITEM", cat: "Currency" }, "Standard")
        }).then(function (v) {
            if (v && !v.error) failed.push("catalogue: a name with a line break was read")
            // The search from nothing: the bases the search knows, a Rare of
            // one without mods, and its corruption and base in the request.
            return EE2.bases(["Rider Bow", "Sapphire", "No Such Base", "Exalted Orb"])
        }).then(function (b) {
            if (!/^https:\/\/web\.poecdn\.com\/gen\/image\//.test(b["Rider Bow"]) || b["Sapphire"] === undefined || "No Such Base" in b) failed.push("new search: bases " + JSON.stringify(Object.keys(b)))
            return EE2.blank({ base: "Rider Bow", itemLevel: 82, sockets: 2, corrupt: "twice" }, "Standard")
        }).then(function (v) {
            var q = function () { return JSON.parse(decodeURIComponent(EE2.tradeLink().split("?q=")[1])).query }
            var a = q()
            log("new search: " + (v.error || v.base + " · " + v.corrupt + " · " + v.filters.map(function (f) { return f.key + (f.disabled ? " off" : "") }).join(",") + " · type " + a.type))
            if (v.error || !v.blank || v.atOnce || v.stats.length !== 0 || v.rarity !== "Rare") failed.push("new search: not an empty Rare")
            if (a.type !== "Rider Bow" || a.filters.type_filters.filters.ilvl.min !== 82) failed.push("new search: base or item level missing")
            if (a.filters.misc_filters.filters.twice_corrupted.option !== "true" || a.filters.misc_filters.filters.corrupted) failed.push("new search: twice corrupted")
            if (v.filters.some(function (f) { return f.key === "augmentSockets" && f.disabled })) failed.push("new search: sockets off")
            EE2.setExact(false); EE2.setCorrupt("any")
            a = q()
            if (a.type !== undefined || (a.filters.misc_filters && (a.filters.misc_filters.filters.corrupted || a.filters.misc_filters.filters.twice_corrupted))) failed.push("new search: any base, corrupted or not")
            EE2.setCorrupt("yes")
            if (q().filters.misc_filters.filters.corrupted.option !== "true") failed.push("new search: corrupted")
            var w = EE2.setCorrupt("no")
            if (q().filters.misc_filters.filters.corrupted.option !== "false" || w.corrupt !== "no") failed.push("new search: not corrupted")
            w = EE2.addStat({ hash: 3299347043, text: "# to maximum Life", min: 80, max: null, any: false, side: "prefix" })
            if (w.stats.length !== 1 || q().stats[0].filters.length !== 1) failed.push("new search: a wanted mod")
            // A Vaal Orb's implicit is searched as an enchant.
            w = EE2.addStat({ hash: 1515657623, text: "+# to Maximum Endurance Charges", min: 1, max: null, any: false, side: "", kind: "enchant", note: "Corruption" })
            if (!q().stats[0].filters.some(function (f) { return f.id === "enchant.stat_1515657623" })) failed.push("new search: a corruption's implicit is not searched as an enchant")
            w = EE2.removeStat(w.stats.length - 1)
            if (!q().filters.misc_filters.filters.sanctified || q().filters.misc_filters.filters.sanctified.option !== "false") failed.push("new search: Sanctified items not left out")
            // Fractured items (MN, 2026-12-27) are left out too, by a switch;
            // the augment sockets take a lowest and a highest count.
            var fr = function () { var m = q().filters.misc_filters; return m ? m.filters.fractured_item : undefined }
            if (!fr() || fr().option !== "false") failed.push("new search: fractured items not left out")
            w = EE2.setFilter("fractured", true)
            if (fr() !== undefined || !w.filters.filter(function (x) { return x.key === "fractured" })[0].disabled) failed.push("fractured: switching it off")
            EE2.setFilter("fractured", false)
            var rs = function () { var e = q().filters.equipment_filters; return e && e.filters.rune_sockets ? e.filters.rune_sockets : {} }
            w = EE2.view()
            if (!w.sockets || w.sockets.min !== 2 || w.sockets.max !== null || rs().min !== 2) failed.push("sockets: the chosen two are not asked for")
            if (w.sockets.most !== 3) failed.push("sockets: a bow can have up to three, got " + w.sockets.most)
            if (w.filters.some(function (f) { return f.key === "augmentSockets" })) failed.push("sockets: still among the chips")
            w = EE2.setSockets(3, "keep")
            if (rs().min !== 3 || w.sockets.min !== 3) failed.push("sockets: three or more")
            w = EE2.setSockets("keep", 4)
            if (rs().min !== 3 || rs().max !== 4 || w.sockets.max !== 4) failed.push("sockets: at most four")
            w = EE2.setSockets(5, "keep")
            if (rs().min !== 5 || rs().max !== 5) failed.push("sockets: a lowest count above the highest lifts it")
            w = EE2.setSockets(null, 2)
            if (rs().min !== undefined || rs().max !== 2 || w.sockets.min !== null) failed.push("sockets: only a highest count")
            w = EE2.setSockets(null, null)
            if (rs().min !== undefined || rs().max !== undefined) failed.push("sockets: any")
            w = EE2.setSockets(1, "keep")
            // Base values on a search from nothing (MN, 2026-12-28).
            var bv = function () { var e = q().filters.equipment_filters; return e ? e.filters : {} }
            if (!w.baseValues || w.baseValues.map(function (f) { return f.key }).join() !== "dps,pdps,edps") failed.push("base values: a bow's fields " + JSON.stringify(w.baseValues))
            w = EE2.setBaseValue("pdps", 300, "keep")
            if (!bv().pdps || bv().pdps.min !== 300 || bv().pdps.max !== undefined) failed.push("base values: physical dps from 300")
            w = EE2.setBaseValue("pdps", "keep", 500)
            if (bv().pdps.min !== 300 || bv().pdps.max !== 500 || w.baseValues[1].max !== 500) failed.push("base values: up to 500")
            w = EE2.setBaseValue("es", 100, null)
            if (bv().es) failed.push("base values: a bow has no energy shield field")
            w = EE2.setBaseValue("pdps", null, null)
            if (bv().pdps) failed.push("base values: cleared")
            if (rs().min !== 1) failed.push("sockets: one or more")
        }).then(function () {
            // Sanctified items (MN, 2026-12-24): left out of the search unless
            // the checked item is one; a Sanctified one says so.
            return EE2.check(items.RareItem, "Standard")
        }).then(function (v) {
            var m = function () { var f = JSON.parse(decodeURIComponent(EE2.tradeLink().split("?q=")[1])).query.filters; return f.misc_filters ? f.misc_filters.filters.sanctified : undefined }
            var f = v.filters.filter(function (x) { return x.key === "sanctified" })[0]
            if (v.sanctified || !f || f.disabled || !m() || m().option !== "false") failed.push("sanctified: not left out of a Rare's search")
            var w = EE2.setFilter("sanctified", true)
            if (m() !== undefined || !w.filters.filter(function (x) { return x.key === "sanctified" })[0].disabled) failed.push("sanctified: switching it off")
            EE2.setFilter("sanctified", false)
            if (!m()) failed.push("sanctified: switching it on again")
            return EE2.check(items.RareItem.replace(/\n*$/, "\n--------\nSanctified\n"), "Standard")
        }).then(function (v) {
            var m = JSON.parse(decodeURIComponent(EE2.tradeLink().split("?q=")[1])).query.filters
            var f = v.filters.filter(function (x) { return x.key === "sanctified" })[0]
            log("sanctified item: " + v.sanctified + " · chip " + (f ? (f.disabled ? "off" : "on") : "none"))
            if (!v.sanctified || !f || !f.disabled || (m.misc_filters && m.misc_filters.filters.sanctified)) failed.push("sanctified: a Sanctified item")
            return EE2.check(items.UniqueItem, "Standard")
        }).then(function (v) {
            if (v.filters.some(function (x) { return x.key === "sanctified" })) failed.push("sanctified: offered for a unique")
        }).then(function () {
            // Wanted mods added to a scanned item: must-haves and "at least N of these".
            return EE2.check(items.RareItem, "Standard")
        }).then(function (v) {
            var before = v.stats.length
            var w = EE2.addStat({ hash: 3299347043, text: "# to maximum Life", min: 80, max: null, any: false, side: "prefix" })
            w = EE2.addStat({ hash: 3299347043, text: "# to maximum Life", min: 90, max: null, any: false, side: "prefix" })
            if (w.stats.length !== before + 1) failed.push("wanted: the same mod added twice")
            w = EE2.addStat({ hash: 1050105434, text: "# to maximum Mana", min: 50, max: null, any: true, side: "prefix" })
            w = EE2.addStat({ hash: 3372524247, text: "#% to Fire Resistance", min: 30, max: null, any: true, side: "suffix" })
            w = EE2.addStat({ hash: 4220027924, text: "#% to Cold Resistance", min: 30, max: null, any: true, side: "suffix" })
            w = EE2.setAnyMin(2)
            var life = w.stats[before]
            log("wanted: " + w.stats.slice(before).map(function (x) { return x.group + " " + x.text + " min " + x.min }).join("; ") + " · at least " + w.anyMin + " of " + w.anyCount)
            if (!life.added || life.group !== "wanted" || life.min !== 80 || w.anyMin !== 2 || w.anyCount !== 3) failed.push("wanted: view")
            var q = JSON.parse(decodeURIComponent(EE2.tradeLink().split("?q=")[1])).query
            var and = q.stats.filter(function (g) { return g.type === "and" })[0], count = q.stats.filter(function (g) { return g.type === "count" && g.value && g.value.min === 2 })[0]
            log("wanted query: " + JSON.stringify(q.stats.filter(function (g) { return g.type === "count" })))
            if (!and.filters.some(function (f) { return f.id === "explicit.stat_3299347043" && f.value.min === 80 })) failed.push("wanted: the must-have is not in the query")
            if (!count || count.filters.length !== 3 || and.filters.some(function (f) { return f.id === "explicit.stat_1050105434" })) failed.push("wanted: the count group")
            // Several choice groups, the item's own lines among them (MN,
            // 2026-12-30: "1 oder 2 von drei Mods ... mehrere solcher Gruppen").
            var ownAt = -1
            for (var oi = 0; oi < before; oi++) if (ownAt < 0 && w.stats[oi].group !== "properties" && w.stats[oi].group !== "totals" && w.stats[oi].min !== null) ownAt = oi
            var qs = function () { return JSON.parse(decodeURIComponent(EE2.tradeLink().split("?q=")[1])).query.stats }
            w = EE2.setGroup(ownAt, 2)
            w = EE2.setGroup(before, 2)
            var mine = function (g) { return g.type === "count" && !g.filters.some(function (f) { return /^pseudo\.pseudo_number_of/.test(f.id) }) }
            log("groups: other count groups " + JSON.stringify(qs().filter(function (g) { return g.type === "count" && !mine(g) })))
            var counts = qs().filter(mine)
            log("groups: " + JSON.stringify(counts.map(function (g) { return { min: g.value.min, ids: g.filters.map(function (f) { return f.id }) } })) + " · sets " + JSON.stringify(w.sets))
            if (w.stats[ownAt].set !== 2 || w.stats[ownAt].disabled || w.stats[before].set !== 2 || w.sets.length !== 2 || w.sets[1].n !== 2 || w.sets[1].count !== 2 || w.sets[1].min !== 1) failed.push("groups: the view of two groups " + JSON.stringify(w.sets))
            var gB = counts.filter(function (g) { return g.filters.some(function (f) { return f.id === "explicit.stat_3299347043" }) })[0]
            if (counts.length !== 2 || !gB || gB.filters.length !== 2 || gB.value.min !== 1) failed.push("groups: the second count group")
            if (qs().filter(function (g) { return g.type === "and" })[0].filters.some(function (f) { return !f.disabled && gB.filters.some(function (x) { return x.id === f.id }) })) failed.push("groups: a group's line stayed among the must-haves")
            w = EE2.setGroupMin(2, 2)
            if (qs().filter(function (g) { return mine(g) && g.value.min === 2 }).length !== 2) failed.push("groups: both of group B")
            w = EE2.setGroup(ownAt, 0)
            w = EE2.setGroup(before, 0)
            if (w.sets.length !== 1 || qs().filter(mine).length !== 1 || w.stats[before].group !== "wanted") failed.push("groups: back to the must-haves")
            w = EE2.setAny(before + 1, false)
            w = EE2.removeStat(before)
            if (w.stats.length !== before + 3 || w.anyCount !== 2 || w.stats[before].group !== "wanted") failed.push("wanted: move and remove")
            if (EE2.removeStat(0).stats.length !== before + 3) failed.push("wanted: an item's own line was removed")
        }).then(function () {
            // ---- What an item is worth.
            var E = EE2.estimate
            var ask = function (id, div, currency, hours, instant) { return { id: id, seller: id, div: div, currency: currency, hours: hours, instant: !!instant } }
            var six = [ask("lure", 0.001, "chance", 1), ask("a", 0.08, "exalted", 5), ask("b", 0.082, "exalted", 100), ask("c", 0.085, "exalted", 90), ask("d", 0.09, "exalted", 90), ask("e", 0.12, "exalted", 90), ask("f", 0.2, "exalted", 90)]
            var s = E.sellers(six)
            if (s.bait.join() !== "lure" || s.asks.length !== 6) failed.push("estimate: the lure was counted " + JSON.stringify(s.bait))
            if (E.middle(s.asks, 5) !== 0.085) failed.push("estimate: middle of the five cheapest " + E.middle(s.asks, 5))
            // Far too cheap in a main currency: bait, unless an instant buyout stood for an hour.
            var low = [ask("x", 0.01, "exalted", 0.1), ask("a", 1, "divine", 5), ask("b", 1.1, "divine", 5), ask("c", 1.2, "divine", 5)]
            if (E.sellers(low).bait.join() !== "x") failed.push("estimate: a typo's price was counted")
            low[0] = ask("x", 0.01, "exalted", 3, true)
            if (E.sellers(low).bait.length !== 0) failed.push("estimate: a standing buyout was called bait")
            // One seller's ten copies are one ask.
            if (E.sellers([ask("a", 1, "divine", 1), { id: "z", seller: "a", div: 2, currency: "divine", hours: 1, instant: false }]).asks.length !== 1) failed.push("estimate: a seller counted twice")
            var q = E.ask(six, s.asks, 0.085)
            if (q.quick !== 0.08 || !q.recent || q.patient !== 0.12) failed.push("estimate: ask " + JSON.stringify(q))
            if (!E.inChaos([ask("a", 1, "chaos"), ask("b", 1, "chaos"), ask("c", 1, "divine")]) || E.inChaos([ask("a", 1, "chaos"), ask("b", 1, "chaos")])) failed.push("estimate: chaos")
            if (E.lowered(100, 0.85, false) !== 85 || E.lowered(4, 0.85, false) !== 4 || E.lowered(-20, 0.85, false) !== -23 || E.lowered(1.5, 0.8, true) !== 1.2 || E.lowered(100, 0.85, false, true) !== 115) failed.push("estimate: lowered")
            return EE2.check(items.HighDamageRareItem, "Standard")
        }).then(function (v) {
            log("weapon: " + JSON.stringify(v.weapon))
            if (!v.weapon || !(v.weapon.total > 0) || v.weapon.total20 < v.weapon.total) failed.push("weapon values")
            // Nobody sells all its lines; five sell the two strongest.
            for (var i = 0; i < v.stats.length; i++) if (!v.stats[i].hidden) EE2.setStat(i, false)
            var asked = []
            market = {
                search: function (query) {
                    var n = query.stats.reduce(function (t, g) { return t + (g.disabled || g.type === "not" ? 0 : g.filters.filter(function (f) { return !f.disabled }).length) }, 0)
                    var eq = query.filters && query.filters.equipment_filters ? Object.keys(query.filters.equipment_filters.filters).length : 0
                    asked.push(n + "+" + eq)
                    var hit = n + eq <= 2
                    return { id: "m" + asked.length, total: hit ? 5 : 0, result: hit ? ["m1", "m2", "m3", "m4", "m5"] : [] }
                },
                item: function (id) { var k = Number(id.slice(1)); return listing(id, 10 * k, "chaos", "S" + k) },
            }
            return new Promise(function (res) { host.timer(4000, res) }).then(function () { return EE2.search(function () { }) }).then(function (r) {
                var w = r.value
                log("estimate: asked " + asked.join(" ") + " · " + JSON.stringify(w))
                if (r.error || !w || !w.least || w.exact || !w.similar || w.similar.n !== 4 || w.steps[0].sellers !== 0 || w.steps[w.steps.length - 1].sellers !== 4) failed.push("estimate: the wider search")
                // All sellers ask chaos: so does the estimate (the middle of 20 to 50; 10 is bait).
                if (!w.similar || w.similar.price.currency !== "chaos" || Math.abs(w.similar.price.amount - 30 * 0.98) > 0.01) failed.push("estimate: in chaos " + JSON.stringify(w.similar))
                if (w.lines.length !== 2) failed.push("estimate: the kept lines")
                // The similar items are listed as the direct ones are, bait marked.
                var sim = r.similar
                log("similar: " + JSON.stringify(sim && { text: sim.text, lines: sim.lines, n: sim.listed.length, bait: sim.listed.filter(function (l) { return l.bait }).length }))
                if (!sim || sim.listed.length !== 5 || sim.lines.length !== 2 || !sim.text || !sim.listed[0].item || sim.listed[0].amount !== 10 || !sim.listed[0].bait || sim.listed[1].bait) failed.push("estimate: the similar items listed")
                // The person's ticks and minimums are left as they were.
                var after = EE2.view()
                if (after.stats.some(function (x, k) { return !x.hidden && x.disabled })) failed.push("estimate: the wider search changed the ticks")
                var from = after.lower
                var then = EE2.lowerAll()
                if (!from.length || !from.every(function (l) { return then.stats[l.index].min === l.to || then.stats[l.index].max === l.to })) failed.push("15% lower")
                log("lower: " + from.map(function (l) { return l.text + " " + l.from + " > " + l.to }).join("; "))
            })
        }).then(function () { return EE2.check(items.UniqueItem, "Hardcore") }).then(function (v) {
            log("rolls: " + JSON.stringify(v.rolls))
            if (!v.rolls || v.rolls.lines.length !== 2 || v.rolls.lines[1].pct !== 60 || v.rolls.lines[0].pct !== 30 || v.rolls.pct !== 45) failed.push("unique rolls")
            for (var i = 0; i < v.stats.length; i++) if (v.stats[i].text.indexOf("Lightning Resistance") > 0 && !v.stats[i].hidden) EE2.setStat(i, false)
            market = {
                search: function (query) {
                    var on = query.stats.some(function (g) { return !g.disabled && g.filters.some(function (f) { return !f.disabled }) })
                    return on ? { id: "u1", total: 3, result: ["m4", "m5", "m6"] } : { id: "u2", total: 6, result: ["m1", "m2", "m3", "m4", "m5", "m6"] }
                },
                item: function (id) { var k = Number(id.slice(1)); return listing(id, 10 * k, "exalted", "S" + k) },
            }
            return new Promise(function (res) { host.timer(4000, res) }).then(function () { return EE2.search(function () { }) })
        }).then(function (r) {
            var w = r.value
            log("unique estimate: " + JSON.stringify(w))
            market = null
            if (!w || w.least || !w.exact || w.exact.price.amount !== 50 || !w.any || w.any.price.amount !== 40 || w.similar) failed.push("unique estimate")
            // Every copy was searched too: its listings show.
            if (!r.similar || r.similar.listed.length !== 6 || r.similar.lines.length !== 0) failed.push("unique: every copy listed")
        }).then(function () {
            log("requests: " + answers.map(function (u) { return u.replace(/\?.*/, "").replace("https://www.pathofexile.com", "") }).join(" "))
            if (failed.length) log("FAILED: " + failed.join(" | "))
            done(failed.length === 0)
        }).catch(function (e) { log("ERROR " + e + (e && e.stack ? "\n" + e.stack : "")); done(false) })
    }
    next()
}

if (typeof module !== "undefined" && typeof require !== "undefined" && require.main === module) {
    var fs = require("fs"), path = require("path")
    var repo = path.resolve(__dirname, "../../..")
    var src = fs.readFileSync(path.join(repo, "qml/poe2/ee2kit.js"), "utf8").replace(/^\.pragma library/, "")
    var EE2 = new Function(src + "\nreturn EE2;")()
    var timers = {}, nextId = 1
    var host = {
        request: null,
        timer: function (ms, cb) { var id = nextId++; timers[id] = setTimeout(function () { delete timers[id]; cb() }, ms); return id },
        cancel: function (id) { clearTimeout(timers[id]); delete timers[id] },
        readData: function (p) { return fs.readFileSync(path.join(repo, "data/poe2", p), "utf8") },
        log: function (t) { console.log(t) },
    }
    EE2.setup(host)
    var items = JSON.parse(fs.readFileSync(path.join(__dirname, "items.json"), "utf8"))
    run(EE2, host, items, console.log, function (ok) { process.exit(ok ? 0 : 1) })
}
if (typeof module !== "undefined") module.exports = { run: run }
