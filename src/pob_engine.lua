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

local function stats(out)
	local list = { }
	for _, s in ipairs(STATS) do
		local v = out[s[1]]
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
-- an undo list for each of the tree, the skills and the items).
local history, future = { }, { }

local function partOf(name)
	return name == "tree" and build.spec or name == "skills" and build.skillsTab or build.itemsTab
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
	for id, node in pairs(spec.allocNodes) do
		alloc[#alloc + 1] = id
		if node.isAttribute and spec.hashOverrides[id] then attrs[tostring(id)] = spec.hashOverrides[id].dn or "" end
	end
	-- Weapon set points are a pool of their own: the fullest set counts.
	local used, asc, _, _, w1, w2, w3 = spec:CountAllocNodes()
	return {
		class = spec.curClassName or "",
		ascendancy = (spec.curAscendClassName ~= "None" and spec.curAscendClassName) or "",
		level = build.characterLevel or 1,
		skill = mainSkill(),
		treeVersion = spec.treeVersion or "",
		points = used - w1 - w2 - w3,
		ascPoints = asc,
		setPoints = math.max(w1, w2, w3),
		allowed = pointsAllowed(out),
		attrs = attrs,
		undo = #history > 0,
		redo = #future > 0,
		alloc = alloc,
		dps = dps(out),
		stats = stats(out),
	}
end

-- A PoB build code (base64url of zlib'd XML) or the XML itself.
local function decode(code)
	code = tostring(code or ""):gsub("%s", "")
	if code:sub(1, 1) == "<" then return code end
	local raw = common.base64.decode(code:gsub("-", "+"):gsub("_", "/"))
	if not raw or raw == "" then return nil end
	local xml = Inflate(raw)
	if not xml or xml == "" or not xml:find("<PathOfBuilding") then return nil end
	return xml
end

local loaded = false

local commands = { }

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

-- The tree's shape for drawing: nodes with place, kind and text, the links.
function commands.tree()
	local tree = build.spec.tree
	local nodes, links = { }, { }
	local seen = { }
	for id, node in pairs(tree.nodes) do
		if node.type ~= "OnlyImage" and node.x and node.y then
			local g = node.group or { }
			nodes[#nodes + 1] = {
				id = id, x = node.x, y = node.y, kind = node.type or "Normal",
				name = node.dn or "", sd = node.sd or { },
				asc = node.ascendancyName or "", gx = g.x or node.x, gy = g.y or node.y,
				o = node.o or 0,
			}
			for _, other in ipairs(node.linkedId or { }) do
				local a, b = math.min(id, other), math.max(id, other)
				local key = a .. ":" .. b
				local on = tree.nodes[other]
				if not seen[key] and on and on.type ~= "OnlyImage" then
					seen[key] = true
					links[#links + 1] = { a, b }
				end
			end
		end
	end
	local radii = { }
	for i, r in ipairs(tree.orbitRadii or { }) do radii[i] = r end
	return {
		version = build.spec.treeVersion or "",
		nodes = nodes, links = links, radii = radii,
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
		if p and p.singleStat and p.singleStat ~= 0 and not node.alloc then
			values[#values + 1] = { id = id, v = num(p.singleStat), path = num(p.pathPower or p.singleStat),
				dist = node.pathDist or 0, name = node.dn or "" }
			if not node.ascendancyName then max = math.max(max, num(p.singleStat)) end
		end
	end
	return { stat = stat.stat, label = stat.label, max = max, nodes = values }
end

local DELTAS = { "FullDPS", "CombinedDPS", "Life", "EnergyShield", "Mana", "Spirit", "Armour", "Evasion",
	"FireResist", "ColdResist", "LightningResist", "ChaosResist", "TotalEHP", "Str", "Dex", "Int" }

local function deltas(before, after)
	local d = { }
	for _, k in ipairs(DELTAS) do
		local v = num(after[k]) - num(before[k])
		if math.abs(v) > 1e-6 then d[k] = v end
	end
	d.dps = dps(after) - dps(before)
	return d
end

-- What taking a node (with its path) or leaving it (with what hangs on it) changes.
function commands.node(a)
	if not loaded then error("no build") end
	local node = build.spec.nodes[tonumber(a.id)]
	if not node then error("no such node") end
	local calcFunc, base = build.calcsTab:GetMiscCalculator()
	local over = { }
	if node.alloc then
		over.removeNodes = { }
		for _, n in pairs(node.depends or { node }) do over.removeNodes[n] = true end
	else
		over.addNodes = { }
		for _, n in pairs(node.path or { node }) do over.addNodes[n] = true end
	end
	local out = calcFunc(over)
	-- The points a click would take or give back, for the picture.
	local path = { }
	for _, n in ipairs(node.alloc and node.depends or node.path or { }) do path[#path + 1] = n.id end
	return { id = node.id, alloc = node.alloc and true or false, points = node.alloc and #(node.depends or { 1 }) or #(node.path or { 1 }),
		reach = node.alloc or node.path ~= nil, path = path, delta = deltas(base, out) }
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
	-- Points are taken for the whole character, not for one weapon set.
	local mode = spec.allocMode
	local was = node.alloc and true or false
	spec.allocMode = 0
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
		error("That point cannot be reached from your tree.")
	end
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
	history, future = { }, { }
	build.characterLevel = math.min(math.max(math.floor(tonumber(a.level) or 1), 1), 100)
	build.characterLevelAutoMode = false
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
	local file, why = gc_save_build(tostring(a.name or ""), xml, a.replace and true or false)
	if not file then error(why or "The build could not be saved.") end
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
	local lines = { }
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
			end
		end
	end
	add(item.enchantModLines, "enchant")
	add(item.runeModLines, "rune")
	add(item.implicitModLines, "implicit")
	add(item.explicitModLines, "explicit")
	local base = { }
	local a, w = item.armourData, item.weaponData and item.weaponData[1]
	if a then
		if num(a.Armour) > 0 then base[#base + 1] = { "Armour", num(a.Armour) } end
		if num(a.Evasion) > 0 then base[#base + 1] = { "Evasion", num(a.Evasion) } end
		if num(a.EnergyShield) > 0 then base[#base + 1] = { "Energy Shield", num(a.EnergyShield) } end
		if num(a.BlockChance) > 0 then base[#base + 1] = { "Block", num(a.BlockChance) } end
	end
	if w and num(w.TotalDPS) > 0 then
		base[#base + 1] = { "Weapon DPS", num(w.TotalDPS) }
	end
	local title = item.title or ""
	local baseName = item.baseName or ""
	if title == "" then title = item.name or baseName end
	return {
		name = plain(title), base = plain(baseName), rarity = RARITY[item.rarity or ""] or "normal",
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
		if taken and (item or (WORN[name] and shown)) then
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
		groups[#groups + 1] = {
			index = i, label = plain(label), on = g.enabled ~= false, main = i == main,
			slot = g.slot or "", granted = (g.source or g.sourceItem or g.sourceNode) and true or false,
			inFull = g.includeInFullDPS and true or false, active = active, gems = gems, dps = 0,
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

function commands.dropgroup(a)
	if not loaded then error("no build") end
	groupAt(a.group, true)
	dropGroup(tonumber(a.group))
	return skillsChanged(nil)
end

-- An item copied in the game against what is worn: every slot it could go
-- in, with what changes if it replaces the piece there.
function commands.compare(a)
	if not loaded then return { build = false } end
	local text = tostring(a.item or "")
	local ok, item = pcall(function() return new("Item"):Item(text) end)
	if not ok or not item or not item.base then error("The item could not be read.") end
	local tab = build.itemsTab
	local calcFunc, base = build.calcsTab:GetMiscCalculator()
	local slots = { }
	for _, slot in ipairs(tab.orderedSlots) do
		local name = slot.slotName
		local taken = not slot.nodeId or build.spec.allocNodes[slot.nodeId]
		if taken and slotShown(slot) and not name:match("^Flask") and not name:match("^Charm") and tab:IsItemValidForSlot(item, name) then
			local worn = slot.selItemId and slot.selItemId ~= 0 and tab.items[slot.selItemId] or nil
			local okCalc, out = pcall(calcFunc, { repSlotName = name, repItem = item })
			if okCalc and out then
				slots[#slots + 1] = {
					slot = name, label = slotLabel(slot), worn = worn and plain(worn.title or worn.name or "") or "",
					delta = deltas(base, out),
				}
			end
		end
	end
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
	tab:AddItem(item, true)
	slot:SetSelItemId(item.id)
	tab:PopulateSlots()
	did("items")
	frame()
	return summary()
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

-- A change's worth for the goal: percent of what the build has now (for
-- both, the mean of the two).
local function worth(base, out, goal)
	local function gain(after, before)
		if before > 0 then return (after / before - 1) * 100 end
		return after > 0 and 100 or 0
	end
	local d = gain(dps(out), dps(base))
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
			local calcFunc, base = build.calcsTab:GetMiscCalculator()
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
	local calcFunc, base = build.calcsTab:GetMiscCalculator()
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
	if goal == "defence" then return dps(out) < dps(origin) * 0.98 end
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
	local before = signature(spec)
	local saved = spec:CreateUndoState()
	local mode = spec.allocMode
	spec.allocMode = 0
	local _, origin = build.calcsTab:GetMiscCalculator()
	local steps = { }
	local spent = 0
	local final, total
	local known = { }
	local ok, err = pcall(function()
		for round = 1, 60 do
			local calcFunc, base = build.calcsTab:GetMiscCalculator()
			local used, _, _, _, w1, w2, w3 = spec:CountAllocNodes()
			local free = math.max(0, pointsAllowed(base) - (used - w1 - w2 - w3))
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
							if not plainNode(n) or (n.allocMode or 0) ~= 0
								or (n.type == "Socket" and (spec.jewels[n.id] or 0) ~= 0) then fine = false end
						end
						if fine then
							local okCalc, out = pcall(calcFunc, { removeNodes = set })
							if okCalc and out then outs[#outs + 1] = { node = node, n = #deps, set = set, worth = worth(base, out, goal) } end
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
				local okCalc, out = pcall(calcFunc, { addNodes = entry.set })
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
							local okCalc, out = pcall(calcFunc, { addNodes = add.set, removeNodes = take and take.set or nil })
							if okCalc and out and not broken(base, out) and not tooDear(origin, out, goal) then
								-- The first of equals wins: the same answer every time.
								local w = worth(base, out, goal)
								if not best or w > best.worth + 1e-9 then best = { add = add, take = take, worth = w } end
							end
						end
					end
				end
			end
			if not best or best.worth < 0.05 then break end
			local step = { out = { }, into = { }, worth = best.worth }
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
		local _, after = build.calcsTab:GetMiscCalculator()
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
	return { goal = goal, points = budget, moved = spent, steps = steps, alloc = final.alloc, delta = total.delta, worth = total.worth }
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
		local function tried()
			local okCalc, out = pcall(calcFunc, over)
			tidy()
			return okCalc and out and num(out.CombinedDPS) or 0
		end
		-- What each support there brings.
		local have, weakest = { }, nil
		for k, gem in ipairs(g.gemList) do
			local d = gem.gemData
			if d and d.grantedEffect and d.grantedEffect.support and gem.enabled ~= false then
				table.remove(g.gemList, k)
				local without = tried()
				table.insert(g.gemList, k, gem)
				local entry = { index = k, name = d.name, brings = now - without }
				have[#have + 1] = entry
				if not weakest or entry.brings < weakest.brings then weakest = entry end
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
				if fit then
					local inst = newGem(id, d)
					inst.gemData = d
					table.insert(g.gemList, inst)
					local with = tried()
					table.remove(g.gemList)
					if with > now then fits[#fits + 1] = { id = id, name = d.name, lineage = e.isLineage and true or false, gain = with - now, inst = inst } end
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
				local with = tried()
				table.remove(g.gemList)
				table.insert(g.gemList, weakest.index, gem)
				if (with - now) / now > 0.01 then
					idea.swap = { index = weakest.index, out = weakest.name, brings = weakest.brings, gain = with - now, pct = (with - now) / now * 100 }
				end
			end
			if rare and rare.gain > f.gain then idea.rare = { gem = rare.id, name = rare.name, gain = rare.gain, pct = rare.gain / now * 100 } end
			if not idea.room and not idea.swap then idea = json.null else taken[f.name] = true end
		end
		local label = plain(g.displayLabel or g.label or "")
		if label == "" then label = skillsOf[1].activeEffect and skillsOf[1].activeEffect.grantedEffect.name or "Skill" end
		groups[#groups + 1] = { group = i, label = label, dps = now, main = o.main, supports = have, idea = idea }
		progress({ done = math.floor(n / #order * 100) })
	end
	collectgarbage()
	return { groups = groups }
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

-- One command line from the app: {"id": n, "fn": "...", "args": {...}}.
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
