-- Randomizer: at the start of every island the mod uses the game's own Randomizer totem for you
-- (services.randomizer, game/randomizer.lua), which rerolls your mods, perks and relics. Your
-- weapon, ability and melee stay. A continued run doesn't reroll the island it continues on.
-- Challenges that hand you items are incompatible: the first roll would take those items away.

-- The island has started (a shop, or an island already cleared when it's first seen, counts too).
local STARTED = { StartedIsland = true, ClearedIsland = true }

return {
    id = "randomizer",
    name = "Randomizer",
    description = "At the start of every island your mods, perks and relics are randomized, like using a Randomizer totem.",
    scope = "whole_run",
    stars = 3,
    incompatible = { "looter_shooter", "dragons_hoard", "spin_cycle", "no_attacks" },
    activate = function(ctx)
        local rolled = 0
        if not ctx.run.isNew then rolled = tonumber(ctx.state and ctx.state.island) or 0 end
        ctx.services.watch:add(ctx.challenge.id, function(state)
            local island = tonumber(state.island) or 0
            if island <= rolled or not STARTED[state.matchState] or state.islandType == "Lobby" then return end
            -- false: the game isn't ready (no player yet); the next poll tries again
            if ctx.services.randomizer:trigger() then
                rolled = island
                ctx.notify(ctx.challenge.name .. ": your mods, perks and relics were randomized")
            end
        end)
    end,
    deactivate = function(ctx)
        ctx.services.watch:remove(ctx.challenge.id)
    end,
}
