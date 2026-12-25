-- The build planner's judgement of the open build (MN, 2026-12-23): what the
-- character does (its skill, damage, crits, flasks, ailments: MY BUILD), which
-- passive points do something for it and why not, and what to tick under
-- CONFIG. Path of Building computes every number; the reasons come from the
-- game's own wording of points, gear and gems. Loaded after pob_engine.lua.

local E = gc_parts
local facts
gc_parts = nil
local commands, num, plain = E.commands, E.num, E.plain

-- What only the person knows (`commands.profile`): fight "boss", "maps" or
-- "both"; skills: the names of those that count as theirs, freeze: whether
-- the build lives on freezing (both nil for "as found"); moves "moving" or "standing"; hit "often" or "seldom"; infusions,
-- curses, totems: true or false; crit, mana, life: "auto", "yes", "no";
-- damage: a list of types; ailments: a list, both nil for "as found".
local profile = { }

local ELEMENTS = { "Physical", "Fire", "Cold", "Lightning", "Chaos" }
local AILMENTS = { "Shock", "Electrocute", "Chill", "Freeze", "Ignite", "Bleed", "Poison" }

local function setOf(list)
	local set = { }
	for _, v in ipairs(list or { }) do set[v] = true end
	return set
end
local function has(text, ...)
	for _, p in ipairs({ ... }) do
		if text:find(p) then return true end
	end
	return false
end
-- A line of the game as one lower-case text.
local function low(line)
	return (tostring(line):gsub("%s*\n%s*", " "):lower())
end
local function listed(names)
	if #names < 2 then return names[1] or "" end
	return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- ---------------------------------------------------- what the build does

-- A gem of the build, also a skill an item or a point grants that is no gem
-- of its own (PoB then has only the skill).
local function gemOf(gem)
	if gem.gemData then return gem.gemData end
	local e = gem.grantedEffect
	return e and { id = gem.skillId, name = plain(e.name or ""), grantedEffect = e } or nil
end

