-- Makes tests/pob2-builds/Stormweaver test.xml, the build planner's test
-- character as Path of Building saves it in its Builds folder (a
-- Sorceress, Stormweaver, with a full set of gear, a jewel, flasks and
-- three skill groups), in PoB's headless mode:
--   cd target/pob2/src && LUA_PATH="../runtime/lua/?.lua;../runtime/lua/?/init.lua;./?.lua;./?/init.lua" \
--     luajit ../../../tests/pob2-character.lua > "../../../tests/pob2-builds/Stormweaver test.xml"
-- Needs a current LuaJIT (PoB writes `x += 1`).
package.preload["lua-utf8"] = function() return setmetatable({}, {__index=string}) end
local p = print
print = function() end
arg = { }
dofile("HeadlessWrapper.lua")
newBuild()
local spec = build.spec
local tree = spec.tree

spec:SelectClass(tree.classNameMap["Sorceress"])
spec:SelectAscendClass(tree.ascendNameMap["Stormweaver"].ascendClassId)
build.characterLevel = 72
build.characterLevelAutoMode = false
build.configTab:BuildModList()
runCallback("OnFrame")

-- Points out from the start, nearest first: the tree's and the ascendancy's.
local function take(count, ascendancy)
  for _ = 1, count do
    local best
    for _, node in pairs(spec.nodes) do
      local own = (node.ascendancyName ~= nil) == ascendancy and (not ascendancy or node.ascendancyName == "Stormweaver")
      if own and not node.alloc and node.path and #node.path == 1 and node.type ~= "ClassStart" and node.type ~= "AscendClassStart"
        and node.type ~= "Mastery" and (node.modKey ~= "" or node.type == "Socket") then
        -- Jewel sockets first, then notables, then the lowest id.
        local rank = (node.type == "Socket" and 0 or node.type == "Notable" and 1 or 2) * 1000000 + node.id
        if not best or rank < best.rank then best = { node = node, rank = rank } end
      end
    end
    if best then
      spec:AllocNode(best.node)
      spec:BuildAllDependsAndPaths()
    end
  end
end
-- The nearest jewel socket with its way first, then up to 64 points.
local socket
for _, node in pairs(spec.nodes) do
  if node.type == "Socket" and node.path and not node.ascendancyName and (not socket or #node.path < #socket.path) then socket = node end
end
local way = socket and #socket.path or 0
if socket then
  spec:AllocNode(socket)
  spec:BuildAllDependsAndPaths()
end
take(64 - way, false)
take(4, true)

local items = build.itemsTab
local function wear(raw, slot)
  items:CreateDisplayItemFromRaw(raw)
  local item = items.displayItem
  items:AddDisplayItem(true)
  if slot and items.slots[slot] then items.slots[slot]:SetSelItemId(item.id) end
  return item
end
wear("Rarity: Rare\nStorm Call\nAttuned Wand\nItem Level: 78\n+4 to Level of all Lightning Spell Skills\n98% increased Spell Damage\n31% increased Lightning Damage\n+62 to maximum Mana\n21% increased Cast Speed", "Weapon 1")
wear("Rarity: Rare\nDread Ward\nAttuned Focus\nItem Level: 77\n74% increased Energy Shield\n+41 to maximum Energy Shield\n68% increased Spell Damage\n+24% to Lightning Resistance", "Weapon 2")
wear("Rarity: Rare\nMind Crest\nSorcerous Tiara\nItem Level: 76\n+58 to maximum Energy Shield\n62% increased Energy Shield\n+84 to maximum Life\n+31% to Fire Resistance\n+19 to Intelligence", "Helmet")
wear("Rarity: Rare\nGale Shroud\nVile Robe\nItem Level: 79\n+92 to maximum Energy Shield\n81% increased Energy Shield\n+101 to maximum Life\n+33% to Cold Resistance\n+12% to Chaos Resistance", "Body Armour")
wear("Rarity: Rare\nGrim Grasp\nGrim Gloves\nItem Level: 75\n+34 to maximum Energy Shield\n+72 to maximum Life\n+28% to Lightning Resistance\n14% increased Cast Speed", "Gloves")
wear("Rarity: Rare\nStorm Stride\nSekhema Sandals\nItem Level: 78\n30% increased Movement Speed\n+38 to maximum Energy Shield\n+66 to maximum Life\n+27% to Fire Resistance", "Boots")
wear("Rarity: Rare\nRapture Cord\nUtility Belt\nItem Level: 74\n+97 to maximum Life\n+71 to maximum Mana\n+26% to Cold Resistance", "Belt")
wear("Rarity: Rare\nSpirit Charm\nLapis Amulet\nItem Level: 77\n+30 to Spirit\n+2 to Level of all Spell Skills\n+58 to maximum Life\n24% increased Spell Damage", "Amulet")
wear("Rarity: Rare\nGale Loop\nSapphire Ring\nItem Level: 73\n+54 to maximum Life\n+67 to maximum Mana\n+21% to Lightning Resistance\n19% increased Lightning Damage", "Ring 1")
wear("Rarity: Rare\nDoom Coil\nTopaz Ring\nItem Level: 72\n+47 to maximum Life\n+14% to Chaos Resistance\n22% increased Cast Speed", "Ring 2")
wear("Rarity: Magic\nSeething Ultimate Life Flask of the Wide\nUltimate Life Flask\nItem Level: 70", "Flask 1")
wear("Rarity: Magic\nBubbling Ultimate Mana Flask\nUltimate Mana Flask\nItem Level: 70", "Flask 2")
wear("Rarity: Magic\nThawing Charm of the Bear\nThawing Charm\nItem Level: 60", "Charm 1")
-- A jewel in the first taken socket.
local jewel = wear("Rarity: Rare\nStorm Shard\nSapphire\nItem Level: 70\n12% increased Lightning Damage\n8% increased maximum Energy Shield\n5% increased Cast Speed")
for id, node in pairs(spec.allocNodes) do
  if node.type == "Socket" and items.sockets[id] then
    items.sockets[id]:SetSelItemId(jewel.id)
    break
  end
end

local skills = build.skillsTab
skills:PasteSocketGroup("Label: Arc\nArc 19/20  1\nControlled Destruction 1/0  1\nLightning Penetration 1/0  1\nLightning Mastery 1/0  1\nArcane Surge 1/0  1")
skills:PasteSocketGroup("Orb of Storms 18/0  1\nOvercharge 1/0  1\nMagnified Area I 1/0  1")
skills:PasteSocketGroup("Spark 19/0  1\nCoursing Current 1/0  1\nElemental Focus 1/0  1")
skills:PasteSocketGroup("Archmage 16/0  1\nClarity I 1/0  1")
-- A gem Path of Building does not know (as a new skill is, until PoB has it).
skills:PasteSocketGroup("Label: Trap\nUnknown Test Trap 12/0  1\nOvercharge 1/0  1")
build.mainSocketGroup = 1
build.buildFlag = true
runCallback("OnFrame")
p(build:SaveDB("test"))
