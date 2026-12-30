-- GEAR MATH (MN, 2026-12-27): what the game counts on the worn gear but does
-- not show. Each mod's tags, the Affinities of a jewel ("Grants Greater
-- Glacial Affinity": a bonus per equipped item with a mod of one tag), other
-- counts of items, and what each catalyst does to a ring, an amulet or a
-- jewel. Path of Building computes the numbers; this file fills in the tags
-- PoB leaves empty and lays the counts out. Loaded after pob_judge.lua.

local E = gc_gear
gc_gear = nil
local commands, num, plain, deltas = E.commands, E.num, E.plain, E.deltas

local ItemClass = common.classes.Item

-- Which tag each catalyst quality raises (PoB's Classes/Item.lua, in the
-- order of its `catalyst` numbers). Jewels take the "Refined" ones.
local CATALYSTS = {
	{ name = "Flesh", kind = "Life", tags = { "life" } },
	{ name = "Neural", kind = "Mana", tags = { "mana" } },
	{ name = "Carapace", kind = "Defence", tags = { "defences", "armour", "evasion", "energy_shield" } },
	{ name = "Uul-Netol's", kind = "Physical", tags = { "physical" } },
	{ name = "Xoph's", kind = "Fire", tags = { "fire" } },
	{ name = "Tul's", kind = "Cold", tags = { "cold" } },
	{ name = "Esh's", kind = "Lightning", tags = { "lightning" } },
	{ name = "Chayula's", kind = "Chaos", tags = { "chaos" } },
	{ name = "Reaver", kind = "Attack", tags = { "attack" } },
	{ name = "Sibilant", kind = "Caster", tags = { "caster" } },
	{ name = "Skittering", kind = "Speed", tags = { "speed" } },
	{ name = "Adaptive", kind = "Attribute", tags = { "attribute" } },
	{ name = "Necrotic", kind = "Minion", tags = { "minion" } },
}

local function setOf(list)
	local set = { }
	for _, v in ipairs(list or { }) do set[v] = true end
	return set
end

-- A tag as the game writes it: "energy_shield" → "Energy Shield".
local function tagName(tag)
	return (tostring(tag):gsub("_", " "):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end))
end

-- A line with every number and range as "#", for finding its mod.
local function shape(line)
	return (tostring(line):lower():gsub("%s*\n%s*", " ")
		:gsub("%(%-?[%d%.]+%-%-?[%d%.]+%)", "#"):gsub("%d+%.?%d*", "#"):gsub("^%+", ""):gsub("%s+", " "))
end

