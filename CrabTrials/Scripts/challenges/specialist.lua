-- Start requirement (Locked Slots modifier on) + slot purchases blocked (game/world.lua hook).
local MODIFIER = "LockedSlots"

return {
    id = "specialist",
    name = "Specialist",
    description = "Needs the Locked Slots modifier, and you can't buy slots.",
    scope = "whole_run",
    stars = 2,
    activate = function(ctx)
        ctx.services.world:block(ctx.challenge.id, "slots", ctx.challenge.name .. ": no buying inventory slots")
    end,
    deactivate = function(ctx)
        ctx.services.world:remove(ctx.challenge.id)
    end,
    canStart = function(ctx)
        for _, m in ipairs(ctx.services.lobby.modifiers() or {}) do
            if m == MODIFIER then return true end
        end
        return false, ctx.challenge.name .. ": turn on the Locked Slots modifier to start the run"
    end,
}
