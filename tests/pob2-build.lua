-- Makes tests/pob2-build.txt, the build planner's test build (a Ranger
-- with a few points, a bow skill, gloves and a bow), in PoB's headless mode:
--   cd target/pob2/src && LUA_PATH="../runtime/lua/?.lua;./?.lua" \
--     luajit ../../../tests/pob2-build.lua > /tmp/build.xml
-- then zlib + base64url (python3 tests/pob2-build.py /tmp/build.xml).
-- Needs a current LuaJIT (PoB writes `x += 1`).
package.preload["lua-utf8"] = function() return setmetatable({}, {__index=string}) end
local p = print
print = function() end
dofile("HeadlessWrapper.lua")
newBuild()
local spec = build.spec
-- Ten points out from the Ranger's start, nearest first.
for _ = 1, 10 do
  local best
  for _, node in pairs(spec.nodes) do
    if not node.alloc and node.path and #node.path == 1 and node.type ~= "ClassStart" and node.type ~= "AscendClassStart" and not node.ascendancyName and node.modKey ~= "" then
      if not best or node.id < best.id then best = node end
    end
  end
  if best then spec:AllocNode(best) end
end
build.itemsTab:CreateDisplayItemFromRaw("Rarity: Rare\nStorm Song\nRider Bow\nItem Level: 80\n60% increased Physical Damage\nAdds 5 to 9 Fire Damage\n14% increased Attack Speed")
build.itemsTab:AddDisplayItem()
build.itemsTab:CreateDisplayItemFromRaw("Rarity: Rare\nGrim Grip\nSpiked Bracers\nItem Level: 82\n+40 to maximum Life\n+30% to Cold Resistance")
build.itemsTab:AddDisplayItem()
build.skillsTab:PasteSocketGroup("Lightning Arrow 10/0  1")
build.buildFlag = true
runCallback("OnFrame")
p(build:SaveDB("test"))
