-- Chest priority: ctx.services.items:addPriority (core/itemrules.lua).
-- While a chest still holds a Healing-tagged item, its other items are locked.
-- Portal half: a Health portal locks the other portals.
local worldrules = require("core.worldrules")

return {
    id = "oh_health",
    name = "Oh Health",
    description = "Healing first: while a chest holds a healing item its other items are locked, and Health portals lock the other portals.",
    scope = "whole_run",
    stars = 1,
    activate = function(ctx)
        ctx.services.world:add(ctx.challenge.id, worldrules.portalPriority(
            ctx.challenge.name .. ": Health portals first", function(p) return p.pool == "Health" end))
        ctx.services.items:addPriority(ctx.challenge.id, ctx.challenge.name .. ": healing items first",
            function(item) return item.tag == "Healing" end)
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
        ctx.services.items:remove(ctx.challenge.id)
    end,
}
