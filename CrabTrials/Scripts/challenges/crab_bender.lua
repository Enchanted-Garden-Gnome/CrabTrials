-- Crab Bender: elemental weapon mods only (the ones with the Elemental label shown on the item,
-- i.e. its loot pool; core/modrules.lua). Start requirement: canStart (see Session:startBlockers).
-- Elemental portals come first (portal priority).
local modrules = require("core.modrules")
local worldrules = require("core.worldrules")

return {
    id = "crab_bender",
    name = "Crab Bender",
    description = "Elemental weapon mods only (you need one to start; others are salvage only). Elemental portals come first.",
    scope = "whole_run",
    stars = 2,
    activate = function(ctx)
        ctx.services.world:add(ctx.challenge.id, worldrules.portalPriority(
            ctx.challenge.name .. ": Elemental portals first", function(p) return p.pool == "Elemental" end))
        ctx.services.items:add(ctx.challenge.id, ctx.challenge.name, function(item)
            if item.category == "WeaponMod" and not modrules.isElemental(item) then return "salvage", "elemental mods only" end
        end)
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
        ctx.services.items:remove(ctx.challenge.id)
    end,
    canStart = function(ctx)
        if modrules.hasElemental(ctx.services.loadout:weaponMods()) then return true end
        return false, modrules.elementalStartMessage(ctx.challenge.name)
    end,
}
