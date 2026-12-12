-- ctx.services.damage is the shared damage blocklist (core/blocklist.lua).
-- Melee comes back while every enemy left on the island is shielded (shields need melee).
-- Switching it on in the lobby gives you the Damage Aura perk (taken back if you switch it off);
-- a new run that starts without it gets it on island 1 (core/gift.lua). If you salvage it later,
-- that's on you.
local SHIELD_EXCEPTION = { exceptWhenOnlyShielded = true }
local PERK = "Damage Aura"
local gift = require("core.gift")

local aura = gift.new {
    kind = "perk",
    names = { PERK },
    noRoom = function(name) return string.format("%s needs a free perk slot for %s", name, PERK) end,
    gotText = function(name) return string.format("%s: you got the %s perk", name, PERK) end,
}

return {
    id = "no_attacks",
    name = "Aura Rizzler",
    description = "You get Damage Aura. Your gun, melee and ability, and their mods, can't hurt enemies (melee can when every enemy left is shielded) - only perks and relics can.",
    scope = "active_islands",
    stars = 1,
    lobby = true,   -- also on the lobby's target dummies while switched on
    onSwitch = function(ctx, on) return aura:switch(ctx, on) end,
    activate = function(ctx)
        ctx.services.damage:block("weapon")
        ctx.services.damage:block("melee", SHIELD_EXCEPTION)
        ctx.services.damage:block("ability")
        if ctx.run.isNew and (tonumber(ctx.state and ctx.state.island) or 0) <= 1 then aura:topUp(ctx) end
        -- In a run it's the run's now. (activate also runs in the lobby - lobby = true - where
        -- switching off must still take it back.)
        if not ctx.run.lobby then aura:forget() end
    end,
    deactivate = function(ctx)
        ctx.services.damage:unblock("weapon")
        ctx.services.damage:unblock("melee", SHIELD_EXCEPTION)
        ctx.services.damage:unblock("ability")
    end,
}
