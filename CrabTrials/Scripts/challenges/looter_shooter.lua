-- Looter Shooter: you start with the loot perks Rare Treasure, Bounty Hunter and Driller
-- (config.LooterShooter.Perks), and every chest is locked, so they're where your loot comes from.
-- Once an island is cleared, its reward chests are emptied for nothing so the portals still open.
-- Switching it on in the lobby hands the perks out (taken back if you switch it off - only the
-- ones it gave); a new run that starts without some of them gets them on island 1 (core/gift.lua).
local config = require("config")
local gift = require("core.gift")
local worldrules = require("core.worldrules")

local perks = gift.new {
    kind = "perk",
    names = config.LooterShooter.Perks,
    noRoom = function(name, missing)
        return string.format("%s needs %d free perk slots", name, #missing)
    end,
}

return {
    id = "looter_shooter",
    name = "Looter Shooter",
    description = "You start with Rare Treasure, Bounty Hunter and Driller. Chests except key chests are locked (reward chests are emptied for you).",
    scope = "whole_run",
    stars = 3,
    onSwitch = function(ctx, on) return perks:switch(ctx, on) end,
    activate = function(ctx)
        if ctx.run.isNew and (tonumber(ctx.state and ctx.state.island) or 0) <= 1 then perks:topUp(ctx) end
        perks:forget()   -- they belong to the run now
        ctx.services.world:add(ctx.challenge.id,
            worldrules.lockKinds(ctx.challenge.name .. ": chests are locked", { chest = true }))
        -- The game only opens the portals once every reward chest is looted: the mod empties them
        -- for you, and you get nothing from them (game/world.lua).
        ctx.services.world:want(ctx.challenge.id, "emptychests")
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
    end,
}
