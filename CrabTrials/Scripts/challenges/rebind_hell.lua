-- Key control: ctx.services.controls (core/controls.lua), layouts from core/rebind.lua.
-- Random: ctx.services.rng (math.random in the game, injectable in tests).
-- Keyboard / d-pad only: most shuffles can't be done on a single stick, so the stick is left alone.
-- A continued run gets a fresh shuffle (the layout isn't saved).
local rebind = require("core.rebind")

return {
    id = "rebind_hell",
    name = "Rebind Hell",
    description = "Your movement keys are shuffled once per run (shown on screen). (Keyboard only.)",
    scope = "whole_run",
    stars = 3,
    lobby = true,   -- also in the lobby while switched on
    activate = function(ctx)
        local controls = ctx.services.controls
        local layout = rebind.shuffle(ctx.services.rng or math.random)
        controls:setMovement(ctx.challenge.id, { layout = layout })
        ctx.notify(ctx.challenge.name .. ": " .. rebind.describe(layout, controls:keyNames()))
    end,
    deactivate = function(ctx)
        ctx.services.controls:release(ctx.challenge.id)
    end,
}
