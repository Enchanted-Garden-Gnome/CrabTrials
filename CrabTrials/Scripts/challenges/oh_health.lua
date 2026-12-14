-- Chest priority: ctx.services.items:addPriority (core/itemrules.lua).
-- While a chest still holds a health item, its other items are locked. A health item is one with the
-- Health label (the word and heart icon on it), which is the game's loot pool field: Vitality,
-- Mango, the armor rings, ... (the same pool as Health portals).
-- Not the item's "Healing" tag: that's a build tag most health items don't have, and it's also on
-- items like the Vampire melee mod.
-- Portal half: a Health portal locks the other portals.
local worldrules = require("core.worldrules")

return {
    id = "oh_health",
    name = "Oh Health",
    description = "Health first: while a chest holds a health item its other items are locked, and Health portals lock the other portals.",
    scope = "whole_run",
    stars = 1,
    activate = function(ctx)
        ctx.services.world:add(ctx.challenge.id, worldrules.portalPriority(
            ctx.challenge.name .. ": Health portals first", function(p) return p.pool == "Health" end))
        ctx.services.items:addPriority(ctx.challenge.id, ctx.challenge.name .. ": health items first",
            function(item) return item.lootPool == "Health" end)
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
        ctx.services.items:remove(ctx.challenge.id)
    end,
}
