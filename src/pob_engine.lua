-- Game Companion's glue around Path of Building Community (PoE 2)'s own
-- engine, run headless (like PoB's HeadlessWrapper.lua) in the build
-- planner's child process (src/pob_engine.rs). PoB computes every number;
-- this file only loads builds, asks the engine and answers in JSON.
--
-- From Rust: gc_send(line), gc_log(text), gc_inflate(data), gc_deflate(data),
-- gc_root (PoB's src folder: PoB's relative paths are read from there; the
-- process's current folder is left alone).

-- PoB prints while it loads: that goes to the log, never to stdout.
print = function(...)
	local t = { }
	for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
	local line = table.concat(t, " ")
	-- PoB looks for its pictures, which are not shipped.
	if not line:match("^Image '.*' not found") then gc_log(line) end
end

-- PoB's lua-utf8 (a C module) is used for text fields only.
package.preload["lua-utf8"] = function()
	return setmetatable({ }, { __index = string })
end

-- PoB's files may start with a "#" line (and a byte order mark): skipped
-- here, as the luajit program does.
local function rooted(path)
	path = tostring(path)
	if path:sub(1, 1) == "/" then return path end
	return gc_root .. "/" .. path:gsub("^%./", "")
end

local io_open = io.open
-- Nothing is written: PoB would keep its settings and a mod cache.
io.open = function(path, mode)
	if mode and mode:match("[wa+]") then
		return nil, "the planner writes nothing"
	end
	return io_open(rooted(path), mode)
end

function loadfile(path)
	local f, err = io.open(path, "rb")
	if not f then return nil, err end
	local text = f:read("*a")
	f:close()
	text = text:gsub("^\239\187\191", ""):gsub("^#[^\n]*", "")
	return loadstring(text, "@" .. tostring(path))
end
function dofile(path)
	return assert(loadfile(path))()
end

-- The luajit program gives scripts their command line; PoB looks at it.
arg = { }

dofile("_SimpleGraphic.def.lua")

function GetVirtualScreenSize()
	return 1920, 1080
end

__callbackTable__ = { }
function runCallback(name, ...)
	if __callbackTable__[name] then
		return __callbackTable__[name](...)
	elseif __mainObject__ and __mainObject__[name] then
		return __mainObject__[name](__mainObject__, ...)
	end
end

-- No network inside the engine: PoB's curl is not there.
local l_require = require
function require(name)
	if name == "lcurl.safe" then
		return
	end
	return l_require(name)
end

os.execute = nil
os.remove = nil
os.rename = nil
os.exit = nil
io.popen = nil

dofile("Launch.lua")
-- The mod cache is read, never made again.
__mainObject__.continuousIntegrationMode = false
runCallback("OnInit")
runCallback("OnFrame")
if __mainObject__.promptMsg then
	error("Path of Building did not start: " .. tostring(__mainObject__.promptMsg))
end

function Inflate(data)
	return gc_inflate(data)
end
function Deflate(data)
	return gc_deflate(data)
end

local json = require("dkjson")
local main = __mainObject__.main
local build = main.modes["BUILD"]

local function frame()
	runCallback("OnFrame")
	build = main.modes["BUILD"]
end

local function num(v)
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return 0
	end
	return v
end

-- The stats the planner shows, in its order (keys of PoB's output).
local STATS = {
	{ "FullDPS", "Full DPS" }, { "CombinedDPS", "Combined DPS" }, { "TotalDPS", "Hit DPS" },
	{ "AverageDamage", "Average hit" }, { "Speed", "Attack/cast rate" }, { "CritChance", "Crit chance" },
	{ "CritMultiplier", "Crit multiplier" }, { "HitChance", "Hit chance" },
	{ "Life", "Life" }, { "LifeUnreserved", "Unreserved life" }, { "LifeRegenRecovery", "Life regen" },
	{ "EnergyShield", "Energy shield" }, { "Mana", "Mana" }, { "ManaUnreserved", "Unreserved mana" },
	{ "Spirit", "Spirit" }, { "SpiritUnreserved", "Unreserved spirit" },
	{ "Armour", "Armour" }, { "Evasion", "Evasion" }, { "EffectiveBlockChance", "Block" },
	{ "FireResist", "Fire res" }, { "ColdResist", "Cold res" }, { "LightningResist", "Lightning res" },
	{ "ChaosResist", "Chaos res" }, { "TotalEHP", "Effective HP" },
	{ "EffectiveMovementSpeedMod", "Movement speed" },
	{ "Str", "Strength" }, { "Dex", "Dexterity" }, { "Int", "Intelligence" },
}

-- A number of PoB's output. With Chaos Inoculation it leaves the chaos
-- resistance at 0 and says "Immune": here that is 100%, as in the game.
local function statOf(out, key)
	if key == "ChaosResist" and out.ChaosInoculation then return 100 end
	return out[key]
end

local function stats(out)
	local list = { }
	for _, s in ipairs(STATS) do
		local v = statOf(out, s[1])
		if type(v) == "number" then
			list[#list + 1] = { key = s[1], label = s[2], value = num(v) }
		end
	end
	return list
end

-- The build's main number: Full DPS when PoB has one, else the main skill's.
local function dps(out)
	local v = num(out.FullDPS)
	if v > 0 then return v end
	return num(out.CombinedDPS)
end

local function mainSkill()
	local list = build.skillsTab and build.skillsTab.socketGroupList or { }
	local g = list[build.mainSocketGroup or 1]
	if not g then return "" end
	if g.displayLabel then return g.displayLabel end
	return g.label or ""
end

-- The passive points a level allows: one for each level after the first
-- and the campaign's quest points up to there (PoB's own act table), with
-- what the build itself grants.
local function pointsAllowed(out)
	local level = build.characterLevel or 1
	local quest = 0
	for _, act in ipairs(build.acts or { }) do
		if act.level <= level then quest = math.max(quest, act.questPoints or 0) end
	end
	return level - 1 + quest + num(out.ExtraPoints)
end

-- The planner's undo: which part each change touched, in order (PoB keeps
-- an undo list for each of the tree, the skills, the items and the config).
local history, future = { }, { }

local function partOf(name)
	return name == "tree" and build.spec or name == "skills" and build.skillsTab
		or name == "config" and build.configTab or build.itemsTab
end

-- A change is done: kept for undo, the numbers anew.
local function did(name)
	partOf(name):AddUndoState()
	history[#history + 1] = name
	if #history > 100 then table.remove(history, 1) end
	future = { }
	build.modFlag = true
	build.buildFlag = true
end

local function summary()
	local spec = build.spec
	local out = build.calcsTab.mainOutput
	local alloc = { }
	-- An attribute point's choice (its id as text: JSON keys).
	local attrs = { }
	-- The points that count for one weapon set only (id as text: its set),
	-- and the taken passives that have a choice, with what was chosen.
	local setOf, variants = { }, { }
	for id, node in pairs(spec.allocNodes) do
		alloc[#alloc + 1] = id
		if node.isAttribute and spec.hashOverrides[id] then attrs[tostring(id)] = spec.hashOverrides[id].dn or "" end
		if (node.allocMode or 0) > 0 then setOf[tostring(id)] = node.allocMode end
		local base = spec.tree.nodes[id]
		if base and base.isMultipleChoiceVariant and base.options and not base.isQuestReward then
			local over = spec.hashOverrides[id]
			local entry = { id = id, name = base.dn or "", chosen = 0, options = { } }
			for i, option in ipairs(base.options) do
				entry.options[i] = { name = option.dn or option.name or "", sd = option.sd or { } }
				if over and over.variantEffectId == option.effectId then entry.chosen = i end
			end
			variants[#variants + 1] = entry
		end
	end
	table.sort(variants, function(x, y) return x.id < y.id end)
	-- The jewels in the tree's sockets (id as text: the jewel's base or a unique's name).
	local jewels = { }
	for id, node in pairs(spec.allocNodes) do
		if node.type == "Socket" or node.containJewelSocket then
			local _, jewel = build.itemsTab:GetSocketAndJewelForNodeID(id)
			if jewel then jewels[tostring(id)] = { jewel.title or "", jewel.baseName or "" } end
		end
	end
	-- A weapon set point is one passive point spent apart in each set: the
	-- fullest set is what it costs.
	local used, asc, _, _, w1, w2, w3 = spec:CountAllocNodes()
	local most = math.max(w1, w2, w3)
	local items = build.itemsTab
	return {
		class = spec.curClassName or "",
		ascendancy = (spec.curAscendClassName ~= "None" and spec.curAscendClassName) or "",
		level = build.characterLevel or 1,
		skill = mainSkill(),
		treeVersion = spec.treeVersion or "",
		points = used - (w1 + w2 + w3) + most,
		ascPoints = asc,
		setPoints = most,
		sets = {
			count = items:GetWeaponSetCount(), active = items.activeItemSet and items.activeItemSet.weaponSet or 1,
			used = { w1, w2, w3 }, allowed = num(build.maxWeaponSets) + num(out.PassivePointsToWeaponSetPoints),
			nodes = setOf,
		},
		variants = variants, jewels = jewels, inoculated = build.calcsTab.mainOutput and build.calcsTab.mainOutput.ChaosInoculation and true or false,
		allowed = pointsAllowed(out),
		attrs = attrs,
		undo = #history > 0,
		redo = #future > 0,
		alloc = alloc,
		dps = dps(out),
		stats = stats(out),
		-- What the build's settings take off the elemental resistances.
		penalty = -num((build.configTab.input or { }).resistancePenalty or -60),
	}
end

-- A PoB build code (base64url of zlib'd XML) or the XML itself.
local function decode(code)
	code = tostring(code or "")
	-- The build's own XML, its spaces kept.
	if code:match("^%s*<") then return code:find("<PathOfBuilding") and code or nil end
	code = code:gsub("%s", "")
	local raw = common.base64.decode(code:gsub("-", "+"):gsub("_", "/"))
	if not raw or raw == "" then return nil end
	local xml = Inflate(raw)
	if not xml or xml == "" or not xml:find("<PathOfBuilding") then return nil end
	return xml
end

local loaded = false

local commands = { }
local heldNodes
-- The judgement of the build (pob_judge.lua): `judgePoint`, `advise`.
local judge

-- ------------------------------------------------- the campaign's rewards

-- Since PoB 0.27 a quest's reward is a point of the tree that costs
-- nothing (before, it was a setting). The planner keeps them under Config:
-- the point (its name in the game's data), the setting's name from before,
-- where it is and who gives it, the character's level there, and `usual`
-- for those every character gets. The choices stand in both in the same order.
local QUESTS = {
	{ "QuestFlagRewardPassiveCroneDropUsed", "questAct 1ClearfellBeira", "Act 1: Clearfell · Beira", 2, usual = true },
	{ "QuestFlagRewardPassiveSpiritDraught1Used", "questAct 1FreythornKing In The Mists", "Act 1: Freythorn · King In The Mists", 11, usual = true },
	{ "QuestFlagRewardPassiveManorGargoyleUsed", "questAct 1Ogham ManorCandlemass", "Act 1: Ogham Manor · Candlemass", 15, usual = true },
	{ "QuestFlagRewardPassiveMedallion", "questAct 2Valley of the TitansMedallion", "Act 2: Valley of the Titans · Medallion", 26 },
	{ "QuestFlagRewardPassiveKinarhaShrineActivated", "questAct 2Spires of DesharSisters of Garukhan Shrine", "Act 2: Spires of Deshar · Sisters of Garukhan Shrine", 30, usual = true },
	{ "QuestFlagRewardPassiveSpiritDraught2Used", "questAct 3Azak BogIgnagduk", "Act 3: Azak Bog · Ignagduk", 36, usual = true },
	{ "QuestFlagRewardPassiveSnakeLadyPotion_", "questAct 3Venom CryptsVenom Draught", "Act 3: Venom Crypts · Venom Draught", 35 },
	{ "QuestFlagRewardPassiveSoulCoreConsumableUsed", "questAct 3Jiquani's MachinariumBlackjaw", "Act 3: Jiquani's Machinarium · Blackjaw", 37, usual = true },
	{ "QuestFlagRewardPassiveNavaliCorpseActivated", "questAct 4Eye of HinekoraSilent Hall", "Act 4: Eye of Hinekora · Silent Hall", 51, usual = true },
	{ "QuestFlagRewardPassiveAct4Totem", "questAct 4Eye of HinekoraTribal Medicine", "Act 4: Eye of Hinekora · Tribal Medicine", 51 },
	{ "QuestFlagRewardPassiveTattoo1_", "questAct 4Halls Of The DeadTawhoa's Test", "Act 4: Halls Of The Dead · Tawhoa's Test", 52 },
	{ "QuestFlagRewardPassiveTattoo2", "questAct 4Halls Of The DeadTasalio's Test", "Act 4: Halls Of The Dead · Tasalio's Test", 52 },
	{ "QuestFlagRewardPassiveTattoo3", "questAct 4Halls Of The DeadNgamahu's Test", "Act 4: Halls Of The Dead · Ngamahu's Test", 52 },
	{ "QuestFlagRewardPassiveJusticeScaleActive", "questAct 4Abandoned PrisonGoddess of Justice", "Act 4: Abandoned Prison · Goddess of Justice", 51 },
	{ "QuestFlagRewardPassiveWaterWheelVial-TitansHeadUsed", "questInterlude 2Khari CrossingMolten Shrine", "Interlude 2: Khari Crossing · Molten Shrine", 61, usual = true },
	{ "QuestFlagRewardPassiveGemcrustSkullUsed", "questInterlude 3Kriar VillageLythara", "Interlude 3: Kriar Village · Lythara", 61, usual = true },
}

local questSection = "Quest Rewards"

-- The rewards the build's tree knows: { var, label, node, base, usual, level },
-- the known ones in the campaign's order, then any other by its name.
local function quests()
	local spec = build.spec
	local points, list = { }, { }
	for id, base in pairs(spec.tree.nodes) do
		if base.isQuestReward and spec.nodes[id] then points[base.stringId or tostring(id)] = { node = spec.nodes[id], base = base } end
	end
	for _, q in ipairs(QUESTS) do
		local p = points[q[1]]
		if p then
			list[#list + 1] = { var = q[2], label = q[3], level = q[4], usual = q.usual or false, node = p.node, base = p.base }
			points[q[1]] = nil
		end
	end
	local rest = { }
	for key, p in pairs(points) do
		rest[#rest + 1] = { var = "quest" .. key, label = p.base.dn or p.base.name or key, level = 65, usual = false, node = p.node, base = p.base }
	end
	table.sort(rest, function(x, y) return x.label < y.label end)
	for _, q in ipairs(rest) do list[#list + 1] = q end
	return list
end

local function questChoice(q)
	return q.base.isMultipleChoiceVariant and q.base.options or nil
end

-- Which choice is taken: 0 for none (a reward without a choice: 1 when taken).
local function questTaken(q)
	if not q.node.alloc then return 0 end
	local options = questChoice(q)
	if not options then return 1 end
	local over = build.spec.hashOverrides[q.node.id]
	for i, option in ipairs(options) do
		if over and over.variantEffectId == option.effectId then return i end
	end
	return 1
end

-- Takes a reward (its choice `at`) or gives it back (0).
local function questSet(q, at)
	local spec, node = build.spec, q.node
	if at == questTaken(q) then return false end
	local options = questChoice(q)
	if at > 0 and options and not options[at] then error("no such choice") end
	if at == 0 then
		spec.hashOverrides[node.id] = nil
		spec:DeallocNode(node)
	else
		if options then spec:SwitchVariantNode(node.id, options[at].effectId) end
		if not node.alloc then
			-- For the whole character, whatever set is being filled.
			node.alloc = true
			node.allocMode = 0
			spec.allocNodes[node.id] = node
		end
		spec:BuildAllDependsAndPaths()
	end
	return true
end

-- A build from before PoB 0.27 has its rewards in the settings, or says
-- nothing about the usual ones: they become points here, so the numbers
-- stay. A build with any reward among its points is left as it is.
local function questsFromBefore()
	local list = quests()
	for _, q in ipairs(list) do
		if q.node.alloc then return end
	end
	local input = build.configTab.configSets[build.configTab.activeConfigSetId].input
	local told = false
	for _, q in ipairs(list) do
		if input[q.var] ~= nil then told = true end
	end
	local any = false
	for i, q in ipairs(list) do
		local v, at = input[q.var], 0
		local options = questChoice(q)
		if options then
			-- The choice was kept as its text, with the first line's words in it.
			for n, option in ipairs(options) do
				for _, line in ipairs(option.stats or option.sd or { }) do
					if type(v) == "string" and at == 0 then
						local function bare(t) return (t:lower():gsub("global ", "")) end
						if not line:find("Charm Slot") and bare(v):find(bare(line), 1, true) then at = n end
					end
				end
			end
		elseif q.usual and v ~= false and (told or (build.characterLevel or 1) >= q.level) then
			at = 1
		end
		if at > 0 and questSet(q, at) then any = true end
	end
	if any then
		build.buildFlag = true
		frame()
	end
end


function commands.hello()
	return { ready = true, version = launch and launch.versionNumber or "" }
end

-- The engine's Lua memory in MB (for checks).
function commands.mem(a)
	if a.collect then collectgarbage() end
	return { mb = collectgarbage("count") / 1024 }
end

function commands.load(a)
	local xml
	if a.file then
		-- A build from the planner's own folder.
		xml = gc_read_build(tostring(a.file))
		if not xml or not xml:find("<PathOfBuilding") then
			error("That build is not in the planner's folder any more.")
		end
	else
		xml = decode(a.code)
		if not xml then
			error("That is not a Path of Building code.")
		end
		-- A newer copy of a build kept here (`keep`): the settings for the
		-- fight stay the person's own.
		local old = a.keep and gc_read_build(tostring(a.keep))
		local config = old and (old:match("<Config[ >].-</Config>"))
		if config then
			local from, to = xml:find("<Config[ >].-</Config>")
			if not from then from, to = xml:find("<Config[^>]*/>") end
			if from then xml = xml:sub(1, from - 1) .. config .. xml:sub(to + 1) end
		end
	end
	if GlobalCache and GlobalCache.cachedData then wipeGlobalCache() end
	main:SetMode("BUILD", false, a.name or "", xml)
	frame()
	if main.promptMsg then
		local m = main.promptMsg
		main.promptMsg = nil
		error(tostring(m))
	end
	loaded = true
	-- Tags PoB leaves empty (pob_gear.lua): Affinities count by them.
	if judge and judge.afterLoad then
		judge.afterLoad()
		frame()
	end
	questsFromBefore()
	-- Undo starts from the build as it stands now: PoB notes the items'
	-- first state before the tree is read, without the jewels in it.
	build.spec:ResetUndo()
	build.skillsTab:ResetUndo()
	build.itemsTab:ResetUndo()
	history, future = { }, { }
	-- Reading a build leaves about a hundred MB of garbage: given back now.
	collectgarbage()
	return summary()
end

function commands.summary()
	if not loaded then error("no build") end
	return summary()
end

function commands.code()
	if not loaded then error("no build") end
	local code = common.base64.encode(Deflate(build:SaveDB("code"))):gsub("+", "-"):gsub("/", "_")
	return { code = code }
end

-- The files of the tree's pictures the planner keeps, as it numbers them
-- (src/tree_art.rs).
local SHEETS = {
	["skills_64_64_BC1.dds.zst"] = 0, ["skills_128_128_BC1.dds.zst"] = 1, ["group-background_112_112_BC7.dds.zst"] = 2,
	["group-background_160_164_BC7.dds.zst"] = 3, ["group-background_168_172_BC7.dds.zst"] = 4,
	["group-background_216_216_BC7.dds.zst"] = 5, ["group-background_228_232_BC7.dds.zst"] = 6,
	["jewel-sockets_160_164_BC7.dds.zst"] = 7, ["mastery-active-effect_784_776_BC7.dds.zst"] = 8,
}

-- Where a picture is: { sheet, place in it }, both from 0.
local artMaps = { }
local function artOf(tree, name)
	local map = artMaps[tree.treeVersion]
	if not map then
		map = { }
		for file, names in pairs(tree.ddsCoords or { }) do
			local sheet = SHEETS[file]
			if sheet then
				for n, at in pairs(names) do
					map[n] = { sheet, (type(at) == "table" and at[5] or at) - 1 }
				end
			end
		end
		artMaps[tree.treeVersion] = map
	end
	return name and map[name] or nil
end

-- The tree's shape for drawing: nodes with place, kind, text and pictures,
-- the links (as a line, or an arc round a point) and the motifs behind the
-- groups.
function commands.tree()
	local tree = build.spec.tree
	-- The pictures kept are the 1.0 tree's.
	local drawn = tree.treeVersion == latestTreeVersion
	local art = function(name) return drawn and artOf(tree, name) or nil end
	local nodes, links, motifs, frames = { }, { }, { }, { }
	local seen, frameAt, attrs = { }, { }, nil
	for id, node in pairs(tree.nodes) do
		local g = node.group or { }
		if node.type == "OnlyImage" and node.x and node.y and not node.unlockConstraint then
			local at = art(node.activeEffectImage)
			if at then motifs[#motifs + 1] = { x = node.x, y = node.y, at = at[2], gx = g.x or node.x, gy = g.y or node.y, asc = node.ascendancyName or "" } end
		end
		-- A quest's reward stands apart from the tree: it is under Config.
		if node.type ~= "OnlyImage" and node.x and node.y and not node.isQuestReward then
			local frame
			local o = node.overlay
			if o and o.alloc then
				if not frameAt[o.alloc] then
					frames[#frames + 1] = { off = art(o.unalloc), path = art(o.path), on = art(o.alloc) }
					frameAt[o.alloc] = #frames - 1
				end
				frame = frameAt[o.alloc]
			end
			local motif = art(node.activeEffectImage)
			local size = node.targetSize or { }
			nodes[#nodes + 1] = {
				-- The liquid emotions that anoint it.
				recipe = node.recipe,
				id = id, x = node.x, y = node.y, kind = node.type or "Normal",
				name = node.dn or "", sd = node.sd or { },
				asc = node.ascendancyName or "", gx = g.x or node.x, gy = g.y or node.y,
				o = node.o or 0,
				at = art(node.icon), frame = frame, motif = motif and motif[2] or nil,
				size = size.width or nil, fsize = size.overlay and size.overlay.width or nil,
			}
			if node.isAttribute and not attrs then
				attrs = { }
				for _, option in ipairs(node.options or { }) do attrs[option.name or option.dn or ""] = art(option.icon) end
			end
			for _, c in pairs(node.connections or { }) do
				local other = c.id
				local key = math.min(id, other) .. ":" .. math.max(id, other)
				local on = tree.nodes[other]
				if not seen[key] and on and other ~= id and on.type ~= "OnlyImage" and on.x and node.ascendancyName == on.ascendancyName
					and not node.classesStart and not on.classesStart then
					seen[key] = true
					local link = { id, other }
					local r = c.orbit and c.orbit ~= 0 and tree.orbitRadii[math.abs(c.orbit) + 1]
					local dx, dy = on.x - node.x, on.y - node.y
					local dist = math.sqrt(dx * dx + dy * dy)
					if r and dist > 0 and dist < r * 2 then
						-- PoB's own geometry: an arc of that orbit's radius.
						local perp = math.sqrt(r * r - dist * dist / 4) * (c.orbit > 0 and 1 or -1)
						link[3], link[4], link[5] = node.x + dx / 2 + perp * dy / dist, node.y + dy / 2 - perp * dx / dist, r
					elseif (c.orbit or 0) == 0 and node.group and node.group == on.group and node.o == on.o and (node.o or 0) > 0 then
						link[3], link[4], link[5] = node.group.x, node.group.y, tree.orbitRadii[node.o + 1]
					end
					links[#links + 1] = link
				end
			end
		end
	end
	local jewelArt = { }
	for name in pairs((tree.ddsCoords or { })["jewel-sockets_160_164_BC7.dds.zst"] or { }) do
		local at = art(name)
		if at then jewelArt[name] = at[2] end
	end
	return {
		version = build.spec.treeVersion or "", art = drawn, jewels = jewelArt,
		nodes = nodes, links = links, motifs = motifs, frames = frames, attrs = attrs or { },
		box = { tree.min_x or -25000, tree.min_y or -25000, tree.max_x or 25000, tree.max_y or 25000 },
	}
end

local function powerStat(name)
	for _, s in ipairs(data.powerStatList) do
		if s.stat == name then return s end
	end
	return nil
end

-- PoB's node power (its heatmap): every node's gain in one stat, computed
-- the way PoB does it (its own PowerBuilder).
function commands.power(a, progress)
	if not loaded then error("no build") end
	local calcs = build.calcsTab
	local name = a.stat or "FullDPS"
	-- Without skills in Full DPS, the main skill's DPS.
	if name == "FullDPS" and num(calcs.mainOutput.FullDPS) == 0 then name = "CombinedDPS" end
	local stat = powerStat(name) or powerStat("Life")
	calcs.powerStat = stat
	calcs.powerMax = nil
	-- How far from the tree's taken points (0: the whole tree; PoB's own
	-- default is 5, the planner asks 10).
	local depth = tonumber(a.depth) or 10
	calcs.nodePowerMaxDepth = depth > 0 and depth or nil
	progress({ done = 0 })
	build.powerBuilderProgressCallback = function(p)
		progress({ done = p })
	end
	local co = coroutine.create(function()
		calcs:PowerBuilder()
		if calcs.pathPowerQueue then calcs:PathPowerBuilder() end
	end)
	while coroutine.status(co) ~= "dead" do
		local ok, err = coroutine.resume(co)
		if not ok then error(err) end
	end
	build.powerBuilderProgressCallback = nil
	-- Pricing every point leaves some hundred MB of garbage behind: given
	-- back now, not whenever Lua gets round to it.
	collectgarbage()
	local values = { }
	local max = 0
	for id, node in pairs(build.spec.nodes) do
		local p = node.power
		if p and p.singleStat and p.singleStat ~= 0 and not node.alloc and not node.isQuestReward then
			values[#values + 1] = { id = id, v = num(p.singleStat), path = num(p.pathPower or p.singleStat),
				dist = node.pathDist or 0, name = node.dn or "" }
			if not node.ascendancyName then max = math.max(max, num(p.singleStat)) end
		end
	end
	return { stat = stat.stat, label = stat.label, max = max, nodes = values }
end

local DELTAS = { "FullDPS", "CombinedDPS", "Life", "EnergyShield", "Mana", "Spirit", "Armour", "Evasion",
	"FireResist", "ColdResist", "LightningResist", "ChaosResist", "TotalEHP", "Str", "Dex", "Int",
	"EnergyShieldRecharge", "AilmentThreshold", "StunThreshold", "ManaRegenRecovery", "LifeRegenRecovery", "EffectiveBlockChance", "EffectiveMovementSpeedMod" }

local function deltas(before, after)
	local d = { }
	for _, k in ipairs(DELTAS) do
		local v = num(statOf(after, k)) - num(statOf(before, k))
		if math.abs(v) > 1e-6 then d[k] = v end
	end
	d.dps = dps(after) - dps(before)
	return d
end

-- Whether a node counts for the whole character whatever weapon set is
-- held (PoB's rule: ascendancy points, keystones, jewel sockets).
local function wholeOnly(node)
	return (node.ascendancyName or node.type == "Keystone" or node.type == "Socket" or node.containJewelSocket) and true or false
end

-- A weapon set's number, or 0 for the whole character.
local function setAsked(a, node)
	local set = math.floor(tonumber(a.set) or 0)
	if set < 0 or set > build.itemsTab:GetWeaponSetCount() then error("no such weapon set") end
	if node.ascendancyName then return 0 end
	return set
end

-- The way a click would take to a node, as points of `set` (PoB's own
-- choice of way: a weapon set's way keeps off keystones, jewel sockets
-- and the other set's points).
local function wayTo(spec, node, set)
	if not node.path then return nil end
	local mode = spec.allocMode
	spec.allocMode = set
	local ok, path = pcall(spec.GetEffectiveAllocationPath, spec, node)
	spec.allocMode = mode
	if not ok then return nil end
	return path
end

local goalCalculator

-- What taking a node (with its path) or leaving it (with what hangs on it)
-- changes; `set` prices it as a point of that weapon set.
function commands.node(a)
	if not loaded then error("no build") end
	local spec = build.spec
	local node = spec.nodes[tonumber(a.id)]
	if not node then error("no such node") end
	local set = setAsked(a, node)
	-- With every skill that counts, as the game's own window has them.
	local calcFunc, base, counted = goalCalculator()
	local over = { }
	local way, marked = nil, { }
	if node.alloc then
		over.removeNodes = { }
		for _, n in pairs(node.depends or { node }) do over.removeNodes[n] = true end
	else
		way = wayTo(spec, node, set)
		over.addNodes = { }
		for _, n in pairs(way or { node }) do
			over.addNodes[n] = true
			if set > 0 and not wholeOnly(n) and (n.allocMode or 0) == 0 then
				n.allocMode = set
				marked[#marked + 1] = n
			end
		end
	end
	local ok, out = pcall(calcFunc, over)
	for _, n in ipairs(marked) do n.allocMode = 0 end
	if not ok then error(out) end
	-- The points a click would take or give back, for the picture.
	local path = { }
	for _, n in ipairs(node.alloc and node.depends or way or { }) do path[#path + 1] = n.id end
	local reply = { id = node.id, alloc = node.alloc and true or false, points = node.alloc and #(node.depends or { 1 }) or #(way or { 1 }),
		reach = node.alloc or way ~= nil, path = path, delta = deltas(base, out), set = (node.alloc and node.allocMode) or set }
	-- A weapon set cannot hold it, or its way is not free for it.
	if not node.alloc and set > 0 and wholeOnly(node) then reply.whole = true end
	-- What the numbers are now, and whether the point itself (without its
	-- way) does something for this build.
	reply.now = { dps = dps(base) }
	for _, k in ipairs(DELTAS) do reply.now[k] = num(statOf(base, k)) end
	-- Damage per second of each of those skills, before and after.
	reply.skills = { }
	local function damage(name, before, after)
		if before > 0 or after > 0 then reply.skills[#reply.skills + 1] = { name = name, now = before, after = after } end
	end
	local main = judge.mainSkill():match("^[^,(]+") or ""
	damage(main:gsub("%s+$", ""), dps(base), dps(out))
	if base.gc and out.gc then
		for i, s in ipairs(counted.skills) do damage(s.name, num(base.gc[i]), num(out.gc[i])) end
		if counted.freeze then reply.freeze = { name = counted.freeze.name, now = num(base.gc.freeze), after = num(out.gc.freeze) } end
	end
	local alone = out
	if reply.points > 1 then
		local fine, one = pcall(calcFunc, node.alloc and { removeNodes = { [node] = true } } or { addNodes = { [node] = true } })
		alone = fine and one or nil
	end
	local own = alone and deltas(base, alone) or nil
	reply.judged = judge.judgePoint(node, own)
	if not node.alloc then reply.from = judge.givenBy(node) end
	-- What the point does for the other skills that count and for freezing:
	-- the numbers above are the main skill's alone.
	if alone and alone.gc and base.gc then
		local list = { }
		local function add(name, before, after)
			if before <= 0 and after <= 0 then return end
			local pct = before > 0 and (after / before - 1) * 100 or 100
			if node.alloc then pct = after > 0 and (before / after - 1) * 100 or 100 end
			if math.abs(pct) >= 0.5 then list[#list + 1] = { name = name, pct = pct } end
		end
		for i, s in ipairs(counted.skills) do add(s.name, num(base.gc[i]), num(alone.gc[i])) end
		if counted.freeze then add("freezing (" .. counted.freeze.name .. ")", num(base.gc.freeze), num(alone.gc.freeze)) end
		if #list > 0 then
			reply.others = list
			if reply.judged and reply.judged.why then
				reply.judged.why = reply.judged.why:gsub("%s*The numbers here do not show it%.", "")
			end
		end
	end
	-- What the point itself is worth, taken or not.
	if own then
		reply.own = { }
		for k, v in pairs(own) do reply.own[k] = node.alloc and -v or v end
	end
	return reply
end

-- ------------------------------------------------------ changing the tree

local function treeChanged()
	did("tree")
	frame()
	return summary()
end

-- Takes a point with the way to it; the attribute points on the way give
-- `attribute`.
local function allocate(spec, node, attribute)
	if not node.path then return end
	local first = node
	for _, n in ipairs(node.path) do
		if n.isAttribute then first = n break end
	end
	local index = first.isAttribute and spec:GetAttributeIndexForNodeId(first.id, tostring(attribute or "")) or 0
	if index > 0 then spec.attributeIndex = index end
	spec:AllocNode(node)
end

-- A click on a point: taken with the way to it, or given back with what
-- hangs on it. `attribute` (Strength, Dexterity, Intelligence) is what the
-- attribute points on the way give.
function commands.take(a)
	if not loaded then error("no build") end
	local spec = build.spec
	local node = spec.nodes[tonumber(a.id)]
	if not node or node.type == "ClassStart" or node.type == "AscendClassStart" then error("no such node") end
	-- For the whole character, or (`set`) as a point of one weapon set:
	-- PoB's rules for what a set can hold.
	local set = setAsked(a, node)
	if not node.alloc and wholeOnly(node) and not node.ascendancyName then
		if set > 0 then
			error("A keystone or jewel socket counts for the whole character: pick Both sets to take it.")
		end
		if node.path and build.treeTab.viewer:IsConnectedToWeaponSetNodes(node) then
			error("The way to it runs over weapon set points: a keystone or jewel socket needs a way of normal points.")
		end
	end
	local mode = spec.allocMode
	local was = node.alloc and true or false
	spec.allocMode = set
	local ok, err = pcall(function()
		if node.alloc then
			if node.isAttribute then spec.hashOverrides[node.id] = nil end
			spec:DeallocNode(node)
		else
			allocate(spec, node, a.attribute)
		end
	end)
	spec.allocMode = mode
	if not ok then error(err) end
	if (node.alloc and true or false) == was then
		if set > 0 then
			error("No way to it for weapon set " .. set .. ": it would run over a keystone, a jewel socket or the other set's points.")
		end
		error("That point cannot be reached from your tree.")
	end
	return treeChanged()
end

-- Another choice for a taken passive that has several (Bannerlord, Into
-- the Shadows...): `option` is its place in the passive's list.
function commands.variant(a)
	if not loaded then error("no build") end
	local spec = build.spec
	local node = spec.nodes[tonumber(a.id)]
	local base = node and spec.tree.nodes[node.id]
	if not base or not base.isMultipleChoiceVariant then error("no such node") end
	if not node.alloc then error("Take the point first.") end
	local option = base.options[tonumber(a.option) or 0]
	if not option or not spec:SwitchVariantNode(node.id, option.effectId) then error("no such choice") end
	spec:BuildAllDependsAndPaths()
	return treeChanged()
end

-- Another attribute for an attribute point that is taken.
function commands.attribute(a)
	if not loaded then error("no build") end
	local spec = build.spec
	local node = spec.nodes[tonumber(a.id)]
	if not node or not node.alloc or not spec.tree.nodes[node.id] or not spec.tree.nodes[node.id].isAttribute then error("no such node") end
	local index = spec:GetAttributeIndexForNodeId(node.id, tostring(a.attribute or ""))
	if index < 1 then error("no such attribute") end
	spec.attributeIndex = index
	spec:SwitchAttributeNode(node.id, index)
	spec:BuildAllDependsAndPaths()
	return treeChanged()
end

-- One step back or forward in what was changed here (points and class,
-- skills, items).
function commands.undo(a)
	if not loaded then error("no build") end
	local from, to = history, future
	if a.redo then from, to = future, history end
	local name = table.remove(from)
	if not name then error(a.redo and "Nothing to do again." or "Nothing to undo.") end
	local part = partOf(name)
	if a.redo then part:Redo() else part:Undo() end
	to[#to + 1] = name
	build.modFlag = true
	build.buildFlag = true
	frame()
	return summary()
end

function commands.level(a)
	if not loaded then error("no build") end
	build.characterLevel = math.min(math.max(math.floor(tonumber(a.level) or 1), 1), 100)
	build.characterLevelAutoMode = false
	build.configTab:BuildModList()
	build.modFlag = true
	build.buildFlag = true
	frame()
	return summary()
end

-- The classes of the build's tree with their ascendancies.
function commands.classes()
	local list = { }
	local tree = loaded and build.spec.tree or main:LoadTree(latestTreeVersion)
	for id, class in pairs(tree.classes) do
		local asc = { }
		for i = 1, #class.classes do asc[#asc + 1] = class.classes[i].name end
		list[#list + 1] = { name = class.name, ascendancies = asc, connected = loaded and build.spec:IsClassConnected(id) or false }
	end
	table.sort(list, function(x, y) return x.name < y.name end)
	return { classes = list }
end

local function classIds(a)
	local tree = build.spec.tree
	local classId = tree.classNameMap[tostring(a.class or "")]
	if not classId then error("no such class") end
	local ascendId = 0
	local class = tree.classes[classId]
	for i = 1, #class.classes do
		if class.classes[i].name == a.ascendancy then ascendId = i end
	end
	return classId, ascendId
end

-- Another class or ascendancy. Points the new class cannot reach are
-- given back (as in the game); the ascendancy's points always are.
function commands.class(a)
	if not loaded then error("no build") end
	local spec = build.spec
	local classId, ascendId = classIds(a)
	if classId ~= spec.curClassId then spec:SelectClass(classId) end
	if ascendId ~= (spec.curAscendClassId or 0) then spec:SelectAscendClass(ascendId) end
	return treeChanged()
end

-- A new character: no points, no gear, no skills.
function commands.new(a)
	if GlobalCache and GlobalCache.cachedData then wipeGlobalCache() end
	main:SetMode("BUILD", false, "")
	frame()
	loaded = true
	local spec = build.spec
	local classId, ascendId = classIds(a)
	spec:SelectClass(classId)
	if ascendId > 0 then spec:SelectAscendClass(ascendId) end
	spec:ResetUndo()
	build.skillsTab:ResetUndo()
	build.itemsTab:ResetUndo()
	build.configTab:ResetUndo()
	history, future = { }, { }
	build.characterLevel = math.min(math.max(math.floor(tonumber(a.level) or 1), 1), 100)
	build.characterLevelAutoMode = false
	questsFromBefore()
	spec:ResetUndo()
	build.configTab:BuildModList()
	build.buildFlag = true
	frame()
	return summary()
end

-- The item class's slot in PoB (the crafting helper's item.cls).
local SLOTS = {
	["Gloves"] = "Gloves", ["Boots"] = "Boots", ["Helmets"] = "Helmet", ["Body Armours"] = "Body Armour",
	["Belts"] = "Belt", ["Amulets"] = "Amulet", ["Rings"] = "Ring 1",
	["Shields"] = "Weapon 2", ["Bucklers"] = "Weapon 2", ["Foci"] = "Weapon 2", ["Quivers"] = "Weapon 2",
}

local function slotOf(cls)
	if SLOTS[cls] then return SLOTS[cls] end
	if cls and (cls:match("Jewel") or cls:match("Flask") or cls:match("Charm")) then return nil end
	return "Weapon 1"
end

-- A mod's lines with each range at its middle: "+(13-16) to Strength" -> "+15 to Strength".
local function middle(line)
	return (line:gsub("%((%-?[%d%.]+)%-(%-?[%d%.]+)%)", function(lo, hi)
		local m = (tonumber(lo) + tonumber(hi)) / 2
		if lo:find("%.") or hi:find("%.") then
			return string.format("%.1f", m)
		end
		return tostring(math.floor(m + 0.5))
	end))
end

-- What each mod would bring to the build on the copied item (the crafting
-- helper's "fits build"): the item with the mod, in its slot, against the
-- item as it is.
function commands.fit(a)
	if not loaded then return { build = false } end
	local slot = slotOf(a.cls or "")
	if not slot then return { build = true, slot = false, mods = { } } end
	local text = tostring(a.item or "")
	local ok, item = pcall(function() return new("Item"):Item(text) end)
	if not ok or not item or not item.base then error("The item could not be read.") end
	local calcFunc = build.calcsTab:GetMiscCalculator()
	local before = calcFunc({ repSlotName = slot, repItem = item })
	local answers = { }
	for _, key in ipairs(a.mods or { }) do
		local mod = data.itemMods.Item[key]
		if mod then
			local copy = new("Item"):Item(text)
			for _, line in ipairs(mod) do
				table.insert(copy.explicitModLines, { line = middle(line) })
			end
			copy:BuildAndParseRaw()
			local after = calcFunc({ repSlotName = slot, repItem = copy })
			answers[key] = deltas(before, after)
		end
	end
	return { build = true, slot = slot, mods = answers }
end

-- The builds in the planner's own folder: { dir, found, builds:
-- [{ file, name, folder, class, ascendancy, level, changed }] }, newest first.
function commands.builds()
	return json.decode(gc_builds())
end

-- Keeps the loaded build in the planner's folder: under a new name
-- (`name`; a free one is taken) or over itself (`replace`).
function commands.save(a)
	if not loaded then error("no build") end
	local xml = build:SaveDB("code")
	if not xml then error("The build could not be saved.") end
	-- `before`: what the file held, as a code, to put it back.
	local old = a.before and a.replace and gc_read_build(tostring(a.name or "")) or nil
	local file, why = gc_save_build(tostring(a.name or ""), xml, a.replace and true or false)
	if not file then error(why or "The build could not be saved.") end
	return { file = file, before = old and common.base64.encode(Deflate(old)):gsub("+", "-"):gsub("/", "_") or nil }
end

function commands.rename(a)
	local file, why = gc_rename_build(tostring(a.file or ""), tostring(a.name or ""))
	if not file then error(why or "The build could not be renamed.") end
	return { file = file }
end

function commands.delete(a)
	return { gone = gc_delete_build(tostring(a.file or "")) and true or false }
end

-- PoB's colour codes out of a text.
local function plain(text)
	return (tostring(text or ""):gsub("%^x%x%x%x%x%x%x", ""):gsub("%^%d", ""))
end

local RARITY = { NORMAL = "normal", MAGIC = "magic", RARE = "rare", UNIQUE = "unique", RELIC = "unique" }

-- An item for showing: its names, its lines as PoB reads them (ranges
-- applied) and whether PoB counts each line.
local function itemView(item)
	local lines, src = { }, { }
	local function add(list, kind)
		for _, m in ipairs(list or { }) do
			local line = m.line or ""
			if m.range then
				local ok, v = pcall(itemLib.applyRange, line, m.range, m.valueScalar)
				if ok and v then line = v end
			end
			line = plain(line)
			if line ~= "" and not itemLib.isZeroValueLine(line) then
				lines[#lines + 1] = {
					text = line, kind = kind,
					crafted = m.crafted and true or nil, fractured = m.fractured and true or nil,
					desecrated = m.desecrated and true or nil,
					-- PoB could not read (all of) this line: it is not (fully) in the numbers.
					uncounted = m.extra and true or nil,
				}
				src[#lines] = m
			end
		end
	end
	add(item.enchantModLines, "enchant")
	add(item.runeModLines, "rune")
	add(item.implicitModLines, "implicit")
	add(item.explicitModLines, "explicit")
	-- Tags, tiers and ranges (src/pob_gear.lua).
	if judge and judge.lineInfo then pcall(judge.lineInfo, item, lines, src) end
	local base = { }
	local a, w = item.armourData, item.weaponData and item.weaponData[1]
	if a then
		if num(a.Armour) > 0 then base[#base + 1] = { "Armour", num(a.Armour) } end
		if num(a.Evasion) > 0 then base[#base + 1] = { "Evasion", num(a.Evasion) } end
		if num(a.EnergyShield) > 0 then base[#base + 1] = { "Energy Shield", num(a.EnergyShield) } end
		if num(a.BlockChance) > 0 then base[#base + 1] = { "Block", string.format("%d%%", math.floor(num(a.BlockChance) + 0.5)) } end
	end
	local spirit = num(item.spiritValue) > 0 and num(item.spiritValue) or num(item.base and item.base.spirit)
	if spirit > 0 then base[#base + 1] = { "Spirit", spirit } end
	if w and num(w.TotalDPS) > 0 then
		for _, kind in ipairs({ "Physical", "Fire", "Cold", "Lightning", "Chaos" }) do
			if num(w[kind .. "Max"]) > 0 then base[#base + 1] = { kind .. " Damage", string.format("%d to %d", num(w[kind .. "Min"]), num(w[kind .. "Max"])) } end
		end
		if num(w.CritChance) > 0 then base[#base + 1] = { "Critical Hit Chance", string.format("%.2f%%", num(w.CritChance)) } end
		if num(w.AttackRate) > 0 then base[#base + 1] = { "Attacks per Second", string.format("%.2f", num(w.AttackRate)) } end
		base[#base + 1] = { "Weapon DPS", num(w.TotalDPS) }
	end
	local title = item.title or ""
	local baseName = item.baseName or ""
	if title == "" then title = item.name or baseName end
	return {
		name = plain(title), title = plain(item.title or ""), base = plain(baseName), rarity = RARITY[item.rarity or ""] or "normal",
		type = item.type or "", quality = num(item.quality), level = num(item.itemLevel),
		stats = base, lines = lines,
	}
end

local WORN = { ["Weapon 1"] = true, ["Weapon 2"] = true, ["Helmet"] = true, ["Body Armour"] = true, ["Gloves"] = true,
	["Boots"] = true, ["Amulet"] = true, ["Ring 1"] = true, ["Ring 2"] = true, ["Belt"] = true }

-- Whether PoB shows the slot now (the other weapon sets and the third ring
-- slot are there only at times).
local function slotShown(slot)
	if type(slot.shown) == "function" then
		local ok, v = pcall(slot.shown)
		return ok and v and true or false
	end
	return true
end

local function slotLabel(slot)
	if slot.nodeId then
		local node = build.spec.nodes[slot.nodeId]
		return "Jewel" .. ((node and node.dn and node.dn ~= "" and node.dn ~= "Jewel Socket") and (" · " .. node.dn) or "")
	end
	local name = slot.slotName
	if name == "Weapon 1" then return "Main hand" end
	if name == "Weapon 2" then return "Off hand" end
	return (name:gsub("^Weapon 1", "Main hand"):gsub("^Weapon 2", "Off hand"):gsub(" Swap$", " · set 2"):gsub(" Set 3$", " · set 3"))
end

-- The character's gear: every slot that holds something (and the main
-- slots when empty), with what the build loses without each piece.
function commands.items()
	if not loaded then error("no build") end
	local tab = build.itemsTab
	local calcFunc, base = build.calcsTab:GetMiscCalculator()
	local slots = { }
	for _, slot in ipairs(tab.orderedSlots) do
		local name = slot.slotName
		local item = slot.selItemId and slot.selItemId ~= 0 and tab.items[slot.selItemId] or nil
		local taken = not slot.nodeId or build.spec.allocNodes[slot.nodeId]
		local shown = slotShown(slot)
		-- The held weapon set's own slots show empty too, and a taken
		-- jewel socket.
		if taken and (item or ((WORN[name] or slot.weaponSet or slot.nodeId) and shown)) then
			local entry = { slot = name, label = slotLabel(slot) }
			if item then
				entry.item = itemView(item)
				local flask = name:match("^Flask") or name:match("^Charm")
				-- A flask or charm counts only while PoB has it switched on;
				-- another weapon set is not in the main skill's numbers.
				if flask then
					entry.active = tab.activeItemSet[name] and tab.activeItemSet[name].active and true or false
				elseif not shown then
					entry.other = true
				else
					local ok, out = pcall(calcFunc, { repSlotName = name, repItem = nil })
					if ok and out then entry.without = deltas(base, out) end
				end
			end
			slots[#slots + 1] = entry
		end
	end
	return { slots = slots }
end

-- The skill groups with their gems, and each group's damage as the main skill.
function commands.skills()
	if not loaded then error("no build") end
	local list = build.skillsTab.socketGroupList or { }
	local main = build.mainSocketGroup or 1
	local groups = { }
	for i, g in ipairs(list) do
		local gems = { }
		local active = false
		for _, gem in ipairs(g.gemList or { }) do
			local d = gem.gemData
			local effect = d and d.grantedEffect
			local support = effect and effect.support and true or false
			local on = gem.enabled ~= false
			if d and not support and on then active = true end
			local tint = ""
			if d and d.tags then
				tint = d.tags.strength and "str" or d.tags.dexterity and "dex" or d.tags.intelligence and "int" or ""
			end
			gems[#gems + 1] = {
				name = (d and d.name) or gem.nameSpec or "?", level = num(gem.level), quality = num(gem.quality),
				support = support, on = on, known = d ~= nil, attr = tint,
			}
		end
		local label = g.displayLabel or g.label or ""
		if label == "" and gems[1] then label = gems[1].name end
		-- The weapon set it is used in (0: every set), and whether that is
		-- given (a skill of a weapon's own, or one that reserves spirit).
		local tab = build.skillsTab
		local only = 0
		if not tab:IsSocketGroupInAllWeaponSets(g) then only = tab:GetSocketGroupWeaponSet(g) end
		groups[#groups + 1] = {
			index = i, label = plain(label), on = g.enabled ~= false, main = i == main,
			slot = g.slot or "", granted = (g.source or g.sourceItem or g.sourceNode) and true or false,
			inFull = g.includeInFullDPS and true or false, active = active, gems = gems, dps = 0,
			set = only, setFixed = (g.forcedBoth or tab:IsSocketGroupWeaponSetLocked(g)) and true or false,
		}
	end
	-- Each group's damage: PoB computes one main skill, so each takes a turn.
	local calcFunc, base = build.calcsTab:GetMiscCalculator()
	for _, entry in ipairs(groups) do
		if entry.active and entry.on then
			if entry.main then
				entry.dps = num(base.CombinedDPS)
			else
				local ok, out = pcall(calcFunc, { mainSocketGroup = entry.index })
				if ok and out then entry.dps = num(out.CombinedDPS) end
			end
		end
	end
	return { main = main, groups = groups }
end

-- Another group as the main skill (the planner's choice; PoB's file is not changed).
function commands.main(a)
	if not loaded then error("no build") end
	local list = build.skillsTab.socketGroupList or { }
	local n = tonumber(a.group) or 0
	if not list[n] then error("no such skill group") end
	build.mainSocketGroup = n
	build.modFlag = true
	build.buildFlag = true
	frame()
	return summary()
end

-- --------------------------------------------------- changing the skills

local function groupAt(n, own)
	local g = (build.skillsTab.socketGroupList or { })[tonumber(n) or 0]
	if not g then error("no such skill group") end
	if own and (g.source or g.sourceItem or g.sourceNode) then
		error("That skill comes from an item or the tree: it changes with them.")
	end
	return g
end

local function skillsChanged(group)
	if group then build.skillsTab:ProcessSocketGroup(group) end
	did("skills")
	frame()
	return summary()
end

-- A gem as PoB's own picker puts it in: at the level the character allows.
local function newGem(id, d)
	return {
		gemId = id, nameSpec = d.name, skillId = d.grantedEffectId, level = build.skillsTab:ProcessGemLevel(d),
		quality = 0, count = 1, enabled = true, enableGlobal1 = true, enableGlobal2 = true, corrupted = false, corruptLevel = 0,
	}
end

local function gemTint(d)
	local t = d.tags or { }
	return t.strength and "str" or t.dexterity and "dex" or t.intelligence and "int" or ""
end

-- The gems to pick from: skills, or supports (`support`). With `group`,
-- only the supports that work with that group's skill, each with what it
-- adds to the skill's damage, the best first (`price`). `text` is looked
-- for in names and tags.
function commands.gems(a, progress)
	if not loaded then error("no build") end
	local text = tostring(a.text or ""):lower()
	local support = a.support and true or false
	local index = tonumber(a.group) or 0
	local group = support and index > 0 and groupAt(index) or nil
	local skillsOf = group and group.displaySkillList or { }
	-- In PoE 2 a support can be socketed once on a character.
	local usedIn = { }
	for _, g in ipairs(build.skillsTab.socketGroupList or { }) do
		for _, gem in ipairs(g.gemList or { }) do
			local d = gem.gemData
			if d and d.grantedEffect and d.grantedEffect.support then
				usedIn[d.name] = g == group and "this skill" or plain(g.displayLabel or g.label or "another skill")
			end
		end
	end
	local list = { }
	for id, d in pairs(build.data.gems) do
		local e = d.grantedEffect
		if e and not e.fromItem and not e.fromTree and not d.uniqueTriggered and (e.support and true or false) == support
			and (text == "" or d.name:lower():find(text, 1, true) or (d.tagString or ""):lower():find(text, 1, true)) then
			local ok = true
			if group and skillsOf[1] then
				ok = false
				for _, skill in ipairs(skillsOf) do
					if calcLib.canGrantedEffectSupportActiveSkill(e, skill) then ok = true break end
				end
			end
			if ok then
				local need = e.levels and e.levels[1] and e.levels[1].levelRequirement or 1
				list[#list + 1] = {
					id = id, name = d.name, type = d.gemType or "", tags = d.tagString or "", attr = gemTint(d),
					need = need, used = usedIn[d.name] or "", lineage = e.isLineage and true or false,
				}
			end
		end
	end
	local priced = false
	if group and a.price and skillsOf[1] then
		local calcFunc, base = build.calcsTab:GetMiscCalculator()
		local over = { mainSocketGroup = index }
		local before = num((index == build.mainSocketGroup and base or calcFunc(over)).CombinedDPS)
		for i, entry in ipairs(list) do
			local inst = newGem(entry.id, build.data.gems[entry.id])
			inst.gemData = build.data.gems[entry.id]
			table.insert(group.gemList, inst)
			local ok, out = pcall(calcFunc, over)
			table.remove(group.gemList)
			entry.gain = ok and out and (num(out.CombinedDPS) - before) or 0
			if i % 8 == 0 then progress({ done = math.floor(i / #list * 100) }) end
		end
		table.sort(list, function(x, y)
			if x.gain ~= y.gain then return x.gain > y.gain end
			return x.name < y.name
		end)
		priced = true
	else
		table.sort(list, function(x, y) return x.name < y.name end)
	end
	local most = tonumber(a.most) or 80
	local total = #list
	for i = #list, most + 1, -1 do list[i] = nil end
	return { gems = list, total = total, priced = priced, support = support, group = index }
end

-- A gem into a skill group (`group`), or as a new skill (no group).
function commands.addgem(a)
	if not loaded then error("no build") end
	local id = tostring(a.gem or "")
	local d = build.data.gems[id]
	if not d then error("no such gem") end
	local tab = build.skillsTab
	local group
	if (tonumber(a.group) or 0) > 0 then
		group = groupAt(a.group, true)
	else
		group = { label = "", enabled = true, gemList = { } }
		table.insert(tab.socketGroupList, group)
	end
	table.insert(group.gemList, newGem(id, d))
	return skillsChanged(group)
end

local function dropGroup(n)
	local tab = build.skillsTab
	local g = table.remove(tab.socketGroupList, n)
	if tab.displayGroup == g then tab.displayGroup = nil end
	local main = build.mainSocketGroup or 1
	if main > n then main = main - 1 end
	build.mainSocketGroup = math.max(1, math.min(main, #tab.socketGroupList))
end

-- A gem out of its group; the group goes with its last gem.
function commands.dropgem(a)
	if not loaded then error("no build") end
	local n = tonumber(a.group) or 0
	local group = groupAt(n, true)
	local i = tonumber(a.index) or 0
	if not group.gemList[i] then error("no such gem") end
	table.remove(group.gemList, i)
	if #group.gemList == 0 then
		dropGroup(n)
		return skillsChanged(nil)
	end
	return skillsChanged(group)
end

-- A gem's level, quality, or whether it counts.
function commands.setgem(a)
	if not loaded then error("no build") end
	local group = groupAt(a.group, true)
	local gem = group.gemList[tonumber(a.index) or 0]
	if not gem then error("no such gem") end
	if a.level ~= nil then gem.level = math.min(math.max(math.floor(tonumber(a.level) or 1), 1), 40) end
	if a.quality ~= nil then gem.quality = math.min(math.max(math.floor(tonumber(a.quality) or 0), 0), 23) end
	if a.on ~= nil then gem.enabled = a.on and true or false end
	return skillsChanged(group)
end

-- The weapon set a skill is used in: 0 for every set, else that one only.
function commands.setgroup(a)
	if not loaded then error("no build") end
	local tab = build.skillsTab
	local group = groupAt(a.group, true)
	local set = math.floor(tonumber(a.set) or 0)
	local count = build.itemsTab:GetWeaponSetCount()
	if set < 0 or set > count then error("no such weapon set") end
	if tab:IsSocketGroupWeaponSetLocked(group) then error("That skill comes with a weapon: it is used in that weapon's set.") end
	if group.forcedBoth then error("That skill reserves spirit in every weapon set: it stays in all of them.") end
	if set > 0 and not tab:IsSocketGroupWeaponSetValid(group, set) then
		error("That skill cannot be used with the weapons of set " .. set .. ".")
	end
	for n = 1, 3 do group["set" .. n] = set == 0 or n == set end
	return skillsChanged(group)
end

function commands.dropgroup(a)
	if not loaded then error("no build") end
	groupAt(a.group, true)
	dropGroup(tonumber(a.group))
	return skillsChanged(nil)
end

-- An item copied in the game against what is worn: every slot it could go
-- in, with what changes if it replaces the piece there.
-- The skills that deal damage, as they stand in the build's list now:
-- { index, key, name }. The key names a skill across a weapon swap (a
-- weapon's own skill is another group then, at another place).
local function damageSkills()
	local out, seen = { }, { }
	for i, g in ipairs(build.skillsTab.socketGroupList or { }) do
		local first
		for _, gem in ipairs(g.gemList or { }) do
			local d = gem.gemData
			local effect = d and d.grantedEffect
			if d and gem.enabled ~= false and not (effect and effect.support) then first = first or d.name end
		end
		if first and g.enabled ~= false then
			local name = plain(g.displayLabel or (g.label ~= "" and g.label) or first)
			local key = name
			seen[key] = (seen[key] or 0) + 1
			if seen[key] > 1 then key = key .. " #" .. seen[key] end
			out[#out + 1] = { index = i, key = key, name = name }
		end
	end
	return out
end

-- What a copied item would change in each slot it fits. PoB computes one
-- main skill: `delta` is that skill's (or the build's Full DPS). `skills`
-- lets every skill that deals damage take its turn as the main one, before
-- and after (MN, 2026-12-30: an amulet with more cast speed and one skill
-- level less changed the main skill's figure by nothing and was called
-- "SELL IT" without a word on damage). `affinities`: what the swap does to
-- the worn jewels' Affinity steps.
function commands.compare(a)
	if not loaded then return { build = false } end
	local text = tostring(a.item or "")
	local ok, item = pcall(function() return new("Item"):Item(text) end)
	if not ok or not item or not item.base then error("The item could not be read.") end
	local tab = build.itemsTab
	local calcFunc, base = build.calcsTab:GetMiscCalculator()
	local mainIndex = build.mainSocketGroup or 1
	local function each(override)
		local got = { }
		for _, sk in ipairs(damageSkills()) do
			local o = { mainSocketGroup = sk.index }
			for k, v in pairs(override) do o[k] = v end
			local okCalc, out = pcall(calcFunc, o, false, nil, true)
			got[#got + 1] = { key = sk.key, name = sk.name, main = sk.index == mainIndex, dps = okCalc and out and num(out.CombinedDPS) or nil }
		end
		return got
	end
	local before = each({ })
	local slots = { }
	for _, slot in ipairs(tab.orderedSlots) do
		local name = slot.slotName
		local taken = not slot.nodeId or build.spec.allocNodes[slot.nodeId]
		if taken and slotShown(slot) and not name:match("^Flask") and not name:match("^Charm") and tab:IsItemValidForSlot(item, name) then
			local worn = slot.selItemId and slot.selItemId ~= 0 and tab.items[slot.selItemId] or nil
			local okCalc, out = pcall(calcFunc, { repSlotName = name, repItem = item })
			if okCalc and out then
				-- After that pass the list of skills is the one with the item worn.
				local after, skills, at = each({ repSlotName = name, repItem = item }), { }, { }
				for _, sk in ipairs(before) do
					at[sk.key] = #skills + 1
					skills[#skills + 1] = { name = sk.name, main = sk.main or nil, before = sk.dps or 0, failed = sk.dps == nil or nil, gone = true }
				end
				for _, sk in ipairs(after) do
					local row = at[sk.key] and skills[at[sk.key]]
					if row then
						row.gone, row.after = nil, sk.dps or 0
						if sk.dps == nil then row.failed = true end
					else
						skills[#skills + 1] = { name = sk.name, before = 0, after = sk.dps or 0, new = true, failed = sk.dps == nil or nil }
					end
				end
				for _, row in ipairs(skills) do row.after = row.after or 0 end
				local entry = {
					slot = name, label = slotLabel(slot), worn = worn and plain(worn.title or worn.name or "") or "", item = worn and itemView(worn) or nil,
					delta = deltas(base, out), skills = skills,
				}
				if judge and judge.affinityChange then
					local okA, list = pcall(judge.affinityChange, item, name)
					if okA then entry.affinities = list end
				end
				slots[#slots + 1] = entry
			end
		end
	end
	-- The build's own state again (a weapon tried on rebuilt the skills' list).
	pcall(calcFunc, { })
	return { build = true, item = itemView(item), slots = slots }
end

-- Puts a copied item on, in the slot named (one of `compare`'s): the
-- piece that was there stays in the build's list of items, unworn.
-- What a slot holds is taken off.
function commands.unwear(a)
	if not loaded then error("no build") end
	local tab = build.itemsTab
	local slot = tab.slots[tostring(a.slot or "")]
	if not slot or (slot.selItemId or 0) == 0 then error("Nothing is worn there.") end
	slot:SetSelItemId(0)
	tab:PopulateSlots()
	did("items")
	frame()
	return summary()
end

-- `replace`: the piece that was there leaves the build (an item's text
-- changed here, not another item).
function commands.wear(a)
	if not loaded then error("no build") end
	local tab = build.itemsTab
	local slot = tab.slots[tostring(a.slot or "")]
	local ok, item = pcall(function() return new("Item"):Item(tostring(a.item or "")) end)
	if not ok or not item or not item.base then error("The item could not be read.") end
	local taken = slot and (not slot.nodeId or build.spec.allocNodes[slot.nodeId])
	if not taken or not slotShown(slot) or not tab:IsItemValidForSlot(item, slot.slotName) then
		error("The item does not go there.")
	end
	local old = a.replace and (slot.selItemId or 0) ~= 0 and tab.items[slot.selItemId] or nil
	tab:AddItem(item, true)
	slot:SetSelItemId(item.id)
	if old then tab:DeleteItem(old, true) end
	tab:PopulateSlots()
	did("items")
	frame()
	return summary()
end

-- An item's text as Path of Building writes it (what its own "Edit" shows):
-- changed here and worn again, it is the item with other lines.
function commands.itemtext(a)
	if not loaded then error("no build") end
	local tab = build.itemsTab
	local slot = tab.slots[tostring(a.slot or "")]
	local item = slot and (slot.selItemId or 0) ~= 0 and tab.items[slot.selItemId] or nil
	if not item then return { text = "" } end
	local ok, raw = pcall(item.BuildRaw, item)
	return { text = plain(ok and raw or item.raw or "") }
end

-- The weapon set that is held (I or II; III where the build has one): its
-- weapons show, and the main skill is counted with them where it can be
-- used in that set.
function commands.weaponset(a)
	if not loaded then error("no build") end
	local tab = build.itemsTab
	local set = math.floor(tonumber(a.set) or 0)
	if set < 1 or set > tab:GetWeaponSetCount() then error("no such weapon set") end
	if tab.activeItemSet.weaponSet ~= set then
		tab.activeItemSet.weaponSet = set
		tab:PopulateSlots()
		did("items")
		frame()
	end
	return summary()
end

-- ------------------------------------------------------------ the config

-- Path of Building's own list of settings (the one its Config tab is built
-- from): sections, then each setting with its kind, label and choices.
local configOptions
local function configList()
	if not configOptions then configOptions = require("Modules.ConfigOptions") end
	return configOptions
end

local CONFIG_KIND = { check = "check", list = "list", count = "number", integer = "number", countAllowZero = "number", float = "number" }

local function configSet()
	local tab = build.configTab
	return tab.configSets[tab.activeConfigSetId]
end

-- A setting's note as plain text (PoB has a text or a function for it).
local function configTip(v)
	local tip = v.tooltip
	if type(tip) == "function" then
		local ok, text = pcall(tip, build.configTab.modList, build)
		tip = ok and text or nil
	end
	if type(tip) ~= "string" then return "" end
	return (plain(tip):gsub("\t", "  "):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- What a setting asks, in plain words, where PoB has no note of its own
-- (MN, 2026-12-23: every setting explained). "Recently" is 4 seconds.
local ASKS = {
	resistancePenalty = "The campaign takes this off your elemental resistances. After the campaign it is -60%.",
	usePowerCharges = "On: you hold all your Power Charges when you hit. They matter only to skills and passives that ask for them.",
	useFrenzyCharges = "On: you hold all your Frenzy Charges when you hit. They matter only to skills and passives that ask for them.",
	useEnduranceCharges = "On: you hold all your Endurance Charges. They matter only to skills and passives that ask for them.",
	conditionMoving = "On: you keep moving while you fight.",
	conditionFullMana = "On: your mana is always full.",
	conditionHighMana = "On: you always have a lot of mana left.",
	conditionFullEnergyShield = "On: your energy shield is full when it counts.",
	conditionHaveEnergyShield = "On: some energy shield is always left.",
	waitForMaxSeals = "On: you wait until the skill has all its seals before you use it.",
	conditionSprinting = "On: you sprint. Seldom true while you deal damage.",
	conditionFocused = "On: you are focused.",
	buffPhasing = "On: you walk through enemies (Phasing).",
	conditionLeechingLife = "On: your hits are giving you life back right now.",
	conditionLeechingEnergyShield = "On: your hits are giving you energy shield back right now.",
	conditionLeechingMana = "On: your hits are giving you mana back right now.",
	companionInPresence = "On: your companion is near you.",
	multiplierNearbyAlly = "How many allies stand near you.",
	multiplierNearbyCorpse = "How many corpses lie near you.",
	multiplierNearbyEnemies = "How many enemies stand near you in a usual fight. For a boss alone: 1.",
	multiplierNearbyRareOrUniqueEnemies = "How many of them are rare monsters or bosses. For a boss: 1.",
	conditionBlinded = "On: an enemy has blinded you.",
	conditionBurning = "On: you are burning.",
	conditionChilled = "On: you are chilled (slowed by cold).",
	conditionFrozen = "On: you are frozen.",
	conditionShocked = "On: you are shocked and take more damage.",
	conditionBleeding = "On: you are bleeding.",
	conditionPoisoned = "On: you are poisoned.",
	conditionOpeningBlow = "On: this is your first hit on that enemy.",
	conditionCritInPast8Sec = "On: you landed a critical hit in the last 8 seconds.",
	conditionSkillCritRecently = "On: one of your skills landed a critical hit in the last 4 seconds.",
	conditionNonCritRecently = "On: one of your hits in the last 4 seconds was not critical.",
	conditionKilledRecently = "On: you killed something in the last 4 seconds. True while clearing, seldom against a boss.",
	conditionMinionsKilledRecently = "On: your minions killed something in the last 4 seconds.",
	conditionMinionsDiedRecently = "On: one of your minions died in the last 4 seconds.",
	conditionFrozenEnemyRecently = "On: you froze an enemy in the last 4 seconds.",
	conditionChilledEnemyRecently = "On: you chilled an enemy in the last 4 seconds. Cold hits do that.",
	conditionShatteredEnemyRecently = "On: you shattered a frozen enemy in the last 4 seconds.",
	conditionIgnitedEnemyRecently = "On: you set an enemy on fire in the last 4 seconds.",
	conditionShockedEnemyRecently = "On: you shocked an enemy in the last 4 seconds. Lightning hits do that.",
	conditionStunnedEnemyRecently = "On: you stunned an enemy in the last 4 seconds.",
	conditionPinnedEnemyRecently = "On: you pinned an enemy in the last 4 seconds.",
	conditionStunnedRecently = "On: you were stunned in the last 4 seconds.",
	conditionShapeshifted = "On: you fight in an animal's shape.",
	conditionShapeshiftToAnimal = "On: you took an animal's shape in the last 4 seconds.",
	conditionShapeshiftToHuman = "On: you turned human again in the last 4 seconds.",
	conditionInfusionConsumedRecently = "On: a skill of yours used up an elemental infusion in the last 4 seconds. True if you pick up infusions all the time.",
	conditionInDodgeRoll = "On: you are rolling.",
	conditionBeenHitRecently = "On: an enemy hit you in the last 4 seconds.",
	multiplierBeenHitRecently = "How often enemies hit you in the last 4 seconds.",
	conditionBeenHitByAttackRecently = "On: an attack (not a spell) hit you in the last 4 seconds.",
	conditionBeenCritRecently = "On: a critical hit struck you in the last 4 seconds.",
	conditionGainedPowerChargeRecently = "On: you gained a Power Charge in the last 4 seconds.",
	conditionGainedFrenzyChargeRecently = "On: you gained a Frenzy Charge in the last 4 seconds.",
	conditionBlockedRecently = "On: you blocked a hit in the last 4 seconds.",
	conditionActiveBlockedRecently = "On: you blocked with a raised shield in the last 4 seconds.",
	conditionParriedRecently = "On: you parried in the last 4 seconds.",
	conditionDodgeRolledRecently = "On: you rolled in the last 4 seconds.",
	conditionEnergyShieldRechargeRecently = "On: your energy shield began to recharge in the last 4 seconds.",
	conditionUsedSkillRecently = "On: you used a skill in the last 4 seconds. Nearly always true.",
	multiplierSkillUsedRecently = "How many skills you used in the last 4 seconds.",
	conditionCastLast1Seconds = "On: you cast a spell within the last second.",
	conditionTriggeredSkillRecently = "On: a skill went off by itself (triggered) in the last 4 seconds.",
	conditionCursedEnemyRecently = "On: you cursed an enemy in the last 4 seconds.",
	conditionCastMarkRecently = "On: you marked an enemy in the last 4 seconds.",
	conditionReloadedRecently = "On: you reloaded your crossbow in the last 4 seconds.",
	multiplierManaSpentRecently = "How much mana you spent in the last 4 seconds.",
	multiplierLifeSpentRecently = "How much life you spent in the last 4 seconds.",
	conditionAtCloseRange = "On: you stand right in front of the enemy.",
	conditionEnemyFullLife = "On: the enemy still has all its life. Only true for the first hit.",
	conditionEnemyLowLife = "On: the enemy has little life left (35% or less).",
	conditionEnemyStunned = "On: the enemy is stunned.",
	conditionEnemyBleeding = "On: the enemy bleeds.",
	conditionEnemyPoisoned = "On: the enemy is poisoned.",
	conditionEnemyHindered = "On: the enemy is hindered (slowed).",
	conditionEnemyTaunted = "On: the enemy is taunted.",
	conditionEnemyBurning = "On: the enemy burns.",
	conditionEnemyChilled = "On: the enemy is chilled (slowed by cold). Your cold hits or ground effects do that.",
	conditionEnemyFrozen = "On: the enemy is frozen. For a boss only now and then.",
	conditionEnemyElectrocuted = "On: the enemy is electrocuted.",
	conditionEnemyHaveEnergyShield = "On: the enemy has energy shield.",
	enemyConditionHitByFireDamage = "On: fire damage has hit the enemy.",
	enemyConditionHitByColdDamage = "On: cold damage has hit the enemy.",
	enemyConditionHitByLightningDamage = "On: lightning damage has hit the enemy.",
	skillChainCount = "How often the shot has already chained to another enemy.",
	skillForkCount = "How often the shot has already forked.",
	skillPierceCount = "How many enemies the shot has already gone through.",
}

-- The settings that matter for this build (PoB shows a setting only when
-- the build has what it is about, or when it was changed), by section.
local function configView()
	local tab = build.configTab
	local set = configSet()
	local sections, changed = { }, 0
	local section, si, ci, heading = nil, 0, 0, nil
	for _, v in ipairs(configList()) do
		if v.section then
			si, ci, heading = si + 1, 0, nil
			section = { name = v.section, options = { }, changed = 0 }
			sections[#sections + 1] = section
		elseif section then
			ci = ci + 1
			if not v.var then
				-- A skill's own heading ("Arc:") over its settings.
				local c = tab.sectionList[si] and tab.sectionList[si].varControlList[ci]
				heading = nil
				if v.label and c and c.IsShown and c:IsShown() then heading = (plain(v.label):gsub(":%s*$", "")) end
			else
				local kind = CONFIG_KIND[v.type or ""]
				local c = tab.varControls[v.var]
				if kind and c and c:IsShown() then
					local cur = set.input[v.var]
					local def = tab:GetDefaultState(v.var, type(cur))
					local o = {
						var = v.var, kind = kind, label = (plain(v.label or v.var):gsub(":%s*$", "")),
						group = heading, tip = configTip(v), asks = ASKS[v.var],
						changed = cur ~= nil and cur ~= def or nil,
					}
					if kind == "check" then o.advice = judge.advise(v.var) end
					if kind == "check" then
						o.value = cur and true or false
					elseif kind == "number" then
						if type(cur) == "number" then o.value = cur end
						local ph = set.placeholder[v.var]
						if type(ph) == "number" then o.usual = ph end
						o.whole = v.type ~= "float"
						o.least = v.type == "count" and 0 or nil
					else
						local at = 1
						o.choices = { }
						for i, e in ipairs(v.list or { }) do
							o.choices[i] = (plain(e.label):gsub("%s*\n%s*", ", "))
							if cur ~= nil and e.val == cur then at = i end
						end
						if cur == nil then
							for i, e in ipairs(v.list or { }) do
								if e.val == def then at = i break end
							end
						end
						o.value = at
					end
					if o.changed then
						changed = changed + 1
						section.changed = section.changed + 1
					end
					section.options[#section.options + 1] = o
				end
			end
		end
	end
	-- The campaign's rewards: what each gives as a note under it, or its
	-- choices in a list.
	section = { name = questSection, options = { }, changed = 0 }
	for _, q in ipairs(quests()) do
		local at, options = questTaken(q), questChoice(q)
		local o = { var = q.var, label = q.label, tip = "", kind = options and "list" or "check" }
		if options then
			o.choices = { "Nothing" }
			for i, option in ipairs(options) do o.choices[i + 1] = table.concat(option.stats or option.sd or { }, ", ") end
			o.value = at + 1
		else
			o.note = table.concat(q.base.stats or q.base.sd or { }, " · ")
			o.value = at > 0
		end
		if at ~= (q.usual and 1 or 0) then
			o.changed = true
			changed = changed + 1
			section.changed = section.changed + 1
		end
		section.options[#section.options + 1] = o
	end
	sections[#sections + 1] = section
	local shown = { }
	for _, s in ipairs(sections) do
		if #s.options > 0 then shown[#shown + 1] = s end
	end
	return { sections = shown, changed = changed }
end

function commands.config()
	if not loaded then error("no build") end
	return configView()
end

-- What each switch brings this build: its numbers with it on against those
-- with it off (MN, 2026-12-23). The settings are left as they were.
function commands.configworth(a, progress)
	if not loaded then error("no build") end
	local tab = build.configTab
	local input = configSet().input
	local asked = tostring(a.section or "")
	local list = { }
	for _, s in ipairs(configView().sections) do
		if s.name == asked and asked ~= questSection then
			for _, o in ipairs(s.options) do
				if o.kind == "check" then list[#list + 1] = o end
			end
		end
	end
	local _, now = build.calcsTab:GetMiscCalculator()
	local worth = { }
	local err
	for i, o in ipairs(list) do
		local was = input[o.var]
		input[o.var] = not o.value
		local ok, res = pcall(function()
			tab:BuildModList()
			wipeGlobalCache()
			-- PoB keeps its calculator until the next frame: a new one.
			local _, other = build.calcsTab.calcs.getMiscCalculator(build)
			return o.value and deltas(other, now) or deltas(now, other)
		end)
		input[o.var] = was
		if ok then worth[o.var] = res else err = err or res end
		progress({ done = math.floor(i / #list * 100) })
	end
	tab:BuildModList()
	build.buildFlag = true
	frame()
	collectgarbage()
	if err and next(worth) == nil then error(err) end
	return { section = asked, worth = worth }
end

-- What a setting is when nothing was chosen (as PoB's Config tab starts).
local function configDefault(v)
	if v.type == "list" then
		local e = v.list and v.list[v.defaultIndex or 1]
		if v.defaultIndex and e then return e.val end
		return v.defaultState
	end
	return v.defaultState
end

-- One setting changed (a check, a number or nothing for PoB's usual
-- value, a choice by its place in the list), or a section back to how PoB
-- starts it.
function commands.setconfig(a)
	if not loaded then error("no build") end
	-- A quest's reward is a point of the tree.
	local quest = tostring(a.var or ""):sub(1, 5) == "quest"
	if quest or (a.reset and a.section == questSection) then
		local any, known = false, false
		for _, q in ipairs(quests()) do
			local at
			if a.reset then at = q.usual and 1 or 0
			elseif q.var == a.var then
				if questChoice(q) then at = (tonumber(a.value) or 0) - 1 else at = a.value and 1 or 0 end
				if at < 0 then error("no such choice") end
			end
			if at then
				known = true
				if questSet(q, at) then any = true end
			end
		end
		if not known then error("no such setting") end
		if not any and a.reset then error("Nothing there was changed.") end
		if any then
			did("tree")
			frame()
		end
		local b = summary()
		b.config = configView()
		return b
	end
	local tab = build.configTab
	local input = configSet().input
	if a.on then
		-- Several switches on at once (the ones CONFIG advises), one undo.
		local any = false
		for _, v in ipairs(configList()) do
			for _, var in ipairs(a.on) do
				if v.var == var and v.type == "check" and not input[var] then input[var], any = true, true end
			end
		end
		if not any then error("They are all on already.") end
	elseif a.reset then
		local name, inside, any = tostring(a.section or ""), false, false
		for _, v in ipairs(configList()) do
			if v.section then
				inside = v.section == name
			elseif inside and v.var and CONFIG_KIND[v.type or ""] then
				local def = configDefault(v)
				if input[v.var] ~= def then
					input[v.var] = def
					any = true
				end
			end
		end
		if not any then error("Nothing there was changed.") end
	else
		local var, v = tostring(a.var or ""), nil
		for _, o in ipairs(configList()) do
			if o.var == var then v = o break end
		end
		local kind = v and CONFIG_KIND[v.type or ""]
		if not kind then error("no such setting") end
		local was = input[var]
		if kind == "check" then
			input[var] = a.value and true or false
			if was == nil then was = false end
		elseif kind == "list" then
			local e = v.list and v.list[tonumber(a.value) or 0]
			if not e then error("no such choice") end
			input[var] = e.val
		else
			local n = tonumber(a.value)
			if n and n == n then
				if v.type ~= "float" then n = math.floor(n + 0.5) end
				if v.type == "count" then n = math.max(n, 0) end
				n = math.min(math.max(n, -9999999), 9999999)
				input[var] = n
			else
				input[var] = nil
			end
		end
		-- Nothing new: no step for undo.
		if input[var] == was then
			local b = summary()
			b.config = configView()
			return b
		end
	end
	tab:UpdateControls()
	tab:BuildModList()
	did("config")
	frame()
	local b = summary()
	b.config = configView()
	return b
end

-- ------------------------------------------------------- getting stronger

-- What "stronger" means: damage, toughness (PoB's effective hit pool) or
-- both. PoB's own weights for its trade search.
local function goalWeights(goal)
	local w = { }
	if goal ~= "defence" then w[#w + 1] = { stat = "FullDPS", label = "Full DPS", weightMult = 1 } end
	if goal ~= "damage" then w[#w + 1] = { stat = "TotalEHP", label = "Effective Hit Pool", weightMult = 1 } end
	return w
end

-- PoB's calculator for "stronger": beside the main skill it computes the
-- other skills that count and how fast the build freezes (pob_judge.lua's
-- `counted`), each as the main skill in turn; `worth` reads them from `gc`.
-- The third answer, given back in, keeps the same skills over a long search.
-- With `ratios` (what a change did to each other skill, kept from an earlier
-- calculation) only the main skill is computed: for the many tries of a search.
goalCalculator = function(counted)
	local calcFunc, base = build.calcsTab:GetMiscCalculator()
	if not counted then
		local ok, list = pcall(judge.counted)
		counted = ok and list or { skills = { } }
	end
	if #counted.skills == 0 and not counted.freeze then return calcFunc, base, counted end
	local groups = build.skillsTab.socketGroupList
	local function other(s, over)
		local g = groups[s.group]
		local with, was = { }, g.mainActiveSkill
		for k, v in pairs(over or { }) do with[k] = v end
		with.mainSocketGroup = s.group
		g.mainActiveSkill = s.at
		local fine, out = pcall(calcFunc, with)
		g.mainActiveSkill = was
		return fine and out or { }
	end
	local function more(over)
		local gc = { }
		for i, s in ipairs(counted.skills) do
			local out = other(s, over)
			gc[i] = num(out.CombinedDPS)
			if counted.freeze == s then gc.freeze = num(out.FreezeBuildupAvg) end
		end
		return gc
	end
	local function run(over, ratios)
		local out = calcFunc(over)
		if ratios then
			out.gc = { }
			for k, v in pairs(base.gc) do out.gc[k] = v * (ratios[k] or 1) end
			return out
		end
		out.gc = more(over)
		if counted.freeze and not out.gc.freeze then
			out.gc.freeze = counted.freeze.main and num(out.FreezeBuildupAvg) or num(other(counted.freeze, over).FreezeBuildupAvg)
		end
		return out
	end
	base.gc = run({ }).gc
	return run, base, counted
end

-- What a change did to the other skills that count, as `run`'s `ratios`.
local function gcRatios(base, out)
	if not (base.gc and out.gc) then return nil end
	local ratios = { }
	for k, v in pairs(base.gc) do ratios[k] = v > 0 and num(out.gc[k]) / v or 1 end
	return ratios
end

local function bothRatios(a, b)
	if not (a and b) then return a or b end
	local ratios = { }
	for k, v in pairs(a) do ratios[k] = v * (b[k] or 1) end
	return ratios
end

-- The damage side of a change, in percent: the mean over the skills that
-- count, and how fast the build freezes when it lives on that.
local function damageGain(base, out)
	local function gain(after, before)
		if before > 0 then return (after / before - 1) * 100 end
		return after > 0 and 100 or 0
	end
	local sum, n = gain(dps(out), dps(base)), 1
	if base.gc and out.gc then
		for i, v in ipairs(base.gc) do sum, n = sum + gain(num(out.gc[i]), v), n + 1 end
		if num(base.gc.freeze) > 0 then sum, n = sum + gain(num(out.gc.freeze), base.gc.freeze), n + 1 end
	end
	return sum / n
end

-- A change's worth for the goal: percent of what the build has now (for
-- both, the mean of the two).
local function worth(base, out, goal)
	local function gain(after, before)
		if before > 0 then return (after / before - 1) * 100 end
		return after > 0 and 100 or 0
	end
	local d = damageGain(base, out)
	local e = gain(num(out.TotalEHP), num(base.TotalEHP))
	if goal == "damage" then return d end
	if goal == "defence" then return e end
	return (d + e) / 2
end

-- PoB's own trade search maker (its mod list for the trade site comes
-- packaged: Data/QueryMods.lua) and its reader of the site's listings.
-- Neither connects anywhere here: the app sends the search, on a click.
local generator, requests, tradeMods

local function tradeGenerator()
	if not generator then
		generator = new("TradeQueryGenerator"):TradeQueryGenerator({ itemsTab = build.itemsTab })
		tradeMods = { }
		for _, kind in pairs(generator.modData or { }) do
			for _, entry in pairs(kind) do
				if type(entry) == "table" and entry.tradeMod then tradeMods[entry.tradeMod.id] = entry end
			end
		end
	end
	generator.itemsTab = build.itemsTab
	return generator
end

local STATUS = { securable = 1, available = 2, onlineleague = 3, online = 4, any = 5 }

-- The mods that would bring the most in a slot (each at a middle roll, on
-- an empty item of the worn kind), and PoB's weighted search for them.
function commands.slotmods(a, progress)
	if not loaded then error("no build") end
	local tab = build.itemsTab
	local slot = tab.slots[tostring(a.slot or "")]
	if not slot or slot.nodeId then error("no such slot") end
	local goal = tostring(a.goal or "damage")
	local gen = tradeGenerator()
	local query, why
	gen.requesterCallback = function(_, q, err) query, why = q, err end
	gen.requesterContext = { }
	gen.tradeTypeIndex = STATUS[tostring(a.status or "")] or 1
	gen.lastMaxPrice, gen.lastMaxPriceTypeIndex, gen.lastMaxLevel = nil, nil, nil
	local options = {
		statWeights = goalWeights(goal), includeCorrupted = false, includeRunes = false, includeMirrored = true,
		jewelType = "Base", maxLevel = build.characterLevel or 100,
	}
	if (tonumber(a.maxPrice) or 0) > 0 then
		options.maxPrice = tonumber(a.maxPrice)
		options.maxPriceType = tostring(a.currency or "exalted")
	end
	progress({ done = 0 })
	-- PoB notes every mod it cannot try in its console: not into the app's log.
	local say = ConPrintf
	ConPrintf = function() end
	local ok, err = pcall(function()
		gen:StartQuery(slot, options)
		if not gen.calcContext.co then error("PoB has no trade search for what is worn there.") end
		local steps = 0
		while gen.calcContext.co do
			gen:OnFrame()
			steps = steps + 1
			if steps % 4 == 0 then progress({ done = math.min(95, steps) }) end
		end
	end)
	ConPrintf = say
	collectgarbage()
	if not ok then error(err, 0) end
	local parts = #options.statWeights
	local mods = { }
	local seen = { }
	local best = { }
	for _, w in ipairs(gen.modWeights or { }) do
		if #mods >= (tonumber(a.most) or 12) then break end
		local entry = tradeMods[w.tradeModId]
		local value = math.floor((w.weight ~= 0 and w.meanStatDiff / w.weight or 0) + 0.5)
		local text = entry and entry.tradeMod.text or w.tradeModId
		local sign = entry and entry.usePositiveSign and value >= 0 and not text:find("+#", 1, true) and "+" or ""
		text = text:gsub("#", function() return sign .. tostring(value) end, 1):gsub(" %(Local%)", "")
		local kind = entry and entry.tradeMod.type or "explicit"
		mods[#mods + 1] = { id = w.tradeModId, text = text, kind = kind, worth = w.meanStatDiff / 10 / parts }
		-- A good rare of this kind: the four best different mods it can roll.
		local stat = w.tradeModId:match("stat_(%d+)") or w.tradeModId
		if kind == "explicit" and not seen[stat] and #best < 4 then
			seen[stat] = true
			best[#best + 1] = text
		end
	end
	local worn = slot.selItemId and slot.selItemId ~= 0 and tab.items[slot.selItemId] or nil
	-- What such a piece would change against the worn one.
	local ideal = json.null
	if worn and worn.baseName and #best > 0 then
		local ok, item = pcall(function()
			return new("Item"):Item("Rarity: RARE\nStat Tester\n" .. worn.baseName .. "\n" .. table.concat(best, "\n"))
		end)
		if ok and item and item.base then
			local calcFunc, base = goalCalculator()
			local okCalc, out = pcall(calcFunc, { repSlotName = slot.slotName, repItem = item })
			if okCalc and out then ideal = { lines = best, delta = deltas(base, out), worth = worth(base, out, goal) } end
		end
	end
	return {
		slot = slot.slotName, label = slotLabel(slot), goal = goal, worn = worn and plain(worn.title or worn.name or "") or "",
		mods = mods, ideal = ideal, error = why or json.null,
		-- As PoB sends it: the filters, best weighted sum first.
		query = query and not why and json.encode({ query = query, sort = { ["statgroup.0"] = "desc" } }) or json.null,
	}
end

-- The trade site's listings (the answers of its fetch call, as the app got
-- them) read by PoB's own code and tried in the slot against what is worn.
function commands.offers(a)
	if not loaded then error("no build") end
	local tab = build.itemsTab
	local slot = tab.slots[tostring(a.slot or "")]
	if not slot then error("no such slot") end
	local goal = tostring(a.goal or "damage")
	requests = requests or new("TradeQueryRequests"):TradeQueryRequests()
	local listed = { }
	for _, body in ipairs(a.bodies or { }) do
		requests:FetchResultBlock("", function(list)
			for _, entry in ipairs(list or { }) do listed[#listed + 1] = entry end
		end)
		-- PoB queued the call for its own sender: answered here with what the app fetched.
		local call = table.remove(requests.requestQueue["fetch"])
		pcall(call.callback, tostring(body), nil)
	end
	local calcFunc, base = goalCalculator()
	local offers = { }
	for _, entry in ipairs(listed) do
		local ok, item = pcall(function() return new("Item"):Item(entry.item_string) end)
		if ok and item and item.base and tab:IsItemValidForSlot(item, slot.slotName) then
			local okCalc, out = pcall(calcFunc, { repSlotName = slot.slotName, repItem = item })
			if okCalc and out then
				offers[#offers + 1] = {
					id = entry.id, amount = num(entry.amount), currency = tostring(entry.currency or ""),
					seller = tostring(entry.trader or ""), item = itemView(item), text = entry.item_string,
					delta = deltas(base, out), worth = worth(base, out, goal),
				}
			end
		end
	end
	table.sort(offers, function(x, y) return x.worth > y.worth end)
	return { slot = slot.slotName, goal = goal, read = #listed, offers = offers }
end

-- What a rebuild must not break: the attributes the gear and gems need,
-- and what is reserved.
local function broken(base, out)
	for _, k in ipairs({ "Str", "Dex", "Int" }) do
		if num(out[k]) < num(out["Req" .. k]) and num(base[k]) >= num(base["Req" .. k]) then return true end
	end
	for _, k in ipairs({ "ManaUnreserved", "SpiritUnreserved", "LifeUnreserved" }) do
		if num(out[k]) < 0 and num(base[k]) >= 0 then return true end
	end
	return num(out.EffectiveMovementSpeedMod) < num(base.EffectiveMovementSpeedMod) - 1e-6
end

-- The side the goal does not look at may give way a little, not more.
local function tooDear(origin, out, goal)
	if goal == "damage" then return num(out.TotalEHP) < num(origin.TotalEHP) * 0.98 end
	if goal == "defence" then return damageGain(origin, out) < -2 end
	return false
end

local function plainNode(node)
	return not node.ascendancyName and node.type ~= "ClassStart" and node.type ~= "AscendClassStart" and not node.isFreeAllocate
end

local function signature(spec)
	local ids = { }
	for id in pairs(spec.allocNodes) do ids[#ids + 1] = id end
	table.sort(ids)
	return table.concat(ids, ",")
end

-- The last rebuild worked out (`retree`), for `applytree`.
local treePlan

-- Each calculation leaves some MB of garbage: given back every two
-- hundred, so a long search does not grow the engine by hundreds of MB
-- (measured: 700 MB without, 300 with, for a third more time).
local calcs = 0
local function tidy()
	calcs = calcs + 1
	if calcs % 200 == 0 then collectgarbage() end
end

-- A better tree with the same points: the weakest ends given back, the
-- strongest points near the tree taken instead, one swap after another,
-- each computed by PoB. `points` is how many points may be given back
-- (what a respec costs); points not yet spent are spent first.
function commands.retree(a, progress)
	if not loaded then error("no build") end
	local spec = build.spec
	local goal = tostring(a.goal or "both")
	local budget = math.max(0, math.min(math.floor(tonumber(a.points) or 10), 40))
	-- What must stay: points the person locked, the notables they have, and
	-- the resistances as they are.
	local locked = { }
	for _, id in ipairs(a.keep or { }) do locked[tonumber(id) or 0] = true end
	-- A point PoB has no number for would look free to give back: it stays,
	-- unless it is known to do nothing.
	local kept, unseen = { }, { }
	do
		local calcFunc, base = build.calcsTab:GetMiscCalculator()
		for id, node in pairs(spec.allocNodes) do
			if plainNode(node) and judge.unseen(node, calcFunc, base) then
				unseen[id] = true
				if node.type == "Notable" or node.type == "Keystone" then kept[#kept + 1] = plain(node.dn or "") end
			end
		end
		table.sort(kept)
	end
	local function stays(n) return locked[n.id] or unseen[n.id] or a.notables and (n.type == "Notable" or n.type == "Keystone") end
	local function resistFalls(from, out)
		if not a.resists then return false end
		for _, k in ipairs({ "FireResist", "ColdResist", "LightningResist", "ChaosResist" }) do
			if num(out[k]) < num(from[k]) - 0.01 then return true end
		end
		return false
	end
	local before = signature(spec)
	local saved = spec:CreateUndoState()
	local mode = spec.allocMode
	spec.allocMode = 0
	local _, origin, counted = goalCalculator()
	local steps = { }
	local spent = 0
	local had = { }
	for id in pairs(spec.allocNodes) do had[#had + 1] = id end
	local final, total
	-- What each change does to the other skills that count is computed once.
	local known, ratiosOf = { }, { }
	local ok, err = pcall(function()
		for round = 1, 60 do
			local calcFunc, base = goalCalculator(counted)
			local used, _, _, _, w1, w2, w3 = spec:CountAllocNodes()
			-- A weapon set's points cost what its fullest set holds.
			local free = math.max(0, pointsAllowed(base) - (used - w1 - w2 - w3) - math.max(w1, w2, w3))
			if spent >= budget and free == 0 then break end
			-- The ends that could be given back (up to three points at once).
			local outs = { }
			if spent < budget then
				for _, node in pairs(spec.allocNodes) do
					local deps = node.depends or { }
					if plainNode(node) and #deps >= 1 and #deps <= math.min(3, budget - spent) and deps[1] == node then
						local set, fine = { }, true
						for _, n in ipairs(deps) do
							set[n] = true
							if not plainNode(n) or stays(n) or (n.allocMode or 0) ~= 0
								or (n.type == "Socket" and (spec.jewels[n.id] or 0) ~= 0) then fine = false end
						end
						if fine then
							local key = "out" .. node.id .. "/" .. #deps
							local okCalc, out = pcall(calcFunc, { removeNodes = set }, ratiosOf[key])
							if okCalc and out then
								ratiosOf[key] = ratiosOf[key] or gcRatios(base, out)
								outs[#outs + 1] = { node = node, n = #deps, set = set, worth = worth(base, out, goal), ratios = ratiosOf[key] }
							end
							tidy()
						end
					end
				end
				table.sort(outs, function(x, y)
					local a, b = x.worth / x.n, y.worth / y.n
					if a ~= b then return a > b end
					return x.node.id < y.node.id
				end)
			end
			-- The points near the tree that would bring something. A point's
			-- worth changes little from one swap to the next: what was
			-- computed is kept while its way stays the same, the thirty
			-- best are computed anew each round, and all of them every
			-- fourth round.
			local ins = { }
			local reach = math.min(4, free + math.min(3, budget - spent))
			local function price(entry)
				local okCalc, out = pcall(calcFunc, { addNodes = entry.set }, ratiosOf[entry.key])
				if okCalc and out then ratiosOf[entry.key] = ratiosOf[entry.key] or gcRatios(base, out) end
				entry.worth = okCalc and out and worth(base, out, goal) or 0
				entry.old = false
				known[entry.node.id] = { key = entry.key, worth = entry.worth }
				tidy()
			end
			for _, node in pairs(spec.nodes) do
				local path = node.path
				if not node.alloc and path and #path <= reach and plainNode(node) and node.type ~= "Socket" then
					local set, fine, ids = { }, true, { }
					for _, n in ipairs(path) do
						set[n] = true
						ids[#ids + 1] = n.id
						if not plainNode(n) then fine = false end
					end
					if fine then
						local entry = { node = node, n = #path, set = set, path = path, key = table.concat(ids, ",") }
						local was = known[node.id]
						if round % 4 == 1 or not was or was.key ~= entry.key then
							price(entry)
						else
							entry.worth, entry.old = was.worth, true
						end
						if entry.worth > 0 then ins[#ins + 1] = entry end
					end
				end
			end
			local function byWorth(x, y)
				local a, b = x.worth / x.n, y.worth / y.n
				if a ~= b then return a > b end
				return x.node.id < y.node.id
			end
			table.sort(ins, byWorth)
			for i = 1, math.min(#ins, 30) do
				if ins[i].old then price(ins[i]) end
			end
			table.sort(ins, byWorth)
			-- The best move: free points spent, or an end swapped for a better point.
			local best
			for i = 1, math.min(#ins, 10) do
				local add = ins[i]
				for j = 0, math.min(#outs, 6) do
					local take = outs[j]
					local room = free + (take and take.n or 0)
					if add.n <= room and (take or add.n <= free) then
						-- The new point must hang on what stays.
						local held = not take
						if take then
							for _, n in ipairs(add.path) do
								for _, other in ipairs(n.linked or { }) do
									if other.alloc and not take.set[other] then held = true end
								end
							end
						end
						if held then
							local okCalc, out = pcall(calcFunc, { addNodes = add.set, removeNodes = take and take.set or nil }, bothRatios(ratiosOf[add.key], take and take.ratios))
							if okCalc and out and not broken(base, out) and not tooDear(origin, out, goal) and not resistFalls(origin, out) then
								-- The first of equals wins: the same answer every time.
								local w = worth(base, out, goal)
								if not best or w > best.worth + 1e-9 then best = { add = add, take = take, worth = w, delta = deltas(base, out) } end
							end
						end
					end
				end
			end
			if not best or best.worth < 0.05 then break end
			local step = { out = { }, into = { }, worth = best.worth, delta = best.delta }
			if best.take then
				for _, n in ipairs(best.take.node.depends) do step.out[#step.out + 1] = { id = n.id, name = n.dn or "" } end
				spec:DeallocNode(best.take.node)
				spent = spent + best.take.n
			end
			local target = best.add.node
			for _, n in ipairs(target.path or { }) do step.into[#step.into + 1] = { id = n.id, name = n.dn or "" } end
			allocate(spec, target, a.attribute)
			if not target.alloc then error("the tree did not take the point") end
			build.buildFlag = true
			frame()
			steps[#steps + 1] = step
			progress({ done = math.min(95, math.floor(spent / math.max(budget, 1) * 100)), steps = #steps })
		end
		local _, after = goalCalculator(counted)
		final = { state = spec:CreateUndoState(), alloc = { } }
		for id in pairs(spec.allocNodes) do final.alloc[#final.alloc + 1] = id end
		total = { delta = deltas(origin, after), worth = worth(origin, after, goal) }
	end)
	-- The build itself is left as it was: the rebuild is only a proposal.
	spec:RestoreUndoState(saved)
	spec.allocMode = mode
	build.buildFlag = true
	frame()
	collectgarbage()
	if not ok then error(err) end
	treePlan = #steps > 0 and { before = before, state = final.state } or nil
	return { goal = goal, points = budget, moved = spent, before = had, steps = steps, alloc = final.alloc, delta = total.delta, worth = total.worth, kept = kept }
end

-- Makes the rebuild last worked out the build's tree (one step to undo).
function commands.applytree()
	if not loaded then error("no build") end
	local spec = build.spec
	if not treePlan or treePlan.before ~= signature(spec) then
		treePlan = nil
		error("The tree changed since: work it out again.")
	end
	spec:RestoreUndoState(treePlan.state)
	treePlan = nil
	return treeChanged()
end

-- For each skill that deals damage: the support that brings least, the
-- fitting supports not yet used that would bring most, and the best swap,
-- each tried in PoB.
function commands.resupport(a, progress)
	if not loaded then error("no build") end
	local list = build.skillsTab.socketGroupList or { }
	local calcFunc = build.calcsTab:GetMiscCalculator()
	local level = build.characterLevel or 1
	-- In PoE 2 a support can be socketed once on a character.
	local taken = { }
	for _, g in ipairs(list) do
		for _, gem in ipairs(g.gemList or { }) do
			local d = gem.gemData
			if d and d.grantedEffect and d.grantedEffect.support then taken[d.name] = true end
		end
	end
	-- The main skill chooses first, then the others by their damage: a
	-- support proposed for one skill is not proposed for the next.
	local order = { }
	for i, g in ipairs(list) do
		local skillsOf = g.displaySkillList or { }
		local own = not (g.source or g.sourceItem or g.sourceNode)
		if g.enabled ~= false and own and skillsOf[1] then
			local okNow, outNow = pcall(calcFunc, { mainSocketGroup = i })
			local now = okNow and outNow and num(outNow.CombinedDPS) or 0
			if now > 0 then order[#order + 1] = { i = i, g = g, now = now, main = i == (build.mainSocketGroup or 1) } end
		end
	end
	table.sort(order, function(x, y)
		if x.main ~= y.main then return x.main end
		return x.now > y.now
	end)
	local groups = { }
	for n, o in ipairs(order) do
		local i, g, now = o.i, o.g, o.now
		local skillsOf = g.displaySkillList
		local over = { mainSocketGroup = i }
		-- The damage, and beside it what a swap must not cost the skill: how
		-- it freezes, shocks, ignites and chills, and how far it reaches.
		local KEEP = { "FreezeBuildupAvg", "ShockChanceOnHit", "IgniteChanceOnHit", "ChillChanceOnHit", "ElectrocuteBuildupAvg", "HeavyStunBuildupAvg", "AreaOfEffectRadius", "Duration" }
		local function tried()
			local okCalc, out = pcall(calcFunc, over)
			tidy()
			if not okCalc or not out then return 0, { } end
			local rest = { }
			for _, k in ipairs(KEEP) do rest[k] = num(out[k]) end
			return num(out.CombinedDPS), rest
		end
		local function poorer(rest, than)
			for _, k in ipairs(KEEP) do
				if num(rest[k]) < num(than[k]) * 0.9 - 1e-6 then return true end
			end
			return false
		end
		local _, asIs = tried()
		-- What each support there brings.
		local have, weakest = { }, nil
		for k, gem in ipairs(g.gemList) do
			local d = gem.gemData
			if d and d.grantedEffect and d.grantedEffect.support and gem.enabled ~= false then
				table.remove(g.gemList, k)
				local without, rest = tried()
				table.insert(g.gemList, k, gem)
				local entry = { index = k, name = d.name, brings = now - without }
				have[#have + 1] = entry
				-- Only one PoB computes in full, and that does nothing but
				-- damage here, may be called weak (MN, 2026-12-24: Spell
				-- Cascade on Frost Wall counted as 30% less damage).
				if judge.uncounted(d) then entry.unseen = true
				elseif poorer(rest, asIs) then entry.helps = true
				elseif not weakest or entry.brings < weakest.brings then weakest = entry end
			end
		end
		-- The fitting supports the character does not use yet.
		local fits = { }
		for id, d in pairs(build.data.gems) do
			local e = d.grantedEffect
			if e and e.support and not e.fromItem and not e.fromTree and not d.uniqueTriggered and not taken[d.name]
				and (e.levels and e.levels[1] and e.levels[1].levelRequirement or 1) <= level then
				local fit = false
				for _, skill in ipairs(skillsOf) do
					if calcLib.canGrantedEffectSupportActiveSkill(e, skill) then fit = true break end
				end
				if fit and not judge.against(id, d) then
					local inst = newGem(id, d)
					inst.gemData = d
					table.insert(g.gemList, inst)
					local with, rest = tried()
					table.remove(g.gemList)
					if with > now and not poorer(rest, asIs) then fits[#fits + 1] = { id = id, name = d.name, lineage = e.isLineage and true or false, gain = with - now, inst = inst } end
				end
			end
		end
		table.sort(fits, function(x, y)
			if x.gain ~= y.gain then return x.gain > y.gain end
			return x.name < y.name
		end)
		-- The best of them: into a free socket (a skill holds five supports at
		-- most), or in place of the support that brings least, tried for real.
		local idea = json.null
		-- A lineage support is a rare find: named beside the best ordinary one.
		local f, rare
		for _, fit in ipairs(fits) do
			if fit.lineage then rare = rare or fit else f = fit break end
		end
		if f and f.gain / now > 0.01 then
			idea = { gem = f.id, name = f.name, lineage = f.lineage, gain = f.gain, pct = f.gain / now * 100, room = #have < 5 }
			if weakest then
				local gem = table.remove(g.gemList, weakest.index)
				table.insert(g.gemList, f.inst)
				local with, rest = tried()
				table.remove(g.gemList)
				table.insert(g.gemList, weakest.index, gem)
				if not poorer(rest, asIs) and (with - now) / now > 0.01 then
					idea.swap = { index = weakest.index, out = weakest.name, brings = weakest.brings, gain = with - now, pct = (with - now) / now * 100 }
				end
			end
			if rare and rare.gain > f.gain then idea.rare = { gem = rare.id, name = rare.name, gain = rare.gain, pct = rare.gain / now * 100 } end
			if not idea.room and not idea.swap then idea = json.null else taken[f.name] = true end
		end
		local label = plain(g.displayLabel or g.label or "")
		if label == "" then label = skillsOf[1].activeEffect and skillsOf[1].activeEffect.grantedEffect.name or "Skill" end
		-- The skill gem itself, for its picture.
		local gem = ""
		for _, one in ipairs(g.gemList) do
			local d = one.gemData
			if d and d.grantedEffect and not d.grantedEffect.support then gem = d.name break end
		end
		groups[#groups + 1] = { group = i, label = label, gem = gem, dps = now, main = o.main, supports = have, idea = idea }
		progress({ done = math.floor(n / #order * 100) })
	end
	collectgarbage()
	return { groups = groups }
end

-- What a mod's lines would bring on the piece worn in a class's slot (the
-- Reference window's Well of Souls): { cls, lines: [{ id, x: [text] }] }.
function commands.lines(a)
	if not loaded then return { build = false } end
	local name = slotOf(tostring(a.cls or ""))
	local tab = build.itemsTab
	local slot = name and tab.slots[name]
	local item = slot and (slot.selItemId or 0) ~= 0 and tab.items[slot.selItemId] or nil
	if not item then return { build = true, slot = false, gains = { } } end
	local raw = item:BuildRaw()
	local calcFunc = build.calcsTab:GetMiscCalculator()
	local before = calcFunc({ repSlotName = name, repItem = new("Item"):Item(raw) })
	local gains = { }
	for _, mod in ipairs(a.lines or { }) do
		local copy = new("Item"):Item(raw)
		for _, line in ipairs(mod.x or { }) do
			table.insert(copy.explicitModLines, { line = middle(tostring(line)) })
		end
		copy:BuildAndParseRaw()
		local ok, after = pcall(calcFunc, { repSlotName = name, repItem = copy })
		if ok and after then gains[tostring(mod.id)] = deltas(before, after) end
	end
	collectgarbage()
	return { build = true, slot = name, worn = plain(item.title or item.name or ""), gains = gains }
end

-- What each notable passive would bring if the amulet were instilled with
-- it (the Reference window's "Best for my build"): the point alone, no way
-- to it. Points the build has already are left out.
function commands.anoint(a, progress)
	if not loaded then return { build = false } end
	local wanted = { }
	for _, n in ipairs(a.names or { }) do wanted[n] = true end
	local nodes, seen = { }, { }
	for _, node in pairs(build.spec.nodes) do
		local name = node.dn
		if node.type == "Notable" and not node.ascendancyName and name and wanted[name] and not seen[name] then
			seen[name] = true
			nodes[#nodes + 1] = node
		end
	end
	local calcFunc, base = build.calcsTab:GetMiscCalculator()
	local list, have = { }, { }
	for i, node in ipairs(nodes) do
		if node.alloc then
			have[#have + 1] = node.dn
		else
			local ok, out = pcall(calcFunc, { addNodes = { [node] = true } })
			if ok and out then
				local d = deltas(base, out)
				if d.dps ~= 0 or d.TotalEHP or d.Life or d.EnergyShield or d.Spirit then
					list[#list + 1] = { n = node.dn, delta = d }
				end
			end
		end
		if i % 60 == 0 then progress({ done = math.floor(i / #nodes * 100) }) end
	end
	collectgarbage()
	return { build = true, list = list, have = have }
end

-- What an uncut gem of `level` would bring: each skill gem of the build
-- below that level raised to it ({ kind: "skill" or "spirit", level }).
function commands.uncut(a)
	if not loaded then return { build = false } end
	local level = math.min(math.max(math.floor(tonumber(a.level) or 1), 1), 40)
	local spirit = a.kind == "spirit"
	local calcFunc, base = build.calcsTab:GetMiscCalculator()
	local list = { }
	for i, g in ipairs(build.skillsTab.socketGroupList or { }) do
		if g.enabled ~= false and not (g.source or g.sourceItem or g.sourceNode) then
			for k, gem in ipairs(g.gemList or { }) do
				local d = gem.gemData
				local e = d and d.grantedEffect
				local lasting = d and d.tags and d.tags.persistent and true or false
				if e and not e.support and gem.enabled ~= false and lasting == spirit then
					local now = gem.level
					local entry = { group = i, index = k, name = d.name, level = num(now), main = i == (build.mainSocketGroup or 1) }
					local row = e.levels and e.levels[math.min(level, d.naturalMaxLevel or 20)]
					entry.needs = row and num(row.levelRequirement) or 0
					if num(now) < level then
						local okBefore, own = pcall(calcFunc, { mainSocketGroup = i })
						gem.level = level
						local okAll, all = pcall(calcFunc, { })
						local okOwn, with = pcall(calcFunc, { mainSocketGroup = i })
						gem.level = now
						if okAll and all then entry.delta = deltas(base, all) end
						if okBefore and okOwn and own and with then
							entry.own = { before = num(own.CombinedDPS), after = num(with.CombinedDPS) }
						end
					end
					list[#list + 1] = entry
				end
			end
		end
	end
	tidy()
	return { build = true, level = level, character = build.characterLevel or 1, gems = list }
end

-- A support into a skill group, in place of the gem at `index` if one is named.
function commands.swapgem(a)
	if not loaded then error("no build") end
	local group = groupAt(a.group, true)
	local id = tostring(a.gem or "")
	local d = build.data.gems[id]
	if not d then error("no such gem") end
	local index = tonumber(a.index) or 0
	if index > 0 then
		if not group.gemList[index] then error("no such gem") end
		group.gemList[index] = newGem(id, d)
	else
		table.insert(group.gemList, newGem(id, d))
	end
	return skillsChanged(group)
end

-- ---------------------------------------------------------------- adviser
--
-- The build adviser: a map of a game mechanic made from PoB's data (which
-- skills, supports, passives and uniques make it, use it or make it
-- stronger), what of it the loaded character can use, and a skill tried in
-- the build for real. Roles come from the skill flags of PoB's data where
-- there are any, else from the wording of the game's own lines.

-- The mechanics the adviser lists by name: the words the game's texts use
-- for each and the skill flags that say a skill makes it (`makes`), uses it
-- up (`uses`) or goes with it (`with`). Any other word can be asked too.
local MECHANICS = {
	{ id = "shade", name = "Shades", words = { "Shade" }, makes = { "CreatesShades" } },
	{ id = "stealth", name = "Stealth", words = { "Stealth" }, makes = { "GrantsStealth" }, with = { "DoesNotBreakStealth", "TicksCooldownInStealth" } },
	{ id = "darkness", name = "Darkness", words = { "Darkness" } },
	{ id = "trap", name = "Traps", words = { "Trap" }, makes = { "ThrowsTrap" } },
	{ id = "hazard", name = "Hazards", words = { "Hazard" }, makes = { "Hazard" } },
	{ id = "detonator", name = "Detonators", words = { "Detonat" }, uses = { "Detonator" } },
	{ id = "remnant", name = "Remnants", words = { "Remnant" }, makes = { "GeneratesRemnants" } },
	{ id = "infusion", name = "Elemental Infusions", words = { "Infusion", "Infused" }, makes = { "GeneratesInfusion" }, uses = { "ConsumesInfusion" } },
	{ id = "power", name = "Power Charges", words = { "Power Charge" }, uses = { "SkillConsumesPowerChargesOnUse" } },
	{ id = "frenzy", name = "Frenzy Charges", words = { "Frenzy Charge" }, uses = { "SkillConsumesFrenzyChargesOnUse" } },
	{ id = "endurance", name = "Endurance Charges", words = { "Endurance Charge" }, uses = { "SkillConsumesEnduranceChargesOnUse" } },
	{ id = "shock", name = "Shock", words = { "Shock" }, uses = { "SkillConsumesShock" } },
	{ id = "electrocute", name = "Electrocute", words = { "Electrocut" } },
	{ id = "freeze", name = "Freeze", words = { "Freez", "Frozen" }, uses = { "SkillConsumesFreeze" } },
	{ id = "chill", name = "Chill", words = { "Chill" } },
	{ id = "ignite", name = "Ignite", words = { "Ignit" }, uses = { "SkillConsumesIgnite" } },
	{ id = "poison", name = "Poison", words = { "Poison" } },
	{ id = "bleed", name = "Bleeding", words = { "Bleed" }, uses = { "SkillConsumesBleeding" } },
	{ id = "curse", name = "Curses", words = { "Curse" }, makes = { "AppliesCurse" } },
	{ id = "mark", name = "Marks", words = { "Mark" }, makes = { "Mark" } },
	{ id = "exposure", name = "Exposure", words = { "Exposure" } },
	{ id = "armourbreak", name = "Armour Break", words = { "Armour Break", "Break Armour", "Broken Armour" }, uses = { "ConsumesFullyBrokenArmour" } },
	{ id = "energy", name = "Energy (meta skills)", words = { "Energy Generation", "Energy gain", "gain Energy", "generates Energy" }, makes = { "GeneratesEnergy" }, with = { "Meta" } },
	{ id = "rage", name = "Rage", words = { "Rage" }, uses = { "ConsumesRage" } },
	{ id = "combo", name = "Combo", words = { "Combo" }, makes = { "ComboStacking" } },
	{ id = "glory", name = "Glory", words = { "Glory" }, makes = { "CanGainGlory" } },
	{ id = "guard", name = "Guard", words = { "Guard" }, makes = { "Guard" } },
	{ id = "herald", name = "Heralds", words = { "Herald" }, makes = { "Herald" } },
	{ id = "minion", name = "Minions", words = { "Minion" }, makes = { "CreatesMinion" } },
	{ id = "totem", name = "Totems", words = { "Totem" }, makes = { "SummonsTotem" } },
	{ id = "grenade", name = "Grenades", words = { "Grenade" }, makes = { "Grenade" } },
	{ id = "impale", name = "Impale", words = { "Impale" } },
}

local ROLE_ORDER = { makes = 1, uses = 2, scales = 3, with = 4, also = 5 }

local skillTypeNames
local function typeName(k)
	if not skillTypeNames then
		skillTypeNames = { }
		for name, value in pairs(SkillType) do skillTypeNames[value] = name end
	end
	return skillTypeNames[k]
end

-- A word as a pattern for lower-case text: at the start of a word, any ending.
local function wordPattern(word)
	return "%f[%a]" .. tostring(word):lower():gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
end

local function setOf(list)
	local set = { }
	for _, v in ipairs(list or { }) do set[v] = true end
	return set
end

-- A listed mechanic by its id, or one made of a typed word.
local function mechanic(id, word)
	for _, m in ipairs(MECHANICS) do
		if m.id == id then
			if not m.pats then
				m.pats = { }
				for _, w in ipairs(m.words) do m.pats[#m.pats + 1] = wordPattern(w) end
				m.makesSet, m.usesSet, m.withSet = setOf(m.makes), setOf(m.uses), setOf(m.with)
			end
			return m
		end
	end
	word = tostring(word or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if #word < 3 then error("Give a word of three letters or more.") end
	local asked = word:lower()
	for _, m in ipairs(MECHANICS) do
		local same = m.name:lower() == asked
		for _, w in ipairs(m.words) do
			if w:lower() == asked or w:lower() .. "s" == asked then same = true end
		end
		if same then return mechanic(m.id) end
	end
	word = word:sub(1, 1):upper() .. word:sub(2)
	return { id = "", name = word, words = { word }, pats = { wordPattern(word) }, makesSet = { }, usesSet = { }, withSet = { }, typed = true }
end

-- Where a mechanic's word stands in a lower-case line, or nil.
local function found(lower, pats)
	local first
	for _, p in ipairs(pats) do
		local s = lower:find(p)
		if s and (not first or s < first) then first = s end
	end
	return first
end

local WORDING = {
	uses = { "consum", "%f[%a]while%f[%A]", "whilst", "%f[%a]per%f[%A]", "for each", "collect", "%f[%a]when%f[%A]", "against", "%f[%a]if%f[%A]",
		"detonat", "expend", "%f[%a]spend", "sacrific", "%f[%a]after%f[%A]", "recently", "%f[%a]break", "%f[%a]trigger", "picking up" },
	scales = { "increased", "reduced", "%f[%a]more%f[%A]", "%f[%a]less%f[%A]", "maximum", "additional", "further", "faster", "slower" },
	makes = { "creat", "%f[%a]gain", "grant", "generat", "leav", "spawn", "summon", "appl", "inflict", "throw", "enter",
		"becom", "rais", "conjur", "drop", "convert" },
}

-- The last place one of the patterns ends in a text (0: nowhere).
local function lastOf(text, pats)
	local last = 0
	for _, p in ipairs(pats) do
		local init = 1
		while true do
			local s, e = text:find(p, init)
			if not s then break end
			if e > last then last = e end
			init = e + 1
		end
	end
	return last
end

local function firstOf(text, pats)
	local first
	for _, p in ipairs(pats) do
		local s = text:find(p)
		if s and (not first or s < first) then first = s end
	end
	return first
end

-- What a line of the game says about the mechanic whose word stands at
-- `at`: the verb nearest before the word in its clause decides ("while in
-- Stealth" uses it, "enter Stealth" makes it; a modifier about making it,
-- "10% increased ... for throwing Traps", makes it stronger), then a plain
-- modifier ("15% increased Shade duration"), then a using verb after it
-- ("Any Darkness that you consume").
local function roleOf(lower, at)
	local start = 1
	for i = at - 1, 1, -1 do
		local c = lower:sub(i, i)
		if c == "," or c == ";" or c == "." or c == ":" then start = i + 1 break end
	end
	local before = lower:sub(start, at - 1)
	local best, where = nil, 0
	for _, role in ipairs({ "uses", "scales", "makes" }) do
		local e = lastOf(before, WORDING[role])
		if e > where then best, where = role, e end
	end
	-- "Grants Skill: Archon of Chayula".
	if lower:find("^grants skill") then return "makes" end
	-- Only what stands before the word speaks of it: "Gain Elemental Archon
	-- after spending 100% of your Maximum Mana" gives it, whatever is
	-- counted behind (MN, 2026-12-24).
	if best == "makes" and not before:find("chance to", 1, true) and (before:find("^[%+%-]?%d") or before:find("%+%d") or firstOf(before, WORDING.scales)) then return "scales" end
	local modifier = lower:find("^[%+%-]?%d") or lower:find("%+%d") or firstOf(lower, WORDING.scales)
	if best then return best end
	if modifier then return "scales" end
	if firstOf(lower:sub(at), WORDING.uses) then return "uses" end
	return "also"
end

-- PoB notes what it cannot describe in its console: not into the app's log.
local function hushed(fn, ...)
	local say = ConPrintf
	ConPrintf = function() end
	local ok, a, b = pcall(fn, ...)
	ConPrintf = say
	if not ok then return nil end
	return a, b
end

-- A gem's flags (of all the skills it grants), and for a support the
-- flags it asks of a skill.
local gemFlagCache = { }
local function gemFlags(id, d)
	local f = gemFlagCache[id]
	if f then return f end
	f = { has = { }, needs = { } }
	local function add(e)
		for k in pairs(e.skillTypes or { }) do
			local name = typeName(k)
			if name then f.has[name] = true end
		end
	end
	add(d.grantedEffect)
	for _, e in ipairs(d.additionalGrantedEffects or { }) do add(e) end
	for _, k in ipairs(d.grantedEffect.requireSkillTypes or { }) do
		local name = typeName(k)
		if name then f.needs[name] = true end
	end
	gemFlagCache[id] = f
	return f
end

-- The game's lines for a gem at a level: its description by sentence, then
-- its stat lines as the game words them.
local gemLineCache = { }
local function gemLines(id, d, level)
	local key = id .. ":" .. tostring(level)
	local lines = gemLineCache[key]
	if lines then return lines end
	lines = { }
	local seen = { }
	local function put(text)
		text = plain(text):gsub("^%s+", ""):gsub("%s+$", "")
		if text ~= "" and not seen[text] then
			seen[text] = true
			lines[#lines + 1] = text
		end
	end
	local function effect(e)
		for sentence in ((e.description or "") .. " "):gmatch("(.-[%.!?])%s+") do put(sentence) end
		for _, statSet in ipairs(e.statSets or { }) do
			local lv = statSet.levels and statSet.levels[level] and level or 1
			local stats = hushed(calcLib.buildSkillInstanceStats, { level = lv, quality = 0 }, e, statSet, false)
			local described = stats and hushed(build.data.describeStats, stats, statSet.statDescriptionScope)
			for _, line in ipairs(described or { }) do
				for part in tostring(line):gmatch("[^\n]+") do put(part) end
			end
		end
	end
	effect(d.grantedEffect)
	for _, e in ipairs(d.additionalGrantedEffects or { }) do effect(e) end
	gemLineCache[key] = lines
	return lines
end

-- The gems one can socket: no skills of items, uniques' triggers or monsters.
local function socketable(d)
	local e = d.grantedEffect
	return e and not e.fromItem and not e.fromTree and not d.uniqueTriggered and d.name and d.name ~= ""
end

-- Everything the adviser reads, once: each gem's text in lower case (at
-- level 20), each unique's lines, and which passive grants which skill.
local corpus
local function readCorpus()
	if corpus then return corpus end
	corpus = { gems = { }, uniques = { }, grantedBy = { }, wornWith = { } }
	local kinds = { }
	for kind in pairs(data.uniques or { }) do kinds[#kinds + 1] = kind end
	table.sort(kinds)
	for _, kind in ipairs(kinds) do
		local list = data.uniques[kind]
		-- "generated" holds uniques PoB makes up from lists (one variant per skill).
		if type(list) == "table" and kind ~= "generated" then
			for _, raw in ipairs(list) do
				if type(raw) == "string" then
					local rows = { }
					for line in raw:gmatch("[^\n]+") do rows[#rows + 1] = line end
					local lines = { }
					for i = 3, #rows do
						local line = rows[i]:gsub("^%b{}", ""):gsub("^%b{}", ""):gsub("^%b{}", "")
						local meta = line:match("^(%a[%a ]-):")
						if not (meta and meta ~= "Grants Skill") and not line:match("^Requires ") and line ~= "" then
							lines[#lines + 1] = line
							local skill = line:match("^Grants Skill: Level %S+ (.+)$")
							if skill then corpus.wornWith[skill:lower()] = rows[1] end
						end
					end
					corpus.uniques[#corpus.uniques + 1] = { name = rows[1] or "", base = rows[2] or "", kind = kind, lines = lines }
				end
			end
		end
	end
	-- A skill only a unique grants (Shadowstep from Nightwalker) belongs to
	-- the list too, with the unique named in its limits.
	local gemNames = { }
	for _, d in pairs(build.data.gems) do if socketable(d) then gemNames[d.name:lower()] = true end end
	local worn = { }
	for id, d in pairs(build.data.gems) do
		local e, name = d.grantedEffect, (d.name or ""):lower()
		local onlyWorn = e and e.fromItem and not e.support and not d.uniqueTriggered and corpus.wornWith[name] and not gemNames[name] and not worn[name]
		if onlyWorn then worn[name] = true end
		if socketable(d) or onlyWorn then
			local top = d.grantedEffect.support and 1 or math.min(d.naturalMaxLevel or 20, 20)
			corpus.gems[#corpus.gems + 1] = { id = id, d = d, lower = table.concat(gemLines(id, d, top), "\n"):lower(), name = d.name:lower() }
		end
	end
	table.sort(corpus.gems, function(x, y)
		if x.d.name ~= y.d.name then return x.d.name < y.d.name end
		return x.id < y.id
	end)
	return corpus
end

-- The passives that grant a skill, by the skill's name (ascendancies mostly).
local function grantedBy()
	local map = { }
	for _, node in pairs(build.spec.nodes) do
		for _, line in ipairs(node.sd or { }) do
			local skill = line:match("^Grants Skill: (.+)$")
			if skill then map[skill:lower()] = node end
		end
	end
	return map
end

local ATTRS = { { "Str", "reqStr", "Strength" }, { "Dex", "reqDex", "Dexterity" }, { "Int", "reqInt", "Intelligence" } }

-- The highest level of a skill gem the character's level allows, and the
-- highest its attributes carry as well (0: none).
local function gemLevels(d, out)
	local e = d.grantedEffect
	if e.support then return 1, 1 end
	local char = build.characterLevel or 1
	local top, carried = 0, 0
	for level = math.min(d.naturalMaxLevel or 20, 20), 1, -1 do
		local L = e.levels and e.levels[level]
		local need = L and L.levelRequirement
		if need and need <= char then
			if top == 0 then top = level end
			local ok = true
			for _, at in ipairs(ATTRS) do
				if calcLib.getGemStatRequirement(need, d[at[2]] or 0, false) > num(out[at[1]]) then ok = false end
			end
			if ok then carried = level break end
		end
	end
	return top, carried
end

-- Every passive the character has: the points spent, and those an item
-- gives ("Allocates Dominion" on an amulet), which PoB keeps apart.
function heldNodes()
	local all = { }
	for id, node in pairs(build.spec.allocNodes) do all[id] = node end
	local env = build.calcsTab.mainEnv
	for id in pairs(env and env.grantedPassives or { }) do all[id] = all[id] or env.allocNodes[id] or build.spec.nodes[id] end
	return all
end

-- The weapons and off-hands the character holds, both sets.
local function weaponsHeld()
	local held = { }
	for _, name in ipairs({ "Weapon 1", "Weapon 2", "Weapon 1 Swap", "Weapon 2 Swap" }) do
		local slot = build.itemsTab.slots[name]
		local item = slot and slot.selItemId and slot.selItemId ~= 0 and build.itemsTab.items[slot.selItemId]
		if item then
			held[#held + 1] = { type = (item.base and item.base.type) or item.type or "", second = name:find("Swap", 1, true) and true or false }
		end
	end
	return held
end

local function listed(set)
	local names = { }
	for k in pairs(set) do names[#names + 1] = tostring(k) end
	table.sort(names)
	return table.concat(names, ", ")
end

-- What stands between the character and a skill gem, in the game's terms:
-- weapon, level, attributes, spirit. Not the class: every class can socket
-- every gem.
local function gemLimits(d, out, held)
	local e = d.grantedEffect
	local limits = { }
	local blocked = false
	local top, carried = gemLevels(d, out)
	local unique = e.fromItem and readCorpus().wornWith[d.name:lower()]
	if unique then limits[#limits + 1] = { kind = "item", text = "Not a gem: it comes with the unique " .. unique .. "." } end
	local types = e.weaponTypes
	if types and next(types) then
		local first, second = false, false
		for _, w in ipairs(held) do
			if types[w.type] then
				if w.second then second = true else first = true end
			end
		end
		if not first and not second and not (types["None"] and #held == 0) then
			local mine = { }
			for _, w in ipairs(held) do if not w.second then mine[#mine + 1] = w.type end end
			local anySecond = false
			for _, w in ipairs(held) do if w.second then anySecond = true end end
			limits[#limits + 1] = { kind = "weapon", text = "Needs " .. (d.weaponRequirements or listed(types)) .. " in hand: you hold "
				.. (#mine > 0 and table.concat(mine, " and ") or "nothing") .. "."
				.. (anySecond and "" or " Your second weapon set is free for one.") }
			blocked = true
		elseif second and not first then
			limits[#limits + 1] = { kind = "weapon", text = "Works with your second weapon set (" .. (d.weaponRequirements or listed(types)) .. ")." }
		end
	end
	if not e.support then
		if top == 0 then
			local need = e.levels and e.levels[1] and e.levels[1].levelRequirement or 0
			limits[#limits + 1] = { kind = "level", text = "From character level " .. need .. "." }
			blocked = true
		elseif carried < top then
			local need = e.levels[top].levelRequirement
			local short = { }
			for _, at in ipairs(ATTRS) do
				local req = calcLib.getGemStatRequirement(need, d[at[2]] or 0, false)
				if req > num(out[at[1]]) then short[#short + 1] = req .. " " .. at[3] .. " (you have " .. math.floor(num(out[at[1]])) .. ")" end
			end
			limits[#limits + 1] = { kind = "attribute", text = "Level " .. top .. " asks for " .. table.concat(short, " and ") .. ": "
				.. (carried > 0 and ("your attributes carry level " .. carried .. " now.") or "your attributes carry no level of it yet.") }
		end
		local L = e.levels and e.levels[math.max(carried, top, 1)]
		local spirit = L and num(L.spiritReservationFlat) or 0
		if spirit > 0 and spirit > num(out.SpiritUnreserved) then
			limits[#limits + 1] = { kind = "spirit", text = "Reserves " .. spirit .. " Spirit: you have " .. math.floor(num(out.SpiritUnreserved))
				.. " free of " .. math.floor(num(out.Spirit)) .. "." }
		end
	end
	return limits, blocked, top, carried
end

-- One calculation for a skill's own numbers: without PoB's Full DPS
-- roll-up and its EHP part, which the adviser does not read.
local function quick(calcFunc, over)
	return calcFunc(over, false, nil, true)
end

-- A skill put in as a group of its own for as long as `fn` runs.
local function withSkill(id, d, level, supports, fn)
	local tab = build.skillsTab
	local group = { label = "", enabled = true, gemList = { } }
	local inst = newGem(id, d)
	inst.level = math.max(level or 1, 1)
	group.gemList[1] = inst
	for _, s in ipairs(supports or { }) do
		local sd = build.data.gems[s]
		if sd then group.gemList[#group.gemList + 1] = newGem(s, sd) end
	end
	table.insert(tab.socketGroupList, group)
	local n = #tab.socketGroupList
	local ok, a, b = pcall(function()
		tab:ProcessSocketGroup(group)
		return fn(group, n)
	end)
	table.remove(tab.socketGroupList, n)
	if not ok then error(a, 0) end
	return a, b
end

-- The gems, taken points and worn lines of the character, for "yours".
local function mine()
	local own = { gems = { }, groups = { }, levels = { }, lines = { } }
	for i, g in ipairs(build.skillsTab.socketGroupList or { }) do
		if g.enabled ~= false then
			for _, gem in ipairs(g.gemList or { }) do
				if gem.gemData and gem.enabled ~= false then
					own.gems[gem.gemData.name] = plain(g.displayLabel or g.label or gem.gemData.name)
					own.groups[gem.gemData.name] = i
					own.levels[gem.gemData.name] = gem.level
				end
			end
		end
	end
	for _, slot in ipairs(build.itemsTab.orderedSlots) do
		local item = slot.selItemId and slot.selItemId ~= 0 and build.itemsTab.items[slot.selItemId] or nil
		if item and (not slot.nodeId or build.spec.allocNodes[slot.nodeId]) then
			local view = itemView(item)
			for _, line in ipairs(view.lines) do own.lines[#own.lines + 1] = { item = view.name, text = line.text, lower = line.text:lower() } end
		end
	end
	return own
end

-- Whether a passive is out of the character's reach whatever the points:
-- one of another ascendancy, or of a part of the tree with no way to it.
local function foreign(node)
	local asc = node.ascendancyName
	if asc then return asc ~= (build.spec.curAscendClassName or "") end
	return not node.alloc and (node.pathDist or 1000) >= 1000
end

-- A gem's part in a mechanic: its roles (flags first, then wording) and
-- the lines that name it. nil when it has no part.
local function gemPart(m, c, level)
	local f = gemFlags(c.id, c.d)
	local roles = { }
	for name in pairs(f.has) do
		if m.makesSet[name] then roles.makes = true end
		if m.usesSet[name] then roles.uses = true end
		if m.withSet[name] then roles.with = true end
	end
	local support = c.d.grantedEffect.support and true or false
	if support then
		for name in pairs(f.needs) do
			if m.makesSet[name] or m.usesSet[name] or m.withSet[name] then roles.scales = true end
		end
	end
	local inText = found(c.lower, m.pats)
	local inName = m.typed and found(c.name, m.pats)
	if not next(roles) and not inText and not inName then return nil end
	local lines = { }
	for _, line in ipairs(gemLines(c.id, c.d, level)) do
		local lower = line:lower()
		local at = found(lower, m.pats)
		if at then
			if #lines < 4 then lines[#lines + 1] = line end
			-- "Supports Skills which create Shades, causing them to ...": up to
			-- the comma it says what the support goes into, not what it does.
			local role = roleOf(lower, at)
			if support and lower:find("^supports ") then
				local comma = lower:find(",", 1, true)
				if not comma or at < comma then
					role = "scales"
					local rest = comma and lower:sub(comma + 1) or ""
					local again = found(rest, m.pats)
					if again then role = roleOf(rest, again) end
				end
			end
			roles[role] = true
		end
	end
	-- A support that only names the mechanic changes it.
	if support and roles.also then roles.also, roles.scales = nil, true end
	if not next(roles) then roles[support and "scales" or "also"] = true end
	-- What the skill is comes first, also where that sentence does not name
	-- the mechanic (a flag of the data says it has a part).
	local all = gemLines(c.id, c.d, level)
	if all[1] and lines[1] ~= all[1] and not support then
		table.insert(lines, 1, all[1])
		if #lines > 4 then lines[5] = nil end
	elseif #lines == 0 and all[1] then
		lines[1] = all[1]
	end
	local first
	for role in pairs(roles) do
		if not first or ROLE_ORDER[role] < ROLE_ORDER[first] then first = role end
	end
	-- A support either brings the mechanic to a skill or changes it: the
	-- wording of supports says no more than that reliably.
	if support and first ~= "makes" then first = "scales" end
	local list = { }
	for role in pairs(roles) do if role ~= "also" then list[#list + 1] = role end end
	table.sort(list, function(x, y) return ROLE_ORDER[x] < ROLE_ORDER[y] end)
	return { role = first, roles = list, lines = lines }
end

-- A passive's part in a mechanic, by its lines and the skill it grants.
local function nodePart(m, node, granted)
	local lines, role = { }, nil
	for _, line in ipairs(node.sd or { }) do
		local lower = line:lower()
		local at = found(lower, m.pats)
		local skill = line:match("^Grants Skill: (.+)$")
		local part = skill and granted[skill:lower()]
		if part then
			lines[#lines + 1] = line
			for _, l in ipairs(part.lines) do if #lines < 5 then lines[#lines + 1] = l end end
			if not role or ROLE_ORDER[part.role] < ROLE_ORDER[role] then role = part.role end
		elseif at then
			lines[#lines + 1] = line
			-- A passive that only names the mechanic changes it.
			local r = roleOf(lower, at)
			if r == "also" then r = "scales" end
			if not role or ROLE_ORDER[r] < ROLE_ORDER[role] then role = r end
		end
	end
	if not role then return nil end
	return { role = role, lines = lines }
end

-- The skills only a passive grants that have a part in the mechanic, by name.
local function grantedParts(m)
	local parts = { }
	for id, d in pairs(build.data.gems) do
		local e = d.grantedEffect
		if e and d.name and not e.support then
			local c = { id = id, d = d, name = d.name:lower() }
			local f = gemFlags(id, d)
			local flagged = false
			for name in pairs(f.has) do
				if m.makesSet[name] or m.usesSet[name] then flagged = true end
			end
			if flagged or found((e.description or ""):lower(), m.pats) then
				c.lower = table.concat(gemLines(id, d, 1), "\n"):lower()
				parts[c.name] = gemPart(m, c, 1)
			end
		end
	end
	return parts
end

-- What the character has of a listed mechanic: the skills of its own
-- that make it, use it or change it, the passives taken, the pieces worn.
local function ownPart(m, own)
	local c = readCorpus()
	local part = { makes = { }, uses = { }, has = { }, taken = 0, worn = { } }
	for _, g in ipairs(c.gems) do
		if own.gems[g.d.name] then
			local p = gemPart(m, g, 20)
			if p and p.role == "makes" then part.makes[#part.makes + 1] = g.d.name
			elseif p and p.role == "uses" then part.uses[#part.uses + 1] = g.d.name
			elseif p and p.role ~= "with" then part.has[#part.has + 1] = g.d.name end
		end
	end
	for _, node in pairs(heldNodes()) do
		for _, line in ipairs(node.sd or { }) do
			if found(line:lower(), m.pats) then part.taken = part.taken + 1 break end
		end
	end
	for _, line in ipairs(own.lines) do
		if found(line.lower, m.pats) and not part.worn[line.item] then
			part.worn[line.item] = true
			part.worn[#part.worn + 1] = line.item
		end
	end
	part.any = (#part.makes + #part.uses + #part.has + part.taken + #part.worn) > 0
	return part
end

-- The mechanics by name with how much of the game touches each and what
-- of the character does.
function commands.mechanics()
	if not loaded then error("no build") end
	local c = readCorpus()
	local own = mine()
	local list = { }
	for _, entry in ipairs(MECHANICS) do
		local m = mechanic(entry.id)
		local skills, supports, nodes = 0, 0, 0
		for _, g in ipairs(c.gems) do
			local f = gemFlags(g.id, g.d)
			local flagged = false
			for name in pairs(f.has) do
				if m.makesSet[name] or m.usesSet[name] then flagged = true break end
			end
			if flagged or found(g.lower, m.pats) then
				if g.d.grantedEffect.support then supports = supports + 1 else skills = skills + 1 end
			end
		end
		for _, node in pairs(build.spec.nodes) do
			if not foreign(node) and not node.isQuestReward then
				for _, line in ipairs(node.sd or { }) do
					if found(line:lower(), m.pats) then nodes = nodes + 1 break end
				end
			end
		end
		local part = ownPart(m, own)
		local worn = { }
		for _, item in ipairs(part.worn) do worn[#worn + 1] = item end
		list[#list + 1] = {
			id = m.id, name = m.name, skills = skills, supports = supports, nodes = nodes,
			makes = part.makes, uses = part.uses, has = part.has, taken = part.taken, worn = worn, yours = part.any,
		}
	end
	return { mechanics = list }
end

-- A mechanic's map for the character: what makes it, uses it and makes it
-- stronger, with what stands in the way of each skill, and each usable
-- skill's damage in the build as it is (`price`).
function commands.idea(a, progress)
	if not loaded then error("no build") end
	local m = mechanic(tostring(a.id or ""), a.word)
	local c = readCorpus()
	local own = mine()
	local out = build.calcsTab.mainOutput
	local held = weaponsHeld()
	local byNode = grantedBy()
	progress({ done = 0 })
	local skills, supports = { }, { }
	for _, g in ipairs(c.gems) do
		-- A skill only a passive grants shows with that passive.
		if not byNode[g.name] then
			local limits, blocked, top, carried = gemLimits(g.d, out, held)
			local level = math.max(carried > 0 and carried or top, 1)
			-- What the character already uses is shown as it is used.
			if own.gems[g.d.name] then
				limits, blocked = { }, false
				level = tonumber(own.levels[g.d.name]) or level
				top = level
			end
			local part = gemPart(m, g, level)
			if part then
				local e = g.d.grantedEffect
				local entry = {
					gem = g.id, name = g.d.name, kind = g.d.gemType or "", tags = g.d.tagString or "", attr = gemTint(g.d),
					role = part.role, roles = part.roles, lines = part.lines, limits = limits, blocked = blocked,
					level = level, top = top, yours = own.gems[g.d.name] or "", lineage = e.isLineage and true or false,
				}
				if e.support then
					-- The character's skills it could go into.
					local fits = { }
					for _, group in ipairs(build.skillsTab.socketGroupList or { }) do
						for _, skill in ipairs(group.displaySkillList or { }) do
							if calcLib.canGrantedEffectSupportActiveSkill(e, skill) then
								fits[#fits + 1] = plain(group.displayLabel or group.label or "")
								break
							end
						end
					end
					entry.fits = fits
					supports[#supports + 1] = entry
				else
					skills[#skills + 1] = entry
				end
			end
		end
	end
	-- Each skill the character could use, as the main skill of the build as it is.
	if a.price ~= false then
		local n = 0
		for i, entry in ipairs(skills) do
			if entry.yours ~= "" then
				local ok, o = pcall(quick, build.calcsTab:GetMiscCalculator(), { mainSocketGroup = own.groups[entry.name] })
				if ok and o then
					entry.dps = num(o.CombinedDPS)
					entry.hit = num(o.AverageDamage)
				end
			elseif not entry.blocked and n < 60 then
				n = n + 1
				local d = build.data.gems[entry.gem]
				local ok, o = pcall(withSkill, entry.gem, d, entry.level, nil, function(_, index)
					return quick(build.calcsTab:GetMiscCalculator(), { mainSocketGroup = index })
				end)
				if ok and o then
					entry.dps = num(o.CombinedDPS)
					entry.hit = num(o.AverageDamage)
				end
				tidy()
			end
			if i % 5 == 0 then progress({ done = math.floor(i / #skills * 100) }) end
		end
	end
	local function order(x, y)
		if x.role ~= y.role then return ROLE_ORDER[x.role] < ROLE_ORDER[y.role] end
		if (x.yours ~= "") ~= (y.yours ~= "") then return x.yours ~= "" end
		if x.blocked ~= y.blocked then return y.blocked end
		if (x.dps or 0) ~= (y.dps or 0) then return (x.dps or 0) > (y.dps or 0) end
		if x.name ~= y.name then return x.name < y.name end
		return x.gem < y.gem
	end
	table.sort(skills, order)
	table.sort(supports, order)
	-- The passives: the same small point many times over counts once.
	local granted = grantedParts(m)
	local held = heldNodes()
	local nodes, merged, others = { }, { }, 0
	local ids = { }
	for id in pairs(build.spec.nodes) do ids[#ids + 1] = id end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local node = build.spec.nodes[id]
		if node.type ~= "ClassStart" and node.type ~= "AscendClassStart" and node.type ~= "OnlyImage" and not node.isQuestReward then
			local part = nodePart(m, node, granted)
			if part then
				if foreign(node) and not a.others then
					others = others + 1
				else
					local key = (node.dn or "") .. "|" .. table.concat(part.lines, "|") .. "|" .. (node.ascendancyName or "")
					local dist = node.alloc and 0 or (node.pathDist or 1000)
					local entry = merged[key]
					if not entry then
						entry = {
							id = id, name = node.dn or "", kind = node.type or "", role = part.role, lines = part.lines,
							asc = node.ascendancyName or "", foreign = foreign(node), count = 0, taken = 0, dist = 1000,
						}
						merged[key] = entry
						nodes[#nodes + 1] = entry
					end
					entry.count = entry.count + 1
					if node.alloc or held[id] then
						entry.taken = entry.taken + 1
					elseif dist < entry.dist then
						entry.dist, entry.id = dist, id
					end
				end
			end
		end
	end
	table.sort(nodes, function(x, y)
		if x.role ~= y.role then return ROLE_ORDER[x.role] < ROLE_ORDER[y.role] end
		if (x.taken > 0) ~= (y.taken > 0) then return x.taken > 0 end
		if x.foreign ~= y.foreign then return y.foreign end
		if x.dist ~= y.dist then return x.dist < y.dist end
		return x.id < y.id
	end)
	local uniques = { }
	for _, u in ipairs(c.uniques) do
		local lines, role = { }, nil
		for _, line in ipairs(u.lines) do
			local lower = line:lower()
			local at = found(lower, m.pats)
			if at then
				if #lines < 4 then lines[#lines + 1] = line end
				local r = roleOf(lower, at)
				if not role or ROLE_ORDER[r] < ROLE_ORDER[role] then role = r end
			end
		end
		if role then uniques[#uniques + 1] = { name = u.name, base = u.base, kind = u.kind, role = role, lines = lines, all = u.lines } end
	end
	table.sort(uniques, function(x, y)
		if x.role ~= y.role then return ROLE_ORDER[x.role] < ROLE_ORDER[y.role] end
		return x.name < y.name
	end)
	-- What ties in with the character: a line that also names another
	-- mechanic the character already makes, uses or has passives for.
	local mineToo = { }
	for _, other in ipairs(MECHANICS) do
		if other.id ~= m.id then
			local o = mechanic(other.id)
			local part = ownPart(o, own)
			if #part.makes + #part.uses + part.taken > 0 then
				local with = { }
				for _, name in ipairs(part.makes) do with[#with + 1] = name end
				for _, name in ipairs(part.uses) do with[#with + 1] = name end
				if part.taken > 0 then with[#with + 1] = part.taken .. (part.taken == 1 and " passive" or " passives") end
				mineToo[#mineToo + 1] = { m = o, with = table.concat(with, ", ") }
			end
		end
	end
	local function tie(entry, lines)
		local ties = { }
		for _, t in ipairs(mineToo) do
			for _, line in ipairs(lines) do
				if found(line:lower(), t.m.pats) then
					ties[#ties + 1] = { id = t.m.id, name = t.m.name, with = t.with, line = line }
					break
				end
			end
		end
		entry.ties = ties
	end
	for _, entry in ipairs(skills) do tie(entry, gemLines(entry.gem, build.data.gems[entry.gem], entry.level)) end
	for _, entry in ipairs(supports) do tie(entry, gemLines(entry.gem, build.data.gems[entry.gem], 1)) end
	for _, entry in ipairs(nodes) do tie(entry, build.spec.nodes[entry.id].sd or entry.lines) end
	for _, entry in ipairs(uniques) do tie(entry, entry.all) end
	-- What the character wears that names it.
	local worn = { }
	for _, line in ipairs(own.lines) do
		if found(line.lower, m.pats) then worn[#worn + 1] = { item = line.item, text = line.text } end
	end
	-- The other mechanics its lines name most: where it leads.
	local links = { }
	for _, other in ipairs(MECHANICS) do
		if other.id ~= m.id then
			local o = mechanic(other.id)
			local hits = 0
			local function count(list)
				for _, entry in ipairs(list) do
					for _, line in ipairs(entry.lines) do
						if found(line:lower(), o.pats) then hits = hits + 1 break end
					end
				end
			end
			count(skills) count(supports) count(nodes)
			if hits > 1 then links[#links + 1] = { id = o.id, name = o.name, hits = hits } end
		end
	end
	table.sort(links, function(x, y)
		if x.hits ~= y.hits then return x.hits > y.hits end
		return x.name < y.name
	end)
	for i = #links, 6, -1 do links[i] = nil end
	for _, u in ipairs(uniques) do u.all = nil end
	collectgarbage()
	return {
		id = m.id, name = m.name, typed = m.typed and true or false,
		skills = skills, supports = supports, nodes = nodes, uniques = uniques, worn = worn, links = links, others = others,
		ascendancy = (build.spec.curAscendClassName ~= "None" and build.spec.curAscendClassName) or "",
		main = { name = plain(mainSkill()), dps = num(out.CombinedDPS) },
	}
end

local DAMAGE_TYPES = { "Physical", "Lightning", "Cold", "Fire", "Chaos" }

-- What PoB made of a skill: an attack, a spell, a hit shown instead of DPS.
local function flagsOf(skill)
	local effect = skill and skill.activeEffect
	local flags = effect and (effect.statSetCalcs and effect.statSetCalcs.skillFlags or effect.statSet and effect.statSet.skillFlags) or { }
	local types = skill and skill.skillTypes or { }
	return {
		attack = (flags.attack or types[SkillType.Attack]) and true or false,
		spell = (flags.spell or types[SkillType.Spell]) and true or false,
		bare = flags.nonWeaponAttack and true or false,
		average = flags.showAverage and true or false,
	}
end

local function dealt(out)
	local kinds = { }
	for _, kind in ipairs(DAMAGE_TYPES) do
		if num(out[kind .. "HitAverage"]) > 0 then kinds[#kinds + 1] = kind end
	end
	return kinds
end

-- A skill tried in the build for real: the best supports the character
-- has free for it, its damage against the main skill's, what of the tree
-- and gear carries over to it, the mechanic's passives priced for it, and
-- the limits in words. Nothing of the build is changed.
function commands.tryskill(a, progress)
	if not loaded then error("no build") end
	local id = tostring(a.gem or "")
	local d = build.data.gems[id]
	if not d or not d.grantedEffect or d.grantedEffect.support then error("no such skill") end
	local e = d.grantedEffect
	local base = build.calcsTab.mainOutput
	local held = weaponsHeld()
	local limits, blocked, top, carried = gemLimits(d, base, held)
	local level = math.max(carried > 0 and carried or top, 1)
	local mainName = plain(mainSkill())
	local mainDps = num(base.CombinedDPS)
	local calcs = build.calcsTab.calcs
	progress({ done = 0 })
	-- In PoE 2 a support can be socketed once on a character.
	local taken = { }
	for _, g in ipairs(build.skillsTab.socketGroupList or { }) do
		for _, gem in ipairs(g.gemList or { }) do
			local gd = gem.gemData
			if gd and gd.grantedEffect and gd.grantedEffect.support then taken[gd.name] = true end
		end
	end
	local reply = withSkill(id, d, level, nil, function(group, n)
		local over = { mainSocketGroup = n }
		local function details()
			local env = calcs.initEnv(build, "CALCULATOR", { mainSocketGroup = n })
			calcs.perform(env)
			return env
		end
		local env = details()
		local skill = env.player.mainSkill
		local out = env.player.output
		local bare = num(out.CombinedDPS)
		local computed = bare > 0 and not (skill and skill.disableReason)
		-- The supports: the best first, each next one on top of those before.
		local picked = { }
		if computed then
			local fits = { }
			for sid, sd in pairs(build.data.gems) do
				local se = sd.grantedEffect
				if se and se.support and socketable(sd) and not se.isLineage and not taken[sd.name]
					and (se.levels and se.levels[1] and se.levels[1].levelRequirement or 1) <= (build.characterLevel or 1)
					and calcLib.canGrantedEffectSupportActiveSkill(se, skill) then
					fits[#fits + 1] = { id = sid, d = sd }
				end
			end
			table.sort(fits, function(x, y) return x.id < y.id end)
			local calcFunc = build.calcsTab:GetMiscCalculator()
			local now = bare
			local names = { }
			for round = 1, 5 do
				local best
				local keep = { }
				for _, fit in ipairs(fits) do
					if not names[fit.d.name] then
						local inst = newGem(fit.id, fit.d)
						inst.gemData = fit.d
						table.insert(group.gemList, inst)
						local ok, o = pcall(quick, calcFunc, over)
						table.remove(group.gemList)
						tidy()
						local with = ok and o and num(o.CombinedDPS) or 0
						if with > now * 1.002 then
							keep[#keep + 1] = fit
							if not best or with > best.with then best = { fit = fit, with = with } end
						end
					end
				end
				if not best or (best.with - now) / now < 0.01 then break end
				local inst = newGem(best.fit.id, best.fit.d)
				inst.gemData = best.fit.d
				table.insert(group.gemList, inst)
				names[best.fit.d.name] = true
				picked[#picked + 1] = { gem = best.fit.id, name = best.fit.d.name, gain = (best.with - now) / now * 100 }
				now = best.with
				-- What brought nothing on its own is not tried again.
				fits = keep
				progress({ done = round * 12 })
			end
			build.skillsTab:ProcessSocketGroup(group)
			env = details()
			skill = env.player.mainSkill
			out = env.player.output
		end
		progress({ done = 60 })
		local dpsNow = num(out.CombinedDPS)
		local flags = flagsOf(skill)
		local r = {
			gem = id, name = d.name, kind = d.gemType or "", tags = d.tagString or "", lines = gemLines(id, d, level),
			level = level, top = top, carried = carried, computed = computed, blocked = blocked,
			dps = dpsNow, bare = bare, hit = num(out.AverageDamage), average = flags.average,
			speed = num(out.Speed), cooldown = num(out.Cooldown), cost = num(out.ManaCost),
			main = { name = mainName, dps = mainDps }, supports = picked, limits = limits,
			why = { }, carry = json.null, nodes = { }, helps = { }, full = json.null, tried = 0,
		}
		local why = r.why
		if skill and skill.disableReason then why[#why + 1] = "Path of Building: " .. tostring(skill.disableReason) .. "." end
		for _, limit in ipairs(limits) do why[#why + 1] = limit.text end
		local L = e.levels and e.levels[level] or { }
		if num(L.cooldown) > 0 then
			why[#why + 1] = "Cooldown " .. num(L.cooldown) .. " s" .. (num(L.storedUses) > 1 and (", holds " .. L.storedUses .. " uses") or "") .. "."
		end
		if not computed and not (skill and skill.disableReason) then
			why[#why + 1] = "Path of Building computes no damage for this skill: what it does is in the game's lines above, not in numbers."
		end
		if computed then
			-- An attack hits with the weapon's damage; a spell brings its own.
			local mainEnv = build.calcsTab.mainEnv
			local mainFlags = flagsOf(mainEnv and mainEnv.player.mainSkill)
			local has = gemFlags(id, d).has
			if flags.attack and not flags.bare and not has.NonWeaponAttack then
				local wd = env.player.weaponData1 or { }
				local level1 = skill.activeEffect and skill.activeEffect.grantedEffectLevel
				local pct = level1 and level1.baseMultiplier and math.floor(level1.baseMultiplier * 100 + 0.5)
				local text = "It is an attack: it hits with " .. (pct and (pct .. "% of ") or "") .. "your weapon's own attack damage."
				if wd.type == "None" then
					text = text .. " What you hold has none, so Path of Building counts bare hands (" .. num(wd.PhysicalMin) .. " to " .. num(wd.PhysicalMax) .. " damage)."
				end
				why[#why + 1] = text
			end
			if flags.attack and mainFlags.spell and not mainFlags.attack then
				why[#why + 1] = "It is an attack and " .. mainName .. " is a spell: what your gear and tree give to spells only does not count for it."
			elseif flags.spell and mainFlags.attack and not mainFlags.spell then
				why[#why + 1] = "It is a spell and " .. mainName .. " is an attack: what your gear and tree give to attacks only does not count for it."
			end
			local kinds, mainKinds = dealt(out), dealt(base)
			local shared = false
			for _, k in ipairs(kinds) do
				for _, mk in ipairs(mainKinds) do if k == mk then shared = true end end
			end
			if #kinds > 0 and #mainKinds > 0 and not shared then
				why[#why + 1] = "It deals " .. table.concat(kinds, " and ") .. " damage, " .. mainName .. " deals " .. table.concat(mainKinds, " and ")
					.. ": what you have for one kind does not count for the other."
			end
			if num(out.ManaCost) > 0 and num(out.ManaCost) > num(base.ManaUnreserved) then
				why[#why + 1] = "One use costs " .. math.floor(num(out.ManaCost)) .. " mana: more than the " .. math.floor(num(base.ManaUnreserved)) .. " you have free."
			end
			-- What of the tree and the gear carries over: each taken away once,
			-- for this skill and for the main skill.
			local calcFunc = build.calcsTab:GetMiscCalculator()
			local function lost(over2, mainToo)
				local o2 = { mainSocketGroup = n }
				for k, v in pairs(over2) do o2[k] = v end
				local ok, o = pcall(quick, calcFunc, o2)
				local this = ok and o and (1 - num(o.CombinedDPS) / dpsNow) * 100 or 0
				local main = 0
				if mainToo and mainDps > 0 then
					local ok2, om = pcall(quick, calcFunc, over2)
					main = ok2 and om and (1 - num(om.CombinedDPS) / mainDps) * 100 or 0
				end
				tidy()
				return this, main
			end
			local all = { }
			for _, node in pairs(build.spec.allocNodes) do
				if node.type ~= "ClassStart" and node.type ~= "AscendClassStart" then all[node] = true end
			end
			local treeThis, treeMain = lost({ removeNodes = all }, true)
			local items = { }
			for _, slot in ipairs(build.itemsTab.orderedSlots) do
				local name = slot.slotName
				local item = slot.selItemId and slot.selItemId ~= 0 and build.itemsTab.items[slot.selItemId] or nil
				if item and WORN[name] and slotShown(slot) then
					local this, main = lost({ repSlotName = name, repItem = nil }, true)
					items[#items + 1] = { label = slotLabel(slot), name = plain(item.title or item.name or ""), this = this, main = main }
				end
			end
			table.sort(items, function(x, y)
				if x.main ~= y.main then return x.main > y.main end
				return x.label < y.label
			end)
			for i = #items, 7, -1 do items[i] = nil end
			r.carry = { tree = { this = treeThis, main = treeMain }, items = items }
			progress({ done = 75 })
			-- The taken notables that carry it most.
			local helps = { }
			for _, node in pairs(build.spec.allocNodes) do
				if node.type == "Notable" or node.type == "Keystone" then
					local this = lost({ removeNodes = { [node] = true } }, false)
					if this > 0.5 then helps[#helps + 1] = { id = node.id, name = node.dn or "", pct = this } end
				end
			end
			table.sort(helps, function(x, y)
				if x.pct ~= y.pct then return x.pct > y.pct end
				return x.id < y.id
			end)
			for i = #helps, 7, -1 do helps[i] = nil end
			r.helps = helps
			progress({ done = 88 })
			-- The mechanic's passives within reach, priced for this skill with
			-- the way to each.
			if a.id or a.word then
				local okM, m = pcall(mechanic, tostring(a.id or ""), a.word)
				if okM then
					local granted = { }
					local near = { }
					for nid, node in pairs(build.spec.nodes) do
						if not node.alloc and node.path and (node.pathDist or 1000) <= 12 and not foreign(node) and not node.isQuestReward
							and node.type ~= "ClassStart" and node.type ~= "AscendClassStart" and nodePart(m, node, granted) then
							near[#near + 1] = node
						end
					end
					table.sort(near, function(x, y)
						if x.pathDist ~= y.pathDist then return x.pathDist < y.pathDist end
						return x.id < y.id
					end)
					local priced = { }
					r.tried = math.min(#near, 30)
					for i = 1, math.min(#near, 30) do
						local node = near[i]
						local add = { }
						for _, p in ipairs(node.path) do add[p] = true end
						local ok, o = pcall(quick, calcFunc, { mainSocketGroup = n, addNodes = add })
						tidy()
						local gain = ok and o and (num(o.CombinedDPS) / dpsNow - 1) * 100 or 0
						if gain > 0.2 then
							priced[#priced + 1] = { id = node.id, name = node.dn or "", points = #node.path, pct = gain, lines = node.sd or { }, asc = node.ascendancyName or "" }
						end
					end
					table.sort(priced, function(x, y)
						local vx, vy = x.pct / x.points, y.pct / y.points
						if vx ~= vy then return vx > vy end
						return x.id < y.id
					end)
					for i = #priced, 9, -1 do priced[i] = nil end
					r.nodes = priced
					if r.tried > 0 and #priced == 0 then
						why[#why + 1] = "None of the " .. r.tried .. " nearest passives for " .. m.name .. " changes this skill's number in Path of Building: "
							.. "what they do is in their lines, not in the number."
					end
				end
			end
		end
		return r
	end)
	-- At the level the character's level allows, were the attributes there.
	if reply.computed and carried > 0 and carried < top then
		local supportIds = { }
		for _, s in ipairs(reply.supports) do supportIds[#supportIds + 1] = s.gem end
		local ok, o = pcall(withSkill, id, d, top, supportIds, function(_, n)
			return quick(build.calcsTab:GetMiscCalculator(), { mainSocketGroup = n })
		end)
		if ok and o then reply.full = { level = top, dps = num(o.CombinedDPS), hit = num(o.AverageDamage) } end
	end
	collectgarbage()
	progress({ done = 100 })
	return reply
end

-- A tried skill into the build with its supports: one step to undo.
function commands.addskill(a)
	if not loaded then error("no build") end
	local id = tostring(a.gem or "")
	local d = build.data.gems[id]
	if not d or not d.grantedEffect or d.grantedEffect.support then error("no such skill") end
	local group = { label = "", enabled = true, gemList = { } }
	local inst = newGem(id, d)
	if tonumber(a.level) then inst.level = math.min(math.max(math.floor(tonumber(a.level)), 1), 40) end
	group.gemList[1] = inst
	for _, s in ipairs(type(a.supports) == "table" and a.supports or { }) do
		local sd = build.data.gems[tostring(s)]
		if sd and sd.grantedEffect and sd.grantedEffect.support then group.gemList[#group.gemList + 1] = newGem(tostring(s), sd) end
	end
	table.insert(build.skillsTab.socketGroupList, group)
	return skillsChanged(group)
end

-- The character and a mechanic's map as plain text, to talk an idea
-- through somewhere else. Made here, sent nowhere.
function commands.brief(a, progress)
	if not loaded then error("no build") end
	local s = summary()
	local out = build.calcsTab.mainOutput
	local t = { }
	local function add(line) t[#t + 1] = line end
	local function whole(v) return tostring(math.floor(num(v) + 0.5)) end
	add("Path of Exile 2 character, from Game Companion's planner (numbers by Path of Building's engine)")
	add(s.class .. (s.ascendancy ~= "" and (" / " .. s.ascendancy) or "") .. ", level " .. s.level)
	add("Main skill: " .. plain(s.skill) .. ", " .. whole(out.CombinedDPS) .. " DPS. Effective HP " .. whole(out.TotalEHP)
		.. ", life " .. whole(out.Life) .. ", energy shield " .. whole(out.EnergyShield) .. ", mana " .. whole(out.Mana)
		.. ", spirit " .. whole(out.Spirit) .. " (" .. whole(out.SpiritUnreserved) .. " free).")
	add("Strength " .. whole(out.Str) .. ", Dexterity " .. whole(out.Dex) .. ", Intelligence " .. whole(out.Int)
		.. ". Resistances: fire " .. whole(out.FireResist) .. ", cold " .. whole(out.ColdResist) .. ", lightning " .. whole(out.LightningResist)
		.. ", chaos " .. whole(statOf(out, "ChaosResist")) .. ".")
	add("")
	add("Skills:")
	for _, g in ipairs(build.skillsTab.socketGroupList or { }) do
		if g.enabled ~= false then
			local names = { }
			for _, gem in ipairs(g.gemList or { }) do
				if gem.enabled ~= false then names[#names + 1] = ((gem.gemData and gem.gemData.name) or gem.nameSpec or "?") .. " " .. tostring(gem.level or 1) end
			end
			if #names > 0 then add("- " .. table.concat(names, ", ")) end
		end
	end
	add("")
	add("Gear:")
	for _, slot in ipairs(build.itemsTab.orderedSlots) do
		local item = slot.selItemId and slot.selItemId ~= 0 and build.itemsTab.items[slot.selItemId] or nil
		if item and (not slot.nodeId or build.spec.allocNodes[slot.nodeId]) then
			local view = itemView(item)
			local lines = { }
			for _, line in ipairs(view.lines) do lines[#lines + 1] = line.text end
			add("- " .. slotLabel(slot) .. ": " .. view.name .. (view.base ~= "" and view.base ~= view.name and (" (" .. view.base .. ")") or "")
				.. (#lines > 0 and (": " .. table.concat(lines, "; ")) or ""))
		end
	end
	add("")
	local notables = { }
	for id, node in pairs(heldNodes()) do
		if not node.isQuestReward and (node.type == "Notable" or node.type == "Keystone") then
			notables[#notables + 1] = (node.dn or "") .. (node.ascendancyName and " [ascendancy]" or "") .. (build.spec.allocNodes[id] and "" or " [from an item]")
		end
	end
	table.sort(notables)
	add("Passive tree: " .. s.points .. " of " .. s.allowed .. " points. Notables taken: " .. table.concat(notables, ", ") .. ".")
	if (a.id and a.id ~= "") or (a.word and a.word ~= "") then
		local idea = commands.idea({ id = a.id, word = a.word, price = true }, progress)
		add("")
		add("Idea looked at: " .. idea.name)
		local titles = { makes = "Makes it", uses = "Uses it or pays off with it", scales = "Makes it stronger", with = "Goes with it", also = "Names it" }
		local function part(title, list, name)
			if #list == 0 then return end
			add("")
			add(title .. ":")
			local role
			for i, entry in ipairs(list) do
				if i > 40 then add("  (" .. (#list - 40) .. " more)") break end
				if entry.role ~= role then
					role = entry.role
					add(" " .. titles[role] .. ":")
				end
				local notes = { }
				if entry.yours and entry.yours ~= "" then notes[#notes + 1] = "in the build" end
				if entry.taken and entry.taken > 0 then notes[#notes + 1] = "taken" end
				if entry.dist and entry.dist < 1000 and entry.dist > 0 and (entry.taken or 0) == 0 then notes[#notes + 1] = entry.dist .. " points away" end
				if entry.asc and entry.asc ~= "" then notes[#notes + 1] = entry.asc end
				if entry.dps and entry.dps > 0 then notes[#notes + 1] = whole(entry.dps) .. " DPS in this build without supports" end
				for _, limit in ipairs(entry.limits or { }) do notes[#notes + 1] = limit.text end
				add("  - " .. name(entry) .. (#notes > 0 and (" [" .. table.concat(notes, "; ") .. "]") or "") .. ": " .. table.concat(entry.lines, " / "))
			end
		end
		part("Skills", idea.skills, function(x) return x.name end)
		part("Supports", idea.supports, function(x) return x.name end)
		part("Passives", idea.nodes, function(x) return x.name .. (x.count > 1 and (" x" .. x.count) or "") end)
		part("Uniques", idea.uniques, function(x) return x.name .. " (" .. x.base .. ")" end)
	end
	return { text = table.concat(t, "\n") }
end

-- One command line from the app: {"id": n, "fn": "...", "args": {...}}.
-- ------------------------------------------- following somebody's build

-- The taken points of the loaded build in the order they are reached from
-- the class's start (the ascendancy's from its own start).
local function inOrder(spec)
	local list, seen, queue = { }, { }, { }
	for id, node in pairs(spec.allocNodes) do
		if node.type == "ClassStart" or node.type == "AscendClassStart" then
			queue[#queue + 1] = node
			seen[id] = true
		end
	end
	table.sort(queue, function(x, y) return x.id < y.id end)
	local at = 1
	while queue[at] do
		local node = queue[at]
		at = at + 1
		local near = { }
		for _, other in ipairs(node.linked or { }) do
			if spec.allocNodes[other.id] and not seen[other.id] then
				seen[other.id] = true
				near[#near + 1] = other
			end
		end
		table.sort(near, function(x, y) return x.id < y.id end)
		for _, other in ipairs(near) do
			list[#list + 1] = other
			queue[#queue + 1] = other
		end
	end
	return list
end

-- What there is to follow in the loaded build: its points in order, its
-- skills with their supports (the main one first) and what it wears.
local function planOf()
	local spec = build.spec
	local nodes = { }
	for _, node in ipairs(inOrder(spec)) do
		local over = spec.hashOverrides[node.id]
		nodes[#nodes + 1] = {
			id = node.id, name = plain(node.dn or ""), kind = node.type or "Normal", asc = node.ascendancyName and true or nil,
			set = (node.allocMode or 0) > 0 and node.allocMode or nil, attr = node.isAttribute and over and over.dn or nil,
		}
	end
	local skills = { }
	for i, g in ipairs(build.skillsTab.socketGroupList or { }) do
		if g.enabled ~= false and not (g.source or g.sourceItem or g.sourceNode) then
			local entry, supports = nil, { }
			for _, gem in ipairs(g.gemList or { }) do
				local d = gem.gemData
				local e = d and d.grantedEffect
				if e and gem.enabled ~= false then
					local need = e.levels and e.levels[1] and num(e.levels[1].levelRequirement) or 1
					local id = gem.gemId or d.id
					if e.support then supports[#supports + 1] = { id = id, name = d.name, need = need }
					elseif not entry then entry = { id = id, name = d.name, need = need, main = i == (build.mainSocketGroup or 1) or nil } end
				end
			end
			if entry then
				entry.supports = supports
				table.insert(skills, entry.main and 1 or #skills + 1, entry)
			end
		end
	end
	local gear = { }
	for _, slot in ipairs(build.itemsTab.orderedSlots) do
		local name = slot.slotName
		local item = WORN[name] and (slot.selItemId or 0) ~= 0 and build.itemsTab.items[slot.selItemId] or nil
		if item then
			local v = itemView(item)
			gear[#gear + 1] = { slot = name, label = slotLabel(slot), name = v.name, base = v.base, rarity = v.rarity }
		end
	end
	return {
		class = spec.curClassName or "", ascendancy = (spec.curAscendClassName ~= "None" and spec.curAscendClassName) or "",
		level = build.characterLevel or 1, nodes = nodes, skills = skills, gear = gear,
	}
end

-- The game's own build file (its Build Planner's .build, which Mobalytics
-- offers for download): points, skills with supports, and what to wear as
-- text. PoB only writes these; here one is read into a new build.
local function fromGuide(text)
	local ok, g = pcall(json.decode, text)
	if not ok or type(g) ~= "table" or type(g.passives or g.skills) ~= "table" then error("This is not a build file.") end
	local tree = main:LoadTree(latestTreeVersion)
	local className, ascName
	for _, class in pairs(tree.classes) do
		for i = 1, #class.classes do
			local asc = class.classes[i]
			if asc.internalId == g.ascendancy or asc.name == g.ascendancy then className, ascName = class.name, asc.name end
		end
	end
	if not className then error("The file does not say which ascendancy it is for.") end
	commands.new({ class = className, ascendancy = ascName, level = 100 })
	local spec = build.spec
	local byName = { }
	for _, node in pairs(spec.nodes) do
		if node.stringId then byName[node.stringId] = node end
	end
	local wanted = { }
	for _, p in ipairs(g.passives or { }) do
		local node = byName[type(p) == "table" and p.id or p]
		if node then wanted[#wanted + 1] = { node = node, set = type(p) == "table" and tonumber(p.weapon_set) or 0 } end
	end
	-- Each point once the one before it is there; the way to a point the
	-- file forgot comes with it at the end.
	local attribute = ({ Witch = "Intelligence", Sorceress = "Intelligence", Monk = "Dexterity", Shadow = "Dexterity", Ranger = "Dexterity", Huntress = "Dexterity" })[className] or "Strength"
	local function pass(any)
		local moved = false
		for _, w in ipairs(wanted) do
			local node = w.node
			if not node.alloc and node.path and (any or #node.path == 1) then
				spec.allocMode = node.ascendancyName and 0 or w.set or 0
				if pcall(allocate, spec, node, attribute) and node.alloc then moved = true end
				if any and moved then break end
			end
		end
		spec.allocMode = 0
		return moved
	end
	while pass(false) or pass(true) do end
	local gems = { }
	for id, d in pairs(build.data.gems) do
		if d.gameId and (not gems[d.gameId] or id < gems[d.gameId]) then gems[d.gameId] = id end
	end
	local tab = build.skillsTab
	for _, s in ipairs(g.skills or { }) do
		local id = gems[type(s) == "table" and s.id or s]
		if id then
			local group = { label = "", enabled = true, gemList = { newGem(id, build.data.gems[id]) } }
			for _, sup in ipairs(type(s) == "table" and s.support_skills or { }) do
				local sid = gems[type(sup) == "table" and sup.id or sup]
				if sid then table.insert(group.gemList, newGem(sid, build.data.gems[sid])) end
			end
			table.insert(tab.socketGroupList, group)
			tab:ProcessSocketGroup(group)
		end
	end
	-- As many levels as the points need.
	local used = spec:CountAllocNodes()
	for level = 1, 100 do
		build.characterLevel = level
		if pointsAllowed(build.calcsTab.mainOutput) >= used then break end
	end
	build.configTab:BuildModList()
	build.modFlag, build.buildFlag = true, true
	frame()
	-- What to wear is words only (PoB's colour marks: "<rare>{Name}").
	local gear = { }
	for _, s in ipairs(g.inventory_slots or { }) do
		local words = tostring(s.additional_text or ""):gsub("<[^>]*>", ""):gsub("[{}]", "")
		local name = words:match("^%s*([^\n]+)")
		if name then
			local slot = tostring(s.inventory_id or ""):gsub("(%a)(%d)$", "%1 %2")
			gear[#gear + 1] = { slot = slot, label = slot, name = name:sub(1, 80), base = "", rarity = tostring(s.additional_text):match("<(%a+)>") or "" }
		end
	end
	return gear, tostring(g.name or "")
end

-- Looks at a build without opening it: a PoB code, or a build file's text.
-- What it is, what there is to follow in it, and its code. The open build
-- is put back as it was (its undo starts anew).
function commands.look(a)
	local before = loaded and build:SaveDB("code") or nil
	local text = tostring(a.text or "")
	local ok, value = pcall(function()
		local gear, name
		if text:match("^%s*{") then gear, name = fromGuide(text) else commands.load({ code = text }) end
		local plan = planOf()
		if gear and #gear > 0 then plan.gear = gear end
		local s = summary()
		return { plan = plan, name = name or "", skill = s.skill, points = s.points, dps = s.dps, ehp = num(build.calcsTab.mainOutput.TotalEHP), code = commands.code().code }
	end)
	if before then commands.load({ code = before }) else loaded = false end
	if not ok then error(value, 0) end
	return value
end

-- A build of the planner's folder beside the open one (MN, 2026-12-23:
-- several builds laid over each other): its points, skills and gear read
-- from its file, without opening it, so the open one and its undo stay.
function commands.peek(a)
	local text = gc_read_build(tostring(a.file or ""))
	if not text then error("That build is not in the planner's folder any more.") end
	local xml = common.xml.ParseXML(text)
	local root = xml and xml[1]
	if type(root) ~= "table" then error("That build could not be read.") end
	local function part(of, elem)
		for _, node in ipairs(of) do
			if type(node) == "table" and node.elem == elem then return node end
		end
	end
	-- The chosen one of several trees, skill sets and item sets.
	local function chosen(of, elem, want, byPlace)
		local place, first = 0, nil
		for _, node in ipairs(of or { }) do
			if type(node) == "table" and node.elem == elem then
				place = place + 1
				first = first or node
				if want and (byPlace and place == tonumber(want) or not byPlace and node.attrib.id == want) then return node end
			end
		end
		return first
	end
	local head = part(root, "Build") or { attrib = { } }
	local tree = main:LoadTree(latestTreeVersion)
	local nodes, points = { }, 0
	local trees = part(root, "Tree")
	local spec = trees and chosen(trees, "Spec", trees.attrib.activeSpec, true)
	if spec then
		local set = { }
		for _, node in ipairs(spec) do
			local n = type(node) == "table" and tonumber(tostring(node.elem):match("^WeaponSet(%d)$"))
			if n then for id in tostring(node.attrib.nodes or ""):gmatch("%d+") do set[tonumber(id)] = n end end
		end
		for id in tostring(spec.attrib.nodes or ""):gmatch("%d+") do
			local node = tree.nodes[tonumber(id)]
			if node and not node.isQuestReward then
				nodes[#nodes + 1] = { id = tonumber(id), set = set[tonumber(id)] }
				if not node.ascendancyName and not node.classesStart then points = points + 1 end
			end
		end
	end
	local skills = { }
	local all = part(root, "Skills")
	-- Files of before the skill sets hold the skills themselves.
	local skillSet = all and (chosen(all, "SkillSet", all.attrib.activeSkillSet) or all)
	local place = 0
	for _, g in ipairs(skillSet or { }) do
		if type(g) == "table" and g.elem == "Skill" then
			place = place + 1
			if g.attrib.enabled ~= "false" and not g.attrib.source then
				local entry, supports = nil, { }
				for _, gem in ipairs(g) do
					if type(gem) == "table" and gem.elem == "Gem" and gem.attrib.enabled ~= "false" then
						local d, id = build.data.gems[gem.attrib.gemId or ""], gem.attrib.gemId
						if not d then
							for other, one in pairs(build.data.gems) do
								if one.name == gem.attrib.nameSpec then d, id = one, other break end
							end
						end
						local e = d and d.grantedEffect
						if e and e.support then supports[#supports + 1] = { id = id, name = d.name }
						elseif e and not entry then entry = { id = id, name = d.name, level = tonumber(gem.attrib.level) or 1, main = tostring(place) == head.attrib.mainSocketGroup or nil } end
					end
				end
				if entry then
					entry.supports = supports
					table.insert(skills, entry.main and 1 or #skills + 1, entry)
				end
			end
		end
	end
	local gear = { }
	local items = part(root, "Items")
	local itemSet = items and (chosen(items, "ItemSet", items.attrib.activeItemSet) or items)
	local texts, worn = { }, { }
	for _, node in ipairs(items or { }) do
		if type(node) == "table" and node.elem == "Item" then
			for _, words in ipairs(node) do
				if type(words) == "string" and words:find("Rarity:") then texts[node.attrib.id] = words break end
			end
		end
	end
	for _, node in ipairs(itemSet or { }) do
		if type(node) == "table" and node.elem == "Slot" and texts[node.attrib.itemId] then worn[node.attrib.name] = texts[node.attrib.itemId] end
	end
	for _, slot in ipairs(build.itemsTab.orderedSlots) do
		local words = worn[slot.slotName]
		if words then
			local ok, item = pcall(function() return new("Item"):Item(words) end)
			if ok and item and item.base then
				gear[#gear + 1] = { slot = slot.slotName, label = slotLabel(slot), item = itemView(item), text = words }
			end
		end
	end
	return {
		file = a.file, class = head.attrib.className or "", ascendancy = head.attrib.ascendClassName ~= "None" and head.attrib.ascendClassName or "",
		level = tonumber(head.attrib.level) or 1, points = points, nodes = nodes, skills = skills, gear = gear,
	}
end

-- Keeps a build in the planner's folder without opening it; `replace`:
-- over the build of that name (a followed build updated from its page).
function commands.keep(a)
	local xml = decode(a.code)
	if not xml then error("That is not a Path of Building code.") end
	local file, why = gc_save_build(tostring(a.name or ""), xml, a.replace and true or false)
	if not file then error(why or "The build could not be saved.") end
	return { file = file }
end

-- How far the open build (the person's own character) is on the way of a
-- followed one (`plan`, from `look`), and what comes next: the points to
-- take now, the skills and supports it lacks, the gear that differs.
function commands.ahead(a)
	if not loaded then return { build = false } end
	local plan = a.plan or { }
	local spec = build.spec
	local s = summary()
	local other = plan.class ~= (spec.curClassName or "")
	local done, total = 0, 0
	local missing, ascMissing = { }, { }
	for _, n in ipairs(plan.nodes or { }) do
		total = total + 1
		if spec.allocNodes[n.id] then done = done + 1
		elseif spec.nodes[n.id] then table.insert(n.asc and ascMissing or missing, n) end
	end
	-- The next points along the build's own way, from what is taken.
	local free = math.max(0, num(s.allowed) - num(s.points))
	local reach = { }
	local function near(n)
		for _, l in ipairs(spec.nodes[n.id].linked or { }) do
			if spec.allocNodes[l.id] or reach[l.id] then return true end
		end
		return false
	end
	local next, most = { }, math.min(free > 0 and free or 8, 20)
	local moved = true
	while moved and #next < most do
		moved = false
		for _, n in ipairs(missing) do
			if #next >= most then break end
			if not reach[n.id] and not other and near(n) then
				reach[n.id] = true
				next[#next + 1] = n
				moved = true
			end
		end
	end
	local level = build.characterLevel or 1
	local skills = { }
	for _, want in ipairs(plan.skills or { }) do
		total = total + 1
		local at, have = 0, { }
		for i, g in ipairs(build.skillsTab.socketGroupList or { }) do
			for _, gem in ipairs(g.gemList or { }) do
				if at == 0 and gem.gemData and gem.gemData.name == want.name then at = i end
			end
		end
		if at == 0 then
			skills[#skills + 1] = { skill = want.name, name = want.name, id = want.id, need = want.need, now = num(want.need) <= level, group = 0 }
		else
			done = done + 1
			for _, gem in ipairs(build.skillsTab.socketGroupList[at].gemList) do
				if gem.gemData then have[gem.gemData.name] = true end
			end
		end
		for _, sup in ipairs(want.supports or { }) do
			total = total + 1
			if have[sup.name] then done = done + 1
			elseif at > 0 then
				skills[#skills + 1] = { skill = want.name, name = sup.name, id = sup.id, need = sup.need, now = num(sup.need) <= level, group = at, support = true }
			end
		end
	end
	local gear = { }
	for _, want in ipairs(plan.gear or { }) do
		local slot = build.itemsTab.slots[want.slot]
		local item = slot and (slot.selItemId or 0) ~= 0 and build.itemsTab.items[slot.selItemId] or nil
		local v = item and itemView(item)
		local same = v and (want.rarity == "unique" and v.name == want.name or want.rarity ~= "unique" and want.base ~= "" and v.base == want.base) or false
		gear[#gear + 1] = { slot = want.slot, label = want.label, name = want.name, base = want.base, rarity = want.rarity, have = v and v.name or "", same = same }
	end
	return {
		build = true, other = other, class = s.class, ascendancy = s.ascendancy, level = level, done = done, total = total, free = free,
		next = next, left = #missing, ascLeft = #ascMissing, skills = skills, gear = gear,
	}
end

-- Takes several points one after the other (the followed build's next
-- ones), each only when it hangs on the tree: [{ id, set, attr }].
function commands.takeall(a)
	if not loaded then error("no build") end
	local spec = build.spec
	local mode, count = spec.allocMode, 0
	for _, n in ipairs(a.nodes or { }) do
		local node = spec.nodes[tonumber(n.id) or 0]
		if node and not node.alloc and node.path and #node.path == 1 then
			spec.allocMode = tonumber(n.set) or 0
			if pcall(allocate, spec, node, n.attr or a.attribute) and node.alloc then count = count + 1 end
		end
	end
	spec.allocMode = mode
	if count == 0 then error("None of these points hangs on your tree yet.") end
	return treeChanged()
end

-- What the judgement of the build (pob_judge.lua, loaded next) works with.
gc_parts = {
	commands = commands, num = num, plain = plain, deltas = deltas, summary = summary, mainSkill = mainSkill, itemView = itemView,
	gemLines = gemLines, gemFlags = gemFlags, typeName = typeName, flagsOf = flagsOf, dealt = dealt, weaponsHeld = weaponsHeld,
	found = found, roleOf = roleOf, wordPattern = wordPattern, heldNodes = heldNodes,
	slotLabel = slotLabel, slotShown = slotShown, frame = frame,
	build = function() return build end,
	loaded = function() return loaded end,
	open = function(file) return commands.load({ file = file }) end,
	setAside = function() return { history = history, future = future, treePlan = treePlan } end,
	putBack = function(state) history, future, treePlan, loaded = state.history, state.future, state.treePlan, true end,
}
judge = gc_parts
-- pob_gear.lua takes the same parts after pob_judge.lua.
gc_gear = gc_parts

function gc_command(line)
	local m = json.decode(line)
	if type(m) ~= "table" then return end
	local reply = function(kind, value)
		gc_send(json.encode({ id = m.id, kind = kind, value = value }))
	end
	local fn = commands[m.fn or ""]
	if not fn then
		reply("error", "no such call: " .. tostring(m.fn))
		return
	end
	local ok, value = xpcall(function()
		return fn(m.args or { }, function(p) reply("progress", p) end)
	end, function(e)
		local text = tostring(e)
		pcall(gc_log, "error in " .. tostring(m.fn) .. ": " .. text)
		return (text:gsub("^[^:]*:%d+: ", ""))
	end)
	if ok then reply("reply", value) else reply("error", value) end
end
