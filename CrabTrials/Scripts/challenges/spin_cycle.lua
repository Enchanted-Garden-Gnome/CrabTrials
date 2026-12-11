--[[

    Spin Cycle (was "Torment").
      - Switching it on in the lobby gives Spiral Shot and Chaotic Shot (lobby items carry into
        the run); switching it off takes back the ones it gave. A shot you already had is left alone.
        Not enough free weapon mod slots -> the switch stays off and chat says why.
      - Declared starting loadout (core/startloadout.lua): you can't start a run with a fast weapon
        (projectile speed at or above config.SpinCycle.SlowProjectileSpeed), and fast weapons are
        locked for the run. An unknown speed never blocks.
      - Once island 1 has started, any shot that went missing is put back (if a slot is free).
      - The shots come first in chests, and portals stay locked while one lies on the island.
--]]
local config = require("config")
local worldrules = require("core.worldrules")
local gift = require("core.gift")

local SHOTS = config.SpinCycle.Shots
local CUTOFF = config.SpinCycle.SlowProjectileSpeed

-- The shots, given in the lobby (core/gift.lua).
local shots = gift.new { kind = "weaponMod", names = SHOTS }

local function isSlow(entry)
    return type(entry.speed) == "number" and entry.speed < CUTOFF
end

return {
    id = "spin_cycle",
    name = "Spin Cycle",
    description = "You get Spiral Shot and Chaotic Shot. Slow weapons only (needed to start; fast ones locked). Those shots come first in chests, and portals stay locked while one is left on the island.",
    scope = "whole_run",
    stars = 2,
    loadout = {
        weapon = { allow = function(w) return w.speed == nil or isSlow(w) end, reason = "slow weapons only" },
        need = function(bad)
            return (bad.weapon.name or "your weapon") .. " is too fast - equip a slow-projectile weapon to start the run"
        end,
    },
    onSwitch = function(ctx, on) return shots:switch(ctx, on) end,
    activate = function(ctx)
        shots:forget()   -- the shots belong to the run now; switching off later mustn't take them
        ctx.services.world:add(ctx.challenge.id, worldrules.holdPortals(
            ctx.challenge.name .. ": take the Spiral / Chaotic Shot lying here first",
            function(i) return i.name == "Spiral Shot" or i.name == "Chaotic Shot" end))
        ctx.services.items:addPriority(ctx.challenge.id, ctx.challenge.name .. ": Spiral and Chaotic Shots first",
            function(i) return i.name == "Spiral Shot" or i.name == "Chaotic Shot" end)
        if ctx.run.isNew then
            ctx.services.watch:add(ctx.challenge.id, function(state)
                if state.matchState ~= "StartedIsland" or (tonumber(state.island) or 0) < 1 then return false end
                shots:topUp(ctx)
                return true
            end)
        end
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
        ctx.services.items:remove(ctx.challenge.id)
        ctx.services.watch:remove(ctx.challenge.id)
    end,
}