-- Everything of the build that says something: { name, kind, lines }.
local function sources()
	local build, list = E.build(), { }
	for _, g in ipairs(build.skillsTab.socketGroupList or { }) do
		if g.enabled ~= false then
			for _, gem in ipairs(g.gemList or { }) do
				local d = gemOf(gem)
				if d and gem.enabled ~= false then
					list[#list + 1] = { name = d.name, kind = "gem", support = d.grantedEffect.support and true or nil, lines = E.gemLines(gem.gemId or d.id or d.name, d, 20) }
				end
			end
		end
	end
	for _, slot in ipairs(build.itemsTab.orderedSlots) do
		local item = (slot.selItemId or 0) ~= 0 and build.itemsTab.items[slot.selItemId] or nil
		if item and (not slot.nodeId or build.spec.allocNodes[slot.nodeId]) then
			local v, lines = E.itemView(item), { }
			for _, l in ipairs(v.lines) do lines[#lines + 1] = l.text end
			list[#list + 1] = { name = v.name, kind = "item", lines = lines }
		end
	end
	for id, node in pairs(E.heldNodes()) do
		if #(node.sd or { }) > 0 then list[#list + 1] = { name = plain(node.dn or ""), kind = "point", id = id, lines = node.sd, notable = node.type == "Notable" or node.type == "Keystone" } end
	end
	for _, s in ipairs(list) do
		s.low = { }
		for i, l in ipairs(s.lines) do s.low[i] = low(l) end
	end
	return list
end

-- The types of every skill the character uses itself, and their gems.
local function ownTypes()
	local types, first = { }, { }
	for _, g in ipairs(E.build().skillsTab.socketGroupList or { }) do
		if g.enabled ~= false then
			for _, gem in ipairs(g.gemList or { }) do
				local d = gemOf(gem)
				if d and gem.enabled ~= false and not d.grantedEffect.support then
					for name in pairs(E.gemFlags(gem.gemId or d.id or d.name, d).has) do
						types[name] = true
						first[name] = first[name] or d.name
					end
				end
			end
		end
	end
	return types, first
end

local function wornFlask(kind)
	local items = E.build().itemsTab
	for _, name in ipairs({ "Flask 1", "Flask 2", "Flask 3" }) do
		local slot = items.slots[name]
		local item = slot and (slot.selItemId or 0) ~= 0 and items.items[slot.selItemId]
		if item and item.base and tostring(item.base.subType or "") == kind then
			local flask = { name = plain(item.title or item.name or item.baseName or "") }
			for _, l in ipairs(E.itemView(item).lines) do
				if has(low(l.text), "cannot be used but applies its effect constantly") then flask.constant = true end
			end
			return flask
		end
	end
end

-- A support that would work against how the build plays: it uses the
-- freeze up, or costs life that is always 1.
E.against = function(id, d)
	local f = facts()
	for _, l in ipairs(E.gemLines(id, d, 20)) do
		l = low(l)
		if f.freeze and (has(l, "consum") and has(l, "freez", "frozen") or has(l, "cannot freeze")) then return true end
		if f.inoculated and has(l, "sacrifices? .*life") then return true end
	end
	return false
end

-- What of a support PoB does not compute: the game's lines for the stats
-- its data has no rule for. Such a support is never called useless.
local ONLY_TRIGGERS = { ["support_spell_cascade_number_of_cascades_per_side"] = true }
local WORDS_ONLY = { "art_variation", "visual", "quality_display", "^display_", "show_" }
E.uncounted = function(d)
	local known = E.build().data.skillStatMap
	for _, set in ipairs(d.grantedEffect.statSets or { }) do
		for _, list in ipairs({ set.stats or { }, set.constantStats or { } }) do
			for _, stat in ipairs(list) do
				local name = type(stat) == "table" and stat[1] or stat
				if ONLY_TRIGGERS[name] or not (known[name] or set.statMap and set.statMap[name]) and not has(name, unpack(WORDS_ONLY)) then return true end
			end
		end
	end
	return false
end

-- What PoB's number for a skill leaves out, where that decides about it.
local BEYOND = {
	["Frost Wall"] = "The number is the explosion of one crystal. A wall has many, and each one explodes.",
}

-- Every skill of the character's own that hits, each computed as the main
-- skill in turn (PoB computes one at a time), also those inside a skill
-- that casts others: { name, group, at, main, hit, dps, speed, crit,
-- supports, chance = { Shock, ... }, deals }.
local function skillScan()
	local build = E.build()
	local calcFunc = build.calcsTab:GetMiscCalculator()
	local list, seen = { }, { }
	local mainAt = build.mainSocketGroup or 1
	for i, g in ipairs(build.skillsTab.socketGroupList or { }) do
		if g.enabled ~= false then
			local supports = 0
			for _, gem in ipairs(g.gemList or { }) do
				local d = gem.gemData
				if d and gem.enabled ~= false and d.grantedEffect.support then supports = supports + 1 end
			end
			local was = g.mainActiveSkill
			for k, skill in ipairs(g.displaySkillList or { }) do
				local effect = skill.activeEffect and skill.activeEffect.grantedEffect
				local types = skill.skillTypes or { }
				local name = effect and plain(effect.name or "") or ""
				if name ~= "" and #list < 14 and (types[SkillType.Hit] or types[SkillType.Attack] or types[SkillType.Damage]) then
					g.mainActiveSkill = k
					local ok, out = pcall(calcFunc, { mainSocketGroup = i })
					if ok and out and num(out.AverageDamage) > 0 then
						local s = {
							name = name, group = i, at = k, main = i == mainAt and k == (was or 1), supports = supports,
							hit = num(out.AverageDamage), dps = num(out.CombinedDPS), crit = num(out.CritChance),
							speed = num(out.HitSpeed) > 0 and num(out.HitSpeed) or num(out.Speed),
							granted = (skill.activeEffect.srcInstance and skill.activeEffect.srcInstance.gemData and skill.activeEffect.srcInstance.gemData.grantedEffect.support or g.source or g.sourceItem or g.sourceNode) and true or nil,
							chance = {
								Shock = num(out.ShockChanceOnHit), Ignite = num(out.IgniteChanceOnHit), Chill = num(out.ChillChanceOnHit),
								Bleed = math.max(num(out.BleedChanceOnHit), num(out.BleedChance)), Poison = math.max(num(out.PoisonChanceOnHit), num(out.PoisonChance)),
								Freeze = num(out.FreezeBuildupAvg), Electrocute = num(out.LightningHitAverage) > 0 and num(out.ElectrocuteBuildupAvg) or 0,
							},
							eatsFreeze = types[SkillType.SkillConsumesFreeze] and true or nil,
							deals = E.dealt(out), beyond = BEYOND[name],
						}
						-- The same skill twice: the stronger one speaks for it.
						local other = seen[name]
						if other and not s.main and (list[other].main or list[other].hit >= s.hit) then s = nil end
						if s then
							if other then list[other] = s else list[#list + 1] = s; seen[name] = #list end
						end
					end
				end
			end
			g.mainActiveSkill = was
		end
	end
	return list
end

local cache, cacheOf
-- The build's facts, kept until something of it changes.
facts = function()
	local build = E.build()
	local out = build.calcsTab.mainOutput or { }
	if cache and cacheOf == out then return cache end
	local env = build.calcsTab.mainEnv
	local skill = env and env.player and env.player.mainSkill
	local f = { out = out, skill = E.mainSkill(), sources = sources(), givers = { }, life = { }, worn = { } }
	f.types, f.first = ownTypes()
	f.main = E.flagsOf(skill)
	f.mainTypes = { }
	for k, v in pairs(skill and skill.skillTypes or { }) do
		local name = v and E.typeName(k)
		if name then f.mainTypes[name] = true end
	end
	-- Damage: what the main skill's hits hold, or as the person says.
	f.dealsFound = E.dealt(out)
	f.deals = setOf(profile.damage or f.dealsFound)
	-- Whether crits happen, and what stops them.
	f.critChance = num(out.CritChance)
	local ok, never = pcall(function()
		local cfg = skill and skill.skillCfg
		if not skill or not skill.skillModList:Flag(cfg, "NeverCrit") then return nil end
		for _, r in ipairs(skill.skillModList:Tabulate("FLAG", cfg, "NeverCrit")) do
			local from = tostring(r.mod.source or "")
			local id = from:match("^Skill:(.+)$")
			local gem = id and build.data.skills[id]
			if gem then return gem.name end
			return (from:gsub("^[^:]*:%d*:?", ""))
		end
		return "a line of the build"
	end)
	f.neverCrit = ok and never or nil
	f.crits = f.critChance > 0
	-- The other skills: a build is all of them (MN, 2026-12-24: one skill
	-- freezes, another does the boss's damage).
	local fine, list = pcall(skillScan)
	f.skills = fine and list or { }
	if not fine then gc_log("skills scan: " .. tostring(list)) end
	f.dealer = { }
	for _, s in ipairs(f.skills) do
		for _, e in ipairs(s.deals) do f.dealer[e] = f.dealer[e] or s.name end
		if s.crit > 0 and not s.main then f.critBy = f.critBy or s end
	end
	if profile.crit == "yes" then f.crits = true elseif profile.crit == "no" then f.crits = false end
	f.speed = num(out.HitSpeed) > 0 and num(out.HitSpeed) or num(out.Speed)
	f.inoculated = out.ChaosInoculation and true or false
	-- Something that hands life's recovery on ("Excess Life Recovery from
	-- Regeneration is applied to Energy Shield") makes life lines count.
	for _, x in ipairs(f.sources) do
		for _, l in ipairs(x.low) do
			if has(l, "excess life", "life recovery .*energy shield", "life regeneration .*energy shield", "life leech .*energy shield", "energy shield instead of life", "energy shield equal to .*life") then f.lifeFeeds = x.name end
		end
	end
	-- The flasks: `usable` when one is pressed and so "used".
	f.mana, f.lifeFlask = wornFlask("Mana"), wornFlask("Life")
	local function usable(flask, said)
		if said == "yes" then return true end
		if said == "no" then return false end
		return flask ~= nil and not flask.constant
	end
	f.manaUsed, f.lifeUsed = usable(f.mana, profile.mana), usable(f.lifeFlask, profile.life)
	-- Ailments: the chance of one hit, or what one hit builds up, in percent.
	f.chance = {
		Shock = num(out.ShockChanceOnHit), Ignite = num(out.IgniteChanceOnHit), Chill = num(out.ChillChanceOnHit),
		Bleed = math.max(num(out.BleedChanceOnHit), num(out.BleedChance)), Poison = math.max(num(out.PoisonChanceOnHit), num(out.PoisonChance)),
		Freeze = num(out.FreezeBuildupAvg), Electrocute = f.deals.Lightning and num(out.ElectrocuteBuildupAvg) or 0,
	}
	-- Another skill of the build may be the one that freezes or shocks.
	f.by = { }
	for _, a in ipairs(AILMENTS) do f.by[a] = { name = f.skill, chance = f.chance[a], speed = f.speed } end
	for _, s in ipairs(f.skills) do
		for _, a in ipairs(AILMENTS) do
			if s.chance[a] > f.by[a].chance then f.by[a] = { name = s.name, chance = s.chance[a], speed = s.speed } end
		end
	end
	-- PoB gives a buildup for Electrocute whether or not something of the
	-- build may electrocute at all.
	f.found = { }
	for _, a in ipairs(AILMENTS) do if f.by[a].chance >= 1 then f.found[#f.found + 1] = a end end
	f.ail = setOf(profile.ailments or f.found)
	-- What keeps the character alive: the largest pool, and what stops hits.
	local es, life = num(out.EnergyShield), num(out.Life)
	f.alive = f.inoculated and "Energy Shield, with Chaos Inoculation" or es > life and "Energy Shield" or es > life * 0.4 and "Life and Energy Shield" or "Life"
	f.aliveWhy = f.inoculated and "life is always 1" or string.format("%d Energy Shield, %d life", es, life)
	f.weapons = { }
	for _, w in ipairs(E.weaponsHeld()) do f.weapons[w.type] = true end
	-- Whether the build lives on freezing: what of its gear, supports and
	-- notables speaks of it.
	f.freezers = { }
	for _, s in ipairs(f.sources) do
		if s.kind ~= "gem" or s.support then
			for _, l in ipairs(s.low) do
				if has(l, "freez", "frozen", "immobilisation buildup") and not has(l, "on you", "of freeze on", "you are frozen", "be frozen", "cannot freeze") then f.freezers[#f.freezers + 1] = s.name break end
			end
		end
	end
	for _, s in ipairs(f.skills) do
		if s.eatsFreeze then f.freezers[#f.freezers + 1] = s.name end
	end
	-- The enemy ticked as frozen (the person's own setting, or it came with
	-- the build) speaks for it too.
	local ticked = (build.configTab.input or { }).conditionEnemyFrozen == true
	-- A skill of many hits freezes better than its one hit says; the person
	-- may name another.
	for _, s in ipairs(f.skills) do
		if s.chance.Freeze > 0 and (profile.freezer == s.name or not profile.freezer and s.beyond) then
			f.by.Freeze = { name = s.name, chance = s.chance.Freeze, speed = s.speed, many = s.beyond and true }
		end
	end
	-- Several cold skills, one that freezes with many hits, one that lives on
	-- frozen enemies and what in the gear, gems and tree speaks of it.
	local cold = 0
	for _, s in ipairs(f.skills) do if s.chance.Freeze > 0 then cold = cold + 1 end end
	f.freezeFound = f.by.Freeze.chance > 0 and #f.freezers + (ticked and 2 or 0) + (cold >= 3 and 1 or 0) + (f.by.Freeze.many and 1 or 0) >= 3
	f.freeze = profile.freeze == nil and f.freezeFound or profile.freeze == true
	if f.freeze and not profile.ailments then f.ail.Freeze = true end
	-- The skills that count: as the person says, else the main one and up
	-- to three they put supports into.
	local named = profile.skills and setOf(profile.skills)
	local others = { }
	for _, s in ipairs(f.skills) do
		if s.main then s.counts = true
		elseif named then s.counts = named[s.name] or false
		elseif s.supports >= 2 and not s.granted then others[#others + 1] = s end
	end
	table.sort(others, function(x, y) return x.supports == y.supports and x.hit > y.hit or x.supports > y.supports end)
	for i, s in ipairs(others) do s.counts = i <= 3 end
	if f.freeze and not named then
		for _, s in ipairs(f.skills) do if s.name == f.by.Freeze.name then s.counts = true end end
	end
	cache, cacheOf = f, out
	return f
end

-- What "stronger" looks at beside the main skill (pob_engine.lua's worth):
-- { skills = { { group, at, name } }, freeze = { group, at, name } or nil }.
E.counted = function()
	local f = facts()
	local list, freeze = { }, nil
	for _, s in ipairs(f.skills) do
		if s.counts and not s.main and #list < 3 then list[#list + 1] = s end
	end
	if f.freeze then
		for _, s in ipairs(f.skills) do if s.name == f.by.Freeze.name then freeze = s end end
	end
	return { skills = list, freeze = freeze }
end

-- Who in the build gives something (a buff, a charge): the names of what
-- names it as its giver, but for the point `skip` itself.
local function givers(f, pats, skip)
	local names, seen = { }, { }
	for _, s in ipairs(f.sources) do
		if s.id ~= skip or skip == nil then
			for _, l in ipairs(s.low) do
				local at = E.found(l, pats)
				if at and not has(l, "against you", "lose ", "maximum number of") and not seen[s.name] then
					local role = E.roleOf(l, at)
					-- "Gain Arcane Surge after spending ...": the word right
					-- before says it, whatever the rest of the line counts.
					local before = l:sub(1, at - 1)
					-- "You have Arcane Surge": always.
					if before:find("^you have $") or before:find("%f[%a]gains? [%w%%%-]*%s?$") or before:find("%f[%a]grants? [%w%%%-]*%s?$") then role = "makes" end
					if role == "makes" or (s.kind == "gem" and not s.support and role ~= "uses") then
						seen[s.name] = true
						names[#names + 1] = s.name
					end
				end
			end
		end
	end
	table.sort(names)
	return names
end
local function giver(f, word, skip)
	local key = word .. ":" .. tostring(skip)
	local g = f.givers[key]
	if not g then
		g = givers(f, { E.wordPattern(word) }, skip)
		f.givers[key] = g
	end
	return g
end

-- ------------------------------------------------------ a line, judged

local function noCrits(f)
	if profile.crit == "no" then return "You said you do not crit." end
	if f.neverCrit then return f.neverCrit .. " stops " .. f.skill .. " from critting." end
	return f.skill .. " has no crit chance."
end
local function noMana(f)
	if profile.mana == "no" then return "You said you use no mana flask." end
	if f.mana then return f.mana.name .. " runs all the time and can't be used, so you never \"use a Mana Flask\" and its charges do nothing." end
	return "You wear no mana flask."
end
local function noLife(f)
	if profile.life == "no" then return "You said you use no life flask." end
	if f.lifeFlask then return f.lifeFlask.name .. " runs all the time and can't be used." end
	return "You wear no life flask."
end

-- A line about what enemies have or cannot do, not about you ("Targets
-- Cursed by you have 50% reduced Life Regeneration Rate").
local function theirs(l)
	return has(l, "^enemies ", "^targets ", "^cursed enemies", "^nearby enemies", "of targets ", "^hits break", "enemies you [%a ]+ cannot", "their maximum life", "enemy armour", "your blood ground")
end

-- What a line needs from the build. Each: the words that call for it, and
-- a test that says true, or false with the reason. A line all of whose
-- needs are met works; one without any is left open.
local function skillKind(word, flag, what)
	return { { word }, function(f)
		if f.types[flag] then return true, f.first[flag] .. " is one." end
		return false, "None of your skills is " .. what .. "."
	end, any = "kind" }
end
-- Something of the build that names the word without using it or making it
-- stronger: it may give it in words the planner does not know.
local function naming(f, word, skip)
	local pats = { E.wordPattern(word) }
	for _, s in ipairs(f.sources) do
		if s.id == nil or s.id ~= skip then
			for _, l in ipairs(s.low) do
				local at = E.found(l, pats)
				if at and not has(l, "against you", "lose ", "maximum number of", "minions?", "allies", "companions?") then
					local role = E.roleOf(l, at)
					if role ~= "uses" and role ~= "scales" then return s.name end
				end
			end
		end
	end
end
-- Whether a gem, an item or a notable speaks of it at all. No number can
-- show that a buff is missing, so the claim that nothing gives one is made
-- only where nothing but small points names it.
local function speaking(f, word, skip)
	local pats = { E.wordPattern(word) }
	for _, s in ipairs(f.sources) do
		if (s.kind ~= "point" or s.notable) and (s.id == nil or s.id ~= skip) then
			for _, l in ipairs(s.low) do
				if E.found(l, pats) and not has(l, "against you", "minions?", "allies", "companions?") then return true end
			end
		end
	end
	return false
end
-- What else of the build changes it ("66% less effect of Archon Buffs").
local function changing(f, word, skip)
	local pats = { E.wordPattern(word) }
	for _, s in ipairs(f.sources) do
		if s.kind == "point" and s.id ~= skip and s.notable then
			for _, l in ipairs(s.low) do
				local at = E.found(l, pats)
				if at and E.roleOf(l, at) == "scales" then return s.name end
			end
		end
	end
end
local function given(words, word, what)
	return { words, function(f, l, skip)
		-- The line gives it itself.
		local at = E.found(l, { E.wordPattern(word) })
		if at and (E.roleOf(l, at) == "makes" or l:sub(1, at - 1):find("^you have $")) and not has(l, "minions?", "allies", "companions?", "if you would gain", "when you gain") then
			local by = changing(f, word, skip)
			return true, "It gives you " .. what .. " itself" .. (by and ", and " .. by .. " changes how it works." or ".")
		end
		-- "Endurance, Frenzy and Power Charge Duration": any of them will do.
		if has(l, "charge") and has(l, "power") and has(l, "frenzy") then
			for _, c in ipairs({ "Power Charge", "Frenzy Charge", "Endurance Charge" }) do
				local g = giver(f, c, skip)
				if #g > 0 then return true, "You get " .. c .. "s from " .. g[1] .. "." end
			end
		end
		local g = giver(f, word, skip)
		if #g > 0 then return true, "You get " .. what .. " from " .. listed({ g[1], g[2] }) .. "." end
		if naming(f, word, skip) or speaking(f, word, skip) then return nil end
		return false, "Nothing in your gear, gems or tree gives " .. what .. "."
	end }
end
-- `any`: a line may name several weapons ("with Maces or Swords"); one held
-- is enough.
local function weapon(word, types, what)
	return { { word }, function(f)
		for _, t in ipairs(types) do if f.weapons[t] then return true end end
		return false, "You hold no " .. what .. "."
	end, any = "weapon" }
end

local MELEE_ONE = { "One Hand Mace", "One Hand Sword", "One Hand Axe", "Dagger", "Claw", "Spear", "Flail" }
local MELEE_TWO = { "Two Hand Mace", "Two Hand Sword", "Two Hand Axe", "Staff", "Warstaff", "Quarterstaff" }
local function joined(...)
	local all = { }
	for _, l in ipairs({ ... }) do for _, v in ipairs(l) do all[#all + 1] = v end end
	return all
end

local NEEDS = {
	-- Flasks.
	{ { "used a mana flask", "mana flasks? gain", "mana flask charges", "charges used from mana flasks", "mana flasks? recover" }, function(f)
		if f.manaUsed then return true, f.mana and "You use " .. f.mana.name .. "." or nil end
		return false, noMana(f)
	end },
	{ { "used a life flask", "life flasks? gain", "life flask charges", "charges used from life flasks" }, function(f)
		if f.lifeUsed then return true, f.lifeFlask and "You use " .. f.lifeFlask.name .. "." or nil end
		return false, noLife(f)
	end },
	{ { "used a flask", "flask charges gained", "flask charges used$", "flasks? gain %d" }, function(f, l)
		if has(l, "mana flask", "life flask") then return nil end
		if f.manaUsed or f.lifeUsed then return true end
		return false, "You have no flask to use: " .. (f.mana and f.mana.constant and noMana(f) or "none is worn.")
	end },
	{ { "mana recovery from flasks" }, function(f)
		if f.mana then return true, f.mana.name .. (f.mana.constant and " recovers mana all the time." or " recovers mana when you use it.") end
		return false, "You wear no mana flask."
	end },
	{ { "life recovery from flasks" }, function(f, l)
		if has(l, "life and mana recovery") then return nil end
		if f.inoculated then return false, "With Chaos Inoculation your life is always 1." end
		if f.lifeFlask then return true end
		return false, "You wear no life flask."
	end },
	{ { "charm" }, function(f)
		for i = 1, 3 do
			local slot = E.build().itemsTab.slots["Charm " .. i]
			if slot and (slot.selItemId or 0) ~= 0 then return true end
		end
		return false, "You wear no charm."
	end },
	-- Crits.
	{ { "critical" }, function(f, l)
		if has(l, "against you", "enemies .*critical hit chance", "minions? ", "companions? ", "critically?hit you") then return nil end
		if f.crits then return true, string.format("%s crits with %.1f%% of its hits.", f.skill, f.critChance) end
		if f.critBy and profile.crit ~= "no" then return true, string.format("%s crits with %.1f%% of its hits.", f.critBy.name, f.critBy.crit) end
		return false, noCrits(f)
	end },
	-- Kinds of damage. Damage gained "as extra" needs none of its own kind.
	{ { "damage", "penetrat" }, function(f, l)
		if has(l, "as extra", "extra %a+ damage", "damage taken", "taken as", "minions? ", "companions? ", "allies ", "converted", "thorns", "as %a+ damage", "damage from hits is taken", "damage reduction", "deflect", "immune", "^take ", "can also take", "when you take", "prevented") then return nil end
		if has(l, "elemental damage") and not has(l, "applies to") then
			if f.deals.Fire or f.deals.Cold or f.deals.Lightning then return true, f.skill .. " deals elemental damage." end
			local other = f.dealer.Fire or f.dealer.Cold or f.dealer.Lightning
			if other then return true, other .. " deals elemental damage." end
			return false, f.skill .. " deals no elemental damage."
		end
		local missing
		for _, e in ipairs(ELEMENTS) do
			local w = e:lower()
			-- "Cold and Lightning Damage" names both.
			if has(l, w .. " damage", w .. " and %a+ damage", w .. ", %a+ and %a+ damage", w .. " or %a+ damage", "penetrates .-" .. w .. " resistance") and not has(l, "applies to") then
				if f.deals[e] then return true, f.skill .. " deals " .. w .. " damage." end
				if f.dealer[e] and not profile.damage then return true, f.dealer[e] .. " deals " .. w .. " damage." end
				missing = missing or w
			end
		end
		-- A line may name several kinds: none of them is dealt.
		if missing then
			local w, all = missing, { }
			for _, x in ipairs(ELEMENTS) do if f.deals[x] or f.dealer[x] then all[#all + 1] = x:lower() end end
			do
				return false, (#f.skills > 1 and "None of your skills deals " or f.skill .. " deals no ") .. w .. " damage" .. (#all > 0 and ", only " .. listed(all) or "") .. "."
			end
		end
	end },
	-- Attacks and spells.
	{ { "attack speed", "attack damage", "attack area", "for attacks", "with attacks", "accuracy", "attack critical", "attack skills", "^attacks ", "for attack ", "attack %a+ damage" }, function(f, l)
		if has(l, "attack and cast", "minions? ", "companions? ", "allies ", "totems", "against you", "^enemies ") then return nil end
		if f.types.Attack then return true, (f.main.attack and f.skill or f.first.Attack) .. " is an attack." end
		return false, "None of your skills is an attack."
	end },
	{ { "cast speed", "spell damage", "spell skills", "^spells ", "with spells", "spell area", "spell critical", "critical spell" }, function(f, l)
		if has(l, "attack and cast", "minions? ", "companions? ", "allies ", "totems", "martial weapon") then return nil end
		if f.types.Spell then return true, (f.main.spell and f.skill or f.first.Spell) .. " is a spell." end
		return false, "None of your skills is a spell."
	end },
	skillKind("melee", "Melee", "a melee skill"),
	{ { "projectile", "pierce", "%f[%a]fork", "%f[%a]chain" }, function(f, l)
		if has(l, "minions? ", "against projectile", "from projectile") then return nil end
		if f.types.Projectile or f.types.Chains then return true, (f.first.Projectile or f.first.Chains) .. " does that." end
		return false, "None of your skills fires projectiles."
	end },
	skillKind("%f[%a]slam", "Slam", "a slam"), skillKind("warcr", "Warcry", "a warcry"), skillKind("banner", "Banner", "a banner"),
	skillKind("herald", "Herald", "a herald"), skillKind("grenade", "Grenade", "a grenade"), skillKind("%f[%a]mark skill", "Mark", "a mark"),
	skillKind("your mark", "Mark", "a mark"), skillKind("channelling", "Channel", "channelled"), skillKind("offering", "Offering", "an offering"),
	skillKind("plant skill", "Plant", "a plant skill"), skillKind("fragment skill", "Fragment", "a fragment skill"),
	skillKind("detonator", "Detonator", "a detonator"), skillKind("sand disk", "CreatesSandDisk", "one that makes sand disks"),
	skillKind("invocat", "Invocation", "an invocation"), skillKind("meta skill", "Meta", "a meta skill"),
	skillKind("%f[%a]aura skill", "Aura", "an aura"), skillKind("fissure", "CreatesFissure", "one that opens fissures"),
	skillKind("%f[%a]hazard", "Hazard", "a hazard"), skillKind("%f[%a]trap ", "ThrowsTrap", "a trap"), skillKind("throwing traps", "ThrowsTrap", "a trap"),
	skillKind("%f[%a]shades?%f[%A]", "CreatesShades", "one that makes shades"), skillKind("buried blade", "CreatesBuriedBlades", "one that buries blades"),
	skillKind("%f[%a]ready stance", "ReadiedSkill", "a readied skill"), skillKind("readied", "ReadiedSkill", "a readied skill"),
	{ { "shapeshift" }, function(f)
		if f.types.Shapeshift or f.types.Bear or f.types.Wolf or f.types.Wyvern then return true end
		return false, "You do not shapeshift."
	end },
	{ { "totem", "ballista" }, function(f)
		if f.types.SummonsTotem or f.types.SummonsAttackTotem then return true, f.first.SummonsTotem end
		return false, "None of your skills places a totem."
	end },
	{ { "%f[%a]curses? ", "cursed", "%f[%a]hex", "%f[%a]curses$" }, function(f, l)
		if has(l, " on you", "curse you", "you are cursed") then return nil end
		if f.types.AppliesCurse then return true, f.first.AppliesCurse .. " is a curse." end
		return false, "None of your skills is a curse."
	end },
	{ { "companion" }, function(f)
		if f.types.CreatesCompanion or f.types.Companion or f.types.CreatesPackCompanion then return true end
		return false, "You have no companion."
	end },
	{ { "minion", "command skill", "skeleton", "undead", "puppet master" }, function(f, l)
		if has(l, "undead enemies") then return nil end
		if f.types.CreatesMinion or f.types.Minion or f.types.CreatesUndeadMinion then return true, (f.first.CreatesMinion or f.first.Minion or f.first.CreatesUndeadMinion) .. " brings minions." end
		return false, "You have no minions."
	end },
	-- What something else must give first.
	given({ "power charge" }, "Power Charge", "Power Charges"), given({ "frenzy charge" }, "Frenzy Charge", "Frenzy Charges"),
	given({ "endurance charge" }, "Endurance Charge", "Endurance Charges"), given({ "%f[%a]rage%f[%A]" }, "Rage", "Rage"),
	given({ "%f[%a]archon" }, "Archon", "an Archon buff"), given({ "%f[%a]combo%f[%A]" }, "Combo", "Combo"),
	given({ "%f[%a]glory" }, "Glory", "Glory"), given({ "arcane surge" }, "Arcane Surge", "Arcane Surge"),
	given({ "onslaught" }, "Onslaught", "Onslaught"), given({ "remnant" }, "Remnant", "Remnants"),
	given({ "elemental infusion", "infused" }, "Infusion", "Elemental Infusions"), given({ "stealth" }, "Stealth", "Stealth"),
	given({ "%f[%a]darkness" }, "Darkness", "Darkness"), given({ "ancestral boost", "ancestrally boosted" }, "Ancestral", "Ancestral Boosts"),
	given({ "empowered" }, "Empower", "empowered attacks"), given({ "impale" }, "Impale", "Impales"),
	given({ "leech" }, "Leech", "Leech"), given({ "thorns" }, "Thorns", "Thorns"),
	-- Ailments that are inflicted.
	{ { "shock", "ignit", "flammability", "freez", "frozen", "chill", "electrocut", "poison", "bleed", "burning enemies" }, function(f, l)
		if has(l, "on you", "against you", "resistance", "threshold", "you are ", "while bleeding", "minions? ", "companions? ", "^immune ", "unaffected", "cannot be", "contributes? to") then return nil end
		if has(l, "^%d+%% chance to", "^%d+%% surpassing chance to") then return nil end
		local asked = { }
		for _, a in ipairs({ { "Shock", "shock" }, { "Ignite", "ignit", "flammability", "burning" }, { "Freeze", "freez", "frozen" }, { "Chill", "chill" }, { "Electrocute", "electrocut" }, { "Poison", "poison" }, { "Bleed", "bleed" } }) do
			if has(l, a[2], a[3] or a[2], a[4] or a[2]) then asked[#asked + 1] = a[1] end
		end
		for _, a in ipairs(asked) do if f.ail[a] then return true, (f.by[a].chance >= 1 and f.by[a].name .. " can " or "Your hits can ") .. (a == "Bleed" and "make enemies bleed" or a:lower()) .. "." end end
		-- Another skill of the character's of that element may do it.
		local by = { Shock = "Lightning", Electrocute = "Lightning", Ignite = "Fire", Freeze = "Cold", Chill = "Cold", Poison = "Chaos", Bleed = "Physical" }
		for _, a in ipairs(asked) do if f.types[by[a]] and not profile.ailments and a ~= "Electrocute" then return nil end end
		local names = { }
		for i, a in ipairs(asked) do names[i] = a:lower() end
		return false, "Your hits do not " .. table.concat(names, " or ") .. "."
	end },
	-- What keeps one alive.
	{ { "maximum life", "life regeneration", "life leech", "life per second", "recouped as life", "life recovery rate", "gain %d+ life", "recover %d+ life", "life per enemy" }, function(f, l)
		if theirs(l) or has(l, "minions? ", "companions? ", "totem", "offering", "shades ", "allies ", "reserv", "cannot recover") then return nil end
		-- With life at 1 a line that turns it into something else, or names
		-- something else beside it, is not judged by life ("5% of Maximum
		-- Life Converted to Energy Shield" gives Energy Shield).
		if f.inoculated and (has(l, "energy shield", "mana", "spirit", "convert", "life is ", "damage") and not has(l, "damage taken", "damage leeched") or f.lifeFeeds) then return nil end
		if f.inoculated then return false, "With Chaos Inoculation your life is always 1." end
		return true, string.format("You have %d life.", num(f.out.Life))
	end },
	{ { "energy shield" }, function(f, l)
		if theirs(l) or has(l, "minions? ", "companions? ", "allies ", "armour, evasion and", "enemy") then return nil end
		if num(f.out.EnergyShield) > 0 then return true, string.format("You have %d Energy Shield.", num(f.out.EnergyShield)) end
		return has(l, "^%+?%d+ to maximum energy shield") and nil or false, "You have no Energy Shield."
	end },
	{ { "increased armour", "of armour also", "evasion rating", "deflection" }, function(f, l)
		-- The piece of gear is not the stat, and breaking armour is an attack.
		l = l:gsub("body armour", "body")
		if theirs(l) or has(l, "armour, evasion and", "armour break", "broken armour", "break ", "^immune ", "minions? ", "^%+", "as extra", "convert") then return nil end
		local a, e = num(f.out.Armour), num(f.out.Evasion)
		if has(l, "armour and evasion") then
			if a + e >= 100 then return true end
			return false, string.format("You have almost no armour (%d) and evasion (%d) to raise.", a, e)
		end
		if has(l, "armour") then
			if a >= 100 then return true end
			return false, string.format("You have almost no armour to raise (%d).", a)
		end
		if e >= 100 then return true end
		return false, string.format("You have almost no evasion to raise (%d).", e)
	end },
	{ { "block chance", "when you block", "while blocking", "you block", "parr[yi]" }, function(f, l)
		if has(l, "^%+") then return nil end
		if has(l, "parr") then
			if f.weapons.Shield or f.weapons.Buckler then return true end
			return false, "You hold no shield to parry with."
		end
		if num(f.out.EffectiveBlockChance) > 0 or f.weapons.Shield then return true end
		return false, "You do not block."
	end },
	-- What is held.
	weapon("with bows?", { "Bow" }, "bow"), weapon("%f[%a]bow attacks", { "Bow" }, "bow"), weapon("quiver", { "Quiver" }, "quiver"),
	weapon("crossbow", { "Crossbow" }, "crossbow"), weapon("bolt speed", { "Crossbow" }, "crossbow"), weapon("quartersta", { "Staff", "Warstaff", "Quarterstaff" }, "quarterstaff"),
	weapon("%f[%a]spears?", { "Spear" }, "spear"), weapon("flails?", { "Flail" }, "flail"), weapon("with maces?", { "One Hand Mace", "Two Hand Mace" }, "mace"),
	weapon("with swords?", { "One Hand Sword", "Two Hand Sword" }, "sword"), weapon("with axes?", { "One Hand Axe", "Two Hand Axe" }, "axe"),
	weapon("with daggers?", { "Dagger" }, "dagger"), weapon("with claws?", { "Claw" }, "claw"), weapon("equipped focus", { "Focus" }, "focus"),
	weapon("wielding a wand", { "Wand" }, "wand"), weapon("wielding a staff", { "Staff" }, "staff"), weapon("equipped shield", { "Shield" }, "shield"),
	weapon("holding a shield", { "Shield" }, "shield"), weapon("holding a focus", { "Focus" }, "focus"),
	weapon("one handed", joined(MELEE_ONE, { "Wand", "Sceptre" }), "one handed weapon"), weapon("two handed", joined(MELEE_TWO, { "Bow", "Crossbow" }), "two handed weapon"),
	weapon("martial weapon", joined(MELEE_ONE, MELEE_TWO, { "Bow", "Crossbow", "Talisman" }), "martial weapon"),
	{ { "dual wielding" }, function(f)
		local n = 0
		for _, t in ipairs(joined(MELEE_ONE, { "Wand" })) do if f.weapons[t] then n = n + 1 end end
		local slot = E.build().itemsTab.slots["Weapon 2"]
		local item = slot and (slot.selItemId or 0) ~= 0 and E.build().itemsTab.items[slot.selItemId]
		if n > 0 and item and item.weaponData then return true end
		return false, "You do not hold two weapons."
	end },
	-- How the person fights.
	{ { "while stationary" }, function()
		if profile.moves == "moving" then return false, "You said you keep moving while you fight." end
	end },
	{ { "while moving", "while sprinting" }, function(_, l)
		if profile.moves == "standing" then return false, "You said you stand still while you fight." end
		if profile.moves == "moving" and has(l, "while moving") then return true, "You said you keep moving." end
	end },
	{ { "been hit recently", "when hit by", "when you are hit", "hit you" }, function(_, l)
		if has(l, "haven't been", "not been") then
			if profile.hit == "often" then return false, "You said you are hit often." end
		elseif profile.hit == "seldom" then return false, "You said you are seldom hit." end
	end },
	{ { "killed recently", "on kill", "per enemy killed", "if you've killed" }, function()
		if profile.fight == "boss" then return false, "You said you mostly fight bosses: there is nothing to kill." end
	end },
}

-- Whether a line of a point does something: true, false or nil (it cannot
-- be told), with the reason.
local function judgeLine(f, line, skip)
	local l = low(line)
	-- What gives a skill, or makes something of what the build has, cannot be
	-- said to need it; a bare name says nothing about what it does.
	if has(l, "^cannot recover", "^grants skill", "are detonators", "as though using", "would use an equipped", "^regenerate .*rage") then return nil end
	if not l:find("%d") and select(2, l:gsub("%S+", "")) <= 3 then return nil end
	local fine, because
	-- Where a line names several of a kind, one that is met is enough.
	local several = has(l, " or ", " and ", ", ")
	local met, unmet = { }, { }
	for _, need in ipairs(NEEDS) do
		if has(l, unpack(need[1])) then
			local ok, why = need[2](f, l, skip)
			if ok == false then
				if not (need.any and several) then return false, why end
				unmet[need.any] = unmet[need.any] or why
			elseif ok then
				if need.any then met[need.any] = true end
				fine, because = true, because or why
			end
		end
	end
	for kind, why in pairs(unmet) do if not met[kind] then return false, why end end
	return fine, because
end

local MOVES = { "dps", "Life", "EnergyShield", "Mana", "TotalEHP", "Armour", "Evasion", "Spirit", "FireResist", "ColdResist", "LightningResist", "ChaosResist", "Str", "Dex", "Int", "EffectiveBlockChance", "LifeRegenRecovery", "ManaRegenRecovery" }

-- ------------------------------------------- the words checked by numbers

-- The build computed with other points, for the main skill and the others
-- that count: `changes(over)` tells whether anything at all moves. The
-- calculators are kept as long as the build's facts.
local function checker(f)
	if f.checker then return f.checker end
	local build = E.build()
	local calcFunc, base = build.calcsTab:GetMiscCalculator()
	local groups = build.skillsTab.socketGroupList
	local others = { }
	local function other(s, over)
		local g = groups[s.group]
		local with, was = { mainSocketGroup = s.group }, g.mainActiveSkill
		for k, v in pairs(over) do with[k] = v end
		g.mainActiveSkill = s.at
		local ok, out = pcall(calcFunc, with)
		g.mainActiveSkill = was
		return ok and out or nil
	end
	for _, s in ipairs(f.skills) do
		if s.counts and not s.main then others[#others + 1] = { skill = s, base = other(s, { }) } end
	end
	local function same(a, b)
		if a == b then return true end
		if type(a) == "number" and type(b) == "number" then
			return math.abs(a - b) <= 1e-9 * math.max(1, math.abs(a), math.abs(b)) or (a ~= a and b ~= b)
		end
		return false
	end
	-- With Chaos Inoculation what only moves life moves nothing that counts.
	local function idle(k) return type(k) ~= "string" or f.inoculated and (k:find("Life") or k == "anyRecoup") end
	local function differs(a, b)
		for k, v in pairs(a) do if type(v) ~= "table" and not idle(k) and not same(v, b[k]) then return true end end
		for k, v in pairs(b) do if type(v) ~= "table" and not idle(k) and a[k] == nil then return true end end
		if type(a.Minion) == "table" and type(b.Minion) == "table" then return differs(a.Minion, b.Minion) end
		return (a.Minion == nil) ~= (b.Minion == nil)
	end
	-- Whether `one` and `two` (both overrides; nil: the build as it is)
	-- give any other number.
	local function changes(one, two)
		if differs(one and calcFunc(one) or base, two and calcFunc(two) or base) then return true end
		for _, o in ipairs(others) do
			local x, y = o.base, o.base
			if one then x = other(o.skill, one) end
			if two then y = other(o.skill, two) end
			if x and y and differs(x, y) then return true end
		end
		return false
	end
	f.checker = changes
	return changes
end

-- The point with its lines but for `without` (nil: all of them).
local function lined(node, without)
	-- (The build's points take what they lack from the tree's own.)
	local copy = setmetatable({ modList = new("ModList"):ModList(), finalModList = false }, { __index = node })
	for i, m in ipairs(node.mods or { }) do
		if i ~= without and m.list and not m.extra then
			for _, mod in ipairs(m.list) do copy.modList:AddMod(mod) end
		end
	end
	return copy
end

-- Whether a line that sounds useless moves a number after all: "5% of
-- Maximum Life Converted to Energy Shield" does with Chaos Inoculation, and
-- so does the keystone's own "Maximum Life is 1" (MN, 2026-12-25).
local function lineMoves(f, node, i)
	local changes = checker(f)
	-- A keystone acts as a whole, and so does a point of one line.
	if node.type == "Keystone" or #(node.sd or { }) == 1 then
		return changes(nil, node.alloc and { removeNodes = { [node] = true } } or { addNodes = { [node] = true } })
	end
	-- Lines Path of Building reads as one.
	while i > 1 and node.mods and node.mods[i] and node.mods[i].combined do i = i - 1 end
	local function with(copy)
		return { addNodes = { [copy] = true }, removeNodes = node.alloc and { [node] = true } or nil }
	end
	return changes(with(lined(node)), with(lined(node, i)))
end

-- A point judged: each line, and the whole: "yes", "no", "part" or
-- "unsure". `delta` is what the point alone changes (nil: not computed).
-- With `sure` a line is called useless only when the words say so and no
-- number of any skill that counts moves without it.
local function judgePoint(node, delta, sure)
	local f = facts()
	local lines, no, yes, because, against = { }, 0, 0, nil, nil
	for i, line in ipairs(node.sd or { }) do
		local ok, why = judgeLine(f, line, node.id)
		if ok == false and sure then
			local fine, moves = pcall(lineMoves, f, node, i)
			if not fine then gc_log("line check: " .. tostring(moves)) end
			if not fine then ok, why = nil, nil elseif moves then ok, why = true, nil end
		end
		if ok == false then no = no + 1; against = against or why
		elseif ok then yes = yes + 1; because = because or why end
		lines[i] = { ok = ok, why = why }
	end
	local n = #lines
	local moves = false
	for _, k in ipairs(MOVES) do if delta and math.abs(num(delta[k])) > 1e-6 then moves = true end end
	local says, why
	if n == 0 then return nil end
	if no == n then says, why = "no", against
	elseif no > 0 then says, why = "part", against
	elseif moves or yes == n then
		says = "yes"
		why = because
		if not moves and delta then why = (because and because .. " " or "") .. "The numbers here do not show it." end
	else says, why = "unsure", "None of your numbers changes, and the planner cannot tell whether it helps you." end
	return { says = says, why = why, lines = lines }
end

-- Whether a point is one to judge at all.
local function counts(node)
	return node and node.type ~= "ClassStart" and node.type ~= "AscendClassStart" and node.type ~= "Socket" and not node.isAttribute
		and not node.isQuestReward and #(node.sd or { }) > 0
end

E.judgePoint = function(node, delta) return counts(node) and judgePoint(node, delta, true) or nil end

-- The worn item that gives a point ("Allocates Dominion"), or nil.
E.givenBy = function(node)
	local env = E.build().calcsTab.mainEnv
	if not (env and env.grantedPassives and env.grantedPassives[node.id]) then return nil end
	local word = "allocates " .. low(node.dn or "")
	for _, s in ipairs(facts().sources) do
		if s.kind == "item" then
			for _, l in ipairs(s.low) do if l:sub(1, #word) == word then return s.name end end
		end
	end
	return "an item you wear"
end

-- Whether a taken point may help in a way PoB has no number for: a line of
-- it that PoB cannot read, or a notable that moves none of the numbers, and
-- nothing says that it is useless. The planner never proposes to give such a
-- point back. A small point PoB reads is weighed as it is.
E.unseen = function(node, calcFunc, base)
	if not counts(node) then return false end
	local said = judgePoint(node)
	if not said or said.says == "no" then return false end
	for i, line in ipairs(said.lines) do
		local mod = node.mods and node.mods[i]
		if line.ok ~= false and mod and (mod.extra or mod.list and #mod.list == 0 and not mod.combined) then return true end
	end
	if node.type ~= "Notable" and node.type ~= "Keystone" then return false end
	local ok, out = pcall(calcFunc, { removeNodes = { [node] = true } })
	if not ok then return true end
	local delta = E.deltas(base, out)
	for _, k in ipairs(MOVES) do if math.abs(num(delta[k])) > 1e-6 then return false end end
	return true
end

-- --------------------------------------------------------------- MY BUILD

-- The open build as the planner understands it, and the taken points that
-- do nothing for it.
local function about()
	local f = facts()
	local build = E.build()
	-- Only what is certain (MN, 2026-12-25: a point that works for him was
	-- listed because one of its two lines speaks of life): every line is
	-- useless by its words and by the numbers, and the point can be given
	-- back without losing one that works. One that does something, or is the
	-- way to one that does, is not here; its window says so line by line.
	local idle, bad = { }, { }
	for id, node in pairs(build.spec.allocNodes) do
		if counts(node) then
			local j = judgePoint(node)
			if j and j.says == "no" then idle[node] = j end
		end
	end
	-- Worked out without all of them at once; only when that moves a number
	-- one by one, to find the ones it comes from.
	local all, any = { }, false
	for node in pairs(idle) do all[node], any = true, true end
	if any then
		local fine, moves = pcall(function() return checker(f)(nil, { removeNodes = all }) end)
		if not fine then gc_log("line check: " .. tostring(moves)) end
		if not fine or moves then
			for node in pairs(all) do
				local ok, one = pcall(function() return checker(f)(nil, { removeNodes = { [node] = true } }) end)
				if not ok or one then idle[node] = nil end
			end
		end
	end
	for node, j in pairs(idle) do
		local free = true
		for _, d in ipairs(node.depends or { }) do if d ~= node and not idle[d] then free = false end end
		if free then
			bad[#bad + 1] = { id = node.id, name = plain(node.dn or ""), says = "no", why = j.why, notable = node.type == "Notable" or node.type == "Keystone" }
		end
	end
	table.sort(bad, function(x, y)
		if x.notable ~= y.notable then return x.notable end
		return x.name == y.name and x.id < y.id or x.name < y.name
	end)
	local groups = { }
	for i, g in ipairs(build.skillsTab.socketGroupList or { }) do
		if g.enabled ~= false then
			for _, gem in ipairs(g.gemList or { }) do
				if gem.gemData and gem.enabled ~= false and not gem.gemData.grantedEffect.support then
					local e = gem.gemData.grantedEffect
					if e.skillTypes and (e.skillTypes[SkillType.Damage] or e.skillTypes[SkillType.Attack] or e.skillTypes[SkillType.Hit]) then
						groups[#groups + 1] = { group = i, name = gem.gemData.name, main = i == (build.mainSocketGroup or 1) }
					end
					break
				end
			end
		end
	end
	local skills = { }
	for i, s in ipairs(f.skills) do
		local ails = { }
		for _, a in ipairs(AILMENTS) do if s.chance[a] >= 1 then ails[#ails + 1] = { a, s.chance[a] } end end
		skills[i] = { name = s.name, group = s.group, main = s.main, hit = s.hit, dps = s.dps, counts = s.counts and true or false, ailments = ails, beyond = s.beyond }
	end
	local deals, ails = { }, { }
	for _, e in ipairs(ELEMENTS) do if f.deals[e] then deals[#deals + 1] = e end end
	for _, a in ipairs(AILMENTS) do if f.ail[a] then ails[#ails + 1] = a end end
	local chance = { }
	for _, a in ipairs(AILMENTS) do chance[a] = f.chance[a] end
	return {
		skill = f.skill, groups = groups,
		kind = f.main.spell and "spell" or f.main.attack and "attack" or f.types.CreatesMinion and "minions" or "",
		deals = deals, dealsFound = f.dealsFound,
		crit = f.critChance, crits = f.crits, critWhy = not f.crits and noCrits(f) or f.critChance < 0.05 and "You said you crit; the build itself has no crit chance." or string.format("%.1f%% crit chance", f.critChance),
		alive = f.alive, aliveWhy = f.aliveWhy, inoculated = f.inoculated,
		mana = f.mana and { name = f.mana.name, constant = f.mana.constant } or nil, manaUsed = f.manaUsed, manaWhy = not f.manaUsed and noMana(f) or nil,
		life = f.lifeFlask and { name = f.lifeFlask.name, constant = f.lifeFlask.constant } or nil, lifeUsed = f.lifeUsed, lifeWhy = not f.lifeUsed and noLife(f) or nil,
		ailments = ails, ailmentsFound = f.found, chance = chance, speed = f.speed,
		infusions = giver(f, "Infusion"), curse = f.first.AppliesCurse, totem = f.first.SummonsTotem or f.first.SummonsAttackTotem,
		bad = bad,
		skills = skills, skillsSaid = profile.skills ~= nil,
		freeze = f.freeze, freezeFound = f.freezeFound, freezers = f.freezers, freezeBy = f.by.Freeze.name, freezeHit = f.by.Freeze.chance,
	}
end

function commands.about()
	if not E.loaded() then error("no build") end
	return about()
end

-- What the person says about the build; the answers follow it at once.
function commands.profile(a)
	profile = type(a.profile) == "table" and a.profile or { }
	cache = nil
	if not E.loaded() then return { } end
	return about()
end

-- ---------------------------------------------------------------- CONFIG

-- How likely something with a chance per hit is within some seconds.
local function within(f, chance, seconds)
	local hits = math.max(f.speed, 0) * seconds
	return 1 - (1 - math.min(math.max(chance, 0), 100) / 100) ^ hits
end
local ON, OFF, YOU = "on", "off", "you"

local function chanceSays(f, chance, seconds, what, never)
	if chance <= 0 then return OFF, never end
	local p = within(f, chance, seconds)
	local text = string.format("%s happens with %.0f%% of your hits, and you hit %.1f times a second: within %d seconds that is %.0f%% likely.", what, chance, f.speed, seconds, p * 100)
	if p >= 0.8 then return ON, text end
	if p < 0.4 then return OFF, text end
	return YOU, text
end

-- An ailment on the enemy.
local function ailment(name, verb)
	return function(f)
		if profile.ailments then
			if f.ail[name] then return ON, "You said your hits " .. verb .. "." end
			return OFF, "You said your hits do not " .. verb .. "."
		end
		local by = f.by[name]
		local c = by.chance
		if name == "Freeze" and f.freeze then
			local why = profile.freeze and "You said your build lives on freezing." or #f.freezers > 1 and "Your build is made for it: " .. listed({ f.freezers[1], f.freezers[2], f.freezers[3] }) .. "." or "Your build is made for it: several cold skills" .. (f.freezers[1] and ", and " .. f.freezers[1] or "") .. "."
			return ON, why .. " " .. by.name .. (by.many and " freezes with many hits at once." or " freezes best.")
		end
		if name == "Freeze" or name == "Electrocute" then
			if c <= 0 then return OFF, "None of your skills can " .. verb .. "." end
			if c < 10 then return YOU, by.name .. " does it best, but slowly against a strong enemy. Tick it if you " .. verb .. " in practice" .. (name == "Freeze" and "; if your build lives on it, say so under MY BUILD." or ".") end
			local hits = math.ceil(100 / c)
			local text = string.format("%s does it best: %.0f%% of the way with one hit, so about %d %s until it happens, then it wears off.", by.name, math.min(c, 100), hits, hits == 1 and "hit" or "hits")
			if profile.fight == "maps" and hits <= 3 then return ON, text end
			return YOU, text
		end
		if name == "Chill" and c >= 100 then return ON, "Every hit of " .. by.name .. " chills." end
		if by.name ~= f.skill then
			return c >= 20 and YOU or OFF, string.format("%s does it with %.0f%% of its hits, %s with %.0f%%.", by.name, c, f.skill, f.chance[name])
		end
		return chanceSays(f, c, 4, name, "Your hits do not " .. verb .. ".")
	end
end
local function hitBy(e)
	return function(f)
		if f.deals[e] then return ON, f.skill .. " deals " .. e:lower() .. " damage." end
		if f.dealer[e] then return YOU, f.dealer[e] .. " deals " .. e:lower() .. " damage. Tick it if you hit with it first." end
		return OFF, "None of your skills deals " .. e:lower() .. " damage."
	end
end
-- A buff or charge that something of the build must give.
local function buff(word, what)
	return function(f)
		local g = giver(f, word)
		if #g == 0 then
			local by = naming(f, word)
			if by then return YOU, by .. " speaks of it, but the planner cannot tell whether it gives it to you." end
			return OFF, "Nothing in your gear, gems or tree gives " .. what .. "."
		end
		return YOU, listed({ g[1], g[2] }) .. " can give it. Tick it if you have it most of the time."
	end
end
local function type_(flag, no, yes)
	return function(f)
		if f.types[flag] then return ON, f.first[flag] .. yes end
		return OFF, no
	end
end
local function always(says, why) return function() return says, why end end
local function kills()
	if profile.fight == "maps" then return ON, "You said you mostly play maps: something dies all the time." end
	if profile.fight == "boss" then return OFF, "You said you mostly fight bosses: nothing else dies there." end
	return YOU, "True in maps, not against a boss. Leave it off to see the numbers of the hard fights."
end
local function struck()
	if profile.hit == "often" then return ON, "You said you are hit often." end
	if profile.hit == "seldom" then return OFF, "You said you are seldom hit." end
	return YOU, "Say under MY BUILD how often you are hit."
end
local function critSays(seconds)
	return function(f)
		if profile.crit == "yes" then return ON, "You said you crit." end
		if not f.crits then return OFF, noCrits(f) .. " Ticked, you would see damage you never have." end
		return chanceSays(f, f.critChance, seconds, "A crit", noCrits(f))
	end
end
local SELF = "Only true when an enemy does it to you. Tick it to see how bad it is, not for your usual numbers."

local ADVICE = {
	conditionCritRecently = critSays(4), conditionSkillCritRecently = critSays(4), conditionCritInPast8Sec = critSays(8),
	conditionNonCritRecently = function(f)
		if f.critChance < 100 then return chanceSays(f, 100 - f.critChance, 4, "A hit without a crit", "") end
		return OFF, "Every hit of yours crits."
	end,
	conditionEnemyShocked = ailment("Shock", "shock"), conditionShockedEnemyRecently = ailment("Shock", "shock"),
	conditionEnemyIgnited = ailment("Ignite", "ignite"), conditionEnemyBurning = ailment("Ignite", "ignite"), conditionIgnitedEnemyRecently = ailment("Ignite", "ignite"),
	conditionEnemyChilled = ailment("Chill", "chill"), conditionChilledEnemyRecently = ailment("Chill", "chill"),
	conditionEnemyFrozen = ailment("Freeze", "freeze"), conditionFrozenEnemyRecently = ailment("Freeze", "freeze"), conditionShatteredEnemyRecently = ailment("Freeze", "freeze"),
	conditionEnemyElectrocuted = ailment("Electrocute", "electrocute"),
	conditionEnemyBleeding = ailment("Bleed", "make enemies bleed"), conditionEnemyPoisoned = ailment("Poison", "poison"),
	usePowerCharges = buff("Power Charge", "Power Charges"), useFrenzyCharges = buff("Frenzy Charge", "Frenzy Charges"), useEnduranceCharges = buff("Endurance Charge", "Endurance Charges"),
	conditionGainedPowerChargeRecently = buff("Power Charge", "Power Charges"), conditionGainedFrenzyChargeRecently = buff("Frenzy Charge", "Frenzy Charges"),
	buffOnslaught = buff("Onslaught", "Onslaught"), buffArcaneSurge = buff("Arcane Surge", "Arcane Surge"), buffUnholyMight = buff("Unholy Might", "Unholy Might"),
	buffChaoticMight = buff("Chaotic Might", "Chaotic Might"), buffAdrenaline = buff("Adrenaline", "Adrenaline"), buffPhasing = buff("Phasing", "Phasing"),
	buffElusive = buff("Elusive", "Elusive"), buffDivinity = buff("Divinity", "Divinity"), buffAlchemistsGenius = buff("Alchemist's Genius", "Alchemist's Genius"),
	conditionFocused = buff("Focused", "Focused"), conditionInStealth = buff("Stealth", "Stealth"), conditionStealthBrokenRecently = buff("Stealth", "Stealth"),
	conditionOnConsecratedGround = buff("Consecrated Ground", "Consecrated Ground"), conditionEnemyOnConsecratedGround = buff("Consecrated Ground", "Consecrated Ground"),
	conditionLeeching = buff("Leech", "Leech"), conditionLeechingLife = buff("Life Leech", "Life Leech"), conditionLeechingMana = buff("Mana Leech", "Mana Leech"),
	conditionLeechingEnergyShield = buff("Energy Shield Leech", "Energy Shield Leech"),
	conditionEnemyBlinded = buff("Blind", "Blind"), conditionEnemyMaimed = buff("Maim", "Maim"), conditionEnemyHindered = buff("Hinder", "Hinder"), conditionEnemyDazed = buff("Daze", "Daze"),
	conditionEnemyIntimidated = buff("Intimidat", "Intimidate"), conditionEnemyUnnerved = buff("Unnerv", "Unnerve"), conditionEnemyTaunted = buff("Taunt", "Taunt"),
	conditionTauntedEnemyRecently = buff("Taunt", "Taunt"), conditionEnemyPinned = buff("Pin", "Pin"), conditionPinnedEnemyRecently = buff("Pin", "Pin"),
	conditionEnemyFireExposure = buff("Exposure", "Exposure"), conditionEnemyColdExposure = buff("Exposure", "Exposure"), conditionEnemyLightningExposure = buff("Exposure", "Exposure"),
	conditionEnemyArmourBroken = buff("Break Armour", "Armour Break"), conditionEnemyCriticalWeakness = buff("Critical Weakness", "Critical Weakness"),
	conditionUsedManaFlaskInPast8Sec = function(f)
		if f.manaUsed then return ON, "You use a mana flask all the time while you fight." end
		return OFF, noMana(f)
	end,
	conditionUsedLifeFlaskInPast8Sec = function(f)
		if f.lifeUsed then return YOU, "True only while you are in trouble." end
		return OFF, noLife(f)
	end,
	conditionUsingManaFlask = function(f)
		if not f.mana then return OFF, "You wear no mana flask." end
		if f.mana.constant then return ON, f.mana.name .. " runs all the time." end
		return f.manaUsed and YOU or OFF, f.manaUsed and "Tick it if your flask runs most of the time." or noMana(f)
	end,
	conditionUsingLifeFlask = function(f)
		if not f.lifeFlask then return OFF, "You wear no life flask." end
		if f.lifeFlask.constant then return ON, f.lifeFlask.name .. " runs all the time." end
		return OFF, "A life flask runs only now and then."
	end,
	conditionUsingFlask = function(f)
		if f.mana and f.mana.constant or f.lifeFlask and f.lifeFlask.constant then return ON, (f.mana and f.mana.constant and f.mana or f.lifeFlask).name .. " runs all the time." end
		if f.manaUsed or f.lifeUsed then return YOU, "Tick it if a flask runs most of the time." end
		return OFF, "You have no flask to use."
	end,
	conditionMoving = function()
		if profile.moves == "moving" then return ON, "You said you keep moving." end
		if profile.moves == "standing" then return OFF, "You said you stand still while you fight." end
		return YOU, "Say under MY BUILD whether you move while you fight."
	end,
	conditionSprinting = always(OFF, "You deal no damage while you sprint."),
	conditionFullLife = function(f)
		if f.inoculated then return ON, "With Chaos Inoculation your life is always full." end
		if profile.hit == "seldom" then return YOU, "True as long as nothing hits you." end
		return OFF, "Every hit that gets through ends it."
	end,
	conditionLowLife = always(OFF, "Only for builds that stay on low life on purpose."),
	conditionFullMana = always(OFF, "Every skill you use costs mana."),
	conditionLowMana = always(OFF, "Only for builds that stay on low mana on purpose."),
	conditionFullEnergyShield = function(f)
		if num(f.out.EnergyShield) <= 0 then return OFF, "You have no Energy Shield." end
		if profile.hit == "seldom" then return ON, "You said you are seldom hit, so it is full most of the time." end
		return OFF, "Every hit takes some of it."
	end,
	conditionHaveEnergyShield = function(f)
		if num(f.out.EnergyShield) > 0 then return ON, string.format("You have %d of it.", num(f.out.EnergyShield)) end
		return OFF, "You have no Energy Shield."
	end,
	conditionInfusionConsumedRecently = function(f)
		if profile.infusions == false then return OFF, "You said you do not pick up infusions." end
		local g = giver(f, "Infusion")
		if #g == 0 then return OFF, "Nothing in your build makes Elemental Infusions." end
		if not f.types.ConsumesInfusion then return OFF, "None of your skills uses infusions up." end
		if profile.infusions then return ON, g[1] .. " makes them, and you said you pick them up." end
		return YOU, g[1] .. " makes them. True if you pick them up all the time."
	end,
	arcLightningInfused = function(f)
		if profile.infusions then return ON, "You said you always pick up infusions, and " .. f.skill .. " uses lightning ones up." end
		if #giver(f, "Infusion") == 0 then return OFF, "Nothing in your build makes Elemental Infusions." end
		return YOU, "True if you pick up a lightning infusion before you cast."
	end,
	conditionEnemyCursed = function(f)
		if not f.types.AppliesCurse then return OFF, "None of your skills is a curse." end
		if profile.curses == false then return OFF, "You said you do not curse." end
		return profile.curses and ON or YOU, f.first.AppliesCurse .. " is a curse" .. (profile.curses and ", and you said you always use it." or ". Tick it if you always use it.")
	end,
	conditionCursedEnemyRecently = function(f)
		if not f.types.AppliesCurse then return OFF, "None of your skills is a curse." end
		return profile.curses and ON or YOU, f.first.AppliesCurse .. " is a curse."
	end,
	conditionCastMarkRecently = type_("Mark", "None of your skills is a mark.", " is a mark."),
	conditionHaveTotem = type_("SummonsTotem", "None of your skills places a totem.", " places one."),
	conditionSummonedTotemRecently = type_("SummonsTotem", "None of your skills places a totem.", " places one."),
	conditionUsedWarcryRecently = type_("Warcry", "None of your skills is a warcry.", " is a warcry."),
	conditionUsedWarcryInPast8Seconds = type_("Warcry", "None of your skills is a warcry.", " is a warcry."),
	bannerPlanted = type_("Banner", "None of your skills is a banner.", " is a banner."),
	conditionShapeshifted = function(f)
		if f.types.Bear or f.types.Wolf or f.types.Wyvern then return ON, "You fight in an animal's shape." end
		return OFF, "None of your skills turns you into an animal."
	end,
	conditionShapeshiftToAnimal = type_("Shapeshift", "None of your skills turns you into an animal.", " turns you into one."),
	conditionShapeshiftToHuman = type_("Shapeshift", "None of your skills turns you into an animal.", " does."),
	companionInPresence = type_("CreatesCompanion", "You have no companion.", " is your companion."),
	conditionMinionsKilledRecently = type_("CreatesMinion", "You have no minions.", " brings minions."),
	conditionMinionsDiedRecently = type_("CreatesMinion", "You have no minions.", " brings minions."),
	conditionTriggeredSkillRecently = function(f)
		if f.types.Triggers or f.types.Meta or f.types.InbuiltTrigger then return YOU, "Tick it if one of your skills goes off by itself all the time." end
		return OFF, "None of your skills triggers another."
	end,
	conditionKilledRecently = kills, conditionKilledLast3Seconds = kills, conditionKilledUniqueEnemy = kills,
	conditionBeenHitRecently = struck, conditionBeenHitByAttackRecently = struck, conditionHitBySpellDamageRecently = struck,
	conditionBeenCritRecently = always(OFF, SELF), conditionStunnedRecently = always(OFF, SELF), conditionBeenSavageHitRecently = always(OFF, SELF),
	conditionBlinded = always(OFF, SELF), conditionBurning = always(OFF, SELF), conditionIgnited = always(OFF, SELF), conditionChilled = always(OFF, SELF),
	conditionFrozen = always(OFF, SELF), conditionShocked = always(OFF, SELF), conditionBleeding = always(OFF, SELF), conditionPoisoned = always(OFF, SELF),
	conditionSurrounded = function()
		if profile.fight == "maps" then return ON, "In maps you usually are." end
		return OFF, "Not in a fight against a boss alone."
	end,
	conditionBlockedRecently = function(f)
		if num(f.out.EffectiveBlockChance) <= 0 then return OFF, "You do not block." end
		if profile.hit == "often" then return ON, "You said you are hit often, and you block." end
		return YOU, string.format("You block %.0f%% of hits.", num(f.out.EffectiveBlockChance))
	end,
	conditionHitRecently = always(ON, "You hit all the time while you fight."), conditionUsedSkillRecently = always(ON, "You use skills all the time while you fight."),
	conditionHitSpellRecently = type_("Spell", "None of your skills is a spell.", " is a spell."), conditionCastSpellRecently = type_("Spell", "None of your skills is a spell.", " is a spell."),
	conditionCastLast1Seconds = function(f)
		if not f.main.spell then return OFF, f.skill .. " is not a spell." end
		if f.speed >= 1 then return ON, string.format("You cast %s %.1f times a second.", f.skill, f.speed) end
		return OFF, string.format("You cast %s only %.1f times a second.", f.skill, f.speed)
	end,
	conditionAttackedRecently = type_("Attack", "None of your skills is an attack.", " is an attack."),
	conditionHitMeleeRecently = type_("Melee", "None of your skills is a melee skill.", " is one."),
	conditionChannelling = function(f)
		if f.mainTypes.Channel then return ON, f.skill .. " is channelled." end
		return OFF, f.skill .. " is not channelled."
	end,
	conditionAtCloseRange = function(f)
		if f.mainTypes.Melee then return ON, f.skill .. " is a melee skill." end
		return YOU, "Only if you stand right in front of the enemy."
	end,
	conditionOpeningBlow = always(OFF, "Only the very first hit on an enemy."),
	conditionEnemyFullLife = always(OFF, "Only the very first hit on an enemy."),
	conditionEnemyLowLife = always(OFF, "Only for the last third of a fight."),
	conditionInDodgeRoll = always(OFF, "Only for the moment you roll."),
	conditionDodgeRolledRecently = always(YOU, "True if you roll every few seconds."),
	conditionReloadedRecently = function(f)
		if f.weapons.Crossbow then return ON, "You reload your crossbow all the time." end
		return OFF, "You hold no crossbow."
	end,
	conditionEnemyRareOrUnique = function()
		if profile.fight == "maps" then return OFF, "You said you mostly play maps: most enemies are not." end
		return ON, "The hard fights are against these."
	end,
	conditionEnemyMoving = always(YOU, "Most enemies walk towards you, a boss often stands."),
	enemyConditionHitByFireDamage = hitBy("Fire"),
	enemyConditionHitByColdDamage = hitBy("Cold"),
	enemyConditionHitByLightningDamage = hitBy("Lightning"),
}

-- What to do with a setting in this build: "on", "off" or "you", and why.
-- nil when the planner has nothing to say.
E.advise = function(var)
	local rule = ADVICE[var]
	if not rule then return nil end
	local ok, says, why = pcall(rule, facts())
	if not ok or not says then
		if not ok then gc_log("advice " .. tostring(var) .. ": " .. tostring(says)) end
		return nil
	end
	return { says = says, why = why }
end

-- ------------------------------------------------- another build's numbers

-- A build of the planner's folder computed without closing the open one:
-- the open one's parts are set aside and put back as they were, its undo
-- with them (MN, 2026-12-23: the builds compared below the tree).
function commands.measure(a)
	if not E.loaded() then error("no build") end
	local build = E.build()
	local kept = { }
	for k, v in pairs(build) do kept[k] = v end
	local state = E.setAside()
	local said = profile
	profile = { }
	local ok, value = pcall(function()
		E.open(a.file)
		cache = nil
		local s = E.summary()
		local b = about()
		return { file = a.file, stats = s.stats, dps = s.dps, skill = s.skill, points = s.points, allowed = s.allowed, level = s.level, about = b }
	end)
	for k in pairs(build) do if kept[k] == nil then build[k] = nil end end
	for k, v in pairs(kept) do build[k] = v end
	E.putBack(state)
	profile = said
	cache = nil
	if GlobalCache and GlobalCache.cachedData then wipeGlobalCache() end
	collectgarbage()
	if not ok then error(value, 0) end
	return value
end

-- What the open build would be with other points: `take` added, `give` gone.
function commands.asif(a)
	if not E.loaded() then error("no build") end
	local build = E.build()
	local add, remove, marked = { }, { }, { }
	for _, n in ipairs(a.take or { }) do
		local node = build.spec.nodes[tonumber(n.id) or 0]
		if node and not node.alloc then
			add[node] = true
			if n.set and n.set > 0 and (node.allocMode or 0) == 0 then node.allocMode = n.set; marked[#marked + 1] = node end
		end
	end
	for _, id in ipairs(a.give or { }) do
		local node = build.spec.nodes[tonumber(id) or 0]
		if node and node.alloc then remove[node] = true end
	end
	local calcFunc, base = build.calcsTab:GetMiscCalculator()
	local ok, out = pcall(calcFunc, { addNodes = add, removeNodes = remove })
	for _, n in ipairs(marked) do n.allocMode = 0 end
	if not ok then error(out) end
	return { delta = E.deltas(base, out) }
end
