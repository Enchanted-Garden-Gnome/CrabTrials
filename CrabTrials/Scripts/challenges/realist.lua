-- Realist: a "military" weapon only (declared starting loadout: start requirement + other weapons
-- locked for the run, see core/startloadout.lua), no enhancement
-- mods (any enhanceable weapon mod) and no mods that add projectiles (config list), and Enhancement
-- totems are locked so nothing gets enhanced.
local config = require("config")

local function set(list)
    local s = {}
    for _, v in ipairs(list) do s[v] = true end
    return s
end
local WEAPONS = set(config.Realist.Weapons)
local PROJECTILE_MODS = set(config.Realist.ProjectileMods)

return {
    id = "realist",
    name = "Realist",
    description = "Military weapons only (needed to start; others locked). Enhancement and extra-projectile mods are salvage only, and Enhancement totems are locked.",
    scope = "whole_run",
    stars = 2,
    loadout = {
        weapon = { allow = function(w) return WEAPONS[w.name] == true end, reason = "military weapons only" },
        need = "equip a military weapon to start (" .. table.concat(config.Realist.Weapons, ", ") .. ")",
    },
    activate = function(ctx)
        ctx.services.items:add(ctx.challenge.id, ctx.challenge.name, function(item)
            if item.category == "WeaponMod" then
                if PROJECTILE_MODS[item.name] then return "salvage", "no extra projectiles" end
                if item.enhanceable and item.enhanceable ~= "NotEnhanceable" then return "salvage", "no enhancement mods" end
            end
        end)
        local msg = ctx.challenge.name .. ": no enhancing"
        ctx.services.world:add(ctx.challenge.id, function(target)
            if target.kind == "totem" and target.totemType == "Enhancement" then return msg end
        end)
    end,
    deactivate = function(ctx)
        ctx.services.items:remove(ctx.challenge.id)
        ctx.services.world:remove(ctx.challenge.id)
    end,
}
