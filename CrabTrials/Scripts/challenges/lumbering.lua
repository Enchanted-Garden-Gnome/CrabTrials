-- Item rule + chest priority (core/itemrules.lua):
--   Speed items (the Speed label on the item = its loot pool, not its pickup tag) are salvage-only everywhere;
--   while a chest still holds one of PRIORITY, its other items are locked.
-- Portal half: the portals stay locked while a Big Shot, Ring Of Power or Ring Of Tankiness lies on the island.
local worldrules = require("core.worldrules")

-- In-game item names (compared ignoring case).
local PRIORITY = { "Big Shot", "Ring Of Power", "Ring Of Tankiness" }

local wanted = {}
for _, name in ipairs(PRIORITY) do wanted[name:lower()] = true end

return {
    id = "lumbering",
    name = "Lumbering",
    description = "No Speed items (salvage only). Big Shot, Ring of Power and Ring of Tankiness come first in chests, and portals stay locked while one is left on the island.",
    scope = "whole_run",
    stars = 2,
    activate = function(ctx)
        ctx.services.world:add(ctx.challenge.id, worldrules.holdPortals(
            ctx.challenge.name .. ": take the Big Shot / Ring lying here first",
            function(i) return wanted[(i.name or ""):lower()] == true end))
        local items, id, name = ctx.services.items, ctx.challenge.id, ctx.challenge.name
        items:add(id, name, function(item)
            if item.lootPool == "Speed" then return "salvage", "no Speed items" end
        end)
        items:addPriority(id, name .. ": Big Shot and the Rings first", function(item)
            return type(item.name) == "string" and wanted[item.name:lower()] == true
        end)
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
        ctx.services.items:remove(ctx.challenge.id)
    end,
}