-- The mods' lines by shape: data.itemMods (items, uniques, corrupted,
-- Blood, desecrated ...) and the jewels'. Built once, when first asked.
local index
local function modIndex()
	if index then return index end
	index = { }
	local function addAll(list, from)
		for id, mod in pairs(list or { }) do
			if type(mod) == "table" and type(mod.modTags) == "table" then
				local tags = { }
				for _, t in ipairs(mod.modTags) do
					-- "conquerors_ezomyte_mod", "unveiled_mod" ...: where a mod comes from, no tag the game counts.
					if not t:match("_mod$") then tags[#tags + 1] = t end
				end
				local count = 0
				for i = 1, 4 do
					if type(mod[i]) == "string" and mod[i] ~= "" then count = count + 1 end
				end
				for i = 1, 4 do
					local line = mod[i]
					if type(line) == "string" and line ~= "" then
						local key = shape(line)
						local at = index[key]
						if not at then at = { }; index[key] = at end
						at[#at + 1] = { id = id, tags = tags, single = count == 1, from = from, mod = mod }
					end
				end
			end
		end
	end
	for name, list in pairs(data.itemMods or { }) do addAll(list, name) end
	addAll(data.modJewel, "Jewel")
	return index
end

-- The tags all candidates share (a line that more than one mod writes);
-- those that can roll on the item's base come first.
local function tagsFor(item, line)
	local found = modIndex()[shape(line)]
	if not found then return nil end
	local mine = { }
	if item and item.affixes then
		for _, c in ipairs(found) do
			if item.affixes[c.id] then mine[#mine + 1] = c end
		end
	end
	-- A mod written without tags (some essences and corruptions) says
	-- nothing against those that have them.
	-- A hybrid mod (two lines) carries the tags of its other line too: a
	-- mod of this line alone goes first.
	local function tagged(list)
		local some, single = { }, { }
		for _, c in ipairs(list) do
			if #c.tags > 0 then
				some[#some + 1] = c
				if c.single then single[#single + 1] = c end
			end
		end
		return #single > 0 and single or some
	end
	-- A unique's mod is no candidate on a rare or magic item when a mod of
	-- its own kind writes the line: an Alloy's "Gain #% of Elemental Damage
	-- as Extra Cold Damage" has no tags in the game's data, and borrowing the
	-- unique's Cold made it count for an Affinity it does not count for
	-- (MN, 2026-12-30: "8 of 7" was 7).
	if item and item.rarity ~= "UNIQUE" and item.rarity ~= "RELIC" then
		local own = { }
		for _, c in ipairs(found) do
			if c.from ~= "Exclusive" then own[#own + 1] = c end
		end
		if #own > 0 then found = own end
	end
	local from = tagged(mine)
	if #from == 0 then from = tagged(found) end
	if #from == 0 then return { } end
	local shared
	for _, c in ipairs(from) do
		if not shared then
			shared = setOf(c.tags)
		else
			local here = setOf(c.tags)
			for t in pairs(shared) do
				if not here[t] then shared[t] = nil end
			end
		end
	end
	local out = { }
	for _, t in ipairs(from[1].tags) do
		if shared[t] then out[#out + 1] = t end
	end
	return out
end

-- Fills the tags of an item's lines that came without them (a copy without
-- Alt, a build from a code): PoB counts Affinities by them. `gcTags` marks
-- them so they are not written into the build (on reading it back PoB would
-- raise a catalyst's lines a second time) and found again when it is read.
local function fill(item)
	local implicitTypes = item.base and item.base.implicitModTypes
	for kind, list in pairs({ implicit = item.implicitModLines, explicit = item.explicitModLines }) do
		for i, modLine in ipairs(list or { }) do
			if (not modLine.modTags or #modLine.modTags == 0) and modLine.line then
				local tags = kind == "implicit" and implicitTypes and implicitTypes[i] and #implicitTypes[i] > 0 and implicitTypes[i]
					or tagsFor(item, (modLine.line:gsub("\n.*", "")))
				if tags then
					modLine.modTags = { }
					for _, t in ipairs(tags) do modLine.modTags[#modLine.modTags + 1] = t end
					modLine.gcTags = true
				end
			end
		end
	end
end

local parseRaw, buildRaw = ItemClass.ParseRaw, ItemClass.BuildRaw
function ItemClass:ParseRaw(...)
	local r = parseRaw(self, ...)
	if E.loaded() then pcall(fill, self) end
	return r
end
function ItemClass:BuildRaw(...)
	local kept = { }
	for _, list in ipairs({ self.implicitModLines or { }, self.explicitModLines or { } }) do
		for _, modLine in ipairs(list) do
			if modLine.gcTags then
				kept[modLine] = modLine.modTags
				modLine.modTags = { }
			end
		end
	end
	local ok, raw = pcall(buildRaw, self, ...)
	for modLine, tags in pairs(kept) do modLine.modTags = tags end
	if not ok then error(raw, 0) end
	return raw
end

-- Fills every item of the open build (after it is read: the build's own
-- items were parsed before `loaded` was set) and computes it again.
local function fillBuild()
	local build = E.build()
	if not build or not build.itemsTab then return end
	for _, item in pairs(build.itemsTab.items) do pcall(fill, item) end
	build.buildFlag = true
end
E.afterLoad = fillBuild

local function lineValue(modLine)
	local line = modLine.line or ""
	if modLine.range or (modLine.valueScalar and modLine.valueScalar ~= 1) then
		local ok, v = pcall(itemLib.applyRange, line, modLine.range or 1, modLine.valueScalar)
		if ok and v then line = v end
	end
	return plain(line)
end

-- An item's lines with their tags: from the game's copy, from PoB's data,
-- or not known.
local function tagged(item)
	local lines = { }
	local function add(list, kind)
		for _, m in ipairs(list or { }) do
			local text = lineValue(m)
			if text ~= "" and not itemLib.isZeroValueLine(text) then
				local tags = { }
				for _, t in ipairs(m.modTags or { }) do tags[#tags + 1] = t end
				local from = (#tags == 0 and not m.gcTags) and "none" or (m.gcTags and "data" or "item")
				lines[#lines + 1] = { text = text, kind = kind, tags = tags, from = from,
					counted = (kind == "implicit" or kind == "explicit") and (item:CheckModLineVariant(m) and true or false) or false,
					modLine = m }
			end
		end
	end
	add(item.enchantModLines, "enchant")
	add(item.runeModLines, "rune")
	add(item.implicitModLines, "implicit")
	add(item.explicitModLines, "explicit")
	return lines
end

local function itemName(item)
	local t = item.title or ""
	if t == "" then t = item.name or item.baseName or "" end
	return plain(t)
end

local function itemTags(lines)
	local set, unknown = { }, false
	for _, l in ipairs(lines) do
		if l.counted then
			for _, t in ipairs(l.tags) do set[t] = set[t] or l.text end
			-- A granted skill is no modifier with tags.
			if l.from == "none" and not l.text:match("^Grants Skill:") then unknown = true end
		end
	end
	return set, unknown
end

local SKIP = { Jewel = true, Flask = true, Charm = true }

-- The worn pieces PoB counts as equipped (the held weapon set), and the
-- ones of the other weapon sets.
local function worn()
	local build = E.build()
	local tab = build.itemsTab
	local held, other, jewels = { }, { }, { }
	for _, slot in ipairs(tab.orderedSlots) do
		local item = slot.selItemId and slot.selItemId ~= 0 and tab.items[slot.selItemId] or nil
		if item then
			local entry = { slot = slot.slotName, label = E.slotLabel(slot), item = item, lines = tagged(item) }
			entry.tags, entry.unknown = itemTags(entry.lines)
			if slot.nodeId then
				if build.spec.allocNodes[slot.nodeId] then jewels[#jewels + 1] = entry end
			elseif not SKIP[item.type] then
				if E.slotShown(slot) then held[#held + 1] = entry else other[#other + 1] = entry end
			end
		end
	end
	return held, other, jewels
end

-- Each line's tier and roll range (below, once the catalyst parts are known).
local tierInfo, whyNoTier

local function linesOut(lines, item)
	local info = item and tierInfo(item) or { }
	local out = { }
	for _, l in ipairs(lines) do
		local tags = { }
		for _, t in ipairs(l.tags) do tags[#tags + 1] = tagName(t) end
		local o = { text = l.text, kind = l.kind, tags = tags, from = l.from }
		local t = info[l.modLine]
		if t then o.tier, o.tiers, o.range, o.mod, o.affix, o.modName, o.noTier, o.note = t.tier, t.tiers, t.range, t.mod, t.affix, t.modName, t.noTier, t.note end
		out[#out + 1] = o
	end
	return out
end

local function pieceOut(e)
	return {
		slot = e.slot, label = e.label, name = itemName(e.item), base = plain(e.item.baseName or ""),
		rarity = (e.item.rarity or "normal"):lower():gsub("relic", "unique"), type = e.item.type or "",
		corrupted = e.item.corrupted and true or nil, lines = linesOut(e.lines, e.item), unknown = e.unknown or nil,
	}
end

-- Whether PoB turns an Affinity's step into numbers.
local function stepCounted(line)
	if line == "" then return false end
	local ok, mods, extra = pcall(modLib.parseMod, line)
	return ok and mods ~= nil and not extra
end

local function affinitiesOf(jewels)
	local found = { }
	for _, j in ipairs(jewels) do
		for _, l in ipairs(j.lines) do
			local name = l.text:match("^Grants (.+ Affinity)$")
			local aff = name and data.affinities and data.affinities[name:lower()]
			if aff then
				found[#found + 1] = { name = name, jewel = itemName(j.item), slot = j.slot, data = aff }
			end
		end
	end
	return found
end

-- What PoB counted while computing the build (the true number), and what
-- this file counted, piece by piece.
local function pobCount(var)
	local build = E.build()
	local env = build.calcsTab and build.calcsTab.mainEnv
	local m = env and env.itemModDB and env.itemModDB.multipliers
	return m and m[var]
end

local function affinityOut(a, held, other)
	local tag = a.data.tag
	local steps, count, by, without, unknown, otherSet = { }, 0, { }, { }, { }, { }
	for _, e in ipairs(held) do
		if e.tags[tag] then
			count = count + 1
			local lines = { }
			for _, l in ipairs(e.lines) do
				if l.counted then
					for _, t in ipairs(l.tags) do if t == tag then lines[#lines + 1] = l.text; break end end
				end
			end
			by[#by + 1] = { slot = e.slot, label = e.label, name = itemName(e.item), line = e.tags[tag], lines = lines }
		elseif e.unknown then
			unknown[#unknown + 1] = { slot = e.slot, label = e.label, name = itemName(e.item) }
		else
			without[#without + 1] = { slot = e.slot, label = e.label, name = itemName(e.item) }
		end
	end
	for _, e in ipairs(other) do
		if e.tags[tag] then otherSet[#otherSet + 1] = { slot = e.slot, label = e.label, name = itemName(e.item), line = e.tags[tag] } end
	end
	local pob = pobCount("AffinityItem" .. tag)
	if pob then count = math.floor(num(pob) + 0.5) end
	for i, line in ipairs(a.data) do
		steps[#steps + 1] = { n = i, text = line, active = i <= count, counted = stepCounted(line) }
	end
	local need = #a.data
	-- A piece that counts: taking it off loses a step unless there are more than needed.
	for _, b in ipairs(by) do b.loses = count <= need end
	return {
		name = a.name, jewel = a.jewel, slot = a.slot, tag = tagName(tag), steps = steps, count = count, need = need,
		spare = math.max(0, count - need), by = by, without = without, unknown = unknown, other = otherSet,
	}
end

-- Every tag on the worn gear (held weapon set), with the pieces that carry
-- it and on which lines: the Affinities' tags first, then the most worn.
local function tagTable(held, affs)
	local byTag, order = { }, { }
	for _, e in ipairs(held) do
		for _, l in ipairs(e.lines) do
			if l.counted then
				for _, t in ipairs(l.tags) do
					local row = byTag[t]
					if not row then row = { key = t, tag = tagName(t), pieces = { }, at = { } }; byTag[t] = row; order[#order + 1] = row end
					local p = row.at[e.slot]
					if not p then p = { slot = e.slot, label = e.label, name = itemName(e.item), lines = { } }; row.at[e.slot] = p; row.pieces[#row.pieces + 1] = p end
					p.lines[#p.lines + 1] = l.text
				end
			end
		end
	end
	local affOf = { }
	for _, a in ipairs(affs or { }) do affOf[a.data.tag] = affOf[a.data.tag] or a end
	for _, row in ipairs(order) do
		row.at = nil
		row.count = #row.pieces
		local a = affOf[row.key]
		if a then row.affinity, row.need = a.name, #a.data end
	end
	table.sort(order, function(x, y)
		if (x.affinity ~= nil) ~= (y.affinity ~= nil) then return x.affinity ~= nil end
		if x.count ~= y.count then return x.count > y.count end
		return x.tag < y.tag
	end)
	local slots = { }
	for _, e in ipairs(held) do slots[#slots + 1] = { slot = e.slot, label = e.label, name = itemName(e.item) } end
	return { slots = slots, tags = order }
end

-- Other counts of equipped items that the build's own lines use.
local COUNTS = {
	CorruptedItem = { "corrupted items", function(e) return e.item.corrupted end },
	NonCorruptedItem = { "items that are not corrupted", function(e) return not e.item.corrupted end },
	UniqueItem = { "unique items", function(e) return e.item.rarity == "UNIQUE" or e.item.rarity == "RELIC" end },
	RareItem = { "rare items", function(e) return e.item.rarity == "RARE" end },
	MagicItem = { "magic items", function(e) return e.item.rarity == "MAGIC" end },
	NormalItem = { "normal items", function(e) return e.item.rarity == "NORMAL" end },
}
for _, res in ipairs({ "Fire", "Cold", "Lightning", "Chaos" }) do
	local tag = res:lower() .. "_resistance"
	COUNTS[res .. "ResistModItem"] = { "items with a " .. res .. " Resistance modifier", function(e) return e.tags[tag] end }
end

local function countsOut(held)
	local build = E.build()
	local env = build.calcsTab and build.calcsTab.mainEnv
	if not env then return { } end
	local used = { }
	for _, db in ipairs({ env.modDB, env.itemModDB }) do
		for _, list in pairs(db and db.mods or { }) do
			for _, mod in ipairs(list) do
				for _, t in ipairs(mod) do
					if type(t) == "table" and (t.type == "Multiplier" or t.type == "MultiplierThreshold") and COUNTS[t.var or ""] then
						used[t.var] = used[t.var] or { }
						local src = tostring(mod.source or "")
						used[t.var][src] = true
					end
				end
			end
		end
	end
	local out = { }
	for var, sources in pairs(used) do
		local items = { }
		for _, e in ipairs(held) do
			if COUNTS[var][2](e) then items[#items + 1] = { slot = e.slot, label = e.label, name = itemName(e.item) } end
		end
		local from = { }
		for s in pairs(sources) do
			local name = s:match("^Item:%d+:(.+)$") or s:match("^Tree:%d+$") and "a passive point" or s
			from[#from + 1] = name
		end
		table.sort(from)
		out[#out + 1] = { what = COUNTS[var][1], count = math.floor(num(pobCount(var) or #items) + 0.5), items = items, from = from }
	end
	table.sort(out, function(x, y) return x.what < y.what end)
	return out
end

-- What a catalyst does --------------------------------------------------

local function maxQuality(item, lines)
	local q = 20
	for _, l in ipairs(lines) do
		local add = l.text:match("^%+(%d+)%% to Maximum Quality")
		if add then q = q + tonumber(add) end
	end
	return q
end

local function raisedBy(tags, c)
	local set = setOf(tags)
	for _, t in ipairs(CATALYSTS[c].tags) do
		if set[t] then return true end
	end
	return false
end

-- A raised line at its own value: each number PoB would scale, divided
-- and rounded to the nearest (31% Cold Resistance at 20% quality was 26).
local function unscaled(line, factor)
	local ok, floor = pcall(itemLib.applyRange, line, 1, factor)
	if not ok or not floor then return nil end
	local mine = { }
	for n in line:gmatch("%d+%.?%d*") do mine[#mine + 1] = n end
	local i = 0
	return (floor:gsub("%d+%.?%d*", function(n)
		i = i + 1
		local was = mine[i]
		if not was or tonumber(was) == tonumber(n) then return n end
		local v = tonumber(was) * factor
		return was:find("%.") and string.format("%.2f", v):gsub("0+$", ""):gsub("%.$", "") or tostring(math.floor(v + 0.5))
	end))
end

-- The item as it would be with catalyst `c` at `quality` (nil: none): PoB
-- reads it again with every line at its own value and the new quality.
local function withCatalyst(item, c, quality)
	local cur, curQ = item.catalyst, num(item.catalystQuality)
	local saved = { }
	for _, list in ipairs({ item.implicitModLines or { }, item.explicitModLines or { } }) do
		for _, m in ipairs(list) do
			saved[#saved + 1] = { m = m, line = m.line, range = m.range, tags = m.modTags, gc = m.gcTags }
			-- A line the game raised (its text has the raised value: PoB did
			-- not know its tags when reading it) goes back to its own value.
			if m.gcTags and (m.valueScalar or 1) == 1 and cur and curQ > 0 and raisedBy(m.modTags, cur) then
				local v = unscaled(lineValue(m), 100 / (100 + curQ))
				if v then m.line, m.range = v, nil end
			end
			m.gcTags = nil
		end
	end
	item.catalyst, item.catalystQuality = c, c and quality or nil
	local ok, raw = pcall(buildRaw, item)
	item.catalyst, item.catalystQuality = cur, cur and curQ or nil
	for _, s in ipairs(saved) do s.m.line, s.m.range, s.m.modTags, s.m.gcTags = s.line, s.range, s.tags, s.gc end
	if not ok then return nil end
	local made
	ok = pcall(function() made = new("Item"):Item(raw) end)
	return ok and made or nil
end

-- Tiers and roll ranges ------------------------------------------------

-- A mod pool's lines by shape (built once for each pool).
local poolIndexes = { }
local function poolIndex(pool)
	local at = poolIndexes[pool]
	if at then return at end
	at = { }
	for id, mod in pairs(pool) do
		if type(mod) == "table" and mod.type and mod.group then
			for i = 1, 6 do
				local line = mod[i]
				if type(line) == "string" and line ~= "" then
					local key = shape(line)
					at[key] = at[key] or { }
					table.insert(at[key], { id = id, mod = mod, n = i })
				end
			end
		end
	end
	poolIndexes[pool] = at
	return at
end

-- A line's numbers in order, each as { low, high }: "(26-30)" a range, a
-- plain number both ends the same. Signs do not count (the words do).
local RANGE = "%((%-?[%d%.]+)%-(%-?[%d%.]+)%)"
local function slotsOf(line)
	local out, pos = { }, 1
	while true do
		local s, e, a, b = line:find(RANGE, pos)
		local s2, e2, n = line:find("(%d+%.?%d*)", pos)
		if s and (not s2 or s <= s2) then
			local x, y = math.abs(tonumber(a) or 0), math.abs(tonumber(b) or 0)
			out[#out + 1] = { math.min(x, y), math.max(x, y) }
			pos = e + 1
		elseif s2 then
			local v = tonumber(n) or 0
			out[#out + 1] = { v, v }
			pos = e2 + 1
		else
			break
		end
	end
	return out
end

-- Whether every number of the item's line lies in the mod line's ranges.
local function fits(mine, theirs)
	if #mine ~= #theirs then return false end
	for i, m in ipairs(mine) do
		local t = theirs[i]
		if m[1] < t[1] - 1e-6 or m[2] > t[2] + 1e-6 then return false end
	end
	return true
end

-- "26–30" for each range of a mod line ("" when it has none).
local function rangeText(line)
	local parts = { }
	for _, r in ipairs(slotsOf(line)) do
		if r[2] > r[1] then
			local function f(v) return (v == math.floor(v)) and tostring(math.floor(v)) or tostring(v) end
			parts[#parts + 1] = f(r[1]) .. "\u{2013}" .. f(r[2])
		end
	end
	return table.concat(parts, ", ")
end

-- A line at its own value, before the quality's raise: what the mod rolled.
local function ownText(item, m)
	local line = (m.line or ""):gsub("\n.*", "")
	if line:find(RANGE) then
		if not m.range then return line end
		local ok, v = pcall(itemLib.applyRange, line, m.range, 1)
		return ok and v or line
	end
	local cur, q = item.catalyst, num(item.catalystQuality)
	if m.gcTags and cur and q > 0 and CATALYSTS[cur] and raisedBy(m.modTags, cur) then
		return unscaled(line, 100 / (100 + q)) or line
	end
	return line
end

-- A mod's tier on this base: 1 is the best one that can roll here.
local tierCache = { }
local function tierOf(item, pool, mod)
	if item:GetModSpawnWeight(mod) <= 0 then return nil end
	local key = tostring(pool) .. "|" .. (item.baseName or "") .. "|" .. mod.type .. "|" .. mod.group
	local levels = tierCache[key]
	if not levels then
		local seen = { }
		levels = { }
		for _, other in pairs(pool) do
			if type(other) == "table" and other.group == mod.group and other.type == mod.type and other.level
				and not seen[other.level] and item:GetModSpawnWeight(other) > 0 then
				seen[other.level] = true
				levels[#levels + 1] = other.level
			end
		end
		table.sort(levels, function(a, b) return a > b end)
		tierCache[key] = levels
	end
	for i, l in ipairs(levels) do
		if l == mod.level then return i, #levels end
	end
	return nil
end

-- Where a line without a tier comes from, said in a few words (MN,
-- 2026-12-27: "nicht jeder line hat eine T Stufe. Warum?"): every line
-- gets a tier or one of these.
local SOURCE = { Corruption = "corrupted", Desecrated = "desecrated", Bloodmarked = "Bloodmark", Runes = "rune",
	Exclusive = "special mod", Jewel = "jewel mod", Flask = "flask mod", Charm = "charm mod" }
whyNoTier = function(item, m, mine, index)
	local text = ownText(item, m)
	local r = rangeText((m.line or ""):gsub("\n.*", ""))
	local o = { range = r ~= "" and r or nil, noTier = true }
	if text:match("^Grants Skill:") then o.note = "granted skill"; return o end
	if text:match("^Grants .+ Affinity$") then o.note = "Affinity"; return o end
	-- Its words roll here, but the number is above every tier: the game
	-- added two mods into one line (a plain and a hybrid one).
	local here = index[shape(text)]
	if here and #here > 0 then
		local top = 0
		for _, c in ipairs(here) do
			for _, t in ipairs(slotsOf(c.mod[c.n])) do top = math.max(top, t[2]) end
		end
		local over = false
		for _, v in ipairs(mine) do if v[1] > top then over = true end end
		o.note = over and "above T1 (2 mods?)" or "outside every tier"
		return o
	end
	-- A mod of another kind: corrupted, desecrated, a Bloodmark ...
	local found = modIndex()[shape(text)]
	if found and #found > 0 then
		-- The same words in several lists: the most telling kind first.
		local from
		for _, name in ipairs({ "Bloodmarked", "Desecrated", "Corruption", "Runes", "Jewel", "Flask", "Charm", "Exclusive" }) do
			for _, c in ipairs(found) do if not from and c.from == name then from = SOURCE[name] end end
		end
		o.note = from or "no tier"
		return o
	end
	o.note = "unknown mod"
	return o
end

-- For each explicit line of a rare or magic item: the mod it most likely
-- is (by its words and its numbers), its tier and range; the lines of one
-- mod with several lines share `mod`. A unique's line shows its range.
-- The mods named in the build (PoB's Prefix/Suffix lines) are taken as
-- they are.
tierInfo = function(item)
	local out = { }
	local lines = item.explicitModLines or { }
	local rarity = item.rarity or ""
	if rarity == "UNIQUE" or rarity == "RELIC" or not item.affixes or not item.base then
		local unique = rarity == "UNIQUE" or rarity == "RELIC"
		for _, m in ipairs(lines) do
			local r = rangeText((m.line or ""):gsub("\n.*", ""))
			-- A unique's lines have no tiers, only their own ranges.
			out[m] = { range = r ~= "" and r or nil, noTier = true, note = unique and "unique" or "no tier" }
		end
		return out
	end
	local pool = item.affixes
	local index = poolIndex(pool)
	local own, cands = { }, { }
	for i, m in ipairs(lines) do
		own[i] = slotsOf(ownText(item, m))
		cands[i] = { }
		for _, c in ipairs(index[shape(ownText(item, m))] or { }) do
			if fits(own[i], slotsOf(c.mod[c.n])) then cands[i][#cands[i] + 1] = c end
		end
	end
	-- The mods the build names.
	local named = { }
	for _, list in ipairs({ item.prefixes or { }, item.suffixes or { } }) do
		for _, a in ipairs(list) do
			if a.modId and a.modId ~= "None" and pool[a.modId] then named[a.modId] = true end
		end
	end
	-- Where else a mod's other lines are: a mod of two lines counts only
	-- when both are there.
	local function partners(i, c)
		local found = { [c.n] = i }
		local count = 0
		for k = 1, 6 do if type(c.mod[k]) == "string" and c.mod[k] ~= "" then count = count + 1 end end
		if count < 2 then return found, true end
		for k = 1, count do
			if not found[k] then
				for j, list in ipairs(cands) do
					if j ~= i then
						for _, o in ipairs(list) do
							if o.id == c.id and o.n == k then found[k] = j end
						end
					end
				end
			end
		end
		for k = 1, count do if not found[k] then return found, false end end
		return found, true
	end
	local choice = { }
	local function score(i, c, whole, multi)
		local s = 0
		if not whole then return -1 end
		local rolls = item:GetModSpawnWeight(c.mod) > 0
		-- The build names its mods (from the site it came from), but a named
		-- mod that cannot roll here loses to one that can and fits the
		-- numbers too (MN's helmet: "Medved's" named, "Sacred" T4 fits).
		if named[c.id] then s = s + (rolls and 100 or 5) end
		if rolls then s = s + 10 end
		-- One that names this kind of base (rolled here once, or with weight 0 now).
		for _, k in ipairs(c.mod.weightKey or { }) do
			if k ~= "default" and item.base.tags and item.base.tags[k] then s = s + 1; break end
		end
		if not multi then s = s + 2 end
		return s
	end
	for i, list in ipairs(cands) do
		local best, bestScore, bestWith
		for _, c in ipairs(list) do
			local with, whole = partners(i, c)
			local multi = false
			for _ in pairs(with) do multi = multi or next(with, next(with)) ~= nil end
			local s = score(i, c, whole, multi)
			-- Equal scores: the same pick every time (the pool is a hash).
			if s >= 0 and (not best or s > bestScore or (s == bestScore and c.id < best.id)) then best, bestScore, bestWith = c, s, with end
		end
		if best then choice[i] = { c = best, with = bestWith } end
	end
	-- A mod group rolls once on an item: two lines that picked the same one
	-- (MN's ring: 18% and 16% Rarity, a suffix and a prefix) take the next
	-- best that is free.
	local taken = { }
	for i = 1, #lines do
		local ch = choice[i]
		if ch then
			local key = ch.c.mod.type .. "|" .. tostring(ch.c.mod.group)
			local own = ch.multi or i
			if taken[key] and taken[key] ~= own then
				local best, bestScore, bestWith
				for _, c in ipairs(cands[i]) do
					local k = c.mod.type .. "|" .. tostring(c.mod.group)
					if not taken[k] then
						local with, whole = partners(i, c)
						local sc = score(i, c, whole, false)
						if sc >= 0 and (not best or sc > bestScore or (sc == bestScore and c.id < best.id)) then best, bestScore, bestWith = c, sc, with end
					end
				end
				if best then
					choice[i] = { c = best, with = bestWith }
					key = best.mod.type .. "|" .. tostring(best.mod.group)
				end
			end
			taken[key] = taken[key] or (choice[i].multi or i)
		end
	end
	-- A line that only a mod of several lines can make: that mod it is,
	-- with its other lines (MN's staff: the Transcendent Alloy's two lines).
	for i, ch in pairs(choice) do
		if not ch.multi then
			local n = 0
			for _ in pairs(ch.with) do n = n + 1 end
			local single = false
			for _, c in ipairs(cands[i]) do
				local count = 0
				for k = 1, 6 do if type(c.mod[k]) == "string" and c.mod[k] ~= "" then count = count + 1 end end
				if count == 1 then single = true end
			end
			if n > 1 and not single then
				for k, j in pairs(ch.with) do
					choice[j] = { c = { id = ch.c.id, mod = ch.c.mod, n = k }, with = ch.with, multi = i }
				end
			end
		end
	end
	-- Too many prefixes or suffixes for a rare (3 each) or magic item (1
	-- each): two lines that a mod of two lines can make are that one mod.
	local limit = rarity == "MAGIC" and 1 or 3
	-- "Can have 1 additional Crafted Modifier": one more, either kind.
	for _, list in ipairs({ item.enchantModLines or { }, item.implicitModLines or { }, lines }) do
		for _, m in ipairs(list) do
			local more = tostring(m.line or ""):match("^Can have (%d+) additional")
			if more then limit = limit + tonumber(more) end
		end
	end
	local function used(kind)
		local ids, n = { }, 0
		for i, ch in pairs(choice) do
			if ch.c.mod.type == kind then
				local key = ch.multi and ch.multi or i
				if not ids[key] then ids[key] = true; n = n + 1 end
			end
		end
		return n
	end
	for _, kind in ipairs({ "Prefix", "Suffix" }) do
		local guard = 0
		while used(kind) > limit and guard < 6 do
			guard = guard + 1
			local merged = false
			for i, list in ipairs(cands) do
				if not merged and choice[i] and not choice[i].multi and choice[i].c.mod.type == kind then
					-- The best such mod: one that can roll here before one
					-- that cannot (MN's helmet: "Sacred" T4, not "Medved's").
					local best, bestScore, bestWith
					for _, c in ipairs(list) do
						local with, whole = partners(i, c)
						local n = 0
						for _ in pairs(with) do n = n + 1 end
						if whole and n > 1 and c.mod.type == kind then
							local ok = true
							for _, j in pairs(with) do if choice[j] and choice[j].multi then ok = false end end
							local sc = ok and score(i, c, true, true) or -1
							if sc >= 0 and (not best or sc > bestScore or (sc == bestScore and c.id < best.id)) then
								best, bestScore, bestWith = c, sc, with
							end
						end
					end
					if best then
						for k, j in pairs(bestWith) do
							choice[j] = { c = { id = best.id, mod = best.mod, n = k }, with = bestWith, multi = i }
						end
						merged = true
					end
				end
			end
			if not merged then break end
		end
	end
	-- A mod the build names with two lines is one mod too.
	for i, ch in pairs(choice) do
		if not ch.multi and named[ch.c.id] then
			local n = 0
			for _ in pairs(ch.with) do n = n + 1 end
			if n > 1 then for _, j in pairs(ch.with) do if choice[j] then choice[j].multi = i end end end
		end
	end
	local group = 0
	local groups = { }
	for i, m in ipairs(lines) do
		local ch = choice[i]
		if ch then
			local mod = ch.c.mod
			local tier, tiers = tierOf(item, pool, mod)
			-- A mod that cannot roll on this base (an old mod, an essence's
			-- or another base's) has no tier: said so beside its range.
			local o = { tier = tier, tiers = tiers, range = rangeText(mod[ch.c.n]), affix = mod.type:lower(), modName = mod.affix,
				noTier = not tier or nil }
			-- Where such a mod comes from: an Alloy (MN's staff, Transcendent
			-- Alloy), an essence, an Abyssal Lord; else it is not a roll here.
			if not tier then
				local id = tostring(ch.c.id)
				o.note = id:match("^Alloy") and "from an Alloy" or id:match("^Essence") and "from an essence"
					or id:match("^SoulInfluence") and "Abyssal Lord" or "not a roll here"
			end
			if o.range == "" then o.range = nil end
			if ch.multi then
				if not groups[ch.multi] then group = group + 1; groups[ch.multi] = group end
				o.mod = groups[ch.multi]
			end
			out[m] = o
		else
			out[m] = whyNoTier(item, m, own[i], index)
		end
	end
	return out
end

local function catalystOut(item, slot, calcFunc, base)
	local lines = tagged(item)
	local isJewel = item.type == "Jewel"
	if not (item.type == "Ring" or item.type == "Amulet" or isJewel) then return nil end
	local cur, curQ = item.catalyst, num(item.catalystQuality)
	-- The quality it has now is never above what it can have (a build from a
	-- code may lack the "+% to Maximum Quality" line).
	local maxQ = math.max(maxQuality(item, lines), curQ)
	local function prefix() return isJewel and "Refined " or "" end
	local function values(made)
		local out = { }
		for _, l in ipairs(tagged(made)) do
			if l.kind == "implicit" or l.kind == "explicit" then out[#out + 1] = l end
		end
		return out
	end
	local now = values(item)
	local options = { }
	for c = 1, #CATALYSTS do
		-- The catalyst on it now at the quality it has: no change.
		local made = withCatalyst(item, c, (cur == c and curQ > 0) and curQ or maxQ)
		if made then
			local after = values(made)
			local changes, raised = { }, 0
			for i, l in ipairs(now) do
				local a = after[i]
				if a and a.text ~= l.text then
					changes[#changes + 1] = { from = l.text, to = a.text, up = raisedBy(a.tags, c) }
					if raisedBy(a.tags, c) then raised = raised + 1 end
				end
			end
			local opt = { n = c, name = prefix() .. CATALYSTS[c].name .. " Catalyst", kind = CATALYSTS[c].kind,
				tags = { }, changes = changes, raised = raised, current = cur == c or nil }
			for _, t in ipairs(CATALYSTS[c].tags) do opt.tags[#opt.tags + 1] = tagName(t) end
			if calcFunc and slot then
				local okCalc, out = pcall(calcFunc, { repSlotName = slot, repItem = made })
				if okCalc and out then opt.delta = deltas(base, out) end
			end
			options[#options + 1] = opt
		end
	end
	local nowRaised = { }
	if cur and curQ > 0 then
		for _, l in ipairs(now) do
			if raisedBy(l.tags, cur) then nowRaised[#nowRaised + 1] = l.text end
		end
	end
	return {
		quality = curQ, max = maxQ, current = cur and (prefix() .. CATALYSTS[cur].name .. " Catalyst") or nil,
		currentKind = cur and CATALYSTS[cur].kind or nil, raised = nowRaised, options = options,
	}
end

-- The catalysts for rings and amulets (and jewels), for the overview.
function commands.catalysts()
	local out = { }
	for i, c in ipairs(CATALYSTS) do
		local tags = { }
		for _, t in ipairs(c.tags) do tags[#tags + 1] = tagName(t) end
		out[#out + 1] = { n = i, name = c.name .. " Catalyst", jewel = "Refined " .. c.name .. " Catalyst", kind = c.kind, tags = tags }
	end
	return { catalysts = out }
end

-- A copied item: its lines with tags and what each catalyst does to it;
-- with a build open also what it changes in the Affinities where it fits.
local function copiedOut(text, held, affs, calcFunc, base)
	local item
	local ok = pcall(function() item = new("Item"):Item(text) end)
	if not ok or not item or not item.base then error("The item could not be read.") end
	pcall(fill, item)
	local lines = tagged(item)
	local tags, unknown = itemTags(lines)
	local out = { name = itemName(item), base = plain(item.baseName or ""), rarity = (item.rarity or "normal"):lower(),
		type = item.type or "", lines = linesOut(lines, item), unknown = unknown or nil }
	out.catalysts = catalystOut(item, nil, nil, nil)
	if E.loaded() and affs then
		local tab = E.build().itemsTab
		local fits = { }
		for _, e in ipairs(held) do
			if tab:IsItemValidForSlot(item, e.slot) then
				local changes = { }
				for _, a in ipairs(affs) do
					local tag = a.data.tag
					local tagKey = tagName(tag)
					local count = 0
					for _, aff in ipairs(affs) do if aff == a then count = aff.count or 0 end end
					local before = a.count
					local after = before - (e.tags[tag] and 1 or 0) + (tags[tag] and 1 or 0)
					changes[#changes + 1] = { name = a.name, tag = tagKey, before = before, after = after,
						steps = math.min(after, a.need) - math.min(before, a.need) }
				end
				local entry = { slot = e.slot, label = e.label, worn = itemName(e.item), affinities = changes }
				if out.catalysts and calcFunc then
					local okCalc, res = pcall(calcFunc, { repSlotName = e.slot, repItem = item })
					if okCalc and res then entry.delta = deltas(base, res) end
					for _, opt in ipairs(out.catalysts.options) do
						local made = withCatalyst(item, opt.n, out.catalysts.max)
						if made then
							local okC, r2 = pcall(calcFunc, { repSlotName = e.slot, repItem = made })
							if okC and r2 then
								opt.bySlot = opt.bySlot or { }
								opt.bySlot[#opt.bySlot + 1] = { slot = e.slot, label = e.label, delta = deltas(base, r2) }
							end
						end
					end
				end
				fits[#fits + 1] = entry
			end
		end
		out.fits = fits
	end
	return out
end

-- Everything GEAR MATH shows: `item` (optional) is a copied item's text.
function commands.gearmath(a)
	local out = { build = E.loaded() and true or false }
	if E.loaded() then
		local build = E.build()
		E.frame()
		local held, other, jewels = worn()
		local calcFunc, base = build.calcsTab:GetMiscCalculator()
		local pieces = { }
		for _, e in ipairs(held) do
			local p = pieceOut(e)
			p.catalysts = catalystOut(e.item, e.slot, calcFunc, base)
			pieces[#pieces + 1] = p
		end
		local others = { }
		for _, e in ipairs(other) do others[#others + 1] = pieceOut(e) end
		local jewelsOut = { }
		for _, e in ipairs(jewels) do
			local p = pieceOut(e)
			p.catalysts = catalystOut(e.item, e.slot, calcFunc, base)
			jewelsOut[#jewelsOut + 1] = p
		end
		local affs = { }
		local list = affinitiesOf(jewels)
		for _, aff in ipairs(list) do
			local o = affinityOut(aff, held, other)
			aff.count, aff.need = o.count, o.need
			affs[#affs + 1] = o
		end
		-- The Affinity that counts most first (a jewel's strong line).
		table.sort(affs, function(x, y) return x.count / x.need > y.count / y.need end)
		out.pieces, out.other, out.jewels, out.affinities, out.counts = pieces, others, jewelsOut, affs, countsOut(held)
		out.tagTable = tagTable(held, list)
		if a.item and a.item ~= "" then out.copied = copiedOut(tostring(a.item), held, list, calcFunc, base) end
	elseif a.item and a.item ~= "" then
		out.copied = copiedOut(tostring(a.item), nil, nil, nil, nil)
	end
	return out
end

-- The planner's item cards (CHARACTER, a copied item): each line's tags,
-- tier and roll range, and which lines are one mod.
E.lineInfo = function(item, lines, src)
	local info = tierInfo(item)
	for i, l in ipairs(lines) do
		local m = src[i]
		if m then
			if (l.kind == "implicit" or l.kind == "explicit") and m.modTags and #m.modTags > 0 then
				local tags = { }
				for _, t in ipairs(m.modTags) do
					if not tostring(t):match("_mod$") then tags[#tags + 1] = tagName(t) end
				end
				l.tags = tags
			end
			local t = info[m]
			if t then l.tier, l.tiers, l.range, l.mod, l.affix, l.modName, l.noTier, l.note = t.tier, t.tiers, t.range, t.mod, t.affix, t.modName, t.noTier, t.note end
		end
	end
end
