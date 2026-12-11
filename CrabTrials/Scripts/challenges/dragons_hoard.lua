-- Dragon's Hoard: you start with every Greed relic (config.DragonsHoard.Relics).
-- Switching it on in the lobby hands them out (taken back if you switch it off - only the ones it
-- gave); a new run that starts without some of them gets them on island 1 (core/gift.lua). Getting
-- rid of them is the game's problem: Hoarder Backpack stops you dropping anything.
local config = require("config")
local gift = require("core.gift")

local hoard = gift.new {
    kind = "relic",
    names = config.DragonsHoard.Relics,
    noRoom = function(name, missing)
        return string.format("%s needs %d free relic slots (relics max out at 10)", name, #missing)
    end,
    gotText = function(name, got) return string.format("%s: you got %d Greed relics", name, #got) end,
}

return {
    id = "dragons_hoard",
    name = "Dragon's Hoard",
    description = "You start with every Greed relic.",
    scope = "whole_run",
    stars = 3,
    onSwitch = function(ctx, on) return hoard:switch(ctx, on) end,
    activate = function(ctx)
        if ctx.run.isNew and (tonumber(ctx.state and ctx.state.island) or 0) <= 1 then hoard:topUp(ctx) end
        hoard:forget()   -- they belong to the run now
    end,
    deactivate = function() end,
}
