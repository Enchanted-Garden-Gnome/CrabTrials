-- Gangster: Minigun only - declared as its starting loadout (start requirement + other weapons
-- locked for the run, see core/startloadout.lua). Speed items in chests and Speed portals come
-- first (chest and portal priorities). An item's Speed label (the word and icon on it) is its
-- loot pool, not its pickup tag: most Speed items, like Fast Shot, have no tag.
local worldrules = require("core.worldrules")

local WEAPON = "Minigun"

return {
    id = "gangster",
    name = "Gangster",
    description = "Minigun only (needed to start; other weapons locked). Speed items and Speed portals come first.",
    scope = "whole_run",
    stars = 1,
    loadout = {
        weapon = { allow = function(w) return w.name == WEAPON end, reason = WEAPON .. " only" },
        need = "equip the " .. WEAPON .. " to start the run",
    },
    activate = function(ctx)
        ctx.services.items:addPriority(ctx.challenge.id, ctx.challenge.name .. ": Speed items first",
            function(item) return item.lootPool == "Speed" end)
        ctx.services.world:add(ctx.challenge.id, worldrules.portalPriority(
            ctx.challenge.name .. ": Speed portals first", function(p) return p.pool == "Speed" end))
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
        ctx.services.items:remove(ctx.challenge.id)
    end,
}
