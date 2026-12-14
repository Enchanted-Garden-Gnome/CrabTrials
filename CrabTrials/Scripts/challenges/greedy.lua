-- Chest priority: ctx.services.items:addPriority (core/itemrules.lua).
-- A Greed / Economy item: Greed rarity, or the Greed or Economy label shown on the item (its loot pool).
-- While a chest still holds one, its other items are locked.
-- Portal halves: Greed / Economy portals first; portals held while a Greed or Economy item lies on the island.
local worldrules = require("core.worldrules")

local function greedOrEconomy(item)
    return item.rarity == "Greed" or item.lootPool == "Greed" or item.lootPool == "Economy"
end

return {
    id = "greedy",
    name = "Greedy",
    description = "Greed and Economy first: while a chest holds one its other items are locked, Greed and Economy portals lock the others, and portals stay locked while one is left on the island.",
    scope = "whole_run",
    stars = 1,
    activate = function(ctx)
        ctx.services.world:add(ctx.challenge.id, worldrules.portalPriority(
            ctx.challenge.name .. ": Greed and Economy portals first",
            function(p) return p.pool == "Greed" or p.pool == "Economy" end))
        ctx.services.world:add(ctx.challenge.id, worldrules.holdPortals(
            ctx.challenge.name .. ": pick up the Greed / Economy items lying here first",
            greedOrEconomy))
        ctx.services.items:addPriority(ctx.challenge.id, ctx.challenge.name .. ": Greed and Economy items first",
            greedOrEconomy)
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
        ctx.services.items:remove(ctx.challenge.id)
    end,
}
