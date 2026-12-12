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

local function summary()
	local spec = build.spec
	local out = build.calcsTab.mainOutput
	local alloc = { }
	local used = 0
	for id, node in pairs(spec.allocNodes) do
		alloc[#alloc + 1] = id
		if node.type ~= "ClassStart" and node.type ~= "AscendClassStart" then used = used + 1 end
	end
	return {
		class = spec.curClassName or "",
		ascendancy = (spec.curAscendClassName ~= "None" and spec.curAscendClassName) or "",
		level = build.characterLevel or 1,
		skill = mainSkill(),
		treeVersion = spec.treeVersion or "",
		points = used,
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

function commands.load(a)
	local xml = decode(a.code)
	if not xml then
		error("That is not a Path of Building code.")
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
	return { id = node.id, alloc = node.alloc and true or false, points = node.alloc and #(node.depends or { 1 }) or #(node.path or { 1 }), delta = deltas(base, out) }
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
