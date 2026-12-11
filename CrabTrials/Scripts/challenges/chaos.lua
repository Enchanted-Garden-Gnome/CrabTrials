-- Item rule + priority (core/itemrules.lua), weapon mods only:
--   an enhancement-type weapon mod (ECrabEnhanceableType other than NotEnhanceable) on offer
--   - in the same chest, or anywhere on the island for a loose item - locks the other weapon mods;
--   with none on offer, non-enhancement weapon mods are salvage-only.
-- Portal half: Anvil portals first. Shop half: shop items locked while an unused Enhancement totem is up.

local worldrules = require("core.worldrules")
local function weaponMod(item) return item.category == "WeaponMod" end

-- item.enhanceable is nil when the game data couldn't be read: counts as not an enhancement mod.
local function enhancement(item)
    return weaponMod(item) and item.enhanceable ~= nil and item.enhanceable ~= "NotEnhanceable"
end

return {
    id = "chaos",
    name = "Chaos",
    description = "Enhancement mods only: other weapon mods are locked while one is on offer, otherwise salvage only. Anvil portals come first, and shops stay locked while an Enhancement totem is unused.",
    scope = "whole_run",
    stars = 1,
    activate = function(ctx)
        ctx.services.world:add(ctx.challenge.id, worldrules.portalPriority(
            ctx.challenge.name .. ": Anvil portals first", function(p) return p.pool == "Anvil" end))
        ctx.services.world:add(ctx.challenge.id, function(target, world)
            if target.kind ~= "pickup" or (tonumber(target.cost) or 0) <= 0 then return nil end
            for _, tt in ipairs(world.totems() or {}) do
                if tt.totemType == "Enhancement" and not tt.exploded then
                    return ctx.challenge.name .. ": use the Enhancement totem before you shop"
                end
            end
            return nil
        end)
        local items, id, name = ctx.services.items, ctx.challenge.id, ctx.challenge.name
        items:add(id, name, function(item)
            if weaponMod(item) and not enhancement(item) then return "salvage", "enhancement mods only" end
        end)
        items:addPriority(id, name .. ": enhancement mods first", enhancement,
            { appliesTo = weaponMod, ground = true })
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
        ctx.services.items:remove(ctx.challenge.id)
    end,
}
