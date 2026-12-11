-- Run-start loadout: ctx.services.equip (core/loadoutjob.lua). Only rolls on a NEW run:
-- a continued run keeps the loadout it already has. No loot restrictions afterwards.
local ROLL = { reroll = true, unlockedOnly = true }

return {
    id = "lady_luck",
    name = "Lady Luck",
    description = "You start with a random unlocked weapon, ability and melee. Then play normally.",
    scope = "whole_run",
    stars = 1,
    -- Rerolls the loadout after the New Run portal checked it, so it can't be combined with any
    -- challenge that declares a starting loadout (Gangster, Realist, Spin Cycle, Teflon, ...).
    rerollsLoadout = true,
    activate = function(ctx)
        if not ctx.run.isNew then
            ctx.log("Lady Luck: continued run - keeping its loadout")
            return
        end
        ctx.services.equip:want(ctx.challenge.id, ctx.challenge.name, {
            announce = "loadout",
            slots = { weapon = ROLL, ability = ROLL, melee = ROLL },
        })
    end,
    deactivate = function(ctx)
        ctx.services.equip:release(ctx.challenge.id)
    end,
}
