--[[
    Keys (Key, Double Key, Quad Key) are kept between runs and pay for permanent unlocks, and the game
    can't salvage them. So no challenge may ever keep you from them: item rules (core/itemrules.lua)
    and world locks (core/worldrules.lua) skip keys and key chests, whatever the challenge says, and
    a challenge that empties the reward chests leaves the key (game/world.lua).
    Both the key and the chest it comes from have the loot pool "KeyChest"; nothing else has it.
--]]
local keys = {}

-- facts: an item's or a chest's facts ({ lootPool = <ECrabLootPool name>, ... }).
function keys.is(facts)
    return facts ~= nil and facts.lootPool == "KeyChest"
end

return keys
